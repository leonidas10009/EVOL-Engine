-- EVOL Engine — Geometría y Colisiones 2D para Mecánicas Interactivas
-- Módulo puro sin estado: AABB, Círculo-AABB, Raycast contra rectángulos/segmentos y Línea de Visión.

local Geometry = {}

local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max

function Geometry.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function Geometry.dist(x1, y1, x2, y2)
  local dx, dy = x2 - x1, y2 - y1
  return sqrt(dx * dx + dy * dy)
end

function Geometry.pointInRect(px, py, r)
  return px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h
end

function Geometry.rectOverlap(a, b)
  return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

-- Resuelve colisión círculo (cx, cy, radius) contra rectángulo sólido r {x, y, w, h}.
-- Devuelve nx, ny, hit, hitNx, hitNy.
function Geometry.resolveCircleRect(cx, cy, radius, r)
  local closestX = Geometry.clamp(cx, r.x, r.x + r.w)
  local closestY = Geometry.clamp(cy, r.y, r.y + r.h)
  local dx = cx - closestX
  local dy = cy - closestY
  local d2 = dx * dx + dy * dy
  if d2 >= radius * radius then
    return cx, cy, false, 0, 0
  end
  if d2 > 1e-8 then
    local d = sqrt(d2)
    local nx, ny = dx / d, dy / d
    local push = radius - d
    return cx + nx * push, cy + ny * push, true, nx, ny
  end
  local leftPen  = (cx - r.x) + radius
  local rightPen = (r.x + r.w - cx) + radius
  local topPen   = (cy - r.y) + radius
  local botPen   = (r.y + r.h - cy) + radius
  local m = min(leftPen, rightPen, topPen, botPen)
  if m == leftPen then return r.x - radius, cy, true, -1, 0
  elseif m == rightPen then return r.x + r.w + radius, cy, true, 1, 0
  elseif m == topPen then return cx, r.y - radius, true, 0, -1
  else return cx, r.y + r.h + radius, true, 0, 1
  end
end

-- Intersección Rayo (ox, oy, dx, dy) con AABB r {x, y, w, h}. Devuelve t, nx, ny o nil.
function Geometry.raycastRect(ox, oy, dx, dy, r, maxDist)
  local tmin, tmax = 0, maxDist or 2000
  local nx, ny = 0, 0

  if abs(dx) < 1e-8 then
    if ox < r.x or ox > r.x + r.w then return nil end
  else
    local invD = 1 / dx
    local t1 = (r.x - ox) * invD
    local t2 = (r.x + r.w - ox) * invD
    local s = -1
    if t1 > t2 then t1, t2 = t2, t1; s = 1 end
    if t1 > tmin then tmin = t1; nx, ny = s, 0 end
    if t2 < tmax then tmax = t2 end
    if tmin > tmax then return nil end
  end

  if abs(dy) < 1e-8 then
    if oy < r.y or oy > r.y + r.h then return nil end
  else
    local invD = 1 / dy
    local t1 = (r.y - oy) * invD
    local t2 = (r.y + r.h - oy) * invD
    local s = -1
    if t1 > t2 then t1, t2 = t2, t1; s = 1 end
    if t1 > tmin then tmin = t1; nx, ny = 0, s end
    if t2 < tmax then tmax = t2 end
    if tmin > tmax then return nil end
  end

  if tmin < 0 or tmin > (maxDist or 2000) then return nil end
  return tmin, nx, ny
end

-- Intersección Rayo con segmento (x1, y1)-(x2, y2). Devuelve t, hitX, hitY, nx, ny o nil.
function Geometry.raycastSegment(ox, oy, dx, dy, x1, y1, x2, y2, maxDist)
  local sx, sy = x2 - x1, y2 - y1
  local denom = dx * sy - dy * sx
  if abs(denom) < 1e-8 then return nil end
  local qpx, qpy = x1 - ox, y1 - oy
  local t = (qpx * sy - qpy * sx) / denom
  local u = (qpx * dy - qpy * dx) / denom
  if t > 0.5 and t <= (maxDist or 2000) and u >= 0 and u <= 1 then
    local len = sqrt(sx * sx + sy * sy)
    if len < 1e-6 then return nil end
    local nx, ny = -sy / len, sx / len
    if dx * nx + dy * ny > 0 then nx, ny = -nx, -ny end
    return t, ox + dx * t, oy + dy * t, nx, ny
  end
  return nil
end

-- Comprueba línea de visión directa entre dos puntos contra muros y puertas cerradas.
function Geometry.hasLineOfSight(x1, y1, x2, y2, walls, doors)
  local dx, dy = x2 - x1, y2 - y1
  local d = sqrt(dx * dx + dy * dy)
  if d < 1e-4 then return true end
  dx, dy = dx / d, dy / d
  for _, w in ipairs(walls or {}) do
    local t = Geometry.raycastRect(x1, y1, dx, dy, w, d)
    if t and t < d - 2 then return false end
  end
  for _, dr in ipairs(doors or {}) do
    if not dr.open then
      local t = Geometry.raycastRect(x1, y1, dx, dy, dr, d)
      if t and t < d - 2 then return false end
    end
  end
  return true
end

return Geometry
