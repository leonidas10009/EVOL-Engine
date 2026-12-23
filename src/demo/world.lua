-- Mundo de la demo "Lumen 2D": escena nocturna procedural, 640+ sprites y 10 luces.
local Scene = require("src.engine.scene")
local Camera = require("src.engine.camera")
local Materials = require("src.engine.materials")

local World = {}
World.__index = World

local floor, abs, sqrt, sin, cos, min, max = math.floor, math.abs, math.sqrt, math.sin, math.cos, math.min, math.max
local pi = math.pi
local TWO_PI = pi * 2

local WORLD_W, WORLD_H = 2400, 1500
local SPAWN_X, SPAWN_Y = 1230, 820
local PLAYER_SCALE = 1.15
local PLAYER_FOOT = 38 * PLAYER_SCALE -- del centro del sprite a los pies
local PLAYER_RADIUS = 13

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi else return v end
end

-- Generador pseudoaleatorio determinista xorshift32 con el módulo bit de LuaJIT.
-- Los resultados de `bit` son enteros con signo de 32 bits: se normalizan a
-- [0, 1) pasando siempre por un entero sin signo antes de dividir.
local function makeRng(seed)
  local okBit, bit = pcall(require, "bit")
  local TWO32 = 4294967296
  local state = seed % TWO32
  if state < 0 then state = state + TWO32 end
  if state == 0 then state = 0x9E3779B9 end
  local function nextU32()
    if okBit then
      local x = state
      x = bit.bxor(x, bit.lshift(x, 13))
      x = bit.bxor(x, bit.rshift(x, 17))
      x = bit.bxor(x, bit.lshift(x, 5))
      state = x
    else
      state = (state * 1664525 + 1013904223) % TWO32
    end
    local u = state % TWO32
    if u < 0 then u = u + TWO32 end
    return u
  end
  return function(a, b)
    local r = nextU32() / TWO32
    if a == nil then return r end
    return a + (b - a) * r
  end
end

-- Propiedades de cada tipo de prop: material, desplazamiento base->centro, capa,
-- radio de colisión (en píxeles de textura) y huella en el suelo.
local TopDown = require("src.engine.topdown")

local function makeProps(mats)
  return {
    tree       = { mat = mats.tree,       base = 108, layer = 2, solid = true,  cr = 19, foot = 24 },
    bush       = { mat = mats.bush,       base = 38,  layer = 2, solid = false,          foot = 26 },
    rock       = { mat = mats.rock,       base = 34,  layer = 2, solid = true,  cr = 28, foot = 30 },
    tuft       = { mat = mats.tuft,       base = 22,  layer = 4, solid = false,          foot = 15 },
    crate      = { mat = mats.crate,      base = 32,  layer = 3, solid = true,  cr = 52, foot = 34,
      halfWidth = 47, halfHeight = 22, height = 55 },
    pillar     = { mat = mats.pillar,     base = 72,  layer = 3, solid = true,  cr = 24, foot = 26 },
    runePillar = { mat = mats.runePillar, base = 72,  layer = 3, solid = true,  cr = 24, foot = 26, emissionColor = { 0.42, 0.82, 1.0, 1.0 } },
    crystal    = { mat = mats.crystal,    base = 46,  layer = 3, solid = true,  cr = 22, foot = 22 },
    brazier    = { mat = mats.brazier,    base = 62,  layer = 3, solid = true,  cr = 21, foot = 24, emissionColor = { 1.0, 0.74, 0.42, 1.0 } },
  }
end

