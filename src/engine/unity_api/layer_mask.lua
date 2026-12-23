-- EVOL Engine Scripting API: LayerMask
-- Sistema de 32 capas por máscara de bits para colisiones, interacciones, triggers y raycasts.
-- Incluye la capa estándar `IgnoreRaycast` (capa 2), excluida automáticamente por defecto en Raycast/RaycastAll.

local hasBit, bit = pcall(require, "bit")

local function lshift(a, b)
  if hasBit then return bit.lshift(a, b) end
  return math.floor(a * (2 ^ b))
end

local function band(a, b)
  if hasBit then return bit.band(a, b) end
  local res, p = 0, 1
  a, b = math.floor(a), math.floor(b)
  while a > 0 and b > 0 do
    if (a % 2 == 1) and (b % 2 == 1) then res = res + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return res
end

local function bor(a, b)
  if hasBit then return bit.bor(a, b) end
  local res, p = 0, 1
  a, b = math.floor(a), math.floor(b)
  while a > 0 or b > 0 do
    if (a % 2 == 1) or (b % 2 == 1) then res = res + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return res
end

local function bnot(a)
  if hasBit then return bit.bnot(a) end
  return 0xFFFFFFFF - math.floor(a)
end

local LayerMask = {}

local nameToIndex = {}
local indexToName = {}

local DEFAULT_LAYERS = {
  [0]  = "Default",
  [1]  = "TransparentFX",
  [2]  = "IgnoreRaycast",
  [4]  = "Water",
  [5]  = "UI",
  [6]  = "Player",
  [7]  = "Enemy",
  [8]  = "Wall",
  [9]  = "Interactable",
  [10] = "Projectile",
}

local function register(idx, name)
  if type(idx) == "number" and idx >= 0 and idx <= 31 and type(name) == "string" then
    nameToIndex[name] = idx
    indexToName[idx] = name
  end
end

for idx, name in pairs(DEFAULT_LAYERS) do
  register(idx, name)
end

LayerMask.IgnoreRaycastLayer = 2
LayerMask.AllLayers = hasBit and -1 or 0xFFFFFFFF
LayerMask.DefaultRaycastLayers = band(LayerMask.AllLayers, bnot(lshift(1, LayerMask.IgnoreRaycastLayer)))

function LayerMask.Define(map)
  for k, v in pairs(map or {}) do
    if type(k) == "string" and type(v) == "number" then
      register(v, k)
    elseif type(k) == "number" and type(v) == "string" then
      register(k, v)
    end
  end
end

function LayerMask.NameToLayer(name)
  if type(name) == "number" then return name end
  return nameToIndex[name] or -1
end

function LayerMask.LayerToName(index)
  return indexToName[index] or ""
end

function LayerMask.Bit(layerOrName)
  local idx = LayerMask.NameToLayer(layerOrName)
  if idx < 0 or idx > 31 then return 0 end
  return lshift(1, idx)
end

-- Acepta nombres o índices: LayerMask.GetMask("Enemy", "Interactable")
function LayerMask.GetMask(...)
  local mask = 0
  local n = select("#", ...)
  for i = 1, n do
    local arg = select(i, ...)
    if type(arg) == "table" then
      for _, item in ipairs(arg) do
        mask = bor(mask, LayerMask.Bit(item))
      end
    else
      mask = bor(mask, LayerMask.Bit(arg))
    end
  end
  return mask
end

function LayerMask.Exclude(...)
  return band(LayerMask.AllLayers, bnot(LayerMask.GetMask(...)))
end

function LayerMask.Matches(mask, layerOrName)
  if mask == nil then return true end
  local bitVal = LayerMask.Bit(layerOrName)
  if bitVal == 0 then return false end
  return band(mask, bitVal) ~= 0
end

return LayerMask
