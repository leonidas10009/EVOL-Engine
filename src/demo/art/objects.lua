-- Materiales de objetos: caja de madera, pilar roto y pilar con runas.
local P = require("src.demo.art.procgen")
local build = P.build
local floor, abs, sqrt, sin, cos, min, max = P.floor, P.abs, P.sqrt, P.sin, P.cos, P.min, P.max
local pi = P.pi
local clamp, clamp01, lerp, sstep = P.clamp, P.clamp01, P.lerp, P.sstep
local hash2, noise, fbm = P.hash2, P.noise, P.fbm

local Objects = {}

function Objects.lowWall()
  return build(64, 64, function(x, y)
    local front = y >= 46
    local mortar = x % 22 < 2 or (front and y == 46)
    local worn = noise(x * 0.21, y * 0.23, 3.4)
    local tone = (front and 0.44 or 0.73) + 0.15 * worn
    if mortar then tone = tone * 0.72 end
    local alpha = P.rectCov(x + 0.5, y + 0.5, 0, 0, 64, 64)
    local height = (front and 0.38 or 0.75) + 0.06 * worn - (mortar and 0.08 or 0)
    return tone * 0.53, tone * 0.61, tone * 0.70, alpha, height
  end, { name = "low_wall", normal = true, normalStrength = 1.75 })
end

-- A crate seen from above its front. The footprint is centered at (64, 96).
function Objects.crate()
  local seamY = 62
  return build(128, 128, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local lid = py < seamY
    local left, right = lid and 8 or 12, lid and 120 or 116
    local top, bottom = lid and 14 or seamY, lid and seamY or 118
    local silhouette = P.rectCov(px, py, left, 14, right, 118)
    if silhouette <= 0 then return 0, 0, 0, 0 end

    local along = lid and (px - left) or (py - top)
    local across = lid and py or px
    local plank = floor(along / 15)
    local cross = along % 15
    local joint = min(cross, 15 - cross)
    local grain = fbm(along * 0.31, across * 0.07, 8.2, 2)
    local tone = (0.78 + 0.36 * grain) * (0.91 + 0.18 * hash2(plank, lid and 1 or 2, 5))
    tone = tone * lerp(0.52, 1, sstep(0.45, 1.65, joint))

    local edge = min(px - left, right - px, py - top, bottom - py)
    local rail = 1 - sstep(6.5, 8.0, edge)
    local brace = lid and 0 or (1 - sstep(4.0, 6.0, abs(py - (108 - (px - 22) * 0.41))))
      * sstep(18, 24, px) * (1 - sstep(104, 111, px))
    local trim = max(rail, brace)
    tone = lerp(tone, 0.97 + 0.12 * grain, trim)
    local seam = lid and sstep(57, 61, py) or 0
    local outline = lerp(0.23, 1, sstep(0.4, 2.3, edge))
    local r, g, b = tone * (lid and 0.67 or 0.56), tone * (lid and 0.47 or 0.35),
      tone * (lid and 0.25 or 0.18)
    r, g, b = lerp(r, 0.78, seam * 0.48), lerp(g, 0.54, seam * 0.48), lerp(b, 0.29, seam * 0.48)

    local rivetX = px < 64 and left + 6 or right - 6
    local rivetY = py < (top + bottom) * 0.5 and top + 6 or bottom - 6
    local rivet = 1 - sstep(1.7, 2.8, sqrt((px - rivetX)^2 + (py - rivetY)^2))
    r, g, b = lerp(r, 0.50, rivet), lerp(g, 0.51, rivet), lerp(b, 0.47, rivet)

    local nx = 0.06 * (grain - 0.5)
    local ny = lid and -0.36 or 0.72
    local nz = sqrt(1 - nx * nx - ny * ny)
    return r * outline, g * outline, b * outline, silhouette, 0, 0, 0, 0, nx, ny, nz
  end, { name = "crate", normal = "authored", order = 10 })
end

local RUNE = {
  "10001",
  "01010",
  "00100",
  "01110",
  "00100",
  "01010",
  "10001",
  "00100",
  "01110",
}

