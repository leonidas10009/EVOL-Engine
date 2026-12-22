-- Materiales de terreno y vegetación: suelo, árbol, arbusto, roca y matojo de hierba.
local P = require("src.demo.art.procgen")
local build = P.build
local floor, abs, sqrt, sin, cos, min, max = P.floor, P.abs, P.sqrt, P.sin, P.cos, P.min, P.max
local clamp, clamp01, lerp, sstep = P.clamp, P.clamp01, P.lerp, P.sstep
local hash2, noise, fbm = P.hash2, P.noise, P.fbm
local tileFbm, worleyTile, ellCov = P.tileFbm, P.worleyTile, P.ellCov

local Terrain = {}

-- Suelo: piedra musgosa con juntas de musgo, tileable 128x128.
function Terrain.ground()
  return build(128, 128, function(x, y, u, v)
    local f1, f2, id = worleyTile(u, v, 5, 3.7)
    local edge = sstep(0.02, 0.13, f2 - f1) -- 1 dentro de la piedra, 0 en la junta
    local dome = 1 - sstep(0.06, 0.5, f1)
    local grain = tileFbm(u, v, 10, 5.1, 3)
    local patches = tileFbm(u, v, 3, 11.3, 3)
    local base = 0.27 + 0.2 * id + 0.12 * (grain - 0.5)
    local r, g, b = base * 0.9, base * 0.98, base * 1.12
    local moss = clamp01((1 - edge) * 0.85 + sstep(0.55, 0.72, patches) * 0.45 * edge)
    local mg = 0.65 + 0.55 * grain
    r = lerp(r, 0.085 * mg, moss * 0.85)
    g = lerp(g, 0.24 * mg, moss * 0.85)
    b = lerp(b, 0.11 * mg, moss * 0.85)
    local shade = 0.5 + 0.5 * edge
    local hgt = edge * (0.5 + 0.42 * dome) + 0.12 * grain
    return r * shade, g * shade, b * shade, 1, hgt
  end, { name = "ground", normal = true, normalStrength = 3.2, wrap = "repeat", order = 1 })
end

-- Pino oscuro por capas (176x232).
function Terrain.tree()
  local W, H, cx = 176, 232, 88
  local tiers = {
    { top = 6, bot = 82, hw = 27, shade = 1.08 },
    { top = 46, bot = 126, hw = 41, shade = 0.98 },
    { top = 88, bot = 170, hw = 55, shade = 0.90 },
    { top = 132, bot = 214, hw = 69, shade = 0.82 },
  }
  return build(W, H, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local dx = px - cx
    local bestCov, bestK, bestT, bestHalf = 0, 0, 0, 1
    for k = 1, #tiers do
      local tr = tiers[k]
      local jag = (noise(px * 0.2, k * 9.1, 4.4) - 0.5) * 18
      local bot = tr.bot + jag
      local t = (py - tr.top) / (bot - tr.top)
      if t >= 0 and t <= 1.05 then
        local sideJag = 0.86 + 0.28 * noise(px * 0.28, py * 0.22, 7.7 + k)
        local half = max(0.001, tr.hw * (clamp01(t) ^ 0.85) * sideJag)
        local cov = clamp01(half - abs(dx) + 0.5) * clamp01(py - tr.top + 0.5) * clamp01(bot - py + 0.5)
        if cov > 0 and (bestK == 0 or k > bestK) then
          bestCov, bestK, bestT, bestHalf = cov, k, clamp01(t), half
        end
      end
    end

    -- Tronco
    local trunkW = 8 + (py > 208 and (py - 208) * 0.28 or 0)
    local trunkCov = clamp01(trunkW - abs(dx) + 0.5) * clamp01(py - 150 + 0.5) * clamp01(228 - py + 0.5)

    if bestK == 0 or bestCov < 0.02 then
      if trunkCov <= 0 then return 0, 0, 0, 0, 0 end
      local tn = noise(px * 0.45, py * 0.08, 6.6)
      local col = 0.16 + 0.06 * tn
      local hgt = 0.3 + 0.18 * sqrt(max(0, 1 - (dx / max(trunkW, 1)) ^ 2))
      return col, col * 0.72, col * 0.55, trunkCov, hgt
    end

    local tr = tiers[bestK]
    local n = fbm(px * 0.07, py * 0.07, 15.2, 2)
    local leaf = fbm(px * 0.2, py * 0.18, 21.4 + bestK, 2)
    local shade = tr.shade * (0.72 + 0.5 * n)
    local r, g, b = 0.085 * shade, 0.235 * shade, 0.155 * shade
    -- Tonos más claros hacia las puntas superiores de cada piso
    local tip = sstep(0.32, 0.0, bestT)
    r = lerp(r, 0.15 * shade, tip * 0.5)
    g = lerp(g, 0.35 * shade, tip * 0.5)
    b = lerp(b, 0.21 * shade, tip * 0.5)
    local speck = (leaf - 0.5) * 0.12
    local edgeDark = 1 - 0.25 * sstep(0.65, 1.0, abs(dx) / bestHalf)
    local hgt = 0.16 + 0.15 * bestK + 0.42 * sqrt(max(0, 1 - (abs(dx) / bestHalf) ^ 2)) + 0.12 * (leaf - 0.5)
    local alpha = max(bestCov, trunkCov)
    if trunkCov > bestCov then
      -- El tronco asoma bajo el follaje
      return 0.16, 0.115, 0.085, alpha, 0.25
    end
    return (r + speck) * edgeDark, (g + speck) * edgeDark, (b + speck) * edgeDark, alpha, hgt
  end, { name = "tree", normal = true, normalStrength = 2.1, order = 12 })
