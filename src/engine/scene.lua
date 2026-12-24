-- Escena 2-D con rejilla espacial para frustum culling y colisiones 2D (Box, Circle, Capsule, Trigger y Composite).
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

--- Devuelve la extensión del collider en X/Y para indexar correctamente en la rejilla espacial.
local function colliderReach(e)
  local half = e.boundRadius or 0
  local c2 = e.collider2D
  if c2 then
    local ox = math.abs(c2.offsetX or 0)
    local oy = math.abs(c2.offsetY or 0)
    if c2.kind == "box" or c2.kind == "capsule" then
      local rx = math.max(half, ox + (c2.w or 32) * 0.5 + 8)
      local ry = math.max(half, oy + (c2.h or 32) * 0.5 + 8)
      return rx, ry
    else
      local r = (c2.radius or e.collisionRadius or 16) + 8
      return math.max(half, ox + r), math.max(half, oy + r)
    end
  end
  local r = (e.collisionRadius or 0) + math.abs(e.collisionOffsetY or 0) + 8
  return half, math.max(half, r)
end

function Scene:insertIntoGrid(e)
  local cs = self.cellSize
  local rx, ry = colliderReach(e)
  local cx0, cx1 = cellRange(e.x - rx, e.x + rx, cs)
  local cy0, cy1 = cellRange(e.y - ry, e.y + ry, cs)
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
  e._gridRx, e._gridRy = rx, ry
end

--- Añade una entidad. Campos: material, x, y, layer, scale, rotation, color,
--- emissionColor, dynamic, solid, collisionRadius, collider2D.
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

--- Punto más cercano en un segmento (ax, ay)-(bx, by) respecto a (px, py).
local function closestPointOnSegment(px, py, ax, ay, bx, by)
  local vx, vy = bx - ax, by - ay
  local len2 = vx * vx + vy * vy
  if len2 <= 1e-8 then return ax, ay end
  local t = clamp(((px - ax) * vx + (py - ay) * vy) / len2, 0, 1)
  return ax + vx * t, ay + vy * t
end

--- Comprueba intersección exacta de un círculo (x, y, radius) contra el collider de la entidad `e` (Box, Capsule o Circle).
function Scene.circleIntersectsEntity(x, y, radius, e)
  local c2 = e.collider2D
  if c2 then
    local cx = e.x + (c2.offsetX or 0)
    local cy = e.y + (c2.offsetY or 0)
    if c2.kind == "box" then
      local hw = (c2.w or 32) * 0.5
      local hh = (c2.h or 32) * 0.5
      return circleIntersectsRect(x, y, radius, cx - hw, cy - hh, hw * 2, hh * 2)
    elseif c2.kind == "capsule" then
      local w = c2.w or 28
      local h = c2.h or 44
      local horiz = (c2.direction == "horizontal") or (c2.direction == nil and w > h)
      if horiz then
        local capR = math.min(h * 0.5, w * 0.5)
        local halfSeg = math.max(0, w * 0.5 - capR)
        local qx, qy = closestPointOnSegment(x, y, cx - halfSeg, cy, cx + halfSeg, cy)
        local dx, dy = x - qx, y - qy
        local rr = capR + radius
        return dx * dx + dy * dy <= rr * rr
      else
        local capR = math.min(w * 0.5, h * 0.5)
        local halfSeg = math.max(0, h * 0.5 - capR)
        local qx, qy = closestPointOnSegment(x, y, cx, cy - halfSeg, cx, cy + halfSeg)
        local dx, dy = x - qx, y - qy
        local rr = capR + radius
        return dx * dx + dy * dy <= rr * rr
      end
    else
      local r = c2.radius or e.collisionRadius or 16
      local dx, dy = cx - x, cy - y
      local rr = r + radius
      return dx * dx + dy * dy <= rr * rr
    end
  end
  local dx, dy = e.x - x, (e.y + (e.collisionOffsetY or 0)) - y
  local rr = (e.collisionRadius or 0) + radius
  return dx * dx + dy * dy <= rr * rr
end

