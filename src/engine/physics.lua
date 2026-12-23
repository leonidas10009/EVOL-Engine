local evol = require("src.engine.evol")
local Physics = {}
Physics.__index = Physics

local function applyFixtureOptions(fixture, o)
  fixture:setFriction(o.friction or 0.3)
  fixture:setRestitution(o.restitution or 0)
  fixture:setSensor(o.sensor == true)
  fixture:setFilterData(o.categoryBits or 1, o.maskBits or 65535, o.groupIndex or 0)
  fixture:setUserData(o.data)
end

-- Capsule (stadium / pill): evol.physics has no capsule shape and its polygon
-- helper caps at 8 vertices, so we build a compound collider — a rectangle core
-- capped by two equal circles — attached as sibling fixtures sharing options.
local function addCapsuleColliders(body, o)
  local radius = assert(o.radius or o.r, "capsule needs a radius")
  assert(radius > 0 and radius < math.huge, "capsule radius must be positive and finite")
  local length = o.length or o.span or 0
  local angle = o.angle or 0
  local half = length / 2
  local ca, sa = math.cos(angle), math.sin(angle)
  local density = o.density or 1
  local fixtures = {}
  if length > 0 then
    -- Middle rectangle core: thickness 2*radius, span length between caps.
    table.insert(fixtures, evol.physics.newFixture(
      body, evol.physics.newRectangleShape(0, 0, length, radius * 2, angle), density))
  end
  -- Circle caps at the rotated endpoints (degenerate length -> single circle).
  table.insert(fixtures, evol.physics.newFixture(body, evol.physics.newCircleShape(-half * ca, -half * sa, radius), density))
  table.insert(fixtures, evol.physics.newFixture(body, evol.physics.newCircleShape(half * ca, half * sa, radius), density))
  local ok, err = pcall(function()
    for i = 1, #fixtures do applyFixtureOptions(fixtures[i], o) end
  end)
  if not ok then
    for i = 1, #fixtures do fixtures[i]:destroy() end
    error(err, 2)
  end
  return fixtures[1] -- the core fixture carries userData/filter for queries
end

local shapes = {
  box = function(o)
    return evol.physics.newRectangleShape(o.x or 0, o.y or 0, o.width, o.height, o.angle or 0)
  end,
  circle = function(o)
    return evol.physics.newCircleShape(o.x or 0, o.y or 0, o.radius)
  end,
  polygon = function(o) return evol.physics.newPolygonShape(unpack(o.points)) end,
  edge = function(o) return evol.physics.newEdgeShape(unpack(o.points)) end,
  chain = function(o) return evol.physics.newChainShape(o.loop == true, unpack(o.points)) end,
}

local joints = {
  hinge = function(a, b, o, collide)
    return evol.physics.newRevoluteJoint(a, b, o.x, o.y, collide)
  end,
  distance = function(a, b, o, collide)
    return evol.physics.newDistanceJoint(a, b, o.ax, o.ay, o.bx, o.by, collide)
  end,
  spring = function(a, b, o, collide)
    local frequency, damping = o.frequency or 3, o.dampingRatio or 0.4
    assert(frequency > 0 and frequency < math.huge, "Spring frequency must be positive and finite")
    assert(damping >= 0 and damping <= 1, "Spring damping ratio must be between zero and one")
    assert(o.length == nil or (o.length > 0 and o.length < math.huge), "Invalid spring length")
    local joint = evol.physics.newDistanceJoint(a, b, o.ax, o.ay, o.bx, o.by, collide)
    joint:setFrequency(frequency)
    joint:setDampingRatio(damping)
    if o.length then joint:setLength(o.length) end
    return joint
  end,
  slider = function(a, b, o, collide)
    return evol.physics.newPrismaticJoint(a, b, o.x, o.y, o.axisX, o.axisY, collide)
  end,
  weld = function(a, b, o, collide)
    return evol.physics.newWeldJoint(a, b, o.x, o.y, collide)
  end,
  rope = function(a, b, o, collide)
    return evol.physics.newRopeJoint(a, b, o.ax, o.ay, o.bx, o.by, o.maxLength, collide)
  end,
}

