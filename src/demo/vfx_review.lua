local VFX = require("src.engine.vfx")
local Library = require("src.engine.vfx_library")
local Screenshot = require("src.util.screenshot")
local Review = {}
Review.__index = Review

function Review.new(opts)
  local name = opts.vfxReview
  local effect = assert(Library[name], "Unknown VFX preset: " .. tostring(name))
  if opts.size then love.window.setMode(opts.size[1], opts.size[2], { resizable = true }) end
  local vfx = VFX.new({ [name] = effect }, { seed = opts.vfxSeed or 7, maxParticles = 256 })
  local self = setmetatable({ opts = opts, effect = effect, name = name, vfx = vfx, frames = 0 }, Review)
  self:restart()
  return self
end

function Review:restart()
  self.vfx:clear()
  if self.effect.rate then self.vfx:setEmitter("preview", self.name, 240, 178)
  else self.vfx:play(self.name, 240, 142) end
end

function Review:update(dt)
  if not self.opts.screenshot then self.vfx:update(math.min(dt, 0.1)) end
end

function Review:resize() end

function Review:keypressed(key)
  if key == "escape" then love.event.quit()
  elseif key == "space" then self:restart() end
end

function Review:draw()
  local g = love.graphics
  if self.opts.screenshot then self.vfx:update(1 / 60) end
  local w, h = g.getDimensions()
  local scale = math.min(w / 480, h / 270)
  g.clear(0.055, 0.07, 0.10)
  g.push("all")
  g.translate((w - 480 * scale) / 2, (h - 270 * scale) / 2)
  g.scale(scale)
  for _, layer in ipairs({ "ground", "foreground", "emission" }) do self.vfx:draw(layer) end
  g.pop()
  self.frames = self.frames + 1
  if self.opts.screenshot and self.frames == self.opts.frames then
    Screenshot.capture(self.opts.screenshot, function(ok) love.event.quit(ok and 0 or 1) end)
  end
end

function Review:release() self.vfx:release() end

return Review
