-- Perfiles de vista 2D, proyecciones y compatibilidades con movimientos, juegos y sistemas.
-- Taxonomía basada en «Python Games – Vistas 2D» (Zaragoza Maker Space):
--   Vistas planas: top, side (side-scroller), topdown y aerial (caso especial de topdown).
--   Vistas axonométricas: isometric, dimetric45 (dimétrica 45°) y oblique (caballera).
-- Convenio de mundo: X derecha, Y profundidad (hacia el sur), Z altura.
-- Convenio de pantalla: U derecha, V hacia abajo (LÖVE).
local ViewProfiles = {}

local COS30 = math.sqrt(3) / 2
local COS45 = math.sqrt(2) / 2
local DEPTH_LAYER = 1000000

ViewProfiles.order = { "top", "side", "topdown", "aerial", "isometric", "dimetric45", "oblique" }
ViewProfiles.ids = ViewProfiles.order

ViewProfiles.familyOrder = { "plana", "axonometrica" }
ViewProfiles.families = {
  plana = {
    id = "plana", name = "Vista plana",
    description = "Perspectiva frontal o superior sin ejes axonométricos: Side-Scroller, Top, Top-Down y su caso especial Aérea.",
  },
  axonometrica = {
    id = "axonometrica", name = "Vista axonométrica",
    description = "Proyección con ejes X, Y y Z visibles: Isométrica, Dimétrica 45° y Oblicua (caballera).",
  },
}

-- === Perfiles de vista ===
-- axes: proyección de los vectores unitarios del mundo (x, y, z) a pantalla (u, v).
-- depthMode: flat | layers | ground_y | iso_sum | depth_axis.
-- preservedPlane: nil | "ground" (plano X/Y 1:1) | "front" (plano X/Z 1:1).
-- occlusion: "none" | "cutaway" (los muros delanteros pueden ocultar zonas útiles).
ViewProfiles.profiles = {
  top = {
    id = "top", name = "Top", family = "plana",
    tagline = "Vista plana superior, sin profundidad aparente",
    summary = "El tablero es la pantalla: los elementos no aparentan profundidad y las reglas pueden ser simples (Pong, Space Invaders).",
    projection = "Ortográfica plana (1:1)",
    axes = { x = { 1, 0 }, y = { 0, 1 }, z = { 0, 0 } },
    height = false, depthMode = "flat", preservedPlane = "ground", occlusion = "none", parallax = false,
    defaultMovement = "4way", movements = { "4way", "8way", "diagonal45", "free" },
    notes = {
      "Sin profundidad aparente: X e Y son la propia pantalla.",
      "No hay eje vertical dibujable (Z = 0).",
      "Ideal para arcade, puzzles y shooters cenitales planos.",
      "Para añadir altura o capas aéreas, pasa a Top-Down o Aérea.",
    },
  },
  side = {
    id = "side", name = "Side-Scroller", family = "plana",
    tagline = "Vista lateral plana con capas de parallax",
    summary = "Plataformas y acción lateral. La profundidad se sugiere con capas: lo lejano (nubes, montañas) se mueve menos que el plano de juego.",
    projection = "Ortográfica lateral (X horizontal, Z vertical)",
    axes = { x = { 1, 0 }, y = { 0, 0 }, z = { 0, -1 } },
    height = true, depthMode = "layers", preservedPlane = "front", occlusion = "none", parallax = true,
    defaultMovement = "platformer", movements = { "platformer" },
    notes = {
      "X horizontal y Z vertical; la profundidad Y se resuelve en capas.",
      "Parallax: lejos 0,15× · medio 0,40× · juego 1,00× · primer plano 1,25×.",
      "Movimiento nativo: correr, saltar y caer con gravedad.",
      "Sin muros que oculten zonas: el escenario es un corte lateral.",
    },
  },
  topdown = {
    id = "topdown", name = "Top-Down", family = "plana",
    tagline = "Vista cenital elevada con profundidad aparente",
    summary = "La vista del suelo se levanta respecto al eje vertical: los objetos muestran tapa y frente y se ordenan por su punto de apoyo. Admite los movimientos de cualquier vista plana.",
    projection = "Suelo elevado (Y 0,62; Z hacia arriba)",
    axes = { x = { 1, 0 }, y = { 0, 0.62 }, z = { 0, -1 } },
    height = true, depthMode = "ground_y", preservedPlane = nil, occlusion = "cutaway", parallax = false,
    aerialLayer = true,
    defaultMovement = "4way",
    movements = { "4way", "8way", "diagonal45", "free", "platformer", "beatEmUp", "aerial" },
    notes = {
      "Suelo elevado: X = (1, 0), Y = (0, 0,62), Z = (0, -1).",
      "Admite los movimientos de todas las vistas planas, además de 45°, beat 'em up y vuelo.",
      "En interiores, recorta o vuelve translúcidos los muros delanteros.",
      "Los objetos aéreos son un caso especial: su sombra se proyecta en el suelo.",
    },
  },
  aerial = {
    id = "aerial", name = "Aérea", family = "plana",
    tagline = "Caso especial de Top-Down para objetos voladores",
    summary = "Misma proyección que Top-Down con una capa aérea: naves y objetos voladores se dibujan sobre el escenario y proyectan su sombra en las capas inferiores.",
    projection = "Suelo elevado (Y 0,62; Z hacia arriba) + capa aérea",
    axes = { x = { 1, 0 }, y = { 0, 0.62 }, z = { 0, -1 } },
    height = true, depthMode = "ground_y", preservedPlane = nil, occlusion = "cutaway", parallax = false,
    aerialLayer = true,
    defaultMovement = "aerial",
    movements = { "4way", "8way", "diagonal45", "free", "platformer", "beatEmUp", "aerial" },
    notes = {
      "Comparte ejes con Top-Down: los sprites de suelo se reutilizan tal cual.",
      "Los objetos voladores viven en una capa superior con altitud Z.",
      "Su sombra se proyecta sobre el suelo y se dibuja antes de los objetos de tierra.",
      "Especial para shooters aéreos, tráfico aéreo y combate con naves.",
    },
  },
  isometric = {
    id = "isometric", name = "Isométrica", family = "axonometrica",
    tagline = "Axonométrica con tres ejes de igual proporción",
    summary = "Los tres ejes tienen la misma longitud en pantalla y forman 120°: X e Y bajan en diagonal ±30° y Z sube. Sus proporciones simétricas permiten reutilizar sprites y ordenar por X + Y + Z.",
    projection = "Axonométrica isométrica (30° / 30° / vertical)",
    axes = { x = { COS30, 0.5 }, y = { -COS30, 0.5 }, z = { 0, -1 } },
    height = true, depthMode = "iso_sum", preservedPlane = nil, occlusion = "cutaway", parallax = false,
    defaultMovement = "8way", movements = { "4way", "8way", "diagonal45", "free", "beatEmUp" },
    notes = {
      "Ejes iguales: |X| = |Y| = |Z| = 1 y ángulos de 120°.",
      "Reutiliza sprites dentro de la misma proporción iso; otras axonométricas no sirven.",
      "Orden de dibujo por X + Y + Z, de atrás hacia delante.",
      "En interiores conviene recortar techos y muros altos.",
    },
  },
  dimetric45 = {
    id = "dimetric45", name = "Dimétrica 45°", family = "axonometrica",
    tagline = "Axonométrica con ejes de suelo a 45°",
    summary = "Dos ejes de suelo iguales inclinados 45° y un eje vertical distinto (1,15). El rombo del suelo es un cuadrado girado 45°; los sprites isométricos no conservan sus proporciones.",
    projection = "Axonométrica dimétrica (45° / 45° / vertical 1,15)",
    axes = { x = { COS45, COS45 }, y = { -COS45, COS45 }, z = { 0, -1.15 } },
    height = true, depthMode = "iso_sum", preservedPlane = nil, occlusion = "cutaway", parallax = false,
    defaultMovement = "8way", movements = { "4way", "8way", "diagonal45", "free", "beatEmUp" },
    notes = {
      "Dos ejes iguales (|X| = |Y| = 1) y vertical distinto (|Z| = 1,15): es dimétrica.",
      "El suelo forma rombos cuadrados girados 45°.",
      "No reutilices sprites isométricos: cambian las proporciones de los ejes.",
      "Orden de dibujo por X + Y + Z, de atrás hacia delante.",
    },
  },
  oblique = {
    id = "oblique", name = "Oblicua (caballera)", family = "axonometrica",
    tagline = "Axonométrica oblicua con la cara frontal plana",
    summary = "La cara frontal (X, Z) se proyecta plana y sin deformación: las curvas y los sprites laterales se reutilizan tal cual. La profundidad Y retrocede en diagonal.",
    projection = "Oblicua / caballera (frente 1:1; profundidad -0,65, 0,45)",
    axes = { x = { 1, 0 }, y = { -0.65, 0.45 }, z = { 0, -1 } },
    height = true, depthMode = "depth_axis", preservedPlane = "front", occlusion = "cutaway", parallax = false,
    defaultMovement = "8way", movements = { "4way", "8way", "diagonal45", "free", "beatEmUp" },
    notes = {
      "Cara frontal 1:1: X = (1, 0) y Z = (0, -1); admite arte lateral sin deformar curvas.",
      "La profundidad Y retrocede en diagonal (-0,65, 0,45).",
      "Orden de dibujo por Y (profundidad) con desempate por Z.",
      "El arte de profundidad cuesta más; ideal para aventuras y acción con carriles.",
    },
  },
}

