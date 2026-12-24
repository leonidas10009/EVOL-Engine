-- EVOL Engine — Demo Completa de Sistemas Interactivos y Mecánicas 2D (Sandbox)
-- Uso: lovec.exe . --mechanics   (o --sandbox)
-- Reúne en un mundo abierto de 6 salas:
--   * Física y superficies (Hielo, Barro, Cintas, Viento, Bumpers, Plataforma Móvil)
--   * Red de señales y lógica (Placas de Presión, Cajas Empujables, Compuertas AND/OR, Palancas, Botón Temporizado)
--   * Óptica (Raycasting Láser + Espejos Rotables + Receptor Fotoeléctrico) y Portales Bidireccionales
--   * Combate 2D (Dash con i-frames, Espada con hitstop y desvío de proyectiles, Orbe con rebote, Cajas destructibles)
--   * IA con NavGrid A* + Cono de Visión + Torreta Centinela + Sierra sobre raíles + Pinchos cíclicos
--   * TriggerZones (curación y banners de sala), Checkpoints, Antorchas encendibles, Diálogo NPC ramificado y Modo Noche

local evol = require("src.engine.evol")
local Camera = require("src.engine.camera")
local TriggerZone = require("src.engine.trigger_zone")
local Dialogue = require("src.engine.dialogue")
local NavGrid = require("src.engine.pathfinding")
local Audio = require("src.engine.audio")
local Systems = require("src.demo.sandbox.systems")
local Level = require("src.demo.sandbox.level")

local Sandbox = {}
Sandbox.__index = Sandbox

local abs, sqrt, cos, sin, atan2, min, max, pi = math.abs, math.sqrt, math.cos, math.sin, math.atan2, math.min, math.max, math.pi

function Sandbox.new(opts)
  opts = opts or {}
  local self = setmetatable({ opts = opts }, Sandbox)

  if opts.size then
    love.window.setMode(opts.size[1], opts.size[2], { resizable = true, minwidth = 640, minheight = 360, centered = true })
    if evol and evol.applyWindowIcon then evol.applyWindowIcon() end
  end
  self.width, self.height = love.graphics.getDimensions()
  self.interactive = not (opts.screenshot or opts.benchmark)
  if self.interactive then
    love.window.setTitle("EVOL Engine — Demo Interactiva de Sistemas y Mecánicas 2D")
  end

  self.audio = Audio.new(opts)
  self.fontTitle = love.graphics.newFont(16)
  self.fontBody  = love.graphics.newFont(12)
  self.fontSmall = love.graphics.newFont(10)

  self.debugDraw = false
  self.nightMode = false
  self.time = 0
  self.hitstop = 0
  self.toast = nil
  self.currentZoneId = 1
  self.stats = {
    dashCount = 0,
    portalUses = 0,
    mirrorsRotated = 0,
    targetsHit = 0,
    enemiesDefeated = 0,
    boxesBroken = 0,
  }

  self:reset()
  return self
end

function Sandbox:playSfx(name, vol)
  if self.audio and self.audio.play then
    pcall(self.audio.play, self.audio, name, vol or 0.35)
  end
end

function Sandbox:showToast(text, color, duration)
  self.toast = {
    text = text,
    color = color or { 0.35, 0.85, 1.0 },
    time = duration or 2.6,
    maxTime = duration or 2.6,
  }
end

function Sandbox:spawnParticles(x, y, count, color, speed, life, spread)
  speed = speed or 120
  life = life or 0.45
  spread = spread or (pi * 2)
  for _ = 1, count do
    local a = math.random() * spread
    local sp = speed * (0.35 + math.random() * 0.85)
    self.particles[#self.particles + 1] = {
      x = x, y = y,
      vx = cos(a) * sp, vy = sin(a) * sp,
      life = life * (0.6 + math.random() * 0.5),
      maxLife = life,
      r = 2.0 + math.random() * 2.5,
      color = color or { 1, 0.85, 0.35 },
    }
  end
end

function Sandbox:_buildNavGrid()
  local nav = NavGrid.new(self.level.width, self.level.height, 32)
  for _, w in ipairs(self.level.walls) do
    nav:setWorldBlockedRect(w.x - 10, w.y - 10, w.x + w.w + 10, w.y + w.h + 10, true)
  end
  self.navGrid = nav
end

function Sandbox:_setupTriggers()
  local tz = TriggerZone.new()
  -- Zona de curación en Plaza Central
  tz:add({
    id = "heal_pad",
    shape = "rect",
    x1 = 80, y1 = 520, x2 = 230, y2 = 640,
    onEnter = function()
      self:showToast("Zona de Curación (TriggerZone): regenerando salud", { 0.35, 0.95, 0.55 }, 2.0)
    end,
    onStay = function(_, _, dt)
      if self.player.hp < self.player.maxHp then
        self.player.hp = min(self.player.maxHp, self.player.hp + 2.2 * (dt or 0.016))
        if math.random() < 0.25 then
          self:spawnParticles(self.player.x + math.random(-12, 12), self.player.y + math.random(-12, 12), 1, { 0.35, 1.0, 0.55 }, 45, 0.5)
        end
      end
    end,
  })
  -- Volúmenes de las 6 salas (banner automático al entrar)
  for _, z in ipairs(self.level.zones) do
    local zoneRef = z
    tz:add({
      id = "zone_" .. zoneRef.id,
      shape = "rect",
      x1 = zoneRef.x + 16, y1 = zoneRef.y + 16,
      x2 = zoneRef.x + zoneRef.w - 16, y2 = zoneRef.y + zoneRef.h - 16,
      onEnter = function()
        self.currentZoneId = zoneRef.id
        self:showToast(zoneRef.name .. " — " .. zoneRef.subtitle, zoneRef.color, 2.4)
      end,
    })
  end
  self.triggers = tz
end

function Sandbox:_setupDialogue()
  self.dialogue = Dialogue.new({ eventBus = self.triggers })
  self.npcGraph = {
    start = {
      speaker = "Ing. Vega (EVOL Mechanics Lab)",
      text = "¡Bienvenido al Sandbox de Mecánicas 2D! Explora las 6 salas o usa [1-6] para teletransportarte. ¿Qué quieres activar?",
      choices = {
        { label = "1. Alternar modo Día / Noche (iluminación 2D)", next = "toggle_night" },
        { label = "2. Dame una Llave Dorada para abrir la Sala 6", next = "give_key", condition = function(ctx) return (ctx.keys or 0) == 0 end },
        { label = "3. Explicar controles de combate y puzles", next = "help" },
        { label = "4. Cerrar diálogo", next = nil },
      },
    },
    toggle_night = {
      speaker = "Ing. Vega",
      text = "Modo iluminación alternado. Golpea las antorchas apagadas con [J] o [K] para iluminar la plaza.",
      onEnter = function()
        self.nightMode = not self.nightMode
        self:showToast(self.nightMode and "Modo Noche activado (iluminación dinámica 2D)" or "Modo Día activado", { 0.72, 0.65, 1.0 })
      end,
      choices = { { label = "Volver", next = "start" }, { label = "Cerrar", next = nil } },
    },
    give_key = {
      speaker = "Ing. Vega",
      text = "¡Toma una Llave Dorada de pruebas! Ahora puedes abrir la puerta de la Sala 6 (al este de la Arena).",
      onEnter = function()
        self.player.keys = self.player.keys + 1
        self:playSfx("pickup", 0.45)
        self:showToast("+1 Llave Dorada obtenida", { 1.0, 0.85, 0.25 })
      end,
      choices = { { label = "¡Gracias!", next = nil } },
    },
    help = {
      speaker = "Ing. Vega",
      text = "WASD mover · Shift/Espacio Dash · J/Clic Izq Espada (refleja proyectiles) · K/Clic Der Orbe rebotante · E Interactuar · F3 Debug.",
      choices = { { label = "Entendido", next = nil } },
    },
  }
end

function Sandbox:reset()
  self.level = Level.build()
  self.player = {
    x = 250, y = 430, r = 14,
    vx = 0, vy = 0,
    facingX = 1, facingY = 0,
    hp = 10, maxHp = 10,
    stamina = 100, maxStamina = 100,
    keys = 0, coins = 0,
    invuln = 0,
    dashTimer = 0, dashCd = 0, dashDx = 1, dashDy = 0,
    swordTimer = 0, swordCd = 0, swordAngle = 0,
    shootCd = 0,
    portalCooldown = 0,
    respawnX = 250, respawnY = 330,
    surfaceKind = "normal",
    onPlatform = nil,
  }
  self.projectiles = {}
  self.particles = {}
  self.afterimages = {}
  self.beams = {}
  self.nearbyPrompt = nil
  self.victory = false

  self.camera = Camera.new({
    width = self.width, height = self.height,
    bounds = { x = 0, y = 0, w = self.level.width, h = self.level.height },
    zoom = 1.0, minZoom = 0.65, maxZoom = 1.6,
    followSpeed = 7.5,
    deadZoneW = 44,
    deadZoneH = 30,
    lookAhead = 26,
    lookAheadSpeed = 4.2,
  })
  self.camera:moveTo(self.player.x, self.player.y)
  self.camera._lookX, self.camera._lookY = 0, 0
  self.camera._lastTargetX, self.camera._lastTargetY = self.player.x, self.player.y

  self:_buildNavGrid()
  self:_setupTriggers()
  self:_setupDialogue()
  self.beams = Systems.computeLasers(
    self.level.laserEmitters, self.level.mirrors, self.level.laserReceivers,
    self.level.walls, self.level.doors, self.level.crates
  )
  self:showToast("EVOL Mechanics Sandbox 2D — Explora las 6 salas o pulsa [1-6]", { 0.35, 0.85, 1.0 }, 3.2)
