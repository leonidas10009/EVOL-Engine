-- EVOL Engine — Red de Señales y Compuertas Lógicas 2D (`evol.SignalNetwork`)
-- Permite conectar placas de presión, palancas toggle, botones temporizados y sensores
-- mediante compuertas lógicas (AND, OR, NOT, XOR, NAND), callbacks onChange y cables animados.

local Geometry = require("src.engine.mechanics.geometry")

local SignalNetwork = {}
SignalNetwork.__index = SignalNetwork

local max = math.max

function SignalNetwork.new()
  return setmetatable({
    signals = {},    -- id -> boolean
    prevSignals = {},-- id -> boolean (para disparar onChange)
    gates = {},      -- { id, op, inputs, output }
    wires = {},      -- { fromX, fromY, toX, toY, signalId }
    plates = {},     -- { id, x, y, r, pressed, label }
    switches = {},   -- { id, x, y, kind="toggle"|"timed", active, duration, remaining, label }
    listeners = {},  -- signalId -> { fn, ... }
  }, SignalNetwork)
end

function SignalNetwork:set(id, active)
  self.signals[id] = active and true or false
end

function SignalNetwork:get(id)
  return self.signals[id] == true
end

function SignalNetwork:toggle(id)
  self.signals[id] = not self:get(id)
  return self.signals[id]
end

function SignalNetwork:onChange(signalId, fn)
  local list = self.listeners[signalId]
  if not list then list = {}; self.listeners[signalId] = list end
  list[#list + 1] = fn
  return fn
end

function SignalNetwork:addGate(gate)
  assert(gate and gate.op and gate.output, "SignalNetwork:addGate requiere { op, inputs, output }")
  gate.inputs = gate.inputs or {}
  self.gates[#self.gates + 1] = gate
  return gate
end

function SignalNetwork:addWire(fromX, fromY, toX, toY, signalId)
  local w = { fromX = fromX, fromY = fromY, toX = toX, toY = toY, signalId = signalId }
  self.wires[#self.wires + 1] = w
  return w
end

function SignalNetwork:addPlate(plate)
  plate.r = plate.r or 24
  plate.pressed = false
  self.plates[#self.plates + 1] = plate
  return plate
end

function SignalNetwork:addSwitch(sw)
  sw.kind = sw.kind or "toggle"
  sw.active = sw.active == true
  sw.duration = sw.duration or 5.0
  sw.remaining = sw.remaining or 0
  self.switches[#self.switches + 1] = sw
  return sw
end

function SignalNetwork:triggerSwitch(idOrSwitch)
  local sw = type(idOrSwitch) == "table" and idOrSwitch or nil
  if not sw then
    for _, s in ipairs(self.switches) do
      if s.id == idOrSwitch then sw = s; break end
    end
  end
  if not sw then return false end
  if sw.kind == "timed" then
    sw.active = true
    sw.remaining = sw.duration or 5.0
  else
    sw.active = not sw.active
  end
  if sw.id then self:set(sw.id, sw.active) end
  return sw.active
end

-- Actualiza placas de presión (respecto a lista de actores {x, y, r}) y temporizadores.
function SignalNetwork:update(dt, actors)
  dt = dt or 0
  if actors then
    for _, pl in ipairs(self.plates) do
      local pressed = false
      for _, a in ipairs(actors) do
        if not a.broken and a.alive ~= false then
          local ar = a.r or (a.w and a.w * 0.45) or 10
          if Geometry.dist(a.x, a.y, pl.x, pl.y) <= pl.r + ar * 0.6 then
            pressed = true
            break
          end
        end
      end
      pl.pressed = pressed
      if pl.id then self:set(pl.id, pressed) end
    end
  end

  for _, sw in ipairs(self.switches) do
    if sw.kind == "timed" and sw.active then
      sw.remaining = max(0, (sw.remaining or 0) - dt)
      if sw.remaining <= 0 then sw.active = false end
    end
    if sw.id then self:set(sw.id, sw.active) end
  end

  self:evaluate()
end

function SignalNetwork:evaluate()
  -- 3 pasadas para soportar compuertas encadenadas en profundidad
  for _ = 1, 3 do
    for _, g in ipairs(self.gates) do
      local op = g.op
      local res = false
      if op == "AND" then
        res = #g.inputs > 0
        for _, inp in ipairs(g.inputs) do
          if not self.signals[inp] then res = false; break end
        end
      elseif op == "NAND" then
        local allOn = #g.inputs > 0
        for _, inp in ipairs(g.inputs) do
          if not self.signals[inp] then allOn = false; break end
        end
        res = not allOn
      elseif op == "OR" then
        res = false
        for _, inp in ipairs(g.inputs) do
          if self.signals[inp] then res = true; break end
        end
      elseif op == "XOR" then
        local count = 0
        for _, inp in ipairs(g.inputs) do
          if self.signals[inp] then count = count + 1 end
        end
        res = (count % 2) == 1
      elseif op == "NOT" then
        res = not self.signals[g.inputs[1]]
      end
      self.signals[g.output] = res
    end
  end

  -- Notificar cambios a listeners registrados
  for id, val in pairs(self.signals) do
    if self.prevSignals[id] ~= val then
      self.prevSignals[id] = val
      local list = self.listeners[id]
      if list then
        for _, fn in ipairs(list) do fn(val, id) end
      end
    end
  end
end

function SignalNetwork:drawWires(g, time)
  time = time or 0
  for _, w in ipairs(self.wires) do
    local active = self:get(w.signalId)
    g.setLineWidth(active and 3.5 or 2)
    g.setColor(active and { 0.32, 0.96, 0.65, 0.95 } or { 0.30, 0.34, 0.42, 0.65 })
    g.line(w.fromX, w.fromY, w.toX, w.toY)
    if active then
      local t = (time * 1.4) % 1
      local px = w.fromX + (w.toX - w.fromX) * t
      local py = w.fromY + (w.toY - w.fromY) * t
      g.setColor(1, 1, 1, 0.95)
      g.circle("fill", px, py, 3.5)
    end
  end
  g.setLineWidth(1)
end

return SignalNetwork
