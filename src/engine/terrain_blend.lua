-- Sistema profesional de fusión de terrenos para EVOL Engine.
-- Incluye las dos técnicas complementarias:
--   1) Height-Based Blending pre-horneado por vecinos (CPU ImageData -> Material cacheado, 0 coste por frame).
--   2) Terrain Splatting en GPU en tiempo real (shaders/terrain_splat.glsl con splatmap RGBA pintable).
local evol = require("src.engine.evol")
local Materials = require("src.engine.materials")
local PbrMaps = require("src.engine.pbr_maps")

local TerrainBlend = {}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function smoothstep(edge0, edge1, x)
  local t = clamp((x - edge0) / (edge1 - edge0), 0, 1)
  return t * t * (3 - 2 * t)
end

-- Ruido determinista suave (value noise 2D sin dependencias externas)
local function hash2(ix, iy)
  local n = math.sin(ix * 127.1 + iy * 311.7) * 43758.5453
  return n - math.floor(n)
end

local function valueNoise(x, y)
  local ix, iy = math.floor(x), math.floor(y)
  local fx, fy = x - ix, y - iy
  local u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
  local a = hash2(ix, iy)
  local b = hash2(ix + 1, iy)
  local c = hash2(ix, iy + 1)
  local d = hash2(ix + 1, iy + 1)
  return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
end

local function fbm(x, y)
  return valueNoise(x, y) * 0.65 + valueNoise(x * 2.1, y * 2.1) * 0.35
end

--- OPCIÓN 1: Mezcla dos ImageData (base y vecino) según una máscara de bordes
-- `mask = { n, s, w, e, nw, ne, sw, se }` usando height-based blending (las grietas oscuras
-- de la piedra absorben primero el césped o la tierra del vecino).
function TerrainBlend.blendImageData(baseData, neighborData, mask, opts)
  opts = opts or {}
  local w, h = baseData:getDimensions()
  local nw, nh = neighborData:getDimensions()
  local feather = opts.feather or 0.44
  local noiseAmp = opts.noiseAmp or 0.24
  local heightBias = opts.heightBias or 0.34
  local out = evol.image.newImageData(w, h)

  local hasN, hasS, hasW, hasE = mask.n, mask.s, mask.w, mask.e
  local hasNW, hasNE, hasSW, hasSE = mask.nw, mask.ne, mask.sw, mask.se

  for y = 0, h - 1 do
    local v = y / math.max(1, h - 1)
    local ny = math.floor(v * (nh - 1) + 0.5)
    for x = 0, w - 1 do
      local u = x / math.max(1, w - 1)
      local nx = math.floor(u * (nw - 1) + 0.5)

      -- Influencia máxima de los bordes y esquinas vecinos
      local influence = 0
      if hasN then influence = math.max(influence, 1 - v / feather) end
      if hasS then influence = math.max(influence, 1 - (1 - v) / feather) end
      if hasW then influence = math.max(influence, 1 - u / feather) end
      if hasE then influence = math.max(influence, 1 - (1 - u) / feather) end
      if hasNW then influence = math.max(influence, 1 - math.sqrt(u * u + v * v) / (feather * 1.1)) end
      if hasNE then influence = math.max(influence, 1 - math.sqrt((1 - u) ^ 2 + v * v) / (feather * 1.1)) end
      if hasSW then influence = math.max(influence, 1 - math.sqrt(u * u + (1 - v) ^ 2) / (feather * 1.1)) end
      if hasSE then influence = math.max(influence, 1 - math.sqrt((1 - u) ^ 2 + (1 - v) ^ 2) / (feather * 1.1)) end

      local br, bg, bb, ba = baseData:getPixel(x, y)
      if influence <= 0.001 then
        out:setPixel(x, y, br, bg, bb, ba)
      else
        local nr, ng, nb = neighborData:getPixel(nx, ny)
        -- Altura implícita de la piedra base (las grietas son más oscuras -> menor altura)
        local baseLum = br * 0.299 + bg * 0.587 + bb * 0.114
        local crevice = 1.0 - baseLum
        local n = (fbm(u * 5.5, v * 5.5) - 0.5) * noiseAmp
        local t = smoothstep(0.08, 0.92, influence + n + crevice * heightBias * influence)
        out:setPixel(x, y,
          br * (1 - t) + nr * t,
          bg * (1 - t) + ng * t,
          bb * (1 - t) + nb * t,
          ba)
      end
    end
  end
  return out
end