end

function Sandbox:teleportToZone(zoneId)
  local z = self.level.zones[zoneId]
  if not z then return end
  self.player.x, self.player.y = z.spawnX, z.spawnY
  self.player.vx, self.player.vy = 0, 0
  self.currentZoneId = zoneId
  self.camera:moveTo(self.player.x, self.player.y)
  self.camera._lookX, self.camera._lookY = 0, 0
  self.camera._lastTargetX, self.camera._lastTargetY = self.player.x, self.player.y
  self:spawnParticles(self.player.x, self.player.y, 16, z.color, 140, 0.45)
  self:showToast("Teletransporte → " .. z.name, z.color, 2.0)
end

function Sandbox:damagePlayer(amount, knockX, knockY)
  local p = self.player
  if p.invuln > 0 or p.dashTimer > 0 then return false end
  p.hp = max(0, p.hp - amount)
  p.invuln = 0.75
  p.vx = p.vx + (knockX or 0)
  p.vy = p.vy + (knockY or 0)
  self.hitstop = 0.045
  if self.camera.shake then self.camera:shake(7, 0.20) end
  self:spawnParticles(p.x, p.y, 14, { 1.0, 0.32, 0.32 }, 150, 0.4)
  self:playSfx("hit", 0.45)
  if p.hp <= 0 then
    p.hp = p.maxHp
    p.x, p.y = p.respawnX, p.respawnY
    p.vx, p.vy = 0, 0
    self:showToast("Respawn en el último Checkpoint", { 1.0, 0.65, 0.30 }, 2.2)
  end
  return true
end

function Sandbox:triggerDash()
  local p = self.player
  if p.dashCd > 0 or p.dashTimer > 0 or p.stamina < 30 then return false end
  p.stamina = max(0, p.stamina - 30)
  p.dashTimer = 0.16
  p.dashCd = 0.38
  p.dashDx, p.dashDy = p.facingX, p.facingY
  self.stats.dashCount = self.stats.dashCount + 1
  self:spawnParticles(p.x, p.y, 10, { 0.45, 0.90, 1.0 }, 110, 0.30)
  self:playSfx("dash", 0.32)
  return true
end

function Sandbox:triggerSword()
  local p = self.player
  if p.swordCd > 0 then return false end
  p.swordTimer = 0.16
  p.swordCd = 0.28
  p.swordAngle = atan2(p.facingY, p.facingX)
  self:playSfx("swing", 0.32)

  local reach = 52
  local hx = p.x + cos(p.swordAngle) * 32
  local hy = p.y + sin(p.swordAngle) * 32

  -- 1. Encender antorchas cercanas
  for _, t in ipairs(self.level.torches) do
    if not t.lit and Systems.dist(hx, hy, t.x, t.y) <= reach then
      t.lit = true
      self:spawnParticles(t.x, t.y, 14, { 1.0, 0.72, 0.24 }, 100, 0.5)
      self:showToast("Antorcha encendida", { 1.0, 0.75, 0.28 }, 1.5)
    end
  end

  -- 2. Romper cajas destructibles
  for _, c in ipairs(self.level.crates) do
    if c.destructible and not c.broken and Systems.dist(hx, hy, c.x, c.y) <= reach + 10 then
      self:_damageCrate(c, 1)
    end
  end

  -- 3. Dañar y aturdir enemigos
  for _, e in ipairs(self.level.enemies) do
    if e.alive and Systems.dist(hx, hy, e.x, e.y) <= reach + e.r then
      self:_damageEnemy(e, 2, cos(p.swordAngle) * 260, sin(p.swordAngle) * 260)
    end
  end

  -- 4. Reflejar proyectiles enemigos (Parry / Deflect)
  for _, pr in ipairs(self.projectiles) do
    if pr.owner == "enemy" and Systems.dist(hx, hy, pr.x, pr.y) <= reach + 8 then
      pr.owner = "player"
      pr.vx = cos(p.swordAngle) * 420
      pr.vy = sin(p.swordAngle) * 420
      pr.color = { 0.35, 1.0, 0.85 }
      pr.bouncesLeft = 2
      self.hitstop = 0.04
      self:spawnParticles(pr.x, pr.y, 12, { 0.35, 1.0, 0.90 }, 160, 0.35)
      self:showToast("¡Proyectil reflejado!", { 0.35, 1.0, 0.85 }, 1.4)
    end
  end

  return true
end

function Sandbox:triggerShoot()
  local p = self.player
  if p.shootCd > 0 or p.stamina < 14 then return false end
  p.shootCd = 0.26
  p.stamina = max(0, p.stamina - 14)
  local ang = atan2(p.facingY, p.facingX)
  self.projectiles[#self.projectiles + 1] = {
    x = p.x + cos(ang) * 20,
    y = p.y + sin(ang) * 20,
    vx = cos(ang) * 380,
    vy = sin(ang) * 380,
    r = 6,
    owner = "player",
    bouncesLeft = 2,
    life = 2.6,
    portalCooldown = 0,
    color = { 0.38, 0.88, 1.0 },
  }
  self:spawnParticles(p.x + cos(ang) * 18, p.y + sin(ang) * 18, 5, { 0.40, 0.90, 1.0 }, 80, 0.25)
  self:playSfx("shoot", 0.28)
  return true
end

