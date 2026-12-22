-- Materiales mágicos y personajes: cristal, brasero, farolero, orbe y halo.
local P = require("src.demo.art.procgen")
local build = P.build
local floor, abs, sqrt, sin, cos, min, max = P.floor, P.abs, P.sqrt, P.sin, P.cos, P.min, P.max
local clamp, clamp01, lerp, sstep = P.clamp, P.clamp01, P.lerp, P.sstep
local noise, fbm = P.noise, P.fbm
local ellCov, rectCov, capsuleCov = P.ellCov, P.rectCov, P.capsuleCov

local Magic = {}

-- Racimo de cristales (84x108). El color de emisión es neutro para teñirlo por entidad.
function Magic.crystal()
  local shards = {
    { bx = 30, by = 103, tx = 12, ty = 40, hw = 10, h0 = 0.30 },
    { bx = 57, by = 103, tx = 74, ty = 48, hw = 10, h0 = 0.32 },
    { bx = 35, by = 103, tx = 27, ty = 66, hw = 7, h0 = 0.20 },
    { bx = 42, by = 104, tx = 42, ty = 6, hw = 15, h0 = 0.50 },
  }
  return build(84, 108, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local bestScore, bestCov, bestField, bestH0, bestT = -1, 0, 0, 0, 0
    for i = 1, #shards do
      local s = shards[i]
      local ax, ay = s.tx - s.bx, s.ty - s.by
      local len2 = ax * ax + ay * ay
      local len = sqrt(len2)
      local rx, ry = px - s.bx, py - s.by
      local t = (rx * ax + ry * ay) / len2
      if t >= 0 and t <= 1 then
        local lat = (rx * ay - ry * ax) / len
        local w = s.hw * ((1 - t ^ 2.3) ^ 0.78) * (0.7 + 0.3 * sstep(0, 0.16, t))
        if w > 0.05 then
          local field = 1 - abs(lat) / w
          if field > 0 then
            local cov = clamp01(field * w + 0.5) * clamp01(t * len + 0.5) * clamp01((1 - t) * len + 0.5)
            local score = s.h0 * 10 + field
            if score > bestScore then
              bestScore, bestCov, bestField, bestH0, bestT = score, cov, field, s.h0, t
            end
          end
        end
      end
    end
    if bestScore < 0 then return 0, 0, 0, 0, 0, 0, 0, 0 end

    local edge = clamp01(bestField)
    local n = noise(px * 0.25, py * 0.25, 3.1)
    local k = clamp01(0.26 + 0.55 * edge + 0.22 * (n - 0.5) + 0.2 * sstep(0.85, 1.0, edge))
    local r = lerp(0.20, 0.86, k)
    local g = lerp(0.32, 0.94, k)
    local b = lerp(0.52, 1.0, k)
    local e = clamp01((0.22 + 0.7 * (edge ^ 1.6) + 0.15 * sstep(0.8, 1.0, edge)) * (0.7 + 0.55 * n))
    local hgt = bestH0 + 0.38 * edge + 0.05 * (n - 0.5)
    local _ = bestT
    return r, g, b, bestCov, hgt, 0.80 * e, 0.94 * e, 1.0 * e
  end, { name = "crystal", normal = true, normalStrength = 3.0, emission = true, order = 12 })
end

local function flameField(px, py, bx, by, Hh, Wh)
  local t = (by - py) / Hh
  if t <= 0 or t >= 1 then return 0 end
  local w = Wh * sstep(0.0, 0.22, t) * ((1 - t) ^ 0.72)
  local sway = sin(t * 3.4 + bx * 0.37) * Wh * 0.35 * t
  return clamp01(1 - abs(px - bx - sway) / max(w, 0.001))
end

