-- Sistema avanzado de Triggers y Volúmenes de Zona para EVOL Engine
-- Inspirado en la arquitectura combinada de Unreal Engine (TriggerVolume + PostProcessVolume)
-- y Unity (Trigger2D + Volume + LayerMask):
--   * Formas: "rect", "circle" y "unbound" (volumen global infinito / Is Global)
--   * Tracking independiente por actor (múltiples actores simultáneos sin pisarse)
--   * Filtrado por capas / etiquetas (acceptTags / filterFn, equivalente a LayerMask / Collision Channels)
--   * Volúmenes con Priority + BlendRadius (peso continuo 0..1 en el borde para transiciones suaves)
--   * Histéresis configurable + Cooldown + One-Shot (once = true)
--   * Orden estricto garantizado: onExit -> onEnter -> onStay (cero solapamiento de climas/eventos)
local evol = require("src.engine.evol")
local TriggerZone = {}
TriggerZone.__index = TriggerZone

local sqrt, max, min = math.sqrt, math.max, math.min

function TriggerZone.new()
  return setmetatable({
    zones = {},
    active = {},         -- Compatibilidad: actor por defecto (id -> zone)
    activeByActor = {},  -- actorKey -> { zoneId -> zone }
    triggered = {},      -- zoneId -> true (para once = true)
    cooldowns = {},      -- zoneId -> tiempo restante
    listeners = {},      -- eventName -> { fn, ... }
    pendingActions = {}, -- { remaining, event, payload, zone, actor }
    gates = {},          -- id -> gate state
  }, TriggerZone)
end

-- === Bus de Eventos (estilo UnityEvent / Unreal Event Dispatcher) ===

