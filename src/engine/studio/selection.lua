-- EVOL Studio — Gestor de Multiselección, Ojo/Candado (Visibilidad/Bloqueo), Marquee Select y Snapping 2D
local Selection = {}
Selection.__index = Selection

Selection.SNAP_PRESETS = { 8, 16, 32, 64 }

function Selection.new(opts)
  opts = opts or {}
  return setmetatable({
    items = {},        -- Lista de { kind, idx, entity, key }
    byKey = {},        -- key -> true
    hidden = {},       -- key -> true (Oculto en Scene View)
    locked = {},       -- key -> true (Bloqueado para picking en Scene View)
    snapEnabled = opts.snapEnabled == true,
    snapSize = opts.snapSize or 32,
    snapAngleDeg = opts.snapAngleDeg or 15,
    marquee = nil,     -- { x1, y1, x2, y2, additive }
  }, Selection)
end

function Selection.makeKey(kind, idx, entity)
  if kind == "entity" and entity then
    return "entity:" .. tostring(entity.id or tostring(entity))
  end
  return tostring(kind or "none") .. ":" .. tostring(idx or 1)
end

function Selection:clear()
  self.items = {}
  self.byKey = {}
end

function Selection:count()
  return #self.items
end

function Selection:isSelected(kind, idx, entity)
  return self.byKey[Selection.makeKey(kind, idx, entity)] == true
end

function Selection:setSingle(kind, idx, entity)
  self:clear()
  if kind then
    self:add(kind, idx, entity)
  end
end

function Selection:add(kind, idx, entity)
  local key = Selection.makeKey(kind, idx, entity)
  if self.byKey[key] then return false end
  self.byKey[key] = true
  self.items[#self.items + 1] = { kind = kind, idx = idx, entity = entity, key = key }
  return true
end

function Selection:toggle(kind, idx, entity)
  local key = Selection.makeKey(kind, idx, entity)
  if self.byKey[key] then
    self.byKey[key] = nil
    for i = #self.items, 1, -1 do
      if self.items[i].key == key then
        table.remove(self.items, i)
        break
      end
    end
    return false
  else
    self:add(kind, idx, entity)
    return true
  end
end

-- === Visibilidad (Ojo) y Bloqueo (Candado) ===

function Selection:isHidden(kind, idx, entity)
  return self.hidden[Selection.makeKey(kind, idx, entity)] == true
end

function Selection:toggleHidden(kind, idx, entity)
  local key = Selection.makeKey(kind, idx, entity)
  self.hidden[key] = not self.hidden[key] or nil
  return self.hidden[key] == true
end

function Selection:isLocked(kind, idx, entity)
  return self.locked[Selection.makeKey(kind, idx, entity)] == true
end

function Selection:toggleLocked(kind, idx, entity)
  local key = Selection.makeKey(kind, idx, entity)
  self.locked[key] = not self.locked[key] or nil
  return self.locked[key] == true
end

function Selection:isPickable(kind, idx, entity)
  local key = Selection.makeKey(kind, idx, entity)
  return not self.hidden[key] and not self.locked[key]
end

-- === Snapping a Rejilla y Ángulo ===

function Selection:cycleSnapSize()
  local presets = Selection.SNAP_PRESETS
  for i, v in ipairs(presets) do
    if v == self.snapSize then
      self.snapSize = presets[(i % #presets) + 1]
      return self.snapSize
    end
  end
  self.snapSize = presets[1]
  return self.snapSize
end

function Selection:snapPos(wx, wy, forceSnap)
  if not (forceSnap or self.snapEnabled) then
    return wx, wy
  end
  local s = math.max(1, self.snapSize or 32)
  return math.floor(wx / s + 0.5) * s, math.floor(wy / s + 0.5) * s
end

function Selection:snapAngle(rad, forceSnap)
  if not (forceSnap or self.snapEnabled) then
    return rad
  end
  local step = math.rad(self.snapAngleDeg or 15)
  return math.floor(rad / step + 0.5) * step
end

-- === Marquee / Box Select ===

function Selection:beginMarquee(sx, sy, additive)
  self.marquee = { x1 = sx, y1 = sy, x2 = sx, y2 = sy, additive = additive == true }
end

function Selection:updateMarquee(sx, sy)
  if not self.marquee then return false end
  self.marquee.x2 = sx
  self.marquee.y2 = sy
  return true
end

function Selection:getMarqueeRect()
  local m = self.marquee
  if not m then return nil end
  local x = math.min(m.x1, m.x2)
  local y = math.min(m.y1, m.y2)
  local w = math.abs(m.x2 - m.x1)
  local h = math.abs(m.y2 - m.y1)
  return x, y, w, h
end

function Selection:endMarquee()
  local m = self.marquee
  self.marquee = nil
  if not m then return nil end
  local x = math.min(m.x1, m.x2)
  local y = math.min(m.y1, m.y2)
  local w = math.abs(m.x2 - m.x1)
  local h = math.abs(m.y2 - m.y1)
  if w < 4 and h < 4 then return nil end
  return { x = x, y = y, w = w, h = h, additive = m.additive }
end

-- === Filtro de Búsqueda en Hierarchy (soporta texto libre y prefijo t:tipo) ===

function Selection.matchesSearch(query, name, kind)
  if not query or query == "" then return true end
  local q = query:lower():match("^%s*(.-)%s*$")
  if q == "" then return true end
  local typeFilter = q:match("^t:([%w_%-]+)$")
  if typeFilter then
    local k = tostring(kind or ""):lower()
    if typeFilter == "luz" or typeFilter == "light2d" then typeFilter = "light" end
    if typeFilter == "enemigo" then typeFilter = "enemy" end
    if typeFilter == "jugador" then typeFilter = "player" end
    if typeFilter == "camara" or typeFilter == "cam" then typeFilter = "camera" end
    return k:find(typeFilter, 1, true) ~= nil
  end
  local n = tostring(name or ""):lower()
  return n:find(q, 1, true) ~= nil
end

return Selection