end

-- Arbusto frondoso (112x92).
function Terrain.bush()
  local blobs = {
    { 34, 58, 24 }, { 58, 44, 28 }, { 82, 58, 24 }, { 46, 68, 20 }, { 70, 68, 20 },
  }
  return build(112, 92, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local field = -1
    for i = 1, #blobs do
      local b = blobs[i]
      local dx, dy = (px - b[1]) / b[3], (py - b[2]) / b[3]
      local f = 1 - sqrt(dx * dx + dy * dy)
      if f > field then field = f end
    end
    local rough = fbm(px * 0.1, py * 0.1, 4.2, 2)
    field = field + 0.34 * (rough - 0.5)
    local alpha = sstep(0.0, 0.1, field)
    if alpha <= 0 then return 0, 0, 0, 0, 0 end
    local leaf = fbm(px * 0.16, py * 0.16, 6.3, 2)
    local f = clamp01(field)
    local light = clamp01(0.22 + 0.62 * f + 0.5 * (leaf - 0.5) - 0.3 * ((px - 56) / 56 * 0.4 + (py - 46) / 46 * 0.5))
    local r = lerp(0.045, 0.26, light)
    local g = lerp(0.14, 0.49, light)
    local b = lerp(0.09, 0.24, light)
    local hgt = clamp01(f * 0.8 + 0.22 * (leaf - 0.5))
    return r, g, b, alpha, hgt
  end, { name = "bush", normal = true, normalStrength = 2.7, order = 11 })
end

-- Roca facetada con musgo (112x92).
function Terrain.rock()
  local cx, cy = 56, 54
  return build(112, 92, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local dx, dy = px - cx, py - cy
    local dist = sqrt(dx * dx + dy * dy)
    local th = math.atan2(dy, dx)
    local R = 36 + 6 * sin(3 * th + 0.6) + 3.5 * sin(5 * th + 2.2) + 2 * sin(2 * th + 4.1)
    local rr = dist / R
    local alpha = clamp01((1 - rr) * 22 + 0.5)
    if alpha <= 0 then return 0, 0, 0, 0, 0 end
    local n1 = fbm(px * 0.075, py * 0.075, 12.2, 2)
    local fq = floor(n1 * 4 + 0.5) / 4
    local facets = 0.55 + 0.45 * fq
    local n2 = fbm(px * 0.18, py * 0.18, 3.3, 2)
    local dome = (max(0, 1 - rr * rr)) ^ 0.55
    local base = 0.18 + 0.34 * facets + 0.1 * (n2 - 0.5)
    local r, g, b = base * 0.95, base * 1.0, base * 1.12
    local moss = sstep(0.5, 0.78, n1 + (1 - (py - 8) / 76) * 0.28)
    r = lerp(r, 0.085, moss * 0.8)
    g = lerp(g, 0.23, moss * 0.8)
    b = lerp(b, 0.11, moss * 0.8)
    local hgt = clamp01((dome * (0.7 + 0.35 * facets) + 0.08 * n2) * 0.92)
    return r, g, b, alpha, hgt
  end, { name = "rock", normal = true, normalStrength = 3.6, order = 11 })
end

-- Matojo de hierba en primer plano (76x56).
function Terrain.tuft()
  local blades = {}
  for i = 1, 9 do
    local h = hash2(i, 1.3, 31.7)
    local h2 = hash2(i, 7.9, 44.1)
    blades[i] = {
      bx = 12 + (i - 1) * 6.3 + (h - 0.5) * 4,
      len = 24 + h2 * 26,
      lean = (hash2(i, 4.4, 17.3) - 0.5) * 30,
      w0 = 2.4 + hash2(i, 9.2, 8.8) * 1.2,
      tone = hash2(i, 2.2, 5.9),
      by = 53,
    }
  end
  return build(76, 56, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local bestCov, bestH, bestShade, bestT = 0, 0, 0, 0
    for i = 1, #blades do
      local b = blades[i]
      local t = (b.by - py) / b.len
      if t >= 0 and t <= 1 then
        local xc = b.bx + b.lean * (t ^ 1.7)
        local halfw = b.w0 * (1 - (t ^ 0.85) * 0.96)
        local cov = clamp01(halfw - abs(px - xc) + 0.5) * clamp01(py - (b.by - b.len) + 0.5)
        if cov > bestCov then
          bestCov, bestT = cov, t
          bestH = t * 0.85 + 0.08 * (b.tone - 0.5)
          bestShade = b.tone
        end
      end
    end
    if bestCov <= 0 then return 0, 0, 0, 0, 0 end
    local lum = (0.62 + 0.5 * bestT) * (0.75 + 0.5 * bestShade)
    local r = lerp(0.07, 0.28, bestShade) * lum
    local g = lerp(0.22, 0.50, bestShade) * lum
    local b = lerp(0.10, 0.20, bestShade) * lum
    return r, g, b, bestCov, clamp01(bestH)
  end, { name = "tuft", normal = true, normalStrength = 2.0, order = 30 })
end

return Terrain