-- Brasero de piedra y hierro con ascuas y llama emisiva (100x132).
function Magic.brazier()
  local W, H = 100, 132
  return build(W, H, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local dx = px - 50

    -- Pedestal
    local tb = clamp01((py - 100) / 30)
    local hwPed = lerp(15, 24, tb)
    local covPed = clamp01(hwPed - abs(dx) + 0.5) * clamp01(py - 100 + 0.5) * clamp01(131 - py + 0.5)
    -- Vástago
    local covStem = rectCov(px, py, 46.5, 84, 53.5, 102)
    -- Cuenco (media elipse inferior)
    local covBowl, dBowl = ellCov(px, py, 50, 54, 37, 31)
    covBowl = covBowl * clamp01(py - 54 + 0.5)
    -- Borde
    local covRim, dRim = ellCov(px, py, 50, 54, 39, 6.5)
    -- Ascuas
    local covCoal, dCoal = ellCov(px, py, 50, 53, 28, 11.5)
    covCoal = covCoal * clamp01(55 - py + 0.5)

    local alpha = max(max(covPed, covStem), max(covBowl, covRim))
    if alpha <= 0 then
      alpha = 0
    end

    local n = fbm(px * 0.08, py * 0.08, 7.4, 2)
    local n2 = noise(px * 0.35, py * 0.35, 2.8)

    local r, g, b, hgt
    if covCoal > 0.5 then
      local hot = sstep(0.5, 0.85, fbm(px * 0.3, py * 0.3, 4.1, 2))
      r = lerp(0.18, 0.62, hot)
      g = lerp(0.07, 0.24, hot)
      b = lerp(0.06, 0.08, hot)
      hgt = 0.72 + 0.12 * n2
    elseif covRim > 0.5 then
      local top = sstep(57, 49, py)
      r = lerp(0.22, 0.46, top) * (0.85 + 0.3 * n2)
      g = lerp(0.22, 0.38, top) * (0.85 + 0.3 * n2)
      b = lerp(0.28, 0.40, top) * (0.85 + 0.3 * n2)
      hgt = 0.80 + 0.12 * (1 - min(1, dRim * dRim))
    elseif covBowl > 0.5 then
      local sh = 0.75 + 0.35 * (1 - clamp01(dBowl))
      r, g, b = 0.20 * sh, 0.21 * sh, 0.27 * sh
      hgt = 0.38 + 0.4 * sqrt(max(0, 1 - clamp01(dBowl) ^ 2))
    elseif covStem > 0.5 then
      r, g, b = 0.20, 0.20, 0.25
      hgt = 0.45
    elseif covPed > 0.5 then
      local tone = 0.72 + 0.4 * n
      r, g, b = 0.46 * tone, 0.48 * tone, 0.54 * tone
      local moss = sstep(112, 131, py) * sstep(0.3, 0.7, n) * 0.7
      r, g, b = lerp(r, 0.09, moss), lerp(g, 0.23, moss), lerp(b, 0.11, moss)
      hgt = 0.30 + 0.14 * sqrt(max(0, 1 - (dx / max(hwPed, 1)) ^ 2))
    else
      r, g, b, hgt = 0, 0, 0, 0
    end

    -- Emisión: llama + rescoldos
    local flame = max(flameField(px, py, 50, 53, 36, 13), max(flameField(px, py, 41, 53, 23, 8), flameField(px, py, 59, 53, 25, 8)))
    local er, eg, eb = 0, 0, 0
    if flame > 0.001 then
      local core = flame ^ 1.4
      local lum = 0.55 + 0.45 * flame
      er = lerp(1.0, 1.0, core) * lum
      eg = lerp(0.38, 0.90, core) * lum
      eb = lerp(0.08, 0.55, core) * lum
    end
    local ember = covCoal * sstep(0.42, 0.72, fbm(px * 0.3, py * 0.3, 4.1, 2)) * (0.55 + 0.45 * sstep(54, 43, py))
    if ember * 1.0 > eg then
      er, eg, eb = ember * 1.0, ember * 0.42, ember * 0.12
    end

    if alpha <= 0 then alpha = 0 end
    return r, g, b, alpha, hgt, er, eg, eb
  end, { name = "brazier", normal = true, normalStrength = 2.6, emission = true,
    emissionOutsideAlbedo = true, order = 9 })
end

