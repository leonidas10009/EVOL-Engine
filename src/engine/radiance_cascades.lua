-- Iluminación global 2D (LÖVE 11.x): campo de distancias (Jump Flood),
-- trazado de rayos con Radiance Cascades y rebote de luz.
local evol = require("src.engine.evol")
local G = evol.graphics
local M = {}
M.__index = M

local PREPARAR = [[
uniform Image muros, luces, luzAnterior;
uniform vec2 tam;
uniform float rebote;
// Reproyección del historial: x = escala relativa de zoom, yz = desplazamiento
// en píxeles del campo entre la cámara anterior y la actual.
uniform vec3 reproyectar;
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  vec2 uv = p / tam;
  vec4 e = Texel(luces, uv);
  if (e.a > 0.5) return vec4(e.rgb, 1.0);
  vec4 m = Texel(muros, uv);
  if (m.a < 0.5) return vec4(0.0);
  // Rebote: el muro refleja la luz que le llegaba desde fuera en el fotograma anterior
  vec3 suma = vec3(0.0);
  float n = 0.0;
  for (int i = 0; i < 8; i++) {
    float a = float(i) * 0.785398;
    for (int k = 1; k <= 3; k++) {
      vec2 q = uv + vec2(cos(a), sin(a)) * float(k) * 3.0 / tam;
      if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) continue;
      if (Texel(muros, q).a < 0.5 && Texel(luces, q).a < 0.5) {
        vec2 prev = (q * tam * reproyectar.x + reproyectar.yz) / tam;
        if (prev.x >= 0.0 && prev.y >= 0.0 && prev.x <= 1.0 && prev.y <= 1.0) {
          suma += Texel(luzAnterior, prev).rgb;
        }
        n += 1.0;
        break;
      }
    }
  }
  return vec4(m.rgb * suma / max(n, 1.0) * rebote, 1.0);
}
]]

local SEMILLA = [[
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  return Texel(t, tc).a > 0.5 ? vec4(p, 0.0, 1.0) : vec4(-1.0, -1.0, 0.0, 1.0);
}
]]

local SALTO = [[
uniform vec2 tam;
uniform float paso;
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  vec2 mejor = vec2(-1.0);
  float d = 1.0e9;
  for (int y = -1; y <= 1; y++)
  for (int x = -1; x <= 1; x++) {
    vec2 q = p + vec2(float(x), float(y)) * paso;
    if (q.x < 0.0 || q.y < 0.0 || q.x >= tam.x || q.y >= tam.y) continue;
    vec2 s = Texel(t, q / tam).xy;
    if (s.x >= 0.0 && distance(s, p) < d) { d = distance(s, p); mejor = s; }
  }
  return vec4(mejor, 0.0, 1.0);
}
]]

local DISTANCIA = [[
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  vec2 s = Texel(t, tc).xy;
  float d = s.x < 0.0 ? 10000.0 : distance(s, p);
  return vec4(d, 0.0, 0.0, 1.0);
}
]]

local CASCADA = [[
uniform Image escena, campo, superior;
uniform vec2 tam;
uniform float nivel, niveles;
uniform vec3 cielo;

vec4 trazar(vec2 origen, vec2 dir, float desde, float hasta) {
  float d = desde;
  for (int i = 0; i < 48; i++) {
    vec2 q = origen + dir * d;
    if (q.x < 0.0 || q.y < 0.0 || q.x >= tam.x || q.y >= tam.y) break;
    float libre = Texel(campo, q / tam).r;
    if (libre < 0.75) return vec4(Texel(escena, q / tam).rgb, 1.0);
    d += max(libre * 0.8, 0.5);
    if (d >= hasta) break;
  }
  return vec4(0.0);
}

vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  float lado = pow(2.0, nivel + 1.0);          // bloques de dirección por eje
  vec2 bloque = tam / lado;                    // sondas dentro de cada bloque
  vec2 idx = floor(p / bloque);
  vec2 sonda = mod(p, bloque);
  float dir = idx.x + idx.y * lado;
  float rayos = lado * lado;
  float ang = (dir + 0.5) / rayos * 6.2831853;
  vec2 origen = sonda * lado;
  float base = 2.0;
  float desde = base * (pow(4.0, nivel) - 1.0) / 3.0;
  float hasta = base * (pow(4.0, nivel + 1.0) - 1.0) / 3.0;

  vec4 r = trazar(origen, vec2(cos(ang), sin(ang)), desde, hasta);
  if (r.a > 0.5) return r;
  if (nivel >= niveles - 1.0) return vec4(cielo, 1.0);

  // El rayo no chocó: continuar con las 4 direcciones hijas de la cascada superior
  float lado2 = lado * 2.0;
  vec2 bloque2 = tam / lado2;
  vec3 suma = vec3(0.0);
  for (int k = 0; k < 4; k++) {
    float hijo = dir * 4.0 + float(k);
    vec2 i2 = vec2(mod(hijo, lado2), floor(hijo / lado2));
    vec2 q = clamp(origen / lado2, vec2(0.5), bloque2 - 0.5);
    suma += Texel(superior, (i2 * bloque2 + q) / tam).rgb;
  }
  return vec4(suma * 0.25, 1.0);
}
]]

