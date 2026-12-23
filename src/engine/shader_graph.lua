-- EVOL Engine — EVOL Shader Graph (Grafo DAG de 30 Nodos 2D -> GLSL para OpenGL/LÖVE)
-- Soporta:
--   * 30 nodos de producción 2D: UV, polar_uv, fbm, voronoi, borde_alfa (Outline), disolver (Dissolve),
--     textura con UV deformadas, brillo HDR, matemáticas completas y Blackboard (uniform_f / uniform_v4)
--   * Validación DAG con detección de ciclos y conversión automática de tipos (f / v2 / v4)
--   * Compilación directa a Shader ejecutable (`compilarShader`), serialización JSON y presets listos

local evol = require("src.engine.evol")
local JSON = require("src.util.json")

local M = {}

-- ent: entradas {nombre, tipo, valor por defecto}. tipo: f=float, v2=vec2, v4=vec4
M.tipos = {
  -- Entradas y Blackboard
  uv          = { cat = "Entrada", sal = "v2", ent = {}, code = "tc" },
  tiempo      = { cat = "Entrada", sal = "f",  ent = {}, code = "tiempo" },
  valor       = { cat = "Entrada", sal = "f",  ent = {}, param = 0.5, code = "$p" },
  color       = { cat = "Entrada", sal = "v4", ent = {}, param = 0, code = "$c" },
  uniform_f   = { cat = "Entrada", sal = "f",  ent = {}, uniform = "float", defaultName = "u_valor", code = "$u" },
  uniform_v4  = { cat = "Entrada", sal = "v4", ent = {}, uniform = "vec4",  defaultName = "u_color", code = "$u" },
  textura     = { cat = "Sprite",  sal = "v4", ent = { { "uv", "v2", "tc" } }, code = "Texel(tex, $1)" },

  -- UV y Coordenadas
  desplazar   = { cat = "UV", sal = "v2", ent = { { "uv", "v2", "tc" }, { "vx", "f", "0.0" }, { "vy", "f", "0.6" } },
                  code = "($1 + vec2($2, $3) * tiempo)" },
  deformar    = { cat = "UV", sal = "v2", ent = { { "uv", "v2", "tc" }, { "ruido", "f", "0.5" }, { "fuerza", "f", "0.2" } },
                  code = "($1 + ($2 - 0.5) * $3)" },
  escala_uv   = { cat = "UV", sal = "v2", ent = { { "uv", "v2", "tc" }, { "sx", "f", "2.0" }, { "sy", "f", "2.0" } },
                  code = "(($1 - vec2(0.5)) * vec2($2, $3) + vec2(0.5))" },
  rotar_uv    = { cat = "UV", sal = "v2", ent = { { "uv", "v2", "tc" }, { "ang", "f", "tiempo" } },
                  code = "rotarUV($1, $2)" },
  polar_uv    = { cat = "UV", sal = "v2", ent = { { "uv", "v2", "tc" }, { "giro", "f", "2.5" } },
                  code = "polarUV($1, $2, tiempo)" },

  -- Procedurales
  ruido       = { cat = "Procedural", sal = "f", ent = { { "uv", "v2", "tc" }, { "escala", "f", "5.0" } }, code = "ruido($1 * $2)" },
  fbm         = { cat = "Procedural", sal = "f", ent = { { "uv", "v2", "tc" }, { "escala", "f", "4.0" } }, code = "fbm($1 * $2)" },
  voronoi     = { cat = "Procedural", sal = "f", ent = { { "uv", "v2", "tc" }, { "escala", "f", "5.0" } }, code = "voronoi($1 * $2, tiempo)" },
  circulo     = { cat = "Procedural", sal = "f", ent = { { "uv", "v2", "tc" } }, code = "clamp(1.0 - distance($1, vec2(0.5)) * 2.0, 0.0, 1.0)" },
  gradiente_v = { cat = "Procedural", sal = "f", ent = { { "uv", "v2", "tc" } }, code = "clamp(($1).y, 0.0, 1.0)" },

  -- Matemáticas
  sumar       = { cat = "Mate", sal = "f", ent = { { "a", "f", "0.0" }, { "b", "f", "0.0" } }, code = "($1 + $2)" },
  restar      = { cat = "Mate", sal = "f", ent = { { "a", "f", "1.0" }, { "b", "f", "0.0" } }, code = "($1 - $2)" },
  multiplicar = { cat = "Mate", sal = "f", ent = { { "a", "f", "1.0" }, { "b", "f", "1.0" } }, code = "($1 * $2)" },
  dividir     = { cat = "Mate", sal = "f", ent = { { "a", "f", "1.0" }, { "b", "f", "1.0" } }, code = "($1 / max(abs($2), 0.0001))" },
  potencia    = { cat = "Mate", sal = "f", ent = { { "base", "f", "0.5" }, { "exp", "f", "2.0" } }, code = "pow(max($1, 0.0001), $2)" },
  seno        = { cat = "Mate", sal = "f", ent = { { "x", "f", "tiempo" } }, code = "(sin($1) * 0.5 + 0.5)" },
  coseno      = { cat = "Mate", sal = "f", ent = { { "x", "f", "tiempo" } }, code = "(cos($1) * 0.5 + 0.5)" },
  invertir    = { cat = "Mate", sal = "f", ent = { { "x", "f", "0.5" } }, code = "(1.0 - clamp($1, 0.0, 1.0))" },
  saturar     = { cat = "Mate", sal = "f", ent = { { "x", "f", "0.5" } }, code = "clamp($1, 0.0, 1.0)" },
  escalon     = { cat = "Mate", sal = "f", ent = { { "min", "f", "0.2" }, { "max", "f", "0.6" }, { "x", "f", "0.0" } },
                  code = "smoothstep($1, $2, $3)" },
  distancia   = { cat = "Mate", sal = "f", ent = { { "a", "v2", "tc" }, { "b", "v2", "vec2(0.5)" } }, code = "distance($1, $2)" },

  -- Sprite, Color y FX 2D
  mezclar     = { cat = "FX", sal = "v4", ent = { { "a", "v4", "vec4(0.0,0.0,0.0,1.0)" }, { "b", "v4", "vec4(1.0)" }, { "t", "f", "0.5" } },
                  code = "mix($1, $2, clamp($3, 0.0, 1.0))" },
  brillo_hdr  = { cat = "FX", sal = "v4", ent = { { "color", "v4", "vec4(1.0)" }, { "intensidad", "f", "1.6" } },
                  code = "vec4(($1).rgb * $2, ($1).a)" },
  borde_alfa  = { cat = "FX", sal = "f",  ent = { { "uv", "v2", "tc" }, { "grosor", "f", "0.02" } },
                  code = "bordeAlfa(tex, $1, $2)" },
  disolver    = { cat = "FX", sal = "v4", ent = { { "base", "v4", "Texel(tex, tc)" }, { "ruido", "f", "fbm(tc * 5.0)" }, { "umbral", "f", "0.4" }, { "bordeCol", "v4", "vec4(1.0,0.45,0.1,1.0)" } },
                  code = "disolverFX($1, $2, $3, $4)" },

  -- Nodo maestro de salida
  salida      = { cat = "Salida", sal = nil, ent = { { "color", "v4", "vec4(1.0)" }, { "alfa", "f", "1.0" } } },
}

