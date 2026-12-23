-- Generador automático de Normal Maps (Sobel 3x3) para EVOL Engine PBR 2D.
-- Convierte cualquier textura de albedo (ImageData o ruta) en un Normal Map tangente
-- compatible con shaders/sprite_normal.glsl y shaders/light.glsl (Cook-Torrance GGX),
-- cacheando los resultados para coste cero por fotograma.
local evol = require("src.engine.evol")
local PbrMaps = {}
local imageCache = {}

local function lumaAt(data, x, y, w, h)
  if x < 0 then x = 0 elseif x >= w then x = w - 1 end
  if y < 0 then y = 0 elseif y >= h then y = h - 1 end
  local r, g, b, a = data:getPixel(x, y)
  -- Las zonas transparentes tienen altura 0 para generar bisel suave en los bordes del sprite.
  return (r * 0.299 + g * 0.587 + b * 0.114) * a
end

--- Genera un ImageData de Normal Map desde un ImageData de albedo usando Sobel 3x3.
-- `strength`: intensidad del relieve (ej. 2.2 para piedra/muros, 1.4 para props/personajes).
function PbrMaps.normalDataFromImageData(src, strength)
  strength = strength or 2.0
  local w, h = src:getDimensions()
  local out = evol.image.newImageData(w, h)

  -- Precalcula mapa de alturas en una tabla plana para máxima velocidad en LuaJIT
  local heights = {}
  for y = 0, h - 1 do
    local rowOff = y * w
    for x = 0, w - 1 do
      local r, g, b, a = src:getPixel(x, y)
      heights[rowOff + x] = (r * 0.299 + g * 0.587 + b * 0.114) * a
    end
  end

  local function hAt(x, y)
    if x < 0 then x = 0 elseif x >= w then x = w - 1 end
    if y < 0 then y = 0 elseif y >= h then y = h - 1 end
    return heights[y * w + x]
  end

  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local tl, tc, tr = hAt(x - 1, y - 1), hAt(x, y - 1), hAt(x + 1, y - 1)
      local ml, mr = hAt(x - 1, y), hAt(x + 1, y)
      local bl, bc, br = hAt(x - 1, y + 1), hAt(x, y + 1), hAt(x + 1, y + 1)

      local gx = (tr + 2 * mr + br) - (tl + 2 * ml + bl)
      local gy = (bl + 2 * bc + br) - (tl + 2 * tc + tr)

      local nx = -gx * strength
      local ny = -gy * strength
      local nz = 1.0
      local inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
      out:setPixel(x, y, nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5, 1.0)
    end
  end
  return out
end

--- Genera y cachea una Image de Normal Map desde un ImageData (clave opcional).
function PbrMaps.normalFromImageData(src, strength, cacheKey)
  if cacheKey and imageCache[cacheKey] then return imageCache[cacheKey] end
  local nd = PbrMaps.normalDataFromImageData(src, strength)
  local img = evol.graphics.newImage(nd)
  img:setFilter("linear", "linear")
  nd:release()
  if cacheKey then imageCache[cacheKey] = img end
  return img
end

--- Genera y cachea una Image de Normal Map directamente desde una ruta de archivo.
function PbrMaps.normalFromPath(path, strength)
  strength = strength or 2.0
  local key = path .. ":n:" .. tostring(strength)
  if imageCache[key] then return imageCache[key] end
  local src = evol.image.newImageData(path)
  local img = PbrMaps.normalFromImageData(src, strength, key)
  src:release()
  return img
end

return PbrMaps
