-- Posprocesado HDR del renderizador diferido.
--
-- Recoge y adapta las mejoras del prototipo motor_gfx:
--   * cadena de bloom multinivel (13 tomas abajo, tienda 3x3 arriba) sobre la
--     escena lineal HDR, con umbral de rodilla suave en la primera reducción;
--   * LUT de color 3D codificada en una tira 1024x32 generada por código;
--   * distorsión en espacio de pantalla (buffer de desplazamientos en píxeles);
--   * aberración cromática radial, viñeta con curva smoothstep y grano de film;
--   * exposición, tone mapping ACES y gamma en el pase final.
--
-- El pase de composición de la escena (scene_hdr.glsl) sigue viviendo en
-- Deferred; este módulo solo consume su canvas lineal.
local evol = require("src.engine.evol")
local PostFX = {}
PostFX.__index = PostFX

local lg = evol.graphics
local MAX_LEVELS = 6

local function newCanvas(w, h, format, filter)
  local ok, canvas = pcall(lg.newCanvas, math.max(1, w), math.max(1, h), { format = format, dpiscale = 1 })
  if not ok or not canvas then return nil end
  canvas:setFilter(filter or "linear", filter or "linear")
  canvas:setWrap("clamp", "clamp")
  return canvas
end

local function clamp01(v)
  if v < 0 then return 0 elseif v > 1 then return 1 else return v end
end

local function releaseCanvas(canvas)
  if canvas then canvas:release() end
end

function PostFX.new(opts)
  opts = opts or {}
  local self = setmetatable({
    width = 0, height = 0, hdr = false,
    maxLevels = math.max(1, math.min(opts.bloomLevels or MAX_LEVELS, MAX_LEVELS)),
    levels = 0,
    mips = {},
    lut = opts.lut,
    lutMix = opts.lutMix or 1.0,
  }, PostFX)
  self.shaders = {
    down = lg.newShader("shaders/postfx_down.glsl"),
    up = lg.newShader("shaders/postfx_up.glsl"),
    final = lg.newShader("shaders/postfx_final.glsl"),
  }
  return self
end

function PostFX:resize(w, h, hdr)
  w, h = math.max(1, math.floor(w)), math.max(1, math.floor(h))
  hdr = hdr == true
  if self.width == w and self.height == h and self.hdr == hdr and self.distort then
    return
  end

  local format = hdr and "rgba16f" or "rgba8"
  local distort = newCanvas(w, h, format, "linear")

  local mips, mw, mh = {}, w, h
  for i = 1, self.maxLevels do
    mw, mh = math.max(1, math.floor(mw / 2)), math.max(1, math.floor(mh / 2))
    local mip = newCanvas(mw, mh, format, "linear")
    if not mip then break end
    mips[i] = mip
  end
  -- Si la GPU no pudo crear ni el primer nivel, la pirámide queda vacía y el
  -- bloom se desactiva sin afectar al resto de la composición. Si falla un nivel
  -- intermedio se conserva la pirámide parcial.
  if #mips == 0 then mips = {} end

  for _, mip in ipairs(self.mips) do releaseCanvas(mip) end
  releaseCanvas(self.distort)

  self.width, self.height, self.hdr = w, h, hdr
  self.distort = distort
  self.mips = mips
  self.levels = #mips
end

function PostFX:release()
  for _, mip in ipairs(self.mips) do releaseCanvas(mip) end
  releaseCanvas(self.distort)
  -- La LUT es propiedad de quien llama; aquí solo se suelta la referencia.
  for _, shader in pairs(self.shaders) do shader:release() end
  self.mips, self.distort, self.lut = {}, nil, nil
end

--- Cambia la LUT activa (nil la desactiva). `mix` queda en [0, 1].
function PostFX:setLUT(lut, mix)
  self.lut = lut
  if mix ~= nil then self.lutMix = clamp01(mix) end
end

--- Genera una LUT 1024x32 a partir de una función fn(r, g, b) -> r, g, b.
-- Los canales de entrada y salida están en [0, 1]. El resultado se aplica en
-- el pase final con `frame.lut` y `frame.lutMix` (o `postfx.lut` / `lutMix`).
-- La imagen creada pertenece a quien llama: libérala con `image:release()`.
function PostFX.makeLUT(fn)
  assert(type(fn) == "function", "PostFX.makeLUT necesita una función (r, g, b) -> r, g, b")
  local data = evol.image.newImageData(1024, 32)
  data:mapPixel(function(x, y)
    local r, g, b = fn((x % 32) / 31, y / 31, math.floor(x / 32) / 31)
    return clamp01(r), clamp01(g), clamp01(b), 1
  end)
  local image = lg.newImage(data)
  data:release()
  image:setFilter("linear", "linear")
  image:setWrap("clamp", "clamp")
  return image