M.colores = {
  { 1.00, 0.90, 0.35 }, -- 0: dorado
  { 1.00, 0.30, 0.02 }, -- 1: fuego
  { 0.20, 0.70, 1.00 }, -- 2: cian arcano
  { 0.55, 0.15, 1.00 }, -- 3: violeta vacío
  { 0.20, 1.00, 0.45 }, -- 4: esmeralda
  { 1.00, 1.00, 1.00 }, -- 5: blanco
  { 0.05, 0.05, 0.10 }, -- 6: noche
}

local GLSL = { f = "float", v2 = "vec2", v4 = "vec4" }
local function convertir(x, de, a)
  if de == a then return x end
  if de == "f" then return (a == "v2" and "vec2(" or "vec4(") .. x .. ")" end
  if a == "f" then return x .. ".x" end
  if a == "v2" then return x .. ".xy" end
  return "vec4(" .. x .. ", 0.0, 1.0)"
end

local function sanitizeUniformName(name, fallback)
  if type(name) ~= "string" then return fallback end
  local clean = name:gsub("[^%w_]", "")
  if #clean == 0 or not clean:match("^[A-Za-z_]") then return fallback end
  return clean
end

local GLSL_HELPERS = [[
uniform float tiempo;
float azar(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float ruido(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(azar(i), azar(i + vec2(1.0, 0.0)), u.x),
             mix(azar(i + vec2(0.0, 1.0)), azar(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
  float v = 0.0;
  v += 0.55 * ruido(p);
  v += 0.30 * ruido(p * 2.1 + vec2(13.7, 29.1));
  v += 0.15 * ruido(p * 4.3 + vec2(41.2, 7.9));
  return v;
}
float voronoi(vec2 p, float t) {
  vec2 n = floor(p), f = fract(p);
  float md = 8.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      float h = azar(n + g);
      vec2 o = 0.5 + 0.4 * sin(t * 1.4 + 6.2831 * vec2(h, fract(h * 17.3)));
      vec2 r = g + o - f;
      md = min(md, dot(r, r));
    }
  }
  return sqrt(md);
}
vec2 rotarUV(vec2 uv, float a) {
  vec2 d = uv - vec2(0.5);
  float c = cos(a), s = sin(a);
  return vec2(d.x * c - d.y * s, d.x * s + d.y * c) + vec2(0.5);
}
vec2 polarUV(vec2 uv, float giro, float t) {
  vec2 d = uv - vec2(0.5);
  float r = length(d);
  float a = atan(d.y, d.x) + r * giro - t * 1.2;
  return vec2(a / 6.28318 + 0.5, r * 2.0);
}
float bordeAlfa(Image tex, vec2 uv, float g) {
  float a0 = Texel(tex, uv).a;
  float mx = max(
    max(Texel(tex, clamp(uv + vec2(g, 0.0), 0.0, 1.0)).a, Texel(tex, clamp(uv - vec2(g, 0.0), 0.0, 1.0)).a),
    max(Texel(tex, clamp(uv + vec2(0.0, g), 0.0, 1.0)).a, Texel(tex, clamp(uv - vec2(0.0, g), 0.0, 1.0)).a)
  );
  return clamp(mx - a0, 0.0, 1.0);
}
vec4 disolverFX(vec4 base, float n, float umbral, vec4 bordeCol) {
  float mask = step(umbral, n);
  float edge = smoothstep(umbral, umbral + 0.09, n);
  vec3 rgb = mix(bordeCol.rgb * 1.6, base.rgb, edge);
  return vec4(rgb, base.a * mask);
}
]]

-- nodos[id] = { tipo=, x=, y=, p=, nombre=, ent = { [i] = idOrigen } }
function M.compilar(nodos)
  local lineas, hecho, visitando = {}, {}, {}
  local uniformsDecl, uniformsSeen = {}, {}
  if type(nodos) ~= "table" then return nil, "invalid graph" end
  local salida, count = nil, 0
  for id, n in pairs(nodos) do
    count = count + 1
    if count > 64 or type(id) ~= "number" or id % 1 ~= 0 or id < 1 or id > 1024
      or type(n) ~= "table" or not M.tipos[n.tipo] then return nil, "invalid node" end
    if n.p ~= nil and (type(n.p) ~= "number" or not (math.abs(n.p) <= 10000)
      or (n.tipo == "color" and n.p % 1 ~= 0)) then return nil, "invalid parameter" end
    if n.tipo == "salida" then
      if salida then return nil, "multiple outputs" end
      salida = id
    end
  end
  for _, n in pairs(nodos) do
    if n.ent ~= nil and type(n.ent) ~= "table" then return nil, "invalid inputs" end
    for port, source in pairs(n.ent or {}) do
      if not M.tipos[n.tipo].ent[port] or type(source) ~= "number" or not nodos[source]
        or not M.tipos[nodos[source].tipo].sal then return nil, "invalid link" end
    end
  end
  if not salida then return nil, "falta el nodo salida" end

  local function visitar(id, emitir)
    if hecho[id] then return true end
    if visitando[id] then return false end
    visitando[id] = true
    local n = nodos[id]
    local def, args = M.tipos[n.tipo], {}
    for i, e in ipairs(def.ent) do
      local o = (n.ent or {})[i]
      if o and nodos[o] then
        if not visitar(o, emitir) then return false end
        args[i] = convertir("n" .. o, M.tipos[nodos[o].tipo].sal, e[2])
      else
        args[i] = e[3]
      end
    end
    if emitir then
      if def.uniform then
        local uname = sanitizeUniformName(n.nombre, def.defaultName)
        if not uniformsSeen[uname] then
          uniformsSeen[uname] = true
          uniformsDecl[#uniformsDecl + 1] = ("extern %s %s;"):format(def.uniform, uname)
        end
      end
      if def.sal then
        local c = M.colores[math.floor(n.p or 0) % #M.colores + 1]
        local uname = def.uniform and sanitizeUniformName(n.nombre, def.defaultName) or ""
        local code = def.code:gsub("%$(%w)", function(k)
          if k == "p" then return ("%.3f"):format(n.p or def.param) end
          if k == "c" then return ("vec4(%.3f, %.3f, %.3f, 1.0)"):format(c[1], c[2], c[3]) end
          if k == "u" then return uname end
          return args[tonumber(k)]
        end)
        lineas[#lineas + 1] = ("  %s n%d = %s;"):format(GLSL[def.sal], id, code)
      else
        lineas[#lineas + 1] = ("  return vec4((%s).rgb, clamp(%s, 0.0, 1.0)) * vcolor * Texel(tex, tc);"):format(args[1], args[2])
      end
    end
    hecho[id] = true
    return true
  end

  for id in pairs(nodos) do
    if id ~= salida and not visitar(id, false) then return nil, "hay un ciclo en el grafo" end
  end
  lineas, hecho, visitando = {}, {}, {}
  if not visitar(salida, true) then return nil, "hay un ciclo en el grafo" end

  local extraUniforms = (#uniformsDecl > 0) and (table.concat(uniformsDecl, "\n") .. "\n") or ""
  return GLSL_HELPERS .. extraUniforms
    .. "vec4 effect(vec4 vcolor, Image tex, vec2 tc, vec2 sc) {\n"
    .. table.concat(lineas, "\n") .. "\n}\n"
end

function M.compilarShader(nodos)
  local glsl, err = M.compilar(nodos)
  if not glsl then return nil, err end
  local ok, shader = pcall(evol.graphics.newShader, glsl)
  if not ok then return nil, tostring(shader), glsl end
  return shader, nil, glsl
end

function M.serializar(nodos)
  return JSON.encode({ format = "evol.shadergraph", version = 1, nodes = nodos })
end

function M.deserializar(jsonStr)
  local data = JSON.decode(jsonStr)
  assert(type(data) == "table" and data.format == "evol.shadergraph", "Formato .evol.shader.json inválido")
  local out = {}
  for k, v in pairs(data.nodes or {}) do
    local id = tonumber(k) or k
    local ent = {}
    for pk, pv in pairs(v.ent or {}) do
      ent[tonumber(pk) or pk] = pv
    end
    out[id] = { tipo = v.tipo, x = v.x, y = v.y, p = v.p, nombre = v.nombre, ent = ent }
  end
  return out
end

-- Preset 1: Llama animada (retrocompatible)
function M.ejemplo()
  local function n(tipo, x, y, ent, p) return { tipo = tipo, x = x, y = y, ent = ent or {}, p = p } end
  return {
    n("desplazar", 20, 40),                        -- 1
    n("ruido", 170, 40, { 1 }),                    -- 2
    n("circulo", 170, 150),                        -- 3
    n("multiplicar", 320, 90, { 2, 3 }),           -- 4
    n("escalon", 470, 90, { nil, nil, 4 }),        -- 5
    n("color", 320, 210, nil, 1),                  -- 6
    n("color", 320, 280, nil, 0),                  -- 7
    n("mezclar", 470, 220, { 6, 7, 4 }),           -- 8
    n("salida", 620, 150, { 8, 5 }),               -- 9
  }
end

-- Preset 2: Dissolve ardiente controlado por uniform Blackboard `u_disolver`
function M.ejemploDisolver()
  return {
    [1] = { tipo = "textura",   x = 40,  y = 40,  ent = {} },
    [2] = { tipo = "fbm",       x = 40,  y = 130, ent = {} },
    [3] = { tipo = "uniform_f", x = 40,  y = 220, ent = {}, nombre = "u_disolver" },
    [4] = { tipo = "color",     x = 40,  y = 300, ent = {}, p = 1 },
    [5] = { tipo = "disolver",  x = 260, y = 140, ent = { 1, 2, 3, 4 } },
    [6] = { tipo = "salida",    x = 480, y = 140, ent = { 5, 5 } },
  }
end

-- Preset 3: Portal Arcano (Coordenadas Polares + Voronoi + HDR Bloom)
function M.ejemploPortal()
  return {
    [1] = { tipo = "polar_uv",    x = 40,  y = 60,  ent = {} },
    [2] = { tipo = "voronoi",     x = 220, y = 60,  ent = { 1 } },
    [3] = { tipo = "circulo",     x = 220, y = 160, ent = {} },
    [4] = { tipo = "multiplicar", x = 390, y = 100, ent = { 2, 3 } },
    [5] = { tipo = "color",       x = 220, y = 250, ent = {}, p = 3 },
    [6] = { tipo = "color",       x = 220, y = 320, ent = {}, p = 2 },
    [7] = { tipo = "mezclar",     x = 400, y = 260, ent = { 5, 6, 4 } },
    [8] = { tipo = "brillo_hdr",  x = 570, y = 220, ent = { 7 } },
    [9] = { tipo = "salida",      x = 740, y = 180, ent = { 8, 3 } },
  }
end

return M