-- Farolero: capa azul, capucha y farol cálido en la mano derecha (76x92).
function Magic.player()
  return build(76, 92, function(x, y)
    local px, py = x + 0.5, y + 0.5
    local dx = px - 38

    local t = clamp01((py - 36) / 54)
    local hem = sqrt(max(0, 1 - (max(0, py - 80) / 10.5) ^ 2))
    local hwCloak = (12 + 10 * t ^ 1.4) * hem
    local covCloak = clamp01(hwCloak - abs(dx) + 0.5) * clamp01(py - 36 + 0.5) * clamp01(90 - py + 0.5)

    local covHood, dHood = ellCov(px, py, 38, 27, 15, 15)
    local covFace, dFace = ellCov(px, py, 38, 30, 8.5, 8)
    covFace = covFace * clamp01(py - 24 + 0.5)
    local covArm = capsuleCov(px, py, 47, 48, 56, 61, 4.2)
    local covFrame = rectCov(px, py, 52, 59, 66, 80)
    local covCap, dCap = ellCov(px, py, 59, 59, 7.5, 3.2)
    local hdx, hdy = px - 59, py - 55.5
    local hdist = sqrt(hdx * hdx + hdy * hdy)
    local covHandle = clamp01(1.4 - abs(hdist - 5.2) + 0.5) * clamp01(57 - py + 0.5)
    local covGlass = rectCov(px, py, 55.5, 62.5, 62.5, 76.5)

    local cov = max(max(covCloak, covHood), max(max(covArm, covFrame), max(max(covHandle, covCap), max(covGlass, covFace))))
    if cov <= 0 then return 0, 0, 0, 0, 0, 0, 0, 0 end

    local r, g, b, hgt, er, eg, eb = 0, 0, 0, 0, 0, 0, 0
    if covGlass > 0.5 then
      local gcore = 1 - clamp01(abs(px - 59) / 4.2)
      local lum = 0.85 + 0.22 * gcore
      r, g, b = 1.0 * lum, 0.82 * lum, 0.45 * lum
      hgt = 0.86
      local e = 0.72 + 0.36 * gcore
      er, eg, eb = 1.0 * e, 0.76 * e, 0.36 * e
    elseif covFace > 0.5 then
      local lum = 0.75 + 0.25 * (1 - clamp01(dFace))
      r, g, b = 0.72 * lum, 0.56 * lum, 0.44 * lum
      hgt = 0.64
    elseif covCap > 0.5 then
      local lum = 0.8 + 0.3 * (1 - clamp01(dCap))
      r, g, b = 0.36 * lum, 0.28 * lum, 0.15 * lum
      hgt = 0.9
    elseif covFrame > 0.5 then
      local n = noise(px * 0.4, py * 0.4, 1.7)
      r, g, b = 0.28 * (0.8 + 0.3 * n), 0.22 * (0.8 + 0.3 * n), 0.13 * (0.8 + 0.3 * n)
      hgt = 0.82
    elseif covHandle > 0.5 then
      r, g, b, hgt = 0.33, 0.27, 0.16, 0.85
    elseif covArm > 0.5 then
      r, g, b, hgt = 0.105, 0.17, 0.29, 0.55
    elseif covHood > 0.5 then
      local dome = sqrt(max(0, 1 - min(1, dHood * dHood)))
      local lum = 0.62 + 0.55 * dome
      local rim = 1 - sstep(1.0, 1.5, dFace)
      lum = lum * (1 - 0.45 * rim)
      r, g, b = 0.15 * lum, 0.25 * lum, 0.42 * lum
      hgt = 0.58 + 0.36 * dome
    else
      local cy = sqrt(max(0, 1 - (dx / max(hwCloak, 0.5)) ^ 2))
      local lum = 0.70 + 0.48 * cy
      r, g, b = 0.12 * lum, 0.20 * lum, 0.35 * lum
      hgt = 0.32 + 0.3 * cy + 0.12 * (1 - t)
      -- ribete dorado del dobladillo
      local trim = clamp01(1 - abs(py - 79.5) / 1.9) * sstep(1.0, 0.82, abs(dx) / max(hwCloak, 0.01))
      if trim > 0 then
        r = lerp(r, 0.66, trim * 0.85)
        g = lerp(g, 0.50, trim * 0.85)
        b = lerp(b, 0.20, trim * 0.85)
      end
    end

    return r, g, b, cov, hgt, er, eg, eb
  end, { name = "player", normal = true, normalStrength = 2.2, emission = true, order = 9 })
end

-- Orbe brillante (48x48).
function Magic.wisp()
  return build(48, 48, function(x, y)
    local px, py = x + 0.5 - 24, y + 0.5 - 24
    local d = sqrt(px * px + py * py) / 22
    local core = clamp01(1 - d)
    local a = core ^ 2.0
    local e = clamp01(core ^ 2.4 + 0.35 * (core ^ 6))
    return 0.9, 0.95, 1.0, a, 0, e, e, e
  end, { name = "wisp", emission = true, order = 14 })
end

-- Halo radial para la pasada de emisión (128x128). Invisible en la pasada difusa.
function Magic.glow()
  return build(128, 128, function(x, y)
    local px, py = x + 0.5 - 64, y + 0.5 - 64
    local d = sqrt(px * px + py * py) / 62
    local e = clamp01(1 - d) ^ 2.3 * 0.85
    return 0, 0, 0, 0, 0, e, e, e
  end, { name = "glow", emission = true, order = 2 })
end

return Magic