--- Crea una caché de materiales de terreno con auto-fusión por vecinos.
-- `biomeSources` mapea nombreDeBioma -> { data = ImageData, material = Material, priority = number }
-- Solo los biomas de mayor prioridad se extienden sobre los de menor prioridad (p. ej. césped/tierra sobre piedra).
function TerrainBlend.newTileBlender(biomeSources, opts)
  local cache = {}
  local blender = { sources = biomeSources, cache = cache, opts = opts or {} }

  function blender:getMaterial(grid, row, col, baseVariantKey, baseMat, baseData)
    local myBiome = grid[row] and grid[row][col]
    local mySrc = self.sources[myBiome]
    if not mySrc then return baseMat end

    -- Busca el vecino de mayor prioridad distinta que linde con este tile
    local overlayBiome, bestPrio = nil, mySrc.priority or 0
    local function check(r, c)
      local b = grid[r] and grid[r][c]
      local s = b and self.sources[b]
      if s and b ~= myBiome and (s.priority or 0) > bestPrio then
        bestPrio = s.priority or 0
        overlayBiome = b
      end
    end
    for dr = -1, 1 do
      for dc = -1, 1 do
        if dr ~= 0 or dc ~= 0 then check(row + dr, col + dc) end
      end
    end
    if not overlayBiome then return baseMat end

    local function isOverlay(r, c) return grid[r] and grid[r][c] == overlayBiome end
    local mask = {
      n = isOverlay(row - 1, col),
      s = isOverlay(row + 1, col),
      w = isOverlay(row, col - 1),
      e = isOverlay(row, col + 1),
      nw = isOverlay(row - 1, col - 1),
      ne = isOverlay(row - 1, col + 1),
      sw = isOverlay(row + 1, col - 1),
      se = isOverlay(row + 1, col + 1),
    }
    local bits = (mask.n and 1 or 0) + (mask.s and 2 or 0) + (mask.w and 4 or 0) + (mask.e and 8 or 0)
      + (mask.nw and 16 or 0) + (mask.ne and 32 or 0) + (mask.sw and 64 or 0) + (mask.se and 128 or 0)
    if bits == 0 then return baseMat end

    local key = tostring(baseVariantKey) .. ">" .. tostring(overlayBiome) .. ":" .. bits
    if cache[key] then return cache[key] end

    local blendedData = TerrainBlend.blendImageData(baseData or mySrc.data, self.sources[overlayBiome].data, mask, self.opts)
    local img = evol.graphics.newImage(blendedData)
    img:setFilter("linear", "linear")
    local norm = PbrMaps.normalFromImageData(blendedData, self.opts.normalStrength or 2.2)
    blendedData:release()
    local mat = Materials.new({ name = "TerrainBlend · " .. key, texture = img, normal = norm })
    cache[key] = mat
    return mat
  end

  return blender
end

