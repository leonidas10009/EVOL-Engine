-- Módulo reutilizable de Agua Estilizada PBR para EVOL Engine (charcos, estanques, ríos).
-- Combina sprites pintados a mano (silueta orgánica) con el shader dedicado shaders/water_surface.glsl:
--   * Reflejos dinámicos de luces cercanas + Fresnel
--   * Caústicas Voronoi animadas
--   * Profundidad y espuma de orilla respetando la silueta alfa exacta del sprite
--   * Ondas interactivas al paso de cualquier actor + salpicaduras/ondas de lluvia en el suelo
local evol = require("src.engine.evol")
local Water = {}
Water.__index = Water

local min, max, sqrt, floor, sin = math.min, math.max, math.sqrt, math.floor, math.sin

function Water.new(opts)
  opts = opts or {}
  return setmetatable({
    shader = evol.graphics.newShader("shaders/water_surface.glsl"),
    bodies = {},
    ripples = {},
    splashFrames = opts.splashFrames,
    rippleFrames = opts.rippleFrames,
    time = 0,
    lastStepX = nil,
    lastStepY = nil,
  }, Water)
end

-- Añade un cuerpo de agua (charco, estanque, río) con sprite estático o animado
-- spec = { x, y, sprite (o frames), scale, tint, alpha, caustics, depthDarken, fps }
function Water:addBody(spec)
  local body = {
    x = spec.x or 0,
    y = spec.y or 0,
    sprite = spec.sprite,
    frames = spec.frames,
    fps = spec.fps or 8,
    phase = spec.phase or (#self.bodies * 1.7),
    scale = spec.scale or 1,
    tint = spec.tint or { 0.68, 0.78, 0.88 },
    alpha = spec.alpha or 0.80,
    caustics = spec.caustics or 0.40,
    depthDarken = spec.depthDarken or 0.65,
  }
  self.bodies[#self.bodies + 1] = body
  return body
end

-- Dispara una onda interactiva en (wx, wy)
function Water:spawnRipple(wx, wy)
  self.ripples[#self.ripples + 1] = { x = wx, y = wy, age = 0, duration = 0.85 }
  if #self.ripples > 12 then table.remove(self.ripples, 1) end
end

function Water:update(dt, actorX, actorY)
  dt = min(dt or 0, 0.05)
  self.time = self.time + dt

  -- Avanzar ondas activas
  for i = #self.ripples, 1, -1 do
    local r = self.ripples[i]
    r.age = r.age + dt / r.duration
    if r.age >= 1 then table.remove(self.ripples, i) end
  end

  -- Detectar pisadas del actor dentro de cualquier cuerpo de agua
  if actorX and actorY then
    local moved = 0
    if self.lastStepX then
      local dx, dy = actorX - self.lastStepX, actorY - self.lastStepY
      moved = sqrt(dx * dx + dy * dy)
    end
    if not self.lastStepX or moved >= 22 then
      for _, b in ipairs(self.bodies) do
        local img = b.frames and b.frames[1] or b.sprite
        if img then
          local rw = img:getWidth() * b.scale * 0.45
          local rh = img:getHeight() * b.scale * 0.45
          local dx, dy = (actorX - b.x) / max(1, rw), (actorY - b.y) / max(1, rh)
          if (dx * dx + dy * dy) <= 1.0 then
            self:spawnRipple(actorX, actorY)
            self.lastStepX, self.lastStepY = actorX, actorY
            break
          end
        end
      end
    end
  end
end

function Water:draw(camera, lights, wetness)
  if not camera then return end
  local g = evol.graphics
  local z = camera.zoom or 1
  local W, H = g.getDimensions()

  g.push("all")
  g.setBlendMode("alpha")
  g.setShader(self.shader)
  self.shader:send("u_time", self.time)

  for _, b in ipairs(self.bodies) do
    local img = b.sprite
    if b.frames and #b.frames > 0 then
      local fi = 1 + floor(self.time * b.fps + b.phase) % #b.frames
      img = b.frames[fi]
    end
    if img then
      local iw, ih = img:getDimensions()
      local worldW, worldH = iw * b.scale, ih * b.scale
      local sx, sy = camera:toScreen(b.x, b.y)
      local pw, ph = worldW * z, worldH * z
      if sx + pw > 0 and sx - pw < W and sy + ph > 0 and sy - ph < H then
        -- Seleccionar las 4 luces más cercanas a este cuerpo de agua
        local nearL = {}
        for _, l in ipairs(lights or {}) do
          local dx, dy = l.x - b.x, l.y - b.y
          nearL[#nearL + 1] = { l = l, d2 = dx * dx + dy * dy }
        end
        table.sort(nearL, function(a, c) return a.d2 < c.d2 end)
        local lPos, lCol = {}, {}
        local nL = min(4, #nearL)
        for i = 1, 4 do
          local entry = nearL[i]
          if entry then
            local l = entry.l
            lPos[i] = { l.x, l.y, l.radius or 240, l.intensity or 0.8 }
            lCol[i] = { l.color[1] or 1, l.color[2] or 0.8, l.color[3] or 0.5 }
          else
            lPos[i] = { 0, 0, 1, 0 }
            lCol[i] = { 0, 0, 0 }
          end
        end

        -- Seleccionar hasta 4 ondas cercanas activas
        local rPos, rAge = {}, {}
        local nR = 0
        for _, r in ipairs(self.ripples) do
          if nR < 4 then
            local dx, dy = r.x - b.x, r.y - b.y
            if dx * dx + dy * dy < (max(worldW, worldH) * 0.9) ^ 2 then
              nR = nR + 1
              rPos[nR] = { r.x, r.y }
              rAge[nR] = r.age
            end
          end
        end
        for i = nR + 1, 4 do
          rPos[i] = { 0, 0 }
          rAge[i] = 1.0
        end

        self.shader:send("u_worldPos", { b.x, b.y })
        self.shader:send("u_worldSize", { worldW, worldH })
        self.shader:send("u_waterTint", b.tint)
        self.shader:send("u_caustics", b.caustics)
        self.shader:send("u_depthDarken", b.depthDarken)
        self.shader:send("u_lightCount", nL)
        self.shader:send("u_lightPos", unpack(lPos))
        self.shader:send("u_lightCol", unpack(lCol))
        self.shader:send("u_rippleCount", nR)
        self.shader:send("u_ripplePos", unpack(rPos))
        self.shader:send("u_rippleAge", unpack(rAge))

        g.setColor(1, 1, 1, b.alpha)
        g.draw(img, sx, sy, 0, b.scale * z, b.scale * z, iw * 0.5, ih * 0.5)
      end
    end
  end

  -- Salpicaduras de gotas y ondas en el suelo cuando la humedad/lluvia está activa
  wetness = wetness or 0
  if wetness > 0.30 and self.splashFrames and self.rippleFrames then
    g.setShader()
    g.setBlendMode("add")
    local rainIntensity = min(1, (wetness - 0.30) / 0.60)
    local count = floor(10 + rainIntensity * 14)
    for i = 1, count do
      local period = 0.55 + (i % 5) * 0.14
      local cycle = floor((self.time + i * 0.37) / period)
      local frac = ((self.time + i * 0.37) % period) / period
      local hx = sin(cycle * 127.1 + i * 311.7) * 43758.5453
      local hy = sin(cycle * 269.5 + i * 183.3) * 43758.5453
      hx, hy = hx - floor(hx), hy - floor(hy)
      local wx = camera.x + (hx - 0.5) * (W / max(0.4, z))
      local wy = camera.y + (hy - 0.5) * (H / max(0.4, z))
      local sx, sy = camera:toScreen(wx, wy)
      local frames = (i % 2 == 0) and self.splashFrames or self.rippleFrames
      local fi = 1 + min(#frames - 1, floor(frac * #frames))
      local img = frames[fi]
      local iw, ih = img:getDimensions()
      local sc = ((i % 2 == 0) and 0.22 or 0.26) * z
      g.setColor(0.58, 0.78, 0.96, (1 - frac) * 0.42 * rainIntensity)
      g.draw(img, sx, sy, 0, sc, sc, iw * 0.5, ih * 0.5)
    end
  end

  g.pop()
end

function Water:release()
  if self.shader then self.shader:release(); self.shader = nil end
end

return Water
