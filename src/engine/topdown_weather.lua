-- Efectos ambientales ligeros para vista cenital (LÖVE 11.x).
-- local fx = cenital.new("niebla")
-- fx:update(dt, camX, camY)      fx:draw(jugadorX, jugadorY)  -- coords. de pantalla
local evol = require("src.engine.evol")
local G = evol.graphics
local floor, sin, pi = math.floor, math.sin, math.pi
local noiseRandom = evol.math.newRandomGenerator(437)
local C = {}
local cache = {}

local function suave(t) return t * t * (3 - 2 * t) end

-- Textura generada UNA vez: fn(x, y) devuelve la opacidad (0..1) de cada píxel
local function textura(nombre, w, h, fn, wrap)
  if not cache[nombre] then
    local d = evol.image.newImageData(w, h)
    d:mapPixel(function(x, y) return 1, 1, 1, math.max(0, math.min(1, fn(x, y))) end)
    local img = G.newImage(d)
    d:release()
    img:setFilter("linear", "linear")
    img:setWrap(wrap or "clamp", wrap or "clamp")
    cache[nombre] = img
  end
  return cache[nombre]
end

-- Ruido que encaja consigo mismo (128x128): se repite sin costuras
local function ruido()
  if cache.ruido then return cache.ruido end
  local capas = {}
  for _, n in ipairs({ 4, 8, 16, 32 }) do
    local t = {}
    for i = 0, n * n - 1 do t[i] = noiseRandom:random() end
    capas[#capas + 1] = { n = n, t = t }
  end
  return textura("ruido", 128, 128, function(x, y)
    local s, amp = 0, 0.53
    for _, c in ipairs(capas) do
      local n, t = c.n, c.t
      local fx, fy = x * n / 128, y * n / 128
      local ix, iy = floor(fx), floor(fy)
      local u, v = suave(fx - ix), suave(fy - iy)
      local jx, jy = (ix + 1) % n, (iy + 1) % n
      local a = t[iy * n + ix] * (1 - u) + t[iy * n + jx] * u
      local b = t[jy * n + ix] * (1 - u) + t[jy * n + jx] * u
      s = s + amp * (a * (1 - v) + b * v)
      amp = amp * 0.5
    end
    return (s - 0.3) * 2.2
  end, "repeat")
end

-- Una capa a pantalla completa = 1 sola llamada de dibujo
local function capa(f, img, ox, oy, escala, r, g, b, a)
  local w, h = f.width, f.height
  local q = cache.quad or G.newQuad(0, 0, 1, 1, 128, 128)
  cache.quad = q
  q:setViewport(ox / escala, oy / escala, w / escala, h / escala, 128, 128)
  G.setColor(r, g, b, a)
  G.draw(img, q, 0, 0, 0, escala, escala)
end

-- Círculo de visión: el borde opaco de la textura se estira (wrap "clamp")
local function vision(f, px, py, radio, r, g, b, a)
  local img = textura("vision", 128, 128, function(x, y)
    local d = math.sqrt((x - 63.5) ^ 2 + (y - 63.5) ^ 2) / 63
    return suave(math.max(0, math.min(1, (d - 0.3) / 0.7)))
  end)
  local w, h = f.width, f.height
  local e = radio / 64
  local q = cache.qv or G.newQuad(0, 0, 1, 1, 128, 128)
  cache.qv = q
  q:setViewport(64 - px / e, 64 - py / e, w / e, h / e, 128, 128)
  G.setColor(r, g, b, a)
  G.draw(img, q, 0, 0, 0, e, e)
end

-- Sistema de partículas sobre SpriteBatch: todas en 1 llamada
local function particulas(f, img, n)
  local w, h = f.width, f.height
  f.lote = G.newSpriteBatch(img, n, "stream")
  f.p = {}
  for i = 1, n do
    f.p[i] = { x = f.rng:random() * w, y = f.rng:random() * h, t = f.rng:random(), v = 0.6 + f.rng:random() * 0.8, a = f.rng:random() * 2 * pi }
  end
end

local function disco(nombre, tam)
  local m = (tam - 1) / 2
  return textura(nombre, tam, tam, function(x, y)
    return (1 - math.sqrt((x - m) ^ 2 + (y - m) ^ 2) / m) * 2
  end)
end

local efectos = {}

function efectos.niebla(f)
  f.img = ruido()
  function f:draw(px, py)
    capa(self, self.img, self.cx + self.t * 12, self.cy + self.t * 5, 5, 0.85, 0.89, 0.93, 0.55)
    capa(self, self.img, self.cx - self.t * 8, self.cy + self.t * 9, 9, 0.80, 0.85, 0.92, 0.45)
    if px then vision(self, px, py, 300, 0.78, 0.82, 0.88, 0.45) end
  end
end

function efectos.sombras(f)
  f.img = ruido()
  function f:draw()
    capa(self, self.img, self.cx + self.t * 25, self.cy + self.t * 10, 8, 0.02, 0.05, 0.15, 0.5)
  end
end

function efectos.noche(f)
  function f:draw(px, py)
    local parpadeo = 1 + 0.02 * sin(self.t * 13)
    if px and py then vision(self, px, py, 190 * parpadeo, 0.02, 0.03, 0.10, 0.92) end
  end
end

function efectos.lluvia(f)
  local gota = textura("gota", 4, 16, function(_, y) return y / 15 end)
  local onda = textura("onda", 32, 32, function(x, y)
    local d = math.sqrt((x - 15.5) ^ 2 + (y - 15.5) ^ 2)
    return 1 - math.abs(d - 13) / 1.8
  end)
  particulas(f, gota, 220)
  f.ondas = G.newSpriteBatch(onda, 220, "stream")
  function f:draw()
    G.setColor(0.05, 0.10, 0.25, 0.30)
    G.rectangle("fill", 0, 0, self.width, self.height)
    self.lote:clear(); self.ondas:clear()
    for _, p in ipairs(self.p) do
      if p.t < 0.6 then            -- cayendo hacia el suelo
        local alto = (0.6 - p.t) * 130
        self.lote:setColor(0.8, 0.88, 1, 0.7)
        self.lote:add(p.x + alto * 0.25, p.y - alto, 0.24, 0.7, 1.4, 2, 16)
      else                         -- salpicadura: anillo que crece
        local k = (p.t - 0.6) / 0.4
        self.ondas:setColor(0.85, 0.93, 1, 0.7 * (1 - k))
        self.ondas:add(p.x, p.y, 0, 0.1 + k * 0.6, 0.1 + k * 0.6, 16, 16)
      end
    end
    G.setColor(1, 1, 1)
    G.draw(self.ondas); G.draw(self.lote)
  end
  function f:mover(p, dt)
    p.t = p.t + dt * 1.4 * p.v
    if p.t >= 1 then p.t, p.x, p.y = 0, self.rng:random() * self.width, self.rng:random() * self.height end
  end
end

function efectos.nieve(f)
  particulas(f, disco("copo", 16), 260)
  function f:mover(p, dt)
    p.x = (p.x + (20 + sin(self.t * 2 + p.a) * 25) * dt) % self.width
    p.y = (p.y + 40 * p.v * dt) % self.height
  end
  function f:draw()
    G.setColor(0.75, 0.83, 1, 0.18)
    G.rectangle("fill", 0, 0, self.width, self.height)
    self.lote:clear()
    for _, p in ipairs(self.p) do
      local s = 0.2 + (p.v - 0.6) * 0.6
      self.lote:add(p.x, p.y, 0, s, s, 8, 8)
    end
    G.setColor(1, 1, 1, 0.95)
    G.draw(self.lote)
  end
end

function efectos.arena(f)
  f.img = ruido()
  particulas(f, textura("veta", 32, 4, function(x) return x / 31 end), 160)
  function f:mover(p, dt)
    p.x = (p.x + 420 * p.v * dt) % self.width
    p.y = (p.y + (60 + sin(self.t * 4 + p.a) * 30) * dt) % self.height
  end
  function f:draw()
    capa(self, self.img, self.cx - self.t * 150, self.cy - self.t * 25, 6, 0.85, 0.66, 0.38, 0.55)
    self.lote:clear()
    for _, p in ipairs(self.p) do self.lote:add(p.x, p.y, 0.14, p.v, 0.6, 16, 2) end
    G.setColor(1, 0.90, 0.65, 0.8)
    G.draw(self.lote)
  end
end

function efectos.hojas(f)
  particulas(f, textura("hoja", 16, 8, function(x, y)
    return (1 - ((x - 7.5) / 8) ^ 2 - ((y - 3.5) / 3.5) ^ 2) * 4
  end), 70)
  local colores = { { 0.95, 0.55, 0.12 }, { 0.82, 0.24, 0.12 }, { 0.98, 0.78, 0.20 } }
  function f:mover(p, dt)
    p.a = p.a + dt * 2 * p.v
    p.x = (p.x + (45 + sin(p.a) * 40) * p.v * dt) % self.width
    p.y = (p.y + (18 + sin(p.a * 0.7) * 30) * dt) % self.height
  end
  local function pintar(self, dx, dy, sombra)
    self.lote:clear()
    for i, p in ipairs(self.p) do
      local c = colores[i % 3 + 1]
      if sombra then self.lote:setColor(0, 0, 0, 0.25)
      else self.lote:setColor(c[1], c[2], c[3], 1) end
      self.lote:add(p.x + dx, p.y + dy, p.a, p.v, p.v * (0.4 + 0.6 * math.abs(sin(p.a * 2))), 8, 4)
    end
    G.setColor(1, 1, 1)
    G.draw(self.lote)
  end
  function f:draw()
    pintar(self, 14, 22, true)    -- sombra en el suelo: da sensación de altura
    pintar(self, 0, 0)
  end
end

C.nombres = { "niebla", "sombras", "lluvia", "nieve", "arena", "hojas", "noche" }

function C.new(nombre, width, height, seed)
  local f = { t = 0, cx = 0, cy = 0, width = width, height = height,
    alpha = 0, targetAlpha = 1, fadeSpeed = 0.85,
    rng = evol.math.newRandomGenerator(seed or 5) }
  function f:setEnabled(on)
    self.targetAlpha = on and 1 or 0
  end
  function f:isGone()
    return self.targetAlpha == 0 and self.alpha <= 0.001
  end
  function f:resize(w, h)
    for _, p in ipairs(self.p or {}) do
      p.x, p.y = p.x * w / self.width, p.y * h / self.height
    end
    self.width, self.height = w, h
  end
  function f:release()
    if self.lote then self.lote:release() end
    if self.ondas then self.ondas:release() end
    if self._fadeCanvas then self._fadeCanvas:release(); self._fadeCanvas = nil end
  end
  assert(efectos[nombre], "efecto desconocido: " .. tostring(nombre))(f)
  local rawDraw = f.draw
  function f:draw(px, py)
    local a = suave(math.max(0, math.min(1, self.alpha)))
    if a <= 0.001 then return end
    if a >= 0.999 then
      rawDraw(self, px, py)
      return
    end
    if not self._fadeCanvas or self._fadeCanvas:getWidth() ~= self.width or self._fadeCanvas:getHeight() ~= self.height then
      if self._fadeCanvas then self._fadeCanvas:release() end
      self._fadeCanvas = G.newCanvas(self.width, self.height)
    end
    local prevCanvas = G.getCanvas()
    G.push("all")
    G.setCanvas(self._fadeCanvas)
    G.clear(0, 0, 0, 0)
    rawDraw(self, px, py)
    G.pop()
    G.setCanvas(prevCanvas)
    G.push("all")
    G.setColor(1, 1, 1, a)
    G.draw(self._fadeCanvas, 0, 0)
    G.pop()
  end
  function f:update(dt, camX, camY, wind)
    camX, camY = camX or 0, camY or 0
    if not self.placed then
      self.cx, self.cy, self.placed = camX, camY, true
    end
    local diff = self.targetAlpha - self.alpha
    if math.abs(diff) > 0.0001 then
      local step = self.fadeSpeed * (dt or 0)
      if math.abs(diff) <= step then self.alpha = self.targetAlpha
      else self.alpha = self.alpha + (diff > 0 and step or -step) end
    end
    local dx, dy = camX - self.cx, camY - self.cy
    self.t, self.cx, self.cy = self.t + dt, camX, camY
    if self.p then
      for _, p in ipairs(self.p) do
        p.x, p.y = (p.x - dx + (wind or 0) * dt * 0.35) % self.width, (p.y - dy) % self.height
        self:mover(p, dt)
      end
    end
  end
  return f
end

return C
