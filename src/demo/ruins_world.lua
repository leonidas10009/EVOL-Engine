-- Orquestador del Nivel 1 cenital de Ruinas (EVOL Engine).
-- Conecta el cargador de assets, el mapa multi-zona, el combate con Linterna Mágica,
-- la IA FSM de los 6 arquetipos de enemigos y la capa visual de combate/HUD.
local Scene = require("src.engine.scene")
local Camera = require("src.engine.camera")
local TopDown = require("src.engine.topdown")
local VfxEffek = require("src.engine.vfx_effek")
local SdfJfa = require("src.engine.sdf_jfa")
local TerrainPainter = require("src.engine.terrain_painter")
local Atmosphere = require("src.engine.atmosphere")
local Water = require("src.engine.water")
local TriggerZone = require("src.engine.trigger_zone")
local Assets = require("src.demo.ruins.assets")
local Level1 = require("src.demo.ruins.level1")
local Levels = require("src.demo.ruins.levels")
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
    time = 0, moving = false, facing = "up",
    animTime = 0, debugMode = 0, audio = opts.audio,
    hp = 100, maxHp = 100,
    lanternEnergy = 100, maxEnergy = 100,
    level = 1, xp = 0, xpToNext = 80, damageScale = 1.0,
    buffTimer = 0, dialogue = nil, nearestPrompt = nil, lockedTarget = nil,
    zoneBanner = nil, desiredWeather = nil,
    cdOrb = 0, cdNova = 0, cdBeam = 0, cdDash = 0, cdShield = 0,
    dashTimer = 0, dashDx = 0, dashDy = 0,
    invulnTimer = 0, castTimer = 0, playerHitFlash = 0,
    knockVx = 0, knockVy = 0,
    shrinesActivated = 0, sanctuaryActive = false,
    inBossArena = false, portalFlash = 0,
    kills = 0, victory = false, gameOver = false,
    projectiles = {}, waves = {}, beams = {}, particles = {}, popups = {}, tempLights = {}, pickups = {},
    effek = VfxEffek.new(),
    viewWidth = opts.width or love.graphics.getWidth(),
    viewHeight = opts.height or love.graphics.getHeight(),
  }, World)

  self.env = Assets.loadEnvironment()
  self.playerClips = Assets.loadPlayerClips()
  self.sdfJfa = SdfJfa.new(self.viewWidth, self.viewHeight)
  self:loadLevel(opts.level or "temple")
  return self
end