local RECOGER = [[
uniform Image cascada;
uniform vec2 tam;
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  vec2 bloque = tam / 2.0;
  vec2 q = clamp(p / 2.0, vec2(0.5), bloque - 0.5);
  vec3 s = vec3(0.0);
  for (int y = 0; y < 2; y++)
  for (int x = 0; x < 2; x++)
    s += Texel(cascada, (vec2(float(x), float(y)) * bloque + q) / tam).rgb;
  return vec4(s * 0.25, 1.0);
}
]]

local COMPONER = [[
uniform Image suelo, escena, luz, muros;
uniform float exposicion, ambiente, fuerza;
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) {
  vec4 e = Texel(escena, tc);
  vec3 col;
  if (e.a > 0.5) {
    col = e.rgb + Texel(muros, tc).rgb * ambiente;
  } else {
    // resplandor (bloom) barato a partir de los emisores cercanos
    vec3 brillo = vec3(0.0);
    for (int i = 0; i < 12; i++) {
      float a = float(i) * 0.5236;
      vec2 dir = vec2(cos(a) * 0.5625, sin(a));
      brillo += Texel(escena, tc + dir * 0.012).rgb + Texel(escena, tc + dir * 0.025).rgb * 0.5;
    }
    col = Texel(suelo, tc).rgb * (Texel(luz, tc).rgb * fuerza + ambiente) + max(brillo / 18.0 - 0.3, 0.0) * 0.15;
  }
  col = vec3(1.0) - exp(-col * exposicion);
  return vec4(pow(col, vec3(0.9)), 1.0);
}
]]

local EMISOR = [[
uniform float intensidad;
vec4 effect(vec4 c, Image t, vec2 tc, vec2 p) { return vec4(c.rgb * intensidad, 1.0); }
]]

local function lienzo(w, h, formato, filtro)
  local c = G.newCanvas(w, h, { format = formato, dpiscale = 1 })
  c:setFilter(filtro, filtro)
  return c
end

-- ancho y alto de la luz: múltiplos de 32 (menos resolución = más rápido)
function M.new(ancho, alto)
  local s = setmetatable({
    w = ancho or 512, h = alto or 288, niveles = 5,
    rebote = 0.9, exposicion = 1.5, ambiente = 0.03, fuerza = 4, cielo = { 0, 0, 0 },
    historyResets = 0,
  }, M)
  assert(s.w % 32 == 0 and s.h % 32 == 0, "la resolución debe ser múltiplo de 32")
  local w, h = s.w, s.h
  s.muros = lienzo(w, h, "rgba8", "nearest")
  s.luces = lienzo(w, h, "rgba16f", "nearest")
  s.suelo = lienzo(w, h, "rgba8", "linear")
  s.escena = lienzo(w, h, "rgba16f", "nearest")
  s.sA, s.sB = lienzo(w, h, "rgba16f", "nearest"), lienzo(w, h, "rgba16f", "nearest")
  s.campo = lienzo(w, h, "rgba16f", "nearest")
  s.cA, s.cB = lienzo(w, h, "rgba16f", "linear"), lienzo(w, h, "rgba16f", "linear")
  s.luz = lienzo(w, h, "rgba16f", "linear")
  local d = evol.image.newImageData(1, 1)
  d:setPixel(0, 0, 1, 1, 1, 1)
  s.blanco = G.newImage(d)
  d:release()
  G.push("all")
  G.setCanvas(s.luz)
  G.clear(0, 0, 0, 1)
  G.pop()
  s.sh = {
    preparar = G.newShader(PREPARAR), semilla = G.newShader(SEMILLA), salto = G.newShader(SALTO),
    distancia = G.newShader(DISTANCIA), cascada = G.newShader(CASCADA), recoger = G.newShader(RECOGER),
    componer = G.newShader(COMPONER), emisor = G.newShader(EMISOR),
  }
  return s