function Physics.new(options)
  local o = options or {}
  local step, maxSteps = o.step or 1 / 120, o.maxSteps or 8
  assert(step > 0 and step < math.huge, "Physics step must be positive and finite")
  assert(maxSteps >= 1 and maxSteps < math.huge and maxSteps % 1 == 0, "Invalid physics step limit")

  local self = setmetatable({
    world = evol.physics.newWorld(o.gravityX or 0, o.gravityY or 0, o.sleep ~= false),
    step = step,
    maxSteps = maxSteps,
    accumulator = 0,
    events = {},
  }, Physics)
  local function record(kind)
    return function(a, b)
      local dataA, dataB = a:getUserData(), b:getUserData()
      self.events[#self.events + 1] = {
        kind = kind, a = dataA, b = dataB, sensor = a:isSensor() or b:isSensor(),
      }
    end
  end
  self.world:setCallbacks(record("begin"), record("end"))
  return self
end

function Physics:addBody(options)
  local o = options or {}
  local body = evol.physics.newBody(self.world, o.x or 0, o.y or 0, o.type or "static")
  local ok, err = pcall(function()
    body:setAngle(o.angle or 0)
    body:setFixedRotation(o.fixedRotation == true)
    body:setBullet(o.bullet == true)
    body:setGravityScale(o.gravityScale or 1)
    body:setLinearDamping(o.linearDamping or 0)
    body:setAngularDamping(o.angularDamping or 0)
  end)
  if not ok then
    body:destroy()
    error(err, 2)
  end
  return body
end

function Physics:addCollider(body, kind, options)
  assert(body:getWorld() == self.world, "Body belongs to another physics world")
  local o = options or {}
  if kind == "capsule" then return addCapsuleColliders(body, o) end
  local makeShape = assert(shapes[kind], "Unknown collider: " .. tostring(kind))
  local fixture = evol.physics.newFixture(body, makeShape(o), o.density or 1)
  local ok, err = pcall(function()
    applyFixtureOptions(fixture, o)
  end)
  if not ok then
    fixture:destroy()
    error(err, 2)
  end
  return fixture
end

function Physics:addJoint(kind, a, b, options)
  assert(a ~= b and a:getWorld() == self.world and b:getWorld() == self.world,
    "A joint needs two distinct bodies from this world")
  local makeJoint = assert(joints[kind], "Unknown joint: " .. tostring(kind))
  local o = options or {}
  if kind == "slider" then
    assert(o.axisX ~= 0 or o.axisY ~= 0, "A slider needs a nonzero axis")
  end
  return makeJoint(a, b, o, o.collideConnected == true)
end

-- Returns events after Box2D unlocks the world.
function Physics:drainEvents()
  local events = self.events
  self.events = {}
  return events
end

function Physics:update(dt, beforeStep)
  assert(dt >= 0 and dt < math.huge, "Physics dt must be finite and nonnegative")
  self.accumulator = math.min(self.accumulator + dt, self.step * self.maxSteps)
  local count = 0
  while count < self.maxSteps and self.accumulator + self.step * 1e-8 >= self.step do
    if beforeStep then beforeStep(self.step) end
    self.world:update(self.step)
    self.accumulator = math.max(0, self.accumulator - self.step)
    count = count + 1
  end
  return count
end

function Physics:raycast(x1, y1, x2, y2, includeSensors, ignoredBody)
  if x1 == x2 and y1 == y2 then return nil end
  local hit
  self.world:rayCast(x1, y1, x2, y2, function(fixture, x, y, nx, ny, fraction)
    if (fixture:isSensor() and not includeSensors) or (ignoredBody and fixture:getBody() == ignoredBody) then return -1 end
    hit = { fixture = fixture, data = fixture:getUserData(), x = x, y = y,
      nx = nx, ny = ny, fraction = fraction }
    return fraction
  end)
  return hit
end

-- A broad-phase query. Fixtures are checked by bounds.
function Physics:queryBounds(left, top, right, bottom)
  local fixtures = {}
  self.world:queryBoundingBox(left, top, right, bottom, function(fixture)
    fixtures[#fixtures + 1] = fixture
    return true
  end)
  return fixtures
end

function Physics:destroy()
  if not self.world:isDestroyed() then self.world:destroy() end
  self.events = {}
end

return Physics
