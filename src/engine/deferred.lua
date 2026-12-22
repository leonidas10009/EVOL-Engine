-- Pipeline de iluminación 2-D diferida.
--
-- Pasada 1 (geometría): albedo -> diffuseCanvas, normales -> normalCanvas,
--                       emisión -> emissionCanvas.
-- Pasada 2 (luces):     cada luz se acumula aditivamente en lightCanvas (HDR).
-- Pasada 3 (combine):   diffuse * (ambiente + luz) + emisión -> pantalla.
local DeferredShaders = require("shaders.deferred")

local Deferred = {}
Deferred.__index = Deferred
local MAX_OCCLUDERS = 12

local function newCanvas(width, height, format)
  local settings = {}
  if format then settings.format = format end
  local ok, canvas = pcall(love.graphics.newCanvas, width, height, settings)
  if ok then
    canvas:setFilter("linear", "linear")
    return canvas
  end
  return nil
end

function Deferred.new(width, height, opts)
  opts = opts or {}
  local self = setmetatable({
    allowHDR = opts.allowHDR ~= false,
    hdr = false,
    shadowBoxes = {}, shadowOwners = {}, shadowHeights = {}, shadowDistances = {},
  }, Deferred)
  self.shaders = DeferredShaders.load()
  self:resize(width, height)
  return self
end

function Deferred:resize(width, height)
  width = math.max(1, math.floor(width))
  height = math.max(1, math.floor(height))
  if self.width == width and self.height == height and self.canvases then
    return
  end
  local diffuse = newCanvas(width, height, "rgba8")
  local normal = newCanvas(width, height, "rgba8")
  local emission = newCanvas(width, height, "rgba8")
  local light, hdr = nil, false
  if self.allowHDR then
    light = newCanvas(width, height, "rgba16f")
    hdr = light ~= nil
  end
  if not light then
    light = newCanvas(width, height, "rgba8")
    hdr = false
  end
  assert(diffuse and normal and emission and light, "No se pudieron crear los canvases del pipeline diferido")

  self.width, self.height = width, height
  self.bloomCanvases, self.bloomUnavailable = nil, false
  self.canvases = {
    diffuse = diffuse,
    normal = normal,
    emission = emission,
    light = light,
  }
  self.hdr = hdr
end

function Deferred:getCanvas(name)
  return self.canvases[name]
end

function Deferred:renderOwners(camera, draw)
  local c, g = self.canvases, love.graphics
  if not c.owner then
    c.owner = newCanvas(self.width, self.height, "rgba8")
    if not c.owner then return false end
    c.owner:setFilter("nearest", "nearest")
  end
  self.shaders.owner = self.shaders.owner or g.newShader("shaders/sprite_owner.glsl")
  g.push("all")
  g.setCanvas(c.owner)
  g.clear(0, 0, 0, 1)
  g.setBlendMode("replace", "premultiplied")
  g.setShader(self.shaders.owner)
  camera:attach()
  draw()
  camera:detach()
  g.pop()
  return true
end

--- Renderiza el G-buffer. Los callbacks dibujan en coordenadas del mundo.
function Deferred:renderGeometry(camera, drawDiffuse, drawNormal, drawEmission)
  local c = self.canvases

  love.graphics.push("all")
  love.graphics.setShader(nil)
  love.graphics.setColor(1, 1, 1, 1)

  -- 1a. Albedo / color base.
  love.graphics.setCanvas(c.diffuse)
  love.graphics.setBlendMode("alpha")
  love.graphics.clear(0.015, 0.018, 0.028, 1)
  camera:attach()
  drawDiffuse()
  camera:detach()

  -- 1b. Normales (fondo plano: 0.5, 0.5, 1.0).
  love.graphics.setCanvas(c.normal)
  love.graphics.setBlendMode("alpha")
  love.graphics.clear(0.5, 0.5, 1.0, 1)
  camera:attach()
  drawNormal()
  camera:detach()

  -- 1c. Emisión (aditiva: los píxeles negros de las texturas de emisión no tapan
  -- los halos ni las luces de otros sprites).
  love.graphics.setCanvas(c.emission)
  love.graphics.setBlendMode("add")
  love.graphics.clear(0.0, 0.0, 0.0, 0.0)
  camera:attach()
  drawEmission()
  camera:detach()

  love.graphics.setCanvas()
  love.graphics.pop()
