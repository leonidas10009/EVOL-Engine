-- EVOL Engine Unity-like API: Vector2
-- Vectores 2D con propiedades dinámicas (magnitude, sqrMagnitude, normalized),
-- operadores (+, -, *, /, ==) y utilidades de dirección/movimiento estilo Unity 6.
-- Convención EVOL/LÖVE: +X derecha, +Y abajo -> Vector2.up = (0, -1), Vector2.down = (0, 1).

local Mathf = require("src.engine.unity_api.mathf")

local Vector2 = {}
local Vector2MT = {}

local CONSTANTS = {
  zero  = { 0, 0 },
  one   = { 1, 1 },
  up    = { 0, -1 },
  down  = { 0, 1 },
  left  = { -1, 0 },
  right = { 1, 0 },
}

function Vector2.new(x, y)
  return setmetatable({ x = x or 0, y = y or 0 }, Vector2MT)
end

-- Permite llamar Vector2(x, y) directamente además de Vector2.new(x, y),
-- y devuelve copias frescas al leer Vector2.up / zero / one / etc. para evitar mutaciones accidentales.
setmetatable(Vector2, {
  __call = function(_, x, y)
    return Vector2.new(x, y)
  end,
  __index = function(_, key)
    local c = CONSTANTS[key]
    if c then
      return Vector2.new(c[1], c[2])
    end
    return nil
  end,
})

-- Métodos de instancia
local Methods = {}

function Methods:Set(newX, newY)
  self.x = newX or 0
  self.y = newY or 0
  return self
end

function Methods:Clone()
  return Vector2.new(self.x, self.y)
end

function Methods:Normalize()
  local mag = math.sqrt(self.x * self.x + self.y * self.y)
  if mag > 1e-5 then
    self.x = self.x / mag
    self.y = self.y / mag
  else
    self.x = 0
    self.y = 0
  end
  return self
end

function Methods:Scale(other)
  self.x = self.x * other.x
  self.y = self.y * other.y
  return self
end

-- Propiedades dinámicas (magnitude, sqrMagnitude, normalized)
function Vector2MT:__index(key)
  if key == "magnitude" then
    return math.sqrt(self.x * self.x + self.y * self.y)
  elseif key == "sqrMagnitude" then
    return self.x * self.x + self.y * self.y
  elseif key == "normalized" then
    local mag = math.sqrt(self.x * self.x + self.y * self.y)
    if mag > 1e-5 then
      return Vector2.new(self.x / mag, self.y / mag)
    end
    return Vector2.new(0, 0)
  end
  return Methods[key]
end

-- Operadores
function Vector2MT.__add(a, b)
  return Vector2.new(a.x + b.x, a.y + b.y)
end

function Vector2MT.__sub(a, b)
  return Vector2.new(a.x - b.x, a.y - b.y)
end

function Vector2MT.__unm(a)
  return Vector2.new(-a.x, -a.y)
end

function Vector2MT.__mul(a, b)
  if type(a) == "number" then
    return Vector2.new(a * b.x, a * b.y)
  elseif type(b) == "number" then
    return Vector2.new(a.x * b, a.y * b)
  end
  return Vector2.new(a.x * b.x, a.y * b.y)
end

function Vector2MT.__div(a, b)
  if type(b) == "number" then
    return Vector2.new(a.x / b, a.y / b)
  end
  return Vector2.new(a.x / b.x, a.y / b.y)
end

function Vector2MT.__eq(a, b)
  local dx = a.x - b.x
  local dy = a.y - b.y
  return (dx * dx + dy * dy) < 9.99999944e-11
end

function Vector2MT:__tostring()
  return string.format("(%.2f, %.2f)", self.x, self.y)
end

-- Métodos estáticos estilo Unity
function Vector2.Distance(a, b)
  local dx = a.x - b.x
  local dy = a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

function Vector2.Dot(a, b)
  return a.x * b.x + a.y * b.y
end

function Vector2.Angle(from, to)
  local denom = math.sqrt((from.x * from.x + from.y * from.y) * (to.x * to.x + to.y * to.y))
  if denom < 1e-15 then return 0 end
  local dot = Mathf.Clamp((from.x * to.x + from.y * to.y) / denom, -1, 1)
  return math.acos(dot) * Mathf.Rad2Deg
