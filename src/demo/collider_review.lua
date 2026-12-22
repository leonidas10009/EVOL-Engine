local Collider = require("src.engine.sprite_collider")
local Review = {}
Review.__index = Review

Review.samples = {
  { 79, "Pinchos", probes = { { 53, 5, "Punta central", true }, { 25, 12, "Punta izquierda", true },
    { 39, 20, "Hueco entre puntas", false }, { 81, 13, "Punta derecha", true } } },
  { 83, "Zarza espinosa", probes = { { 26, 7, "Espina superior", true }, { 7, 30, "Espina izquierda", true },
    { 37, 39, "Hueco del arco", false }, { 97, 28, "Hueco del rizo", false } } },
  { 91, "Enemigo espinoso", probes = { { 7, 63, "Punta lateral", true }, { 28, 17, "Punta superior izquierda", true },
    { 19, 27, "Hueco entre espinas", false }, { 87, 27, "Punta derecha", true } } },
  { 34, "Pendiente", probes = { { 48, 36, "Borde inclinado", true }, { 48, 29, "Aire sobre la pendiente", false },
    { 7, 65, "Extremo inferior", true }, { 93, 7, "Extremo superior", true } } },
}

function Review.path(sample)
  return ("assets/examples/sprites/tiles-and-props/sprite_%03d.png"):format(sample[1])
end

function Review.hit(fixtures, x, y)
  for _, fixture in ipairs(fixtures) do
    if fixture:testPoint(x, y) then return true end
  end
  return false
end

function Review.measure(sample, tolerance)
  local image = love.image.newImageData(Review.path(sample))
  local world = love.physics.newWorld()
  local baseBody, optimizedBody = love.physics.newBody(world), love.physics.newBody(world)
  local _, base, raw = Collider.attachConvexMesh(baseBody, image, { threshold = 0.6, merge = false })
  local _, optimized, mesh = Collider.attachConvexMesh(optimizedBody, image, { threshold = 0.6, tolerance = tolerance })
  return { image = image, world = world, base = base, optimized = optimized, raw = raw, mesh = mesh }
end

local function area(pieces)
  local total = 0
  for _, piece in ipairs(pieces) do
    local sum = 0
    for i = 1, #piece, 2 do
      local j = (i + 1) % #piece + 1
      sum = sum + piece[i] * piece[j + 1] - piece[j] * piece[i + 1]
    end
    total = total + math.abs(sum) / 2
  end
  return total
end

