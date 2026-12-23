-- EVOL Engine — Animator 2D por Máquina de Estados y Blend Trees Direccionales
-- Soporta:
--   * Clips por estado con duración por fotograma, bucle (loop), pivotes y eventos de fotograma
--   * Parámetros persistentes: SetFloat, SetInt, SetBool, SetTrigger, ResetTrigger
--   * Transiciones por función `when(params, anim)` o condiciones declarativas `conditions`
--   * Any State (`from = "*"`), `onFinish` y `exitTime` (0..1)
--   * Blend Trees 2D direccionales (`blendTrees`) para locomoción 4/8 direcciones sin if/else manuales
--   * Multiplicador de velocidad (`speed`) y `getNormalizedTime()`

local evol = require("src.engine.evol")
local Animator = {}
Animator.__index = Animator

local EVENT_LIMIT = 128

local function resolveClipName(self, stateName)
  local bt = self.definition.blendTrees and self.definition.blendTrees[stateName]
  if not bt then return stateName end
  local px = self.params[bt.paramX or "moveX"] or 0
  local py = self.params[bt.paramY or "moveY"] or 0
  local bestClip = bt.children[1].clip
  local bestD2 = math.huge
  for _, ch in ipairs(bt.children) do
    local dx = px - (ch.x or 0)
    local dy = py - (ch.y or 0)
    local d2 = dx * dx + dy * dy
    if d2 < bestD2 then
      bestD2 = d2
      bestClip = ch.clip
    end
  end
  return bestClip
end

