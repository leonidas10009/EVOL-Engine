local Camera = require("src.engine.camera")
local Physics = require("src.engine.physics")
local Controller = require("src.engine.platformer_controller")
local MovingPlatform = require("src.engine.moving_platform")
local Audio = require("src.engine.audio")
local VFX = require("src.engine.vfx")
local Presets = require("src.demo.vfx_presets")
local Animations = require("src.demo.platformer_animations")
local Guards = require("src.demo.canopy_guards")
local Art = require("src.demo.canopy_art")
local Screenshot = require("src.util.screenshot")
local Map = require("src.demo.canopy_map")
local Clouds = require("src.engine.reactive_clouds")
local Weather = require("src.engine.weather")
local Environment = require("src.engine.environment")
local Quality = require("src.engine.quality")

local Level = {}
Level.__index = Level

local VIEW_W, VIEW_H = 960, 540
local WORLD_H = Map.height
local HALF_W, HALF_H = 14, 19
local HEALTH = 3
local ATTACK_REACH, ATTACK_HEIGHT = 54, 25
local ATTACK_COOLDOWN, ATTACK_FLASH = 0.31, 0.15

function Level.new(opts)
  opts = opts or {}
  if opts.size then love.window.setMode(opts.size[1], opts.size[2], { resizable = true }) end
  if opts.vsync ~= nil then love.window.setVSync(opts.vsync) end
  if not opts.screenshot then love.window.setTitle("EVOL Engine - Ruinas del Dosel") end
  local map = opts.canopyDraft and Map.parse(opts.canopyDraft) or Map.load(opts.canopyMap)
  local self = setmetatable({ opts = opts, map = map, frames = 0 }, Level)
  self.camera = Camera.new({ width = VIEW_W, height = VIEW_H, followSpeed = 5,
    bounds = { x = 0, y = 0, w = self.map.width, h = WORLD_H } })
  self:resize(love.graphics.getDimensions())
  self.physics = Physics.new({ gravityY = 1200 })
  self.audio = Audio.new(opts)
  self.vfx = VFX.new(Presets.platformer)
  self.quality = opts.quality or "alta"
  self.vfx:setQuality(Quality.profiles[self.quality])
  self.animations = Animations.new()
  self.guards = Guards.new(self.map.enemies)
  self.art = Art.new(self.map)
  local lights = {}
  for _, prop in ipairs(self.map.props) do
    if prop.kind == "torch" then lights[#lights + 1] = { x = prop.x, y = prop.y - 20 } end
  end
  self.weather = Weather.new(self.map.terrain, lights, self.map.weather)
  if opts.environment then
    self.environment = Environment.new({ hour = opts.environmentHour })
    self.environment:setPreset(opts.environment)
    if opts.screenshot then self.environment:update(2) end
    self.weatherLayer = love.graphics.newCanvas(VIEW_W, VIEW_H, { dpiscale = 1 })
  end
  local zones = {}
  for _, mist in ipairs(self.map.mist) do
    zones[#zones + 1] = { x = mist.x, y = mist.y, radius = mist.w, wind = mist.minX }
  end
  self.mist = Clouds.new(zones)
  self.mistEmitter = { { r = 18 } }
  for _, block in ipairs(self.map.terrain) do
    local body = self.physics:addBody({ x = block.x + block.w / 2, y = block.y + block.h / 2 })
    self.physics:addCollider(body, "box", { width = block.w, height = block.h })
  end
  for _, crate in ipairs(self.map.crates) do
    crate.body = self.physics:addBody({ x = crate.x, y = crate.y - crate.h / 2 })
    self.physics:addCollider(crate.body, "box", { width = crate.w, height = crate.h })
  end
  local lift = self.map.lift
  if lift then
    self.lift = self.physics:addBody({ x = lift.x, y = lift.y, type = "kinematic" })
    self.physics:addCollider(self.lift, "box", { width = lift.w, height = lift.h, friction = 0 })
    self.liftMotion = MovingPlatform.new(self.lift, lift.x, lift.y, lift.x, lift.minX, lift.maxX)
  end
  self.player = self.physics:addBody({ type = "dynamic", fixedRotation = true, bullet = true })
  self.physics:addCollider(self.player, "box", { width = HALF_W * 2, height = HALF_H * 2, friction = 0 })
  self.controller = Controller.new(self.physics, self.player, {
    halfWidth = HALF_W, halfHeight = HALF_H,
    onLand = function(speed, x, y)
      self.landed = speed > 185
      if self.landed then self.vfx:play("landing_dust", x, y) end
    end,
  })
  self:restart()
  return self
end

function Level:respawn()
  local point = self.checkpoint or self.map.spawn
  self.player:setPosition(point.x, point.y - HALF_H - 2)
  self.player:setLinearVelocity(0, 0)
  self.player:setAwake(true)
  self.controller:reset()
  self.animations.player:reset()
  self.guards:reset()
  self.camera:moveTo(point.x, VIEW_H / 2)
  self.health, self.invulnerable, self.knockTime = HEALTH, 0.8, 0
  self.attackCooldown, self.attackFlash, self.attackFacing = 0, 0, 1
  self.shield, self.wingTime, self.airJumpUsed = false, 0, false
  self.jumpKeys, self.jumpConsumed = {}, false
  self.facing, self.landed = 1, false
end

function Level:restart()
  self.checkpoint, self.won, self.portalOpen = nil, false, false
  self.seals, self.deaths, self.elapsed = 0, 0, 0
  for _, seal in ipairs(self.map.seals) do seal.taken = false end
  for _, crate in ipairs(self.map.crates) do
    crate.broken, crate.taken, crate.breakTime = false, false, 0
    crate.body:setActive(true)
  end
  self.vfx:clear()
  self.animations.portal:reset()
  if #self.map.seals == 0 then
    self.portalOpen = true
    self.animations.portal:setState("opening")
  end
  local lift = self.map.lift
  if lift then
    self.lift:setPosition(lift.x, lift.y)
    self.lift:setLinearVelocity(0, 0)
    self.liftMotion.target = 2
  end
  self.physics.accumulator = 0
  self:respawn()
  self.invulnerable = 0
end

function Level:loseLife()
  self.deaths = self.deaths + 1
  self.audio:playSfx("respawn")
  self:respawn()
end

function Level:hitGuard(enemy, damage)
  enemy.health = math.max(0, enemy.health - damage)
  enemy.dead, enemy.hitTime = enemy.health == 0, 0.18
  self.vfx:play("gate_sparks", enemy.x, enemy.y - enemy.config.height / 2,
    { strength = enemy.dead and 0.78 or 0.38 })
  self.audio:playSfx(enemy.dead and "select" or "plate", 0.7)
end

function Level:attack()
  if self.won or self.attackCooldown > 0 or self.knockTime > 0 then return end
  self.attackCooldown, self.attackFlash, self.attackFacing = ATTACK_COOLDOWN, ATTACK_FLASH, self.facing
  local x, y = self.player:getPosition()
  local target, crateTarget, best = nil, nil, math.huge
  for _, enemy in ipairs(self.guards.agents) do
    local distance = (enemy.x - x) * self.attackFacing
    local targetY = enemy.y - enemy.config.height / 2
    if not enemy.dead and distance >= 0 and distance < best
      and distance - enemy.config.width * 0.39 <= ATTACK_REACH and math.abs(targetY - y) <= ATTACK_HEIGHT
      and not self.physics:raycast(x, y, enemy.x, targetY, false, self.player) then
      target, best = enemy, distance
    end
  end
  for _, crate in ipairs(self.map.crates) do
    local distance = (crate.x - x) * self.attackFacing
    local targetY = crate.y - crate.h / 2
    if not crate.broken and distance >= 0 and distance < best
      and distance - crate.w / 2 <= ATTACK_REACH and math.abs(targetY - y) <= ATTACK_HEIGHT then
      local hit = self.physics:raycast(x, y, crate.x, targetY, false, self.player)
      if hit and hit.fixture:getBody() == crate.body then
        crateTarget, best = crate, distance
      end
    end
  end
  if crateTarget then
    crateTarget.broken = true
    crateTarget.body:setActive(false)
    self.vfx:play("gate_sparks", crateTarget.x, crateTarget.y - crateTarget.h / 2, { strength = 0.8 })
    self.vfx:play("shock_burst", crateTarget.x, crateTarget.y - crateTarget.h / 2, { strength = 0.45 })
    self.audio:playSfx("plate")
  elseif target then self:hitGuard(target, 1) end
end

function Level:interact(px, py, previousFeet, vy)
  for _, crate in ipairs(self.map.crates) do
    if crate.broken and not crate.taken and crate.breakTime >= 0.12
      and math.abs(px - crate.x) < 27 and math.abs(py - (crate.y - 20)) < 30 then
      crate.taken = true
      if crate.preset.reward == "shield" then self.shield = true
      elseif crate.preset.reward == "double_jump" then self.wingTime = crate.preset.seconds end
      self.vfx:play("trampoline", crate.x, crate.y - 20, { strength = 0.55 })
      self.audio:playSfx("select")
    end
  end
  for _, enemy in ipairs(self.guards.agents) do
    local config = enemy.config
    local top = enemy.y - config.height
    if not enemy.dead and math.abs(px - enemy.x) < HALF_W + config.width * 0.39
      and py + HALF_H >= top and py - HALF_H < enemy.y then
      if vy > 0 and previousFeet <= top + 8 then
        self:hitGuard(enemy, 2)
        self.controller:launch(320)
      elseif self.invulnerable <= 0 and enemy.hitTime <= 0 then
        if self.shield then self.shield = false else self.health = self.health - 1 end
        self.vfx:play("gate_sparks", px, py, { strength = 0.45 })
        self.camera:shake(5, 0.2)
        if self.health == 0 then self:loseLife(); return end
        self.audio:playSfx("plate")
        self.invulnerable, self.knockTime = 1.15, 0.16
        self.knockDirection = px < enemy.x and -1 or 1
        self.player:setLinearVelocity(210 * self.knockDirection, -260)
      end
    end
  end
  for _, seal in ipairs(self.map.seals) do
    if not seal.taken and math.abs(px - seal.x) < 27 and math.abs(py - seal.y) < 34 then
      seal.taken = true
      self.seals = self.seals + 1
      self.audio:playSfx("select")
      self.vfx:play("gate_sparks", seal.x, seal.y)
      if self.seals == #self.map.seals then
        self.portalOpen = true
        self.animations.portal:setState("opening")
        self.audio:playSfx("goal", 0.5)
      end
    end
  end
  for _, checkpoint in ipairs(self.map.checkpoints) do
    if checkpoint.x > (self.checkpoint and self.checkpoint.x or 0)
      and math.abs(px - checkpoint.x) < 31 and math.abs(py + HALF_H - checkpoint.y) < 25 then
      self.checkpoint, self.health = checkpoint, HEALTH
      self.audio:playSfx("select")
      self.vfx:play("gate_sparks", checkpoint.x, checkpoint.y - 35, { strength = 0.7 })
    end
  end
  local portal = self.map.portal
  if self.portalOpen and math.abs(px - portal.x) < 21 and math.abs(py + HALF_H - portal.y) < 35 then
    self.won = true
    self.audio:playSfx("goal")
    self.vfx:play("gate_sparks", portal.x, portal.y - 35, { strength = 1.5 })
  end
end

function Level:update(dt, axis)
  if self.editor then return end
  if self.won then self.vfx:update(dt); return end
  if axis == nil then
    axis = 0
    if not self.opts.screenshot then
      if love.keyboard.isDown("a", "left") then axis = axis - 1 end
      if love.keyboard.isDown("d", "right") then axis = axis + 1 end
    end
  end
  local oldFeet = self.player:getY() + HALF_H
  self.invulnerable = math.max(0, self.invulnerable - dt)
  self.knockTime = math.max(0, self.knockTime - dt)
  self.attackCooldown = math.max(0, self.attackCooldown - dt)
  self.attackFlash = math.max(0, self.attackFlash - dt)
  self.wingTime = math.max(0, self.wingTime - dt)
  for _, crate in ipairs(self.map.crates) do
    if crate.broken and crate.breakTime < 0.4 then crate.breakTime = crate.breakTime + dt end
  end
  self.landed = false
  self.elapsed = self.elapsed + dt
  if axis ~= 0 and self.knockTime == 0 then self.facing = axis < 0 and -1 or 1 end
  local previousVy = select(2, self.player:getLinearVelocity())
  self.physics:update(dt, function(step)
    local motion = self.liftMotion and self.liftMotion:plan(step)
    self.controller:step(step, self.knockTime > 0 and self.knockDirection or axis, motion)
    if self.controller.grounded then self.airJumpUsed = false end
    if self.liftMotion then self.liftMotion:apply() end
  end)
  self.physics:drainEvents()
  self.guards:update(dt, self.physics, self.player)
  local px, py = self.player:getPosition()
  local vx, vy = self.player:getLinearVelocity()
  if py > WORLD_H + 80 then
    self:loseLife()
    return
  end
  self:interact(px, py, oldFeet, math.max(previousVy, vy))
  px, py = self.player:getPosition()
  self.camera:follow(px + 86 * self.facing, VIEW_H / 2, dt)
  self.camera:update(dt)
  local weatherDt = self.opts.screenshot and 1 / 60 or dt
  if self.environment then self.environment:update(weatherDt) end
  self.weather:update(weatherDt, self.camera, self.environment)
  self.animations.player:update(dt, { grounded = self.controller.grounded, running = math.abs(vx) > 18,
    rising = vy < 0, landed = self.landed })
  for _, event in ipairs(self.animations.player:drainEvents()) do
    if event.name == "footstep" then
      self.vfx:play("landing_dust", px, py + HALF_H, { strength = 0.26 })
    end
  end
  self.animations.portal:update(dt)
  self.animations.torch:update(dt)
  self.art:update(dt)
  local visible = self.camera:getVisibleBounds(70)
  for index, prop in ipairs(self.map.props) do
    if prop.kind == "torch" then
      local name = prop.x >= visible.x and prop.x <= visible.x + visible.w and "flame_graph" or nil
      self.vfx:setEmitter("graph-torch-" .. index, name, prop.x, prop.y - 23)
    end
  end
  local mistBody = self.mistEmitter[1]
  mistBody.x, mistBody.y, mistBody.vx, mistBody.vy = px, py, vx, vy
  self.mist:update(dt, self.mistEmitter)
  self.vfx:update(dt)
end

function Level:resize(w, h)
  self.width, self.height = w, h
end

function Level:keypressed(key)
  if key == "f6" and not self.opts.screenshot then
    self.editor = not self.editor and (self.mapEditor
      or require("src.demo.canopy_editor").new(Map.read(self.opts.canopyMap))) or nil
    self.mapEditor = self.editor or self.mapEditor
    self.jumpKeys, self.jumpConsumed = {}, false
    self.controller:releaseJump()
    return
  end
  if self.editor then self.editor:keypressed(key); return end
  if key == "q" then self.quality = Quality.next(self.quality); self.vfx:setQuality(Quality.profiles[self.quality]); return end
  local preset = self.environment and Environment.shortcuts[tonumber(key) or 0]
  if preset then self.environment:setPreset(preset); return end
  if self.weather:toggle(key) then return end
  if key == "escape" then love.event.quit(0)
  elseif key == "r" then self:restart()
  elseif key == "f2" then self.guards:toggle()
  elseif key == "f3" then self.debug = not self.debug
  elseif key == "f4" then self.showSeams = not self.showSeams
  elseif key == "x" then self:attack()
  elseif (key == "space" or key == "up") and not self.won then
    if self.jumpKeys[key] then return end
    self.jumpKeys[key] = true
    if self.jumpConsumed then return end
    self.jumpConsumed = true
    if self.wingTime > 0 and not self.airJumpUsed and not self.controller.grounded and self.controller.coyote <= 0 then
      self.airJumpUsed = true
      self.controller:launch(455)
      local x, y = self.player:getPosition()
      self.vfx:play("landing_dust", x, y + HALF_H, { strength = 0.8 })
    else
      self.controller:pressJump()
    end
    self.audio:playSfx("jump", 0.55)
  end
end

function Level:keyreleased(key)
  if key == "space" or key == "up" then
    self.jumpKeys[key] = nil
    if not next(self.jumpKeys) then
      self.jumpConsumed = false
      self.controller:releaseJump()
    end
  end
end

function Level:mousepressed(x, y, button)
  if self.editor then self.editor:mousepressed(x, y, button) end
end

function Level:wheelmoved(dx, dy)
  if self.editor then self.editor:wheelmoved(dx, dy) end
end

function Level:draw()
  if self.editor then self.editor:draw(); return end
  self.art:draw(self, VIEW_W, VIEW_H, self.map.width, HALF_W, HALF_H)
  self.frames = self.frames + 1
  if self.opts.screenshot and self.frames == (self.opts.frames or 6) then
    Screenshot.capture(self.opts.screenshot, function(ok) love.event.quit(ok and 0 or 1) end)
  end
end

function Level:release()
  if self.weatherLayer then self.weatherLayer:release() end
  self.vfx:release()
  self.guards:release()
  self.physics:destroy()
end

return Level
