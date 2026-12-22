-- Utilidades de generación procedural: ruido, formas y construcción de materiales.
local Materials = require("src.engine.materials")

local P = {}

local floor = math.floor
local abs, sqrt, sin, cos, min, max = math.abs, math.sqrt, math.sin, math.cos, math.min, math.max
local pi = math.pi
P.pi = pi
P.floor = floor
P.abs = abs
P.sqrt = sqrt
P.sin = sin
P.cos = cos
P.min = min
P.max = max

local function clamp(x, a, b)
  if x < a then return a elseif x > b then return b else return x end
end
local function clamp01(x)
  if x < 0 then return 0 elseif x > 1 then return 1 else return x end
end
local function lerp(a, b, t) return a + (b - a) * t end
local function smooth(t)
  t = clamp01(t)
  return t * t * (3 - 2 * t)
end
local function sstep(a, b, x)
  if a == b then return x >= b and 1 or 0 end
  return smooth((x - a) / (b - a))
end
P.clamp, P.clamp01, P.lerp, P.smooth, P.sstep = clamp, clamp01, lerp, smooth, sstep

-- Ruido de valor determinista (no periódico).
local function hash2(ix, iy, seed)
  local n = sin(ix * 127.1 + iy * 311.7 + (seed or 0) * 74.7) * 43758.5453123
  return n - floor(n)
end
P.hash2 = hash2

local function noise(x, y, seed)
  local ix, iy = floor(x), floor(y)
  local tx, ty = smooth(x - ix), smooth(y - iy)
  local a, b = hash2(ix, iy, seed), hash2(ix + 1, iy, seed)
  local c, d = hash2(ix, iy + 1, seed), hash2(ix + 1, iy + 1, seed)
  return lerp(lerp(a, b, tx), lerp(c, d, tx), ty)
end
P.noise = noise

local function fbm(x, y, seed, octaves)
  local sum, amp, tot = 0, 1, 0
  for o = 1, octaves or 3 do
    sum = sum + amp * noise(x, y, seed + o * 19.7)
    tot = tot + amp
    amp = amp * 0.5
    x, y = x * 2.03, y * 2.03
  end
  return sum / tot
end
P.fbm = fbm

-- Ruido de valor periódico: u, v en [0,1), periodo freq. Ideal para texturas que repiten.
local function tileNoise(u, v, freq, seed)
  local fx, fy = u * freq, v * freq
  local ix, iy = floor(fx), floor(fy)
  local tx, ty = smooth(fx - ix), smooth(fy - iy)
  local function h(ax, ay)
    ax = ((ax % freq) + freq) % freq
    ay = ((ay % freq) + freq) % freq
    return hash2(ax, ay, seed)
  end
  local a, b = h(ix, iy), h(ix + 1, iy)
  local c, d = h(ix, iy + 1), h(ix + 1, iy + 1)
  return lerp(lerp(a, b, tx), lerp(c, d, tx), ty)
end
P.tileNoise = tileNoise

local function tileFbm(u, v, freq, seed, octaves)
  local sum, amp, tot, f = 0, 1, 0, freq
  for o = 1, octaves or 3 do
    sum = sum + amp * tileNoise(u, v, f, seed + o * 17.3)
    tot = tot + amp
    amp = amp * 0.5
    f = f * 2
  end
  return sum / tot
end
P.tileFbm = tileFbm

-- Voronoi (celdas de Worley) periódico con jitter; devuelve F1, F2 e id de celda.
local function worleyTile(u, v, cells, seed)
  local px, py = u * cells, v * cells
  local cx, cy = floor(px), floor(py)
  local f1, f2, id = math.huge, math.huge, 0
  for oy = -1, 1 do
    for ox = -1, 1 do
      local gx, gy = cx + ox, cy + oy
      local wx, wy = ((gx % cells) + cells) % cells, ((gy % cells) + cells) % cells
      local fx = gx + 0.16 + 0.68 * hash2(wx, wy, seed)
      local fy = gy + 0.16 + 0.68 * hash2(wx, wy, seed + 11.3)
      local dx, dy = fx - px, fy - py
      local d = sqrt(dx * dx + dy * dy)
      if d < f1 then
        f2 = f1
        f1 = d
        id = hash2(wx, wy, seed + 23.7)
      elseif d < f2 then
        f2 = d
      end
    end
  end
  return f1, f2, id
end
P.worleyTile = worleyTile

