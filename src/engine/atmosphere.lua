-- Director de Atmósfera Orgánica para EVOL Engine.
-- Integra 6 tecnologías ambientales modernas en un único subsistema reutilizable:
--   1. Niebla Volumétrica Reactiva en GPU (espacio de mundo + estela del jugador + light scattering).
--   2. Sombras de Nubes + God Rays Volumétricos acoplados en espacio de mundo.
--   3. Humedad Dinámica Global (u_wetness + ondas de lluvia en terreno PBR).
--   4. Viento Orgánico con Ráfagas Espaciales en vegetación (árboles, arbustos, hierba).
--   5. Micro-vida Ambiental guiada por Curl Noise (luciérnagas, esporas, brasas, polvo arcano).
--   6. Interpolación suave de Atmósfera por Bioma + Ciclo Día/Noche.
local evol = require("src.engine.evol")
local Atmosphere = {}
Atmosphere.__index = Atmosphere

local sin, cos, floor, sqrt, max, min = math.sin, math.cos, math.floor, math.sqrt, math.max, math.min

local function lerp(a, b, t) return a + (b - a) * t end
local function clamp(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end

-- Ruido determinista suave para Curl Noise 2D (campo vectorial sin divergencia)
local function hash2(ix, iy)
  local n = sin(ix * 127.1 + iy * 311.7) * 43758.5453
  return n - floor(n)
end

local function vnoise(x, y)
  local ix, iy = floor(x), floor(y)
  local fx, fy = x - ix, y - iy
  local u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
  local a = hash2(ix, iy)
  local b = hash2(ix + 1, iy)
  local c = hash2(ix, iy + 1)
  local d = hash2(ix + 1, iy + 1)
  return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
end

local function curlNoise(x, y)
  local eps = 0.04
  local dNdy = (vnoise(x, y + eps) - vnoise(x, y - eps)) / (2 * eps)
  local dNdx = (vnoise(x + eps, y) - vnoise(x - eps, y)) / (2 * eps)
  return dNdy, -dNdx
end

Atmosphere.BIOMES = {
  temple_night = {
    ambient = { 0.036, 0.044, 0.082 },
    fogDensity = 0.0, fogColor = { 0.04, 0.05, 0.10 },
    cloudDensity = 0.0, rayStrength = 0.08, rayColor = { 0.58, 0.72, 1.0 },
    wetness = 0.0, windX = 8, windY = 2,
    motes = "fireflies", moteColor = { 1.0, 0.88, 0.42 },
  },
  camp = {
    ambient = { 0.040, 0.048, 0.088 },
    fogDensity = 0.0, fogColor = { 0.05, 0.06, 0.11 },
    cloudDensity = 0.0, rayStrength = 0.08, rayColor = { 1.0, 0.84, 0.56 },
    wetness = 0.0, windX = 10, windY = 3,
    motes = "fireflies", moteColor = { 1.0, 0.90, 0.44 },
  },
  sanctuary = {
    ambient = { 0.036, 0.046, 0.086 },
    fogDensity = 0.0, fogColor = { 0.05, 0.08, 0.14 },
    cloudDensity = 0.0, rayStrength = 0.12, rayColor = { 0.48, 0.86, 1.0 },
    wetness = 0.0, windX = 10, windY = 3,
    motes = "dust", moteColor = { 0.44, 0.88, 1.0 },
  },
  spores = {
    ambient = { 0.07, 0.14, 0.15 },
    fogDensity = 0.80, fogColor = { 0.05, 0.17, 0.16 },
    cloudDensity = 0.22, rayStrength = 0.18, rayColor = { 0.36, 0.94, 0.74 },
    wetness = 0.32, windX = 12, windY = 6,
    motes = "spores", moteColor = { 0.32, 0.96, 0.78 },
  },
  wolves = {
    ambient = { 0.07, 0.10, 0.18 },
    fogDensity = 0.44, fogColor = { 0.07, 0.11, 0.19 },
    cloudDensity = 0.54, rayStrength = 0.08, rayColor = { 0.55, 0.74, 0.96 },
    wetness = 0.92, windX = 48, windY = 16,
    motes = "fireflies", moteColor = { 0.58, 0.82, 1.0 },
  },
  watch = {
    ambient = { 0.11, 0.14, 0.22 },
    fogDensity = 0.42, fogColor = { 0.13, 0.17, 0.26 },
    cloudDensity = 0.28, rayStrength = 0.26, rayColor = { 0.72, 0.88, 1.0 },
    wetness = 0.22, windX = 32, windY = 10,
    motes = "dust", moteColor = { 0.80, 0.92, 1.0 },
  },
  cloister = {
    ambient = { 0.07, 0.07, 0.16 },
    fogDensity = 0.82, fogColor = { 0.08, 0.05, 0.15 },
    cloudDensity = 0.14, rayStrength = 0.10, rayColor = { 0.72, 0.52, 1.0 },
    wetness = 0.14, windX = 16, windY = -5,
    motes = "dust", moteColor = { 0.76, 0.52, 1.0 },
  },
  boss_arena = {
    ambient = { 0.07, 0.10, 0.19 },
    fogDensity = 0.48, fogColor = { 0.05, 0.10, 0.18 },
    cloudDensity = 0.0, rayStrength = 0.58, rayColor = { 0.30, 0.86, 1.0 },
    wetness = 0.24, windX = 10, windY = 4,
    motes = "dust", moteColor = { 0.34, 0.90, 1.0 },
  },
}

local function makePixel()
  local d = evol.image.newImageData(1, 1)
  d:setPixel(0, 0, 1, 1, 1, 1)
  local img = evol.graphics.newImage(d)
  d:release()
  return img
end

local function makeGlowSprite()
  local size = 32
  local d = evol.image.newImageData(size, size)
  local mid = (size - 1) * 0.5
  d:mapPixel(function(x, y)
    local dist = sqrt((x - mid) ^ 2 + (y - mid) ^ 2) / mid
    local a = clamp(1 - dist, 0, 1)
    a = a * a * (3 - 2 * a)
    return 1, 1, 1, a
  end)
  local img = evol.graphics.newImage(d)
  img:setFilter("linear", "linear")
  d:release()
  return img
end

function Atmosphere.new(opts)
  opts = opts or {}
  local initial = Atmosphere.BIOMES[opts.biome or "camp"] or Atmosphere.BIOMES.camp
  local rng = evol.math.newRandomGenerator(opts.seed or 9021)
  local self = setmetatable({
    time = 0,
    hour = opts.hour or 20.5, -- Crepúsculo / noche mágica por defecto
    daySpeed = opts.daySpeed or 0, -- horas por segundo (0 = estático)
    worldW = opts.worldW or 3072,
    worldH = opts.worldH or 2048,
    fogShader = evol.graphics.newShader("shaders/volumetric_fog.glsl"),
    cloudShader = evol.graphics.newShader("shaders/cloud_godrays.glsl"),
    whitePixel = makePixel(),
    glowSprite = makeGlowSprite(),
    rng = rng,
    -- Estado actual suavemente interpolado
    ambient = { initial.ambient[1], initial.ambient[2], initial.ambient[3] },
    fogDensity = initial.fogDensity,
    fogColor = { initial.fogColor[1], initial.fogColor[2], initial.fogColor[3] },
    cloudDensity = initial.cloudDensity,
    rayStrength = initial.rayStrength,
    rayColor = { initial.rayColor[1], initial.rayColor[2], initial.rayColor[3] },
    wetness = initial.wetness,
    windX = initial.windX,
    windY = initial.windY,
    moteColor = { initial.moteColor[1], initial.moteColor[2], initial.moteColor[3] },
    target = initial,
    motes = {},
    embers = {},
    windNodes = {},
  }, Atmosphere)

  -- Poblar partículas de micro-vida guiadas por Curl Noise
  local count = opts.moteCount or 64
  for i = 1, count do
    self.motes[i] = {
      x = rng:random() * self.worldW,
      y = rng:random() * self.worldH,
      vx = 0, vy = 0,
      phase = rng:random() * 6.283,
      speed = 0.7 + rng:random() * 0.9,
      size = 0.24 + rng:random() * 0.34,
      warm = rng:random() < 0.32,
    }
  end
  return self
end

function Atmosphere:setBiome(idOrProfile)
  local prof = type(idOrProfile) == "string" and Atmosphere.BIOMES[idOrProfile] or idOrProfile
  if prof then self.target = prof end
end

-- Registra una entidad de vegetación (árbol, arbusto, hierba) para viento orgánico con ráfagas
function Atmosphere:registerWindNode(entity, amp, freq)
  if not entity then return end
  self.windNodes[#self.windNodes + 1] = {
    entity = entity,
    baseRot = entity.rotation or 0,
    baseScaleX = entity.scaleX or entity.scale or 1,
    amp = amp or 0.032,
    freq = freq or (1.35 + self.rng:random() * 0.55),
    phase = (entity.x * 0.008 + entity.y * 0.005) + self.rng:random() * 1.4,
  }
end

-- Registra un foco de brasas/cenizas (hogueras y braseros)
function Atmosphere:registerEmberSource(x, y, color)
  local col = color or { 1.0, 0.54, 0.18 }
  for _ = 1, 7 do
    self.embers[#self.embers + 1] = {
      ox = x, oy = y,
      x = x + (self.rng:random() - 0.5) * 34,
      y = y - self.rng:random() * 48,
      life = self.rng:random(),
      speed = 18 + self.rng:random() * 24,
      phase = self.rng:random() * 6.283,
      size = 0.14 + self.rng:random() * 0.16,
      color = col,
    }
  end
end

function Atmosphere:update(dt, actorX, actorY, terrainSplat, frame)
  dt = min(dt or 0, 0.05)
  self.time = self.time + dt
  if self.daySpeed ~= 0 then
    self.hour = (self.hour + dt * self.daySpeed) % 24
  end

  -- 1. Interpolación suave de parámetros del bioma actual
  local k = min(1, dt * 1.65)
  local t = self.target
  for i = 1, 3 do
    self.ambient[i] = lerp(self.ambient[i], t.ambient[i], k)
    self.fogColor[i] = lerp(self.fogColor[i], t.fogColor[i], k)
    self.rayColor[i] = lerp(self.rayColor[i], t.rayColor[i], k)
    self.moteColor[i] = lerp(self.moteColor[i], t.moteColor[i], k)
  end
  self.fogDensity = lerp(self.fogDensity, t.fogDensity, k)
  self.cloudDensity = lerp(self.cloudDensity, t.cloudDensity, k)
  self.rayStrength = lerp(self.rayStrength, t.rayStrength, k)
  self.wetness = lerp(self.wetness, t.wetness, k)
  self.windX = lerp(self.windX, t.windX, k)
  self.windY = lerp(self.windY, t.windY, k)

  -- Modulación sutil por ciclo día/noche (si daySpeed > 0 o se ajusta hour)
  local dayFactor = max(0, cos((self.hour - 13) * math.pi / 12))
  if frame and frame.ambient then
    frame.ambient[1] = self.ambient[1] + dayFactor * 0.045
    frame.ambient[2] = self.ambient[2] + dayFactor * 0.040
    frame.ambient[3] = self.ambient[3] + dayFactor * 0.030
  end

  -- 2. Actualizar humedad dinámica y tiempo del terreno PBR
  if terrainSplat then
    terrainSplat.wetness = self.wetness
    terrainSplat.time = self.time
  end

  -- 3. Viento orgánico con ráfagas espaciales en vegetación
  local windMag = sqrt(self.windX * self.windX + self.windY * self.windY)
  local windScale = clamp(windMag / 28, 0.55, 2.2)
  for _, n in ipairs(self.windNodes) do
    local e = n.entity
    -- Onda de ráfaga que recorre el bosque en espacio de mundo
    local gust = 0.72 + 0.42 * sin(self.time * 0.85 - e.x * 0.0024 - e.y * 0.0014)
    local sway = sin(self.time * n.freq * windScale + n.phase) * n.amp * windScale * gust
    e.rotation = n.baseRot + sway
  end

  -- 4. Micro-vida ambiental guiada por Curl Noise + repulsión suave al paso del jugador
  local ax, ay = actorX or -9999, actorY or -9999
  for _, m in ipairs(self.motes) do
    local cx, cy = curlNoise(m.x * 0.0045 + self.time * 0.08, m.y * 0.0045 - self.time * 0.06)
    m.vx = lerp(m.vx, cx * 26 + self.windX * 0.14, min(1, dt * 3.0))
    m.vy = lerp(m.vy, cy * 26 + self.windY * 0.14, min(1, dt * 3.0))

    -- Repulsión suave cuando el jugador camina cerca
    local dx, dy = m.x - ax, m.y - ay
    local d2 = dx * dx + dy * dy
    if d2 < 90 * 90 and d2 > 1 then
      local d = sqrt(d2)
      local push = (1 - d / 90) * 65 * dt
      m.vx = m.vx + (dx / d) * push
      m.vy = m.vy + (dy / d) * push
    end

    m.x = (m.x + m.vx * dt) % self.worldW
    m.y = (m.y + m.vy * dt) % self.worldH
  end

  -- 5. Brasas ascendentes con turbulencia Curl Noise alrededor de hogueras
  for _, em in ipairs(self.embers) do
    em.life = em.life + dt * 0.55
    if em.life >= 1 then
      em.life = em.life - 1
      em.x = em.ox + (self.rng:random() - 0.5) * 32
      em.y = em.oy - 4 + (self.rng:random() - 0.5) * 14
    else
      local cx = sin(self.time * 2.8 + em.phase + em.life * 5.0) * 14 + self.windX * 0.25
      em.x = em.x + cx * dt
      em.y = em.y - em.speed * dt
    end
  end
end

-- Dibuja las capas atmosféricas integradas sobre la escena (nubes, niebla volumétrica, god rays, micro-vida)
function Atmosphere:draw(camera, actorX, actorY, lights, visionRadius)
  if not camera then return end
  local g = evol.graphics
  local W, H = g.getDimensions()
  local camPos = { camera.x, camera.y }
  local viewSize = { W, H }
  local zoom = camera.zoom or 1
  local windVec = { self.windX, self.windY }

  g.push("all")
  -- Capa 1: Sombras de nubes suaves en espacio de mundo
  if self.cloudDensity > 0.02 then
    g.setBlendMode("alpha")
    g.setShader(self.cloudShader)
    self.cloudShader:send("u_camPos", camPos)
    self.cloudShader:send("u_viewSize", viewSize)
    self.cloudShader:send("u_zoom", zoom)
    self.cloudShader:send("u_time", self.time)
    self.cloudShader:send("u_wind", windVec)
    self.cloudShader:send("u_cloudDensity", self.cloudDensity)
    self.cloudShader:send("u_rayStrength", self.rayStrength)
    self.cloudShader:send("u_rayColor", self.rayColor)
    self.cloudShader:send("u_pass", 0)
    g.setColor(1, 1, 1, 1)
    g.draw(self.whitePixel, 0, 0, 0, W, H)
  end

  -- Capa 2: Niebla volumétrica reactiva con Light Scattering de las 8 luces más cercanas
  if self.fogDensity > 0.02 then
    local nearLights = {}
    for _, l in ipairs(lights or {}) do
      local dx, dy = l.x - camera.x, l.y - camera.y
      nearLights[#nearLights + 1] = { l = l, d2 = dx * dx + dy * dy }
    end
    table.sort(nearLights, function(a, b) return a.d2 < b.d2 end)
    local posArr, colArr = {}, {}
    local nLights = min(8, #nearLights)
    for i = 1, 8 do
      local entry = nearLights[i]
      if entry then
        local l = entry.l
        posArr[i] = { l.x, l.y, l.radius or 240, l.intensity or 0.8 }
        colArr[i] = { l.color[1] or 1, l.color[2] or 0.8, l.color[3] or 0.5 }
      else
        posArr[i] = { 0, 0, 1, 0 }
        colArr[i] = { 0, 0, 0 }
      end
    end

    g.setBlendMode("alpha")
    g.setShader(self.fogShader)
    self.fogShader:send("u_camPos", camPos)
    self.fogShader:send("u_viewSize", viewSize)
    self.fogShader:send("u_zoom", zoom)
    self.fogShader:send("u_time", self.time)
    self.fogShader:send("u_wind", windVec)
    self.fogShader:send("u_density", self.fogDensity)
    self.fogShader:send("u_fogColor", self.fogColor)
    self.fogShader:send("u_actorPos", { actorX or camera.x, actorY or camera.y })
    self.fogShader:send("u_actorRadius", visionRadius or 210)
    self.fogShader:send("u_lightCount", nLights)
    self.fogShader:send("u_lightPos", unpack(posArr))
    self.fogShader:send("u_lightCol", unpack(colArr))
    g.setColor(1, 1, 1, 1)
    g.draw(self.whitePixel, 0, 0, 0, W, H)
  end

  -- Capa 3: God Rays Volumétricos acoplados a los huecos de las nubes
  if self.rayStrength > 0.02 then
    g.setBlendMode("add")
    g.setShader(self.cloudShader)
    self.cloudShader:send("u_camPos", camPos)
    self.cloudShader:send("u_viewSize", viewSize)
    self.cloudShader:send("u_zoom", zoom)
    self.cloudShader:send("u_time", self.time)
    self.cloudShader:send("u_wind", windVec)
    self.cloudShader:send("u_cloudDensity", self.cloudDensity)
    self.cloudShader:send("u_rayStrength", self.rayStrength)
    self.cloudShader:send("u_rayColor", self.rayColor)
    self.cloudShader:send("u_pass", 1)
    g.setColor(1, 1, 1, 1)
    g.draw(self.whitePixel, 0, 0, 0, W, H)
  end

  -- Capa 4: Micro-vida Ambiental (Curl Noise luciérnagas/esporas + brasas de hogueras)
  g.setShader()
  g.setBlendMode("add")
  local sprite = self.glowSprite
  local mc = self.moteColor
  for _, m in ipairs(self.motes) do
    local sx, sy = camera:toScreen(m.x, m.y)
    if sx > -24 and sx < W + 24 and sy > -24 and sy < H + 24 then
      local blink = 0.25 + 0.75 * (0.5 + 0.5 * sin(self.time * (1.8 * m.speed) + m.phase))
      local sc = m.size * zoom * (0.8 + 0.35 * blink)
      if m.warm then
        g.setColor(1.0, 0.88, 0.42, blink * 0.72)
      else
        g.setColor(mc[1], mc[2], mc[3], blink * 0.78)
      end
      g.draw(sprite, sx, sy, 0, sc, sc, 16, 16)
    end
  end
  for _, em in ipairs(self.embers) do
    local sx, sy = camera:toScreen(em.x, em.y)
    if sx > -16 and sx < W + 16 and sy > -16 and sy < H + 16 then
      local fade = sin(em.life * math.pi)
      local sc = em.size * zoom * (0.65 + 0.55 * (1 - em.life))
      g.setColor(em.color[1], em.color[2], em.color[3], fade * 0.90)
      g.draw(sprite, sx, sy, 0, sc, sc, 16, 16)
    end
  end

  g.pop()
end

function Atmosphere:release()
  if self.fogShader then self.fogShader:release(); self.fogShader = nil end
  if self.cloudShader then self.cloudShader:release(); self.cloudShader = nil end
  if self.whitePixel then self.whitePixel:release(); self.whitePixel = nil end
  if self.glowSprite then self.glowSprite:release(); self.glowSprite = nil end
end

return Atmosphere
