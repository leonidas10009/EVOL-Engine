local evol = require("src.engine.evol")
local Environment = {}
Environment.__index = Environment

local EFFECTS = { "lluvia", "nieve", "niebla", "hojas", "rayo" }
local PRESETS = {
  despejado = { wind = 18 },
  lluvia = { wind = 45, lluvia = 0.8, niebla = 0.16 },
  tormenta = { wind = 85, lluvia = 1, niebla = 0.45, rayo = 1 },
  nieve = { wind = 23, nieve = 1, niebla = 0.12 },
  niebla = { wind = 14, niebla = 1 },
  otono = { wind = 60, hojas = 1 },
}
Environment.presets = PRESETS
Environment.shortcuts = { "despejado", "lluvia", "tormenta", "nieve", "niebla", "otono" }

function Environment.new(options)
  options = options or {}
  local initial = assert(PRESETS[options.initial or "despejado"], "Unknown environment preset")
  local self = setmetatable({
    weights = {}, target = initial, time = 0, wind = initial.wind, windBase = initial.wind,
    hour = options.hour or 14, daySeconds = options.daySeconds or 0,
    duration = options.duration or 2,
  }, Environment)
  for _, name in ipairs(EFFECTS) do self.weights[name] = initial[name] or 0 end
  return self
end

function Environment:setPreset(name)
  local target = assert(PRESETS[name], "Unknown environment preset")
  self.target = target
  self.start = { wind = self.windBase }
  for _, effect in ipairs(EFFECTS) do self.start[effect] = self.weights[effect] end
  self.transition = 0
end

function Environment:update(dt)
  self.time = self.time + dt
  if self.start then
    self.transition = math.min(self.duration, self.transition + dt)
    local t = self.duration > 0 and self.transition / self.duration or 1
    t = t * t * (3 - 2 * t)
    for _, name in ipairs(EFFECTS) do
      self.weights[name] = self.start[name] + ((self.target[name] or 0) - self.start[name]) * t
    end
    self.windBase = self.start.wind + (self.target.wind - self.start.wind) * t
    if self.transition >= self.duration then self.start = nil end
  end
  self.wind = self.windBase * (1 + 0.24 * math.sin(self.time * 0.7) * math.sin(self.time * 1.9))
  if self.daySeconds > 0 then self.hour = (self.hour + dt * 24 / self.daySeconds) % 24 end
end

function Environment:ambient()
  local daylight = math.max(0, math.cos((self.hour - 12) * math.pi / 12))
  local cloud = math.max(self.weights.lluvia, self.weights.nieve * 0.55, self.weights.niebla * 0.5)
  return (0.53 + daylight * 0.47) * (1 - cloud * 0.32)
end

-- Blend complete effects, preserving each effect's own particle and blend settings.
function Environment.composite(canvas, opacity, draw)
  if opacity <= 0 then return end
  if opacity >= 1 then draw(); return end
  local g = evol.graphics
  g.push("all")
  g.setCanvas(canvas)
  g.setScissor()
  g.origin()
  g.clear(0, 0, 0, 0)
  draw()
  g.pop()
  g.push("all")
  g.setBlendMode("alpha", "premultiplied")
  g.setColor(opacity, opacity, opacity, opacity)
  g.draw(canvas, 0, 0)
  g.pop()
end

return Environment