end

function Vector2.SignedAngle(from, to)
  local unsigned = Vector2.Angle(from, to)
  local sign = Mathf.Sign(from.x * to.y - from.y * to.x)
  return unsigned * sign
end

function Vector2.Perpendicular(dir)
  return Vector2.new(-dir.y, dir.x)
end

function Vector2.Reflect(inDirection, inNormal)
  local factor = -2 * Vector2.Dot(inNormal, inDirection)
  return Vector2.new(
    factor * inNormal.x + inDirection.x,
    factor * inNormal.y + inDirection.y
  )
end

function Vector2.ClampMagnitude(vector, maxLength)
  local sqrMag = vector.x * vector.x + vector.y * vector.y
  if sqrMag > maxLength * maxLength then
    local mag = math.sqrt(sqrMag)
    local nx = vector.x / mag
    local ny = vector.y / mag
    return Vector2.new(nx * maxLength, ny * maxLength)
  end
  return Vector2.new(vector.x, vector.y)
end

function Vector2.Lerp(a, b, t)
  t = Mathf.Clamp01(t)
  return Vector2.new(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
end

function Vector2.LerpUnclamped(a, b, t)
  return Vector2.new(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
end

function Vector2.MoveTowards(current, target, maxDistanceDelta)
  local dx = target.x - current.x
  local dy = target.y - current.y
  local sqDist = dx * dx + dy * dy
  if sqDist == 0 or (maxDistanceDelta >= 0 and sqDist <= maxDistanceDelta * maxDistanceDelta) then
    return Vector2.new(target.x, target.y)
  end
  local dist = math.sqrt(sqDist)
  return Vector2.new(
    current.x + dx / dist * maxDistanceDelta,
    current.y + dy / dist * maxDistanceDelta
  )
end

-- SmoothDamp vectorial: muta currentVelocity in-place (Vector2) y devuelve (output, currentVelocity)
function Vector2.SmoothDamp(current, target, currentVelocity, smoothTime, maxSpeed, deltaTime)
  currentVelocity = currentVelocity or Vector2.new(0, 0)
  smoothTime = math.max(0.0001, smoothTime or 0.1)
  maxSpeed = maxSpeed or Mathf.Infinity
  deltaTime = deltaTime or (1 / 60)
  if deltaTime <= 0 then
    return Vector2.new(current.x, current.y), currentVelocity
  end

  local omega = 2 / smoothTime
  local x = omega * deltaTime
  local exp = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)

  local changeX = current.x - target.x
  local changeY = current.y - target.y
  local originalToX, originalToY = target.x, target.y

  local maxChange = maxSpeed * smoothTime
  local maxChangeSq = maxChange * maxChange
  local sqDist = changeX * changeX + changeY * changeY
  if sqDist > maxChangeSq then
    local mag = math.sqrt(sqDist)
    changeX = changeX / mag * maxChange
    changeY = changeY / mag * maxChange
  end

  local targetX = current.x - changeX
  local targetY = current.y - changeY

  local tempX = (currentVelocity.x + omega * changeX) * deltaTime
  local tempY = (currentVelocity.y + omega * changeY) * deltaTime
  currentVelocity.x = (currentVelocity.x - omega * tempX) * exp
  currentVelocity.y = (currentVelocity.y - omega * tempY) * exp

  local outX = targetX + (changeX + tempX) * exp
  local outY = targetY + (changeY + tempY) * exp

  local origMinusCurX = originalToX - current.x
  local origMinusCurY = originalToY - current.y
  local outMinusOrigX = outX - originalToX
  local outMinusOrigY = outY - originalToY

  if origMinusCurX * outMinusOrigX + origMinusCurY * outMinusOrigY > 0 then
    outX = originalToX
    outY = originalToY
    currentVelocity.x = (outX - originalToX) / deltaTime
    currentVelocity.y = (outY - originalToY) / deltaTime
  end

  return Vector2.new(outX, outY), currentVelocity
end

function Vector2.Scale(a, b)
  return Vector2.new(a.x * b.x, a.y * b.y)
end

function Vector2.FromAngle(radians)
  return Vector2.new(math.cos(radians), math.sin(radians))
end

function Vector2.IsVector2(v)
  return getmetatable(v) == Vector2MT
end

return Vector2
