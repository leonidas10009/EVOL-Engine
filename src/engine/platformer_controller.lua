local Controller = {}
Controller.__index = Controller

local DEFAULTS = {
  speed = 245, jumpSpeed = 495, maxFallSpeed = 760,
  acceleration = 2400, braking = 3200,
  coyoteTime = 0.095, jumpBuffer = 0.12, jumpCutFactor = 0.45,
  probeLength = 4, minimumGroundNormal = 0.5,
}

local function number(value, lower, upper, key)
  assert(type(value) == "number" and value >= lower and value <= upper, "Invalid controller " .. key)
  return value
end

local function approach(value, target, amount)
  return value + math.max(-amount, math.min(amount, target - value))
end

function Controller.new(physics, body, options)
  local o = options or {}
  assert(body:getWorld() == physics.world and body:getType() == "dynamic",
    "Platformer controller requires a dynamic body in its physics world")
  local config = {}
  for key, default in pairs(DEFAULTS) do
    config[key] = number(o[key] or default, 0, 100000, key)
  end
  number(config.jumpCutFactor, 0, 1, "jumpCutFactor")
  number(config.minimumGroundNormal, 0, 1, "minimumGroundNormal")
  number(config.probeLength, 0.01, 1000, "probeLength")
  local halfWidth = number(o.halfWidth, 0.01, 10000, "halfWidth")
  local halfHeight = number(o.halfHeight, 0.01, 10000, "halfHeight")
  local inset = number(o.probeInset or math.min(2, halfWidth * 0.5), 0, halfWidth, "probeInset")
  assert(o.onLand == nil or type(o.onLand) == "function", "Invalid controller onLand")
  local self = setmetatable({
    physics = physics, body = body, config = config, halfHeight = halfHeight,
    probeOffsets = { 0, inset - halfWidth, halfWidth - inset }, onLand = o.onLand,
  }, Controller)
  self:reset()
  return self
end

function Controller:reset()
  self.grounded, self.support = false, nil
  self.coyote, self.buffer, self.fallSpeed = 0, 0, 0
  self.jumpCut, self.jumping, self.jumpRequested = false, false, false
end

function Controller:pressJump()
  self.buffer = self.config.jumpBuffer
  self.jumpRequested, self.jumpCut = true, false
end

function Controller:releaseJump()
  self.jumpCut = true
end

function Controller:launch(speed)
  number(speed, 0.01, 100000, "launch speed")
  local vx = self.body:getLinearVelocity()
  self:reset()
  self.body:setLinearVelocity(vx, -speed)
end

function Controller:probeGround()
  local x, y = self.body:getPosition()
  local foot = y + self.halfHeight
  local c = self.config
  for _, offset in ipairs(self.probeOffsets) do
    local hit = self.physics:raycast(x + offset, foot - c.probeLength, x + offset, foot + c.probeLength,
      false, self.body)
    if hit and hit.ny < -c.minimumGroundNormal then return hit.fixture:getBody() end
  end
end

-- Call before each fixed physics step, before applying the platform's planned velocity.
function Controller:step(dt, axis, motion)
  local c = self.config
  local vx, vy = self.body:getLinearVelocity()
  local support = self:probeGround()
  local supportX, supportY = 0, 0
  if support then supportX, supportY = support:getLinearVelocity() end
  local grounded = support ~= nil and vy >= supportY - 1
  if grounded then
    if not self.grounded and self.fallSpeed > 0 and self.onLand then
      local x, y = self.body:getPosition()
      self.onLand(self.fallSpeed, x, y + self.halfHeight, support)
    end
    self.fallSpeed, self.jumping = 0, false
  else
    self.fallSpeed = math.max(self.fallSpeed, vy)
  end
  self.grounded, self.support = grounded, grounded and support or nil
  self.coyote = grounded and c.coyoteTime or math.max(0, self.coyote - dt)
  local jump = (self.jumpRequested or self.buffer > 0) and (grounded or self.coyote > 0)
  local planned = grounded and motion and motion.body == support and motion or nil
  local groundX = grounded and (planned and planned.vx or supportX) or 0
  local move = math.max(-1, math.min(1, axis or 0))
  vx = approach(vx, move * c.speed + groundX, (move == 0 and c.braking or c.acceleration) * dt)
  if jump then
    vy = -c.jumpSpeed
    self.grounded, self.support, self.coyote, self.buffer, self.jumping = false, nil, 0, 0, true
  elseif planned then
    vy = planned.vy
  end
  if self.jumpCut and self.jumping then
    vy = math.max(vy, -c.jumpSpeed * c.jumpCutFactor)
  end
  if self.jumpCut and (self.jumping or self.buffer <= 0) then self.jumpCut = false end
  self.jumpRequested = false
  self.buffer = math.max(0, self.buffer - dt)
  self.body:setLinearVelocity(vx, math.min(vy, c.maxFallSpeed))
end

return Controller
