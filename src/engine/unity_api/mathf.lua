-- EVOL Engine Unity-like API: Mathf
-- Funciones matemáticas estándar inspiradas en Unity 6 (UnityEngine.Mathf), optimizadas para LuaJIT.

local evol = require("src.engine.evol")
local Mathf = {}

-- Constantes
Mathf.PI = math.pi
Mathf.Deg2Rad = math.pi / 180
Mathf.Rad2Deg = 180 / math.pi
Mathf.Infinity = math.huge
Mathf.NegativeInfinity = -math.huge
Mathf.Epsilon = 1e-6

-- Básicas
Mathf.Abs = math.abs
Mathf.Min = math.min
Mathf.Max = math.max
Mathf.Sqrt = math.sqrt
Mathf.Pow = math.pow
Mathf.Floor = math.floor
Mathf.Ceil = math.ceil
Mathf.Sin = math.sin
Mathf.Cos = math.cos
Mathf.Tan = math.tan
Mathf.Asin = math.asin
Mathf.Acos = math.acos
Mathf.Atan = math.atan
Mathf.Atan2 = math.atan2
Mathf.Exp = math.exp
Mathf.Log = math.log

function Mathf.Sign(f)
  return (f >= 0) and 1 or -1
end

function Mathf.Round(f)
  if f >= 0 then
    return math.floor(f + 0.5)
  end
  return math.ceil(f - 0.5)
end

-- Límites
function Mathf.Clamp(value, minVal, maxVal)
  if value < minVal then return minVal end
  if value > maxVal then return maxVal end
  return value
end

function Mathf.Clamp01(value)
  if value < 0 then return 0 end
  if value > 1 then return 1 end
  return value
end

-- Comparación flotante segura
function Mathf.Approximately(a, b)
  return math.abs(b - a) < math.max(1e-6 * math.max(math.abs(a), math.abs(b)), Mathf.Epsilon * 8)
end

-- Repetición y ciclos
function Mathf.Repeat(t, length)
  if length == 0 then return 0 end
  return Mathf.Clamp(t - math.floor(t / length) * length, 0, length)
end

function Mathf.PingPong(t, length)
  if length == 0 then return 0 end
  t = Mathf.Repeat(t, length * 2)
  return length - math.abs(t - length)
end

function Mathf.DeltaAngle(current, target)
  local delta = Mathf.Repeat(target - current, 360)
  if delta > 180 then
    delta = delta - 360
  end
  return delta
end

-- Interpolación (Lerps y curvas)
function Mathf.Lerp(a, b, t)
  return a + (b - a) * Mathf.Clamp01(t)
end

function Mathf.LerpUnclamped(a, b, t)
  return a + (b - a) * t
end

function Mathf.LerpAngle(a, b, t)
  local delta = Mathf.Repeat(b - a, 360)
  if delta > 180 then
    delta = delta - 360
  end
  return a + delta * Mathf.Clamp01(t)
end

function Mathf.InverseLerp(a, b, value)
  if a ~= b then
    return Mathf.Clamp01((value - a) / (b - a))
  end
  return 0
end

function Mathf.MoveTowards(current, target, maxDelta)
  if math.abs(target - current) <= maxDelta then
    return target
  end
  return current + Mathf.Sign(target - current) * maxDelta
end

function Mathf.MoveTowardsAngle(current, target, maxDelta)
  local delta = Mathf.DeltaAngle(current, target)
  if -maxDelta < delta and delta < maxDelta then
    return target
  end
  return Mathf.MoveTowards(current, current + delta, maxDelta)
end

function Mathf.SmoothStep(from, to, t)
  t = Mathf.Clamp01(t)
  t = -2 * t * t * t + 3 * t * t
  return to * t + from * (1 - t)
end

-- Resorte críticamente amortiguado (exacto a UnityEngine.Mathf.SmoothDamp).
-- Soporta velocity como número (devuelve output, newVelocity) o tabla ref { value = v }.
function Mathf.SmoothDamp(current, target, currentVelocity, smoothTime, maxSpeed, deltaTime)
  local isRef = type(currentVelocity) == "table"
  local vel = isRef and (currentVelocity.value or 0) or (currentVelocity or 0)
  smoothTime = math.max(0.0001, smoothTime or 0.1)
  maxSpeed = maxSpeed or Mathf.Infinity
  deltaTime = deltaTime or (1 / 60)
  if deltaTime <= 0 then
    return current, vel
  end

  local omega = 2 / smoothTime
  local x = omega * deltaTime
  local exp = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
  local change = current - target
  local originalTo = target

  local maxChange = maxSpeed * smoothTime
  change = Mathf.Clamp(change, -maxChange, maxChange)
  target = current - change

  local temp = (vel + omega * change) * deltaTime
  vel = (vel - omega * temp) * exp
  local output = target + (change + temp) * exp

  if (originalTo - current > 0) == (output > originalTo) then
    output = originalTo
    vel = (output - originalTo) / deltaTime
  end

  if isRef then
    currentVelocity.value = vel
  end
  return output, vel
end

function Mathf.SmoothDampAngle(current, target, currentVelocity, smoothTime, maxSpeed, deltaTime)
  target = current + Mathf.DeltaAngle(current, target)
  return Mathf.SmoothDamp(current, target, currentVelocity, smoothTime, maxSpeed, deltaTime)
end

-- Ruido Perlin / Simplex (puente a evol.math.noise si está disponible)
function Mathf.PerlinNoise(x, y)
  if evol and evol.math and evol.math.noise then
    return evol.math.noise(x, y or 0)
  end
  -- Fallback determinista ligero fuera de LÖVE
  local n = math.sin(x * 12.9898 + (y or 0) * 78.233) * 43758.5453
  return n - math.floor(n)
end

return Mathf