-- === Esquemas de movimiento ===
ViewProfiles.movementOrder = { "4way", "8way", "diagonal45", "free", "platformer", "beatEmUp", "aerial" }
ViewProfiles.movements = {
  ["4way"] = {
    id = "4way", name = "4 direcciones", short = "4-way",
    description = "Arriba, abajo, izquierda y derecha sobre el plano del suelo; sin diagonales.",
    plane = "ground", diagonal = false, diagonalOnly = false, jump = false, altitude = false,
  },
  ["8way"] = {
    id = "8way", name = "8 direcciones", short = "8-way",
    description = "Cardinales y diagonales sobre el suelo, normalizadas.",
    plane = "ground", diagonal = true, diagonalOnly = false, jump = false, altitude = false,
  },
  diagonal45 = {
    id = "diagonal45", name = "Diagonal 45°", short = "45°",
    description = "Solo diagonales a 45° para movimiento u orientación, como variante de Top-Down.",
    plane = "ground", diagonal = true, diagonalOnly = true, jump = false, altitude = false,
  },
  free = {
    id = "free", name = "Libre 360°", short = "360°",
    description = "Dirección continua de 360° sobre el suelo (twin-stick, analógico, puntería libre).",
    plane = "ground", diagonal = true, diagonalOnly = false, jump = false, altitude = false, analog = true,
  },
  platformer = {
    id = "platformer", name = "Lateral con salto", short = "plataformas",
    description = "Correr en horizontal, saltar y caer con gravedad (side-scroller).",
    plane = "side", diagonal = false, diagonalOnly = false, jump = true, altitude = false,
  },
  beatEmUp = {
    id = "beatEmUp", name = "Lateral con profundidad", short = "beat 'em up",
    description = "Izquierda/derecha, carriles de profundidad y salto: el movimiento lateral de Side-Scroller sobre un suelo Top-Down.",
    plane = "ground", diagonal = true, diagonalOnly = false, jump = true, altitude = false,
  },
  aerial = {
    id = "aerial", name = "Vuelo con altitud", short = "vuelo",
    description = "Desplazamiento en el plano y altitud (subir/bajar) con sombra proyectada.",
    plane = "ground", diagonal = true, diagonalOnly = false, jump = false, altitude = true,
  },
}

-- === Alias ===
-- Se normalizan a minúsculas, sin acentos y con guiones.
ViewProfiles.profileAliases = {
  top = "top", ["top-view"] = "top", ["vista-top"] = "top", ["vista-superior"] = "top",
  superior = "top", ["cenital-plana"] = "top",
  side = "side", ["side-scroller"] = "side", sidescroller = "side", lateral = "side", ["vista-lateral"] = "side",
  topdown = "topdown", ["top-down"] = "topdown", cenital = "topdown", ["vista-cenital"] = "topdown",
  ["3/4"] = "topdown", ["tres-cuartos"] = "topdown",
  aerial = "aerial", aerea = "aerial", aereo = "aerial", ["vista-aerea"] = "aerial",
  isometric = "isometric", isometrica = "isometric", isometrico = "isometric", iso = "isometric",
  dimetric45 = "dimetric45", dimetric = "dimetric45", dimetrica = "dimetric45", dimetrico = "dimetric45",
  ["dimetrica-45"] = "dimetric45", ["dimetrico-45"] = "dimetric45", ["45-dimetric"] = "dimetric45",
  ["dimetrica-45°"] = "dimetric45", ["dimetrico-45°"] = "dimetric45", ["45°"] = "dimetric45",
  ["45"] = "dimetric45",
  oblique = "oblique", oblicua = "oblique", oblicuo = "oblique", caballera = "oblique",
  ["perspectiva-caballera"] = "oblique",
}

