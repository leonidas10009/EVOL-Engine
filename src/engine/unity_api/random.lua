-- EVOL Engine Unity-like API: Random
-- Generador aleatorio reproducible (usa evol.math.newRandomGenerator si existe, o math.random).

local evol = require("src.engine.evol")
local Vector2 = require("src.engine.unity_api.vector2")

local Random = {}
local rng = (evol and evol.math and evol.math.newRandomGenerator) and evol.math.newRandomGenerator() or nil

local function nextFloat()
  if rng then
    return rng:random()
  end
  return math.random()
end

function Random.InitState(seed)
  seed = math.floor(seed or 0)
  if rng then
    rng:setSeed(seed)
  else
    math.randomseed(seed)
  end
end

function Random.value()
  return nextFloat()
end

function Random.Range(minVal, maxVal)
  if minVal == maxVal then return minVal end
  return minVal + nextFloat() * (maxVal - minVal)
end

-- Entero en [minInclusive, maxExclusive) como UnityEngine.Random.Range(int, int)
function Random.RangeInt(minInclusive, maxExclusive)
  if maxExclusive <= minInclusive then return minInclusive end
  return minInclusive + math.floor(nextFloat() * (maxExclusive - minInclusive))
end

function Random.insideUnitCircle()
  local angle = nextFloat() * math.pi * 2
  local radius = math.sqrt(nextFloat())
  return Vector2.new(math.cos(angle) * radius, math.sin(angle) * radius)
end

function Random.onUnitCircle()
  local angle = nextFloat() * math.pi * 2
  return Vector2.new(math.cos(angle), math.sin(angle))
end

return Random
