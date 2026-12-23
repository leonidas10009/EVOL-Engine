-- Sistema profesional de fusión de terrenos para EVOL Engine.
-- Incluye las dos técnicas complementarias:
--   1) Height-Based Blending pre-horneado por vecinos (CPU ImageData -> Material cacheado, 0 coste por frame).
--   2) Terrain Splatting en GPU en tiempo real (shaders/terrain_splat.glsl con splatmap RGBA pintable).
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
  local out = love.image.newImageData(w, h)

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
    local img = love.graphics.newImage(blendedData)
    img:setFilter("linear", "linear")
    local norm = PbrMaps.normalFromImageData(blendedData, self.opts.normalStrength or 2.2)
    blendedData:release()
    local mat = Materials.new({ name = "TerrainBlend · " .. key, texture = img, normal = norm })
    cache[key] = mat
    return mat
  end

  return blender
end

--- OPCIÓN 2: Renderizador de Terrain Splatting en GPU en tiempo real (shaders/terrain_splat.glsl).
-- Permite pintar pesos RGBA dinámicamente y mezclar 4 texturas repetibles con height-blending en 1 draw call.
function TerrainBlend.newSplatRenderer(opts)
  assert(opts and opts.textures and #opts.textures == 4, "newSplatRenderer requiere 4 texturas")
  local sw, sh = opts.splatWidth or 64, opts.splatHeight or 64
  local splatData = love.image.newImageData(sw, sh)
  splatData:mapPixel(function() return 1, 0, 0, 0 end)
  local splatImg = love.graphics.newImage(splatData)
  splatImg:setFilter("linear", "linear")
  splatImg:setWrap("clamp", "clamp")

  for _, tex in ipairs(opts.textures) do
    tex:setWrap("repeat", "repeat")
  end

  local shader = love.graphics.newShader("shaders/terrain_splat.glsl")
  local self = {
    shader = shader,
    textures = opts.textures,
    splatData = splatData,
    splatImg = splatImg,
    sw = sw, sh = sh,
    tileScale = opts.tileScale or { 12, 8 },
    depth = opts.depth or 0.18,
  }

  -- Pinta un pincel suave en el splatmap (channel: 1=R, 2=G, 3=B, 4=A) en coords normalizadas (0..1)
  function self:paint(nx, ny, radiusNorm, channel, strength)
    strength = clamp(strength or 1, 0, 1)
    local cx, cy = nx * (self.sw - 1), ny * (self.sh - 1)
    local rx, ry = math.max(1, radiusNorm * self.sw), math.max(1, radiusNorm * self.sh)
    local x0, x1 = math.max(0, math.floor(cx - rx)), math.min(self.sw - 1, math.ceil(cx + rx))
    local y0, y1 = math.max(0, math.floor(cy - ry)), math.min(self.sh - 1, math.ceil(cy + ry))
    for y = y0, y1 do
      for x = x0, x1 do
        local d = math.sqrt(((x - cx) / rx) ^ 2 + ((y - cy) / ry) ^ 2)
        if d < 1 then
          local w = (1 - d * d) * strength
          local r, g, b, a = self.splatData:getPixel(x, y)
          local c = { r, g, b, a }
          for i = 1, 4 do
            c[i] = i == channel and clamp(c[i] + w, 0, 1) or clamp(c[i] * (1 - w * 0.85), 0, 1)
          end
          local sum = math.max(0.0001, c[1] + c[2] + c[3] + c[4])
          self.splatData:setPixel(x, y, c[1] / sum, c[2] / sum, c[3] / sum, c[4] / sum)
        end
      end
    end
    self.splatImg:replacePixels(self.splatData)
  end

  function self:draw(x, y, w, h)
    local g = love.graphics
    g.push("all")
    g.setShader(self.shader)
    self.shader:send("u_tex0", self.textures[1])
    self.shader:send("u_tex1", self.textures[2])
    self.shader:send("u_tex2", self.textures[3])
    self.shader:send("u_tex3", self.textures[4])
    self.shader:send("u_tileScale", self.tileScale)
    self.shader:send("u_depth", self.depth)
    g.setColor(1, 1, 1, 1)
    g.draw(self.splatImg, x, y, 0, w / self.sw, h / self.sh)
    g.pop()
  end

  function self:release()
    if self.shader then self.shader:release(); self.shader = nil end
    if self.splatImg then self.splatImg:release(); self.splatImg = nil end
    if self.splatData then self.splatData:release(); self.splatData = nil end
  end

  return self
end

return TerrainBlend