local function makePillar(withRune)
  local W, H, cx = 96, 152, 48
  return build(W, H, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local dx = px - cx

    -- Borde superior roto, inclinado e irregular
    local jag = 10 * (noise(px * 0.13, 3.1, 9.3) - 0.5) + 5 * (dx / 26)
    local topLine = 40 + jag
    local hw = 25
    local covShaft = clamp01(hw - abs(dx) + 0.5) * clamp01(py - topLine + 0.5) * clamp01(133 - py)

    -- Basa de dos escalones
    local covUp = clamp01(31 - abs(dx) + 0.5) * clamp01(py - 127 + 0.5) * clamp01(142 - py)
    local covLow = clamp01(35 - abs(dx) + 0.5) * clamp01(py - 139 + 0.5) * clamp01(151 - py)
    local covBase = max(covUp, covLow)
    local alpha = max(covShaft, covBase)
    if alpha <= 0 then return 0, 0, 0, 0, 0 end

    local col = sqrt(max(0, 1 - (dx / hw) ^ 2))
    local flute = cos((dx / hw) * pi * 5)
    local n = fbm(px * 0.07, py * 0.06, 8.8, 3)
    local bump = noise(px * 0.3, py * 0.3, 2.2) - 0.5

    local r, g, b, hgt
    if covShaft >= covBase then
      hgt = 0.42 + 0.32 * col + 0.035 * flute + 0.03 * bump
      local stone = 0.72 + 0.42 * n
      local fl = 0.9 + 0.1 * (0.5 + 0.5 * flute)
      local tone = stone * fl
      r, g, b = 0.50 * tone, 0.52 * tone, 0.58 * tone
      -- grietas oscuras
      local crack = sstep(0.03, 0.0, abs(noise(px * 0.05 + py * 0.03, py * 0.09, 14.0) - 0.5))
      crack = crack * (1 - sstep(118, 128, py))
      r, g, b = r * (1 - 0.45 * crack), g * (1 - 0.45 * crack), b * (1 - 0.45 * crack)
      -- borde recién roto
      local topEdge = 1 - sstep(0, 2.5, py - topLine)
      r = lerp(r, 0.62, topEdge * 0.32)
      g = lerp(g, 0.60, topEdge * 0.32)
      b = lerp(b, 0.56, topEdge * 0.32)
    elseif covUp >= covLow then
      hgt = 0.46 + 0.08 * sqrt(max(0, 1 - (dx / 31) ^ 2)) + 0.02 * bump
      local tone = 0.68 + 0.4 * n
      r, g, b = 0.46 * tone, 0.48 * tone, 0.54 * tone
    else
      hgt = 0.36 + 0.1 * sqrt(max(0, 1 - (dx / 35) ^ 2)) + 0.02 * bump
      local tone = 0.66 + 0.4 * n
      r, g, b = 0.42 * tone, 0.44 * tone, 0.50 * tone
    end

    -- Musgo hacia la base
    local moss = sstep(84, 140, py) * (0.3 + 0.7 * noise(px * 0.11, py * 0.11, 3.3)) * sstep(0.25, 0.7, n)
    r = lerp(r, 0.085, moss * 0.8)
    g = lerp(g, 0.23, moss * 0.8)
    b = lerp(b, 0.11, moss * 0.8)

    local er, eg, eb = 0, 0, 0
    if withRune and covShaft > 0.5 then
      local e = 0
      local ox, oy, cell = 38, 62, 4
      local gx = floor((px - ox) / cell)
      local gy = floor((py - oy) / cell)
      if gx >= 0 and gx < 5 and gy >= 0 and gy < 9 then
        if RUNE[gy + 1]:sub(gx + 1, gx + 1) == "1" then e = 1.0 end
      end
      -- anillos tenues arriba y abajo del glifo
      for _, ry in ipairs({ 57.5, 111.5 }) do
        local d = abs(py - ry)
        local half = 20 * (1 - sstep(18, 23, abs(dx)))
        local band = (1 - sstep(0.6, 1.4, d)) * (1 - sstep(19, 23, abs(dx)))
        if band > e and abs(dx) < 23 then e = band * 0.6 end
        local _ = half
      end
      if e > 0 then
        er, eg, eb = 0.42 * e, 0.9 * e, 1.0 * e
        r = lerp(r, 0.42, e * 0.5)
        g = lerp(g, 0.72, e * 0.5)
        b = lerp(b, 0.82, e * 0.5)
      end
    end

    return r, g, b, alpha, hgt, er, eg, eb
  end, {
    name = withRune and "runePillar" or "pillar",
    normal = true,
    normalStrength = 2.6,
    emission = withRune,
    order = withRune and 8 or 9,
  })
end

function Objects.pillar() return makePillar(false) end
function Objects.runePillar() return makePillar(true) end

return Objects