function World.new(mats, opts)
  opts = opts or {}
  local self = setmetatable({}, World)
  local W, H = WORLD_W, WORLD_H
  local scene = Scene.new({ width = W, height = H, cellSize = 200 })
  self.scene = scene
  self.materials = mats
  self.bounds = { x = 0, y = 0, w = W, h = H }
  self.W, self.H = W, H
  self.time = 0
  self.walkPhase = 0
  self.debugMode = 0
  self.cameraFollow = true

  local props = makeProps(mats)
  local lights = {}
  self.lights = lights
  local placed = {}
  local exclusions = {
    { x = 1230, y = 800, r = 320 }, -- ruinas centrales
  }
  local rng = makeRng(0x51A7E2D3)
  local counts = {}

  local function spawn(kind, gx, gy, scale, o)
    o = o or {}
    local p = props[kind]
    local solid = o.solid
    if solid == nil then solid = p.solid end
    local e = scene:add(TopDown.place({
      material = p.mat,
      scale = scale,
      rotation = o.rotation or 0,
      layer = o.layer or p.layer,
      color = o.color,
      emissionColor = o.emissionColor or p.emissionColor,
      dynamic = o.dynamic or false,
      solid = solid,
      collisionRadius = (o.cr or p.cr or 1) * scale,
      collisionHalfWidth = p.halfWidth and p.halfWidth * scale,
      collisionHalfHeight = p.halfHeight and p.halfHeight * scale,
      shadowHeight = p.height and p.height * scale,
      contactShadow = kind == "crate",
      collisionOffsetY = p.base * scale,
      depthPlane = kind == "tuft" and TopDown.PLANE.ground or TopDown.PLANE.objects,
      boundRadius = o.boundRadius,
    }, gx, gy, p.base * scale))
    return e
  end
  self._spawn = spawn

  local function addGlow(x, y, scale, r, g, b, a)
    return scene:add({
      material = mats.glow, x = x, y = y, scale = scale, layer = 1,
      depthPlane = 0, additiveEmission = true,
      emissionColor = { r, g, b, a },
    })
  end

  local function addLight(def)
    def.baseX = def.x
    def.baseY = def.y
    def.baseIntensity = def.intensity
    def.phase = def.phase or (#lights * 1.7 + 0.3)
    lights[#lights + 1] = def
    return def
  end

  local function addExclusion(x, y, r)
    exclusions[#exclusions + 1] = { x = x, y = y, r = r }
  end

  local function isFree(gx, gy, radius, clearance, skipExclusions)
    if not skipExclusions then
      for i = 1, #exclusions do
        local ex = exclusions[i]
        local dx, dy = ex.x - gx, ex.y - gy
        local rr = ex.r + radius
        if dx * dx + dy * dy < rr * rr then return false end
      end
    end
    for i = 1, #placed do
      local p = placed[i]
      local dx, dy = p.x - gx, p.y - gy
      local rr = p.r + radius + clearance
      if dx * dx + dy * dy < rr * rr then return false end
    end
    return true
  end

  -- 1) Ruinas centrales: anillo de 6 pilares rúnicos -------------------------
  for k = 0, 5 do
    local ang = k * pi / 3
    local gx = 1230 + cos(ang) * 250
    local gy = 800 + sin(ang) * 250
    spawn("runePillar", gx, gy, 1.0, {})
    placed[#placed + 1] = { x = gx, y = gy, r = props.runePillar.foot }
  end
  addGlow(1230, 790, 3.4, 0.28, 0.55, 0.9, 0.16)
  counts.runePillars = 6

  -- 2) Braseros con luz cálida ----------------------------------------------
  local brazierDefs = {
    { x = 700,  y = 545,  scale = 1.06 },
    { x = 1620, y = 480,  scale = 1.0 },
    { x = 1890, y = 1090, scale = 1.08 },
    { x = 820,  y = 1145, scale = 1.0 },
  }
  counts.braziers = 0
  for i = 1, #brazierDefs do
    local b = brazierDefs[i]
    local e = spawn("brazier", b.x, b.y, b.scale, {})
    placed[#placed + 1] = { x = b.x, y = b.y, r = props.brazier.foot * b.scale }
    addExclusion(b.x, b.y, 135)
    addGlow(e.x, e.y - 26 * b.scale, 2.8 * b.scale, 1.0, 0.55, 0.22, 0.5)
    addLight({
      name = "brasa_" .. i, kind = "brazier",
      owner = e.id,
      x = b.x, y = b.y - 84 * b.scale,
      radius = 470, color = { 1.0, 0.62, 0.32 }, intensity = 0.92,
      height = 0.62, specular = 0.5, specPower = 26,
      flicker = 0.07, fSpeed = 9.0, phase = i * 1.9,
    })
    counts.braziers = counts.braziers + 1
  end

  -- 3) Racimos de cristales con luz de color --------------------------------
  local crystalClusters = {
    { name = "cian",    x = 1230, y = 425,  tint = { 0.36, 0.82, 1.0 },  radius = 360, intensity = 0.95, phase = 0.4 },
    { name = "violeta", x = 2060, y = 770,  tint = { 0.72, 0.50, 1.0 },  radius = 350, intensity = 0.90, phase = 2.1 },
    { name = "esmeralda", x = 480, y = 1010, tint = { 0.42, 1.0, 0.68 }, radius = 350, intensity = 0.86, phase = 4.0 },
  }
  counts.crystalClusters = #crystalClusters
  for i = 1, #crystalClusters do
    local c = crystalClusters[i]
    local tint = c.tint
    local main = spawn("crystal", c.x, c.y + 6, 1.22, {
      rotation = -0.05, emissionColor = { tint[1], tint[2], tint[3], 1.0 },
    })
    spawn("crystal", c.x - 37, c.y + 14, 0.78, {
      rotation = -0.24, solid = false, emissionColor = { tint[1], tint[2], tint[3], 0.88 },
    })
    spawn("crystal", c.x + 35, c.y + 18, 0.68, {
      rotation = 0.26, solid = false, emissionColor = { tint[1] * 0.95, tint[2], tint[3], 0.82 },
    })
    spawn("crystal", c.x + 10, c.y + 24, 0.56, {
      rotation = 0.1, solid = false, emissionColor = { tint[1], tint[2], tint[3], 0.76 },
    })
    placed[#placed + 1] = { x = c.x, y = c.y + 6, r = 30 }
    addExclusion(c.x, c.y, 110)
    addGlow(c.x, c.y - 40, 3.1, tint[1], tint[2], tint[3], 0.38)
    addLight({
      name = "cristal_" .. c.name, kind = "crystal",
      owner = main.id,
      x = c.x, y = c.y - 58,
      radius = c.radius, color = { tint[1], tint[2], tint[3] }, intensity = c.intensity,
      height = 0.5, specular = 0.95, specPower = 42,
      flicker = 0.045, fSpeed = 3.2, phase = c.phase,
    })
    c.light = lights[#lights]
  end
  self.crystalClusters = crystalClusters

  -- 4) Dispersión de props --------------------------------------------------
  local function randomGround(marginX, marginTop, marginBottom)
    return rng(marginX, W - marginX), rng(marginTop, H - marginBottom)
  end

  local function scatter(n, kind, foot, clearance, choose, optsFn)
    local done, tries = 0, 0
    local maxTries = n * 90
    while done < n and tries < maxTries do
      tries = tries + 1
      local gx, gy, scale, rotation = choose()
      if gx then
        if isFree(gx, gy, foot * scale, clearance) then
          local o = optsFn and optsFn(scale, rotation) or { rotation = rotation }
          spawn(kind, gx, gy, scale, o)
          placed[#placed + 1] = { x = gx, y = gy, r = foot * scale }
          done = done + 1
        end
      end
    end
    counts[kind] = (counts[kind] or 0) + done
    return done
  end

  -- Árboles, preferentemente cerca del borde del mundo
  counts.trees = scatter(70, "tree", 24, 14, function()
    for _ = 1, 24 do
      local gx, gy = randomGround(80, 160, 60)
      local edge = min(gx, W - gx, min(gy, H - gy))
      if edge < 430 or rng() < 0.22 then
        return gx, gy, 0.82 + rng() * 0.42, 0
      end
    end
    return nil
  end)

  counts.bushes = scatter(128, "bush", 26, 10, function()
    local gx, gy = randomGround(40, 80, 20)
    return gx, gy, 0.8 + rng() * 0.45, (rng() - 0.5) * 0.3
  end)

  counts.rocks = scatter(116, "rock", 30, 12, function()
    local gx, gy = randomGround(60, 100, 40)
    return gx, gy, 0.7 + rng() * 0.45, (rng() - 0.5) * 0.5
  end)

  -- Cristales pequeños sueltos (algunos sólidos si son grandes)
  local crystalTints = {
    { 0.40, 0.82, 1.0 }, { 0.72, 0.50, 1.0 }, { 0.42, 1.0, 0.68 }, { 0.95, 0.62, 1.0 },
  }
  counts.extraCrystals = scatter(26, "crystal", 18, 10, function()
    local gx, gy = randomGround(90, 150, 60)
    return gx, gy, 0.46 + rng() * 0.38, (rng() - 0.5) * 0.6
  end, function(scale, rotation)
    local tint = crystalTints[floor(rng() * #crystalTints) + 1]
    return {
      rotation = rotation,
      solid = scale > 0.62,
      cr = 22,
      collisionOffsetY = 46 * scale,
      emissionColor = { tint[1], tint[2], tint[3], 0.86 },
    }
  end)

  -- Pilares sueltos
  counts.pillars = scatter(8, "pillar", 26, 16, function()
    local gx, gy = randomGround(150, 170, 120)
    return gx, gy, 0.85 + rng() * 0.2, 0
  end)
  counts.runePillars = (counts.runePillars or 0) + scatter(8, "runePillar", 26, 16, function()
    local gx, gy = randomGround(150, 170, 120)
    return gx, gy, 0.85 + rng() * 0.2, 0
  end)

  -- Cajas agrupadas alrededor de los puntos de interés
  local anchors = {}
  for i = 1, #brazierDefs do
    anchors[#anchors + 1] = { x = brazierDefs[i].x, y = brazierDefs[i].y, rMin = 92, rMax = 205, n = 2 }
  end
  for i = 1, #crystalClusters do
    anchors[#anchors + 1] = { x = crystalClusters[i].x, y = crystalClusters[i].y, rMin = 96, rMax = 180, n = 2 }
  end
  anchors[#anchors + 1] = { x = 1230, y = 800, rMin = 295, rMax = 440, n = 4 }
  anchors[#anchors + 1] = { x = 1700, y = 900, rMin = 60, rMax = 220, n = 2 }
  anchors[#anchors + 1] = { x = 620, y = 760, rMin = 60, rMax = 230, n = 2 }
  placed[#placed + 1] = { x = 1700, y = 900, r = 30 } -- evita solaparse con el ancla extra
  counts.crates = 0
  for a = 1, #anchors do
    local an = anchors[a]
    local made, tries = 0, 0
    while made < an.n and tries < 220 do
      tries = tries + 1
      local ang = rng() * TWO_PI
      local rad = rng(an.rMin, an.rMax)
      local gx, gy = an.x + cos(ang) * rad, an.y + sin(ang) * rad
      if gx > 70 and gx < W - 70 and gy > 120 and gy < H - 70 then
        local scale = 0.46 + rng() * 0.16
        if isFree(gx, gy, props.crate.cr * scale, 6, true) then
          local tint = 0.85 + rng() * 0.15
          spawn("crate", gx, gy, scale, { color = { tint, tint, tint, 1 } })
          placed[#placed + 1] = { x = gx, y = gy, r = props.crate.cr * scale }
          made = made + 1
          counts.crates = counts.crates + 1
        end
      end
    end
  end

  -- Matujos de hierba en primer plano
  counts.tufts = scatter(236, "tuft", 15, 6, function()
    local gx, gy = randomGround(30, 70, 15)
    return gx, gy, 0.75 + rng() * 0.5, 0
  end)
  self.counts = counts

  -- 5) Jugador y orbes ------------------------------------------------------
  local player = scene:add({
    material = mats.player,
    x = SPAWN_X, y = SPAWN_Y - PLAYER_FOOT,
    scale = PLAYER_SCALE, layer = 3, dynamic = true, solid = false,
    emissionColor = { 1.0, 0.92, 0.8, 1.0 },
  })
  self.player = player
  self.feetX, self.feetY = SPAWN_X, SPAWN_Y

  addLight({
    name = "farol", kind = "lantern",
    owner = player.id,
    x = SPAWN_X, y = SPAWN_Y,
    radius = 340, color = { 1.0, 0.78, 0.46 }, intensity = 0.86,
    height = 0.4, specular = 0.38, specPower = 22,
    flicker = 0.055, fSpeed = 10.5, phase = 0.9,
  })

  local wispDefs = {
    { rx = 94, ry = 42, speed = 0.85, phase = 0.0, color = { 1.0, 0.80, 0.42 }, scale = 1.55, bobAmp = 9, bobSpeed = 2.3 },
    { rx = 76, ry = 38, speed = -0.65, phase = pi * 0.9, color = { 0.48, 0.84, 1.0 }, scale = 1.4, bobAmp = 11, bobSpeed = 1.9 },
  }
  self.wisps = {}
  for i = 1, #wispDefs do
    local d = wispDefs[i]
    local e = scene:add({
      material = mats.wisp, x = SPAWN_X, y = SPAWN_Y - 30, scale = d.scale,
      layer = 3, dynamic = true, solid = false,
      emissionColor = { d.color[1], d.color[2], d.color[3], 0.95 },
    })
    local light = addLight({
      name = "orbe_" .. i, kind = "wisp",
      x = SPAWN_X, y = SPAWN_Y - 30,
      radius = 230, color = { d.color[1], d.color[2], d.color[3] }, intensity = 0.50,
      height = 0.35, specular = 0.7, specPower = 32,
      flicker = 0.05, fSpeed = 5.0, phase = i * 2.2,
    })
    self.wisps[i] = { entity = e, def = d, light = light }
  end

  -- Luz de barrido opcional (tecla L o --sweep): recorre la vista de un lado a
  -- otro por delante de la cámara. No se añade a `lights` hasta activarla, así
  -- que la escena por defecto mantiene sus 10 luces.
  self.sweep = {
    enabled = false,
    speed = 1.0,          -- rad/s: un recorrido completo cada ~6,3 s
    phase = -pi * 0.5,    -- empieza en el extremo izquierdo
    yOffset = 8,          -- altura respecto al centro de la cámara
    light = {
      name = "barrido", kind = "sweep",
      x = SPAWN_X, y = SPAWN_Y - PLAYER_FOOT - 22,
      radius = 520, color = { 0.78, 0.90, 1.0 }, intensity = 1.35,
      height = 0.55, specular = 0.85, specPower = 30,
      flicker = 0, fSpeed = 0, phase = 0,
      baseIntensity = 1.35,
    },
    glow = nil,
  }

  -- 6) Cámara, suelo y frame -------------------------------------------------
  local viewW = opts.width or love.graphics.getWidth()
  local viewH = opts.height or love.graphics.getHeight()
  self.camera = Camera.new({
    x = SPAWN_X, y = SPAWN_Y - PLAYER_FOOT - 22, zoom = 1.0, minZoom = 0.6, maxZoom = 1.8,
    width = viewW, height = viewH, bounds = self.bounds, followSpeed = 4.8,
  })

  local ground = mats.ground
  local fw, fh = W + 2048, H + 2048
  self.floor = {
    material = ground,
    quad = Materials.tiledQuad(ground, fw, fh),
    x = -1024, y = -1024,
    color = { 1, 1, 1, 1 },
  }
  self.frame = {
    depthSorted = true,
    shadowActor = { id = player.id, radius = PLAYER_RADIUS, height = mats.player.height * PLAYER_SCALE * 0.64 },
    floor = self.floor,
    ambient = { 0.055, 0.075, 0.14 },
    exposure = 1.15,
    emissionIntensity = 2.2,
    -- Acabado (curva smoothstep de PostFX: 0.30 equivale a la viñeta 0.58 anterior).
    vignette = 0.30,
    grain = 0.018,
    aberration = 0.5,
    bloomThreshold = 0.65,
    bloomSoftness = 0.2,
    time = 0,
    debugMode = 0,
    lights = lights,
  }

  self._hits = {}
  self:update(0, nil)
  return self
end

local function pushOutOfBox(fx, fy, left, top, right, bottom)
  local x, y = clamp(fx, left, right), clamp(fy, top, bottom)
  local dx, dy = fx - x, fy - y
  local d2 = dx * dx + dy * dy
  if d2 == 0 then
    local edge = min(fx - left, fy - top, right - fx, bottom - fy)
    if edge == fx - left then return left - PLAYER_RADIUS, fy end
    if edge == right - fx then return right + PLAYER_RADIUS, fy end
    if edge == fy - top then return fx, top - PLAYER_RADIUS end
    return fx, bottom + PLAYER_RADIUS
  end
  if d2 >= PLAYER_RADIUS * PLAYER_RADIUS then return fx, fy end
  local scale = PLAYER_RADIUS / sqrt(d2)
  return x + dx * scale, y + dy * scale
end

-- Resolve the circular player against each obstacle's ground footprint.
function World:_resolve(fx, fy)
  local scene = self.scene
  local hits = self._hits
  for _ = 1, 2 do
    scene:queryCircle(fx, fy, PLAYER_RADIUS, hits)
    for i = 1, #hits do
      local e = hits[i]
      local ex, ey = e.x, e.y + (e.collisionOffsetY or 0)
      local w, h = e.collisionHalfWidth, e.collisionHalfHeight
      if w and h then
        fx, fy = pushOutOfBox(fx, fy, ex - w, ey - h, ex + w, ey + h)
      else
        local dx, dy = fx - ex, fy - ey
        local d2 = dx * dx + dy * dy
        local minD = PLAYER_RADIUS + e.collisionRadius
        if d2 < minD * minD then
          local d = sqrt(d2)
          if d < 0.0001 then dx, dy, d = 0, 1, 1 end
          local push = minD - d
          fx = fx + dx / d * push
          fy = fy + dy / d * push
        end
      end
    end
    if self.lightingWalls then
      for _, wall in ipairs(self.lightingWalls) do
        fx, fy = pushOutOfBox(fx, fy, wall[1], wall[2], wall[3], wall[4])
      end
    end
  end
  local m = 34
  return clamp(fx, m, self.W - m), clamp(fy, m, self.H - m)
end

--- Avanza la simulación: jugador, orbes, luces y cámara.
-- input = { mx, my, sprint } (movimiento normalizado o sin normalizar).
function World:update(dt, input)
  dt = clamp(dt or 0, 0, 0.05)
  self.time = self.time + dt
  self.frame.time = self.time
  local t = self.time
  local player = self.player

  local mx, my, sprint = 0, 0, false
  if input then
    mx, my, sprint = input.mx or 0, input.my or 0, input.sprint or false
  end
  local len = sqrt(mx * mx + my * my)
  local moving = len > 0.01
  if len > 1 then mx, my = mx / len, my / len end
  local moveAmt = moving and min(1, len) or 0

  local speed = 255 * (sprint and 1.5 or 1.0)
  local fx, fy = self.feetX, self.feetY
  if moving and dt > 0 then
    fx = fx + mx * speed * dt
    fy = fy + my * speed * dt
    fx, fy = self:_resolve(fx, fy)
    self.feetX, self.feetY = fx, fy
  end

  self.walkPhase = self.walkPhase + dt * (2.6 + 9.4 * moveAmt)
  local bob = sin(self.walkPhase) * (0.5 + 1.9 * moveAmt)
  TopDown.place(player, fx, fy, PLAYER_FOOT - bob)
  self.frame.shadowActor.x, self.frame.shadowActor.y = fx, fy

  -- Luces estáticas (parpadeo) y farol del jugador
  for i = 1, #self.lights do
    local l = self.lights[i]
    local k = l.kind
    if k == "lantern" then
      l.x = player.x + 21.5 * PLAYER_SCALE + sin(t * 7.9 + l.phase) * 1.6
      l.y = player.y + 22.5 * PLAYER_SCALE + cos(t * 9.3 + l.phase) * 1.4
    elseif k == "brazier" then
      l.x = l.baseX + sin(t * 8.7 + l.phase) * 2.2
      l.y = l.baseY + cos(t * 7.1 + l.phase * 1.3) * 1.8
    elseif k == "crystal" then
      l.x = l.baseX + sin(t * 1.9 + l.phase) * 1.6
      l.y = l.baseY + cos(t * 2.3 + l.phase) * 1.3
    end
    if k ~= "wisp" then
      local s = t * (l.fSpeed or 1) + l.phase
      local flick = (l.flicker or 0) * (0.55 * sin(s) + 0.3 * sin(s * 2.37 + 1.3) + 0.15 * sin(s * 5.1 + 0.7))
      l.intensity = l.baseIntensity * (1 + flick)
    end
  end

  -- Orbes que orbitan al jugador
  for i = 1, #self.wisps do
    local w = self.wisps[i]
    local d = w.def
    local ang = t * d.speed + d.phase
    local cx, cy = player.x, player.y - 26
    local wx = cx + cos(ang) * d.rx
    local wy = cy + sin(ang) * d.ry * 0.8 + sin(t * d.bobSpeed + d.phase) * d.bobAmp - 10
    local e = w.entity
    e.x, e.y = wx, wy
    e.scale = d.scale * (1 + 0.16 * sin(t * 3.1 + d.phase))
    e.emissionColor[4] = 0.80 + 0.18 * sin(t * 4.2 + d.phase)
    local l = w.light
    l.x, l.y = wx, wy
    l.intensity = l.baseIntensity * (1 + 0.06 * sin(t * 6.0 + d.phase))
  end

  -- Cámara
  local cam = self.camera
  if self.cameraFollow then
    if dt > 0 then
      cam:follow(player.x, player.y - 22, dt, cam.followSpeed)
    else
      cam:moveTo(player.x, player.y - 22)
    end
  end
  cam:update(dt)

  self:_updateSweep()
end

-- Coloca la luz de barrido respecto a la vista actual: cruza la pantalla de
-- izquierda a derecha (y vuelta) y se mantiene siempre dentro del encuadre.
function World:_updateSweep()
  local sw = self.sweep
  if not sw.enabled then return end
  local cam = self.camera
  local halfW = cam.viewportWidth * 0.5 / cam.zoom
  local amp = max(120, halfW - 130)
  local ang = self.time * sw.speed + sw.phase
  local l = sw.light
  l.x = clamp(cam.x + sin(ang) * amp, 40, self.W - 40)
  l.y = clamp(cam.y + sw.yOffset + sin(ang * 1.7) * 14, 40, self.H - 40)
  l.intensity = l.baseIntensity
  local g = sw.glow
  if g then
    g.x, g.y = l.x, l.y
    g.scale = 2.2 * (1 + 0.08 * sin(self.time * 6.0))
    g.emissionColor[4] = 0.74 + 0.10 * sin(self.time * 5.0)
  end
end

--- Activa o desactiva la luz de barrido (sin argumento, alterna).
-- Devuelve el estado resultante.
function World:setSweep(enabled)
  local sw = self.sweep
  if enabled == nil then enabled = not sw.enabled end
  enabled = enabled and true or false
  if enabled == sw.enabled then return sw.enabled end
  sw.enabled = enabled
  if enabled then
    sw.phase = -pi * 0.5 - self.time * sw.speed
    self.lights[#self.lights + 1] = sw.light
    sw.glow = self.scene:add({
      material = self.materials.glow,
      depthPlane = 0, additiveEmission = true,
      x = sw.light.x, y = sw.light.y, scale = 2.2, layer = 3,
      dynamic = true, solid = false,
      emissionColor = { 0.66, 0.84, 1.0, 0.78 },
    })
    self:_updateSweep()
  else
    for i = #self.lights, 1, -1 do
      if self.lights[i] == sw.light then table.remove(self.lights, i) end
    end
    if sw.glow then
      self.scene:remove(sw.glow)
      sw.glow = nil
    end
  end
  return sw.enabled
end

function World:reset()
  self.feetX, self.feetY = SPAWN_X, SPAWN_Y
  self.walkPhase = 0
  self.camera:setZoom(1.0)
  self.camera:moveTo(SPAWN_X, SPAWN_Y - PLAYER_FOOT - 22)
end

function World:setViewport(w, h)
  self.camera:setViewport(w, h)
end

function World:setDebugView(mode)
  self.debugMode = mode
  self.frame.debugMode = mode
end

function World:getFrame()
  return self.frame
end

function World:zoomAt(factor, sx, sy)
  local cam = self.camera
  cam:setZoom(cam.zoom * factor, sx, sy)
end

function World:getCounts()
  return self.counts, #self.lights
end

World.SPAWN_X, World.SPAWN_Y = SPAWN_X, SPAWN_Y
World.PLAYER_SCALE = PLAYER_SCALE
World.PLAYER_FOOT = PLAYER_FOOT
World.PLAYER_RADIUS = PLAYER_RADIUS

return World
