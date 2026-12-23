local evol = require("src.engine.evol")
local VFX = {}
local ShaderGraph = require("src.engine.shader_graph")
VFX.__index = VFX

local LAYERS = { ground = true, foreground = true, emission = true }

local function number(value, lower, upper, label)
  assert(type(value) == "number" and value >= lower and value <= upper, "Invalid VFX " .. label)
  return value
end

local function integer(value, lower, upper, label)
  number(value, lower, upper, label)
  assert(value % 1 == 0, "Invalid VFX " .. label)
  return value
end

local function range(value, lower, upper, label)
  local a, b = number(value[1], lower, upper, label), number(value[2], lower, upper, label)
  assert(a <= b, "Reversed VFX " .. label)
  return { a, b }
end

local function color(value)
  local c = value or { 1, 1, 1, 1 }
  return { number(c[1], 0, 1, "red"), number(c[2], 0, 1, "green"), number(c[3], 0, 1, "blue"),
    number(c[4] or 1, 0, 1, "alpha") }
end

local function newBrush()
  local size = 32
  local image = evol.image.newImageData(size, size)
  image:mapPixel(function(x, y)
    local radius = math.sqrt((x - 15.5)^2 + (y - 15.5)^2) / 15.5
    return 1, 1, 1, math.max(0, 1 - radius)^2
  end)
  local brush = evol.graphics.newImage(image)
  image:release()
  return brush
end

