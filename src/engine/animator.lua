local evol = require("src.engine.evol")
local Animator = {}
Animator.__index = Animator

local EVENT_LIMIT = 128

function Animator.new(definition)
  assert(definition.clips[definition.initial], "Unknown initial animation state")
  local durations, hasMarkers = {}, {}
  for name, clip in pairs(definition.clips) do
    assert(#clip > 0, "Empty animation: " .. name)
    local duration = 0
    for _, frame in ipairs(clip) do
      assert(type(frame.duration) == "number" and frame.duration > 0 and frame.duration < math.huge,
        "Invalid animation frame duration: " .. name)
      duration = duration + frame.duration
      if frame.event then hasMarkers[name] = true end
    end
    assert(duration < math.huge, "Invalid animation duration: " .. name)
    durations[name] = duration
  end
  for _, rule in ipairs(definition.transitions or {}) do
    assert((rule.from == "*" or definition.clips[rule.from]) and definition.clips[rule.to]
      and type(rule.when) == "function", "Invalid animation transition")
  end
  local self = setmetatable({ definition = definition, durations = durations, hasMarkers = hasMarkers }, Animator)
  self:reset()
  return self
end

function Animator:enterFrame(index)
  self.frameIndex, self.elapsed = index, 0
  local marker = self:getFrame().event
  if marker and #self.events < EVENT_LIMIT then
    self.events[#self.events + 1] = { name = marker, state = self.state, frame = index }
  end
end

function Animator:setState(name, restart, firstFrame)
  local clip = self.definition.clips[name]
  assert(clip, "Unknown animation state: " .. tostring(name))
  if name == self.state and not restart then return false end
  assert(clip[firstFrame or 1], "Unknown animation frame")
  self.state, self.finished = name, false
  self:enterFrame(firstFrame or 1)
  return true
end

function Animator:reset()
  self.events = {}
  self:setState(self.definition.initial, true)
end

function Animator:getFrame()
  return self.definition.clips[self.state][self.frameIndex]
end

function Animator:drainEvents()
  local events = self.events
  self.events = {}
  return events
end

function Animator:transition(parameters, completing)
  for _, rule in ipairs(self.definition.transitions or {}) do
    if rule.to ~= self.state and (rule.from == "*" or rule.from == self.state)
      and (not completing or rule.onFinish) and rule.when(parameters, self) then
      self:setState(rule.to)
      return true
    end
  end
end

function Animator:update(dt, parameters)
  assert(type(dt) == "number" and dt >= 0 and dt < math.huge, "Invalid animation delta")
  local inputs = parameters or {}
  self:transition(inputs)
  while dt > 0 and not self.finished do
    local clip = self.definition.clips[self.state]
    local remaining = clip[self.frameIndex].duration - self.elapsed
    if dt < remaining then
      self.elapsed = self.elapsed + dt
      return
    end
    dt = dt - remaining
    if self.frameIndex < #clip then
      self:enterFrame(self.frameIndex + 1)
    elseif clip.loop then
      self:enterFrame(1)
      if #self.events == EVENT_LIMIT or not self.hasMarkers[self.state] then
        dt = dt % self.durations[self.state]
      end
    else
      self.finished = true
      self:transition(inputs, true)
      return
    end
  end
end

function Animator:draw(x, y, scale, facing)
  local frame = self:getFrame()
  local asset = frame.asset
  local bounds = asset.bounds
  local pivotX = frame.pivotX and frame.pivotX - bounds.x or bounds.w / 2
  local pivotY = frame.pivotY and frame.pivotY - bounds.y or bounds.h
  scale = (scale or 1) * (frame.scale or 1)
  evol.graphics.draw(asset.image, bounds.quad, x, y, 0, scale * (facing or 1), scale, pivotX, pivotY)
end

return Animator