--- Empuja un círculo (x, y, radius) fuera del collider de `e` (MTV mínimo exacto para Box, Capsule y Circle).
local function pushCircleOutOfEntity(x, y, radius, e)
  local c2 = e.collider2D
  if c2 then
    local cx = e.x + (c2.offsetX or 0)
    local cy = e.y + (c2.offsetY or 0)
    if c2.kind == "box" then
      local hw = (c2.w or 32) * 0.5
      local hh = (c2.h or 32) * 0.5
      local minX, maxX = cx - hw, cx + hw
      local minY, maxY = cy - hh, cy + hh
      local nx = clamp(x, minX, maxX)
      local ny = clamp(y, minY, maxY)
      local dx, dy = x - nx, y - ny
      local d2 = dx * dx + dy * dy
      if d2 >= radius * radius then return x, y, false end
      if d2 > 1e-8 then
        local d = math.sqrt(d2)
        local push = radius - d
        return x + (dx / d) * push, y + (dy / d) * push, true
      end
      -- Centro dentro de la caja: expulsar por la cara más cercana
      local dl, dr = math.abs(x - minX), math.abs(maxX - x)
      local dt, db = math.abs(y - minY), math.abs(maxY - y)
      local m = math.min(dl, dr, dt, db)
      if m == dl then return minX - radius, y, true
      elseif m == dr then return maxX + radius, y, true
      elseif m == dt then return x, minY - radius, true
      else return x, maxY + radius, true
      end
    elseif c2.kind == "capsule" then
      local w = c2.w or 28
      local h = c2.h or 44
      local horiz = (c2.direction == "horizontal") or (c2.direction == nil and w > h)
      local capR, ax, ay, bx, by
      if horiz then
        capR = math.min(h * 0.5, w * 0.5)
        local halfSeg = math.max(0, w * 0.5 - capR)
        ax, ay, bx, by = cx - halfSeg, cy, cx + halfSeg, cy
      else
        capR = math.min(w * 0.5, h * 0.5)
        local halfSeg = math.max(0, h * 0.5 - capR)
        ax, ay, bx, by = cx, cy - halfSeg, cx, cy + halfSeg
      end
      local qx, qy = closestPointOnSegment(x, y, ax, ay, bx, by)
      local dx, dy = x - qx, y - qy
      local d2 = dx * dx + dy * dy
      local minD = capR + radius
      if d2 >= minD * minD then return x, y, false end
      local d = math.sqrt(d2)
      if d < 1e-6 then dx, dy, d = 0, 1, 1 end
      local push = minD - d
      return x + (dx / d) * push, y + (dy / d) * push, true
    else
      local r = c2.radius or e.collisionRadius or 16
      local dx, dy = x - cx, y - cy
      local d2 = dx * dx + dy * dy
      local minD = r + radius
      if d2 >= minD * minD then return x, y, false end
      local d = math.sqrt(d2)
      if d < 1e-6 then dx, dy, d = 0, 1, 1 end
      local push = minD - d
      return x + (dx / d) * push, y + (dy / d) * push, true
    end
  end
  local ex, ey = e.x, e.y + (e.collisionOffsetY or 0)
  local dx, dy = x - ex, y - ey
  local d2 = dx * dx + dy * dy
  local minD = (e.collisionRadius or 0) + radius
  if d2 >= minD * minD then return x, y, false end
  local d = math.sqrt(d2)
  if d < 1e-6 then dx, dy, d = 0, 1, 1 end
  local push = minD - d
  return x + (dx / d) * push, y + (dy / d) * push, true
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

--- Devuelve las entidades sólidas cuyo collider (Box, Capsule o Circle) solapa (x, y, radius).
--- Por defecto omite triggers (`collider2D.isTrigger == true`) salvo que `opts.includeTriggers` sea true.
function Scene:queryCircle(x, y, radius, out, opts)
  out = out or {}
  for i = #out, 1, -1 do out[i] = nil end

  local includeTriggers = opts and opts.includeTriggers == true
  local onlyTriggers = opts and opts.onlyTriggers == true
  local cs = self.cellSize
  local pad = radius + 64
  local cx0, cx1 = cellRange(x - pad, x + pad, cs)
  local cy0, cy1 = cellRange(y - pad, y + pad, cs)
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
              local isTrig = e.collider2D and e.collider2D.isTrigger == true
              local pass = (onlyTriggers and isTrig) or (not onlyTriggers and (includeTriggers or not isTrig))
              if pass and Scene.circleIntersectsEntity(x, y, radius, e) then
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