function VFX.new(definitions, options)
  local o = options or {}
  local maxParticles = integer(o.maxParticles or 256, 1, 4096, "particle budget")
  local maxAnimations = integer(o.maxAnimations or 32, 1, 256, "animation budget")
  local seed = integer(o.seed or 1, 0, 2147483647, "seed")
  local self = setmetatable({
    seed = seed, rng = evol.math.newRandomGenerator(seed),
    definitions = {}, particles = {}, animations = {}, emitters = {},
    maxParticles = maxParticles, maxAnimations = maxAnimations,
    brush = newBrush(), dropped = 0, time = 0, lights = {}, particleRate = 1,
  }, VFX)
  self.batch = evol.graphics.newSpriteBatch(self.brush, maxParticles, "stream")
  local images = {}
  self.images = images
  for name, effect in pairs(definitions) do
    assert(type(name) == "string" and name ~= "", "VFX definitions need names")
    local def = { layer = effect.layer or "foreground", rate = effect.rate }
    assert(LAYERS[def.layer], "Unknown VFX layer: " .. tostring(def.layer))
    if effect.particles then
      local p = effect.particles
      def.particles = {
        count = integer(p.count or 1, 1, 256, "burst count"),
        life = range(p.life, 0.01, 30, "lifetime"),
        vx = p.vx and range(p.vx, -10000, 10000, "horizontal speed") or { 0, 0 },
        vy = p.vy and range(p.vy, -10000, 10000, "vertical speed") or { 0, 0 },
        gravity = number(p.gravity or 0, -10000, 10000, "gravity"),
        spread = number(p.spread or 0, 0, 1000, "spread"),
        size = range(p.size, 0.1, 512, "size"),
        endScale = number(p.endScale or 1, 0, 10, "end scale"),
        color = color(p.color),
        endColor = p.endColor and color(p.endColor),
        drag = number(p.drag or 0, 0, 20, "drag"),
        stretch = number(p.stretch or 0, 0, 0.1, "stretch"),
        -- Módulos avanzados estilo Shuriken 2D (100% opcionales y retrocompatibles):
        shape = p.shape,                        -- { kind="cone"|"ring"|"circle"|"box"|"line", ... }
        colorOverLifetime = p.colorOverLifetime,-- { {t, {r,g,b,a}}, ... }
        sizeOverLifetime = p.sizeOverLifetime,  -- { {t, scale}, ... }
        noise = p.noise,                        -- { strength, frequency }
        collision = p.collision,                -- { floorY, bounce, dampen, killOnBounce, check }
        subEmitters = p.subEmitters,            -- { onDeath = "effect", onCollision = "effect" }
        angularVelocity = p.angularVelocity and range(p.angularVelocity, -100, 100, "angular velocity") or nil,
        sim = (p.noise ~= nil or p.collision ~= nil or p.angularVelocity ~= nil),
      }
      if p.graph then
        local source = assert(ShaderGraph.compilar(p.graph))
        def.particles.shader = evol.graphics.newShader(source)
      end
    end
    if effect.flipbook then
      local f, frames = effect.flipbook, {}
      assert(#f.frames > 0, "Empty VFX flipbook: " .. name)
      for i, path in ipairs(f.frames) do
        images[path] = images[path] or evol.graphics.newImage(path)
        frames[i] = images[path]
      end
      local fps = number(f.fps, 1, 120, "flipbook FPS")
      def.flipbook = { frames = frames, fps = fps, life = #frames / fps,
        width = number(f.width, 1, 1024, "flipbook width"), color = color(f.color) }
    end
    if effect.wave then
      local w = effect.wave
      def.wave = {
        life = number(w.life, 0.01, 10, "wave lifetime"),
        from = number(w.from, 1, 1024, "wave start diameter"),
        to = number(w.to, 1, 1024, "wave end diameter"),
        color = color(w.color),
      }
      self.waveShader = self.waveShader or evol.graphics.newShader("shaders/vfx_wave.glsl")
    end
    if effect.light then
      local l = effect.light
      def.light = {
        life = number(l.life, 0.01, 10, "light lifetime"),
        radius = number(l.radius, 1, 512, "light radius"),
        intensity = number(l.intensity, 0, 4, "light intensity"),
        color = color(l.color),
      }
    end
    assert(def.particles or def.flipbook or def.wave, "Empty VFX definition: " .. name)
    if def.rate then
      number(def.rate, 1, 240, "emission rate")
      assert(def.particles and not (def.flipbook or def.wave), "Continuous VFX must use particles only")
    end
    self.definitions[name] = def
  end
  return self
end

local function sample(rng, limits)
  return limits[1] + (limits[2] - limits[1]) * rng:random()
end

local function sampleGradientColor(stops, t)
  if t <= stops[1][1] then return stops[1][2] end
  local last = stops[#stops]
  if t >= last[1] then return last[2] end
  for i = 1, #stops - 1 do
    local s0, s1 = stops[i], stops[i + 1]
    if t >= s0[1] and t <= s1[1] then
      local f = (t - s0[1]) / math.max(1e-5, s1[1] - s0[1])
      local c0, c1 = s0[2], s1[2]
      return {
        c0[1] + (c1[1] - c0[1]) * f,
        c0[2] + (c1[2] - c0[2]) * f,
        c0[3] + (c1[3] - c0[3]) * f,
        (c0[4] or 1) + ((c1[4] or 1) - (c0[4] or 1)) * f,
      }
    end
  end
  return last[2]
end

local function sampleCurve(stops, t)
  if t <= stops[1][1] then return stops[1][2] end
  local last = stops[#stops]
  if t >= last[1] then return last[2] end
  for i = 1, #stops - 1 do
    local s0, s1 = stops[i], stops[i + 1]
    if t >= s0[1] and t <= s1[1] then
      local f = (t - s0[1]) / math.max(1e-5, s1[1] - s0[1])
      return s0[2] + (s1[2] - s0[2]) * f
    end
  end
  return last[2]
end

local function sampleShape(rng, shape, x, y, vx, vy, strength, direction)
  if not shape then return x, y, vx, vy end
  local kind = shape.kind
  if kind == "cone" then
    local baseAng = (shape.angle or (-math.pi * 0.5))
    local arc = shape.arc or 0.6
    local ang = baseAng + (rng:random() - 0.5) * arc
    local r = (shape.radius or 0) * rng:random()
    local spd = shape.speed and sample(rng, shape.speed) * strength or math.sqrt(vx * vx + vy * vy)
    return x + math.cos(ang) * r, y + math.sin(ang) * r, math.cos(ang) * spd * direction, math.sin(ang) * spd
  elseif kind == "ring" or kind == "circle" then
    local ang = rng:random() * math.pi * 2
    local rad = (kind == "ring") and (shape.radius or 32) or (math.sqrt(rng:random()) * (shape.radius or 32))
    local rSpd = shape.radialSpeed and (sample(rng, shape.radialSpeed) * strength) or 0
    return x + math.cos(ang) * rad, y + math.sin(ang) * rad, vx + math.cos(ang) * rSpd, vy + math.sin(ang) * rSpd
  elseif kind == "box" then
    local w, h = shape.width or 64, shape.height or 64
    return x + (rng:random() - 0.5) * w, y + (rng:random() - 0.5) * h, vx, vy
  elseif kind == "line" then
    local len = shape.length or 100
    local ang = shape.angle or 0
    local off = (rng:random() - 0.5) * len
    return x + math.cos(ang) * off, y + math.sin(ang) * off, vx, vy
  end
  return x, y, vx, vy
end

function VFX:_particle(def, x, y, age, strength, direction, depth)
  local p, rng = def.particles, self.rng
  local life = sample(rng, p.life)
  if age >= life then return 0 end
  if #self.particles >= self.maxParticles then
    self.dropped = self.dropped + 1
    return 0
  end
  local px = x + (rng:random() * 2 - 1) * p.spread
  local py = y
  local vx = sample(rng, p.vx) * strength * direction
  local vy = sample(rng, p.vy) * strength
  if p.shape then
    px, py, vx, vy = sampleShape(rng, p.shape, px, py, vx, vy, strength, direction)
  end
  self.particles[#self.particles + 1] = {
    def = p, layer = def.layer, age = age, life = life,
    x = px, y = py, vx = vx, vy = vy,
    size = sample(rng, p.size) * strength,
    rot = 0,
    angVel = p.angularVelocity and sample(rng, p.angularVelocity) or 0,
    seed = rng:random() * 100,
    bounces = 0,
    depth = depth or 0,
  }
  return 1
end

function VFX:play(name, x, y, options)
  local def = assert(self.definitions[name], "Unknown VFX: " .. tostring(name))
  local o = options or {}
  local strength = number(o.strength or 1, 0.1, 3, "strength")
  local direction = number(o.direction or 1, -1, 1, "direction")
  local depth = o._depth or 0
  number(x, -1e7, 1e7, "x")
  number(y, -1e7, 1e7, "y")
  local count = 0
  if def.particles then
    for _ = 1, math.max(1, math.floor(def.particles.count * self.particleRate + 0.5)) do
      count = count + self:_particle(def, x, y, 0, strength, direction, depth)
    end
  end
  if def.light and #self.lights < self.maxAnimations then
    local l = def.light
    self.lights[#self.lights + 1] = {
      x = x, y = y, age = 0, life = l.life, color = l.color,
      radius = l.radius * strength, initialIntensity = l.intensity * strength, intensity = l.intensity * strength,
    }
  end
  for _, key in ipairs({ "flipbook", "wave" }) do
    local part = def[key]
    if part then
      if #self.animations < self.maxAnimations then
        self.animations[#self.animations + 1] = {
          def = part, kind = key, layer = def.layer, age = 0, life = part.life, x = x, y = y, strength = strength,
        }
        count = count + 1
      else
        self.dropped = self.dropped + 1
      end
    end
  end
  return count
end

function VFX:setEmitter(id, name, x, y)
  assert(type(id) == "string" and id ~= "", "VFX emitter needs an identifier")
  local def
  if name then
    def = assert(self.definitions[name], "Unknown VFX: " .. tostring(name))
    assert(def.rate, "VFX emitter needs a rate")
    number(x, -1e7, 1e7, "x")
    number(y, -1e7, 1e7, "y")
  end
  for i, emitter in ipairs(self.emitters) do
    if emitter.id == id then
      if not name then
        table.remove(self.emitters, i)
        return
      end
      if emitter.name == name then
        emitter.x, emitter.y = x, y
        return
      end
      table.remove(self.emitters, i)
      break
    end
  end
  if not name then return end
  if #self.emitters >= self.maxAnimations then return false end
  self.emitters[#self.emitters + 1] = { id = id, name = name, def = def, x = x, y = y, carry = 0 }
  return true
end

local function ageItems(list, dt)
  local count = 0
  for _, item in ipairs(list) do
    item.age = item.age + dt
    if item.age < item.life then
      count = count + 1
      list[count] = item
    end
  end
  for i = #list, count + 1, -1 do list[i] = nil end
end

local function particleWorldPos(p)
  local def = p.def
  if def.sim then return p.x, p.y end
  local time, decay = p.age, 1
  local gravityDistance = def.gravity * p.age^2 * 0.5
  if def.drag > 0.0001 then
    decay = math.exp(-def.drag * p.age)
    time = (1 - decay) / def.drag
    gravityDistance = def.gravity * (p.age - time) / def.drag
  end
  return p.x + p.vx * time, p.y + p.vy * time + gravityDistance
end

function VFX:update(dt)
  number(dt, 0, 3600, "delta time")
  self.time = self.time + dt

  local subSpawns = {}
  local count = 0
  for _, p in ipairs(self.particles) do
    local def = p.def
    p.age = p.age + dt
    local died = (p.age >= p.life)

    -- Integración paso a paso solo para partículas con Noise, Collision o rotación angular
    if not died and def.sim then
      if def.noise then
        local freq = def.noise.frequency or 2.2
        local amp = def.noise.strength or 45
        local nx = math.sin(p.age * freq * 3.1 + p.seed) * amp
        local ny = math.cos(p.age * freq * 2.7 + p.seed * 1.3) * amp
        p.vx = p.vx + nx * dt
        p.vy = p.vy + ny * dt
      end
      p.vy = p.vy + def.gravity * dt
      if def.drag > 0.0001 then
        local d = math.exp(-def.drag * dt)
        p.vx, p.vy = p.vx * d, p.vy * d
      end
      p.x = p.x + p.vx * dt
      p.y = p.y + p.vy * dt
      p.rot = p.rot + (p.angVel or 0) * dt

      -- Colisión 2D (plano floorY o callback check(x, y))
      if def.collision then
        local col = def.collision
        local hit, nx, ny = false, 0, -1
        if col.floorY and p.y >= col.floorY and p.vy > 0 then
          p.y = col.floorY
          hit, nx, ny = true, 0, -1
        elseif col.check then
          hit, nx, ny = col.check(p.x, p.y)
          nx, ny = nx or 0, ny or -1
        end
        if hit then
          p.bounces = (p.bounces or 0) + 1
          local bounce = col.bounce or 0.55
          local dampen = 1 - (col.dampen or 0.15)
          local dot = p.vx * nx + p.vy * ny
          p.vx = (p.vx - 2 * dot * nx) * dampen
          p.vy = (p.vy - 2 * dot * ny) * bounce
          if def.subEmitters and def.subEmitters.onCollision and (p.depth or 0) < 2 then
            subSpawns[#subSpawns + 1] = { name = def.subEmitters.onCollision, x = p.x, y = p.y, depth = (p.depth or 0) + 1 }
          end
          if col.killOnBounce or (col.maxBounces and p.bounces > col.maxBounces) then
            died = true
          end
        end
      end
    end

    if not died then
      count = count + 1
      self.particles[count] = p
    elseif def.subEmitters and def.subEmitters.onDeath and (p.depth or 0) < 2 then
      local dx, dy = particleWorldPos(p)
      subSpawns[#subSpawns + 1] = { name = def.subEmitters.onDeath, x = dx, y = dy, depth = (p.depth or 0) + 1 }
    end
  end
  for i = #self.particles, count + 1, -1 do self.particles[i] = nil end

  for _, sp in ipairs(subSpawns) do
    if self.definitions[sp.name] then
      self:play(sp.name, sp.x, sp.y, { _depth = sp.depth })
    end
  end

  ageItems(self.animations, dt)
  ageItems(self.lights, dt)
  for _, light in ipairs(self.lights) do light.intensity = light.initialIntensity * (1 - light.age / light.life)^2 end
  for _, emitter in ipairs(self.emitters) do
    local rate = emitter.def.rate * self.particleRate
    local elapsed = emitter.carry + dt * rate
    local ecount = math.floor(elapsed)
    emitter.carry = elapsed - ecount
    local alive = math.min(ecount, math.ceil(emitter.def.particles.life[2] * rate))
    local visibleCount = math.min(alive, self.maxParticles - #self.particles)
    self.dropped = self.dropped + alive - visibleCount
    for i = visibleCount - 1, 0, -1 do
      self:_particle(emitter.def, emitter.x, emitter.y, (emitter.carry + i) / rate, 1, 1, 0)
    end
  end
end

function VFX:clear()
  self.particles, self.animations, self.emitters, self.lights = {}, {}, {}, {}
  self.rng:setSeed(self.seed)
  self.dropped = 0
  self.time = 0
end

function VFX:setQuality(profile)
  self.maxParticles = math.min(self.batch:getBufferSize(), profile.particles)
  self.particleRate = profile.particleRate
  while #self.particles > self.maxParticles do
    self.particles[#self.particles] = nil
    self.dropped = self.dropped + 1
  end
end

function VFX:release()
  for _, def in pairs(self.definitions) do
    if def.particles and def.particles.shader then def.particles.shader:release() end
  end
  for _, image in pairs(self.images) do image:release() end
  if self.waveShader then self.waveShader:release() end
  self.batch:release()
  self.brush:release()
end

function VFX:count(layer)
  local particles, animations = 0, 0
  for _, p in ipairs(self.particles) do
    if not layer or p.layer == layer then particles = particles + 1 end
  end
  for _, a in ipairs(self.animations) do
    if not layer or a.layer == layer then animations = animations + 1 end
  end
  return particles, animations
end

function VFX:draw(layer)
  assert(LAYERS[layer], "Unknown VFX layer: " .. tostring(layer))
  local particles, animations = self:count(layer)
  if particles == 0 and animations == 0 then return 0 end
  local g, batch = evol.graphics, self.batch
  local calls = 0
  g.push("all")
  g.setColor(1, 1, 1, 1)
  g.setShader()
  g.setBlendMode(layer == "emission" and "add" or "alpha", "alphamultiply")
  batch:clear()
  local currentShader
  local function flush()
    if batch:getCount() == 0 then return end
    g.setShader(currentShader)
    if currentShader and currentShader:hasUniform("tiempo") then currentShader:send("tiempo", self.time) end
    g.draw(batch)
    calls = calls + 1
    batch:clear()
  end
  for _, p in ipairs(self.particles) do
    if p.layer == layer then
      local t, def = p.age / p.life, p.def
      if def.shader ~= currentShader then flush(); currentShader = def.shader end
      local sizeMult = def.sizeOverLifetime and sampleCurve(def.sizeOverLifetime, t) or (1 + (def.endScale - 1) * t)
      local scale = p.size * sizeMult / 32
      if def.colorOverLifetime then
        local gc = sampleGradientColor(def.colorOverLifetime, t)
        batch:setColor(gc[1], gc[2], gc[3], gc[4])
      else
        local c, final = def.color, def.endColor or def.color
        batch:setColor(c[1] + (final[1] - c[1]) * t, c[2] + (final[2] - c[2]) * t,
          c[3] + (final[3] - c[3]) * t, (c[4] + (final[4] - c[4]) * t) * (1 - t)^2)
      end
      local px, py, vx, vy
      if def.sim then
        px, py, vx, vy = p.x, p.y, p.vx, p.vy
      else
        local time, decay = p.age, 1
        local gravityDistance = def.gravity * p.age^2 * 0.5
        if def.drag > 0.0001 then
          decay = math.exp(-def.drag * p.age)
          time = (1 - decay) / def.drag
          gravityDistance = def.gravity * (p.age - time) / def.drag
        end
        vx, vy = p.vx * decay, p.vy * decay + def.gravity * time
        px, py = p.x + p.vx * time, p.y + p.vy * time + gravityDistance
      end
      local angle = def.stretch > 0 and math.atan2(vy, vx) or (p.rot or 0)
      local stretch = 1 + math.min(8, math.sqrt(vx * vx + vy * vy) * def.stretch)
      batch:add(px, py, angle, scale * stretch, scale, 16, 16)
    end
  end
  flush()
  g.setShader()
  for _, a in ipairs(self.animations) do
    if a.layer == layer then
      local def, t = a.def, a.age / a.life
      local c = def.color
      g.setColor(c[1], c[2], c[3], c[4] * (1 - t))
      if a.kind == "flipbook" then
        local image = def.frames[math.min(#def.frames, math.floor(a.age * def.fps) + 1)]
        local scale = def.width * a.strength / image:getWidth()
        g.draw(image, a.x, a.y, 0, scale, scale, image:getWidth() / 2, image:getHeight() / 2)
      else
        local scale = (def.from + (def.to - def.from) * (1 - (1 - t)^2)) * a.strength / 32
        g.setShader(self.waveShader)
        self.waveShader:send("u_progress", t)
        g.draw(self.brush, a.x, a.y, 0, scale, scale * 0.55, 16, 16)
        g.setShader()
      end
      calls = calls + 1
    end
  end
  g.pop()
  return calls
end

return VFX
