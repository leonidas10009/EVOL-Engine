local Radiance = require("src.engine.radiance_cascades")
local Screenshot = require("src.util.screenshot")
local Lab = {}
Lab.__index = Lab

function Lab.new(opts)
  local self = setmetatable({
    opts = opts, field = Radiance.new(320, 192), walls = {}, lights = {},
    time = 0, frames = 0, mx = 84, my = 83,
  }, Lab)
  self.field.rebote = opts.radianceBounce or 0.65
  if opts.size then love.window.setMode(opts.size[1], opts.size[2], { resizable = true }) end
  self:resize(love.graphics.getDimensions())
  if not opts.screenshot then love.window.setTitle("EVOL Engine - Laboratorio de luz indirecta") end
  return self
end

function Lab:resize(w, h)
  self.scale = math.min(w / self.field.w, h / self.field.h)
  self.left, self.top = (w - self.field.w * self.scale) / 2, (h - self.field.h * self.scale) / 2
end

function Lab:update(dt)
  self.time = self.time + math.min(dt, 0.05)
  if not self.opts.screenshot then
    local x, y = love.mouse.getPosition()
    self.mx = math.max(0, math.min(self.field.w - 1, (x - self.left) / self.scale))
    self.my = math.max(0, math.min(self.field.h - 1, (y - self.top) / self.scale))
  end
end

function Lab:mousepressed(x, y, button)
  x, y = (x - self.left) / self.scale, (y - self.top) / self.scale
  if x < 0 or y < 0 or x >= self.field.w or y >= self.field.h then return end
  local collection = button == 1 and self.walls or button == 2 and self.lights
  if collection and #collection < 64 then collection[#collection + 1] = { x, y } end
end

function Lab:keypressed(key)
  if key == "escape" then love.event.quit()
  elseif key == "r" then self.field.rebote = self.field.rebote == 0 and 0.65 or 0
  elseif key == "v" then self.showField = not self.showField
  elseif key == "c" then self.walls, self.lights = {}, {} end
end

function Lab:draw()
  local g, field = love.graphics, self.field
  field:render(function()
    g.clear(0.31, 0.34, 0.39, 1)
    g.setColor(0.36, 0.39, 0.44)
    for y = 0, field.h - 1, 24 do
      for x = y % 48, field.w - 1, 48 do g.rectangle("fill", x, y, 24, 24) end
    end
  end, function()
    g.setColor(0.88, 0.32, 0.24)
    g.rectangle("fill", 44, 122, 102, 9)
    g.setColor(0.72, 0.75, 0.81)
    g.rectangle("fill", 144, 35, 10, 87)
    g.rectangle("fill", 144, 35, 67, 10)
    g.setColor(0.25, 0.72, 0.51)
    g.circle("fill", 225, 121, 19)
    for _, wall in ipairs(self.walls) do g.circle("fill", wall[1], wall[2], 5) end
  end, function(power)
    power(3)
    g.setColor(1, 0.67, 0.33)
    g.circle("fill", self.mx, self.my, 6)
    for _, light in ipairs(self.lights) do g.circle("fill", light[1], light[2], 5) end
    power(2.4)
    g.setColor(0.3, 0.54, 1)
    g.circle("fill", 267, 129 + math.sin(self.time) * 11, 8)
  end)
  g.clear(0.02, 0.025, 0.04)
  if self.showField then
    g.setColor(0.045, 0.045, 0.045)
    g.draw(field.campo, self.left, self.top, 0, self.scale)
  else
    field:draw(self.left, self.top, field.w * self.scale, field.h * self.scale)
  end
  g.setColor(1, 1, 1)
  if self.opts.hud ~= false then
    g.print("Clic izq.: muro · clic der.: luz · R: rebote · V: distancias · C: limpiar · Esc: salir", 14, 14)
    g.print(field.rebote > 0 and "Rebote activo" or "Rebote desactivado", 14, 34)
  end
  self.frames = self.frames + 1
  if self.opts.screenshot and self.frames == self.opts.frames then
    Screenshot.capture(self.opts.screenshot, function(ok) love.event.quit(ok and 0 or 1) end)
  end
end

function Lab:release() self.field:release() end

return Lab
