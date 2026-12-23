-- Sistema unificado de VFX estilo Effekseer para EVOL Engine:
--   1) Reproductor de spritesheets exportados desde Effekseer (PNG grid cols x rows + quads cacheados)
--      o secuencias de imágenes, con rotación, escala, blend aditivo y luz diferida sincronizada.
--   2) Primitivas nativas estilo Effekseer:
--      - Ribbons (cintas/estelas luminosas dinámicas con grosor y alfa degradados)
--      - Rings (anillos energéticos animados con shaders/vfx_ring.glsl)
local evol = require("src.engine.evol")
local VfxEffek = {}
VfxEffek.__index = VfxEffek

local sheetCache = {}
local ringShader, whitePixel

local function ensureRingAssets()
  if not ringShader then
    ringShader = evol.graphics.newShader("shaders/vfx_ring.glsl")
  end
  if not whitePixel then
    local d = evol.image.newImageData(1, 1)
    d:setPixel(0, 0, 1, 1, 1, 1)
    whitePixel = evol.graphics.newImage(d)
    d:release()
  end
end

--- Carga y cachea un spritesheet exportado desde Effekseer (grid uniforme cols x rows).
-- opts: { cols = 5, rows = 5, count = cols*rows, fps = 30, blend = "add" }
function VfxEffek.loadSheet(pathOrImage, opts)
  opts = opts or {}
  local cols = assert(opts.cols and opts.cols >= 1 and opts.cols, "loadSheet requiere cols >= 1")
  local rows = assert(opts.rows and opts.rows >= 1 and opts.rows, "loadSheet requiere rows >= 1")
  local count = opts.count or (cols * rows)
  local key = type(pathOrImage) == "string" and (pathOrImage .. ":" .. cols .. "x" .. rows .. ":" .. count) or nil
  if key and sheetCache[key] then return sheetCache[key] end

  local img = type(pathOrImage) == "string" and evol.graphics.newImage(pathOrImage) or pathOrImage
  img:setFilter("linear", "linear")
  local iw, ih = img:getDimensions()
  local fw, fh = iw / cols, ih / rows
  local quads = {}
  for i = 0, count - 1 do
    local c = i % cols
    local r = math.floor(i / cols)
    quads[#quads + 1] = evol.graphics.newQuad(c * fw, r * fh, fw, fh, iw, ih)
  end
  local sheet = {
    image = img, quads = quads, fw = fw, fh = fh, count = #quads,
    fps = opts.fps or 24, blend = opts.blend or "add",
  }
  if key then sheetCache[key] = sheet end
  return sheet
end

--- Crea una instancia del gestor de VFX para una escena.
function VfxEffek.new()
  return setmetatable({
    time = 0,
    instances = {}, -- reproducciones de spritesheets / secuencias
    ribbons = {},   -- cintas / estelas activas
    rings = {},     -- anillos con shader vfx_ring.glsl
  }, VfxEffek)
end

--- Reproduce un spritesheet de Effekseer (o lista de imágenes `frames`) en (x, y).
function VfxEffek:playSheet(sheetOrFrames, x, y, opts)
  opts = opts or {}
  local isSheet = type(sheetOrFrames) == "table" and sheetOrFrames.quads ~= nil
  local count = isSheet and sheetOrFrames.count or #sheetOrFrames
  local fps = opts.fps or (isSheet and sheetOrFrames.fps) or 20
  local inst = {
    isSheet = isSheet,
    source = sheetOrFrames,
    count = count,
    x = x, y = y,
    rotation = opts.rotation or 0,
    scale = opts.scale or 1,
    blend = opts.blend or (isSheet and sheetOrFrames.blend) or "add",
    color = opts.color or { 1, 1, 1, 1 },
    fps = fps,
    loop = opts.loop == true,
    elapsed = 0,
    duration = count / math.max(1, fps),
  }
  self.instances[#self.instances + 1] = inst
  return inst
end

--- Crea una cinta luminosa (Ribbon) que sigue puntos añadidos con `ribbon:push(x, y)`.
function VfxEffek:newRibbon(opts)
  opts = opts or {}
  local r = {
    points = {},
    maxPoints = opts.maxPoints or 14,
    width = opts.width or 14,
    life = opts.life or 0.28,
    color = opts.color or { 1.0, 0.82, 0.36 },
    alive = true,
  }
  function r:push(x, y)
    local last = self.points[#self.points]
    if last then
      local dx, dy = x - last.x, y - last.y
      if dx * dx + dy * dy < 16 then return end
    end
    self.points[#self.points + 1] = { x = x, y = y, age = 0 }
    if #self.points > self.maxPoints then table.remove(self.points, 1) end
  end
  function r:finish() self.alive = false end
  self.ribbons[#self.ribbons + 1] = r
  return r
end

--- Lanza un anillo energético shaderizado (shaders/vfx_ring.glsl) en (x, y).
function VfxEffek:spawnRing(x, y, opts)
  opts = opts or {}
  ensureRingAssets()
  local ring = {
    x = x, y = y,
    radius = opts.radius or 140,
    duration = opts.duration or 0.45,
    elapsed = 0,
    thickness = opts.thickness or 0.20,
    aspect = opts.aspect or 0.80, -- proporción vertical para vista cenital
    color = opts.color or { 0.28, 0.88, 1.0, 0.95 },
  }
  self.rings[#self.rings + 1] = ring
  return ring
end

function VfxEffek:update(dt)
  dt = math.min(dt or 0, 0.05)
  self.time = self.time + dt

  for i = #self.instances, 1, -1 do
    local inst = self.instances[i]
    inst.elapsed = inst.elapsed + dt
    if not inst.loop and inst.elapsed >= inst.duration then
      table.remove(self.instances, i)
    end
  end

  for i = #self.ribbons, 1, -1 do
    local r = self.ribbons[i]
    for j = #r.points, 1, -1 do
      r.points[j].age = r.points[j].age + dt
      if r.points[j].age >= r.life then table.remove(r.points, j) end
    end
    if not r.alive and #r.points == 0 then
      table.remove(self.ribbons, i)
    end
  end

  for i = #self.rings, 1, -1 do
    local ring = self.rings[i]
    ring.elapsed = ring.elapsed + dt
    if ring.elapsed >= ring.duration then
      table.remove(self.rings, i)
    end
  end
end

function VfxEffek:draw(camera)
  local g = evol.graphics
  local z = camera and camera.zoom or 1
  local function toScr(x, y)
    if camera then return camera:toScreen(x, y) end
    return x, y
  end

  g.push("all")

  -- 1. Anillos shaderizados (vfx_ring.glsl)
  if #self.rings > 0 then
    ensureRingAssets()
    g.setBlendMode("add")
    g.setShader(ringShader)
    for _, ring in ipairs(self.rings) do
      local sx, sy = toScr(ring.x, ring.y)
      local rw = ring.radius * 2 * z
      local rh = rw * ring.aspect
      local prog = math.min(1, ring.elapsed / math.max(0.001, ring.duration))
      ringShader:send("u_time", self.time)
      ringShader:send("u_progress", prog)
      ringShader:send("u_thickness", ring.thickness)
      g.setColor(ring.color[1], ring.color[2], ring.color[3], ring.color[4] or 1)
      g.draw(whitePixel, sx - rw * 0.5, sy - rh * 0.5, 0, rw, rh)
    end
    g.setShader()
  end

  -- 2. Cintas / Estelas (Ribbons)
  g.setBlendMode("add")
  for _, r in ipairs(self.ribbons) do
    local pts = r.points
    if #pts >= 2 then
      for i = 1, #pts - 1 do
        local p1, p2 = pts[i], pts[i + 1]
        local t1 = 1 - math.min(1, p1.age / r.life)
        local t2 = 1 - math.min(1, p2.age / r.life)
        local alpha = (t1 + t2) * 0.5
        if alpha > 0.02 then
          local x1, y1 = toScr(p1.x, p1.y)
          local x2, y2 = toScr(p2.x, p2.y)
          local w = math.max(1.2, r.width * alpha * z)
          g.setLineWidth(w)
          g.setColor(r.color[1], r.color[2], r.color[3], alpha * 0.42)
          g.line(x1, y1, x2, y2)
          g.setLineWidth(math.max(1, w * 0.42))
          g.setColor(1, 1, 1, alpha * 0.72)
          g.line(x1, y1, x2, y2)
        end
      end
    end
  end

  -- 3. Spritesheets de Effekseer / Secuencias de frames
  for _, inst in ipairs(self.instances) do
    local idx = 1 + math.floor(inst.elapsed * inst.fps) % inst.count
    if not inst.loop then idx = math.min(inst.count, 1 + math.floor(inst.elapsed * inst.fps)) end
    local sx, sy = toScr(inst.x, inst.y)
    g.setBlendMode(inst.blend == "alpha" and "alpha" or "add")
    local c = inst.color
    g.setColor(c[1], c[2], c[3], c[4] or 1)
    if inst.isSheet then
      local s = inst.source
      g.draw(s.image, s.quads[idx], sx, sy, inst.rotation, inst.scale * z, inst.scale * z, s.fw * 0.5, s.fh * 0.5)
    else
      local img = inst.source[idx]
      if img then
        g.draw(img, sx, sy, inst.rotation, inst.scale * z, inst.scale * z, img:getWidth() * 0.5, img:getHeight() * 0.5)
      end
    end
  end

  g.pop()
end

function VfxEffek:clear()
  self.instances, self.ribbons, self.rings = {}, {}, {}
end

return VfxEffek