function Animator.new(definition)
  local hasState = function(name)
    return (definition.clips and definition.clips[name] ~= nil)
        or (definition.blendTrees and definition.blendTrees[name] ~= nil)
  end
  assert(hasState(definition.initial), "Unknown initial animation state")
  local durations, hasMarkers = {}, {}
  for name, clip in pairs(definition.clips or {}) do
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
  for btName, bt in pairs(definition.blendTrees or {}) do
    assert(bt.children and #bt.children > 0, "Empty blendTree: " .. btName)
    for _, ch in ipairs(bt.children) do
      assert(definition.clips[ch.clip], "Unknown blendTree clip: " .. tostring(ch.clip))
    end
  end
  for _, rule in ipairs(definition.transitions or {}) do
    assert((rule.from == "*" or hasState(rule.from)) and hasState(rule.to)
      and (type(rule.when) == "function" or type(rule.conditions) == "table"),
      "Invalid animation transition")
  end
  local self = setmetatable({
    definition = definition,
    durations = durations,
    hasMarkers = hasMarkers,
    params = {},
    triggers = {},
    speed = definition.speed or 1.0,
    activeClip = nil,
    stateElapsed = 0,
  }, Animator)
  self:reset()
  return self
end

-- === Parámetros estilo Animator Controller ===

function Animator:SetFloat(name, value)
  self.params[name] = tonumber(value) or 0
end

function Animator:SetInt(name, value)
  self.params[name] = math.floor(tonumber(value) or 0)
end

function Animator:SetBool(name, value)
  self.params[name] = value == true
end

function Animator:SetTrigger(name)
  self.triggers[name] = true
end

function Animator:ResetTrigger(name)
  self.triggers[name] = nil
end

function Animator:GetFloat(name) return tonumber(self.params[name]) or 0 end
function Animator:GetInt(name)   return math.floor(tonumber(self.params[name]) or 0) end
function Animator:GetBool(name)  return self.params[name] == true end

function Animator:getNormalizedTime()
  local clipName = self.activeClip or self.state
  local dur = self.durations[clipName] or 1
  return math.min(1, math.max(0, self.stateElapsed / dur))
end

function Animator:enterFrame(index)
  self.frameIndex, self.elapsed = index, 0
  local marker = self:getFrame().event
  if marker and #self.events < EVENT_LIMIT then
    self.events[#self.events + 1] = { name = marker, state = self.state, frame = index }
  end
end

function Animator:setState(name, restart, firstFrame)
  local isBT = self.definition.blendTrees and self.definition.blendTrees[name] ~= nil
  local clipName = isBT and resolveClipName(self, name) or name
  local clip = self.definition.clips[clipName]
  assert(clip, "Unknown animation state: " .. tostring(name))
  if name == self.state and not restart then return false end
  assert(clip[firstFrame or 1], "Unknown animation frame")
  self.state = name
  self.activeClip = clipName
  self.finished = false
  self.stateElapsed = 0
  self:enterFrame(firstFrame or 1)
  return true
end

function Animator:reset()
  self.events = {}
  self.triggers = {}
  self:setState(self.definition.initial, true)
end

function Animator:getFrame()
  local clipName = self.activeClip or self.state
  local clip = self.definition.clips[clipName]
  local idx = math.min(self.frameIndex, #clip)
  return clip[idx]
end

function Animator:drainEvents()
  local events = self.events
  self.events = {}
  return events
end

local function evalCondition(self, cond, inputs)
  local op = cond.op or "=="
  if op == "trigger" then
    return self.triggers[cond.param] == true
  end
  local val = inputs[cond.param]
  if val == nil then val = self.params[cond.param] end
  if op == "true" then return val == true
  elseif op == "false" then return not val
  elseif op == "==" then return val == cond.value
  elseif op == "~=" or op == "!=" then return val ~= cond.value
  elseif op == ">"  then return (val or 0) > cond.value
  elseif op == ">=" then return (val or 0) >= cond.value
  elseif op == "<"  then return (val or 0) < cond.value
  elseif op == "<=" then return (val or 0) <= cond.value
  end
  return false
end

local function ruleMatches(self, rule, inputs)
  if rule.exitTime and self:getNormalizedTime() < rule.exitTime then
    return false
  end
  if rule.when and not rule.when(inputs, self) then
    return false
  end
  if rule.conditions then
    for _, cond in ipairs(rule.conditions) do
      if not evalCondition(self, cond, inputs) then
        return false
      end
    end
  end
  return true
end

local function consumeRuleTriggers(self, rule)
  if not rule.conditions then return end
  for _, cond in ipairs(rule.conditions) do
    if cond.op == "trigger" then
      self.triggers[cond.param] = nil
    end
  end
end

function Animator:transition(parameters, completing)
  local inputs = parameters or self.params
  for _, rule in ipairs(self.definition.transitions or {}) do
    if rule.to ~= self.state and (rule.from == "*" or rule.from == self.state)
      and (not completing or rule.onFinish) and ruleMatches(self, rule, inputs) then
      consumeRuleTriggers(self, rule)
      self:setState(rule.to)
      return true
    end
  end
end

function Animator:update(dt, parameters)
  assert(type(dt) == "number" and dt >= 0 and dt < math.huge, "Invalid animation delta")
  local inputs = parameters or self.params
  -- Mezcla opcional de parámetros pasados en caliente
  if parameters then
    for k, v in pairs(parameters) do
      if self.params[k] == nil then self.params[k] = v end
    end
  end

  -- Actualizar selección de Blend Tree 2D sin reiniciar fase si el estado actual es un Blend Tree
  if self.definition.blendTrees and self.definition.blendTrees[self.state] then
    local desired = resolveClipName(self, self.state)
    if desired ~= self.activeClip then
      self.activeClip = desired
      local clip = self.definition.clips[desired]
      if self.frameIndex > #clip then self.frameIndex = 1 end
    end
  end

  self:transition(inputs)
  local scaledDt = dt * math.max(0, self.speed or 1)
  while scaledDt > 0 and not self.finished do
    local clipName = self.activeClip or self.state
    local clip = self.definition.clips[clipName]
    local remaining = clip[self.frameIndex].duration - self.elapsed
    if scaledDt < remaining then
      self.elapsed = self.elapsed + scaledDt
      self.stateElapsed = self.stateElapsed + scaledDt
      return
    end
    scaledDt = scaledDt - remaining
    self.stateElapsed = self.stateElapsed + remaining
    if self.frameIndex < #clip then
      self:enterFrame(self.frameIndex + 1)
    elseif clip.loop then
      self.stateElapsed = 0
      self:enterFrame(1)
      if #self.events == EVENT_LIMIT or not self.hasMarkers[clipName] then
        scaledDt = scaledDt % self.durations[clipName]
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
