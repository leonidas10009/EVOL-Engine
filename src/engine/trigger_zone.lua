-- Sistema reutilizable de Triggers / Volúmenes de Zona para EVOL Engine (similar a Unity Trigger2D / Unreal TriggerBox).
-- Soporta:
--   * Volúmenes rectangulares ("rect") y circulares ("circle")
--   * Eventos precisos: onEnter(zone, actor), onStay(zone, actor, dt), onExit(zone, actor)
--   * Histéresis configurable (evita parpadeos al caminar justo sobre el borde de una zona)
--   * Prioridad (permite zonas anidadas, ej. una sala segura o cámara de jefe dentro de un bioma)
--   * Triggers de un solo uso (once = true) para emboscadas, diálogos o eventos narrativos
local evol = require("src.engine.evol")
local TriggerZone = {}
TriggerZone.__index = TriggerZone

function TriggerZone.new()
  return setmetatable({
    zones = {},
    active = {},     -- id -> zone
    triggered = {},  -- id -> true (para once = true)
  }, TriggerZone)
end

-- Añade un trigger rectangular o circular:
-- spec = { id, tag, shape="rect"|"circle", x1, y1, x2, y2 (o x, y, radius),
--          priority=0, hysteresis=16, once=false, data=..., onEnter=fn, onStay=fn, onExit=fn }
function TriggerZone:add(spec)
  assert(spec and spec.id, "TriggerZone:add requiere un campo 'id'")
  local z = {
    id = spec.id,
    tag = spec.tag or "zone",
    shape = spec.shape or (spec.radius and "circle" or "rect"),
    x1 = spec.x1, y1 = spec.y1, x2 = spec.x2, y2 = spec.y2,
    x = spec.x, y = spec.y, radius = spec.radius,
    priority = spec.priority or 0,
    hysteresis = spec.hysteresis or 0,
    once = spec.once == true,
    enabled = spec.enabled ~= false,
    data = spec.data,
    onEnter = spec.onEnter,
    onStay = spec.onStay,
    onExit = spec.onExit,
  }
  self.zones[#self.zones + 1] = z
  table.sort(self.zones, function(a, b) return a.priority > b.priority end)
  return z
end

local function containsPoint(z, px, py, margin)
  margin = margin or 0
  if z.shape == "circle" then
    local dx, dy = px - z.x, py - z.y
    local r = math.max(0, z.radius + margin)
    return (dx * dx + dy * dy) <= (r * r)
  end
  return px >= (z.x1 - margin) and px <= (z.x2 + margin)
     and py >= (z.y1 - margin) and py <= (z.y2 + margin)
end

-- Actualiza todos los triggers para un actor en (px, py).
-- Dispara siempre onExit ANTES de onEnter para evitar solapamiento de efectos ambientales.
function TriggerZone:update(px, py, dt, actor)
  dt = dt or 0
  local exited, entered, staying = {}, {}, {}

  for _, z in ipairs(self.zones) do
    local wasIn = self.active[z.id] ~= nil
    local isIn = false
    if z.enabled and not (z.once and self.triggered[z.id]) then
      -- Si ya estaba dentro, aplicamos margen positivo de histéresis al salir para evitar rebotes
      isIn = containsPoint(z, px, py, wasIn and z.hysteresis or 0)
    end
    if wasIn and not isIn then
      self.active[z.id] = nil
      exited[#exited + 1] = z
    elseif not wasIn and isIn then
      self.active[z.id] = z
      if z.once then self.triggered[z.id] = true end
      entered[#entered + 1] = z
    elseif wasIn and isIn then
      staying[#staying + 1] = z
    end
  end

  -- 1. Primero salen las zonas abandonadas (limpia climas/efectos anteriores)
  for _, z in ipairs(exited) do
    if z.onExit then z.onExit(z, actor) end
  end
  -- 2. Luego entran las nuevas zonas
  for _, z in ipairs(entered) do
    if z.onEnter then z.onEnter(z, actor) end
  end
  -- 3. Finalmente onStay para las zonas activas
  for _, z in ipairs(staying) do
    if z.onStay then z.onStay(z, actor, dt) end
  end
end

-- Devuelve la zona activa de mayor prioridad para una etiqueta (ej. "biome")
function TriggerZone:getActiveByTag(tag)
  local best = nil
  for _, z in pairs(self.active) do
    if (not tag or z.tag == tag) and (not best or z.priority > best.priority) then
      best = z
    end
  end
  return best
end

-- Limpia todas las zonas disparando onExit en las activas (ideal al cambiar de nivel)
function TriggerZone:clear(actor)
  for _, z in pairs(self.active) do
    if z.onExit then z.onExit(z, actor) end
  end
  self.zones = {}
  self.active = {}
  self.triggered = {}
end

function TriggerZone:drawDebug(camera)
  if not camera then return end
  local g = evol.graphics
  g.push("all")
  g.setLineWidth(1.5)
  for _, z in ipairs(self.zones) do
    local isAct = self.active[z.id] ~= nil
    g.setColor(isAct and 0.25 or 0.90, isAct and 0.95 or 0.65, isAct and 0.55 or 0.25, isAct and 0.75 or 0.35)
    if z.shape == "circle" then
      local sx, sy = camera:toScreen(z.x, z.y)
      g.circle("line", sx, sy, z.radius * (camera.zoom or 1))
    else
      local x1, y1 = camera:toScreen(z.x1, z.y1)
      local x2, y2 = camera:toScreen(z.x2, z.y2)
      g.rectangle("line", x1, y1, x2 - x1, y2 - y1)
    end
  end
  g.pop()
end

return TriggerZone