function World:loadLevel(levelId)
  if self.triggers then self.triggers:clear(self) end
  if self.terrainSplat then self.terrainSplat:release(); self.terrainSplat = nil end
  if self.atmosphere then self.atmosphere:release(); self.atmosphere = nil end
  if self.water then self.water:release(); self.water = nil end
  self.weatherFlush = true

  self.levelId = Levels.resolve(levelId)
  -- Escena temporal para construir el nivel y obtener sus dimensiones
  local tmpScene = Scene.new({ width = 3072, height = 2944, cellSize = 192 })
  local built = Levels.build(self.levelId, tmpScene, self.env)
  self.scene = tmpScene
  self.W, self.H, self.mainH = built.W, built.H, built.MAIN_H
  self.centerX, self.centerY = built.CENTER_X, built.CENTER_Y
  self.startX, self.startY = built.START_X, built.START_Y
  self.bossX, self.bossY, self.bossSpawnY = built.BOSS_X, built.BOSS_Y, built.BOSS_SPAWN_Y
  self.bossBounds = built.bossBounds
  self.zoneAtFn = built.zoneAt
  self.mechanic = built.mechanic
  self.objectiveLabel = built.objectiveLabel
  self.bossTitle = built.bossTitle
  self.feetX, self.feetY = self.startX, self.startY
  self.facing, self.moving = "up", false

  self.fires = built.fires
  self.lights = built.lights
  self.shrines = built.shrines
  self.safeCampfires = built.safeCampfires
  self.breakables = built.breakables
  self.chests = built.chests
  self.interactables = built.interactables
  self.portal = built.portal
  self.returnPortal = built.returnPortal
  self.zonePortals = built.zonePortals or {}
  self.safeZones = built.safeZones or {}
  self.puzzleBraziers = built.puzzleBraziers or {}
  self.hazardTick = 0
  self.staticLightCount = #self.lights
  self.enemySpawns = built.enemySpawns
  self.terrainSplat = built.terrainSplat
  self.terrainPainter = TerrainPainter.new(self.terrainSplat, { saveName = self.levelId .. "_splatmap.png" })

  self.shrinesActivated, self.sanctuaryActive = 0, false
  self.inBossArena, self.victory, self.gameOver = false, false, false
  self.portalFlash = 0.65
  self.projectiles, self.waves, self.beams, self.particles, self.popups, self.tempLights, self.pickups = {}, {}, {}, {}, {}, {}, {}
  if self.effek then self.effek:clear() end

  local startBiome = built.atmosphereId or (self.levelId == "temple" and "temple_night" or "camp")
  self.atmosphere = Atmosphere.new({ biome = startBiome, worldW = self.W, worldH = self.H, moteCount = 64 })
  for _, node in ipairs(built.windNodes or {}) do
    self.atmosphere:registerWindNode(node, 0.032)
  end
  for _, f in ipairs(self.fires or {}) do
    self.atmosphere:registerEmberSource(f.entity.x, f.entity.y - 6)
  end

  local rain = Assets.loadRainAssets()
  self.water = Water.new({ splashFrames = rain.splash, rippleFrames = rain.ripple })
  if self.levelId == "temple" then
    self.water:addBody({ x = 1880, y = 1742, sprite = rain.puddle_static[2], scale = 0.44, tint = { 0.62, 0.72, 0.84 }, alpha = 0.80, caustics = 0.48 })
    self.water:addBody({ x = 440, y = 510, frames = rain.puddle_rain, scale = 0.62, tint = { 0.54, 0.70, 0.88 }, alpha = 0.84, caustics = 0.42 })
    self.water:addBody({ x = 490, y = 1430, frames = rain.puddle_rain, scale = 0.54, tint = { 0.46, 0.76, 0.74 }, alpha = 0.80, caustics = 0.55 })
  else
    for _, pd in ipairs(built.puddles or {}) do
      self.water:addBody({
        x = pd.x, y = pd.y,
        frames = pd.animated and rain.puddle_rain or nil,
        sprite = not pd.animated and rain.puddle_static[2] or nil,
        scale = pd.scale or 0.52, tint = { 0.54, 0.72, 0.88 }, alpha = 0.82, caustics = 0.44,
      })
    end
    for _, br in ipairs(built.bridges or {}) do
      self.water:addBridge(br)
    end
  end
  self.floor = nil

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
    width = self.viewWidth, height = self.viewHeight,
    minZoom = 0.65, maxZoom = 1.5, zoom = 1,
    bounds = { x = 0, y = 0, w = self.W, h = self.mainH },
    followSpeed = 6.0,
  })

  self.currentZone = self.zoneAtFn(self.feetX, self.feetY)
  self.desiredWeather = built.weather or (self.currentZone and self.currentZone.weather) or nil
  self.zoneBanner = { name = built.name, subtitle = built.subtitle, timer = 3.2, maxTimer = 3.2 }

  -- Sistema de Triggers de Zona (onEnter / onExit con histéresis para evitar mezcla de climas)
  self.triggers = TriggerZone.new()
  local function registerZoneTrigger(z, x1, y1, x2, y2, prio)
    self.triggers:add({
      id = z.id, tag = "biome", shape = "rect",
      x1 = x1, y1 = y1, x2 = x2, y2 = y2,
      priority = prio or 0, hysteresis = 20, data = z,
      onEnter = function(tz)
        local d = tz.data
        self.currentZone = d
        self.desiredWeather = d.weather
        if self.atmosphere then self.atmosphere:setBiome(d.atmosphereId or d.id) end
        self.zoneBanner = { name = d.name, subtitle = d.subtitle, timer = 2.8, maxTimer = 2.8 }
      end,
      onExit = function(tz)
        if self.currentZone and self.currentZone.id == tz.id then
          self.desiredWeather = nil
        end
      end,
    })
  end
  if self.levelId == "temple" then
    for _, z in ipairs(Level1.ZONES) do
      registerZoneTrigger(z, z.x1, z.y1, z.x2, z.y2, z.id == "boss_arena" and 10 or 1)
    end
  else
    registerZoneTrigger(
      { id = built.atmosphereId, name = built.name, subtitle = built.subtitle, weather = built.weather },
      0, 0, self.W, self.mainH, 1
    )
    registerZoneTrigger(
      { id = "boss_arena", name = built.bossTitle, subtitle = "Sala del Jefe · Derrota al Guardián", weather = nil },
      0, self.mainH, self.W, self.H, 10
    )
  end
  self.triggers:update(self.feetX, self.feetY, 0, self)

  self.frame = {
    depthSorted = true, floor = self.floor, terrainSplat = self.terrainSplat, lights = self.lights,
    occluders = built.occluders,
    ambient = { 0.10, 0.13, 0.20 },
    exposure = 1.24, emissionIntensity = 2.0,
    vignette = 0.22, grain = 0.004, dof = 0.52,
    bloomThreshold = 0.72, bloomSoftness = 0.20,
    time = self.time, debugMode = self.debugMode or 0,
    shadowActor = { id = self.player.id, radius = 14, height = 42, x = self.feetX, y = self.feetY },
  }