end

--- Acumula luces aditivamente en lightCanvas.
local function selectOccluders(self, light, walls)
  local boxes, owners, heights, distances =
    self.shadowBoxes, self.shadowOwners, self.shadowHeights, self.shadowDistances
  local count, total = 0, 0
  local radiusSquared = light.radius * light.radius
  for _, wall in ipairs(walls) do
    local x = math.max(wall[1], math.min(light.x, wall[3]))
    local y = math.max(wall[2], math.min(light.y, wall[4]))
    local distance = (x - light.x)^2 + (y - light.y)^2
    if distance > 0 and distance < radiusSquared and (not wall.owner or wall.owner ~= light.owner) then
      total = total + 1
      if count < MAX_OCCLUDERS or distance < distances[count] then
        local index = math.min(count + 1, MAX_OCCLUDERS)
        count = index
        while index > 1 and distance < distances[index - 1] do
          boxes[index], owners[index], heights[index], distances[index] =
            boxes[index - 1], owners[index - 1], heights[index - 1], distances[index - 1]
          index = index - 1
        end
        boxes[index], owners[index], heights[index], distances[index] = wall, wall.owner or 0, wall.height or 0, distance
      end
    end
  end
  return count, total - count
end

function Deferred:renderLights(camera, lights, walls, spriteOccluders)
  local c = self.canvases
  local shader = self.shaders.light

  love.graphics.push("all")
  love.graphics.setCanvas(c.light)
  love.graphics.clear(0.0, 0.0, 0.0, 0.0)
  love.graphics.setBlendMode("add", "premultiplied")
  love.graphics.setShader(shader)
  shader:send("u_normalTex", c.normal)
  shader:send("u_normalSize", { self.width, self.height })
  shader:send("u_ownerTex", spriteOccluders and c.owner or c.normal)
  shader:send("u_hasOwners", spriteOccluders and 1 or 0)

  -- Origen de mundo del píxel (0, 0) del canvas, según la cámara activa.
  local zoom = camera.zoom or 1
  local vw, vh = camera.viewportWidth or self.width, camera.viewportHeight or self.height
  shader:send("u_zoom", zoom)
  shader:send("u_camOrigin", {
    (camera.x or 0) - (vw * 0.5 + (camera._shakeX or 0)) / zoom,
    (camera.y or 0) - (vh * 0.5 + (camera._shakeY or 0)) / zoom,
  })

  -- Radio del disco de luz para las sombras suaves PCSS-lite; escala según la
  -- geometría local del escenario (las paredes miden ~decenas de unidades).
  shader:send("u_softRadius", self.softShadowRadius or 6)

  camera:attach()
  local shadowPairs, omittedPairs = 0, 0
  for i = 1, #lights do
    local l = lights[i]
    local col = l.color
    shader:send("u_lightPos", { l.x, l.y })
    shader:send("u_lightRadius", l.radius)
    shader:send("u_lightColor", { col[1], col[2], col[3] })
    shader:send("u_lightIntensity", l.intensity or 1.0)
    shader:send("u_lightSpec", { l.specular or 0.25, l.specPower or 24.0 })
    shader:send("u_lightHeight", l.height or 0.55)
    local direction = l.direction or 0
    shader:send("u_cone", { math.cos(direction), math.sin(direction), l.cone or -1 })
    local count, omitted = 0, 0
    local candidates = spriteOccluders and spriteOccluders(l) or walls
    if candidates then count, omitted = selectOccluders(self, l, candidates) end
    shader:send("u_occluderCount", count)
    if count > 0 then
      shader:send("u_occluders", unpack(self.shadowBoxes, 1, count))
      shader:send("u_occluderOwners", unpack(self.shadowOwners, 1, count))
      shader:send("u_occluderHeights", unpack(self.shadowHeights, 1, count))
    end
    shadowPairs = shadowPairs + count
    omittedPairs = omittedPairs + omitted
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("fill", l.x - l.radius, l.y - l.radius, l.radius * 2, l.radius * 2)
  end
  camera:detach()

  love.graphics.setCanvas()
  love.graphics.pop()
  return shadowPairs, omittedPairs
