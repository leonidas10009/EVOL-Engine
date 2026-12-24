-- Escena 2-D con una rejilla espacial para frustum culling y consultas de colisión.
-- Las entidades estáticas viven en la rejilla; las dinámicas se filtran aparte.
local Scene = {}
Scene.__index = Scene

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi else return v end
end

function Scene.new(opts)
  opts = opts or {}
  return setmetatable({
    width = opts.width or 0,
    height = opts.height or 0,
    cellSize = opts.cellSize or 256,
    cells = {},       -- cells[cx][cy] = lista de entidades
    dynamics = {},
    staticCount = 0,
    nextId = 1,
    _stamp = 0,
  }, Scene)
end

local function cellRange(minV, maxV, cellSize)
  return math.floor(minV / cellSize), math.floor(maxV / cellSize)
end

function Scene:insertIntoGrid(e)
  local cs = self.cellSize
  local half = e.boundRadius
  -- La célula de colisión puede estar desplazada respecto al centro del sprite
  -- (p. ej. la base de un árbol), así que la inserción cubre también ese círculo.
  local reach = math.max(half, e.collisionRadius + math.abs(e.collisionOffsetY or 0) + 8)
  local cx0, cx1 = cellRange(e.x - half, e.x + half, cs)
  local cy0, cy1 = cellRange(e.y - half, e.y + reach, cs)
  for cx = cx0, cx1 do
    local col = self.cells[cx]
    if not col then col = {}; self.cells[cx] = col end
    for cy = cy0, cy1 do
      local cell = col[cy]
      if not cell then cell = {}; col[cy] = cell end
      cell[#cell + 1] = e
    end
  end
  e._inGrid = true
end

--- Añade una entidad. Campos: material, x, y, layer, scale, rotation, color,
--- emissionColor, dynamic, solid, collisionRadius.
function Scene:add(entity)
  assert(entity and entity.material, "La entidad necesita un material")
  local m = entity.material
  local scale = entity.scale or 1
  entity.scale = scale
  entity.rotation = entity.rotation or 0
  entity.layer = entity.layer or 1
  entity.dynamic = entity.dynamic or false
  entity.solid = entity.solid or false
  entity.id = self.nextId
  self.nextId = self.nextId + 1
  local w = m.width * scale
  local h = m.height * scale
  entity.boundRadius = entity.boundRadius or (0.5 * math.sqrt(w * w + h * h))
  entity.collisionRadius = entity.collisionRadius or (math.min(w, h) * 0.3)

  if entity.dynamic then
    self.dynamics[#self.dynamics + 1] = entity
  else
    self:insertIntoGrid(entity)
    self.staticCount = self.staticCount + 1
  end
  return entity
end

local function circleIntersectsRect(ex, ey, r, bx, by, bw, bh)
  local nx = clamp(ex, bx, bx + bw)
  local ny = clamp(ey, by, by + bh)
  local dx, dy = ex - nx, ey - ny
  return dx * dx + dy * dy <= r * r
end

--- Devuelve las entidades visibles dentro de bounds = { x, y, w, h }.
-- `out` se reutiliza para evitar asignaciones por frame.
function Scene:collectVisible(bounds, out)
  out = out or {}
  for i = #out, 1, -1 do out[i] = nil end

  local bx, by, bw, bh = bounds.x, bounds.y, bounds.w, bounds.h
  local cs = self.cellSize
  local cx0, cx1 = cellRange(bx, bx + bw, cs)
  local cy0, cy1 = cellRange(by, by + bh, cs)
  self._stamp = self._stamp + 1
  local stamp = self._stamp

  for cx = cx0, cx1 do
    local col = self.cells[cx]
    if col then
      for cy = cy0, cy1 do
        local cell = col[cy]
        if cell then
          for i = 1, #cell do
            local e = cell[i]
            if e._stamp ~= stamp then
              e._stamp = stamp
              if circleIntersectsRect(e.x, e.y, e.boundRadius, bx, by, bw, bh) then
                out[#out + 1] = e
              end
            end
          end
        end
      end
    end
  end

  for i = 1, #self.dynamics do
    local e = self.dynamics[i]
    if e._stamp ~= stamp then
      e._stamp = stamp
      if circleIntersectsRect(e.x, e.y, e.boundRadius, bx, by, bw, bh) then
        out[#out + 1] = e
      end
    end
  end

  return out
end

--- Devuelve las entidades sólidas cuyo círculo de colisión solapa (x, y, radius).
function Scene:queryCircle(x, y, radius, out)
  out = out or {}
  for i = #out, 1, -1 do out[i] = nil end

  local cs = self.cellSize
  local cx0, cx1 = cellRange(x - radius, x + radius, cs)
  local cy0, cy1 = cellRange(y - radius, y + radius, cs)
  self._stamp = self._stamp + 1
  local stamp = self._stamp

  for cx = cx0, cx1 do
    local col = self.cells[cx]
    if col then
      for cy = cy0, cy1 do
        local cell = col[cy]
        if cell then
          for i = 1, #cell do
            local e = cell[i]
            if e.solid and e._stamp ~= stamp then
              e._stamp = stamp
              local dx, dy = e.x - x, (e.y + (e.collisionOffsetY or 0)) - y
              local rr = e.collisionRadius + radius
              if dx * dx + dy * dy <= rr * rr then
                out[#out + 1] = e
              end
            end
          end
        end
      end
    end
  end
  return out
end

--- Quita una entidad de la escena (dinámica o estática). Devuelve true si estaba.
function Scene:remove(e)
  if not e then return false end
  if e.dynamic then
    local dyn = self.dynamics
    for i = #dyn, 1, -1 do
      if dyn[i] == e then
        table.remove(dyn, i)
        return true
      end
    end
    return false
  end
  if not e._inGrid then return false end
  local cs = self.cellSize
  local half = e.boundRadius
  local reach = math.max(half, e.collisionRadius + math.abs(e.collisionOffsetY or 0) + 8)
  local cx0, cx1 = cellRange(e.x - half, e.x + half, cs)
  local cy0, cy1 = cellRange(e.y - half, e.y + reach, cs)
  for cx = cx0, cx1 do
    local col = self.cells[cx]
    if col then
      for cy = cy0, cy1 do
        local cell = col[cy]
        if cell then
          for i = #cell, 1, -1 do
            if cell[i] == e then table.remove(cell, i) end
          end
        end
      end
    end
  end
  e._inGrid = false
  self.staticCount = self.staticCount - 1
  return true
end

--- Vincula `child` como hijo de `parent` (o lo desemparenta si `parent == nil`).
function Scene:setParent(child, parent)
  if not child or child == parent then return false end
  if child.parent and child.parent.children then
    local list = child.parent.children
    for i = #list, 1, -1 do
      if list[i] == child then table.remove(list, i); break end
    end
  end
  child.parent = parent
  if parent then
    parent.children = parent.children or {}
    parent.children[#parent.children + 1] = child
  end
  return true
end

--- Mueve una entidad (estática o dinámica), actualiza su rejilla espacial y propaga el desplazamiento a sus hijos.
function Scene:move(e, nx, ny)
  if not e then return false end
  local dx, dy = nx - (e.x or 0), ny - (e.y or 0)
  if e.dynamic or not e._inGrid then
    e.x, e.y = nx, ny
  else
    self:remove(e)
    e.x, e.y = nx, ny
    self:insertIntoGrid(e)
    self.staticCount = self.staticCount + 1
  end
  if e.children and (dx ~= 0 or dy ~= 0) then
    for _, ch in ipairs(e.children) do
      if ch.x and ch.y then
        if ch.material or ch._inGrid ~= nil then
          self:move(ch, ch.x + dx, ch.y + dy)
        else
          ch.x, ch.y = ch.x + dx, ch.y + dy
        end
      end
    end
  end
  return true
end

function Scene:getEntityCount()
  return self.staticCount + #self.dynamics
end

return Scene