end

--- Ejecuta la pirámide de bloom sobre `scene` (canvas lineal HDR).
-- opts.levels: número de niveles (<= maxLevels).
-- opts.threshold / opts.softness: umbral y rodilla suave de la primera pasada.
-- Devuelve: canvas de bloom (mip 1), número de pases y niveles usados.
function PostFX:renderBloom(scene, opts)
  opts = opts or {}
  local available = #self.mips
  if available == 0 then return nil, 0, 0 end
  local levels = math.max(1, math.min(math.floor(opts.levels or available), available))
  local threshold = opts.threshold or 0
  local softness = opts.softness or 0.2
  local g, down, up = lg, self.shaders.down, self.shaders.up

  g.push("all")
  g.setColor(1, 1, 1, 1)
  g.setBlendMode("replace", "premultiplied")
  g.setShader(down)
  local src = scene
  for i = 1, levels do
    local dst = self.mips[i]
    down:send("texel", { 1 / src:getWidth(), 1 / src:getHeight() })
    down:send("threshold", i == 1 and threshold or 0)
    down:send("softness", i == 1 and softness or 0)
    g.setCanvas(dst)
    g.draw(src, 0, 0, 0, dst:getWidth() / src:getWidth(), dst:getHeight() / src:getHeight())
    src = dst
  end

  g.setBlendMode("add", "premultiplied")
  g.setShader(up)
  for i = levels - 1, 1, -1 do
    local small, big = self.mips[i + 1], self.mips[i]
    up:send("texel", { 1 / small:getWidth(), 1 / small:getHeight() })
    g.setCanvas(big)
    g.draw(small, 0, 0, 0, big:getWidth() / small:getWidth(), big:getHeight() / small:getHeight())
  end
  g.pop()

  return self.mips[1], levels * 2 - 1, levels
end

--- Dibuja un campo de desplazamientos (r = x, g = y, en píxeles) en el canvas
-- de distorsión. `draw` se ejecuta con la transformación de la cámara activa;
-- los valores se suman con mezcla aditiva, como en el prototipo motor_gfx.
function PostFX:renderDistortion(camera, draw)
  if not draw or not self.distort then return false end
  local g = lg
  g.push("all")
  g.setCanvas(self.distort)
  g.clear(0, 0, 0, 0)
  g.origin()
  g.setScissor()
  g.setShader()
  g.setColor(1, 1, 1, 1)
  g.setBlendMode("add", "premultiplied")
  if camera and camera.attach then
    camera:attach()
    draw()
    camera:detach()
  else
    draw()
  end
  g.pop()
  return true
end

--- Pase final de posproceso hacia `opts.target` (por defecto, la pantalla).
-- Espera la escena lineal en `scene`; `bloomTexture` es el resultado de
-- renderBloom y `bloomLevels` el número de niveles usados.
function PostFX:present(scene, bloomTexture, bloomLevels, opts)
  opts = opts or {}
  local g, f = lg, self.shaders.final
  local bloom = opts.bloom or 0
  if not bloomTexture then bloom = 0 end
  local lut = opts.lut or self.lut
  local lutMix = opts.lutMix
  if lutMix == nil then lutMix = lut and (self.lutMix or 1) or 0 end
  local vignette = opts.vignette or 0
  local time = opts.time
  if time == nil then time = evol.timer.getTime() end
  time = time % 64

  g.push("all")
  if opts.target then g.setCanvas(opts.target) else g.setCanvas() end
  g.setBlendMode("replace", "premultiplied")
  g.setColor(1, 1, 1, 1)
  g.setShader(f)
  f:send("bloomTex", bloomTexture or scene)
  f:send("distortTex", self.distort or scene)
  f:send("lutTex", lut or scene)
  f:send("resolution", { self.width, self.height })
  f:send("bloomStrength", bloom)
  f:send("bloomLevels", math.max(1, bloomLevels or 1))
  f:send("exposure", opts.exposure or 1.0)
  f:send("lutMix", lut and lutMix or 0)
  f:send("vignette", vignette)
  f:send("grain", opts.grain or 0)
  f:send("aberration", opts.aberration or 0)
  f:send("useDistort", (opts.distortion and self.distort) and 1 or 0)
  f:send("dofStrength", opts.dof or 0)
  f:send("time", time)
  g.draw(scene)
  g.pop()
end

PostFX.MAX_LEVELS = MAX_LEVELS

return PostFX