ViewProfiles.movementAliases = {
  ["4way"] = "4way", ["4-way"] = "4way", ["4"] = "4way", ["4-direcciones"] = "4way", ["cuatro-direcciones"] = "4way",
  ["4-dir"] = "4way", cardinal = "4way",
  ["8way"] = "8way", ["8-way"] = "8way", ["8"] = "8way", ["8-direcciones"] = "8way", ["ocho-direcciones"] = "8way",
  ["8-dir"] = "8way", octogonal = "8way",
  diagonal45 = "diagonal45", diagonal = "diagonal45", ["diagonal-45"] = "diagonal45",
  diagonales = "diagonal45", ["45"] = "diagonal45",
  free = "free", libre = "free", ["libre-360"] = "free", ["360"] = "free", ["360-grados"] = "free",
  analogico = "free",
  platformer = "platformer", plataformas = "platformer", lateral = "platformer",
  ["plataformas-lateral"] = "platformer", salto = "platformer",
  beatEmUp = "beatEmUp", beatemup = "beatEmUp", ["beat-em-up"] = "beatEmUp",
  ["beat-'em-up"] = "beatEmUp", ["beat'em-up"] = "beatEmUp",
  ["lateral-con-profundidad"] = "beatEmUp", carriles = "beatEmUp",
  aerial = "aerial", vuelo = "aerial", aereo = "aerial", altitud = "aerial",
  ["vuelo-altitud"] = "aerial", volar = "aerial",
}

-- === Tipos de juego ===
-- primary: vista recomendada principal. alternatives: otras vistas recomendadas que soportan todos los movimientos.
-- movements: el primero es el movimiento por defecto sugerido para el tipo de juego.
ViewProfiles.gameTypeOrder = {
  "arcade", "shmup", "plataformas", "rpg-cenital", "twin-stick", "beat-em-up", "shooter-aereo",
  "estrategia-isometrica", "puzzle-isometrico", "granja-diorama", "arcade-dimetrico",
  "aventura-caballera", "accion-caballera",
}
ViewProfiles.gameTypes = {
  arcade = {
    name = "Arcade clásico", primary = "top", alternatives = {}, movements = { "4way" },
    examples = "Pong, Space Invaders",
    summary = "Reglas simples y pantalla-tablero, sin profundidad aparente.",
  },
  shmup = {
    name = "Matamarcianos", primary = "top", alternatives = { "aerial" }, movements = { "8way", "free" },
    examples = "Galaga, Ikaruga, Geometry Wars",
    summary = "Naves sobre un plano; la variante Aérea añade altitud y sombras proyectadas.",
  },
  plataformas = {
    name = "Plataformas (side-scroller)", primary = "side", alternatives = {}, movements = { "platformer" },
    examples = "Super Mario Bros., Metroid, Celeste",
    summary = "Salto y gravedad laterales; la profundidad se sugiere con parallax por capas.",
  },
  ["rpg-cenital"] = {
    name = "RPG / aventura cenital", primary = "topdown", alternatives = {}, movements = { "4way", "8way", "diagonal45" },
    examples = "The Legend of Zelda: A Link to the Past, Chrono Trigger, Stardew Valley",
    summary = "Exploración y combate sobre suelo elevado; admite rejilla de 4 u 8 direcciones o diagonales a 45°.",
  },
  ["twin-stick"] = {
    name = "Shooter twin-stick", primary = "topdown", alternatives = { "top", "aerial" }, movements = { "8way", "free" },
    examples = "Robotron: 2084, Enter the Gungeon, Nuclear Throne",
    summary = "Movimiento y puntería libre; funciona en Top-Down, Top plano o Aérea con drones.",
  },
  ["beat-em-up"] = {
    name = "Beat 'em up", primary = "topdown", alternatives = { "oblique", "aerial" }, movements = { "beatEmUp" },
    examples = "Double Dragon, Streets of Rage, Castle Crashers",
    summary = "Movimiento lateral de Side-Scroller con carriles de profundidad y salto sobre un suelo Top-Down.",
  },
  ["shooter-aereo"] = {
    name = "Shooter aéreo", primary = "aerial", alternatives = { "topdown" }, movements = { "aerial", "free" },
    examples = "1942, Sky Force, Fire Shark",
    summary = "Naves y objetos voladores sobre capas de suelo, con sombra proyectada y altitud controlable.",
  },
  ["estrategia-isometrica"] = {
    name = "Estrategia isométrica", primary = "isometric", alternatives = { "dimetric45" }, movements = { "4way", "8way" },
    examples = "Age of Empires II, Into the Breach, Commandos",
    summary = "Rejilla y unidades sobre rombos simétricos; la isométrica permite reutilizar sprites y ordenar por X + Y + Z.",
  },
  ["puzzle-isometrico"] = {
    name = "Puzzle isométrico", primary = "isometric", alternatives = { "dimetric45", "oblique" }, movements = { "4way", "8way" },
    examples = "Q*bert, Marble Madness, Monument Valley",
    summary = "Bloques, plataformas y laberintos en rombos; la caballera es alternativa si la cara frontal debe quedar plana.",
  },
  ["granja-diorama"] = {
    name = "Granja / diorama", primary = "dimetric45", alternatives = { "isometric" }, movements = { "4way", "8way" },
    examples = "SimCity 2000, Farm Together, The Sims",
    summary = "Dioramas y granjas con azulejos en rombo a 45° (dimétrica) o isométrica clásica.",
  },
  ["arcade-dimetrico"] = {
    name = "Arcade dimétrico", primary = "dimetric45", alternatives = { "isometric" }, movements = { "8way", "free" },
    examples = "Snake Rattle 'n' Roll, Sonic 3D Blast, Marble Madness",
    summary = "Acción y carreras sobre rombos a 45° con escala dimétrica; los sprites isométricos no se reutilizan.",
  },
  ["aventura-caballera"] = {
    name = "Aventura caballera", primary = "oblique", alternatives = {}, movements = { "4way", "8way", "free" },
    examples = "Aventuras gráficas y exploración con fondos en caballera",
    summary = "Cara frontal plana para curvas y personajes sin deformar; la profundidad retrocede en diagonal.",
  },
  ["accion-caballera"] = {
    name = "Acción caballera", primary = "oblique", alternatives = { "topdown" }, movements = { "beatEmUp" },
    examples = "Beat 'em ups y acción lateral con carriles de profundidad",
    summary = "Movimiento lateral con salto y carriles de profundidad; la cara frontal plana simplifica el arte.",
  },
}

-- === Características y sistemas del motor ===
ViewProfiles.featureOrder = {
  "pseudoDepth", "depthSort", "height", "parallax", "aerialShadows",
  "wallCutaway", "frontPlaneFlat", "groundPlaneFlat",
}
ViewProfiles.featureNames = {
  pseudoDepth = "Profundidad aparente",
  depthSort = "Orden por profundidad",
  height = "Eje vertical (Z)",
  parallax = "Parallax por capas",
  aerialShadows = "Sombras de objetos aéreos",
  wallCutaway = "Recorte de muros",
  frontPlaneFlat = "Cara frontal plana (1:1)",
  groundPlaneFlat = "Plano de suelo 1:1",
}

ViewProfiles.depthModes = {
  flat = "Sin orden por profundidad (capas)",
  layers = "Por capas (parallax)",
  ground_y = "Por Y del punto de apoyo",
  iso_sum = "Por X + Y + Z",
  depth_axis = "Por eje Y (profundidad), desempate Z",
}
ViewProfiles.occlusionNames = {
  none = "No requiere recorte",
  cutaway = "Recorte de muros delanteros",
}