end

function World:mousepressed(x, y, button)
  if self.terrainPainter and self.terrainPainter.active then
    return self.terrainPainter:mousepressed(x, y, button, self.camera)
  end
  if self.uiDoc and self.uiDoc:mousepressed(x, y, button) then return true end
  if button == 1 then
    local dx, dy = Combat.aimDirection(self, x, y)
    return Combat.castOrb(self, dx, dy)
  elseif button == 2 then
    return Combat.castNova(self)
  end
  return false
end

function World:wheelmoved(dx, dy)
  if self.terrainPainter and self.terrainPainter.active then
    return self.terrainPainter:wheelmoved(dy)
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
  if self.portal then
    local label = self.portal.active
      and "[F] Cruzar Portal -> Cámara del Gólem Rúnico"
      or string.format("[F] Portal Sellado (Activa %d/%d Cristales)", self.shrinesActivated, #self.shrines)
    consider(self.portal, "portal", self.portal.x, self.portal.y, label)
  end
  for _, zp in ipairs(self.zonePortals or {}) do
    consider(zp, "zone_portal", zp.x, zp.y, zp.prompt or ("[F] Viajar a: " .. zp.label))
  end
  if self.returnPortal then
    local canReturn = self.victory or (self.boss and self.boss.dead)
    local label = canReturn
      and "[F] Portal de Retorno -> Santuario Central"
      or "[F] Portal Sellado hasta derrotar al Gólem"
    consider(self.returnPortal, "return_portal", self.returnPortal.x, self.returnPortal.y, label)
  end
  return best
end

function World:teleportTo(x, y, inBoss)
  self.feetX, self.feetY = x, y
  self.inBossArena = inBoss == true
  self.portalFlash = 1.0
  self.knockVx, self.knockVy = 0, 0
  if self.inBossArena then
    self.camera.bounds = self.bossBounds or { x = 960, y = 2140, w = 1152, h = 780 }
  else
    self.camera.bounds = { x = 0, y = 0, w = self.W, h = self.mainH or Level1.MAIN_H }
  end
  self.weatherFlush = true
  TopDown.place(self.player, self.feetX, self.feetY, 34)
  self.camera:moveTo(self.feetX, self.feetY)
  self.camera:shake(8, 0.35)
  self.effek:spawnRing(x, y, { radius = 150, duration = 0.55, color = { 0.32, 0.92, 1.0 }, thickness = 0.22 })
  if self.audio then self.audio:playSfx("goal") end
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
    -- Haz visual que conecta el objetivo con el Templo Central del nivel
    self.beams[#self.beams + 1] = {
      x1 = s.x, y1 = s.y - 22, x2 = self.centerX or Level1.CENTER_X, y2 = self.centerY or Level1.CENTER_Y,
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
    if self.shrinesActivated == #self.shrines then
      self.sanctuaryActive = true
      if self.portal then self.portal.active = true end
      self.zoneBanner = {
        name = "¡PORTAL RÚNICO ABIERTO!",
        subtitle = "Cruza el Portal del Santuario para enfrentar al Gólem",
        timer = 3.8, maxTimer = 3.8,
      }
    end
    return true
  elseif target.kind == "portal" then
    if self.portal and self.portal.active then
      self:teleportTo(self.bossX or Level1.BOSS_X, self.bossSpawnY or Level1.BOSS_SPAWN_Y, true)
      self.popups[#self.popups + 1] = {
        x = self.feetX, y = self.feetY - 34, vy = -36,
        text = "¡HAS ENTRADO EN LA SALA DEL JEFE!",
        color = { 0.36, 0.94, 1.0 }, life = 1.6, maxLife = 1.6,
      }
    else
      self.dialogue = {
        title = "PORTAL DEL TEMPLO SELLADO",
        text = string.format("Completa los %d objetivos (%s: %d/%d) de esta región para despertar el Portal y desafiar al Jefe.", #self.shrines, self.objectiveLabel or "Llamas", self.shrinesActivated, #self.shrines),
        timer = 6.0,
      }
      if self.audio then self.audio:playSfx("select") end
    end
    return true
  elseif target.kind == "zone_portal" then
    local zp = target.item
    if self.audio then self.audio:playSfx("goal") end
    self:loadLevel(zp.targetLevel)
    return true
  elseif target.kind == "return_portal" then
    if self.victory or (self.boss and self.boss.dead) then
      self:loadLevel(Levels.nextId(self.levelId))
    else
      self.popups[#self.popups + 1] = {
        x = self.feetX, y = self.feetY - 30, vy = -36,
        text = "Derrota al Jefe para abrir el Portal al Siguiente Nivel",
        color = { 1.0, 0.62, 0.38 }, life = 1.3, maxLife = 1.3,
      }
      if self.audio then self.audio:playSfx("select") end
    end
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
    self.dialogue = { title = target.item.title, text = target.item.text, timer = 7.5 }
    if self.audio then self.audio:playSfx("select") end
    return true
  elseif target.kind == "shortcut" then
    self:teleportTo(target.item.destX, target.item.destY, false)
    self.popups[#self.popups + 1] = {
      x = self.feetX, y = self.feetY - 30, vy = -38,
      text = "ATAJO RÚNICO AL SANTUARIO",
      color = { 0.45, 0.94, 1.0 }, life = 1.4, maxLife = 1.4,
    }
    return true
  end
  return false
end

function World:igniteBrazier(b)
  if not b or b.lit then return false end
  b.lit = true
  b.entity.emissionColor = { 1.0, 0.72, 0.28, 1.0 }
  self.lights[#self.lights + 1] = {
    name = "Brasero Encendido " .. b.id, kind = "brazier", x = b.x, y = b.y - 12,
    radius = 290, color = { 1.0, 0.72, 0.30 }, intensity = 1.05,
    height = 0.46, specular = 0.62, specPower = 24, flicker = 0.05, fSpeed = 6.8, phase = b.id,
  }
  self.lanternEnergy = math.min(self.maxEnergy, self.lanternEnergy + 35)
  Combat.gainXp(self, 25)
  self.effek:spawnRing(b.x, b.y, { radius = 120, duration = 0.55, color = { 1.0, 0.80, 0.36 }, thickness = 0.22 })
  self.popups[#self.popups + 1] = {
    x = b.x, y = b.y - 28, vy = -40,
    text = "BRASERO ENCENDIDO! +35 LUZ · +25 XP",
    color = { 1.0, 0.84, 0.38 }, life = 1.35, maxLife = 1.35,
  }
  if self.audio then self.audio:playSfx("shrine", nil, 0.04) end
  return true
end

function World:keypressed(key)
  if key == "f9" then
    self:loadLevel(Levels.nextId(self.levelId))
    return true
  end
  if self.terrainPainter and self.terrainPainter.active then
    if self.terrainPainter:keypressed(key) then return true end
  elseif key == "f8" and self.terrainPainter then
    return self.terrainPainter:keypressed(key)
  end
  -- En --ruins las teclas numéricas 1..7 son exclusivas de habilidades (nunca activan climas de depuración)
  if key == "f" then
    return self:interact()
  elseif key == "1" or key == "j" or key == "space" then
    local mx, my = love.mouse.getPosition()
    local dx, dy = Combat.smartAim(self, mx, my, true)
    Combat.castOrb(self, dx, dy)
    return true
  elseif key == "2" or key == "k" then
    Combat.castNova(self)
    return true
  elseif key == "3" or key == "e" then
    local mx, my = love.mouse.getPosition()
    local dx, dy = Combat.smartAim(self, mx, my, true)
    Combat.castBeam(self, dx, dy)
    return true
  elseif key == "4" or key == "lshift" or key == "rshift" then
    local mx, my = 0, 0
    if love.keyboard.isDown("a", "left") then mx = mx - 1 end
    if love.keyboard.isDown("d", "right") then mx = mx + 1 end
    if love.keyboard.isDown("w", "up") then my = my - 1 end
    if love.keyboard.isDown("s", "down") then my = my + 1 end
    Combat.triggerDash(self, mx, my)
    return true
  elseif key == "5" then
    Combat.castShield(self)
    return true
  elseif key == "6" or key == "7" then
    return true
  end
  return false
end

function World:update(dt, input)
  dt = math.min(dt or 0, 0.05)
  self.time = self.time + dt
  self.frame.time = self.time

  -- Animación de todas las hogueras (campfire + bonfires) con base inferior fija (0 px de salto vertical)
  for _, f in ipairs(self.fires) do
    if not f.baseBottomY then
      local refH = (f.entity.material and f.entity.material.height) or (f.frames[1] and f.frames[1].height) or 0
      f.baseBottomY = f.entity.y + (refH * (f.entity.scale or 1)) * 0.5
    end
    local idx = 1 + math.floor((self.time + f.phase) * f.speed) % #f.frames
    local mat = f.frames[idx]
    f.entity.material = mat
    f.entity.y = f.baseBottomY - (mat.height * (f.entity.scale or 1)) * 0.5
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
    -- Mecánica única Nivel 4 (Pantano): el agua pantanosa ralentiza el paso (los puentes permiten cruzar a velocidad normal)
    if self.mechanic == "swamp_waters" and self.water then
      local depth = self.water:sampleDepth(self.feetX, self.feetY, self.terrainSplat)
      if depth > 0.35 then speed = speed * 0.72 end
    end
    vx, vy = mx * speed, my * speed
  end
  vx, vy = vx + self.knockVx, vy + self.knockVy
  self.knockVx, self.knockVy = self.knockVx * 0.80, self.knockVy * 0.80

  local nx = self.feetX + vx * dt
  local ny = self.feetY + vy * dt
  local allowWaterX = (self.dashTimer > 0) or not (self.water and self.water:isDeepBlocked(nx, self.feetY, self.terrainSplat))
  local allowWaterY = (self.dashTimer > 0) or not (self.water and self.water:isDeepBlocked(self.feetX, ny, self.terrainSplat))
  if allowWaterX and tryMove(self.scene, nx, self.feetY, 14) then self.feetX = nx end
  if allowWaterY and tryMove(self.scene, self.feetX, ny, 14) then self.feetY = ny end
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
  elseif self.water and (self.water.submersionDepth or 0) > 0.25 then
    self.player.color = { 0.78, 0.90, 1.0, 0.96 }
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

  -- Portal Rúnico del Santuario (se abre al activar los 3 Cristales) y Portal de Retorno (al vencer al Jefe)
  if self.portal then
    if self.sanctuaryActive or self.victory then
      self.portal.active = true
      self.portal.entity.emissionColor = { 0.26, 0.92, 1.0, 1.0 }
      self.portal.light.radius = 340 + math.sin(self.time * 4) * 18
      self.portal.light.intensity = 1.35 + math.sin(self.time * 5) * 0.14
    end
  end
  if self.returnPortal then
    if self.victory or (self.boss and self.boss.dead) then
      self.returnPortal.active = true
      self.returnPortal.entity.emissionColor = { 0.30, 0.95, 1.0, 1.0 }
      self.returnPortal.light.radius = 320 + math.sin(self.time * 4) * 16
      self.returnPortal.light.intensity = 1.25 + math.sin(self.time * 5) * 0.12
    end
  end
  if self.portalFlash > 0 then
    self.portalFlash = math.max(0, self.portalFlash - dt * 1.9)
  end

  -- Mecánica única Nivel 3 (Cumbres Nevadas): el frío extremo drena luz lejos de las fogatas
  if self.mechanic == "frost_cold" and not self.gameOver and not self.inBossArena then
    local nearFire = false
    for _, cf in ipairs(self.safeCampfires or {}) do
      local dx, dy = self.feetX - cf.x, self.feetY - cf.y
      if dx * dx + dy * dy <= (cf.radius * 1.15) ^ 2 then nearFire = true; break end
    end
    if not nearFire then
      self.lanternEnergy = math.max(15, self.lanternEnergy - dt * 3.5)
    end
  end

  -- Actualización por Triggers de Zona (onExit antes que onEnter, cero mezcla de efectos)
  if self.triggers then
    self.triggers:update(self.feetX, self.feetY, dt, self)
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

  -- Peligros ambientales del terreno (lava, veneno, agua) consultando el Splatmap PBR
  if self.terrainSplat and self.terrainSplat.sampleLayerAt and not self.gameOver then
    local _, flowType, weight = self.terrainSplat:sampleLayerAt(self.feetX, self.feetY)
    if (flowType == "lava" or flowType == "poison") and weight > 0.45 then
      self.hazardTick = (self.hazardTick or 0) + dt
      if self.hazardTick >= 0.75 then
        self.hazardTick = 0
        local dmg = flowType == "lava" and 8 or 5
        self.hp = math.max(1, self.hp - dmg)
        self.playerHitFlash = 0.22
        self.popups[#self.popups + 1] = {
          x = self.feetX, y = self.feetY - 28, vy = -40,
          text = flowType == "lava" and ("QUEMADURA -" .. dmg) or ("CORRUPCIÓN -" .. dmg),
          color = flowType == "lava" and { 1.0, 0.42, 0.16 } or { 0.38, 0.95, 0.32 },
          life = 0.9, maxLife = 0.9,
        }
      end
    else
      self.hazardTick = 0
    end
  end

  self.camera:follow(self.feetX, self.feetY, dt)
  self.camera:update(dt)
  if self.atmosphere then
    if self.currentZone and (self.currentZone.atmosphereId or self.currentZone.id) then
      self.atmosphere:setBiome(self.currentZone.atmosphereId or self.currentZone.id)
    end
    self.atmosphere:update(dt, self.feetX, self.feetY, self.terrainSplat, self.frame)
  end
  if self.water then self.water:update(dt, self.feetX, self.feetY, self.terrainSplat) end
  if self.terrainPainter then self.terrainPainter:update(dt, self.camera) end
  if self.sdfJfa and self.frame.occluders then
    self.sdfJfa:compute(self.camera, self.frame.occluders)
  end
end

function World:drawOverlay(opts)
  -- 1. Efectos de suelo y combate (agua, charcos, runas, VFX) DEBAJO de la niebla volumétrica
  Overlay.drawWorldLayer(self)
  -- 2. Atmósfera volumétrica (nubes, niebla con radio de visión limpio de Linterna, god rays, luciérnagas)
  if self.atmosphere then
    local energyRatio = self.lanternEnergy / math.max(1, self.maxEnergy)
    local visionRadius = 195 + 105 * energyRatio
    self.atmosphere:draw(self.camera, self.feetX, self.feetY, self.lights, visionRadius)
  end
  -- 3. HUD y brújula SIEMPRE nítidos por encima de la niebla (ocultos en vista # Scene / Shader Graph de Studio)
  if not (opts and opts.hideHud) then
    Overlay.drawHudLayer(self)
  end
  if self.portalFlash > 0.01 then
    local g = love.graphics
    g.push("all")
    g.setColor(0.28, 0.92, 1.0, self.portalFlash * 0.65)
    g.rectangle("fill", 0, 0, g.getWidth(), g.getHeight())
    g.pop()
  end
  if self.terrainPainter then self.terrainPainter:drawOverlay(self.camera) end
end

function World:setViewport(w, h)
  self.viewWidth, self.viewHeight = w, h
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
  self.inBossArena, self.portalFlash = false, 0
  self.camera.bounds = { x = 0, y = 0, w = self.W, h = Level1.MAIN_H }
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
  if self.returnPortal then
    self.returnPortal.active = false
    self.returnPortal.entity.emissionColor = { 0.22, 0.85, 1.0, 0.20 }
    self.returnPortal.light.radius, self.returnPortal.light.intensity = 200, 0.50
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
  if self.terrainSplat then self.terrainSplat:release(); self.terrainSplat = nil end
  if self.atmosphere then self.atmosphere:release(); self.atmosphere = nil end
  if self.water then self.water:release(); self.water = nil end
end

return World
