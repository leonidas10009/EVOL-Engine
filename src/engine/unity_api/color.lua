-- EVOL Engine Unity-like API: Color
-- Colores RGBA normalizados [0..1] compatibles directamente con evol.graphics.setColor.

local evol = require("src.engine.evol")
local Mathf = require("src.engine.unity_api.mathf")

local Color = {}
local ColorMT = {}

local PRESETS = {
  white   = { 1, 1, 1, 1 },
  black   = { 0, 0, 0, 1 },
  red     = { 1, 0, 0, 1 },
  green   = { 0, 1, 0, 1 },
  blue    = { 0, 0, 1, 1 },
  yellow  = { 1, 0.92, 0.016, 1 },
  cyan    = { 0, 1, 1, 1 },
  magenta = { 1, 0, 1, 1 },
  gray    = { 0.5, 0.5, 0.5, 1 },
  clear   = { 0, 0, 0, 0 },
}

function Color.new(r, g, b, a)
  local c = { r = r or 1, g = g or 1, b = b or 1, a = (a == nil) and 1 or a }
  -- Permite también desempaquetar con c:unpack() o leer [1..4] si se necesita
  return setmetatable(c, ColorMT)
end

setmetatable(Color, {
  __call = function(_, r, g, b, a)
    return Color.new(r, g, b, a)
  end,
  __index = function(_, key)
    local p = PRESETS[key]
    if p then
      return Color.new(p[1], p[2], p[3], p[4])
    end
    return nil
  end,
})

local Methods = {}

function Methods:unpack()
  return self.r, self.g, self.b, self.a
end

function Methods:toTable()
  return { self.r, self.g, self.b, self.a }
end

function Methods:Clone()
  return Color.new(self.r, self.g, self.b, self.a)
end

ColorMT.__index = Methods

function ColorMT.__eq(a, b)
  return Mathf.Approximately(a.r, b.r)
     and Mathf.Approximately(a.g, b.g)
     and Mathf.Approximately(a.b, b.b)
     and Mathf.Approximately(a.a, b.a)
end

function ColorMT:__tostring()
  return string.format("RGBA(%.2f, %.2f, %.2f, %.2f)", self.r, self.g, self.b, self.a)
end

function Color.Lerp(a, b, t)
  t = Mathf.Clamp01(t)
  return Color.new(
    a.r + (b.r - a.r) * t,
    a.g + (b.g - a.g) * t,
    a.b + (b.b - a.b) * t,
    a.a + (b.a - a.a) * t
  )
end

function Color.FromHex(hex)
  hex = tostring(hex):gsub("^#", "")
  local r = tonumber(hex:sub(1, 2), 16) or 255
  local g = tonumber(hex:sub(3, 4), 16) or 255
  local b = tonumber(hex:sub(5, 6), 16) or 255
  local a = (#hex >= 8) and (tonumber(hex:sub(7, 8), 16) or 255) or 255
  return Color.new(r / 255, g / 255, b / 255, a / 255)
end

return Color