function Sandbox:_damageCrate(c, dmg)
  c.hp = (c.hp or 1) - dmg
  self.hitstop = 0.03
  self:spawnParticles(c.x, c.y, 10, { 0.82, 0.58, 0.32 }, 130, 0.35)
  if c.hp <= 0 then
    c.broken = true
    self.stats.boxesBroken = self.stats.boxesBroken + 1
    self:spawnParticles(c.x, c.y, 18, { 0.90, 0.65, 0.35 }, 170, 0.50)
    if c.loot then
      self.level.pickups[#self.level.pickups + 1] = {
        id = "loot_" .. tostring(#self.level.pickups + 1),
        kind = c.loot,
        x = c.x, y = c.y, r = 11, collected = false,
      }
    end
  end
end

function Sandbox:_damageEnemy(e, dmg, kx, ky)
  e.hp = e.hp - dmg
  e.hurtTimer = 0.18
  e.stunTimer = 0.45
  e.state = "stunned"
  e.vx = (kx or 0)
  e.vy = (ky or 0)
  self.hitstop = 0.045
  if self.camera.shake then self.camera:shake(5, 0.14) end
  self:spawnParticles(e.x, e.y, 12, { 1.0, 0.50, 0.32 }, 160, 0.35)
  if e.hp <= 0 then
    e.alive = false
    self.stats.enemiesDefeated = self.stats.enemiesDefeated + 1
    self:spawnParticles(e.x, e.y, 26, { 1.0, 0.62, 0.24 }, 210, 0.60)
    self.level.pickups[#self.level.pickups + 1] = {
      id = "enemy_coin_" .. tostring(#self.level.pickups + 1),
      kind = "coin", x = e.x, y = e.y, r = 12, collected = false,
    }
    self:showToast("¡" .. e.name .. " derrotado! (+Loot)", { 1.0, 0.72, 0.28 }, 2.0)
  end
end

function Sandbox:interact()
  -- Si hay un diálogo abierto, cerrarlo o avanzar
  if self.dialogue:isActive() then
    self.dialogue:close()
    return true
  end

  local p = self.player

  -- 1. NPC Ingeniero (Diálogo)
  for _, npc in ipairs(self.level.npcs) do
    if Systems.dist(p.x, p.y, npc.x, npc.y) <= 58 then
      self.dialogue:start(self.npcGraph, "start", { keys = p.keys, coins = p.coins })
      return true
    end
  end

  -- 2. Espejos rotables (45° por pulsación)
  for _, mir in ipairs(self.level.mirrors) do
    if Systems.dist(p.x, p.y, mir.x, mir.y) <= 56 then
      mir.angle = (mir.angle + pi * 0.25) % pi
      self.stats.mirrorsRotated = self.stats.mirrorsRotated + 1
      self:spawnParticles(mir.x, mir.y, 8, { 0.85, 0.65, 1.0 }, 90, 0.3)
      self:playSfx("switch", 0.32)
      self:showToast(mir.label .. " rotado (" .. tostring(math.floor(math.deg(mir.angle) + 0.5)) .. "°)", { 0.88, 0.55, 1.0 }, 1.4)
      return true
    end
  end

  -- 3. Palancas toggle y botones temporizados
  for _, lv in ipairs(self.level.levers) do
    if Systems.dist(p.x, p.y, lv.x, lv.y) <= 52 then
      if lv.kind == "toggle" then
        lv.active = not lv.active
        self:showToast(lv.label .. (lv.active and ": ACTIVADA" or ": DESACTIVADA"), { 0.98, 0.78, 0.28 }, 1.6)
      elseif lv.kind == "timed" then
        lv.active = true
        lv.remaining = lv.duration or 6.0
        self:showToast(lv.label .. ": temporizador iniciado (" .. tostring(lv.duration) .. "s)", { 0.35, 0.90, 1.0 }, 1.8)
      end
      self:spawnParticles(lv.x, lv.y, 10, { 1.0, 0.85, 0.30 }, 100, 0.35)
      self:playSfx("switch", 0.35)
      return true
    end
  end

  -- 4. Puertas con cerradura (requieren llave)
  for _, dr in ipairs(self.level.doors) do
    if dr.requiresKey and not dr.open then
      local cx, cy = dr.x + dr.w * 0.5, dr.y + dr.h * 0.5
      if Systems.dist(p.x, p.y, cx, cy) <= 78 then
        if p.keys > 0 then
          p.keys = p.keys - 1
          dr.open = true
          self:spawnParticles(cx, cy, 22, { 1.0, 0.88, 0.30 }, 160, 0.55)
          self:playSfx("pickup", 0.45)
          self:showToast("¡Puerta abierta con Llave Dorada!", { 0.45, 0.95, 0.55 }, 2.2)
        else
          self:showToast("Cerrada: necesitas una Llave Dorada (Sala 3 o Ing. Vega)", { 1.0, 0.45, 0.38 }, 2.2)
        end
        return true
      end
    end
  end

  -- 5. Cofre Final y Altar Día/Noche (Sala 6)
  for _, it in ipairs(self.level.interactables) do
    if Systems.dist(p.x, p.y, it.x, it.y) <= 64 then
      if it.kind == "chest" and not it.opened then
        it.opened = true
        self.victory = true
        p.coins = p.coins + 10
        self:spawnParticles(it.x, it.y, 45, { 1.0, 0.86, 0.25 }, 220, 0.95)
        self:spawnParticles(it.x, it.y, 35, { 0.35, 0.95, 1.0 }, 200, 0.95)
        self:playSfx("pickup", 0.5)
        self:showToast("¡Cofre del Tesoro abierto! (+10 Monedas · Demo Completada)", { 0.45, 0.96, 0.58 }, 3.5)
        return true
      elseif it.kind == "daynight" then
        self.nightMode = not self.nightMode
        self:spawnParticles(it.x, it.y, 18, { 0.72, 0.65, 1.0 }, 130, 0.5)
        self:showToast(self.nightMode and "Altar: Modo Noche activado" or "Altar: Modo Día activado", { 0.72, 0.65, 1.0 }, 2.0)
        return true
      end
    end
  end

  return false
end

function Sandbox:_resolveSolidCollisions(ent, radius)
  for _, w in ipairs(self.level.walls) do
    local nx, ny = Systems.resolveCircleRect(ent.x, ent.y, radius, w)
    ent.x, ent.y = nx, ny
  end
  for _, d in ipairs(self.level.doors) do
    if not d.open then
      local nx, ny = Systems.resolveCircleRect(ent.x, ent.y, radius, d)
      ent.x, ent.y = nx, ny
    end
  end
end

function Sandbox:_updatePlatforms(dt)
  for _, pl in ipairs(self.level.platforms) do
    local ox, oy = pl.x, pl.y
    local dx, dy = pl.bx - pl.ax, pl.by - pl.ay
    local len = max(1, sqrt(dx * dx + dy * dy))
    pl.t = pl.t + (pl.speed / len) * pl.dir * dt
    if pl.t >= 1 then pl.t = 1; pl.dir = -1
    elseif pl.t <= 0 then pl.t = 0; pl.dir = 1 end
    pl.x = pl.ax + dx * pl.t
    pl.y = pl.ay + dy * pl.t
    pl.vx = (dt > 0) and ((pl.x - ox) / dt) or 0
    pl.vy = (dt > 0) and ((pl.y - oy) / dt) or 0
  end
end

function Sandbox:_updatePlayer(dt, input)
  local p = self.player
  p.invuln = max(0, p.invuln - dt)
  p.dashCd = max(0, p.dashCd - dt)
  p.swordTimer = max(0, p.swordTimer - dt)
  p.swordCd = max(0, p.swordCd - dt)
  p.shootCd = max(0, p.shootCd - dt)
  p.stamina = min(p.maxStamina, p.stamina + 32 * dt)

  local mx, my = 0, 0
  if input then
    mx, my = input.mx or 0, input.my or 0
  elseif self.interactive and not self.dialogue:isActive() then
    if love.keyboard.isDown("a", "left") then mx = mx - 1 end
    if love.keyboard.isDown("d", "right") then mx = mx + 1 end
    if love.keyboard.isDown("w", "up") then my = my - 1 end
    if love.keyboard.isDown("s", "down") then my = my + 1 end
  end
  local ml = sqrt(mx * mx + my * my)
  if ml > 1e-4 then
    mx, my = mx / ml, my / ml
    p.facingX, p.facingY = mx, my
  end

  local surf = Systems.sampleSurface(self.level.surfaces, p.x, p.y)
  p.surfaceKind = surf.kind

  if p.dashTimer > 0 then
    p.dashTimer = max(0, p.dashTimer - dt)
    p.vx = p.dashDx * 540
    p.vy = p.dashDy * 540
    self.afterimages[#self.afterimages + 1] = { x = p.x, y = p.y, alpha = 0.55 }
  else
    local baseSpeed = 235 * surf.speedMult
    local targetVx = mx * baseSpeed + surf.pushX
    local targetVy = my * baseSpeed + surf.pushY
    local blend = min(1, surf.friction * dt)
    p.vx = p.vx + (targetVx - p.vx) * blend
    p.vy = p.vy + (targetVy - p.vy) * blend
  end

  -- Arrastre de plataforma móvil si el jugador está encima
  p.onPlatform = nil
  for _, pl in ipairs(self.level.platforms) do
    local r = { x = pl.x - pl.w * 0.5, y = pl.y - pl.h * 0.5, w = pl.w, h = pl.h }
    if Systems.pointInRect(p.x, p.y, r) then
      p.onPlatform = pl
      p.x = p.x + pl.vx * dt
      p.y = p.y + pl.vy * dt
      break
    end
  end

  p.x = p.x + p.vx * dt
  p.y = p.y + p.vy * dt

  -- Colisión con cajas (empuje de pushables, bloqueo de destructibles)
  for _, c in ipairs(self.level.crates) do
    if not c.broken then
      local cr = { x = c.x - c.w * 0.5, y = c.y - c.h * 0.5, w = c.w, h = c.h }
      local nx, ny, hit, hnx, hny = Systems.resolveCircleRect(p.x, p.y, p.r, cr)
      if hit then
        if c.pushable then
          c.vx = c.vx - hnx * 145
          c.vy = c.vy - hny * 145
        end
        p.x, p.y = nx, ny
      end
    end
  end

  self:_resolveSolidCollisions(p, p.r)

  -- Bumpers / Trampolines elásticos
  for _, b in ipairs(self.level.bumpers) do
    b.pulse = max(0, (b.pulse or 0) - dt * 4)
    local d = Systems.dist(p.x, p.y, b.x, b.y)
    if d < p.r + b.r then
      local nx = (d > 1e-4) and ((p.x - b.x) / d) or 1
      local ny = (d > 1e-4) and ((p.y - b.y) / d) or 0
      p.x = b.x + nx * (p.r + b.r + 2)
      p.y = b.y + ny * (p.r + b.r + 2)
      p.vx = nx * b.power
      p.vy = ny * b.power
      b.pulse = 1.0
      if self.camera.shake then self.camera:shake(4, 0.12) end
      self:spawnParticles(b.x, b.y, 12, { 0.40, 1.0, 0.80 }, 150, 0.35)
      self:playSfx("jump", 0.35)
    end
  end

  -- Foso energético (si no está en plataforma ni en dash -> daño + regreso seguro)
  if not p.onPlatform and p.dashTimer <= 0 then
    for _, pit in ipairs(self.level.pits) do
      if Systems.pointInRect(p.x, p.y, pit) then
        self:damagePlayer(2, 0, 0)
        p.x, p.y = 890, 655
        p.vx, p.vy = 0, 0
        self:showToast("¡Caíste al Foso Energético! Usa la Plataforma Móvil o Dash", { 1.0, 0.45, 0.35 }, 2.0)
      end
    end
  end

  -- Portales bidireccionales
  local tp, _, dst = Systems.tryTeleportEntity(self.level.portals, p, dt)
  if tp then
    self.stats.portalUses = self.stats.portalUses + 1
    self:spawnParticles(p.x, p.y, 16, dst.color, 140, 0.4)
    self:playSfx("pickup", 0.38)
  end

  -- Checkpoints
  for _, cp in ipairs(self.level.checkpoints) do
    if Systems.dist(p.x, p.y, cp.x, cp.y) <= 30 then
      if not cp.activated then
        cp.activated = true
        self:spawnParticles(cp.x, cp.y, 16, { 0.35, 1.0, 0.65 }, 120, 0.5)
        self:showToast("Checkpoint activado: " .. cp.label, { 0.35, 1.0, 0.65 }, 2.0)
      end
      p.respawnX, p.respawnY = cp.x, cp.y + 28
    end
  end

  -- Coleccionables (llaves, monedas, corazones)
  for _, pk in ipairs(self.level.pickups) do
    if not pk.collected and Systems.dist(p.x, p.y, pk.x, pk.y) <= p.r + pk.r + 4 then
      pk.collected = true
      if pk.kind == "key" then
        p.keys = p.keys + 1
        self:showToast("¡Llave Dorada recogida! Abre la puerta de la Sala 6", { 1.0, 0.86, 0.25 }, 2.6)
      elseif pk.kind == "coin" then
        p.coins = p.coins + 1
      elseif pk.kind == "heart" then
        p.hp = min(p.maxHp, p.hp + 3)
        self:showToast("+3 Salud recuperada", { 0.38, 1.0, 0.55 }, 1.5)
      end
      self:spawnParticles(pk.x, pk.y, 10, { 1.0, 0.88, 0.32 }, 110, 0.35)
      self:playSfx("pickup", 0.35)
    end
  end
end

function Sandbox:_updateCrates(dt)
  for _, c in ipairs(self.level.crates) do
    if c.pushable and not c.broken then
      local surf = Systems.sampleSurface(self.level.surfaces, c.x, c.y)
      c.vx = c.vx + surf.pushX * dt * 2.5
      c.vy = c.vy + surf.pushY * dt * 2.5
      c.x = c.x + c.vx * dt
      c.y = c.y + c.vy * dt
      local damp = max(0, 1 - 9.0 * dt)
      c.vx, c.vy = c.vx * damp, c.vy * damp
      self:_resolveSolidCollisions(c, c.w * 0.5)
      Systems.tryTeleportEntity(self.level.portals, c, dt)
    end
  end
end

function Sandbox:_updateSignalsAndLasers(dt)
  local lv = self.level
  local sig = lv.signals

  -- Placas de presión (jugador o caja encima)
  for _, pl in ipairs(lv.plates) do
    local pressed = Systems.dist(self.player.x, self.player.y, pl.x, pl.y) <= pl.r + 6
    if not pressed then
      for _, c in ipairs(lv.crates) do
        if c.pushable and not c.broken and Systems.dist(c.x, c.y, pl.x, pl.y) <= pl.r + 14 then
          pressed = true
          break
        end
      end
    end
    pl.pressed = pressed
    sig:set(pl.id, pressed)
  end

  -- Palancas y botones temporizados
  for _, l in ipairs(lv.levers) do
    if l.kind == "timed" and l.active then
      l.remaining = max(0, (l.remaining or 0) - dt)
      if l.remaining <= 0 then l.active = false end
    end
    sig:set(l.id, l.active)
  end

  -- Raycasting láser
  self.beams = Systems.computeLasers(lv.laserEmitters, lv.mirrors, lv.laserReceivers, lv.walls, lv.doors, lv.crates)
  for _, rec in ipairs(lv.laserReceivers) do
    if rec.signal then sig:set(rec.signal, rec.hit) end
  end

  -- Evaluar compuertas lógicas AND / OR / NOT
  sig:evaluate()

  -- Actualizar puertas controladas por señal
  for _, d in ipairs(lv.doors) do
    if d.signal then
      local wasOpen = d.open
      d.open = sig:get(d.signal)
      if d.open and not wasOpen then
        self:showToast(d.label .. " abierta por señal lógica", d.color, 1.8)
        self:playSfx("switch", 0.35)
      end
    end
  end
end

function Sandbox:_updateTrapsAndAI(dt)
  local lv = self.level
  local p = self.player

  -- 1. Pinchos cíclicos
  for _, sp in ipairs(lv.spikes) do
    sp.timer = (sp.timer + dt) % sp.period
    sp.extended = sp.timer < sp.activeTime
    if sp.extended and Systems.pointInRect(p.x, p.y, sp) then
      self:damagePlayer(1.5, 0, -140)
    end
  end

  -- 2. Sierras sobre raíles
  for _, sw in ipairs(lv.saws) do
    sw.rot = sw.rot + dt * 8.5
    local dx, dy = sw.bx - sw.ax, sw.by - sw.ay
    local len = max(1, sqrt(dx * dx + dy * dy))
    sw.x = sw.x + (dx / len) * sw.speed * sw.dir * dt
    sw.y = sw.y + (dy / len) * sw.speed * sw.dir * dt
    if sw.dir > 0 and sw.x >= sw.bx then sw.dir = -1
    elseif sw.dir < 0 and sw.x <= sw.ax then sw.dir = 1 end
    if Systems.dist(p.x, p.y, sw.x, sw.y) < p.r + sw.r then
      local ang = atan2(p.y - sw.y, p.x - sw.x)
      self:damagePlayer(2, cos(ang) * 260, sin(ang) * 260)
    end
  end

  -- 3. Torreta centinela con raycast y disparo
  for _, tur in ipairs(lv.turrets) do
    local d = Systems.dist(tur.x, tur.y, p.x, p.y)
    tur.hasSight = (d <= tur.range) and Systems.hasLineOfSight(tur.x, tur.y, p.x, p.y, lv.walls, lv.doors)
    if tur.hasSight then
      tur.angle = atan2(p.y - tur.y, p.x - tur.x)
      tur.cooldown = tur.cooldown - dt
      if tur.cooldown <= 0 then
        tur.cooldown = tur.fireInterval
        self.projectiles[#self.projectiles + 1] = {
          x = tur.x + cos(tur.angle) * 24,
          y = tur.y + sin(tur.angle) * 24,
          vx = cos(tur.angle) * 290,
          vy = sin(tur.angle) * 290,
          r = 6,
          owner = "enemy",
          bouncesLeft = 0,
          life = 3.0,
          portalCooldown = 0,
          color = { 1.0, 0.32, 0.36 },
        }
        self:playSfx("shoot", 0.25)
      end
    else
      tur.cooldown = min(tur.fireInterval, tur.cooldown + dt * 0.5)
    end
  end

  -- 4. Enemigos IA con NavGrid A*
  for _, e in ipairs(lv.enemies) do
    if e.alive then
      e.hurtTimer = max(0, e.hurtTimer - dt)
      e.attackCd = max(0, e.attackCd - dt)
      if e.stunTimer > 0 then
        e.stunTimer = max(0, e.stunTimer - dt)
        e.x = e.x + e.vx * dt
        e.y = e.y + e.vy * dt
        e.vx, e.vy = e.vx * max(0, 1 - 10 * dt), e.vy * max(0, 1 - 10 * dt)
        if e.stunTimer <= 0 then e.state = "patrol" end
      else
        local dPlayer = Systems.dist(e.x, e.y, p.x, p.y)
        local sees = dPlayer <= e.visionRange and Systems.hasLineOfSight(e.x, e.y, p.x, p.y, lv.walls, lv.doors)
        if sees then
          e.state = "chase"
          e.pathTimer = e.pathTimer - dt
          if e.pathTimer <= 0 or not e.path then
            e.pathTimer = 0.35
            e.path = self.navGrid:findPath(e.x, e.y, p.x, p.y)
          end
        else
          if e.state == "chase" and dPlayer > e.visionRange * 1.45 then
            e.state = "patrol"
            e.path = nil
          end
        end

        local tx, ty = e.x, e.y
        if e.state == "chase" and e.path and #e.path >= 2 then
          tx, ty = e.path[2].x, e.path[2].y
          if Systems.dist(e.x, e.y, tx, ty) < 16 then
            table.remove(e.path, 1)
          end
        elseif e.state == "chase" then
          tx, ty = p.x, p.y
        else
          local wp = e.waypoints[e.wpIdx]
          if wp then
            tx, ty = wp.x, wp.y
            if Systems.dist(e.x, e.y, tx, ty) < 14 then
              e.wpIdx = (e.wpIdx % #e.waypoints) + 1
            end
          end
        end

        local dx, dy = tx - e.x, ty - e.y
        local l = sqrt(dx * dx + dy * dy)
        if l > 2 then
          local spd = (e.state == "chase") and (e.speed * 1.25) or e.speed
          e.x = e.x + (dx / l) * spd * dt
          e.y = e.y + (dy / l) * spd * dt
          e.facing = atan2(dy, dx)
        end

        -- Contacto con jugador
        if dPlayer < p.r + e.r and e.attackCd <= 0 then
          e.attackCd = 0.8
          local ang = atan2(p.y - e.y, p.x - e.x)
          self:damagePlayer(1.5, cos(ang) * 240, sin(ang) * 240)
        end
      end
      self:_resolveSolidCollisions(e, e.r)
    end
  end
end

function Sandbox:_updateProjectiles(dt)
  local lv = self.level
  for i = #self.projectiles, 1, -1 do
    local pr = self.projectiles[i]
    pr.life = pr.life - dt
    local alive = pr.life > 0
    if alive then
      pr.x = pr.x + pr.vx * dt
      pr.y = pr.y + pr.vy * dt

      -- Portales también teletransportan proyectiles
      Systems.tryTeleportEntity(lv.portals, pr, dt)

      -- Rebote o impacto contra muros y puertas cerradas
      local hitWall, hnx, hny = false, 0, 0
      for _, w in ipairs(lv.walls) do
        local nx, ny, hit, rnx, rny = Systems.resolveCircleRect(pr.x, pr.y, pr.r, w)
        if hit then pr.x, pr.y, hitWall, hnx, hny = nx, ny, true, rnx, rny; break end
      end
      if not hitWall then
        for _, d in ipairs(lv.doors) do
          if not d.open then
            local nx, ny, hit, rnx, rny = Systems.resolveCircleRect(pr.x, pr.y, pr.r, d)
            if hit then pr.x, pr.y, hitWall, hnx, hny = nx, ny, true, rnx, rny; break end
          end
        end
      end

      if hitWall then
        if (pr.bouncesLeft or 0) > 0 then
          pr.bouncesLeft = pr.bouncesLeft - 1
          local dot = pr.vx * hnx + pr.vy * hny
          pr.vx = pr.vx - 2 * dot * hnx
          pr.vy = pr.vy - 2 * dot * hny
          self:spawnParticles(pr.x, pr.y, 5, pr.color, 90, 0.25)
        else
          self:spawnParticles(pr.x, pr.y, 7, pr.color, 100, 0.25)
          alive = false
        end
      end

      -- Impacto de proyectiles del jugador
      if alive and pr.owner == "player" then
        for _, t in ipairs(lv.torches) do
          if not t.lit and Systems.dist(pr.x, pr.y, t.x, t.y) <= 22 then
            t.lit = true
            self:spawnParticles(t.x, t.y, 12, { 1.0, 0.72, 0.24 }, 100, 0.45)
          end
        end
        for _, tgt in ipairs(lv.targets) do
          if not tgt.hit and Systems.dist(pr.x, pr.y, tgt.x, tgt.y) <= tgt.r + pr.r then
            tgt.hit = true
            self.stats.targetsHit = self.stats.targetsHit + 1
            self.player.coins = self.player.coins + 2
            self:spawnParticles(tgt.x, tgt.y, 16, { 1.0, 0.85, 0.28 }, 150, 0.45)
            self:showToast("¡Diana activada! (+2 Monedas)", { 1.0, 0.85, 0.28 }, 1.6)
            alive = false
            break
          end
        end
        if alive then
          for _, c in ipairs(lv.crates) do
            if c.destructible and not c.broken and Systems.dist(pr.x, pr.y, c.x, c.y) <= 24 then
              self:_damageCrate(c, 1)
              alive = false
              break
            end
          end
        end
        if alive then
          for _, e in ipairs(lv.enemies) do
            if e.alive and Systems.dist(pr.x, pr.y, e.x, e.y) <= e.r + pr.r then
              self:_damageEnemy(e, 1, pr.vx * 0.45, pr.vy * 0.45)
              alive = false
              break
            end
          end
        end
      elseif alive and pr.owner == "enemy" then
        if Systems.dist(pr.x, pr.y, self.player.x, self.player.y) <= self.player.r + pr.r then
          self:damagePlayer(1.5, pr.vx * 0.5, pr.vy * 0.5)
          alive = false
        end
      end
    end

    if not alive then
      table.remove(self.projectiles, i)
    end
  end
end

function Sandbox:_updateNearbyPrompt()
  local p = self.player
  local prompt = nil
  for _, npc in ipairs(self.level.npcs) do
    if Systems.dist(p.x, p.y, npc.x, npc.y) <= 58 then prompt = { x = npc.x, y = npc.y - 32, text = "[E] Hablar con " .. npc.name } end
  end
  if not prompt then
    for _, mir in ipairs(self.level.mirrors) do
      if Systems.dist(p.x, p.y, mir.x, mir.y) <= 56 then prompt = { x = mir.x, y = mir.y - 30, text = "[E] Rotar " .. mir.label } end
    end
  end
  if not prompt then
    for _, lv in ipairs(self.level.levers) do
      if Systems.dist(p.x, p.y, lv.x, lv.y) <= 52 then prompt = { x = lv.x, y = lv.y - 28, text = "[E] " .. lv.label } end
    end
  end
  if not prompt then
    for _, dr in ipairs(self.level.doors) do
      if dr.requiresKey and not dr.open then
        local cx, cy = dr.x + dr.w * 0.5, dr.y + dr.h * 0.5
        if Systems.dist(p.x, p.y, cx, cy) <= 78 then
          prompt = { x = cx, y = cy - 36, text = "[E] Abrir con Llave" }
        end
      end
    end
  end
  if not prompt then
    for _, it in ipairs(self.level.interactables) do
      if Systems.dist(p.x, p.y, it.x, it.y) <= 64 then
        if it.kind == "chest" and not it.opened then
          prompt = { x = it.x, y = it.y - 34, text = "[E] Abrir Cofre" }
        elseif it.kind == "daynight" then
          prompt = { x = it.x, y = it.y - 34, text = "[E] Alternar Día/Noche" }
        end
      end
    end
  end
  self.nearbyPrompt = prompt
end

function Sandbox:update(dt, input)
  dt = min(max(dt or 0, 0), 0.05)
  self.time = self.time + dt

  if self.toast then
    self.toast.time = self.toast.time - dt
    if self.toast.time <= 0 then self.toast = nil end
  end

  if self.hitstop > 0 then
    self.hitstop = max(0, self.hitstop - dt)
    if self.camera.update then self.camera:update(dt) end
    return
  end

  self:_updatePlatforms(dt)
  self:_updatePlayer(dt, input)
  self:_updateCrates(dt)
  self:_updateSignalsAndLasers(dt)
  self:_updateTrapsAndAI(dt)
  self:_updateProjectiles(dt)
  self:_updateNearbyPrompt()

  -- Evaluar TriggerZones
  if self.triggers and self.triggers.update then
    self.triggers:update(self.player.x, self.player.y, dt, self.player)
  end

  -- Partículas ambientales del túnel de viento
  if math.random() < 0.35 then
    self.particles[#self.particles + 1] = {
      x = 1260 + math.random(0, 240), y = 510,
      vx = math.random(-12, 12), vy = -190,
      life = 0.85, maxLife = 0.85, r = 2.0,
      color = { 0.72, 0.94, 1.0 },
    }
  end

  -- Actualizar partículas y afterimages
  for i = #self.particles, 1, -1 do
    local pt = self.particles[i]
    pt.life = pt.life - dt
    if pt.life <= 0 then
      table.remove(self.particles, i)
    else
      pt.x = pt.x + pt.vx * dt
      pt.y = pt.y + pt.vy * dt
      pt.vx, pt.vy = pt.vx * max(0, 1 - 3 * dt), pt.vy * max(0, 1 - 3 * dt)
    end
  end
  for i = #self.afterimages, 1, -1 do
    local a = self.afterimages[i]
    a.alpha = a.alpha - dt * 3.2
    if a.alpha <= 0 then table.remove(self.afterimages, i) end
  end

  -- Seguimiento de cámara suave (followSpeed + Dead Zone + Look-Ahead exponencial de Camera)
  if self.camera then
    if self.camera.follow then
      self.camera:follow(self.player.x, self.player.y, dt)
    else
      self.camera:moveTo(self.player.x, self.player.y)
    end
    if self.camera.update then self.camera:update(dt) end
  end
end

-- === Renderizado del Mundo + Iluminación + HUD ===

function Sandbox:draw()
  local g = love.graphics
  local lv = self.level
  local p = self.player
  local W, H = self.width, self.height

  g.clear(0.06, 0.075, 0.105, 1)
  g.push("all")

  -- Transformación de cámara 2D
  if self.camera and self.camera.attach then
    self.camera:attach()
  else
    g.translate(math.floor(W * 0.5 - self.camera.x), math.floor(H * 0.5 - self.camera.y))
  end

  -- 1. Suelo de las 6 salas con rejilla y rótulos discretos
  for _, z in ipairs(lv.zones) do
    g.setColor(0.095, 0.112, 0.148, 1)
    g.rectangle("fill", z.x, z.y, z.w, z.h)
    g.setColor(z.color[1], z.color[2], z.color[3], 0.07)
    g.rectangle("fill", z.x + 28, z.y + 28, z.w - 56, z.h - 56, 8, 8)
    g.setColor(1, 1, 1, 0.035)
    g.setLineWidth(1)
    for gx = z.x, z.x + z.w, 64 do g.line(gx, z.y, gx, z.y + z.h) end
    for gy = z.y, z.y + z.h, 64 do g.line(z.x, gy, z.x + z.w, gy) end

    g.setFont(self.fontTitle)
    g.setColor(z.color[1], z.color[2], z.color[3], 0.55)
    g.print(z.name, z.x + 42, z.y + 38)
    g.setFont(self.fontSmall)
    g.setColor(0.75, 0.80, 0.90, 0.55)
    g.print(z.subtitle, z.x + 42, z.y + 60)
  end

  -- 2. Zona de Curación (TriggerZone en Sala 1)
  g.setColor(0.22, 0.85, 0.45, 0.16 + 0.05 * sin(self.time * 3))
  g.rectangle("fill", 80, 520, 150, 120, 10, 10)
  g.setColor(0.32, 0.95, 0.55, 0.75)
  g.setLineWidth(1.5)
  g.rectangle("line", 80, 520, 150, 120, 10, 10)
  g.setFont(self.fontSmall)
  g.printf("Zona de Curación\n(TriggerZone +HP)", 80, 566, 150, "center")

  -- 3. Superficies físicas (Hielo, Barro, Cintas, Viento)
  for _, s in ipairs(lv.surfaces) do
    if s.kind == "ice" then
      g.setColor(0.42, 0.82, 0.98, 0.28)
      g.rectangle("fill", s.x, s.y, s.w, s.h, 6, 6)
      g.setColor(0.65, 0.92, 1.0, 0.7)
      g.rectangle("line", s.x, s.y, s.w, s.h, 6, 6)
    elseif s.kind == "mud" then
      g.setColor(0.42, 0.28, 0.16, 0.48)
      g.rectangle("fill", s.x, s.y, s.w, s.h, 6, 6)
      g.setColor(0.64, 0.46, 0.28, 0.7)
      g.rectangle("line", s.x, s.y, s.w, s.h, 6, 6)
    elseif s.kind == "conveyor" then
      g.setColor(0.18, 0.21, 0.27, 0.95)
      g.rectangle("fill", s.x, s.y, s.w, s.h, 4, 4)
      g.setColor(0.96, 0.72, 0.24, 0.55)
      local dir = (s.vx or 0) >= 0 and 1 or -1
      local off = (self.time * 90 * dir) % 32
      for cx = s.x + 12, s.x + s.w - 16, 32 do
        local px = cx + off
        if px >= s.x + 6 and px <= s.x + s.w - 10 then
          g.line(px - 6 * dir, s.y + 14, px + 6 * dir, s.y + s.h * 0.5, px - 6 * dir, s.y + s.h - 14)
        end
      end
      g.setColor(0.45, 0.50, 0.60, 0.8)
      g.rectangle("line", s.x, s.y, s.w, s.h, 4, 4)
    elseif s.kind == "wind" then
      g.setColor(0.45, 0.88, 1.0, 0.12)
      g.rectangle("fill", s.x, s.y, s.w, s.h, 6, 6)
      g.setColor(0.55, 0.92, 1.0, 0.5)
      g.rectangle("line", s.x, s.y, s.w, s.h, 6, 6)
    end
    g.setFont(self.fontSmall)
    g.setColor(0.92, 0.95, 1.0, 0.8)
    g.printf(s.label, s.x + 4, s.y + 6, s.w - 8, "center")
  end

  -- 4. Foso energético y Plataforma Móvil
  for _, pit in ipairs(lv.pits) do
    g.setColor(0.04, 0.02, 0.08, 0.95)
    g.rectangle("fill", pit.x, pit.y, pit.w, pit.h, 6, 6)
    g.setColor(0.85, 0.25, 0.45, 0.55)
    g.rectangle("line", pit.x, pit.y, pit.w, pit.h, 6, 6)
  end
  for _, pl in ipairs(lv.platforms) do
    g.setColor(0.32, 0.45, 0.62, 1)
    g.rectangle("fill", pl.x - pl.w * 0.5, pl.y - pl.h * 0.5, pl.w, pl.h, 6, 6)
    g.setColor(0.55, 0.85, 1.0, 0.9)
    g.setLineWidth(2)
    g.rectangle("line", pl.x - pl.w * 0.5, pl.y - pl.h * 0.5, pl.w, pl.h, 6, 6)
  end

  -- 5. Cables de señal animados (SignalNetwork)
  for _, w in ipairs(lv.signals.wires) do
    local active = lv.signals:get(w.signalId)
    g.setLineWidth(active and 3.5 or 2)
    g.setColor(active and { 0.32, 0.96, 0.65, 0.95 } or { 0.30, 0.34, 0.42, 0.65 })
    g.line(w.fromX, w.fromY, w.toX, w.toY)
    if active then
      local t = (self.time * 1.4) % 1
      local px = w.fromX + (w.toX - w.fromX) * t
      local py = w.fromY + (w.toY - w.fromY) * t
      g.setColor(1, 1, 1, 0.95)
      g.circle("fill", px, py, 3.5)
    end
  end
  -- Etiqueta visual de compuerta AND en Sala 3
  local andOn = lv.signals:get("gate_and")
  g.setColor(andOn and { 0.20, 0.65, 0.38, 0.9 } or { 0.16, 0.18, 0.24, 0.95 })
  g.rectangle("fill", 1998, 296, 44, 32, 5, 5)
  g.setColor(andOn and { 0.45, 1.0, 0.65 } or { 0.95, 0.72, 0.28 })
  g.setLineWidth(1.5)
  g.rectangle("line", 1998, 296, 44, 32, 5, 5)
  g.setFont(self.fontSmall)
  g.printf("AND", 1998, 306, 44, "center")

  -- 6. Placas de presión, Palancas y Checkpoints
  for _, pl in ipairs(lv.plates) do
    g.setColor(pl.pressed and { 0.32, 0.96, 0.58, 0.9 } or { 0.32, 0.36, 0.46, 0.9 })
    g.circle("fill", pl.x, pl.y, pl.r)
    g.setColor(1, 1, 1, 0.65)
    g.circle("line", pl.x, pl.y, pl.r)
    g.printf(pl.label, pl.x - 36, pl.y + pl.r + 3, 72, "center")
  end
  for _, l in ipairs(lv.levers) do
    g.setColor(l.active and { 0.32, 0.96, 0.62 } or { 0.92, 0.58, 0.24 })
    g.rectangle("fill", l.x - 12, l.y - 12, 24, 24, 4, 4)
    g.setColor(1, 1, 1, 0.8)
    g.rectangle("line", l.x - 12, l.y - 12, 24, 24, 4, 4)
    local lbl = l.label
    if l.kind == "timed" and l.active then
      lbl = string.format("%s (%.1fs)", l.label, l.remaining or 0)
    end
    g.printf(lbl, l.x - 50, l.y + 15, 100, "center")
  end
  for _, cp in ipairs(lv.checkpoints) do
    g.setColor(cp.activated and { 0.32, 0.96, 0.65 } or { 0.45, 0.50, 0.60 })
    g.circle("fill", cp.x, cp.y, 12)
    g.setColor(1, 1, 1, 0.85)
    g.circle("line", cp.x, cp.y, 16)
    g.printf(cp.label, cp.x - 40, cp.y + 18, 80, "center")
  end

  -- 7. Bumpers / Trampolines
  for _, b in ipairs(lv.bumpers) do
    local r = b.r + (b.pulse or 0) * 6
    g.setColor(0.20, 0.85, 0.78, 0.85)
    g.circle("fill", b.x, b.y, r)
    g.setColor(1, 1, 1, 0.9)
    g.setLineWidth(2)
    g.circle("line", b.x, b.y, r)
  end

  -- 8. Portales bidireccionales
  for _, pair in ipairs(lv.portals) do
    for _, pt in ipairs({ pair.a, pair.b }) do
      local pulse = 2 * sin(self.time * 5)
      g.setColor(pt.color[1], pt.color[2], pt.color[3], 0.25)
      g.circle("fill", pt.x, pt.y, pt.r + 7 + pulse)
      g.setColor(pt.color[1], pt.color[2], pt.color[3], 0.92)
      g.setLineWidth(3)
      g.circle("line", pt.x, pt.y, pt.r + pulse * 0.5)
      g.printf(pt.label, pt.x - 36, pt.y + pt.r + 6, 72, "center")
    end
  end

  -- 9. Pinchos cíclicos y Sierra sobre raíles
  for _, sp in ipairs(lv.spikes) do
    g.setColor(sp.extended and { 0.95, 0.26, 0.30, 0.85 } or { 0.22, 0.24, 0.30, 0.9 })
    g.rectangle("fill", sp.x, sp.y, sp.w, sp.h, 4, 4)
    g.setColor(sp.extended and { 1, 0.8, 0.8 } or { 0.45, 0.48, 0.55 })
    g.rectangle("line", sp.x, sp.y, sp.w, sp.h, 4, 4)
    if sp.extended then
      g.setColor(1, 1, 1, 0.9)
      for sx = sp.x + 12, sp.x + sp.w - 10, 16 do
        for sy = sp.y + 12, sp.y + sp.h - 10, 16 do
          g.circle("fill", sx, sy, 3.5)
        end
      end
    end
  end
  for _, sw in ipairs(lv.saws) do
    g.setColor(0.28, 0.32, 0.40, 0.8)
    g.setLineWidth(4)
    g.line(sw.ax, sw.ay, sw.bx, sw.by)
    g.setColor(0.92, 0.32, 0.36, 1)
    g.circle("fill", sw.x, sw.y, sw.r)
    g.setColor(1, 0.85, 0.85, 0.9)
    for k = 0, 7 do
      local a = sw.rot + k * (pi * 0.25)
      g.line(sw.x + cos(a) * 10, sw.y + sin(a) * 10, sw.x + cos(a) * (sw.r + 5), sw.y + sin(a) * (sw.r + 5))
    end
  end

  -- 10. Muros y Puertas
  g.setLineWidth(1.5)
  for _, w in ipairs(lv.walls) do
    g.setColor(0.18, 0.22, 0.30, 1)
    g.rectangle("fill", w.x, w.y, w.w, w.h, 3, 3)
    g.setColor(0.32, 0.38, 0.50, 1)
    g.rectangle("line", w.x, w.y, w.w, w.h, 3, 3)
  end
  for _, d in ipairs(lv.doors) do
    if d.open then
      g.setColor(d.color[1], d.color[2], d.color[3], 0.16)
      g.rectangle("line", d.x, d.y, d.w, d.h, 3, 3)
    else
      g.setColor(d.color[1], d.color[2], d.color[3], 0.88)
      g.rectangle("fill", d.x, d.y, d.w, d.h, 3, 3)
      g.setColor(1, 1, 1, 0.75)
      g.rectangle("line", d.x, d.y, d.w, d.h, 3, 3)
    end
  end

  -- 11. Óptica: Emisores, Rayos Láser, Espejos y Receptores
  for _, b in ipairs(self.beams) do
    g.setColor(b.color[1], b.color[2], b.color[3], 0.28)
    g.setLineWidth(8)
    g.line(b.x1, b.y1, b.x2, b.y2)
    g.setColor(1, 0.85, 0.90, 0.95)
    g.setLineWidth(2.2)
    g.line(b.x1, b.y1, b.x2, b.y2)
  end
  for _, em in ipairs(lv.laserEmitters) do
    g.setColor(0.95, 0.24, 0.42, 1)
    g.circle("fill", em.x, em.y, 14)
    g.setColor(1, 1, 1, 0.9)
    g.circle("line", em.x, em.y, 14)
  end
  for _, mir in ipairs(lv.mirrors) do
    local half = mir.len * 0.5
    local mx, my = cos(mir.angle) * half, sin(mir.angle) * half
    g.setColor(0.24, 0.28, 0.36, 0.9)
    g.circle("fill", mir.x, mir.y, 12)
    g.setColor(0.68, 0.92, 1.0, 1)
    g.setLineWidth(5)
    g.line(mir.x - mx, mir.y - my, mir.x + mx, mir.y + my)
    g.setLineWidth(1.5)
    g.setColor(1, 1, 1, 0.8)
    g.printf(mir.label, mir.x - 36, mir.y + 18, 72, "center")
  end
  for _, rec in ipairs(lv.laserReceivers) do
    g.setColor(rec.hit and { 0.35, 1.0, 0.62 } or { 0.48, 0.26, 0.56 })
    g.circle("fill", rec.x, rec.y, rec.r)
    g.setColor(1, 1, 1, 0.9)
    g.circle("line", rec.x, rec.y, rec.r)
  end

  -- 12. Cajas (empujables y destructibles), Antorchas, Dianas, Pickups, NPC e Interactables
  for _, c in ipairs(lv.crates) do
    if not c.broken then
      if c.pushable then
        g.setColor(0.36, 0.58, 0.82, 1)
      else
        g.setColor(0.66, 0.44, 0.24, 1)
      end
      g.rectangle("fill", c.x - c.w * 0.5, c.y - c.h * 0.5, c.w, c.h, 4, 4)
      g.setColor(1, 1, 1, 0.65)
      g.rectangle("line", c.x - c.w * 0.5, c.y - c.h * 0.5, c.w, c.h, 4, 4)
    end
  end
  for _, t in ipairs(lv.torches) do
    g.setColor(0.35, 0.25, 0.16, 1)
    g.circle("fill", t.x, t.y, 9)
    if t.lit then
      local fl = 2 * sin(self.time * 12 + t.x)
      g.setColor(1.0, 0.68, 0.18, 0.95)
      g.circle("fill", t.x, t.y - 3, 7 + fl * 0.3)
    end
  end
  for _, tgt in ipairs(lv.targets) do
    g.setColor(tgt.hit and { 0.35, 0.96, 0.58 } or { 0.98, 0.34, 0.34 })
    g.circle("fill", tgt.x, tgt.y, tgt.r)
    g.setColor(1, 1, 1, 0.9)
    g.circle("line", tgt.x, tgt.y, tgt.r * 0.55)
  end
  for _, pk in ipairs(lv.pickups) do
    if not pk.collected then
      local bob = 3 * sin(self.time * 4 + pk.x)
      if pk.kind == "key" then
        g.setColor(1.0, 0.86, 0.22, 1)
        g.circle("fill", pk.x, pk.y + bob, 11)
        g.setColor(1, 1, 1, 0.9)
        g.printf("KEY", pk.x - 20, pk.y + bob - 5, 40, "center")
      elseif pk.kind == "coin" then
        g.setColor(1.0, 0.82, 0.24, 1)
        g.circle("fill", pk.x, pk.y + bob, 8)
      elseif pk.kind == "heart" then
        g.setColor(1.0, 0.32, 0.45, 1)
        g.circle("fill", pk.x, pk.y + bob, 9)
      end
    end
  end
  for _, npc in ipairs(lv.npcs) do
    g.setColor(0.32, 0.78, 0.98, 1)
    g.circle("fill", npc.x, npc.y, npc.r)
    g.setColor(1, 1, 1, 0.9)
    g.circle("line", npc.x, npc.y, npc.r)
    g.printf(npc.name, npc.x - 44, npc.y + 20, 88, "center")
  end
  for _, it in ipairs(lv.interactables) do
    if it.kind == "chest" then
      g.setColor(it.opened and { 0.45, 0.92, 0.55 } or { 0.98, 0.78, 0.22 })
      g.rectangle("fill", it.x - 20, it.y - 14, 40, 28, 5, 5)
      g.setColor(1, 1, 1, 0.85)
      g.rectangle("line", it.x - 20, it.y - 14, 40, 28, 5, 5)
    elseif it.kind == "daynight" then
      g.setColor(self.nightMode and { 0.58, 0.48, 0.98 } or { 1.0, 0.82, 0.30 })
      g.circle("fill", it.x, it.y, 18)
      g.setColor(1, 1, 1, 0.85)
      g.circle("line", it.x, it.y, 18)
    end
    g.printf(it.label, it.x - 56, it.y + 22, 112, "center")
  end

  -- 13. Torretas y Enemigos IA
  for _, tur in ipairs(lv.turrets) do
    if tur.hasSight then
      g.setColor(1.0, 0.25, 0.30, 0.45)
      g.setLineWidth(1.5)
      g.line(tur.x, tur.y, p.x, p.y)
    end
    g.setColor(0.32, 0.36, 0.46, 1)
    g.circle("fill", tur.x, tur.y, tur.r)
    g.setColor(1.0, 0.35, 0.38, 1)
    g.setLineWidth(4)
    g.line(tur.x, tur.y, tur.x + cos(tur.angle) * 26, tur.y + sin(tur.angle) * 26)
  end
  for _, e in ipairs(lv.enemies) do
    if e.alive then
      -- Ruta A* en modo Debug
      if self.debugDraw and e.path and #e.path >= 2 then
        g.setColor(1.0, 0.82, 0.25, 0.85)
        g.setLineWidth(2)
        for i = 1, #e.path - 1 do
          g.line(e.path[i].x, e.path[i].y, e.path[i + 1].x, e.path[i + 1].y)
        end
      end
      if self.debugDraw then
        g.setColor(1.0, 0.35, 0.35, 0.14)
        g.circle("fill", e.x, e.y, e.visionRange)
      end
      g.setColor(e.hurtTimer > 0 and { 1, 1, 1 } or (e.state == "chase" and { 1.0, 0.30, 0.32 } or { 0.88, 0.52, 0.24 }))
      g.circle("fill", e.x, e.y, e.r)
      g.setColor(1, 1, 1, 0.85)
      g.circle("line", e.x, e.y, e.r)
      -- Barra de vida del enemigo
      g.setColor(0.08, 0.08, 0.10, 0.85)
      g.rectangle("fill", e.x - 18, e.y - 28, 36, 5, 2, 2)
      g.setColor(0.98, 0.34, 0.36, 1)
      g.rectangle("fill", e.x - 18, e.y - 28, 36 * (e.hp / e.maxHp), 5, 2, 2)
    end
  end

  -- 14. Proyectiles, Estela Dash y Jugador
  for _, pr in ipairs(self.projectiles) do
    g.setColor(pr.color[1], pr.color[2], pr.color[3], 1)
    g.circle("fill", pr.x, pr.y, pr.r)
  end
  for _, a in ipairs(self.afterimages) do
    g.setColor(0.35, 0.88, 1.0, a.alpha * 0.6)
    g.circle("fill", a.x, a.y, p.r)
  end

  -- Jugador
  local blink = (p.invuln > 0) and (math.floor(self.time * 18) % 2 == 0)
  if not blink then
    g.setColor(0.28, 0.82, 1.0, 1)
    g.circle("fill", p.x, p.y, p.r)
    g.setColor(1, 1, 1, 0.95)
    g.setLineWidth(2)
    g.circle("line", p.x, p.y, p.r)
    -- Indicador de dirección
    g.line(p.x, p.y, p.x + p.facingX * 18, p.y + p.facingY * 18)
  end
  -- Arco visual de espada
  if p.swordTimer > 0 then
    g.setColor(0.75, 0.96, 1.0, 0.78)
    g.arc("fill", p.x, p.y, 48, p.swordAngle - 0.85, p.swordAngle + 0.85)
  end

  -- 15. Partículas
  for _, pt in ipairs(self.particles) do
    local a = max(0, pt.life / pt.maxLife)
    g.setColor(pt.color[1], pt.color[2], pt.color[3], a)
    g.circle("fill", pt.x, pt.y, pt.r)
  end

  -- 16. Prompt contextual flotante [E]
  if self.nearbyPrompt and not self.dialogue:isActive() then
    local pr = self.nearbyPrompt
    g.setFont(self.fontSmall)
    local tw = self.fontSmall:getWidth(pr.text) + 16
    g.setColor(0.06, 0.08, 0.12, 0.92)
    g.rectangle("fill", pr.x - tw * 0.5, pr.y - 12, tw, 22, 5, 5)
    g.setColor(0.38, 0.88, 1.0, 0.95)
    g.setLineWidth(1)
    g.rectangle("line", pr.x - tw * 0.5, pr.y - 12, tw, 22, 5, 5)
    g.setColor(1, 1, 1, 1)
    g.printf(pr.text, pr.x - tw * 0.5, pr.y - 7, tw, "center")
  end

  -- 17. Modo Noche: oscuridad suave + halos de luz aditivos
  if self.nightMode then
    g.setColor(0.02, 0.03, 0.08, 0.62)
    g.rectangle("fill", 0, 0, lv.width, lv.height)
    g.setBlendMode("add")
    local function glow(x, y, rad, col)
      g.setColor(col[1], col[2], col[3], 0.24)
      g.circle("fill", x, y, rad)
      g.setColor(col[1], col[2], col[3], 0.35)
      g.circle("fill", x, y, rad * 0.45)
    end
    glow(p.x, p.y, 130, { 0.45, 0.82, 1.0 })
    for _, t in ipairs(lv.torches) do
      if t.lit then glow(t.x, t.y, 150, { 1.0, 0.65, 0.22 }) end
    end
    for _, pair in ipairs(lv.portals) do
      glow(pair.a.x, pair.a.y, 90, pair.a.color)
      glow(pair.b.x, pair.b.y, 90, pair.b.color)
    end
    for _, pr in ipairs(self.projectiles) do
      glow(pr.x, pr.y, 55, pr.color)
    end
    g.setBlendMode("alpha")
  end

  if self.camera and self.camera.detach then
    self.camera:detach()
  end

  -- === HUD EN PANTALLA ===
  self:_drawHud(g, W, H)
  g.pop()
end

function Sandbox:_drawHud(g, W, H)
  local p = self.player
  local zone = self.level.zones[self.currentZoneId] or self.level.zones[1]

  -- Panel superior izquierdo: Vida, Stamina, Inventario y Superficie actual
  g.setColor(0.06, 0.08, 0.12, 0.88)
  g.rectangle("fill", 14, 14, 290, 96, 8, 8)
  g.setColor(0.28, 0.34, 0.46, 0.9)
  g.setLineWidth(1)
  g.rectangle("line", 14, 14, 290, 96, 8, 8)

  g.setFont(self.fontBody)
  g.setColor(0.95, 0.97, 1.0, 1)
  g.print("EVOL Mechanics Sandbox 2D", 26, 22)

  -- Barra HP
  g.setFont(self.fontSmall)
  g.setColor(0.85, 0.88, 0.95, 1)
  g.print(string.format("HP %.0f/%.0f", p.hp, p.maxHp), 26, 44)
  g.setColor(0.16, 0.18, 0.24, 1)
  g.rectangle("fill", 96, 44, 194, 12, 4, 4)
  g.setColor(0.96, 0.30, 0.36, 1)
  g.rectangle("fill", 96, 44, 194 * (p.hp / p.maxHp), 12, 4, 4)

  -- Barra Stamina
  g.setColor(0.85, 0.88, 0.95, 1)
  g.print("Energía", 26, 62)
  g.setColor(0.16, 0.18, 0.24, 1)
  g.rectangle("fill", 96, 62, 194, 10, 4, 4)
  g.setColor(0.32, 0.84, 1.0, 1)
  g.rectangle("fill", 96, 62, 194 * (p.stamina / p.maxStamina), 10, 4, 4)

  -- Inventario y estado
  g.setColor(1.0, 0.86, 0.28, 1)
  g.print(string.format("Llaves: %d   Monedas: %d", p.keys, p.coins), 26, 82)
  g.setColor(0.65, 0.85, 0.98, 1)
  g.print("Suelo: " .. tostring(p.surfaceKind), 182, 82)

  -- Panel superior derecho: Selector rápido de 6 Salas [1-6]
  local rw = 264
  g.setColor(0.06, 0.08, 0.12, 0.88)
  g.rectangle("fill", W - rw - 14, 14, rw, 134, 8, 8)
  g.setColor(0.28, 0.34, 0.46, 0.9)
  g.rectangle("line", W - rw - 14, 14, rw, 134, 8, 8)
  g.setFont(self.fontSmall)
  g.setColor(0.70, 0.76, 0.88, 1)
  g.print("SALAS INTERACTIVAS (pulsa 1-6)", W - rw - 2, 22)
  for idx, z in ipairs(self.level.zones) do
    local isCur = (idx == self.currentZoneId)
    local yy = 38 + (idx - 1) * 17
    if isCur then
      g.setColor(z.color[1], z.color[2], z.color[3], 0.22)
      g.rectangle("fill", W - rw - 8, yy - 2, rw - 12, 16, 3, 3)
    end
    g.setColor(isCur and { 1, 1, 1, 1 } or { 0.72, 0.78, 0.88, 0.9 })
    g.print(z.name, W - rw - 2, yy)
  end

  -- Toast central superior
  if self.toast then
    g.setFont(self.fontBody)
    local tw = self.fontBody:getWidth(self.toast.text) + 28
    local tx = math.floor((W - tw) * 0.5)
    g.setColor(0.06, 0.08, 0.12, 0.92)
    g.rectangle("fill", tx, 16, tw, 28, 6, 6)
    g.setColor(self.toast.color[1], self.toast.color[2], self.toast.color[3], 0.95)
    g.rectangle("line", tx, 16, tw, 28, 6, 6)
    g.setColor(1, 1, 1, 1)
    g.printf(self.toast.text, tx, 22, tw, "center")
  end

  -- Caja de Diálogo NPC (cuando está activa)
  if self.dialogue:isActive() then
    local cur = self.dialogue:getCurrent()
    local dw, dh = min(680, W - 40), 146
    local dx, dy = math.floor((W - dw) * 0.5), H - dh - 44
    g.setColor(0.05, 0.07, 0.11, 0.96)
    g.rectangle("fill", dx, dy, dw, dh, 10, 10)
    g.setColor(0.35, 0.85, 1.0, 0.95)
    g.setLineWidth(1.5)
    g.rectangle("line", dx, dy, dw, dh, 10, 10)
    g.setFont(self.fontBody)
    g.setColor(1.0, 0.84, 0.30, 1)
    g.print(cur.speaker, dx + 16, dy + 12)
    g.setColor(0.94, 0.96, 1.0, 1)
    g.printf(cur.text, dx + 16, dy + 32, dw - 32, "left")
    g.setFont(self.fontSmall)
    for idx, ch in ipairs(cur.choices) do
      g.setColor(0.45, 0.92, 1.0, 1)
      g.print(ch.label, dx + 20, dy + 68 + (idx - 1) * 18)
    end
  end

  -- Barra inferior de controles
  g.setColor(0.05, 0.06, 0.09, 0.88)
  g.rectangle("fill", 0, H - 26, W, 26)
  g.setFont(self.fontSmall)
  g.setColor(0.78, 0.84, 0.92, 1)
  local helpStr = string.format(
    "WASD Mover · Shift/Esp Dash · J/Clic1 Espada · K/Clic2 Orbe · E Interactuar · 1-6 Salas · N %s · F3 Debug:%s · R Reiniciar | %s",
    self.nightMode and "Día" or "Noche",
    self.debugDraw and "ON" or "OFF",
    zone.name
  )
  g.print(helpStr, 12, H - 19)
end

-- === Entradas de teclado y ratón ===

function Sandbox:keypressed(key)
  if self.dialogue:isActive() then
    local n = tonumber(key)
    if n then
      self.dialogue:choose(n)
      return
    elseif key == "escape" or key == "e" then
      self.dialogue:close()
      return
    end
    return
  end

  if key == "lshift" or key == "rshift" or key == "space" then
    self:triggerDash()
  elseif key == "j" then
    self:triggerSword()
  elseif key == "k" then
    self:triggerShoot()
  elseif key == "e" then
    self:interact()
  elseif key == "n" then
    self.nightMode = not self.nightMode
    self:showToast(self.nightMode and "Modo Noche activado" or "Modo Día activado", { 0.72, 0.65, 1.0 }, 1.6)
  elseif key == "f3" then
    self.debugDraw = not self.debugDraw
    self:showToast("Debug visual: " .. (self.debugDraw and "ACTIVADO (A*, visión, señales)" or "DESACTIVADO"), { 1.0, 0.82, 0.30 }, 1.8)
  elseif key == "r" then
    self:reset()
  elseif key >= "1" and key <= "6" then
    self:teleportToZone(tonumber(key))
  end
end

function Sandbox:mousepressed(x, y, button)
  if self.dialogue:isActive() then return end
  -- Apuntar hacia el ratón en coordenadas del mundo
  if self.camera and self.camera.toWorld then
    local wx, wy = self.camera:toWorld(x, y)
    local dx, dy = wx - self.player.x, wy - self.player.y
    local l = sqrt(dx * dx + dy * dy)
    if l > 1e-4 then
      self.player.facingX, self.player.facingY = dx / l, dy / l
    end
  end
  if button == 1 then
    self:triggerSword()
  elseif button == 2 then
    self:triggerShoot()
  end
end

function Sandbox:wheelmoved(_, dy)
  if self.camera and self.camera.setZoom then
    self.camera:setZoom((self.camera.zoom or 1) * (1.12 ^ dy))
  end
end

function Sandbox:resize(w, h)
  self.width, self.height = w, h
  if self.camera and self.camera.setViewport then
    self.camera:setViewport(w, h)
  end
end

function Sandbox:release()
end

return Sandbox
