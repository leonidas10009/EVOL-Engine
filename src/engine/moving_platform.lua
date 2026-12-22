local MovingPlatform = {}
MovingPlatform.__index = MovingPlatform

local function finite(value)
  return type(value) == "number" and math.abs(value) < math.huge
end

function MovingPlatform.new(body, startX, startY, endX, endY, speed)
  assert(body:getType() == "kinematic", "Moving platform needs a kinematic body")
  assert(finite(startX) and finite(startY) and finite(endX) and finite(endY), "Invalid moving platform endpoints")
  assert(finite(speed) and speed > 0, "Invalid moving platform speed")
  body:setPosition(startX, startY)
  body:setLinearVelocity(0, 0)
  return setmetatable({
    body = body, endpoints = { { startX, startY }, { endX, endY } },
    target = 2, speed = speed, motion = { body = body, vx = 0, vy = 0 },
  }, MovingPlatform)
end

function MovingPlatform:plan(dt)
  assert(finite(dt) and dt > 0, "Moving platform plan requires a positive step")
  local x, y = self.body:getPosition()
  local target = self.endpoints[self.target]
  local dx, dy = target[1] - x, target[2] - y
  local distance = math.sqrt(dx * dx + dy * dy)
  if distance <= 0.01 then
    self.target = 3 - self.target
    target = self.endpoints[self.target]
    dx, dy = target[1] - x, target[2] - y
    distance = math.sqrt(dx * dx + dy * dy)
  end
  local scale = distance > 0 and math.min(self.speed / distance, 1 / dt) or 0
  self.motion.vx, self.motion.vy = dx * scale, dy * scale
  return self.motion
end

function MovingPlatform:apply()
  self.body:setLinearVelocity(self.motion.vx, self.motion.vy)
end

return MovingPlatform