function TriggerZone:on(eventName, fn)
  assert(type(eventName) == "string" and type(fn) == "function", "TriggerZone:on requiere (eventName, fn)")
  local list = self.listeners[eventName]
  if not list then
    list = {}
    self.listeners[eventName] = list
  end
  list[#list + 1] = fn
  return { event = eventName, fn = fn }
end

function TriggerZone:off(eventNameOrHandle, fn)
  local eventName = type(eventNameOrHandle) == "table" and eventNameOrHandle.event or eventNameOrHandle
  local targetFn = type(eventNameOrHandle) == "table" and eventNameOrHandle.fn or fn
  local list = self.listeners[eventName]
  if not list then return end
  for i = #list, 1, -1 do
    if not targetFn or list[i] == targetFn then
      table.remove(list, i)
    end
  end
end

function TriggerZone:emit(eventName, payload, zone, actor)
  local list = self.listeners[eventName]
  if list then
    local snap = {}
    for i = 1, #list do snap[i] = list[i] end
    for _, fn in ipairs(snap) do
      fn(payload, zone, actor, eventName)
    end
  end
  local wild = self.listeners["*"]
  if wild then
    local snap = {}
    for i = 1, #wild do snap[i] = wild[i] end
    for _, fn in ipairs(snap) do
      fn(eventName, payload, zone, actor)
    end
  end
end

function TriggerZone:scheduleAction(eventName, delay, payload, zone, actor)
  delay = max(0, delay or 0)
  if delay <= 0 then
    self:emit(eventName, payload, zone, actor)
    return
  end
  self.pendingActions[#self.pendingActions + 1] = {
    remaining = delay,
    event = eventName,
    payload = payload,
    zone = zone,
    actor = actor,
  }
end

local function fireDeclarative(self, singleEmit, actionList, zone, actor)
  if singleEmit then
    if type(singleEmit) == "string" then
      self:emit(singleEmit, zone.data, zone, actor)
    elseif type(singleEmit) == "table" and singleEmit.event then
      self:scheduleAction(singleEmit.event, singleEmit.delay, singleEmit.payload or zone.data, zone, actor)
    end
  end
  if actionList then
    for _, act in ipairs(actionList) do
      if act.event then
        self:scheduleAction(act.event, act.delay, act.payload or zone.data, zone, actor)
      end
    end
  end
end

-- Compuerta lógica / Contador de Eventos (AND = "all", OR = "any", N activaciones = "count"):
-- spec = { id, listen = { "ev1", "ev2" }, mode = "all"|"any"|"count", required = N,
--          emit = "evento_salida", payload = ..., delay = 0, once = true, onComplete = fn }
function TriggerZone:addGate(spec)
  assert(spec and spec.id and spec.listen and #spec.listen > 0, "TriggerZone:addGate requiere id y lista listen")
  local gate = {
    id = spec.id,
    listen = spec.listen,
    mode = spec.mode or "all",
    required = spec.required or #spec.listen,
    emit = spec.emit,
    payload = spec.payload,
    delay = spec.delay or 0,
    once = (spec.once ~= false),
    onComplete = spec.onComplete,
    seen = {},
    count = 0,
    completed = false,
  }
  self.gates[gate.id] = gate
  for _, evName in ipairs(gate.listen) do
    self:on(evName, function(payload, zone, actor)
      if gate.once and gate.completed then return end
      if gate.mode == "all" then
        if not gate.seen[evName] then
          gate.seen[evName] = true
          gate.count = gate.count + 1
        end
        if gate.count < #gate.listen then return end
      elseif gate.mode == "count" then
        gate.count = gate.count + 1
        if gate.count < gate.required then return end
      else -- "any"
        gate.count = gate.count + 1
      end
      gate.completed = true
      local outPayload = gate.payload ~= nil and gate.payload or payload
      if gate.onComplete then gate.onComplete(gate, outPayload, zone, actor) end
      if gate.emit then
        self:scheduleAction(gate.emit, gate.delay, outPayload, zone, actor)
      end
    end)
  end
  return gate
end

-- Añade un trigger o volumen de área:
-- spec = {
--   id, tag = "zone", shape = "rect"|"circle"|"unbound",
--   x1, y1, x2, y2 (rect) | x, y, radius (circle),
--   unbound = false,          -- Equivalente a Unreal Unbound / Unity Is Global
--   priority = 0,             -- Mayor prioridad prevalece al solaparse volúmenes
--   hysteresis = 0,           -- Margen anti-parpadeo al salir del borde
--   blendRadius = 0,          -- Distancia de transición suave (0..1) exterior al volumen
--   cooldown = 0,             -- Segundos mínimos entre activaciones
--   once = false,             -- Trigger de un solo uso (emboscadas, diálogos)
--   acceptTags = nil,         -- Tabla { player = true } o lista {"player"} (LayerMask)
--   filter = nil,             -- Predicado opcional function(actor) -> bool
--   enabled = true,
--   data = ...,
--   onEnter = fn(zone, actor), onStay = fn(zone, actor, dt, weight), onExit = fn(zone, actor)
-- }
function TriggerZone:add(spec)
  assert(spec and spec.id, "TriggerZone:add requiere un campo 'id'")
  local acceptMap = nil
  if type(spec.acceptTags) == "table" then
    acceptMap = {}
    for k, v in pairs(spec.acceptTags) do
      if type(k) == "number" then acceptMap[v] = true
      elseif v then acceptMap[k] = true end
    end
  end
  local shape = spec.unbound and "unbound" or (spec.shape or (spec.radius and "circle" or "rect"))
  local z = {
    id = spec.id,
    tag = spec.tag or "zone",
    shape = shape,
    unbound = (shape == "unbound" or spec.unbound == true),
    x1 = spec.x1, y1 = spec.y1, x2 = spec.x2, y2 = spec.y2,
    x = spec.x, y = spec.y, radius = spec.radius,
    priority = spec.priority or 0,
    hysteresis = spec.hysteresis or 0,
    blendRadius = max(0, spec.blendRadius or 0),
    cooldown = max(0, spec.cooldown or 0),
    once = spec.once == true,
    acceptTags = acceptMap,
    filter = spec.filter,
    enabled = spec.enabled ~= false,
    data = spec.data,
    onEnter = spec.onEnter,
    onStay = spec.onStay,
    onExit = spec.onExit,
    emitOnEnter = spec.emitOnEnter,
    emitOnExit = spec.emitOnExit,
    onEnterActions = spec.onEnterActions,
    onExitActions = spec.onExitActions,
  }
  self.zones[#self.zones + 1] = z
  table.sort(self.zones, function(a, b) return a.priority > b.priority end)
  return z
end

-- Distancia firmada exterior al volumen (0 si está dentro, >0 distancia en px al borde más cercano)
local function signedDistanceOutside(z, px, py)
  if z.unbound or z.shape == "unbound" then
    return 0
  elseif z.shape == "circle" then
    local dx, dy = px - z.x, py - z.y
    return max(0, sqrt(dx * dx + dy * dy) - z.radius)
  end
  local dx = max(z.x1 - px, 0, px - z.x2)
  local dy = max(z.y1 - py, 0, py - z.y2)
  return sqrt(dx * dx + dy * dy)
end

-- Peso continuo [0..1] del volumen en (px, py) considerando blendRadius (como PostProcessVolume)
function TriggerZone.volumeWeight(z, px, py)
  if not z.enabled then return 0 end
  local dist = signedDistanceOutside(z, px, py)
  if dist <= 0 then return 1 end
  if z.blendRadius > 0 and dist < z.blendRadius then
    local t = 1 - (dist / z.blendRadius)
    return t * t * (3 - 2 * t) -- smoothstep
  end
  return 0
end

local function actorMatches(z, actor, actorTag)
  if z.filter and not z.filter(actor) then return false end
  if z.acceptTags then
    local tag = actorTag or (type(actor) == "table" and actor.tag) or nil
    if not tag or not z.acceptTags[tag] then return false end
  end
  return true
end

-- Actualiza todos los triggers para un actor concreto (soporta múltiples actores independientes).
-- Dispara siempre onExit ANTES de onEnter para evitar solapamiento de efectos ambientales.
function TriggerZone:update(px, py, dt, actor, actorTag)
  dt = dt or 0
  local actorKey = actor or "__default__"
  local activeMap = self.activeByActor[actorKey]
  if not activeMap then
    activeMap = {}
    self.activeByActor[actorKey] = activeMap
    if actorKey == "__default__" or next(self.active) == nil then
      self.active = activeMap
    end
  end

  -- Reducir cooldowns activos
  for id, rem in pairs(self.cooldowns) do
    rem = rem - dt
    self.cooldowns[id] = (rem > 0) and rem or nil
  end

  local exited, entered, staying = {}, {}, {}

  for _, z in ipairs(self.zones) do
    local wasIn = activeMap[z.id] ~= nil
    local isIn = false
    local weight = 0
    if z.enabled and actorMatches(z, actor, actorTag) then
      local blocked = (z.once and self.triggered[z.id]) or (not wasIn and self.cooldowns[z.id] ~= nil)
      if not blocked then
        local margin = wasIn and z.hysteresis or 0
        local dist = signedDistanceOutside(z, px, py)
        isIn = (dist <= margin)
        weight = isIn and 1 or TriggerZone.volumeWeight(z, px, py)
      end
    end

    if wasIn and not isIn then
      activeMap[z.id] = nil
      exited[#exited + 1] = z
    elseif not wasIn and isIn then
      activeMap[z.id] = z
      if z.once then self.triggered[z.id] = true end
      if z.cooldown > 0 then self.cooldowns[z.id] = z.cooldown end
      entered[#entered + 1] = z
    elseif wasIn and isIn then
      staying[#staying + 1] = { z = z, weight = weight }
    end
  end

  -- 1. Primero salen las zonas abandonadas (limpia climas/efectos anteriores)
  for _, z in ipairs(exited) do
    if z.onExit then z.onExit(z, actor) end
    fireDeclarative(self, z.emitOnExit, z.onExitActions, z, actor)
  end
  -- 2. Luego entran las nuevas zonas
  for _, z in ipairs(entered) do
    if z.onEnter then z.onEnter(z, actor) end
    fireDeclarative(self, z.emitOnEnter, z.onEnterActions, z, actor)
  end
  -- 3. Finalmente onStay para las zonas activas
  for _, st in ipairs(staying) do
    if st.z.onStay then st.z.onStay(st.z, actor, dt, st.weight) end
  end

  -- 4. Procesar acciones diferidas (secuencias con delay)
  if #self.pendingActions > 0 then
    local ready, nextQueue = {}, {}
    for _, act in ipairs(self.pendingActions) do
      act.remaining = act.remaining - dt
      if act.remaining <= 0 then
        ready[#ready + 1] = act
      else
        nextQueue[#nextQueue + 1] = act
      end
    end
    self.pendingActions = nextQueue
    for _, act in ipairs(ready) do
      self:emit(act.event, act.payload, act.zone, act.actor)
    end
  end
end

-- Evalúa la pila de volúmenes activos con peso > 0 en (px, py), ordenados de menor a mayor prioridad
-- (exactamente como PostProcessVolume en Unreal / VolumeStack en Unity URP).
function TriggerZone:evaluateVolumeStack(px, py, tag)
  local stack = {}
  for _, z in ipairs(self.zones) do
    if z.enabled and (not tag or z.tag == tag) then
      local w = TriggerZone.volumeWeight(z, px, py)
      if w > 0 then
        stack[#stack + 1] = { zone = z, weight = w, priority = z.priority }
      end
    end
  end
  -- Menor prioridad primero para poder hacer lerp secuencial hasta la mayor prioridad
  table.sort(stack, function(a, b) return a.priority < b.priority end)
  return stack
end

-- Devuelve la zona activa de mayor prioridad para una etiqueta (ej. "biome")
function TriggerZone:getActiveByTag(tag, actor)
  local activeMap = actor and self.activeByActor[actor] or self.active
  local best = nil
  for _, z in pairs(activeMap or {}) do
    if (not tag or z.tag == tag) and (not best or z.priority > best.priority) then
      best = z
    end
  end
  return best
end

-- Limpia todas las zonas disparando onExit en las activas (ideal al cambiar de nivel)
function TriggerZone:clear(actor)
  for aKey, activeMap in pairs(self.activeByActor) do
    local aObj = (aKey == "__default__") and actor or aKey
    for _, z in pairs(activeMap) do
      if z.onExit then z.onExit(z, aObj) end
    end
  end
  self.zones = {}
  self.active = {}
  self.activeByActor = {}
  self.triggered = {}
  self.cooldowns = {}
  self.listeners = {}
  self.pendingActions = {}
  self.gates = {}
end

function TriggerZone:drawDebug(camera)
  if not camera then return end
  local g = evol.graphics
  local zoom = camera.zoom or 1
  g.push("all")
  g.setLineWidth(1.5)
  for _, z in ipairs(self.zones) do
    if not z.unbound then
      local isOn = self.active[z.id] ~= nil
      g.setColor(isOn and 0.25 or 0.95, isOn and 0.95 or 0.72, isOn and 0.55 or 0.25, 0.78)
      if z.shape == "circle" then
        local sx, sy = camera:toScreen(z.x, z.y)
        g.circle("line", sx, sy, z.radius * zoom)
        if z.blendRadius > 0 then
          g.setColor(0.40, 0.78, 1.0, 0.35)
          g.circle("line", sx, sy, (z.radius + z.blendRadius) * zoom)
        end
      else
        local sx1, sy1 = camera:toScreen(z.x1, z.y1)
        local sx2, sy2 = camera:toScreen(z.x2, z.y2)
        g.rectangle("line", sx1, sy1, sx2 - sx1, sy2 - sy1)
        if z.blendRadius > 0 then
          local br = z.blendRadius * zoom
          g.setColor(0.40, 0.78, 1.0, 0.35)
          g.rectangle("line", sx1 - br, sy1 - br, (sx2 - sx1) + br * 2, (sy2 - sy1) + br * 2)
        end
      end
    end
  end
  g.pop()
end

return TriggerZone
