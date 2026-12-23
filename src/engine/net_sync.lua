-- EVOL Engine — NetSync (Replicación y Multijugador 2D sobre ENet / Loopback) [P2.3]
-- Características:
--   * Topología Host / Client con transporte `enet` (incluido en LÖVE 11.5) o `memory` (pruebas locales sin red)
--   * Snapshot Replication con Delta Compression (solo envía entidades cuyos campos cambiaron)
--   * Interpolación suave de entidades remotas (`interpSpeed`) para movimiento fluido sin tirones
--   * RPCs nombrados (`registerRPC`, `sendRPC`) para acciones discretas (hechizos, abrir cofres, portales)

local JSON = require("src.util.json")

local NetSync = {}
NetSync.__index = NetSync

local function lerp(a, b, t) return a + (b - a) * t end

function NetSync.new(opts)
  opts = opts or {}
  local role = opts.role or "host" -- "host" | "client"
  local transport = opts.transport or "memory" -- "enet" | "memory"
  return setmetatable({
    role = role,
    transport = transport,
    tickRate = opts.tickRate or 20,
    tickAccum = 0,
    interpSpeed = opts.interpSpeed or 14,
    entities = {},      -- id -> { id, x, y, rot, hp, state, targetX, targetY, targetRot }
    lastSent = {},      -- id -> último snapshot enviado (para delta compression)
    rpcs = {},          -- name -> fn(payload, senderPeer)
    peers = {},         -- en modo memory: lista de otros NetSync conectados
    inbox = {},         -- cola de paquetes recibidos en modo memory
    enetHost = nil,
    enetServerPeer = nil,
    packetsSent = 0,
    packetsRecv = 0,
  }, NetSync)
end

-- === Conexión (ENet real o Memory Loopback) ===

function NetSync:startHost(address)
  self.role = "host"
  if self.transport == "enet" then
    local ok, enet = pcall(require, "enet")
    if not ok or not enet then return false, "módulo enet no disponible" end
    self.enetHost = enet.host_create(address or "*:27015")
    return self.enetHost ~= nil
  end
  return true
end

function NetSync:connectClient(addressOrHost)
  self.role = "client"
  if self.transport == "memory" and type(addressOrHost) == "table" then
    self.peers = { addressOrHost }
    addressOrHost.peers[#addressOrHost.peers + 1] = self
    return true
  elseif self.transport == "enet" then
    local ok, enet = pcall(require, "enet")
    if not ok or not enet then return false, "módulo enet no disponible" end
    self.enetHost = enet.host_create()
    self.enetServerPeer = self.enetHost:connect(addressOrHost or "127.0.0.1:27015")
    return self.enetServerPeer ~= nil
  end
  return false, "destino inválido"
end

function NetSync:close()
  if self.enetServerPeer then pcall(function() self.enetServerPeer:disconnect() end) end
  if self.enetHost then pcall(function() self.enetHost:flush() end) end
  self.enetHost, self.enetServerPeer = nil, nil
  self.peers = {}
end

-- === Registro de Entidades y RPCs ===

function NetSync:registerEntity(id, initial)
  initial = initial or {}
  local e = {
    id = id,
    x = initial.x or 0,
    y = initial.y or 0,
    rot = initial.rot or 0,
    hp = initial.hp or 100,
    state = initial.state or "idle",
    targetX = initial.x or 0,
    targetY = initial.y or 0,
    targetRot = initial.rot or 0,
  }
  self.entities[id] = e
  return e
end

function NetSync:getEntity(id)
  return self.entities[id]
end

function NetSync:registerRPC(name, fn)
  assert(type(name) == "string" and type(fn) == "function", "registerRPC requiere (name, fn)")
  self.rpcs[name] = fn
end

function NetSync:_sendPacket(encoded, reliable)
  self.packetsSent = self.packetsSent + 1
  if self.transport == "memory" then
    for _, peer in ipairs(self.peers) do
      peer.inbox[#peer.inbox + 1] = { data = encoded, sender = self }
    end
  elseif self.transport == "enet" and self.enetHost then
    local flag = reliable and "reliable" or "unsequenced"
    if self.role == "host" then
      self.enetHost:broadcast(encoded, 0, flag)
    elseif self.enetServerPeer then
      self.enetServerPeer:send(encoded, 0, flag)
    end
  end
end

function NetSync:sendRPC(name, payload)
  local pkt = JSON.encode({ kind = "rpc", name = name, payload = payload or {} })
  self:_sendPacket(pkt, true)
end

-- Construye y envía un snapshot delta con solo las entidades modificadas
function NetSync:broadcastDeltaSnapshot()
  local changed = {}
  local count = 0
  for id, e in pairs(self.entities) do
    local prev = self.lastSent[id]
    local dirty = (not prev)
      or math.abs(prev.x - e.x) > 0.05
      or math.abs(prev.y - e.y) > 0.05
      or math.abs(prev.rot - e.rot) > 0.01
      or prev.hp ~= e.hp
      or prev.state ~= e.state
    if dirty then
      local snap = { id = id, x = e.x, y = e.y, rot = e.rot, hp = e.hp, state = e.state }
      changed[#changed + 1] = snap
      self.lastSent[id] = { x = e.x, y = e.y, rot = e.rot, hp = e.hp, state = e.state }
      count = count + 1
    end
  end
  if count > 0 then
    self:_sendPacket(JSON.encode({ kind = "snap", list = changed }), false)
  end
  return count
end

function NetSync:_handlePacket(raw, sender)
  self.packetsRecv = self.packetsRecv + 1
  local ok, msg = pcall(JSON.decode, raw)
  if not ok or type(msg) ~= "table" then return end

  if msg.kind == "rpc" then
    local fn = self.rpcs[msg.name]
    if fn then fn(msg.payload, sender) end
  elseif msg.kind == "snap" and type(msg.list) == "table" then
    for _, s in ipairs(msg.list) do
      local e = self.entities[s.id]
      if not e then
        e = self:registerEntity(s.id, s)
      else
        e.targetX = s.x
        e.targetY = s.y
        e.targetRot = s.rot
        e.hp = s.hp
        e.state = s.state
      end
    end
  end
end

function NetSync:update(dt)
  dt = dt or 0

  -- 1. Recepción de paquetes (ENet o Memory Loopback)
  if self.transport == "memory" then
    local q = self.inbox
    self.inbox = {}
    for _, item in ipairs(q) do
      self:_handlePacket(item.data, item.sender)
    end
  elseif self.transport == "enet" and self.enetHost then
    local ev = self.enetHost:service(0)
    while ev do
      if ev.type == "receive" then
        self:_handlePacket(ev.data, ev.peer)
      end
      ev = self.enetHost:service(0)
    end
  end

  -- 2. Host: emitir delta snapshots a tasa fija (tickRate Hz)
  if self.role == "host" then
    self.tickAccum = self.tickAccum + dt
    local step = 1 / math.max(1, self.tickRate)
    if self.tickAccum >= step then
      self.tickAccum = self.tickAccum - step
      self:broadcastDeltaSnapshot()
    end
  else
    -- 3. Client: interpolación suave de entidades remotas hacia el último snapshot recibido
    local k = math.min(1, dt * self.interpSpeed)
    for _, e in pairs(self.entities) do
      e.x = lerp(e.x, e.targetX, k)
      e.y = lerp(e.y, e.targetY, k)
      e.rot = lerp(e.rot, e.targetRot, k)
    end
  end
end

return NetSync
