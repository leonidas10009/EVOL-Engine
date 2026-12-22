local Physics = require("src.engine.physics")
local Lab = {}
Lab.__index = Lab

local WIDTH, HEIGHT = 960, 540
local PLATFORM_Y = 485

function Lab.new(options)
  local o = options or {}
  if o.size then love.window.setMode(o.size[1], o.size[2], { resizable = true }) end
  if o.vsync ~= nil then love.window.setVSync(o.vsync) end
  love.window.setTitle("EVOL Engine — Laboratorio de física")
  local self = setmetatable({}, Lab)
  self:resize(love.graphics.getDimensions())
  self:reset()
  return self
end

function Lab:resize(w, h)
  self.scale = math.min(w / WIDTH, h / HEIGHT)
  self.offsetX = (w - WIDTH * self.scale) / 2
  self.offsetY = (h - HEIGHT * self.scale) / 2
end

function Lab:reset()
  if self.physics then self.physics:destroy() end
  local physics = Physics.new({ gravityY = 650 })
  self.physics = physics
  self.sensorEntries = 0
  self.paused = false

  local ground = physics:addBody({ x = WIDTH / 2, y = PLATFORM_Y })
  physics:addCollider(ground, "box", { width = WIDTH - 100, height = 24 })
  local sensor = physics:addBody({ x = 225, y = 365 })
  physics:addCollider(sensor, "box", { width = 105, height = 95, sensor = true })
  local left = physics:addBody({ x = 62, y = 403 })
  physics:addCollider(left, "edge", { points = { 0, 0, 85, 52 } })

  local anchor = physics:addBody({ x = 525, y = 192 })
  local pendulum = physics:addBody({ type = "dynamic", x = 604, y = 239, angle = -1 })
  physics:addCollider(pendulum, "box", { width = 24, height = 183 })
  physics:addJoint("hinge", anchor, pendulum, { x = 525, y = 192 })

  local springAnchor = physics:addBody({ x = 391, y = 204 })
  self.springWeight = physics:addBody({ type = "dynamic", x = 391, y = 294 })
  physics:addCollider(self.springWeight, "circle", { radius = 16 })
  self.spring = physics:addJoint("spring", springAnchor, self.springWeight, {
    ax = 391, ay = 204, bx = 391, by = 294, frequency = 2, dampingRatio = 0.22,
  })

  local slider = physics:addBody({ type = "dynamic", x = 765, y = 265 })
  physics:addCollider(slider, "polygon", { points = { -45, 28, 0, -26, 45, 28 } })
  local rail = physics:addJoint("slider", ground, slider, {
    x = 765, y = 265, axisX = 0, axisY = 1,
  })
  rail:setLimits(-60, 110)
  rail:setLimitsEnabled(true)
  rail:setMaxMotorForce(1100)
  rail:setMotorSpeed(-100)
  rail:setMotorEnabled(true)
  self.rail = rail
  self:spawn()
end

function Lab:spawn()
  local physics = self.physics
  local ball = physics:addBody({ x = 225, y = 160, type = "dynamic", bullet = true })
  physics:addCollider(ball, "circle", { radius = 23, restitution = 0.55 })
  local box = physics:addBody({ x = 345, y = 160, type = "dynamic", angle = 0.2 })
  physics:addCollider(box, "box", { width = 50, height = 50, friction = 0.55 })
end

function Lab:update(dt)
  if not self.paused then self.physics:update(dt) end
  for _, event in ipairs(self.physics:drainEvents()) do
    if event.sensor and event.kind == "begin" then self.sensorEntries = self.sensorEntries + 1 end
  end
end

local function drawOutline(body, shape)
  local g, kind = love.graphics, shape:getType()
  if kind == "circle" then
    local x, y = body:getWorldPoint(shape:getPoint())
    local radius = shape:getRadius()
    g.circle("line", x, y, radius)
    g.line(x, y, x + math.cos(body:getAngle()) * radius, y + math.sin(body:getAngle()) * radius)
  elseif kind == "polygon" then
    g.polygon("line", body:getWorldPoints(shape:getPoints()))
  else
    g.line(body:getWorldPoints(shape:getPoints()))
  end
end

function Lab:draw()
  local g = love.graphics
  g.clear(0.035, 0.055, 0.08)
  g.push("all")
  g.translate(self.offsetX, self.offsetY)
  g.scale(self.scale)
  g.setColor(0.88, 0.94, 1)
  g.print("Física 2D | Lumen", 50, 25, 0, 2, 2)
  g.print("Espacio: soltar   B: tirar del muelle   M: invertir motor   P: pausa   R: reiniciar   Esc: salir", 50, 68)
  g.print("Sensor: " .. self.sensorEntries .. " entradas" .. (self.paused and " | En pausa" or ""), 50, 96)
  g.print("Sensor", 194, 425)
  g.print("Bisagra", 501, 150)
  g.print("Muelle (B)", 355, 150)
  g.print("Guía motorizada", 720, 150)

  g.setLineWidth(2)
  for _, body in ipairs(self.physics.world:getBodies()) do
    for _, fixture in ipairs(body:getFixtures()) do
      if fixture:isSensor() then
        g.setColor(0.97, 0.66, 0.24)
      elseif body:getType() == "static" then
        g.setColor(0.57, 0.65, 0.77)
      else
        g.setColor(0.31, 0.91, 0.81)
      end
      drawOutline(body, fixture:getShape())
    end
  end

  for _, joint in ipairs(self.physics.world:getJoints()) do
    local ax, ay, bx, by = joint:getAnchors()
    g.setColor(0.87, 0.58, 1)
    if joint == self.spring then
      local points = { ax, ay }
      for i = 1, 11 do
        points[#points + 1] = ax + (bx - ax) * i / 12 + (i % 2 == 0 and 5 or -5)
        points[#points + 1] = ay + (by - ay) * i / 12
      end
      points[#points + 1] = bx
      points[#points + 1] = by
      g.line(points)
    else
      g.line(ax, ay, bx, by)
    end
    g.circle("fill", ax, ay, 4)
    g.circle("fill", bx, by, 4)
  end
  g.pop()
end

function Lab:keypressed(key)
  if key == "escape" then
    love.event.quit()
  elseif key == "r" then
    self:reset()
  elseif key == "space" then
    self:spawn()
  elseif key == "p" then
    self.paused = not self.paused
  elseif key == "m" then
    self.rail:setMotorSpeed(-self.rail:getMotorSpeed())
  elseif key == "b" then
    local vx = self.springWeight:getLinearVelocity()
    self.springWeight:setLinearVelocity(vx, 310)
  end
end

return Lab
