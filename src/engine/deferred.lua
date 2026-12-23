-- Pipeline de iluminación 2-D diferida.
--
-- Pasada 1 (geometría): albedo -> diffuse, normales -> normal, emisión -> emission.
-- Pasada 2 (luces):     cada luz se acumula aditivamente en light (HDR).
-- Pasada 3 (escena):    diffuse * (ambiente + luz + radiancia) + emisión -> scene
--                       en espacio lineal HDR (shaders/scene_hdr.glsl).
-- Pasada 4 (posproceso): bloom multinivel, LUT, distorsión, ACES, viñeta y grano
--                       (src/engine/postfx.lua) -> pantalla. Las vistas de
--                       depuración (debugMode > 0) usan combine.glsl directamente.
local evol = require("src.engine.evol")
local DeferredShaders = require("shaders.deferred")
local PostFX = require("src.engine.postfx")

local Deferred = {}
Deferred.__index = Deferred
local MAX_OCCLUDERS = 12

local function newCanvas(width, height, format)
  local settings = {}
  if format then settings.format = format end
  local ok, canvas = pcall(evol.graphics.newCanvas, width, height, settings)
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
    bloomLevelsUsed = 1,
    shadowBoxes = {}, shadowOwners = {}, shadowHeights = {}, shadowDistances = {},
  }, Deferred)
  self.shaders = DeferredShaders.load()
  local postfxOk, postfx = pcall(PostFX.new, {
    bloomLevels = opts.bloomLevels,
    lut = opts.lut,
    lutMix = opts.lutMix,
  })
  self.postfx = postfxOk and postfx or nil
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
  local scene = newCanvas(width, height, hdr and "rgba16f" or "rgba8")
  if not scene then
    scene = newCanvas(width, height, "rgba8")
    hdr = false
  end
  assert(diffuse and normal and emission and light and scene, "No se pudieron crear los canvases del pipeline diferido")

  local previous = self.canvases
  self.width, self.height = width, height
  self.hdr = hdr
  self.bloomLevelsUsed = 1
  self.canvases = {
    diffuse = diffuse,
    normal = normal,
    emission = emission,
    light = light,
    scene = scene,
  }
  if self.postfx then self.postfx:resize(width, height, self.hdr) end
  if previous then
    for _, canvas in pairs(previous) do canvas:release() end
  end
end

function Deferred:getCanvas(name)
  return self.canvases[name]
end

--- Cambia la LUT global del posproceso (nil la desactiva). La imagen es
-- propiedad de quien llama; `Deferred` no la libera.
function Deferred:setLUT(lut, mix)
  if self.postfx then self.postfx:setLUT(lut, mix) end
end

--- Libera canvases, shaders y recursos del posproceso.
function Deferred:release()
  for _, canvas in pairs(self.canvases) do canvas:release() end
  if self.postfx then self.postfx:release() end
  for _, shader in pairs(self.shaders) do shader:release() end
  self.canvases, self.postfx, self.shaders = {}, nil, {}
end

function Deferred:renderOwners(camera, draw)
  local c, g = self.canvases, evol.graphics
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

  evol.graphics.push("all")
  evol.graphics.setShader(nil)
  evol.graphics.setColor(1, 1, 1, 1)

  -- 1a. Albedo / color base.
  evol.graphics.setCanvas(c.diffuse)
  evol.graphics.setBlendMode("alpha")
  evol.graphics.clear(0.015, 0.018, 0.028, 1)
  camera:attach()
  drawDiffuse()
  camera:detach()

  -- 1b. Normales (fondo plano: 0.5, 0.5, 1.0).
  evol.graphics.setCanvas(c.normal)
  evol.graphics.setBlendMode("alpha")
  evol.graphics.clear(0.5, 0.5, 1.0, 1)
  camera:attach()
  drawNormal()
  camera:detach()

  -- 1c. Emisión (aditiva: los píxeles negros de las texturas de emisión no tapan
  -- los halos ni las luces de otros sprites).
  evol.graphics.setCanvas(c.emission)
  evol.graphics.setBlendMode("add")
  evol.graphics.clear(0.0, 0.0, 0.0, 0.0)
  camera:attach()
  drawEmission()
  camera:detach()

  evol.graphics.setCanvas()
  evol.graphics.pop()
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

  evol.graphics.push("all")
  evol.graphics.setCanvas(c.light)
  evol.graphics.clear(0.0, 0.0, 0.0, 0.0)
  evol.graphics.setBlendMode("add", "premultiplied")
  evol.graphics.setShader(shader)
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
    evol.graphics.setColor(1, 1, 1, 1)
    evol.graphics.rectangle("fill", l.x - l.radius, l.y - l.radius, l.radius * 2, l.radius * 2)
  end
  camera:detach()

  evol.graphics.setCanvas()
  evol.graphics.pop()
  return shadowPairs, omittedPairs