end

local function pase(s, destino, shader, textura)
  G.setCanvas(destino)
  G.setShader(shader)
  if textura then G.draw(textura) else G.draw(s.blanco, 0, 0, 0, s.w, s.h) end
end

local function enviar(shader, nombre, valor)
  if shader:hasUniform(nombre) then shader:send(nombre, valor) end
end

local function dibujarEn(c, fn)
  G.setCanvas(c)
  G.clear(0, 0, 0, 0)
  G.origin()
  G.setShader()
  G.setBlendMode("alpha")
  G.setColor(1, 1, 1)
  fn()
end

-- suelo(): fondo.  muros(): obstáculos.  emisores(luz): llamar luz(intensidad) y dibujar
-- reproyectar (opcional): { k, desplazamientoX, desplazamientoY } del historial.
function M:render(suelo, muros, emisores, reproyectar)
  local sh, tam = self.sh, { self.w, self.h }
  G.push("all")
  G.origin()
  G.setScissor()
  G.setShader()
  G.setBlendMode("alpha")
  dibujarEn(self.suelo, suelo)
  dibujarEn(self.muros, muros)
  dibujarEn(self.luces, function()
    G.setShader(sh.emisor)
    emisores(function(i) sh.emisor:send("intensidad", i) end)
    G.setShader()
  end)

  G.setColor(1, 1, 1)
  G.setBlendMode("replace", "premultiplied")

  enviar(sh.preparar, "muros", self.muros)
  enviar(sh.preparar, "luces", self.luces)
  enviar(sh.preparar, "luzAnterior", self.luz)
  enviar(sh.preparar, "tam", tam)
  enviar(sh.preparar, "rebote", self.rebote)
  enviar(sh.preparar, "reproyectar", reproyectar or { 1, 0, 0 })
  pase(self, self.escena, sh.preparar)

  -- Jump Flood: distancia al obstáculo más cercano
  pase(self, self.sA, sh.semilla, self.escena)
  local a, b = self.sA, self.sB
  local paso = 2 ^ math.floor(math.log(math.max(self.w, self.h) - 1) / math.log(2))
  while paso >= 1 do
    enviar(sh.salto, "tam", tam)
    enviar(sh.salto, "paso", paso)
    pase(self, b, sh.salto, a)
    a, b = b, a
    paso = paso / 2
  end
  pase(self, self.campo, sh.distancia, a)

  -- Cascadas, de la más lejana a la más cercana
  local arriba, abajo = self.cA, self.cB
  for n = self.niveles - 1, 0, -1 do
    local c = sh.cascada
    enviar(c, "escena", self.escena)
    enviar(c, "campo", self.campo)
    enviar(c, "superior", arriba)
    enviar(c, "tam", tam)
    enviar(c, "nivel", n)
    enviar(c, "niveles", self.niveles)
    enviar(c, "cielo", self.cielo)
    pase(self, abajo, c)
    arriba, abajo = abajo, arriba
  end
  enviar(sh.recoger, "cascada", arriba)
  enviar(sh.recoger, "tam", tam)
  pase(self, self.luz, sh.recoger)
  G.pop()
end

function M:release()
  for _, name in ipairs({ "muros", "luces", "suelo", "escena", "sA", "sB", "campo", "cA", "cB", "luz", "blanco" }) do
    self[name]:release()
  end
  for _, shader in pairs(self.sh) do shader:release() end
end

function M:resetHistory()
  self.historyResets = self.historyResets + 1
  G.push("all")
  G.setCanvas(self.luz)
  G.setScissor()
  G.clear(0, 0, 0, 1)
  G.pop()
end

function M:draw(x, y, ancho, alto)
  local sh = self.sh.componer
  G.push("all")
  enviar(sh, "suelo", self.suelo)
  enviar(sh, "escena", self.escena)
  enviar(sh, "luz", self.luz)
  enviar(sh, "muros", self.muros)
  enviar(sh, "exposicion", self.exposicion)
  enviar(sh, "ambiente", self.ambiente)
  enviar(sh, "fuerza", self.fuerza)
  G.setShader(sh)
  G.setColor(1, 1, 1)
  G.draw(self.escena, x or 0, y or 0, 0, (ancho or self.w) / self.w, (alto or self.h) / self.h)
  G.pop()
end

return M
