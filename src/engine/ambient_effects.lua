-- Efectos ambientales 2D. Lua (5.1+ / LuaJIT), dibujo con evol.graphics.
-- local fx = efectos.lluvia({ ancho = 960, alto = 540 })
-- fx:update(dt, viento)   fx:draw(evol.graphics)
local evol = require("src.engine.evol")
local sin, pi = math.sin, math.pi
local random = evol.math.newRandomGenerator(741)
local function rand(n) return n and random:random(n) or random:random() end
local E = {}

local function rnd(a, b) return a + (b - a) * rand() end

local function base(opts, defaults)
  local f = { ancho = 960, alto = 540, t = 0, p = {} }
  for k, v in pairs(defaults) do f[k] = v end
  for k, v in pairs(opts or {}) do f[k] = v end
  return f
end

-- Brillo suave: círculos concéntricos muy transparentes
local function halo(G, x, y, r, cr, cg, cb, a)
  for i = 6, 1, -1 do
    G.setColor(cr, cg, cb, a / 6)
    G.circle("fill", x, y, r * i / 6)
  end
end

-- Degradado vertical para teñir la escena según el clima
local function velo(G, ancho, alto, arriba, abajo)
  for i = 0, 35 do
    local k = i / 35
    G.setColor(arriba[1] + (abajo[1] - arriba[1]) * k, arriba[2] + (abajo[2] - arriba[2]) * k,
               arriba[3] + (abajo[3] - arriba[3]) * k, arriba[4] + (abajo[4] - arriba[4]) * k)
    G.rectangle("fill", 0, i * alto / 36, ancho, alto / 36)
  end
end