-- Cobertura suave (antialias) de una elipse centrada en (cx, cy).
local function ellCov(px, py, cx, cy, rx, ry)
  local dx, dy = (px - cx) / rx, (py - cy) / ry
  local d = sqrt(dx * dx + dy * dy)
  local w = min(rx, ry)
  return clamp01((1 - d) * w + 0.5), d
end
P.ellCov = ellCov

-- Cobertura de un rectángulo [x0,x1] x [y0,y1].
local function rectCov(px, py, x0, y0, x1, y1)
  return clamp01(px - x0 + 0.5) * clamp01(x1 - px + 0.5) * clamp01(py - y0 + 0.5) * clamp01(y1 - py + 0.5)
end
P.rectCov = rectCov

-- Cobertura de un segmento con grosor (cápsula).
local function capsuleCov(px, py, ax, ay, bx, by, r)
  local vx, vy = bx - ax, by - ay
  local wx, wy = px - ax, py - ay
  local t = clamp01((wx * vx + wy * vy) / (vx * vx + vy * vy))
  local dx, dy = px - (ax + vx * t), py - (ay + vy * t)
  return clamp01(r - sqrt(dx * dx + dy * dy) + 0.5)
end
P.capsuleCov = capsuleCov

-- Normal map a partir de un mapa de altura (Sobel). `wrap` indica si la textura repite.
local function normalFromHeight(heightData, w, h, strength, wrap)
  local out = love.image.newImageData(w, h)
  local function H(x, y)
    if wrap then
      x = ((x % w) + w) % w
      y = ((y % h) + h) % h
    else
      x = clamp(x, 0, w - 1)
      y = clamp(y, 0, h - 1)
    end
    return heightData:getPixel(x, y)
  end
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local tl, t, tr = H(x - 1, y - 1), H(x, y - 1), H(x + 1, y - 1)
      local l, r = H(x - 1, y), H(x + 1, y)
      local bl, b, br = H(x - 1, y + 1), H(x, y + 1), H(x + 1, y + 1)
      local dx = (tr + 2 * r + br) - (tl + 2 * l + bl)
      local dy = (bl + 2 * b + br) - (tl + 2 * t + tr)
      local nx, ny, nz = -dx * strength, -dy * strength, 1
      local inv = 1 / sqrt(nx * nx + ny * ny + nz * nz)
      local _, _, _, coverage = heightData:getPixel(x, y)
      out:setPixel(x, y, nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5, coverage)
    end
  end
  return love.graphics.newImage(out)
end

--- Construye un material a partir de fn(x, y, u, v) -> r,g,b,a, altura, er,eg,eb.
-- opts: name, normal (bool), normalStrength, emission (bool), wrap ("repeat"), order.
-- With normal = "authored", fn also returns nx, ny, nz after the emission values.
function P.build(w, h, fn, opts)
  opts = opts or {}
  local albedo = love.image.newImageData(w, h)
  local authoredNormals = opts.normal == "authored" and love.image.newImageData(w, h) or nil
  local heightData = opts.normal and not authoredNormals and love.image.newImageData(w, h) or nil
  local emissionData = opts.emission and love.image.newImageData(w, h) or nil
  for y = 0, h - 1 do
    local v = y / h
    for x = 0, w - 1 do
      local u = x / w
      local r, g, b, a, hgt, er, eg, eb, nx, ny, nz = fn(x, y, u, v)
      local coverage = a == nil and 1 or clamp01(a)
      albedo:setPixel(x, y, clamp01(r), clamp01(g), clamp01(b), coverage)
      if heightData then heightData:setPixel(x, y, hgt or 0, 0, 0, coverage) end
      if authoredNormals then
        authoredNormals:setPixel(x, y, (nx or 0) * 0.5 + 0.5, (ny or 0) * 0.5 + 0.5,
          (nz or 1) * 0.5 + 0.5, coverage)
      end
      if emissionData then emissionData:setPixel(x, y, clamp01(er or 0), clamp01(eg or 0), clamp01(eb or 0), 1) end
    end
  end
  local normalImage = authoredNormals and love.graphics.newImage(authoredNormals)
    or (heightData and normalFromHeight(heightData, w, h, opts.normalStrength or 2.5, opts.wrap))
  local emissionImage = emissionData and love.graphics.newImage(emissionData) or nil
  return Materials.new({
    name = opts.name,
    texture = love.graphics.newImage(albedo),
    normal = normalImage,
    emission = emissionImage,
    emissionOutsideAlbedo = opts.emissionOutsideAlbedo,
    order = opts.order,
    wrap = opts.wrap,
  })
end

return P