end

function Deferred:renderBloom(frame)
  local strength = frame.bloom or 0
  if strength <= 0 or self.bloomUnavailable or (frame.debugMode or 0) ~= 0 then return nil, 0 end
  local width, height = math.max(1, math.floor(self.width / 2)), math.max(1, math.floor(self.height / 2))
  if not self.bloomCanvases then
    local format = self.hdr and "rgba16f" or "rgba8"
    local a, b = newCanvas(width, height, format), newCanvas(width, height, format)
    if not (a and b) then
      self.bloomUnavailable = true
      return nil, 0
    end
    self.bloomCanvases = { a, b }
  end
  self.shaders.bloom = self.shaders.bloom or love.graphics.newShader("shaders/bloom.glsl")
  local shader, c = self.shaders.bloom, self.canvases
  local a, b = unpack(self.bloomCanvases)
  local g = love.graphics
  g.push("all")
  g.setColor(1, 1, 1, 1)
  g.setBlendMode("replace", "premultiplied")
  g.setShader(shader)
  g.setCanvas(a)
  shader:send("u_light", c.light)
  shader:send("u_emission", c.emission)
  shader:send("u_ambient", frame.ambient or { 0.05, 0.065, 0.12 })
  shader:send("u_emissionIntensity", frame.emissionIntensity or 1.8)
  shader:send("u_extract", 1)
  g.draw(c.diffuse, 0, 0, width / self.width, height / self.height)

  shader:send("u_extract", 0)
  g.setCanvas(b)
  shader:send("u_blurStep", { 1 / width, 0 })
  g.draw(a)
  g.setCanvas(a)
  shader:send("u_blurStep", { 0, 1 / height })
  g.draw(b)
  g.pop()
  return a, 3
end

--- Combina los buffers y presenta el resultado en la pantalla.
function Deferred:present(opts)
  opts = opts or {}
  local c = self.canvases
  local shader = self.shaders.combine

  love.graphics.push("all")
  love.graphics.setCanvas()
  love.graphics.setShader(shader)
  love.graphics.setBlendMode("alpha")
  love.graphics.setColor(1, 1, 1, 1)

  shader:send("u_diffuseTex", c.diffuse)
  shader:send("u_normalTex", c.normal)
  shader:send("u_lightTex", c.light)
  shader:send("u_emissionTex", c.emission)
  shader:send("u_ambient", opts.ambient or { 0.05, 0.065, 0.12 })
  shader:send("u_exposure", opts.exposure or 1.0)
  shader:send("u_emissionIntensity", opts.emissionIntensity or 1.8)
  shader:send("u_vignette", opts.vignette or 0.55)
  shader:send("u_debugMode", opts.debugMode or 0)
  shader:send("u_canvasSize", { self.width, self.height })
  shader:send("u_bloomTex", opts.bloomTexture or c.emission)
  shader:send("u_bloomStrength", opts.bloomTexture and opts.bloom or 0)
  shader:send("u_radianceTex", opts.radianceTexture or c.light)
  shader:send("u_radianceStrength", opts.radianceTexture and opts.radianceStrength or 0)

  love.graphics.draw(c.diffuse, 0, 0)
  love.graphics.pop()
end

return Deferred
