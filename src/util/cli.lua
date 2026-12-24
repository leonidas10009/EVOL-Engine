-- Análisis de argumentos de línea de comandos para LÖVE 11.x.
local CLI = {}

CLI.VIEW_NAMES = { "Final", "Albedo", "Normales", "Luz acumulada", "Emisión" }
CLI.TOPDOWN_WEATHER = { "niebla", "sombras", "lluvia", "nieve", "arena", "hojas", "noche" }

local VIEW_ALIASES = {
  ["0"] = 0, final = 0,
  ["1"] = 1, albedo = 1,
  ["2"] = 2, normal = 2, normales = 2,
  ["3"] = 3, light = 3, luz = 3,
  ["4"] = 4, emission = 4, emision = 4,
}

--- Reúne los argumentos de CLI (solo tokens que empiezan por "--").
-- Si includeGlobal ~= false, añade también los de la tabla global `arg` (LÖVE 11
-- no siempre reenvía todos los argumentos a love.load).
function CLI.collect(argv, includeGlobal)
  local out, seen = {}, {}
  local function add(v)
    if type(v) == "string" and v:sub(1, 2) == "--" and not seen[v] then
      seen[v] = true
      out[#out + 1] = v
    end
  end
  if type(argv) == "table" then
    for _, v in ipairs(argv) do add(v) end
    for k, v in pairs(argv) do
      if type(k) == "number" and k <= -1 then add(v) end
    end
  end
  if includeGlobal ~= false then
    local g = rawget(_G, "arg")
    if type(g) == "table" then
      for k, v in pairs(g) do
        if type(k) == "number" and k ~= 0 then add(v) end
      end
    end
  end
  return out
end

--- Interpreta los tokens (formato --clave=valor o --bandera).
-- Devuelve opts o nil, mensaje_de_error.
function CLI.parse(argv)
  local opts = {
    test = false,
    benchmark = false,
    seconds = 8,
    out = nil,
    screenshot = nil,
    frames = 6,
    view = 0,
    hud = nil,
    audio = true,
    size = nil,
    vsync = nil,
    simTime = 0,
    shotDir = nil,
    sweep = false,
    help = false,
    verbose = false,
    project = nil,
    unknown = {},
  }
  if type(argv) == "string" then argv = { argv } end

  for _, tok in ipairs(argv or {}) do
    if type(tok) == "string" and tok:sub(1, 2) == "--" then
      local body = tok:sub(3)
      local key, val = body:match("^([^=]+)=(.*)$")
      if not key then
        key, val = body, "1"
      end
      if key == "test" then
        opts.test = true
      elseif key == "test-filter" then
        if val == "" or not body:find("=", 1, true) then
          return nil, "--test-filter necesita un texto"
        end
        opts.testFilter = val
      elseif key == "benchmark" then
        opts.benchmark = true
      elseif key == "review-colliders" then
        opts.reviewColliders = true
      elseif key == "audit-colliders" then
        local id = tonumber(val)
        if body ~= key and id ~= 79 and id ~= 83 and id ~= 91 and id ~= 34 then
          return nil, "--audit-colliders admite 79, 83, 91 o 34"
        end
        opts.auditColliders = body == key and true or id
      elseif key == "audit-scene" then
        opts.auditScene = body == key and "ruins" or val
      elseif key == "benchmark-colliders" then
        local count = body:find("=", 1, true) and tonumber(val) or (key == body and 12 or nil)
        if not count or count < 1 or count > 288 or count % 1 ~= 0 then
          return nil, "--benchmark-colliders requiere entre 1 y 288 cuerpos por sprite"
        end
        opts.benchmarkColliders = count
      elseif key == "vfx-review" then
        if not val:match("^[a-z_]+$") then return nil, "--vfx-review necesita el nombre de un efecto" end
        opts.vfxReview = val
      elseif key == "vfx-seed" then
        local seed = tonumber(val)
        if not seed or seed < 0 or seed > 2147483647 or seed % 1 ~= 0 then return nil, "Semilla VFX inválida" end
        opts.vfxSeed = seed
      elseif key == "radiance-lab" then
        opts.radianceLab = true
      elseif key == "mechanics" or key == "sandbox" then
        opts.mechanics = true
      elseif key == "project" then
        if val == "" or not body:find("=", 1, true) then
          return nil, "--project necesita una ruta de carpeta"
        end
        opts.project = val:gsub('^"(.*)"$', "%1")
      elseif key == "profile" then
        local id = require("src.engine.view_profiles").resolve(val)
        if not id or not body:find("=", 1, true) then
          return nil, "Perfil de vista desconocido: " .. tostring(val)
        end
        opts.profile = id
      elseif key == "profile-movement" then
        local id = require("src.engine.view_profiles").resolveMovement(val)
        if not id or not body:find("=", 1, true) then
          return nil, "Movimiento de perfil desconocido: " .. tostring(val)
        end
        opts.profileMovement = id
      elseif key == "profiles" then
        local fmt = body:find("=", 1, true) and tostring(val):lower() or "md"
        if fmt == "markdown" then fmt = "md" end
        if fmt ~= "md" and fmt ~= "json" then
          return nil, "Formato de catálogo inválido: " .. tostring(val)
        end
        opts.profiles = fmt
      elseif key == "quality" then
        if not require("src.engine.quality").profiles[val] then return nil, "Calidad desconocida: " .. val end
        opts.quality = val
      elseif key == "radiance" then
        opts.radiance = true
      elseif key == "radiance-bounce" then
        local value = tonumber(val)
        if not value or value < 0 or value > 0.9 then return nil, "Rebote fuera de rango (0–0,9)" end
        opts.radianceBounce = value
      elseif key == "lighting" then
        opts.lighting = true
      elseif key == "lighting-stress" then
        opts.lightingStress = true
      elseif key == "physics-lab" then
        opts.physicsLab = true
      elseif key == "platformer" then
        opts.platformer = true
      elseif key == "canopy" then
        opts.platformer, opts.canopy = true, true
      elseif key == "ruins" then
        opts.ruins = true
      elseif key == "studio" then
        opts.studio = true
      elseif key == "sprite-editor" then
        opts.studio = true
        opts.studioTab = "sprite"
      elseif key == "profiles-ui" then
        opts.studio = true
        opts.showProfiles = true
      elseif key == "ruins-level" then
        opts.ruins = true
        opts.ruinsLevel = val
      elseif key == "environment" then
        if not require("src.engine.environment").presets[val] then return nil, "Perfil ambiental desconocido: " .. val end
        opts.environment = val
      elseif key == "environment-hour" then
        local hour = tonumber(val)
        if not hour or not (hour >= 0 and hour < 24) then return nil, "Hora ambiental fuera de rango" end
        opts.environmentHour = hour
      elseif key == "topdown-weather" then
        local known, active = {}, {}
        for _, name in ipairs(CLI.TOPDOWN_WEATHER) do known[name] = true end
        for name in val:gmatch("[^,]+") do
          if not known[name] or active[name] then return nil, "Efecto cenital inválido o repetido: " .. name end
          active[name] = true
        end
        if not next(active) or val:match("^,") or val:match(",$") or val:find(",,", 1, true) then
          return nil, "--topdown-weather necesita una lista de efectos"
        end
        opts.topdownWeather = active
      elseif key == "canopy-map" then
        if val == "" or not body:find("=", 1, true) then
          return nil, "--canopy-map necesita una ruta"
        end
        opts.canopyMap = val
      elseif key == "platformer-objects" then
        if val == "" or not body:find("=", 1, true) then
          return nil, "--platformer-objects necesita una ruta"
        end
        opts.platformerObjects = val
      elseif key == "help" or key == "h" then
        opts.help = true
      elseif key == "verbose" or key == "v" then
        opts.verbose = true
      elseif key == "seconds" then
        local n = tonumber(val)
        if not n or n <= 0 then return nil, "Valor inválido para --seconds: " .. tostring(val) end
        opts.seconds = n
      elseif key == "out" then
        opts.out = val
      elseif key == "screenshot" or key == "shot" then
        opts.screenshot = val
      elseif key == "frames" then
        local n = tonumber(val)
        if not n or n < 1 or n ~= math.floor(n) then
          return nil, "Valor inválido para --frames: " .. tostring(val)
        end
        opts.frames = n
      elseif key == "view" then
        local v = VIEW_ALIASES[tostring(val):lower()]
        if not v then return nil, "Vista desconocida: " .. tostring(val) end
        opts.view = v
      elseif key == "hud" then
        opts.hud = not (val == "0" or val == "false" or val == "off")
      elseif key == "size" then
        local w, h = tostring(val):match("^(%d+)[xX](%d+)$")
        w, h = tonumber(w), tonumber(h)
        if not w or not h or w < 320 or h < 240 or w > 7680 or h > 4320 then
          return nil, "Tamaño inválido para --size (ejemplo: 1280x720)"
        end
        opts.size = { w, h }
      elseif key == "vsync" then
        if val == "1" or val == "on" or val == "true" then
          opts.vsync = 1
        elseif val == "0" or val == "off" or val == "false" then
          opts.vsync = 0
        else
          return nil, "Valor inválido para --vsync: " .. tostring(val)
        end
      elseif key == "audio" then
        if val == "1" or val == "on" or val == "true" then
          opts.audio = true
        elseif val == "0" or val == "off" or val == "false" then
          opts.audio = false
        else
          return nil, "Valor inválido para --audio: " .. tostring(val)
        end
      elseif key == "time" then
        local n = tonumber(val)
        if not n or n < 0 then return nil, "Valor inválido para --time: " .. tostring(val) end
        opts.simTime = n
      elseif key == "shot-dir" then
        opts.shotDir = val
      elseif key == "sweep" then
        opts.sweep = not (val == "0" or val == "false" or val == "off")
      else
        opts.unknown[#opts.unknown + 1] = tok
      end
    end
  end

  if opts.auditColliders and opts.reviewColliders then return nil, "Selecciona un modo de revisión" end
  if (opts.reviewColliders or opts.auditColliders) and (opts.benchmarkColliders or opts.test or opts.benchmark
    or opts.platformer or opts.physicsLab or opts.screenshot or opts.lighting or opts.lightingStress) then
    return nil, "--review-colliders requiere un modo independiente"
  end
  if opts.benchmarkColliders and (opts.test or opts.benchmark or opts.platformer or opts.physicsLab or opts.screenshot) then
    return nil, "--benchmark-colliders requiere un modo independiente"
  end
  if opts.physicsLab and opts.platformer then
    return nil, "--physics-lab y --platformer no pueden combinarse"
  end
  if (opts.lighting or opts.lightingStress) and (opts.platformer or opts.physicsLab or opts.test) then
    return nil, "Las opciones de iluminación requieren la demo Lumen"
  end
  if (opts.physicsLab or opts.platformer) and (opts.test or opts.benchmark) then
    return nil, "Las demos de física no pueden combinarse con --test ni --benchmark"
  end
  if opts.physicsLab and opts.screenshot then
    return nil, "--physics-lab se ejecuta en modo interactivo"
  end
  if opts.testFilter and not opts.test then
    return nil, "--test-filter requiere --test"
  end
  if opts.platformerObjects and not (opts.platformer or opts.test) then
    return nil, "--platformer-objects requiere --platformer o --test"
  end
  if opts.canopy and opts.platformerObjects then
    return nil, "--platformer-objects solo se aplica a Estación de salto"
  end
  if opts.ruins and (opts.canopy or opts.platformer or opts.physicsLab or opts.test or opts.benchmark
    or opts.reviewColliders or opts.auditColliders or opts.benchmarkColliders or opts.radianceLab or opts.vfxReview) then
    return nil, "--ruins requiere una escena cenital independiente"
  end
  if opts.vfxSeed and not opts.vfxReview then return nil, "--vfx-seed requiere --vfx-review" end
  if opts.vfxReview and (opts.test or opts.benchmark or opts.platformer or opts.physicsLab
    or opts.reviewColliders or opts.auditColliders or opts.benchmarkColliders or opts.radianceLab
    or opts.radiance or opts.topdownWeather or opts.lighting or opts.lightingStress) then
    return nil, "--vfx-review requiere un modo independiente"
  end
  if opts.radiance and (opts.platformer or opts.physicsLab or opts.reviewColliders or opts.auditColliders
    or opts.benchmarkColliders or opts.radianceLab or opts.test) then
    return nil, "--radiance requiere el renderizador cenital"
  end
  if opts.radianceBounce ~= nil and not opts.radianceLab then return nil, "--radiance-bounce requiere --radiance-lab" end
  if opts.radianceLab and (opts.platformer or opts.physicsLab or opts.reviewColliders or opts.auditColliders
    or opts.benchmarkColliders or opts.benchmark or opts.test or opts.lighting or opts.lightingStress) then
    return nil, "--radiance-lab requiere un modo independiente"
  end
  if opts.profileMovement and not opts.profile then
    return nil, "--profile-movement requiere --profile"
  end
  if opts.profile and opts.profileMovement then
    local VP = require("src.engine.view_profiles")
    if not VP.supportsMovement(opts.profile, opts.profileMovement) then
      return nil, string.format("El perfil %s no admite el movimiento %s", opts.profile, opts.profileMovement)
    end
  end
  if opts.profile and (opts.test or opts.benchmark or opts.platformer or opts.physicsLab or opts.reviewColliders
    or opts.auditColliders or opts.benchmarkColliders or opts.radianceLab or opts.radiance or opts.vfxReview
    or opts.lighting or opts.lightingStress or opts.environment or opts.topdownWeather or opts.canopy or opts.ruins) then
    return nil, "--profile requiere un modo independiente"
  end
  if opts.profiles and (opts.test or opts.benchmark or opts.platformer or opts.physicsLab or opts.reviewColliders
    or opts.auditColliders or opts.benchmarkColliders or opts.radianceLab or opts.radiance or opts.vfxReview
    or opts.lighting or opts.lightingStress or opts.environment or opts.topdownWeather or opts.canopy or opts.ruins
    or opts.profile or opts.profileMovement or opts.screenshot) then
    return nil, "--profiles requiere un modo independiente"
  end
  if opts.environmentHour and not opts.environment then return nil, "--environment-hour requiere --environment" end
  if opts.environment and ((opts.platformer and not opts.canopy) or opts.physicsLab or opts.reviewColliders
    or opts.auditColliders or opts.benchmarkColliders or opts.radianceLab or opts.vfxReview or opts.test or opts.benchmark) then
    return nil, "--environment requiere una escena cenital o Ruinas del Dosel"
  end
  if opts.topdownWeather and (opts.platformer or opts.physicsLab or opts.reviewColliders or opts.radianceLab
    or opts.auditColliders or opts.benchmarkColliders or opts.test or opts.benchmark) then
    return nil, "--topdown-weather requiere la demo cenital"
  end
  if opts.canopyMap and not opts.canopy then
    return nil, "--canopy-map requiere --canopy"
  end
  if opts.benchmark and opts.screenshot then
    return nil, "--benchmark y --screenshot no pueden combinarse"
  end
  if opts.benchmark and opts.test then
    return nil, "--benchmark y --test no pueden combinarse"
  end
  if opts.seconds > 600 then
    return nil, "--seconds es demasiado grande (máximo 600)"
  end
  return opts
end

function CLI.usage()
  return table.concat({
    "EVOL Engine — motor 2D con iluminación diferida (LÖVE 11.5)",
    "",
    "Uso: lovec.exe . [opciones]",
    "",
    "Modos:",
    "  (sin opciones)            Demo interactiva.",
    "  --physics-lab             Laboratorio interactivo de física 2D.",
    "  --mechanics, --sandbox    Demo completa de sistemas interactivos y mecánicas 2D (6 salas).",
    "  --platformer              Prueba jugable de plataformas 2D.",
    "  --canopy                  Abre Ruinas del Dosel, el segundo nivel lateral.",
    "  --ruins                   Abre la demo técnica cenital con los sprites de assets/ruins.",
    "  --canopy-map=RUTA          Usa un CSV de plantillas con --canopy.",
    "  --topdown-weather=LISTA    Efectos cenitales separados por comas, por ejemplo lluvia,niebla.",
    "  --environment=PERFIL      despejado, lluvia, tormenta, nieve, niebla u otono.",
    "  --environment-hour=N      Hora ambiental entre 0 y 24 (sin incluir 24).",
    "  --test                    Ejecuta las pruebas automatizadas y sale.",
    "  --test-filter=TEXTO       Ejecuta las pruebas cuyo nombre contiene el texto.",
    "  --platformer-objects=RUTA  Carga un CSV alternativo de objetos del plataformas.",
    "  --benchmark               Mide rendimiento y sale (vsync desactivado).",
    "  --benchmark-colliders[=N] Compara sprites irregulares en Box2D (12 cuerpos por sprite).",
    "  --review-colliders        Abre el visor de colisiones de sprites irregulares.",
    "  --audit-colliders[=ID]    Evalúa tolerancias y sondas sin usar el visor.",
    "  --lighting                Activa sombras, bloom, partículas y luces VFX.",
    "  --radiance-lab            Laboratorio de luz indirecta 2D y campo de distancias.",
    "  --profile=PERFIL          Laboratorio de vistas 2D (top, side, topdown, aerial,",
    "                            isometric, dimetric45 u oblique; admite alias en español).",
    "  --profile-movement=MOV    Movimiento inicial del laboratorio de vistas (4way, 8way,",
    "                            diagonal45, free, platformer, beatEmUp o aerial).",
    "  --profiles[=md|json]      Imprime el catálogo de vistas, movimientos, tipos de juego,",
    "                            compatibilidades y sistemas del motor, y sale.",
    "  --vfx-review=NOMBRE       Vista previa de un efecto de la biblioteca VFX.",
    "  --vfx-seed=N              Semilla reproducible para --vfx-review (def. 7).",
    "  --radiance                Activa la contribución indirecta en la escena cenital.",
    "  --quality=PERFIL          Presupuesto de partículas y radiancia: baja, media o alta.",
    "  --radiance-bounce=N       Ganancia de rebote de 0 a 0.9 (laboratorio).",
    "  --lighting-stress         Añade 32 luces y 32 obstáculos para medir carga.",
    "  --screenshot=RUTA         Dibuja --frames fotogramas, guarda un PNG y sale.",
    "",
    "Opciones:",
    "  --seconds=N               Duración del benchmark en segundos (def. 8).",
    "  --out=RUTA                Informe del benchmark (.md o .json).",
    "  --frames=N                Fotogramas antes de la captura (def. 6).",
    "  --view=VISTA              0|final, 1|albedo, 2|normal, 3|luz, 4|emision.",
    "  --hud=0|1                 Oculta o muestra el HUD en capturas.",
    "  --time=SEGUNDOS           Simula N segundos antes de capturar/medir.",
    "  --size=ANCHOxALTO         Cambia el tamaño de ventana (ej. 1920x1080).",
    "  --vsync=0|1               Fuerza VSync (benchmark: 0 por defecto).",
    "  --audio=0|1              Activa o desactiva el sonido (def. activado).",
    "  --sweep[=0|1]             Activa la luz de barrido (prueba de luz en movimiento).",
    "  --help                    Muestra esta ayuda.",
    "",
    "Controles en la demo:",
    "  WASD / flechas  mover     Shift  correr      Rueda  zoom",
    "  L  luz de barrido         R  recentrar",
    "  F1  mostrar/ocultar HUD   F2  cambiar vista",
    "  F3  pivotes de profundidad  F7  luz indirecta",
    "  Q  calidad (baja/media/alta)  1-7 efectos cenitales",
    "  M  música ambiental        F4  inspector de iluminación",
    "  F12  captura de pantalla  Esc  salir",
  }, "\n")
end

return CLI