-- A line protocol keeps the tool independent of a Lua JSON dependency.
function Review.audit(id)
  for _, sample in ipairs(Review.samples) do
    if not id or id == sample[1] then
      for step = 0, 16 do
        local tolerance = step / 4
        local result = Review.measure(sample, tolerance)
        local baselineArea = area(result.raw.pieces)
        local retained = baselineArea > 0 and area(result.mesh.pieces) / baselineArea or 0
        print(("COLLIDER\t%d\t%.2f\t%d\t%d\t%.9f"):format(
          sample[1], tolerance, #result.base, #result.optimized, retained))
        for index, probe in ipairs(sample.probes) do
          local x, y = probe[1], probe[2]
          print(("PROBE\t%d\t%d\t%d\t%s\t%d\t%d\t%d"):format(
            index, x, y, probe[3], probe[4] and 1 or 0,
            Review.hit(result.base, x, y) and 1 or 0, Review.hit(result.optimized, x, y) and 1 or 0))
        end
        result.world:destroy()
        result.image:release()
      end
    end
  end
end

function Review.new(opts)
  local self = setmetatable({ opts = opts, index = 1, tolerance = 1.5, showMesh = true, showContour = true }, Review)
  self:load()
  return self
end

function Review:load()
  self:release()
  self.sample = self.samples[self.index]
  self.geometry = self.measure(self.sample, self.tolerance)
  self.sprite = love.graphics.newImage(self.geometry.image)
  self.sprite:setFilter("nearest", "nearest")
  self.probe = nil
end

function Review:update() end
function Review:resize() end

function Review:release()
  if self.sprite then self.sprite:release(); self.sprite = nil end
  if self.geometry then
    self.geometry.world:destroy()
    self.geometry.image:release()
    self.geometry = nil
  end
end

function Review:keypressed(key)
  if key == "escape" then love.event.quit()
  elseif key == "left" or key == "right" then
    self.index = (self.index - 1 + (key == "left" and -1 or 1)) % #self.samples + 1
    self:load()
  elseif key == "up" or key == "down" then
    self.tolerance = math.max(0, math.min(4, self.tolerance + (key == "up" and 0.25 or -0.25)))
    self:load()
  elseif key == "m" then self.showMesh = not self.showMesh
  elseif key == "c" then self.showContour = not self.showContour end
end

function Review:layout()
  local w, h = love.graphics.getDimensions()
  local sw, sh = self.sprite:getDimensions()
  local scale = math.max(0.25, math.min((w / 2 - 48) / sw, (h - 300) / sh))
  return w / 4 - sw * scale / 2, 114, scale, w / 2
end

function Review:mousepressed(x, y, button)
  if button ~= 1 then return end
  local left, top, scale, gap = self:layout()
  if x >= gap then left = left + gap end
  x, y = (x - left) / scale, (y - top) / scale
  if x >= 0 and y >= 0 and x < self.sprite:getWidth() and y < self.sprite:getHeight() then
    self.probe = { x, y, ("Punto %.1f, %.1f"):format(x, y) }
  end
end

function Review:drawSide(x, y, scale, parts, caption)
  local g = love.graphics
  g.setColor(1, 1, 1)
  g.print(caption .. "  |  " .. #parts .. " piezas", x, y - 25)
  g.push("all")
  g.translate(x, y)
  g.scale(scale)
  g.draw(self.sprite)
  g.setLineWidth(1 / scale)
  if self.showMesh then
    g.setColor(0.26, 0.95, 0.63, 0.7)
    for _, fixture in ipairs(parts) do g.polygon("line", fixture:getShape():getPoints()) end
  end
  if self.showContour then
    g.setColor(1, 0.65, 0.2)
    for _, contour in ipairs(self.geometry.raw.contours) do g.polygon("line", contour.points) end
  end
  for i, probe in ipairs(self.sample.probes) do
    local hit = self.hit(parts, probe[1], probe[2])
    if hit == probe[4] then g.setColor(0.24, 0.97, 0.72) else g.setColor(1, 0.28, 0.35) end
    g.circle("line", probe[1], probe[2], 4 / scale)
    g.print(i, probe[1] + 4 / scale, probe[2], 0, 1 / scale)
  end
  if self.probe then
    g.setColor(0.85, 0.68, 1)
    g.circle("line", self.probe[1], self.probe[2], 5 / scale)
  end
  g.pop()
end

function Review:draw()
  local g = love.graphics
  local x, y, scale, gap = self:layout()
  g.clear(0.055, 0.067, 0.093)
  g.setColor(1, 1, 1)
  g.print(("Revisión de colisiones   %d/%d   %s"):format(self.index, #self.samples, self.sample[2]), 18, 18)
  g.print(("←/→ sprite · ↑/↓ tolerancia (%.2f px) · M piezas · C contorno · clic: sonda · Esc: salir")
    :format(self.tolerance), 18, 46)
  self:drawSide(x, y, scale, self.geometry.base, "Base")
  self:drawSide(x + gap, y, scale, self.geometry.optimized, "Optimizada")
  local row = y + self.sprite:getHeight() * scale + 18
  g.setColor(0.72, 0.81, 0.9)
  for i, probe in ipairs(self.sample.probes) do
    local base = self.hit(self.geometry.base, probe[1], probe[2])
    local optimized = self.hit(self.geometry.optimized, probe[1], probe[2])
    g.print(("%d. %s · esperado: %s · base: %s · optimizada: %s"):format(i, probe[3],
      probe[4] and "sólido" or "aire", base and "sólido" or "aire", optimized and "sólido" or "aire"), 18, row)
    row = row + 21
  end
  if self.probe then
    local px, py = self.probe[1], self.probe[2]
    g.print(self.probe[3] .. " · base: " .. (self.hit(self.geometry.base, px, py) and "sólido" or "aire")
      .. " · optimizada: " .. (self.hit(self.geometry.optimized, px, py) and "sólido" or "aire"), 18, row)
  end
end

return Review
