local Physics = require("src.engine.physics")
local Controller = require("src.engine.platformer_controller")
local MovingPlatform = require("src.engine.moving_platform")
local Layout = require("src.engine.sprite_layout")
local SpriteCollider = require("src.engine.sprite_collider")
local Objects = require("src.demo.platformer_objects")
local Animations = require("src.demo.platformer_animations")
local VFX = require("src.engine.vfx")
local Quality = require("src.engine.quality")
local Presets = require("src.demo.vfx_presets")
local Audio = require("src.engine.audio")
local Screenshot = require("src.util.screenshot")

local App = {}
App.__index = App

local WIDTH, HEIGHT = 960, 540
local SPAWN_X, SPAWN_Y = 80, 448
local HALF_WIDTH, HALF_HEIGHT = 14, 19
local PROPS = "assets/examples/sprites/tiles-and-props/"

local function loadTerrain()
  local terrain = {}
  local contents = assert(love.filesystem.read("src/demo/levels/jump_station.csv"))
  for line in contents:gmatch("[^\r\n]+") do
    local x, y, w, h = line:match("^([^,]+),([^,]+),([^,]+),([^,]+)$")
    assert(x and tonumber(x) and tonumber(y) and tonumber(w) and tonumber(h), "Invalid terrain row: " .. line)
    terrain[#terrain + 1] = { x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h) }
  end
  return terrain
end

function App.new(opts)
  opts = opts or {}
  local self = setmetatable({ opts = opts, frames = 0 }, App)
  if opts.size then love.window.setMode(opts.size[1], opts.size[2], { resizable = true }) end
  if opts.vsync ~= nil then love.window.setVSync(opts.vsync) end
  if not opts.screenshot then love.window.setTitle("EVOL Engine - Estación de salto") end
  self:resize(love.graphics.getDimensions())
  self.terrain = loadTerrain()
  local source = opts.stationDraft or Objects.read(opts.platformerObjects)
  self.objects, self.instances = Objects.parse(source, self.terrain, WIDTH, HEIGHT)
  self.physics = Physics.new({ gravityY = 1200 })
  self.animations = Animations.new()
  self.vfx = VFX.new(Presets.platformer)
  self.quality = opts.quality or "alta"
  self.vfx:setQuality(Quality.profiles[self.quality])
  self.audio = Audio.new(opts)
  self.cloud = Layout.load("assets/platformer/cloud.png")
  self.crateArt = Layout.load(PROPS .. "sprite_059.png")

  local tile = Layout.load(PROPS .. "sprite_001.png", { analyzeSeams = true })
  local caps = { startPixels = 12, endPixels = 12 }
  local styles = {
    x = Layout.stripStyle(tile, "x", caps),
    y = Layout.stripStyle(tile, "y", caps),
  }
  local strips = {}
  for _, block in ipairs(self.terrain) do
    local floor = self.physics:addBody(block)
    self.physics:addCollider(floor, "box", { width = block.w, height = block.h, friction = 0.6 })
    strips[#strips + 1] = {
      x = block.x - block.w / 2, y = block.y - block.h / 2,
      w = block.w, h = block.h, style = block.w < block.h and "y" or "x",
    }
  end
  self.terrainArt = {}
  for _, strip in ipairs(Layout.mergeHorizontal(strips)) do
    self.terrainArt[#self.terrainArt + 1] = {
      x = strip.x, y = strip.y,
      strip = Layout.planStrip(styles[strip.style], strip.w, strip.h),
    }
  end

  self.player = self.physics:addBody({ type = "dynamic", fixedRotation = true, bullet = true })
  self.physics:addCollider(self.player, "box", { width = HALF_WIDTH * 2, height = HALF_HEIGHT * 2, friction = 0, data = "player" })
  self.controller = Controller.new(self.physics, self.player, {
    halfWidth = HALF_WIDTH, halfHeight = HALF_HEIGHT,
    onLand = function(speed, x, y)
      self.landed = speed > 170
      if self.landed then self.vfx:play("landing_dust", x, y) end
    end,
  })
  self:setupObjects()
  self:reset()
  return self
end

function App:setupObjects()
  local objects = self.objects
  self.gates = {}
  local function addObject(kind, object)
    local body = self.physics:addBody({
      x = object.x, y = object.y,
      type = kind == "crate" and "dynamic" or (kind == "lift" and "kinematic" or "static"),
      fixedRotation = kind == "crate", bullet = kind == "crate",
      linearDamping = kind == "crate" and 7 or 0,
    })
    self[kind] = self[kind] or body
    if kind == "gate" then self.gates[object.id] = body end
    if kind == "crate" then
      local art = self.crateArt
      local bounds = art.bounds
      local _, _, scale = Layout.fit(art, object.width, object.height)
      local offsetX = -(bounds.x + bounds.w / 2) * scale
      local offsetY = object.height / 2 - (bounds.y + bounds.h) * scale
      local fixture, _, mesh = SpriteCollider.attachConvexMesh(body, PROPS .. "sprite_059.png", {
        scale = scale, offsetX = offsetX, offsetY = offsetY,
        threshold = 0.6, tolerance = 0.5, friction = 0.55, data = kind,
      })
      assert(fixture, "Crate sprite has no collision shape")
      self.crateContours = {}
      for _, contour in ipairs(mesh.contours) do
        local points = {}
        for i = 1, #contour.points, 2 do
          points[i] = contour.points[i] * scale + offsetX
          points[i + 1] = contour.points[i + 1] * scale + offsetY
        end
        self.crateContours[#self.crateContours + 1] = points
      end
    else
      self.physics:addCollider(body, "box", {
        width = object.width, height = object.height, data = kind,
        sensor = kind == "plate" or kind == "trampoline" or kind == "goal",
        friction = kind == "lift" and 0 or 0.3,
      })
    end
  end
  for _, kind in ipairs({ "crate", "trampoline", "lift", "goal" }) do
    addObject(kind, objects[kind])
  end
  for _, kind in ipairs({ "plate", "gate" }) do
    for _, object in ipairs(self.instances[kind]) do addObject(kind, object) end
  end
  local lift = objects.lift
  self.liftMotion = MovingPlatform.new(self.lift, lift.x, lift.y, lift.x, lift.top, lift.speed)
end

function App:reset()
  self.player:setPosition(SPAWN_X, SPAWN_Y)
  self.player:setLinearVelocity(0, 0)
  for _, kind in ipairs({ "crate", "lift" }) do
    local body, object = self[kind], self.objects[kind]
    body:setPosition(object.x, object.y)
    body:setLinearVelocity(0, 0)
    body:setAwake(true)
  end
  for _, gate in pairs(self.gates) do gate:setActive(true) end
  self.pressedPlates = {}
  self.liftMotion.target = 2
  self.controller:reset()
  self.vfx:clear()
  for _, animation in pairs(self.animations) do animation:reset() end
  self.physics.accumulator = 0
  self.physics:drainEvents()
  self.platePressed, self.won, self.landed = false, false, false
  self.facing = 1
end

local function overlaps(body, halfWidth, halfHeight, object)
  local x, y = body:getPosition()
  return math.abs(x - object.x) < halfWidth + object.width / 2
    and math.abs(y - object.y) < halfHeight + object.height / 2
end

function App:update(dt, axis)
  if self.editor then return end
  if axis == nil then
    axis = 0
    if not self.opts.screenshot then
      if love.keyboard.isDown("a", "left") then axis = axis - 1 end
      if love.keyboard.isDown("d", "right") then axis = axis + 1 end
    end
  end
  if axis ~= 0 then self.facing = axis < 0 and -1 or 1 end
  self.landed = false
  local steps = self.physics:update(dt, function(step)
    local motion = self.liftMotion:plan(step)
    self.controller:step(step, axis, motion)
    self.liftMotion:apply()
    local vx, vy = self.crate:getLinearVelocity()
    local limit = self.objects.crate.speed
    self.crate:setLinearVelocity(math.max(-limit, math.min(limit, vx)), vy)
  end)
  if steps > 0 then self:updateInteractions() end

  local vx, vy = self.player:getLinearVelocity()
  self.animations.player:update(dt, {
    grounded = self.controller.grounded, rising = vy < 0,
    running = math.abs(vx) > 18, landed = self.landed,
  })
  for _, name in ipairs({ "spring", "portal", "goal", "beetle" }) do self.animations[name]:update(dt) end
  for _, event in ipairs(self.animations.player:drainEvents()) do
    if event.name == "footstep" then
      local x, y = self.player:getPosition()
      self.vfx:play("landing_dust", x, y + HALF_HEIGHT, { strength = 0.35 })
    end
  end
  self.vfx:update(dt)
end

function App:updateInteractions()
  if self.player:getY() > HEIGHT + 60 then
    self:reset()
    self.audio:playSfx("respawn")
    return
  end

  local objects = self.objects
  local crateWidth, crateHeight = objects.crate.width / 2, objects.crate.height / 2
  local requested = {}
  for _, plate in ipairs(self.instances.plate) do
    local pressed = overlaps(self.crate, crateWidth, crateHeight, plate)
    self.pressedPlates[plate.id] = pressed
    if pressed then requested[plate.target] = true end
  end
  self.platePressed = self.pressedPlates[objects.plate.id]
  for _, object in ipairs(self.instances.gate) do
    local gate = self.gates[object.id]
    if requested[object.id] and gate:isActive() then
      gate:setActive(false)
      if gate == self.gate then Animations.reversePortal(self.animations.portal, "opening") end
      self.vfx:play("gate_sparks", object.x, object.y)
      self.audio:playSfx("plate")
    elseif not requested[object.id] and not gate:isActive()
      and not overlaps(self.player, HALF_WIDTH, HALF_HEIGHT, object)
      and not overlaps(self.crate, crateWidth, crateHeight, object) then
      gate:setActive(true)
      if gate == self.gate then Animations.reversePortal(self.animations.portal, "closing") end
    end
  end

  for _, event in ipairs(self.physics:drainEvents()) do
    if event.kind == "begin" and (event.a == "player" or event.b == "player") then
      local other = event.a == "player" and event.b or event.a
      local _, vy = self.player:getLinearVelocity()
      if other == "trampoline" and vy >= 0 then
        self.controller:launch(objects.trampoline.speed)
        self.animations.spring:setState("recoil", true)
        self.vfx:play("trampoline", objects.trampoline.x, objects.trampoline.y)
        self.audio:playSfx("trampoline")
      elseif other == "goal" and not self.won then
        self.won = true
        self.animations.goal:setState("opening")
        self.audio:playSfx("goal")
      end
    end
  end
end

function App:resize(width, height)
  self.width, self.height = width, height
end

function App:keypressed(key)
  if key == "f6" and not self.opts.screenshot then
    self.editor = not self.editor and (self.mapEditor or require("src.demo.canopy_editor").new(
      Objects.read(self.opts.platformerObjects), self.terrain)) or nil
    self.mapEditor = self.editor or self.mapEditor
    self.controller:releaseJump()
    return
  end
  if self.editor then self.editor:keypressed(key); return end
  if key == "q" then self.quality = Quality.next(self.quality); self.vfx:setQuality(Quality.profiles[self.quality]); return end
  if key == "space" or key == "up" then
    self.controller:pressJump()
    self.audio:playSfx("jump")
  elseif key == "r" then self:reset()
  elseif key == "f3" then self.showColliders = not self.showColliders
  elseif key == "f4" then self.showSeams = not self.showSeams
  elseif key == "escape" then love.event.quit(0)
  end
end

function App:keyreleased(key)
  if key == "space" or key == "up" then self.controller:releaseJump() end
end

local function drawBox(mode, x, y, w, h)
  love.graphics.rectangle(mode, x - w / 2, y - h / 2, w, h)
end

function App:draw()
  if self.editor then self.editor:draw(); return end
  local g, objects = love.graphics, self.objects
  local scale = math.min(self.width / WIDTH, self.height / HEIGHT)
  g.clear(0.055, 0.075, 0.13)
  g.push("all")
  g.origin()
  g.translate((self.width - WIDTH * scale) / 2, (self.height - HEIGHT * scale) / 2)
  g.scale(scale)
  g.setColor(0.19, 0.25, 0.38, 0.65)
  Layout.drawFit(self.cloud, 96, 95, 220, 82)
  Layout.drawFit(self.cloud, 628, 145, 255, 95)

  for _, art in ipairs(self.terrainArt) do
    Layout.drawStrip(art.strip, art.x, art.y)
    if self.showSeams then Layout.drawSeams(art.strip, art.x, art.y) end
  end
  g.setColor(1, 1, 1)
  self.vfx:draw("ground")
  local lx, ly = self.lift:getPosition()
  g.setColor(0.90, 0.60, 0.27)
  drawBox("fill", lx, ly, objects.lift.width, objects.lift.height)
  for _, plate in ipairs(self.instances.plate) do
    g.setColor(0.52, self.pressedPlates[plate.id] and 0.95 or 0.65, 0.48)
    drawBox("fill", plate.x, plate.y + 3, plate.width, 6)
  end
  for _, gate in ipairs(self.instances.gate) do
    if self.gates[gate.id]:isActive() then
      g.setColor(0.76, 0.48, 0.24)
      drawBox("fill", gate.x, gate.y, gate.width, gate.height)
    end
  end
  g.setColor(0.52, 0.94, 0.86)
  drawBox("line", objects.goal.x, objects.goal.y, objects.goal.width, objects.goal.height)
  g.setColor(1, 1, 1)
  self.animations.portal:draw(objects.gate.x, objects.gate.y + objects.gate.height / 2)
  self.animations.spring:draw(objects.trampoline.x, objects.trampoline.y + 4)
  self.animations.goal:draw(objects.goal.x, objects.goal.y + objects.goal.height / 2)
  self.animations.beetle:draw(442, 321)
  local cx, cy = self.crate:getPosition()
  Layout.drawFit(self.crateArt, cx - objects.crate.width / 2, cy - objects.crate.height / 2,
    objects.crate.width, objects.crate.height)
  local px, py = self.player:getPosition()
  self.animations.player:draw(px, py + HALF_HEIGHT, 0.35, self.facing)
  self.vfx:draw("foreground")

  if self.showColliders then self:drawColliders(px, py) end
  if self.opts.hud ~= false then
    g.setColor(1, 1, 1)
    g.print(self.won and "Meta alcanzada · Enter: Ruinas del Dosel · R: reiniciar"
      or "Estación de salto · A/D mover · ↑ / Espacio saltar · R reiniciar", 20, 20)
  end
  g.pop()
  self.frames = self.frames + 1
  if self.opts.screenshot and self.frames == (self.opts.frames or 6) then
    Screenshot.capture(self.opts.screenshot, function(ok) love.event.quit(ok and 0 or 1) end)
  end
end

function App:mousepressed(x, y, button)
  if self.editor then self.editor:mousepressed(x, y, button) end
end

function App:wheelmoved(dx, dy)
  if self.editor then self.editor:wheelmoved(dx, dy) end
end

function App:release()
  self.vfx:release()
  self.physics:destroy()
end

function App:drawColliders(x, y)
  local g = love.graphics
  for _, body in ipairs(self.physics.world:getBodies()) do
    if body:isActive() then
      for _, fixture in ipairs(body:getFixtures()) do
        g.setColor(0.35, 1, fixture:isSensor() and 0.95 or 0.55, 0.8)
        g.polygon("line", body:getWorldPoints(fixture:getShape():getPoints()))
      end
    end
  end
  g.setColor(1, 0.66, 0.26, 0.95)
  for _, contour in ipairs(self.crateContours) do
    g.polygon("line", self.crate:getWorldPoints(unpack(contour)))
  end
  local foot = y + HALF_HEIGHT
  local probe = self.controller.config.probeLength
  g.setColor(1, 0.75, 0.30)
  for _, offset in ipairs(self.controller.probeOffsets) do
    g.line(x + offset, foot - probe, x + offset, foot + probe)
  end
  g.circle("line", x, foot, 3)
  local animation = self.animations.player
  g.print(animation.state .. " " .. animation.frameIndex, x + HALF_WIDTH + 4, y)
end

return App