local ALL_VIEWS = { "top", "side", "topdown", "aerial", "isometric", "dimetric45", "oblique" }

ViewProfiles.systemOrder = {
  "renderer", "animation", "physics", "vfx", "audio", "environment", "weather",
  "topdown_weather", "reactive_mist", "topdown_depth", "sprite_collider",
  "deferred_lighting", "scene_editor",
}
ViewProfiles.systems = {
  renderer = {
    name = "Renderizador 2D (sprites, cámara, lotes)", views = ALL_VIEWS,
    note = "Trabaja en coordenadas de pantalla; el perfil proyecta el mundo antes de dibujar.",
  },
  animation = {
    name = "Animador por estados y atlas", views = ALL_VIEWS,
    note = "Independiente de la proyección: anima sprites ya proyectados.",
  },
  physics = {
    name = "Física Box2D (mundo lógico)", views = ALL_VIEWS,
    note = "Box2D opera en el mundo lógico; la gravedad y los ejes de colisión se eligen según el movimiento.",
  },
  vfx = {
    name = "VFX, partículas y luces temporales", views = ALL_VIEWS,
    note = "Efectos en pantalla compatibles con cualquier proyección.",
  },
  audio = {
    name = "Audio procedural", views = ALL_VIEWS,
    note = "Sin dependencia de la vista.",
  },
  environment = {
    name = "Director ambiental", views = { "top", "side", "topdown", "aerial" },
    note = "Usa el adaptador lateral (side) o el cenital (top/topdown/aerial); las axonométricas necesitan adaptador.",
  },
  weather = {
    name = "Clima lateral (weather / ambient_effects)", views = { "side" },
    note = "Lluvia, nieve, niebla, hojas, noche, luciérnagas y rayo sobre superficies laterales.",
  },
  topdown_weather = {
    name = "Clima cenital (topdown_weather)", views = { "top", "topdown", "aerial" },
    note = "Efectos en pantalla; comprobado en la demo cenital y reutilizable en Top y Aérea.",
  },
  reactive_mist = {
    name = "Niebla reactiva (reactive_clouds)", views = { "side", "topdown", "aerial" },
    note = "Niebla deformable en el plano de pantalla.",
  },
  topdown_depth = {
    name = "Profundidad por pivote (topdown.lua)", views = { "topdown", "aerial" },
    note = "Pivote de suelo y elevación aparente; Aérea comparte la misma proyección.",
  },
  sprite_collider = {
    name = "Colliders por alfa (sprite_collider)", views = { "top", "side", "topdown", "aerial" },
    note = "Máscaras en pantalla; en axonométricas conviene colisionar en el plano lógico (Box2D).",
  },
  deferred_lighting = {
    name = "Iluminación diferida y radiancia", views = { "topdown", "aerial" },
    note = "G-buffer, luces, bloom y radiancia; el pipeline actual está verificado en la proyección cenital.",
  },
  scene_editor = {
    name = "Editores de niveles laterales", views = { "side" },
    note = "Estación de salto y Ruinas del Dosel.",
  },
}

-- === Utilidades internas ===
-- Los patrones de Lua 5.1 operan por bytes: los acentos se pliegan con reemplazos literales UTF-8.
local FOLD = {
  { "Á", "a" }, { "É", "e" }, { "Í", "i" }, { "Ó", "o" }, { "Ú", "u" }, { "Ü", "u" }, { "Ñ", "n" },
  { "á", "a" }, { "é", "e" }, { "í", "i" }, { "ó", "o" }, { "ú", "u" }, { "ü", "u" }, { "ñ", "n" },
}

local function normalize(value)
  if type(value) ~= "string" then return nil end
  local text = value:lower()
  for i = 1, #FOLD do
    text = text:gsub(FOLD[i][1], FOLD[i][2])
  end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  text = text:gsub("[_%s]+", "-")
  return text
end
ViewProfiles.normalize = normalize

local function resolveIn(aliases, value)
  local key = normalize(value)
  if not key then return nil end
  return aliases[key]
end

local function copyList(list)
  local out = {}
  for i = 1, #list do out[i] = list[i] end
  return out
end

local function isValidView(id)
  return type(id) == "string" and ViewProfiles.profiles[id] ~= nil
end

-- Conjuntos derivados y valores por defecto de cada perfil.
for _, id in ipairs(ViewProfiles.order) do
  local p = ViewProfiles.profiles[id]
  p.movementSet = {}
  for _, m in ipairs(p.movements) do p.movementSet[m] = true end
  p.features = {
    pseudoDepth = p.depthMode ~= "flat" and p.depthMode ~= "layers",
    depthSort = p.depthMode ~= "flat" and p.depthMode ~= "layers",
    height = p.height == true,
    parallax = p.parallax == true,
    aerialShadows = p.aerialLayer == true,
    wallCutaway = p.occlusion == "cutaway",
    frontPlaneFlat = p.preservedPlane == "front",
    groundPlaneFlat = p.preservedPlane == "ground",
  }
end

for _, p in pairs(ViewProfiles.profiles) do p.aliases = nil end

