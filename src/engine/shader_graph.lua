-- Grafo de nodos que se traduce a un shader GLSL de LÖVE.
local M = {}

-- ent: entradas {nombre, tipo, valor por defecto}. tipo: f=float, v2=vec2, v4=vec4
M.tipos = {
  uv        = { sal = "v2", ent = {}, code = "tc" },
  tiempo    = { sal = "f",  ent = {}, code = "tiempo" },
  valor     = { sal = "f",  ent = {}, param = 0.5, code = "$p" },
  color     = { sal = "v4", ent = {}, param = 0, code = "$c" },
  desplazar = { sal = "v2", ent = { { "uv", "v2", "tc" }, { "vx", "f", "0.0" }, { "vy", "f", "0.6" } },
                code = "($1 + vec2($2, $3) * tiempo)" },
  deformar  = { sal = "v2", ent = { { "uv", "v2", "tc" }, { "ruido", "f", "0.5" }, { "fuerza", "f", "0.2" } },
                code = "($1 + ($2 - 0.5) * $3)" },
  ruido     = { sal = "f",  ent = { { "uv", "v2", "tc" }, { "escala", "f", "5.0" } }, code = "ruido($1 * $2)" },
  circulo   = { sal = "f",  ent = { { "uv", "v2", "tc" } }, code = "clamp(1.0 - distance($1, vec2(0.5)) * 2.0, 0.0, 1.0)" },
  sumar     = { sal = "f",  ent = { { "a", "f", "0.0" }, { "b", "f", "0.0" } }, code = "($1 + $2)" },
  multiplicar = { sal = "f", ent = { { "a", "f", "1.0" }, { "b", "f", "1.0" } }, code = "($1 * $2)" },
  seno      = { sal = "f",  ent = { { "x", "f", "tiempo" } }, code = "(sin($1) * 0.5 + 0.5)" },
  escalon   = { sal = "f",  ent = { { "min", "f", "0.2" }, { "max", "f", "0.6" }, { "x", "f", "0.0" } },
                code = "smoothstep($1, $2, $3)" },
  mezclar   = { sal = "v4", ent = { { "a", "v4", "vec4(0.0,0.0,0.0,1.0)" }, { "b", "v4", "vec4(1.0)" }, { "t", "f", "0.5" } },
                code = "mix($1, $2, clamp($3, 0.0, 1.0))" },
  salida    = { sal = nil,  ent = { { "color", "v4", "vec4(1.0)" }, { "alfa", "f", "1.0" } } },
}

M.colores = { { 1, 0.9, 0.35 }, { 1, 0.3, 0.02 }, { 0.2, 0.7, 1 }, { 0.55, 0.15, 1 }, { 0.2, 1, 0.45 }, { 1, 1, 1 }, { 0.05, 0.05, 0.1 } }

local GLSL = { f = "float", v2 = "vec2", v4 = "vec4" }
local function convertir(x, de, a)
  if de == a then return x end
  if de == "f" then return (a == "v2" and "vec2(" or "vec4(") .. x .. ")" end
  if a == "f" then return x .. ".x" end
  if a == "v2" then return x .. ".xy" end
  return "vec4(" .. x .. ", 0.0, 1.0)"
end

-- nodos[id] = { tipo=, x=, y=, p=, ent = { [i] = idOrigen } }
function M.compilar(nodos)
  local lineas, hecho, visitando = {}, {}, {}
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

  local function visitar(id)
    if hecho[id] then return true end
    if visitando[id] then return false end
    visitando[id] = true
    local n = nodos[id]
    local def, args = M.tipos[n.tipo], {}
    for i, e in ipairs(def.ent) do
      local o = (n.ent or {})[i]
      if o and nodos[o] then
        if not visitar(o) then return false end
        args[i] = convertir("n" .. o, M.tipos[nodos[o].tipo].sal, e[2])
      else
        args[i] = e[3]
      end
    end
    if def.sal then
      local c = M.colores[math.floor(n.p or 0) % #M.colores + 1]
      local code = def.code:gsub("%$(%w)", function(k)
        if k == "p" then return ("%.3f"):format(n.p or def.param) end
        if k == "c" then return ("vec4(%.3f, %.3f, %.3f, 1.0)"):format(c[1], c[2], c[3]) end
        return args[tonumber(k)]
      end)
      lineas[#lineas + 1] = ("  %s n%d = %s;"):format(GLSL[def.sal], id, code)
    else
      lineas[#lineas + 1] = ("  return vec4((%s).rgb, clamp(%s, 0.0, 1.0)) * vcolor * Texel(tex, tc);"):format(args[1], args[2])
    end
    hecho[id] = true
    return true
  end

  for id in pairs(nodos) do
    if id ~= salida and not visitar(id) then return nil, "hay un ciclo en el grafo" end
  end
  -- Re-emit from the output only, so disconnected nodes do not affect GLSL.
  lineas, hecho, visitando = {}, {}, {}
  if not visitar(salida) then return nil, "hay un ciclo en el grafo" end
  return [[
uniform float tiempo;
float azar(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float ruido(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(azar(i), azar(i + vec2(1.0, 0.0)), u.x),
             mix(azar(i + vec2(0.0, 1.0)), azar(i + vec2(1.0, 1.0)), u.x), u.y);
}
vec4 effect(vec4 vcolor, Image tex, vec2 tc, vec2 sc) {
]] .. table.concat(lineas, "\n") .. "\n}\n"
end

-- Grafo de ejemplo: llama animada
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
return M