end

--- Compone la escena lineal HDR (albedo * (ambiente + luz + radiancia) + emisión)
-- en el canvas `scene`. Es la entrada de la cadena de bloom y del pase final.
function Deferred:composeScene(opts)
  opts = opts or {}
  local c, shader = self.canvases, self.shaders.scene
  local g = evol.graphics
  g.push("all")
  g.setCanvas(c.scene)
  g.setBlendMode("replace", "premultiplied")
  g.setColor(1, 1, 1, 1)
  g.setShader(shader)
  shader:send("u_diffuseTex", c.diffuse)
  shader:send("u_lightTex", c.light)
  shader:send("u_emissionTex", c.emission)
  shader:send("u_ambient", opts.ambient or { 0.05, 0.065, 0.12 })
  shader:send("u_emissionIntensity", opts.emissionIntensity or 1.8)
  shader:send("u_canvasSize", { self.width, self.height })
  shader:send("u_radianceTex", opts.radianceTexture or c.light)
  shader:send("u_radianceStrength", opts.radianceTexture and (opts.radianceStrength or 0) or 0)
  g.draw(c.diffuse)
  g.pop()
end

--- Pirámide de bloom multinivel sobre el canvas `scene`.
-- Devuelve (canvas de bloom, número de pases, niveles usados).
function Deferred:renderBloom(frame)
  frame = frame or {}
  local strength = frame.bloom or 0
  self.bloomLevelsUsed = 1
  if strength <= 0 or not self.postfx or self.postfx.levels == 0 or (frame.debugMode or 0) ~= 0 then
    return nil, 0, 0
  end
  local bloom, calls, levels = self.postfx:renderBloom(self.canvases.scene, {
    levels = frame.bloomLevels or self.postfx.levels,
    threshold = frame.bloomThreshold ~= nil and frame.bloomThreshold or 0.65,
    softness = frame.bloomSoftness ~= nil and frame.bloomSoftness or 0.2,
  })
  self.bloomLevelsUsed = levels or 1
  return bloom, calls, levels or 0
end

--- Dibuja el buffer de distorsión de pantalla para este fotograma.
-- `draw` recibe la transformación de cámara activa (si se pasa) y debe dibujar
-- desplazamientos en píxeles: canal r = x, canal g = y, con mezcla aditiva.
function Deferred:renderDistortion(camera, draw)
  if not self.postfx or not draw then return false end
  return self.postfx:renderDistortion(camera, draw)
end

--- Combina los buffers y presenta el resultado en la pantalla.
function Deferred:present(opts)
  opts = opts or {}
  local c = self.canvases
  local g = evol.graphics
  local debugMode = opts.debugMode or 0

  -- Vistas de depuración (F2) o respaldo sin PostFX: ruta directa clásica.
  if debugMode > 0 or not self.postfx then
    local shader = self.shaders.combine
    g.push("all")
    if opts.target then g.setCanvas(opts.target) else g.setCanvas() end
    g.setShader(shader)
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, 1)
    shader:send("u_diffuseTex", c.diffuse)
    shader:send("u_normalTex", c.normal)
    shader:send("u_lightTex", c.light)
    shader:send("u_emissionTex", c.emission)
    shader:send("u_ambient", opts.ambient or { 0.05, 0.065, 0.12 })
    shader:send("u_exposure", opts.exposure or 1.0)
    shader:send("u_emissionIntensity", opts.emissionIntensity or 1.8)
    shader:send("u_vignette", opts.vignette or 0.55)
    shader:send("u_debugMode", debugMode)
    shader:send("u_canvasSize", { self.width, self.height })
    shader:send("u_bloomTex", opts.bloomTexture or c.emission)
    shader:send("u_bloomStrength", opts.bloomTexture and opts.bloom or 0)
    shader:send("u_radianceTex", opts.radianceTexture or c.light)
    shader:send("u_radianceStrength", opts.radianceTexture and opts.radianceStrength or 0)
    g.draw(c.diffuse, 0, 0)
    g.pop()
    return
  end

  self.postfx:present(c.scene, opts.bloomTexture, self.bloomLevelsUsed, {
    target = opts.target,
    exposure = opts.exposure or 1.0,
    bloom = opts.bloomTexture and (opts.bloom or 0) or 0,
    lut = opts.lut,
    lutMix = opts.lutMix,
    vignette = opts.vignette ~= nil and opts.vignette or 0.30,
    grain = opts.grain or 0,
    aberration = opts.aberration or 0,
    distortion = opts.distortion == true,
    dof = opts.dof or 0,
    time = opts.time,
  })
end

Deferred.makeLUT = PostFX.makeLUT

return Deferred
