-- Orquestador del Nivel 1 cenital de Ruinas (EVOL Engine).
-- Conecta el cargador de assets, el mapa multi-zona, el combate con Linterna Mágica,
-- la IA FSM de los 6 arquetipos de enemigos y la capa visual de combate/HUD.
local Scene = require("src.engine.scene")
local Camera = require("src.engine.camera")
local TopDown = require("src.engine.topdown")
local VfxEffek = require("src.engine.vfx_effek")
local SdfJfa = require("src.engine.sdf_jfa")
local Assets = require("src.demo.ruins.assets")
local Level1 = require("src.demo.ruins.level1")
local Combat = require("src.demo.ruins.combat")
local Overlay = require("src.demo.ruins.overlay")

local World = {}
World.__index = World

local function tryMove(scene, x, y, radius)
  return #scene:queryCircle(x, y, radius) == 0
end

function World.new(opts)
  opts = opts or {}
  local self = setmetatable({
    W = Level1.W, H = Level1.H,
    time = 0, moving = false, facing = "up",
    startX = Level1.START_X, startY = Level1.START_Y,
    feetX = Level1.START_X, feetY = Level1.START_Y,
    animTime = 0, debugMode = 0, audio = opts.audio,
    hp = 100, maxHp = 100,
    lanternEnergy = 100, maxEnergy = 100,
    level = 1, xp = 0, xpToNext = 80, damageScale = 1.0,
    buffTimer = 0, dialogue = nil, nearestPrompt = nil, lockedTarget = nil,
    currentZone = Level1.zoneAt(Level1.START_X, Level1.START_Y),
    zoneBanner = nil, desiredWeather = nil,
    cdOrb = 0, cdNova = 0, cdBeam = 0, cdDash = 0, cdShield = 0,
    dashTimer = 0, dashDx = 0, dashDy = 0,
    invulnTimer = 0, castTimer = 0, playerHitFlash = 0,
    knockVx = 0, knockVy = 0,
    shrinesActivated = 0, sanctuaryActive = false,
    kills = 0, victory = false, gameOver = false,
    projectiles = {}, waves = {}, beams = {}, particles = {}, popups = {}, tempLights = {}, pickups = {},
    effek = VfxEffek.new(),
  }, World)

  self.scene = Scene.new({ width = self.W, height = self.H, cellSize = 192 })
  self.env = Assets.loadEnvironment()
  self.playerClips = Assets.loadPlayerClips()

  local built = Level1.build(self.scene, self.env)
  self.fires = built.fires
  self.lights = built.lights
  self.shrines = built.shrines
  self.safeCampfires = built.safeCampfires
  self.breakables = built.breakables
  self.chests = built.chests
  self.interactables = built.interactables
  self.portal = built.portal
  self.staticLightCount = #self.lights
  self.enemySpawns = built.enemySpawns
  self.floor = nil

  -- Jugador dinámico en el Atrio Sur
  self.player = self.scene:add(TopDown.place({
    material = self.playerClips.idle[1], layer = 4, depthPlane = TopDown.PLANE.objects,
    scale = 0.62, solid = false, dynamic = true,
    collisionRadius = 15, collisionOffsetY = 0,
    collisionHalfWidth = 18, collisionHalfHeight = 12,
    shadowHeight = 38, contactShadow = false,
  }, self.feetX, self.feetY, 34))

  Combat.spawnEnemies(self, self.enemySpawns)

  self.camera = Camera.new({
    x = self.feetX, y = self.feetY,
    width = opts.width or love.graphics.getWidth(),
    height = opts.height or love.graphics.getHeight(),
    minZoom = 0.65, maxZoom = 1.5, zoom = 1,
    bounds = { x = 0, y = 0, w = self.W, h = self.H },
    followSpeed = 6.0,
  })

  self.frame = {
    depthSorted = true, floor = self.floor, lights = self.lights,
    occluders = built.occluders,
    ambient = { 0.10, 0.13, 0.20 },
    exposure = 1.24, emissionIntensity = 2.0,
    vignette = 0.22, grain = 0.004, dof = 0.52,
    bloomThreshold = 0.72, bloomSoftness = 0.20,
    time = 0, debugMode = 0,
    shadowActor = { id = self.player.id, radius = 14, height = 42, x = self.feetX, y = self.feetY },
  }
  self.sdfJfa = SdfJfa.new(opts.width or love.graphics.getWidth(), opts.height or love.graphics.getHeight())
  return self
end