-- Listas derivadas de compatibilidad.
ViewProfiles.movementViews = {}
for _, mid in ipairs(ViewProfiles.movementOrder) do
  local list = {}
  for _, vid in ipairs(ViewProfiles.order) do
    if ViewProfiles.profiles[vid].movementSet[mid] then list[#list + 1] = vid end
  end
  ViewProfiles.movementViews[mid] = list
end

for _, id in ipairs(ViewProfiles.systemOrder) do
  local system = ViewProfiles.systems[id]
  system.id = id
  system.viewSet = {}
  for _, view in ipairs(system.views) do system.viewSet[view] = true end
end

-- === Resolución de perfiles y movimientos ===
function ViewProfiles.resolve(value)
  return resolveIn(ViewProfiles.profileAliases, value)
end

function ViewProfiles.resolveMovement(value)
  return resolveIn(ViewProfiles.movementAliases, value)
end

function ViewProfiles.get(value)
  local id = ViewProfiles.resolve(value)
  if not id or not isValidView(id) then
    error("Unknown view profile: " .. tostring(value), 2)
  end
  return ViewProfiles.profiles[id]
end

function ViewProfiles.getMovement(value)
  local id = ViewProfiles.resolveMovement(value)
  if not id or not ViewProfiles.movements[id] then
    error("Unknown movement scheme: " .. tostring(value), 2)
  end
  return ViewProfiles.movements[id]
end

function ViewProfiles.has(value)
  return ViewProfiles.resolve(value) ~= nil
end

function ViewProfiles.list()
  local out = {}
  for i, id in ipairs(ViewProfiles.order) do
    local p = ViewProfiles.profiles[id]
    out[i] = p
  end
  return out
end

-- === Proyección ===
-- Proyecta un punto o delta del mundo (x, y, z) a pantalla (u, v).
function ViewProfiles.project(value, x, y, z)
  local a = ViewProfiles.get(value).axes
  x, y, z = x or 0, y or 0, z or 0
  return a.x[1] * x + a.y[1] * y + a.z[1] * z,
         a.x[2] * x + a.y[2] * y + a.z[2] * z
end

-- Inversa en el plano del suelo (z = 0). Devuelve nil, motivo si la vista no tiene suelo invertible (side).
function ViewProfiles.unprojectGround(value, u, v)
  local p = ViewProfiles.get(value)
  local ax, ay = p.axes.x, p.axes.y
  local det = ax[1] * ay[2] - ax[2] * ay[1]
  if math.abs(det) < 1e-9 then
    return nil, "La vista " .. p.id .. " no tiene un plano de suelo invertible"
  end
  return (ay[2] * u - ay[1] * v) / det, (ax[1] * v - ax[2] * u) / det
end

-- Inversa de la cara frontal (plano X/Z 1:1) para las vistas que la conservan (side y oblique).
-- `depth` es la coordenada Y del plano frontal (0 por defecto).
function ViewProfiles.unprojectFront(value, u, v, depth)
  local p = ViewProfiles.get(value)
  if p.preservedPlane ~= "front" then
    return nil, "La vista " .. p.id .. " no conserva la cara frontal 1:1"
  end
  local a = p.axes
  local y = depth or 0
  local u2, v2 = u - a.y[1] * y, v - a.y[2] * y
  local ax, az = a.x, a.z
  local det = ax[1] * az[2] - az[1] * ax[2]
  local x = (az[2] * u2 - az[1] * v2) / det
  local z = (ax[1] * v2 - ax[2] * u2) / det
  return x, y, z
end

function ViewProfiles.axisLengths(value)
  local a = ViewProfiles.get(value).axes
  local function len(axis) return math.sqrt(axis[1] * axis[1] + axis[2] * axis[2]) end
  return { x = len(a.x), y = len(a.y), z = len(a.z) }
end

-- ¿Todos los ejes visibles (longitud > 0) tienen la misma longitud en pantalla?
function ViewProfiles.hasUniformAxes(value)
  local lens = ViewProfiles.axisLengths(value)
  local reference = nil
  for _, axis in ipairs({ "x", "y", "z" }) do
    if lens[axis] > 1e-9 then
      if not reference then reference = lens[axis]
      elseif math.abs(lens[axis] - reference) > 1e-6 then return false end
    end
  end
  return reference ~= nil
end

-- === Profundidad (painter's algorithm) ===
-- `layer` es una capa lógica (0 = suelo; valores mayores se dibujan después).
function ViewProfiles.depthKey(value, x, y, z, layer)
  local p = ViewProfiles.get(value)
  x, y, z = x or 0, y or 0, z or 0
  local base = (layer or 0) * DEPTH_LAYER
  local mode = p.depthMode
  if mode == "flat" then
    return base
  elseif mode == "layers" then
    return base + y
  elseif mode == "ground_y" then
    return base + y
  elseif mode == "iso_sum" then
    return base + x + y + z
  elseif mode == "depth_axis" then
    return base + y + z * 0.001
  end
  return base
end

-- === Movimientos ===
function ViewProfiles.supportsMovement(viewId, movementId)
  local p = ViewProfiles.get(viewId)
  local m = ViewProfiles.getMovement(movementId)
  return p.movementSet[m.id] == true
end

function ViewProfiles.movementsFor(viewId)
  return copyList(ViewProfiles.get(viewId).movements)
end

function ViewProfiles.viewsForMovement(movementId)
  local m = ViewProfiles.getMovement(movementId)
  return copyList(ViewProfiles.movementViews[m.id])
end

function ViewProfiles.compatibilityMatrix()
  local cells = {}
  for _, vid in ipairs(ViewProfiles.order) do
    cells[vid] = {}
    for _, mid in ipairs(ViewProfiles.movementOrder) do
      cells[vid][mid] = ViewProfiles.profiles[vid].movementSet[mid] == true
    end
  end
  return { views = ViewProfiles.order, movements = ViewProfiles.movementOrder, cells = cells }
end

-- === Reutilización de sprites ===
-- Devuelve { level = "identical" | "front-plane" | "none", full, frontPlane, note }.
function ViewProfiles.spriteCompatibility(fromValue, toValue)
  local from, to = ViewProfiles.get(fromValue), ViewProfiles.get(toValue)
  if from.id == to.id then
    return {
      level = "identical", full = true, frontPlane = true,
      note = "Mismo perfil: arte 100 % reutilizable.",
    }
  end
  local sameAxes = true
  for _, axis in ipairs({ "x", "y", "z" }) do
    local a, b = from.axes[axis], to.axes[axis]
    if math.abs(a[1] - b[1]) > 1e-9 or math.abs(a[2] - b[2]) > 1e-9 then
      sameAxes = false
      break
    end
  end
  if sameAxes then
    return {
      level = "identical", full = true, frontPlane = true,
      note = "Misma proyección de ejes: el arte se reutiliza tal cual (solo cambia la capa aérea).",
    }
  end
  if from.preservedPlane == "front" and to.preservedPlane == "front" then
    return {
      level = "front-plane", full = false, frontPlane = true,
      note = "La cara frontal (X, Z) es 1:1 en ambas: los sprites frontales se reutilizan sin deformar curvas; el arte de profundidad no.",
    }
  end
  return {
    level = "none", full = false, frontPlane = false,
    note = "Las proporciones de los ejes cambian: no reutilices sprites sin redibujarlos.",
  }
end

function ViewProfiles.canReuseSprites(fromValue, toValue)
  return ViewProfiles.spriteCompatibility(fromValue, toValue).full
end

function ViewProfiles.canReuseFrontPlane(fromValue, toValue)
  return ViewProfiles.spriteCompatibility(fromValue, toValue).frontPlane
end

-- === Tipos de juego ===
function ViewProfiles.resolveGameType(value)
  local key = normalize(value)
  if not key then return nil end
  if ViewProfiles.gameTypes[key] then return key end
  for _, id in ipairs(ViewProfiles.gameTypeOrder) do
    if normalize(ViewProfiles.gameTypes[id].name) == key then return id end
  end
  return nil
end

function ViewProfiles.getGameType(value)
  local id = ViewProfiles.resolveGameType(value)
  if not id then error("Unknown game type: " .. tostring(value), 2) end
  return ViewProfiles.gameTypes[id], id
end

function ViewProfiles.profilesForGameType(value)
  local game = ViewProfiles.getGameType(value)
  local out = { game.primary }
  for _, id in ipairs(game.alternatives) do out[#out + 1] = id end
  return out
end

function ViewProfiles.supportsGameType(viewId, gameTypeValue)
  local p = ViewProfiles.get(viewId)
  for _, id in ipairs(ViewProfiles.profilesForGameType(gameTypeValue)) do
    if id == p.id then return true end
  end
  return false
end

function ViewProfiles.gameTypesForView(viewId)
  local p = ViewProfiles.get(viewId)
  local out = {}
  for _, id in ipairs(ViewProfiles.gameTypeOrder) do
    local game = ViewProfiles.gameTypes[id]
    if game.primary == p.id then
      out[#out + 1] = id
    else
      for _, alt in ipairs(game.alternatives) do
        if alt == p.id then out[#out + 1] = id; break end
      end
    end
  end
  return out
end

function ViewProfiles.gameTypesForMovement(movementValue)
  local m = ViewProfiles.getMovement(movementValue)
  local out = {}
  for _, id in ipairs(ViewProfiles.gameTypeOrder) do
    for _, movement in ipairs(ViewProfiles.gameTypes[id].movements) do
      if movement == m.id then out[#out + 1] = id; break end
    end
  end
  return out
end

-- === Características y sistemas ===
function ViewProfiles.features(viewId)
  return ViewProfiles.get(viewId).features
end

function ViewProfiles.hasFeature(viewId, featureId)
  local features = ViewProfiles.get(viewId).features
  if features[featureId] == nil then error("Unknown view feature: " .. tostring(featureId), 2) end
  return features[featureId] == true
end

function ViewProfiles.featureMatrix()
  local cells = {}
  for _, vid in ipairs(ViewProfiles.order) do
    cells[vid] = {}
    local features = ViewProfiles.profiles[vid].features
    for _, fid in ipairs(ViewProfiles.featureOrder) do cells[vid][fid] = features[fid] == true end
  end
  return { views = ViewProfiles.order, features = ViewProfiles.featureOrder, cells = cells }
end

function ViewProfiles.getSystem(systemId)
  local system = ViewProfiles.systems[systemId]
  if not system then error("Unknown engine system: " .. tostring(systemId), 2) end
  return system
end

function ViewProfiles.supportsSystem(viewId, systemId)
  local p = ViewProfiles.get(viewId)
  local system = ViewProfiles.getSystem(systemId)
  return system.viewSet[p.id] == true
end

function ViewProfiles.systemsFor(viewId)
  local p = ViewProfiles.get(viewId)
  local out = {}
  for _, id in ipairs(ViewProfiles.systemOrder) do
    if ViewProfiles.systems[id].viewSet[p.id] then out[#out + 1] = id end
  end
  return out
end

function ViewProfiles.viewsForSystem(systemId)
  return copyList(ViewProfiles.getSystem(systemId).views)
end

-- === Validación ===
function ViewProfiles.validate()
  local issues = {}
  local function issue(message) issues[#issues + 1] = message end
  local seenViews, seenMovements, seenGames = {}, {}, {}

  if #ViewProfiles.order ~= 7 then issue("Se esperaban 7 perfiles de vista") end
  for _, id in ipairs(ViewProfiles.order) do
    if seenViews[id] then issue("Perfil duplicado: " .. id) end
    seenViews[id] = true
    local p = ViewProfiles.profiles[id]
    if not p then
      issue("Falta el perfil " .. id)
    else
      if p.id ~= id then issue("El perfil " .. id .. " tiene id incoherente") end
      if type(p.name) ~= "string" or p.name == "" then issue("Perfil sin nombre: " .. id) end
      if not ViewProfiles.families[p.family] then issue("Familia inválida en " .. id) end
      if type(p.axes) ~= "table" then issue("Ejes ausentes en " .. id) end
      for _, axis in ipairs({ "x", "y", "z" }) do
        local a = p.axes and p.axes[axis]
        if type(a) ~= "table" or type(a[1]) ~= "number" or type(a[2]) ~= "number" then
          issue("Eje " .. axis .. " inválido en " .. id)
        end
      end
      if not ViewProfiles.depthModes[p.depthMode] then issue("Modo de profundidad inválido en " .. id) end
      if not ViewProfiles.occlusionNames[p.occlusion] then issue("Oclusión inválida en " .. id) end
      if type(p.notes) ~= "table" or #p.notes == 0 then issue("Notas ausentes en " .. id) end
      if ViewProfiles.resolve(id) ~= id then issue("El alias canónico no resuelve a " .. id) end
      for _, movement in ipairs(p.movements or {}) do
        if not ViewProfiles.movements[movement] then issue("Movimiento desconocido " .. movement .. " en " .. id) end
      end
      if not p.movementSet[p.defaultMovement] then
        issue("El movimiento por defecto de " .. id .. " no es compatible")
      end
      for _, fid in ipairs(ViewProfiles.featureOrder) do
        if p.features[fid] == nil then issue("Característica " .. fid .. " ausente en " .. id) end
      end
    end
  end

  if #ViewProfiles.movementOrder ~= 7 then issue("Se esperaban 7 esquemas de movimiento") end
  for _, id in ipairs(ViewProfiles.movementOrder) do
    if seenMovements[id] then issue("Movimiento duplicado: " .. id) end
    seenMovements[id] = true
    local m = ViewProfiles.movements[id]
    if not m or m.id ~= id then issue("Movimiento inválido: " .. id) end
    if ViewProfiles.resolveMovement(id) ~= id then issue("El alias canónico no resuelve al movimiento " .. id) end
  end

  -- Reglas del artículo: Top-Down admite los movimientos de las vistas planas.
  for _, movement in ipairs(ViewProfiles.profiles.top.movements) do
    if not ViewProfiles.profiles.topdown.movementSet[movement] then
      issue("Top-Down debería admitir el movimiento de Top: " .. movement)
    end
  end
  for _, movement in ipairs(ViewProfiles.profiles.side.movements) do
    if not ViewProfiles.profiles.topdown.movementSet[movement] then
      issue("Top-Down debería admitir el movimiento de Side-Scroller: " .. movement)
    end
  end
  -- Aérea es un caso especial de Top-Down: misma proyección.
  local topdown, aerial = ViewProfiles.profiles.topdown, ViewProfiles.profiles.aerial
  for _, axis in ipairs({ "x", "y", "z" }) do
    if topdown.axes[axis][1] ~= aerial.axes[axis][1] or topdown.axes[axis][2] ~= aerial.axes[axis][2] then
      issue("Aérea debe compartir los ejes de Top-Down (" .. axis .. ")")
    end
  end

  local primaryCount = {}
  for _, id in ipairs(ViewProfiles.gameTypeOrder) do
    if seenGames[id] then issue("Tipo de juego duplicado: " .. id) end
    seenGames[id] = true
    local game = ViewProfiles.gameTypes[id]
    if not game then
      issue("Falta el tipo de juego " .. id)
    else
      if type(game.name) ~= "string" or game.name == "" then issue("Tipo de juego sin nombre: " .. id) end
      if type(game.examples) ~= "string" or game.examples == "" then issue("Tipo de juego sin ejemplos: " .. id) end
      if type(game.summary) ~= "string" or game.summary == "" then issue("Tipo de juego sin resumen: " .. id) end
      if not isValidView(game.primary) then
        issue("Vista principal inválida en " .. id)
      else
        primaryCount[game.primary] = (primaryCount[game.primary] or 0) + 1
        if type(game.movements) ~= "table" or #game.movements == 0 then
          issue("Tipo de juego sin movimientos: " .. id)
        else
          for _, movement in ipairs(game.movements) do
            if not ViewProfiles.movements[movement] then
              issue("Movimiento desconocido " .. movement .. " en " .. id)
            elseif not ViewProfiles.profiles[game.primary].movementSet[movement] then
              issue("La vista principal de " .. id .. " no admite " .. movement)
            end
          end
        end
      end
      local altSeen = {}
      for _, alt in ipairs(game.alternatives or {}) do
        if altSeen[alt] then issue("Alternativa duplicada " .. alt .. " en " .. id) end
        altSeen[alt] = true
        if alt == game.primary then issue("La alternativa repite la vista principal en " .. id) end
        if not isValidView(alt) then
          issue("Alternativa inválida " .. tostring(alt) .. " en " .. id)
        else
          for _, movement in ipairs(game.movements or {}) do
            if not ViewProfiles.profiles[alt].movementSet[movement] then
              issue("La alternativa " .. alt .. " de " .. id .. " no admite " .. movement)
            end
          end
        end
      end
    end
  end
  for _, id in ipairs(ViewProfiles.order) do
    if not primaryCount[id] then issue("Ningún tipo de juego usa la vista " .. id .. " como principal") end
  end

  for _, id in ipairs(ViewProfiles.systemOrder) do
    local system = ViewProfiles.systems[id]
    if not system then
      issue("Falta el sistema " .. id)
    else
      if type(system.name) ~= "string" or system.name == "" then issue("Sistema sin nombre: " .. id) end
      if type(system.views) ~= "table" or #system.views == 0 then issue("Sistema sin vistas: " .. id) end
      for _, view in ipairs(system.views or {}) do
        if not isValidView(view) then issue("Vista desconocida " .. tostring(view) .. " en el sistema " .. id) end
      end
    end
  end

  -- Propiedades geométricas del artículo.
  if not ViewProfiles.hasUniformAxes("isometric") then issue("La isométrica debe tener los tres ejes iguales") end
  local dm = ViewProfiles.axisLengths("dimetric45")
  if math.abs(dm.x - dm.y) > 1e-6 or math.abs(dm.x - dm.z) < 1e-3 then
    issue("La dimétrica 45° debe tener dos ejes iguales y el vertical distinto")
  end
  local oblique = ViewProfiles.profiles.oblique
  if oblique.axes.x[1] ~= 1 or oblique.axes.x[2] ~= 0 or oblique.axes.z[1] ~= 0 or oblique.axes.z[2] ~= -1 then
    issue("La caballera debe conservar la cara frontal 1:1")
  end
  return #issues == 0, issues
end

-- === Resumen e informes ===
function ViewProfiles.summary()
  return {
    views = #ViewProfiles.order,
    families = #ViewProfiles.familyOrder,
    movements = #ViewProfiles.movementOrder,
    gameTypes = #ViewProfiles.gameTypeOrder,
    systems = #ViewProfiles.systemOrder,
  }
end

local function fmtAxis(axis)
  if axis[1] == 0 and axis[2] == 0 then return "—" end
  return string.format("(%.2f, %.2f)", axis[1], axis[2])
end

local function fmtNum(value)
  if math.abs(value - math.floor(value + 0.5)) < 1e-9 then return string.format("%d", math.floor(value + 0.5)) end
  return string.format("%.2f", value)
end

local function jsonString(value)
  return '"' .. tostring(value):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' end
    if c == "\\" then return "\\\\" end
    if c == "\n" then return "\\n" end
    if c == "\r" then return "\\r" end
    if c == "\t" then return "\\t" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end

local ARRAY_MT = { __jsonarray = true }
local function jsonArray(list)
  return setmetatable(list or {}, ARRAY_MT)
end

local function jsonValue(value, level)
  local kind = type(value)
  if value == nil then return "null" end
  if kind == "boolean" then return value and "true" or "false" end
  if kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then return "null" end
    return string.format("%.10g", value)
  end
  if kind == "string" then return jsonString(value) end
  if kind ~= "table" then error("Unsupported JSON value: " .. kind) end
  local pad = string.rep("  ", level + 1)
  local closePad = string.rep("  ", level)
  if getmetatable(value) == ARRAY_MT then
    if #value == 0 then return "[]" end
    local parts = {}
    for i = 1, #value do parts[i] = pad .. jsonValue(value[i], level + 1) end
    return "[\n" .. table.concat(parts, ",\n") .. "\n" .. closePad .. "]"
  end
  local keys = {}
  for key in pairs(value) do keys[#keys + 1] = key end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  if #keys == 0 then return "{}" end
  local parts = {}
  for i, key in ipairs(keys) do
    parts[i] = pad .. jsonString(key) .. ": " .. jsonValue(value[key], level + 1)
  end
  return "{\n" .. table.concat(parts, ",\n") .. "\n" .. closePad .. "}"
end

function ViewProfiles.jsonData()
  local data = { generatedBy = "src/engine/view_profiles.lua", counts = ViewProfiles.summary() }
  data.views = jsonArray()
  for _, id in ipairs(ViewProfiles.order) do
    local p = ViewProfiles.profiles[id]
    local entry = {
      id = p.id, name = p.name, family = p.family, tagline = p.tagline, summary = p.summary,
      projection = p.projection, axes = { x = jsonArray({ p.axes.x[1], p.axes.x[2] }),
        y = jsonArray({ p.axes.y[1], p.axes.y[2] }), z = jsonArray({ p.axes.z[1], p.axes.z[2] }) },
      height = p.height, depthMode = p.depthMode, occlusion = p.occlusion, parallax = p.parallax,
      preservedPlane = p.preservedPlane, features = p.features,
      defaultMovement = p.defaultMovement, movements = jsonArray(copyList(p.movements)),
      notes = jsonArray(copyList(p.notes)),
    }
    data.views[#data.views + 1] = entry
  end
  data.movements = jsonArray()
  for _, id in ipairs(ViewProfiles.movementOrder) do
    local m = ViewProfiles.movements[id]
    data.movements[#data.movements + 1] = {
      id = m.id, name = m.name, description = m.description, plane = m.plane,
      diagonal = m.diagonal, diagonalOnly = m.diagonalOnly, jump = m.jump, altitude = m.altitude,
      views = jsonArray(ViewProfiles.viewsForMovement(m.id)),
    }
  end
  data.gameTypes = jsonArray()
  for _, id in ipairs(ViewProfiles.gameTypeOrder) do
    local game = ViewProfiles.gameTypes[id]
    data.gameTypes[#data.gameTypes + 1] = {
      id = id, name = game.name, summary = game.summary, examples = game.examples,
      primary = game.primary, alternatives = jsonArray(copyList(game.alternatives)),
      movements = jsonArray(copyList(game.movements)),
      profiles = jsonArray(ViewProfiles.profilesForGameType(id)),
    }
  end
  data.compatibility = ViewProfiles.compatibilityMatrix().cells
  data.features = ViewProfiles.featureMatrix().cells
  data.systems = jsonArray()
  for _, id in ipairs(ViewProfiles.systemOrder) do
    local system = ViewProfiles.systems[id]
    data.systems[#data.systems + 1] = {
      id = id, name = system.name, note = system.note, views = jsonArray(copyList(system.views)),
    }
  end
  return data
end

function ViewProfiles.reportJSON()
  return jsonValue(ViewProfiles.jsonData(), 0) .. "\n"
end

function ViewProfiles.reportMarkdown()
  local lines = {}
  local function add(line) lines[#lines + 1] = line or "" end
  local summary = ViewProfiles.summary()
  add("# Perfiles de vista 2D — EVOL Engine")
  add("")
  add(string.format("Catálogo generado por `src/engine/view_profiles.lua`: **%d vistas**, **%d movimientos**, **%d tipos de juego** y **%d sistemas** del motor.",
    summary.views, summary.movements, summary.gameTypes, summary.systems))
  add("")
  add("Convenio: mundo `(X derecha, Y profundidad, Z altura)` → pantalla `(U derecha, V abajo)`.")
  add("")

  add("## Perfiles de vista")
  add("")
  add("| Vista | Nombre | Familia | Ejes X / Y / Z en pantalla | Profundidad | Oclusión | Parallax | Movimiento por defecto |")
  add("| --- | --- | --- | --- | --- | --- | --- | --- |")
  for _, id in ipairs(ViewProfiles.order) do
    local p = ViewProfiles.profiles[id]
    add(string.format("| `%s` | %s | %s | `%s` / `%s` / `%s` | %s | %s | %s | `%s` |",
      p.id, p.name, ViewProfiles.families[p.family].name, fmtAxis(p.axes.x), fmtAxis(p.axes.y), fmtAxis(p.axes.z),
      ViewProfiles.depthModes[p.depthMode], ViewProfiles.occlusionNames[p.occlusion], p.parallax and "sí" or "no", p.defaultMovement))
  end
  add("")

  add("## Movimientos")
  add("")
  add("| Movimiento | Nombre | Plano | Salto | Altitud | Descripción |")
  add("| --- | --- | --- | --- | --- | --- |")
  for _, id in ipairs(ViewProfiles.movementOrder) do
    local m = ViewProfiles.movements[id]
    add(string.format("| `%s` | %s | %s | %s | %s | %s |",
      m.id, m.name, m.plane == "side" and "lateral" or "suelo", m.jump and "sí" or "no", m.altitude and "sí" or "no", m.description))
  end
  add("")

  add("## Matriz de compatibilidad vista ↔ movimiento")
  add("")
  local header = "| Movimiento |"
  local divider = "| --- |"
  for _, id in ipairs(ViewProfiles.order) do
    header = header .. " `" .. id .. "` |"
    divider = divider .. " --- |"
  end
  add(header)
  add(divider)
  for _, mid in ipairs(ViewProfiles.movementOrder) do
    local row = "| `" .. mid .. "` |"
    for _, vid in ipairs(ViewProfiles.order) do
      row = row .. (ViewProfiles.profiles[vid].movementSet[mid] and " ✓ |" or " — |")
    end
    add(row)
  end
  add("")
  add("Regla del artículo: **Top-Down** admite los movimientos de todas las vistas planas (Top, Side-Scroller y Top-Down) y añade las diagonales a 45°, el estilo beat 'em up y la capa aérea. **Aérea** es un caso especial de Top-Down y comparte su proyección.")
  add("")

  add("## Tipos de juego")
  add("")
  add("| Tipo | Nombre | Vista principal | Alternativas | Movimientos | Ejemplos |")
  add("| --- | --- | --- | --- | --- | --- |")
  for _, id in ipairs(ViewProfiles.gameTypeOrder) do
    local game = ViewProfiles.gameTypes[id]
    local alts = #game.alternatives > 0 and table.concat(game.alternatives, ", ") or "—"
    add(string.format("| `%s` | %s | `%s` | %s | %s | %s |",
      id, game.name, game.primary, alts, table.concat(game.movements, ", "), game.examples))
  end
  add("")

  add("## Características por vista")
  add("")
  add("| Vista | Profundidad | Orden Z | Altura | Parallax | Sombras aéreas | Recorte de muros | Frente 1:1 | Suelo 1:1 |")
  add("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
  for _, id in ipairs(ViewProfiles.order) do
    local f = ViewProfiles.profiles[id].features
    local cells = {}
    for _, fid in ipairs({ "pseudoDepth", "depthSort", "height", "parallax", "aerialShadows", "wallCutaway", "frontPlaneFlat", "groundPlaneFlat" }) do
      cells[#cells + 1] = f[fid] and "sí" or "no"
    end
    add("| `" .. id .. "` | " .. table.concat(cells, " | ") .. " |")
  end
  add("")

  add("## Reutilización de sprites entre vistas")
  add("")
  local spriteHeader = "| Desde → hacia |"
  local spriteDivider = "| --- |"
  for _, id in ipairs(ViewProfiles.order) do
    spriteHeader = spriteHeader .. " `" .. id .. "` |"
    spriteDivider = spriteDivider .. " --- |"
  end
  add(spriteHeader)
  add(spriteDivider)
  for _, from in ipairs(ViewProfiles.order) do
    local row = "| `" .. from .. "` |"
    for _, to in ipairs(ViewProfiles.order) do
      local level = ViewProfiles.spriteCompatibility(from, to).level
      local label = level == "identical" and "total" or (level == "front-plane" and "frontal" or "—")
      row = row .. " " .. label .. " |"
    end
    add(row)
  end
  add("")
  add("`total` = mismos ejes (Top-Down ↔ Aérea); `frontal` = solo la cara X/Z 1:1 (Side-Scroller ↔ Oblicua). El resto exige redibujar.")
  add("")

  add("## Sistemas del motor compatibles")
  add("")
  add("| Sistema | Vistas compatibles | Notas |")
  add("| --- | --- | --- |")
  for _, id in ipairs(ViewProfiles.systemOrder) do
    local system = ViewProfiles.systems[id]
    local views = {}
    for i, view in ipairs(system.views) do views[i] = "`" .. view .. "`" end
    add(string.format("| %s (`%s`) | %s | %s |", system.name, id, table.concat(views, ", "), system.note))
  end
  add("")
  return table.concat(lines, "\n")
end

function ViewProfiles.report(format)
  local fmt = normalize(format or "md")
  if fmt == "json" then return ViewProfiles.reportJSON() end
  if fmt == "md" or fmt == "markdown" then return ViewProfiles.reportMarkdown() end
  error("Unknown view profile report format: " .. tostring(format), 2)
end

return ViewProfiles