--- Consulta únicamente entidades con `collider2D.isTrigger == true`.
function Scene:queryTriggers(x, y, radius, out)
  return self:queryCircle(x, y, radius, out, { onlyTriggers = true })
end

--- Resuelve la posición de un círculo (x, y, radius) contra todos los colliders sólidos (deslizamiento suave).
function Scene:resolveCircle(x, y, radius, outHits)
  local hits = outHits or {}
  local collided = false
  for _ = 1, 2 do
    self:queryCircle(x, y, radius, hits)
    for i = 1, #hits do
      local nx, ny, hit = pushCircleOutOfEntity(x, y, radius, hits[i])
      if hit then
        x, y, collided = nx, ny, true
      end
    end
  end
  return x, y, collided
end

--- CompositeCollider2D: fusiona cajas sólidas contiguas/solapadas en rectángulos continuos sin costuras.
function Scene.buildCompositeBoxes(entities, tolerance)
  local tol = tolerance or 4
  local boxes = {}
  for _, e in ipairs(entities or {}) do
    local c2 = e.collider2D
    if e.solid and c2 and c2.kind == "box" and not c2.isTrigger then
      local cx = e.x + (c2.offsetX or 0)
      local cy = e.y + (c2.offsetY or 0)
      local w, h = c2.w or 32, c2.h or 32
      boxes[#boxes + 1] = { x1 = cx - w * 0.5, y1 = cy - h * 0.5, x2 = cx + w * 0.5, y2 = cy + h * 0.5, count = 1 }
    end
  end
  if #boxes <= 1 then
    local out = {}
    for _, b in ipairs(boxes) do
      out[#out + 1] = { x = b.x1, y = b.y1, w = b.x2 - b.x1, h = b.y2 - b.y1, count = b.count }
    end
    return out
  end

  -- Pase 1: fusión horizontal de cajas alineadas en Y con misma altura
  table.sort(boxes, function(a, b)
    if math.abs(a.y1 - b.y1) > tol then return a.y1 < b.y1 end
    return a.x1 < b.x1
  end)
  local horiz = {}
  for _, b in ipairs(boxes) do
    local prev = horiz[#horiz]
    if prev and math.abs(prev.y1 - b.y1) <= tol and math.abs(prev.y2 - b.y2) <= tol and b.x1 <= prev.x2 + tol then
      prev.x2 = math.max(prev.x2, b.x2)
      prev.count = prev.count + b.count
    else
      horiz[#horiz + 1] = b
    end
  end

  -- Pase 2: fusión vertical de cajas alineadas en X con mismo ancho
  table.sort(horiz, function(a, b)
    if math.abs(a.x1 - b.x1) > tol then return a.x1 < b.x1 end
    return a.y1 < b.y1
  end)
  local merged = {}
  for _, b in ipairs(horiz) do
    local prev = merged[#merged]
    if prev and math.abs(prev.x1 - b.x1) <= tol and math.abs(prev.x2 - b.x2) <= tol and b.y1 <= prev.y2 + tol then
      prev.y2 = math.max(prev.y2, b.y2)
      prev.count = prev.count + b.count
    else
      merged[#merged + 1] = b
    end
  end

  local out = {}
  for _, b in ipairs(merged) do
    out[#out + 1] = { x = b.x1, y = b.y1, w = b.x2 - b.x1, h = b.y2 - b.y1, count = b.count }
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
  local rx = e._gridRx or e.boundRadius
  local ry = e._gridRy or math.max(e.boundRadius, (e.collisionRadius or 0) + math.abs(e.collisionOffsetY or 0) + 8)
  local cx0, cx1 = cellRange(e.x - rx, e.x + rx, cs)
  local cy0, cy1 = cellRange(e.y - ry, e.y + ry, cs)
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