function World:mousepressed(x, y, button)
  if self.uiDoc and self.uiDoc:mousepressed(x, y, button) then return true end
  if button == 1 then
    local dx, dy = Combat.aimDirection(self, x, y)
    return Combat.castOrb(self, dx, dy)
  elseif button == 2 then
    return Combat.castNova(self)
  end
  return false
end

function World:findNearestInteraction()
  local best, bestDist = nil, 108
  local function consider(item, kind, x, y, prompt)
    local dx, dy = self.feetX - x, self.feetY - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < bestDist then
      bestDist = d
      best = { item = item, kind = kind, x = x, y = y, prompt = prompt }
    end
  end
  for _, c in ipairs(self.chests or {}) do
    if not c.opened then
      local label = c.kind == "sarcophagus" and "[F] Abrir Sarcófago Antiguo" or "[F] Abrir Cofre del Tesoro"
      consider(c, "chest", c.x, c.y, label)
    end
  end
  for _, s in ipairs(self.shrines or {}) do
    if not s.active then consider(s, "shrine", s.x, s.y, "[F] Sintonizar " .. s.name) end
  end
  for _, it in ipairs(self.interactables or {}) do
    if not it.used then consider(it, it.kind, it.x, it.y, it.prompt) end
  end
  return best
end

function World:interact()
  if self.dialogue then
    self.dialogue = nil
    return true
  end
  local target = self:findNearestInteraction()
  if not target then return false end
  if target.kind == "chest" then
    local c = target.item
    local isSarc = (c.kind == "sarcophagus")
    c.opened = true
    c.entity.material = c.openMat
    c.entity.emissionColor = isSarc and { 0.28, 0.88, 1.0, 0.92 } or { 1.0, 0.86, 0.36, 0.88 }
    self.hp = math.min(self.maxHp, self.hp + 35)
    self.lanternEnergy = math.min(self.maxEnergy, self.lanternEnergy + 40)
    Combat.gainXp(self, isSarc and 50 or 35)
    local col = isSarc and { 0.32, 0.90, 1.0 } or { 1.0, 0.88, 0.38 }
    self.waves[#self.waves + 1] = {
      x = c.x, y = c.y - 8, radius = 10, maxRadius = 85, life = 0.35, maxLife = 0.35, color = col,
    }
    self.popups[#self.popups + 1] = {
      x = c.x, y = c.y - 26, vy = -44,
      text = isSarc and "RELIQUIA! +35 HP · +50 XP" or "TESORO! +35 HP · +35 XP",
      color = col, life = 1.15, maxLife = 1.15,
    }
    if self.audio then self.audio:playSfx("chest", nil, 0.02) end
    return true
  elseif target.kind == "shrine" then
    local s = target.item
    s.active = true
    s.pulse = 1.0
    self.shrinesActivated = self.shrinesActivated + 1
    s.entity.emissionColor = { s.color[1], s.color[2], s.color[3], 1.0 }
    s.light.radius = 320
    self.camera:shake(7, 0.28)
    -- Haz visual que conecta el cristal con el Santuario Central
    self.beams[#self.beams + 1] = {
      x1 = s.x, y1 = s.y - 22, x2 = Level1.CENTER_X, y2 = Level1.CENTER_Y,
      life = 0.85, maxLife = 0.85, color = s.color,
    }
    self.effek:spawnRing(s.x, s.y, { radius = 155, duration = 0.65, color = s.color, thickness = 0.22 })
    Combat.gainXp(self, 45)
    self.popups[#self.popups + 1] = {
      x = s.x, y = s.y - 30, vy = -40,
      text = string.format("CRISTAL %d/%d SINTONIZADO!", self.shrinesActivated, #self.shrines),
      color = s.color, life = 1.3, maxLife = 1.3,
    }
    if self.audio then self.audio:playSfx("shrine", nil, 0.02) end
    if self.shrinesActivated == #self.shrines then self.sanctuaryActive = true end
    return true
  elseif target.kind == "well" then
    target.item.used = true
    self.buffTimer = 15.0
    self.lanternEnergy = self.maxEnergy
    self.waves[#self.waves + 1] = {
      x = self.feetX, y = self.feetY - 10, radius = 12, maxRadius = 110, life = 0.4, maxLife = 0.4, color = { 0.32, 0.88, 1.0 },
    }
    self.popups[#self.popups + 1] = {
      x = self.feetX, y = self.feetY - 28, vy = -40, text = "BENDICIÓN RÚNICA (15s)!", color = { 0.38, 0.92, 1.0 }, life = 1.2, maxLife = 1.2,
    }
    if self.audio then self.audio:playSfx("goal") end
    return true
  elseif target.kind == "rest" then
    self.hp = self.maxHp
    self.lanternEnergy = self.maxEnergy
    self.waves[#self.waves + 1] = {
      x = self.feetX, y = self.feetY - 10, radius = 12, maxRadius = 100, life = 0.38, maxLife = 0.38, color = { 1.0, 0.78, 0.34 },
    }
    self.popups[#self.popups + 1] = {
      x = self.feetX, y = self.feetY - 28, vy = -40, text = "SALUD Y LINTERNA AL 100%", color = { 1.0, 0.88, 0.44 }, life = 1.2, maxLife = 1.2,
    }
    if self.audio then self.audio:playSfx("pickup") end
    return true
  elseif target.kind == "lore" then
    self.dialogue = { title = target.item.title, text = target.item.text, timer = 6.5 }
    if self.audio then self.audio:playSfx("select") end
    return true
  end
  return false
end

function World:keypressed(key)
  if key == "f" then
    return self:interact()
  elseif key == "1" or key == "j" or key == "space" then
    local mx, my = love.mouse.getPosition()
    local dx, dy = Combat.smartAim(self, mx, my, true)
    return Combat.castOrb(self, dx, dy)
  elseif key == "2" or key == "k" then
    return Combat.castNova(self)
  elseif key == "3" or key == "e" then
    local mx, my = love.mouse.getPosition()
    local dx, dy = Combat.smartAim(self, mx, my, true)
    return Combat.castBeam(self, dx, dy)
  elseif key == "4" or key == "lshift" or key == "rshift" then
    local mx, my = 0, 0
    if love.keyboard.isDown("a", "left") then mx = mx - 1 end
    if love.keyboard.isDown("d", "right") then mx = mx + 1 end
    if love.keyboard.isDown("w", "up") then my = my - 1 end
    if love.keyboard.isDown("s", "down") then my = my + 1 end
    return Combat.triggerDash(self, mx, my)
  elseif key == "5" then
    return Combat.castShield(self)
  end
  return false
end

function World:update(dt, input)
  dt = math.min(dt or 0, 0.05)
  self.time = self.time + dt
  self.frame.time = self.time

  -- Animación de todas las hogueras (campfire + bonfires)
  for _, f in ipairs(self.fires) do
    local idx = 1 + math.floor((self.time + f.phase) * f.speed) % #f.frames
    f.entity.material = f.frames[idx]
  end

  -- Movimiento del jugador (normal, dash y knockback)
  local mx, my = 0, 0
  if input and not self.gameOver then
    mx, my = input.mx or 0, input.my or 0
  end
  local len = math.sqrt(mx * mx + my * my)
  if len > 1 then mx, my = mx / len, my / len end
  self.moving = len > 0.05 and not self.gameOver

  local vx, vy = 0, 0
  if self.dashTimer > 0 then
    self.dashTimer = math.max(0, self.dashTimer - dt)
    vx, vy = self.dashDx * 510, self.dashDy * 510
    if self.dashRibbon then self.dashRibbon:push(self.feetX, self.feetY - 14) end
    if self.dashTimer <= 0 and self.dashRibbon then
      self.dashRibbon:finish(); self.dashRibbon = nil
    end
  elseif self.moving then
    self.facing = Combat.facingFromVector(mx, my, self.facing)
    local speed = self.buffTimer > 0 and 255 or 190
    vx, vy = mx * speed, my * speed
  end
  vx, vy = vx + self.knockVx, vy + self.knockVy
  self.knockVx, self.knockVy = self.knockVx * 0.80, self.knockVy * 0.80

  local nx = self.feetX + vx * dt
  local ny = self.feetY + vy * dt
  if tryMove(self.scene, nx, self.feetY, 14) then self.feetX = nx end
  if tryMove(self.scene, self.feetX, ny, 14) then self.feetY = ny end
  self.feetX = math.max(82, math.min(self.W - 82, self.feetX))
  self.feetY = math.max(82, math.min(self.H - 82, self.feetY))

  -- Selección de animación del jugador (dash / cast / walk direccional / idle)
  self.animTime = self.animTime + dt
  local clip, fps
  if self.dashTimer > 0 then
    clip, fps = self.playerClips.dash, 16
  elseif self.castTimer > 0 then
    clip, fps = self.playerClips.cast, 14
  elseif self.moving then
    clip, fps = self.playerClips["walk_" .. self.facing] or self.playerClips.idle, 11
  else
    clip, fps = self.playerClips.idle, 6
  end
  self.player.material = clip[1 + math.floor(self.animTime * fps) % #clip]
  if self.playerHitFlash > 0 then
    self.player.color = { 1.8, 0.7, 0.7, 1 }
  elseif self.invulnTimer > 0 and math.floor(self.time * 22) % 2 == 0 then
    self.player.color = { 1, 1, 1, 0.55 }
  else
    self.player.color = nil
  end
  TopDown.place(self.player, self.feetX, self.feetY, 34)
  self.frame.shadowActor.x, self.frame.shadowActor.y = self.feetX, self.feetY

  -- Farol mágico del explorador
  local lantern = self.lights[1]
  local lx = self.facing == "left" and -15 or (self.facing == "right" and 15 or 10)
  local ly = self.facing == "up" and -30 or -24
  lantern.x, lantern.y = self.feetX + lx, self.feetY + ly
  local energyFactor = 0.75 + 0.35 * (self.lanternEnergy / self.maxEnergy)
  lantern.intensity = (1.12 + math.sin(self.time * 8) * 0.045) * energyFactor
  lantern.radius = 295 + 75 * (self.lanternEnergy / self.maxEnergy)

  -- Timers de buff, diálogo y pulso de cristales (interacción con [F])
  if self.buffTimer > 0 then self.buffTimer = math.max(0, self.buffTimer - dt) end
  if self.dialogue then
    self.dialogue.timer = self.dialogue.timer - dt
    if self.dialogue.timer <= 0 then self.dialogue = nil end
  end
  for _, s in ipairs(self.shrines) do
    if s.pulse > 0 then s.pulse = math.max(0, s.pulse - dt * 1.4) end
    if s.active then
      s.light.intensity = 1.0 + s.pulse * 0.9 + math.sin(self.time * 4.5 + s.light.phase) * 0.08
    end
  end
  self.nearestPrompt = self:findNearestInteraction()

  -- Núcleo del Santuario Central
  local sanctuary = self.lights[2]
  local prog = self.shrinesActivated / math.max(1, #self.shrines)
  if self.victory then
    sanctuary.radius = 460
    sanctuary.intensity = 1.45 + math.sin(self.time * 3.5) * 0.12
    sanctuary.color = { 1.0, 0.86, 0.42 }
  elseif self.sanctuaryActive then
    sanctuary.radius = 410 + math.sin(self.time * 3.0) * 18
    sanctuary.intensity = 1.28 + math.sin(self.time * 4.0) * 0.14
    sanctuary.color = { 0.26, 0.92, 1.0 }
  else
    sanctuary.radius = 270 + prog * 95
    sanctuary.intensity = 0.62 + prog * 0.42 + math.sin(self.time * 3.2) * 0.04
  end

  -- Portal Rúnico del Santuario (brilla intensamente al derrotar al Jefe)
  if self.portal then
    if self.victory or (self.boss and self.boss.dead) then
      self.portal.active = true
      self.portal.entity.emissionColor = { 0.26, 0.92, 1.0, 1.0 }
      self.portal.light.radius = 340 + math.sin(self.time * 4) * 18
      self.portal.light.intensity = 1.35 + math.sin(self.time * 5) * 0.14
    end
  end

  -- Detección de cambio de zona: actualiza banner y clima ambiental automático
  local zone = Level1.zoneAt(self.feetX, self.feetY)
  if zone and (not self.currentZone or zone.id ~= self.currentZone.id) then
    self.currentZone = zone
    self.desiredWeather = zone.weather
    self.zoneBanner = { name = zone.name, subtitle = zone.subtitle, timer = 2.8, maxTimer = 2.8 }
  end
  if self.zoneBanner then
    self.zoneBanner.timer = self.zoneBanner.timer - dt
    if self.zoneBanner.timer <= 0 then self.zoneBanner = nil end
  end

  -- Actualización de combate, proyectiles e IA enemiga
  Combat.update(self, dt)
  if self.effek then self.effek:update(dt) end
  if self.uiDoc then self.uiDoc:update(dt) end

  -- Luz de barrido opcional (tecla L)
  if self.sweep and self.sweepLight then
    local ang = self.time * 0.9
    self.sweepLight.x = self.feetX + math.cos(ang) * 280
    self.sweepLight.y = self.feetY + math.sin(ang * 1.3) * 170
  end

  -- Fase 5: Auto-Exposición suave (Eye Adaptation) según la luminosidad local
  local localLight = 0
  for i = 2, #self.lights do
    local l = self.lights[i]
    local dx, dy = self.feetX - l.x, self.feetY - l.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < l.radius then
      localLight = localLight + (1 - d / l.radius) * (l.intensity or 0.7)
    end
  end
  local targetExp = math.max(1.12, math.min(1.40, 1.38 - localLight * 0.10))
  self.frame.exposure = self.frame.exposure + (targetExp - self.frame.exposure) * math.min(1, dt * 1.6)

  self.camera:follow(self.feetX, self.feetY, dt)
  self.camera:update(dt)
  if self.sdfJfa and self.frame.occluders then
    self.sdfJfa:compute(self.camera, self.frame.occluders)
  end
end

function World:drawOverlay()
  Overlay.draw(self)
end

function World:setViewport(w, h)
  self.camera:setViewport(w, h)
  if self.sdfJfa then self.sdfJfa:resize(w, h) end
end
function World:getFrame() return self.frame end
function World:setDebugView(mode) self.debugMode = mode; self.frame.debugMode = mode end
function World:zoomAt(factor, x, y) self.camera:setZoom(self.camera.zoom * factor, x, y) end

function World:reset()
  for _, e in ipairs(self.enemies) do self.scene:remove(e.entity) end
  while #self.lights > (self.staticLightCount or 2) do
    table.remove(self.lights)
  end
  self.feetX, self.feetY = self.startX, self.startY
  self.facing, self.moving, self.animTime = "up", false, 0
  self.maxHp, self.hp = 100, 100
  self.maxEnergy, self.lanternEnergy = 100, 100
  self.level, self.xp, self.xpToNext, self.damageScale = 1, 0, 80, 1.0
  self.buffTimer, self.dialogue, self.nearestPrompt, self.lockedTarget = 0, nil, nil, nil
  self.currentZone = Level1.zoneAt(self.startX, self.startY)
  self.desiredWeather, self.zoneBanner = self.currentZone and self.currentZone.weather or nil, nil
  for _, it in ipairs(self.interactables or {}) do it.used = false end
  self.cdOrb, self.cdNova, self.cdBeam, self.cdDash, self.cdShield = 0, 0, 0, 0, 0
  self.dashTimer, self.invulnTimer, self.castTimer, self.playerHitFlash = 0, 0, 0, 0
  self.knockVx, self.knockVy = 0, 0
  self.shrinesActivated, self.sanctuaryActive = 0, false
  self.kills, self.victory, self.gameOver = 0, false, false
  self.projectiles, self.waves, self.beams, self.particles, self.popups, self.tempLights, self.pickups = {}, {}, {}, {}, {}, {}, {}
  if self.effek then self.effek:clear() end
  self.dashRibbon = nil

  for _, b in ipairs(self.breakables) do
    if b.broken then
      b.broken = false
      b.hp = b.maxHp
      b.entity.solid = true
      b.entity = self.scene:add(b.entity)
    else
      b.hp = b.maxHp
    end
  end
  for _, c in ipairs(self.chests or {}) do
    c.opened = false
    c.entity.material = c.closedMat
    c.entity.emissionColor = c.kind == "sarcophagus" and nil or { 1.0, 0.82, 0.36, 0.22 }
  end
  if self.portal then
    self.portal.active = false
    self.portal.entity.emissionColor = { 0.22, 0.85, 1.0, 0.18 }
    self.portal.light.radius, self.portal.light.intensity = 160, 0.25
  end

  for _, s in ipairs(self.shrines) do
    s.active, s.pulse = false, 0
    s.entity.emissionColor = { s.color[1], s.color[2], s.color[3], 0.42 }
    s.light.radius, s.light.intensity = 190, 0.45
  end
  Combat.spawnEnemies(self, self.enemySpawns)
  self.player.material = self.playerClips.idle[1]
  self.player.color = nil
  TopDown.place(self.player, self.feetX, self.feetY, 34)
  self.camera:moveTo(self.feetX, self.feetY)
  self.camera:setZoom(1)
  self.frame.shadowActor.x, self.frame.shadowActor.y = self.feetX, self.feetY
end

function World:setSweep(enabled)
  if enabled == nil then enabled = not self.sweep end
  if enabled == self.sweep then return self.sweep end
  self.sweep = enabled
  if enabled then
    self.sweepLight = {
      name = "Luz de barrido", kind = "sweep", x = self.feetX, y = self.feetY,
      radius = 420, color = { 0.52, 0.78, 1.0 }, intensity = 0.9, height = 0.5,
      specular = 0.65, specPower = 26, phase = 0, flicker = 0,
    }
    self.lights[#self.lights + 1] = self.sweepLight
  else
    for i = #self.lights, 1, -1 do
      if self.lights[i] == self.sweepLight then table.remove(self.lights, i); break end
    end
    self.sweepLight = nil
  end
  return self.sweep
end

function World:release()
  if self.sdfJfa then self.sdfJfa:release(); self.sdfJfa = nil end
end

return World