--- Empaqueta 4 ImageData distintos en un Mega-Tile 2x2 repetible (con su Normal Map Sobel)
-- para que cada capa del splatmap contenga 4 variantes reales y nunca parezca un sello repetitivo.
function TerrainBlend.buildMegaTile(dataList, opts)
  assert(dataList and #dataList >= 4, "buildMegaTile requiere 4 ImageData")
  opts = opts or {}
  local cell = opts.cellSize or 128
  local out = evol.image.newImageData(cell * 2, cell * 2)
  local coords = { { 0, 0 }, { cell, 0 }, { 0, cell }, { cell, cell } }
  for idx = 1, 4 do
    local src = dataList[idx]
    local sw, sh = src:getDimensions()
    local ox, oy = coords[idx][1], coords[idx][2]
    for y = 0, cell - 1 do
      local sy = math.floor(y * (sh - 1) / math.max(1, cell - 1) + 0.5)
      for x = 0, cell - 1 do
        local sx = math.floor(x * (sw - 1) / math.max(1, cell - 1) + 0.5)
        out:setPixel(ox + x, oy + y, src:getPixel(sx, sy))
      end
    end
  end
  local tex = evol.graphics.newImage(out)
  tex:setFilter("linear", "linear")
  tex:setWrap("repeat", "repeat")
  local norm = PbrMaps.normalFromImageData(out, opts.normalStrength or 2.1)
  norm:setWrap("repeat", "repeat")
  out:release()
  return tex, norm
end

--- OPCIÓN 2: Renderizador de Terrain Splatting en GPU de hasta 6 Capas (Dual-Splatmap + Normal Blending + Splines).
-- Permite pintar 6 capas PBR (24 texturas únicas usando Mega-Tiles 2x2) en 1 draw call de Albedo + 1 de Normales.
function TerrainBlend.newSplatRenderer(opts)
  assert(opts and opts.textures and (#opts.textures == 4 or #opts.textures == 6), "newSplatRenderer requiere 4 o 6 texturas")
  local sw, sh = opts.splatWidth or 192, opts.splatHeight or 128
  local worldW = opts.worldWidth or 3072
  local worldH = opts.worldHeight or 2048
  local splatData = evol.image.newImageData(sw, sh)
  splatData:mapPixel(function() return 1, 0, 0, 0 end)
  local splatImg = evol.graphics.newImage(splatData)
  splatImg:setFilter("linear", "linear")
  splatImg:setWrap("clamp", "clamp")

  local splatData2 = evol.image.newImageData(sw, sh)
  splatData2:mapPixel(function() return 0, 0, 0, 1 end)
  local splatImg2 = evol.graphics.newImage(splatData2)
  splatImg2:setFilter("linear", "linear")
  splatImg2:setWrap("clamp", "clamp")

  local textures = {}
  for i = 1, 6 do
    textures[i] = opts.textures[i] or opts.textures[#opts.textures]
    textures[i]:setWrap("mirroredrepeat", "mirroredrepeat")
  end

  local normals = {}
  local ownedNormals = {}
  if not opts.normals or #opts.normals < 4 then
    local flatData = evol.image.newImageData(2, 2)
    flatData:mapPixel(function() return 0.5, 0.5, 1.0, 1.0 end)
    local flatNorm = evol.graphics.newImage(flatData)
    flatNorm:setWrap("mirroredrepeat", "mirroredrepeat")
    flatData:release()
    ownedNormals[#ownedNormals + 1] = flatNorm
    for i = 1, 6 do normals[i] = flatNorm end
  else
    for i = 1, 6 do
      normals[i] = opts.normals[i] or opts.normals[#opts.normals]
      normals[i]:setWrap("mirroredrepeat", "mirroredrepeat")
    end
  end

  local shader = evol.graphics.newShader("shaders/terrain_splat.glsl")
  local normalShader = evol.graphics.newShader("shaders/terrain_splat_normal.glsl")
  local emissionShader = evol.graphics.newShader("shaders/terrain_splat_emission.glsl")
  local FLOW_CODE = { static = 0, water = 1, lava = 2, poison = 3, arcane = 4 }
  local layerTypes = {}
  for i = 1, 6 do
    layerTypes[i] = (opts.layerTypes and opts.layerTypes[i]) or "static"
  end
  local self = {
    shader = shader,
    normalShader = normalShader,
    emissionShader = emissionShader,
    textures = textures,
    normals = normals,
    ownedNormals = ownedNormals,
    layerCount = #opts.textures,
    layerTypes = layerTypes,
    layerNames = opts.layerNames or { "Piedra", "Césped / Musgo", "Adoquín", "Tierra", "Ruinas", "Rúnica" },
    splatData = splatData,
    splatImg = splatImg,
    splatData2 = splatData2,
    splatImg2 = splatImg2,
    sw = sw, sh = sh,
    worldW = worldW, worldH = worldH,
    tileScale = opts.tileScale or { worldW / 256, worldH / 256 },
    depth = opts.depth or 0.24,
    macroStrength = opts.macroStrength or 0.14,
    wetness = opts.wetness or 0,
    time = 0,
    dirty = false,
  }

  local function blendPixel(x, y, channel, weight)
    if x < 0 or y < 0 or x >= self.sw or y >= self.sh or weight <= 0.0001 then return end
    local r1, g1, b1, a1 = self.splatData:getPixel(x, y)
    local r2, g2 = self.splatData2:getPixel(x, y)
    local c = { r1, g1, b1, a1, r2, g2 }
    for i = 1, 6 do
      c[i] = i == channel and clamp(c[i] + weight, 0, 1) or clamp(c[i] * (1 - weight * 0.88), 0, 1)
    end
    local sum = math.max(0.0001, c[1] + c[2] + c[3] + c[4] + c[5] + c[6])
    self.splatData:setPixel(x, y, c[1] / sum, c[2] / sum, c[3] / sum, c[4] / sum)
    self.splatData2:setPixel(x, y, c[5] / sum, c[6] / sum, 0, 1)
  end

  function self:flush()
    if self.dirty then
      self.splatImg:replacePixels(self.splatData)
      self.splatImg2:replacePixels(self.splatData2)
      self.dirty = false
    end
  end

  -- Pinta un pincel suave en el splatmap (channel: 1..6) en coords normalizadas (0..1)
  function self:paint(nx, ny, radiusNorm, channel, strength, optsPaint)
    optsPaint = optsPaint or {}
    strength = clamp(strength or 1, 0, 1)
    local organic = optsPaint.organic ~= false
    local cx, cy = nx * (self.sw - 1), ny * (self.sh - 1)
    local rx, ry = math.max(1, radiusNorm * self.sw), math.max(1, radiusNorm * self.sh)
    local x0, x1 = math.max(0, math.floor(cx - rx - 1)), math.min(self.sw - 1, math.ceil(cx + rx + 1))
    local y0, y1 = math.max(0, math.floor(cy - ry - 1)), math.min(self.sh - 1, math.ceil(cy + ry + 1))
    for y = y0, y1 do
      for x = x0, x1 do
        local d = math.sqrt(((x - cx) / rx) ^ 2 + ((y - cy) / ry) ^ 2)
        if organic then
          d = d + (fbm(x * 0.22, y * 0.22) - 0.5) * 0.26
        end
        if d < 1 then
          local falloff = smoothstep(1.0, 0.0, d)
          blendPixel(x, y, channel, falloff * strength)
        end
      end
    end
    if optsPaint.deferFlush then
      self.dirty = true
    else
      self.splatImg:replacePixels(self.splatData)
      self.splatImg2:replacePixels(self.splatData2)
      self.dirty = false
    end
  end

  -- Pinta en coordenadas del mundo (píxeles)
  function self:paintWorld(wx, wy, radiusPx, channel, strength, optsPaint)
    local nx = clamp(wx / self.worldW, 0, 1)
    local ny = clamp(wy / self.worldH, 0, 1)
    local rNorm = radiusPx / math.max(1, math.min(self.worldW, self.worldH))
    self:paint(nx, ny, rNorm, channel, strength, optsPaint)
  end

  -- Pinta un bioma rectangular con borde orgánico suavizado
  function self:paintRect(x1, y1, x2, y2, channel, strength, featherPx)
    strength = clamp(strength or 1, 0, 1)
    featherPx = math.max(16, featherPx or 140)
    local px0 = math.max(0, math.floor((x1 - featherPx) / self.worldW * self.sw))
    local px1 = math.min(self.sw - 1, math.ceil((x2 + featherPx) / self.worldW * self.sw))
    local py0 = math.max(0, math.floor((y1 - featherPx) / self.worldH * self.sh))
    local py1 = math.min(self.sh - 1, math.ceil((y2 + featherPx) / self.worldH * self.sh))
    for y = py0, py1 do
      local wy = (y / math.max(1, self.sh - 1)) * self.worldH
      for x = px0, px1 do
        local wx = (x / math.max(1, self.sw - 1)) * self.worldW
        local dx = math.max(x1 - wx, 0, wx - x2)
        local dy = math.max(y1 - wy, 0, wy - y2)
        local dist = math.sqrt(dx * dx + dy * dy)
        local noise = (fbm(x * 0.14, y * 0.14) - 0.5) * featherPx * 0.55
        local t = smoothstep(featherPx, 0, dist + noise)
        if t > 0.001 then
          blendPixel(x, y, channel, t * strength)
        end
      end
    end
    self.splatImg:replacePixels(self.splatData)
    self.splatImg2:replacePixels(self.splatData2)
    self.dirty = false
  end

  -- Evalúa y pinta una Spline Catmull-Rom suave (caminos, senderos, ríos) con bordes orgánicos opcionales
  function self:paintSpline(points, widthPx, channel, strength, optsSpline)
    if not points or #points < 2 then return end
    optsSpline = optsSpline or {}
    strength = clamp(strength or 0.92, 0, 1)
    local radius = math.max(16, (widthPx or 96) * 0.5)
    local edgeCh = optsSpline.edgeChannel
    local edgeWidth = optsSpline.edgeWidth or (radius * 1.45)
    local edgeStr = optsSpline.edgeStrength or (strength * 0.45)

    local function catmull(p0, p1, p2, p3, t)
      local t2, t3 = t * t, t * t * t
      local x = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
        + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
      local y = 0.5 * ((2 * p1[2]) + (-p0[2] + p2[2]) * t + (2 * p0[2] - 5 * p1[2] + 4 * p2[2] - p3[2]) * t2
        + (-p0[2] + 3 * p1[2] - 3 * p2[2] + p3[2]) * t3)
      return x, y
    end

    local samples = {}
    for i = 1, #points - 1 do
      local p0 = points[math.max(1, i - 1)]
      local p1 = points[i]
      local p2 = points[i + 1]
      local p3 = points[math.min(#points, i + 2)]
      local segLen = math.sqrt((p2[1] - p1[1]) ^ 2 + (p2[2] - p1[2]) ^ 2)
      local steps = math.max(4, math.ceil(segLen / math.max(12, radius * 0.35)))
      for s = 0, steps do
        local sx, sy = catmull(p0, p1, p2, p3, s / steps)
        samples[#samples + 1] = { sx, sy }
      end
    end

    if edgeCh then
      for _, pt in ipairs(samples) do
        self:paintWorld(pt[1], pt[2], edgeWidth, edgeCh, edgeStr, { deferFlush = true, organic = true })
      end
    end
    for _, pt in ipairs(samples) do
      self:paintWorld(pt[1], pt[2], radius, channel, strength, { deferFlush = true, organic = true })
    end
    self:flush()
  end

  -- Aplica N pasadas de desenfoque Gaussiano separable (5 taps) sobre ambos splatmaps
  -- para suavizar al máximo todas las uniones entre materiales sin cortes abruptos.
  function self:gaussianBlur(passes)
    passes = passes or 1
    local k = { 0.06136, 0.24477, 0.38774, 0.24477, 0.06136 }
    local sw, sh = self.sw, self.sh
    local function blurPass(horizontal)
      local tmp1 = evol.image.newImageData(sw, sh)
      local tmp2 = evol.image.newImageData(sw, sh)
      for y = 0, sh - 1 do
        for x = 0, sw - 1 do
          local c1, c2, c3, c4, c5, c6 = 0, 0, 0, 0, 0, 0
          for i = -2, 2 do
            local sx = horizontal and clamp(x + i, 0, sw - 1) or x
            local sy = horizontal and y or clamp(y + i, 0, sh - 1)
            local w = k[i + 3]
            local r1, g1, b1, a1 = self.splatData:getPixel(sx, sy)
            local r2, g2 = self.splatData2:getPixel(sx, sy)
            c1, c2, c3, c4 = c1 + r1 * w, c2 + g1 * w, c3 + b1 * w, c4 + a1 * w
            c5, c6 = c5 + r2 * w, c6 + g2 * w
          end
          local sum = math.max(0.0001, c1 + c2 + c3 + c4 + c5 + c6)
          tmp1:setPixel(x, y, c1 / sum, c2 / sum, c3 / sum, c4 / sum)
          tmp2:setPixel(x, y, c5 / sum, c6 / sum, 0, 1)
        end
      end
      self.splatData:release(); self.splatData2:release()
      self.splatData, self.splatData2 = tmp1, tmp2
    end
    for _ = 1, passes do
      blurPass(true)
      blurPass(false)
    end
    self.splatImg:replacePixels(self.splatData)
    self.splatImg2:replacePixels(self.splatData2)
    self.dirty = false
  end

  function self:setLayerType(idx, flowType)
    if idx >= 1 and idx <= 6 then
      self.layerTypes[idx] = flowType or "static"
    end
  end

  -- Consulta jugable del terreno en (wx, wy): devuelve índice de capa dominante (1..6), tipo ("static"/"water"/"lava"/"poison"/"arcane") y peso
  function self:sampleLayerAt(wx, wy)
    local px = clamp(math.floor((wx / self.worldW) * (self.sw - 1) + 0.5), 0, self.sw - 1)
    local py = clamp(math.floor((wy / self.worldH) * (self.sh - 1) + 0.5), 0, self.sh - 1)
    local r1, g1, b1, a1 = self.splatData:getPixel(px, py)
    local r2, g2 = self.splatData2:getPixel(px, py)
    local w = { r1, g1, b1, a1, r2, g2 }
    local bestIdx, bestW = 1, w[1]
    for i = 2, 6 do
      if w[i] > bestW then bestIdx, bestW = i, w[i] end
    end
    return bestIdx, self.layerTypes[bestIdx] or "static", bestW
  end

  function self:save(filename)
    local ok, err = pcall(function()
      self.splatData:encode("png", filename or "evol_splatmap.png")
    end)
    return ok, err
  end

  function self:drawAlbedo(x, y, w, h)
    x, y = x or 0, y or 0
    w, h = w or self.worldW, h or self.worldH
    local g = evol.graphics
    g.push("all")
    g.setShader(self.shader)
    self.shader:send("u_tex0", self.textures[1])
    self.shader:send("u_tex1", self.textures[2])
    self.shader:send("u_tex2", self.textures[3])
    self.shader:send("u_tex3", self.textures[4])
    self.shader:send("u_tex4", self.textures[5])
    self.shader:send("u_tex5", self.textures[6])
    self.shader:send("u_splat2", self.splatImg2)
    self.shader:send("u_tileScale", self.tileScale)
    self.shader:send("u_depth", self.depth)
    self.shader:send("u_macroStrength", self.macroStrength)
    self.shader:send("u_wetness", self.wetness or 0)
    self.shader:send("u_time", self.time or 0)
    for i = 1, 6 do
      self.shader:send("u_layerType" .. (i - 1), FLOW_CODE[self.layerTypes[i]] or 0)
    end
    g.setColor(1, 1, 1, 1)
    g.draw(self.splatImg, x, y, 0, w / self.sw, h / self.sh)
    g.pop()
  end

  function self:drawEmission(x, y, w, h)
    local hasEmissive = false
    for i = 1, 6 do
      local c = FLOW_CODE[self.layerTypes[i]] or 0
      if c >= 2 then hasEmissive = true; break end
    end
    if not hasEmissive then return end
    x, y = x or 0, y or 0
    w, h = w or self.worldW, h or self.worldH
    local g = evol.graphics
    g.push("all")
    g.setBlendMode("add")
    g.setShader(self.emissionShader)
    self.emissionShader:send("u_tex0", self.textures[1])
    self.emissionShader:send("u_tex1", self.textures[2])
    self.emissionShader:send("u_tex2", self.textures[3])
    self.emissionShader:send("u_tex3", self.textures[4])
    self.emissionShader:send("u_tex4", self.textures[5])
    self.emissionShader:send("u_tex5", self.textures[6])
    self.emissionShader:send("u_splat2", self.splatImg2)
    self.emissionShader:send("u_tileScale", self.tileScale)
    self.emissionShader:send("u_time", self.time or 0)
    for i = 1, 6 do
      self.emissionShader:send("u_layerType" .. (i - 1), FLOW_CODE[self.layerTypes[i]] or 0)
    end
    g.setColor(1, 1, 1, 1)
    g.draw(self.splatImg, x, y, 0, w / self.sw, h / self.sh)
    g.pop()
  end

  function self:drawNormal(x, y, w, h)
    x, y = x or 0, y or 0
    w, h = w or self.worldW, h or self.worldH
    local g = evol.graphics
    g.push("all")
    g.setShader(self.normalShader)
    self.normalShader:send("u_tex0", self.textures[1])
    self.normalShader:send("u_tex1", self.textures[2])
    self.normalShader:send("u_tex2", self.textures[3])
    self.normalShader:send("u_tex3", self.textures[4])
    self.normalShader:send("u_tex4", self.textures[5])
    self.normalShader:send("u_tex5", self.textures[6])
    self.normalShader:send("u_norm0", self.normals[1])
    self.normalShader:send("u_norm1", self.normals[2])
    self.normalShader:send("u_norm2", self.normals[3])
    self.normalShader:send("u_norm3", self.normals[4])
    self.normalShader:send("u_norm4", self.normals[5])
    self.normalShader:send("u_norm5", self.normals[6])
    self.normalShader:send("u_splat2", self.splatImg2)
    self.normalShader:send("u_tileScale", self.tileScale)
    self.normalShader:send("u_depth", self.depth)
    self.normalShader:send("u_wetness", self.wetness or 0)
    g.setColor(1, 1, 1, 1)
    g.draw(self.splatImg, x, y, 0, w / self.sw, h / self.sh)
    g.pop()
  end

  -- Compatibilidad hacia atrás con splat:draw(...)
  function self:draw(x, y, w, h)
    self:drawAlbedo(x, y, w, h)
  end

  function self:release()
    if self.shader then self.shader:release(); self.shader = nil end
    if self.normalShader then self.normalShader:release(); self.normalShader = nil end
    if self.emissionShader then self.emissionShader:release(); self.emissionShader = nil end
    if self.splatImg then self.splatImg:release(); self.splatImg = nil end
    if self.splatData then self.splatData:release(); self.splatData = nil end
    if self.splatImg2 then self.splatImg2:release(); self.splatImg2 = nil end
    if self.splatData2 then self.splatData2:release(); self.splatData2 = nil end
    for _, n in ipairs(self.ownedNormals or {}) do n:release() end
    self.ownedNormals = {}
  end

  return self
end

return TerrainBlend