-- Lluvia en capas de profundidad, con salpicaduras en suelo y plataformas
function E.lluvia(opts)
  local f = base(opts, { cantidad = 350, suelo = 516, plataformas = {}, gotas = {}, ondas = {} })
  local function nueva(d, y)
    d.z = rnd(0.35, 1)               -- profundidad: lejos = lenta y tenue
    d.x, d.y = rnd(0, f.ancho), y or rnd(-60, -10)
    return d
  end
  for i = 1, f.cantidad do f.p[i] = nueva({}, rnd(0, f.suelo)) end

  function f:update(dt, viento)
    self.viento = viento or 0
    for _, d in ipairs(self.p) do
      local antes = d.y
      d.y = d.y + 700 * d.z * dt
      d.x = (d.x + self.viento * d.z * dt) % self.ancho
      if d.z > 0.7 then                -- solo la capa cercana choca
        local golpe = d.y >= self.suelo and self.suelo
        for _, pl in ipairs(self.plataformas) do
          if antes < pl.y and d.y >= pl.y and (not golpe or pl.y < golpe) then
            local xGolpe = d.x - self.viento * d.z * dt * (d.y - pl.y) / (d.y - antes)
            if xGolpe >= pl.x and xGolpe <= pl.x + pl.w then golpe = pl.y end
          end
        end
        if golpe then
          for _ = 1, 2 do
            self.gotas[#self.gotas + 1] = { x = d.x, y = golpe, vx = rnd(-50, 50), vy = rnd(-110, -50), vida = 0.22 }
          end
          if rand() < 0.5 then self.ondas[#self.ondas + 1] = { x = d.x, y = golpe + 2, edad = 0 } end
          nueva(d)
        end
      elseif d.y > self.suelo then nueva(d) end
    end
    for i = #self.ondas, 1, -1 do
      local o = self.ondas[i]
      o.edad = o.edad + dt
      if o.edad > 0.45 then table.remove(self.ondas, i) end
    end
    for i = #self.gotas, 1, -1 do
      local g = self.gotas[i]
      g.vida = g.vida - dt
      g.vy = g.vy + 600 * dt
      g.x, g.y = g.x + g.vx * dt, g.y + g.vy * dt
      if g.vida <= 0 then table.remove(self.gotas, i) end
    end
  end

  function f:draw(G)
    velo(G, self.ancho, self.alto, { 0.07, 0.10, 0.20, 0.62 }, { 0.16, 0.24, 0.36, 0.22 })
    G.setLineWidth(1)
    for _, o in ipairs(self.ondas) do
      G.setColor(0.8, 0.9, 1, 0.7 * (1 - o.edad / 0.45))
      G.ellipse("line", o.x, o.y, 3 + o.edad * 30, 1 + o.edad * 6)
    end
    for _, d in ipairs(self.p) do
      local largo = 22 * d.z
      G.setColor(0.75, 0.83, 1, 0.25 + 0.45 * d.z)
      G.setLineWidth(d.z > 0.7 and 2 or 1)
      G.line(d.x, d.y, d.x - (self.viento or 0) * largo / 700, d.y - largo)
    end
    G.setColor(0.85, 0.92, 1, 0.8)
    for _, g in ipairs(self.gotas) do G.rectangle("fill", g.x, g.y, 2, 2) end
  end
  return f
end

function E.nieve(opts)
  local f = base(opts, { cantidad = 260, suelo = 516, plataformas = {}, manto = 0 })
  for i = 1, f.cantidad do
    f.p[i] = { x = rnd(0, f.ancho), y = rnd(0, f.alto), z = rnd(0.3, 1), fase = rnd(0, 2 * pi) }
  end
  function f:update(dt, viento)
    self.t = self.t + dt
    self.manto = math.min(1, self.manto + dt / 6)   -- la nieve cuaja poco a poco
    for _, c in ipairs(self.p) do
      c.y = c.y + 70 * c.z * dt
      c.x = (c.x + ((viento or 0) * 0.4 + sin(self.t * 1.5 + c.fase) * 25) * c.z * dt) % self.ancho
      if c.y > self.alto then c.y, c.x = -5, rnd(0, self.ancho) end
    end
  end
  function f:draw(G)
    velo(G, self.ancho, self.alto, { 0.45, 0.52, 0.70, 0.35 }, { 0.90, 0.93, 1.00, 0.22 })
    local function capa(x, y, w)
      local h = 7 * self.manto
      if h < 0.5 then return end
      G.setColor(0.95, 0.97, 1, 1)
      G.rectangle("fill", x, y - 2, w, h * 0.7)
      for i = 0, math.floor(w / 12) - 1 do
        G.circle("fill", x + 6 + i * 12, y + h * 0.4 - 1, h * (0.55 + 0.3 * sin(i * 2.7)))
      end
    end
    if not self.sinSuelo then capa(0, self.suelo, self.ancho) end
    for _, pl in ipairs(self.plataformas) do capa(pl.x, pl.y, pl.w) end
    for i, c in ipairs(self.p) do
      if i % 14 == 0 then
        halo(G, c.x, c.y, 5 + 7 * c.z, 1, 1, 1, 0.55)
      else
        G.setColor(1, 1, 1, 0.35 + 0.6 * c.z)
        G.circle("fill", c.x, c.y, 0.8 + 2.4 * c.z)
      end
    end
  end
  return f
end

-- Niebla baja: elipses muy transparentes superpuestas
function E.niebla(opts)
  local f = base(opts, { cantidad = 28, altura = 430, color = { 0.85, 0.89, 0.95 } })
  for i = 1, f.cantidad do
    f.p[i] = { x = (i - 1) * f.ancho / f.cantidad, y = f.altura + rnd(-20, 70),
               rx = rnd(100, 200), ry = rnd(30, 60), v = rnd(6, 20) }
  end
  function f:update(dt, viento)
    for _, n in ipairs(self.p) do
      n.x = (n.x + (n.v + (viento or 0) * 0.1) * dt) % self.ancho
    end
  end
  function f:draw(G)
    local c = self.color
    for _, n in ipairs(self.p) do
      for capa = 1, 6 do
        local k = 1.2 - capa * 0.16
        G.setColor(c[1], c[2], c[3], 0.028)
        for o = -1, 1 do G.ellipse("fill", n.x + o * self.ancho, n.y, n.rx * k, n.ry * k) end
      end
    end
  end
  return f
end

function E.hojas(opts)
  local f = base(opts, { cantidad = 45, suelo = 516 })
  local colores = { { 0.90, 0.45, 0.12 }, { 0.80, 0.22, 0.14 }, { 0.95, 0.72, 0.18 } }
  for i = 1, f.cantidad do
    f.p[i] = { x = rnd(0, f.ancho), y = rnd(0, f.suelo), a = rnd(0, 6), giro = rnd(-4, 4),
               s = rnd(4, 8), c = colores[rand(#colores)] }
  end
  function f:update(dt, viento)
    for _, h in ipairs(self.p) do
      h.a = h.a + h.giro * dt
      h.x = (h.x + ((viento or 0) * 0.6 + sin(h.a) * 45) * dt) % self.ancho
      h.y = h.y + (35 + 20 * sin(h.a * 2)) * dt
      if h.y > self.suelo then h.y = -10 end
    end
  end
  function f:draw(G)
    velo(G, self.ancho, self.alto, { 0.95, 0.45, 0.30, 0.16 }, { 1.00, 0.75, 0.30, 0.24 })
    for _, h in ipairs(self.p) do
      local s = h.s * 1.3
      local dx, dy = math.cos(h.a) * s, math.sin(h.a) * s
      local ancho = 0.2 + 0.4 * math.abs(sin(h.a * 1.7))   -- simula el giro en 3D
      G.setColor(h.c[1], h.c[2], h.c[3], 1)
      G.polygon("fill", h.x + dx, h.y + dy, h.x - dy * ancho, h.y + dx * ancho,
                        h.x - dx, h.y - dy, h.x + dy * ancho, h.y - dx * ancho)
      G.setColor(0.45, 0.18, 0.08, 0.8)
      G.setLineWidth(1)
      G.line(h.x - dx * 1.4, h.y - dy * 1.4, h.x + dx * 0.6, h.y + dy * 0.6)
    end
  end
  return f
end

-- Noche con luna, estrellas y faroles. Dibujar ANTES de las luciérnagas.
function E.noche(opts)
  local f = base(opts, { oscuridad = 1, luces = {} })
  for i = 1, 90 do
    f.p[i] = { x = rnd(0, f.ancho), y = rnd(0, f.alto * 0.45), fase = rnd(0, 2 * pi), r = rnd(0.6, 1.6) }
  end
  function f:update(dt) self.t = self.t + dt end
  function f:draw(G)
    local k = self.oscuridad
    velo(G, self.ancho, self.alto, { 0.02, 0.02, 0.13, 0.82 * k }, { 0.08, 0.10, 0.30, 0.58 * k })
    for _, e in ipairs(self.p) do
      G.setColor(1, 1, 0.92, k * (0.55 + 0.45 * sin(self.t * 2 + e.fase)))
      G.circle("fill", e.x, e.y, e.r)
    end
    G.setBlendMode("add")
    local lx, ly = self.ancho * 0.12, self.alto * 0.16
    halo(G, lx, ly, 90, 0.55, 0.65, 1, 0.35 * k)
    for _, l in ipairs(self.luces) do
      local parpadeo = 1 + 0.04 * sin(self.t * 11 + l.x)
      halo(G, l.x, l.y, (l.r or 90) * parpadeo, 1, 0.65, 0.25, 0.55 * k)
      halo(G, l.x, l.y, 14, 1, 0.9, 0.6, 0.9)
    end
    G.setBlendMode("alpha")
    G.setColor(0.96, 0.96, 0.88, k)
    G.circle("fill", lx, ly, 24)
    G.setColor(0.82, 0.83, 0.80, k)
    G.circle("fill", lx - 7, ly - 5, 6)
    G.circle("fill", lx + 8, ly + 7, 4)
  end
  return f
end

function E.luciernagas(opts)
  local f = base(opts, { cantidad = 35, arriba = 280, abajo = 505 })
  for i = 1, f.cantidad do
    f.p[i] = { x = rnd(0, f.ancho), y = rnd(f.arriba, f.abajo), fase = rnd(0, 2 * pi), v = rnd(0.5, 1.5) }
  end
  function f:update(dt)
    self.t = self.t + dt
    for _, l in ipairs(self.p) do
      l.x = (l.x + sin(self.t * l.v + l.fase) * 20 * dt) % self.ancho
      l.y = l.y + sin(self.t * l.v * 1.7 + l.fase * 2) * 14 * dt
      l.y = math.max(self.arriba, math.min(self.abajo, l.y))
    end
  end
  function f:draw(G)
    G.setBlendMode("add")
    for _, l in ipairs(self.p) do
      local brillo = 0.5 + 0.5 * sin(self.t * 2 * l.v + l.fase)
      halo(G, l.x, l.y, 22, 0.6, 1, 0.2, 0.45 * brillo)
      halo(G, l.x, l.y, 8, 0.85, 1, 0.4, 0.6 * brillo)
      G.setColor(1, 1, 0.7, brillo);          G.circle("fill", l.x, l.y, 2)
    end
    G.setBlendMode("alpha")
  end
  return f
end

-- Relámpagos: fx:golpe() fuerza uno; f.evento() sirve para lanzar el trueno
function E.rayo(opts)
  local f = base(opts, { suelo = 516, minimo = 3, maximo = 8, brillo = 0 })
  f.espera = rnd(f.minimo, f.maximo)
  function f:golpe()
    local x, y = rnd(self.ancho * 0.15, self.ancho * 0.85), 0
    self.p = { x, y }
    while y < self.suelo do
      y = math.min(self.suelo, y + rnd(20, 50))
      x = x + rnd(-28, 28)
      self.p[#self.p + 1] = x
      self.p[#self.p + 1] = y
    end
    self.ramas = {}
    for i = 5, #self.p - 6, 6 do
      local rx, ry, lado = self.p[i], self.p[i + 1], rand() < 0.5 and -1 or 1
      local rama = { rx, ry }
      for _ = 1, 3 do
        rx, ry = rx + lado * rnd(12, 34), ry + rnd(14, 34)
        rama[#rama + 1] = rx
        rama[#rama + 1] = ry
      end
      self.ramas[#self.ramas + 1] = rama
    end
    self.brillo, self.espera = 1, rnd(self.minimo, self.maximo)
    if self.evento then self.evento() end
  end
  function f:update(dt)
    self.espera = self.espera - dt
    self.brillo = math.max(0, self.brillo - dt * 3)
    if self.espera <= 0 then self:golpe() end
  end
  function f:draw(G)
    if self.brillo <= 0 then return end
    G.setColor(0.75, 0.78, 1, (self.destello or 0.22) * self.brillo)
    G.rectangle("fill", 0, 0, self.ancho, self.alto)
    G.setBlendMode("add")
    for _, capa in ipairs({ { 18, 0.12 }, { 9, 0.30 }, { 3, 1 } }) do
      G.setColor(0.65, 0.70, 1, capa[2] * self.brillo)
      G.setLineWidth(capa[1])
      G.line(self.p)
    end
    G.setColor(0.8, 0.85, 1, 0.7 * self.brillo)
    G.setLineWidth(1.5)
    for _, rama in ipairs(self.ramas) do G.line(rama) end
    halo(G, self.p[#self.p - 1], self.p[#self.p], 70, 0.7, 0.75, 1, 0.8 * self.brillo)
    G.setBlendMode("alpha")
  end
  return f
end

return E
