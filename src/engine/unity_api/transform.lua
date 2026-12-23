-- EVOL Engine Unity-like API: Transform
-- Posición, rotación (radianes / eulerAngles en grados), escala y jerarquía padre-hijo en 2D.

local Mathf = require("src.engine.unity_api.mathf")
local Vector2 = require("src.engine.unity_api.vector2")

local Transform = {}
local TransformMT = {}

local Methods = {}

function Transform.new(gameObject, x, y, rotation)
  local data = {
    gameObject = gameObject,
    localPosition = Vector2.new(x or 0, y or 0),
    localRotation = rotation or 0,
    localScale = Vector2.new(1, 1),
    parent = nil,
    children = {},
  }
  return setmetatable(data, TransformMT)
end

local function computeWorldPosition(self)
  if not self.parent then
    return self.localPosition:Clone()
  end
  local pPos = computeWorldPosition(self.parent)
  local pRot = self.parent.rotation
  local pScale = self.parent.localScale
  local sx = self.localPosition.x * pScale.x
  local sy = self.localPosition.y * pScale.y
  local c, s = math.cos(pRot), math.sin(pRot)
  return Vector2.new(
    pPos.x + sx * c - sy * s,
    pPos.y + sx * s + sy * c
  )
end

local function computeWorldRotation(self)
  if not self.parent then
    return self.localRotation
  end
  return computeWorldRotation(self.parent) + self.localRotation
end

function TransformMT:__index(key)
  if key == "position" then
    return computeWorldPosition(self)
  elseif key == "rotation" then
    return computeWorldRotation(self)
  elseif key == "eulerAngles" then
    return computeWorldRotation(self) * Mathf.Rad2Deg
  elseif key == "right" then
    local r = computeWorldRotation(self)
    return Vector2.new(math.cos(r), math.sin(r))
  elseif key == "up" then
    local r = computeWorldRotation(self) - math.pi * 0.5
    return Vector2.new(math.cos(r), math.sin(r))
  end
  return Methods[key]
end

function TransformMT:__newindex(key, value)
  if key == "position" then
    local vx = value.x or 0
    local vy = value.y or 0
    if not self.parent then
      self.localPosition = Vector2.new(vx, vy)
    else
      local pPos = computeWorldPosition(self.parent)
      local pRot = -computeWorldRotation(self.parent)
      local dx, dy = vx - pPos.x, vy - pPos.y
      local c, s = math.cos(pRot), math.sin(pRot)
      local lx = dx * c - dy * s
      local ly = dx * s + dy * c
      local psx = (self.parent.localScale.x ~= 0) and self.parent.localScale.x or 1
      local psy = (self.parent.localScale.y ~= 0) and self.parent.localScale.y or 1
      self.localPosition = Vector2.new(lx / psx, ly / psy)
    end
  elseif key == "rotation" then
    if not self.parent then
      self.localRotation = value or 0
    else
      self.localRotation = (value or 0) - computeWorldRotation(self.parent)
    end
  elseif key == "eulerAngles" then
    self.rotation = (value or 0) * Mathf.Deg2Rad
  else
    rawset(self, key, value)
  end
end

function Methods:Translate(deltaOrX, y)
  local dx, dy
  if type(deltaOrX) == "table" then
    dx, dy = deltaOrX.x or 0, deltaOrX.y or 0
  else
    dx, dy = deltaOrX or 0, y or 0
  end
  self.localPosition.x = self.localPosition.x + dx
  self.localPosition.y = self.localPosition.y + dy
end

function Methods:Rotate(degrees)
  self.localRotation = self.localRotation + (degrees or 0) * Mathf.Deg2Rad
end

function Methods:LookAt2D(targetPos)
  local pos = self.position
  local dx = (targetPos.x or 0) - pos.x
  local dy = (targetPos.y or 0) - pos.y
  if dx * dx + dy * dy > 1e-10 then
    self.rotation = math.atan2(dy, dx)
  end
end

function Methods:SetParent(newParent, worldPositionStays)
  local prevWorldPos = worldPositionStays and self.position or nil
  local prevWorldRot = worldPositionStays and self.rotation or nil

  if self.parent then
    for i, child in ipairs(self.parent.children) do
      if child == self then
        table.remove(self.parent.children, i)
        break
      end
    end
  end

  rawset(self, "parent", newParent)
  if newParent then
    newParent.children[#newParent.children + 1] = self
  end

  if worldPositionStays and prevWorldPos then
    self.position = prevWorldPos
    self.rotation = prevWorldRot
  end
end

return Transform
