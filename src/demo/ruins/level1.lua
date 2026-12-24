-- Nivel 1 Expandido: "El Santuario de las Ruinas" (3072 x 2048, 6 zonas temáticas).
-- Cada zona tiene arquitectura propia, bioma con Height-Based Blending, clima automático
-- con difusión orgánica y enemigos exclusivos (incluyendo la manada de Lobos Oscuros):
--   1. Atrio del Campamento (Sur)   -> Despejado, fogatas curativas, pozo, cofre, 1 Slime
--   2. Santuario Central (Hub)      -> Místico + Radiance GI, Portal animado, Gólem Jefe
--   3. Bosque de Esporas (Oeste)    -> Niebla suave, setas luminosas, Fúngico + Slime -> Cristal Oeste
--   4. Senda de los Lobos (Noroeste)-> Lluvia y hojas, bosque sombrío, 2 Lobos Oscuros
--   5. Ruinas del Vigía (Norte)     -> Nieve suave, sarcófagos, Centinela + Wildfire -> Cristal Norte
--   6. Claustro Arcano (Este)       -> Sombras místicas, braseros azules, Magos Oscuros -> Cristal Este
local TopDown = require("src.engine.topdown")
local TerrainBlend = require("src.engine.terrain_blend")
local TerrainLibrary = require("src.engine.terrain_library")
local Assets = require("src.demo.ruins.assets")

local Level1 = {
  W = 3072,
  H = 2944,
  MAIN_H = 2048,
  TILE = 128,
  CENTER_X = 1536,
  CENTER_Y = 1088,
  START_X = 1536,
  START_Y = 1760,
  BOSS_X = 1536,
  BOSS_Y = 2528,
  BOSS_SPAWN_Y = 2700,
  BOSS_RETURN_Y = 2776,
}

Level1.ZONES = {
  { id = "camp", atmosphereId = "temple_night", name = "ATRIO DEL TEMPLO NOCTURNO", subtitle = "Zona Segura con Farolas · Noche Despejada", weather = nil,
    x1 = 960, y1 = 1472, x2 = 2112, y2 = 2048 },
  { id = "sanctuary", atmosphereId = "temple_night", name = "SANTUARIO DEL CUSTODIO", subtitle = "Portales de Bioma · Sello de las Llamas", weather = nil,
    x1 = 960, y1 = 704, x2 = 2112, y2 = 1472 },
  { id = "wolves", atmosphereId = "temple_night", name = "SENDA DE ACECHADORES", subtitle = "Noche Profunda · Sombras del Templo", weather = nil,
    x1 = 0, y1 = 0, x2 = 960, y2 = 960 },
  { id = "spores", atmosphereId = "temple_night", name = "ALA OESTE DEL TEMPLO", subtitle = "Noche Profunda · Llama de las Raíces", weather = nil,
    x1 = 0, y1 = 960, x2 = 960, y2 = 2048 },
  { id = "watch", atmosphereId = "temple_night", name = "PATIO NORTE DEL VIGÍA", subtitle = "Noche Profunda · Llama de los Recuerdos", weather = nil,
    x1 = 960, y1 = 0, x2 = 2112, y2 = 704 },
  { id = "cloister", atmosphereId = "temple_night", name = "CLAUSTRO DE CENIZA", subtitle = "Noche Profunda · Llama de la Voluntad", weather = nil,
    x1 = 2112, y1 = 0, x2 = 3072, y2 = 2048 },
  { id = "boss_arena", atmosphereId = "boss_arena", name = "CÁMARA DEL GUARDIÁN", subtitle = "Sello de Valtherion · Sala del Jefe", weather = nil,
    x1 = 960, y1 = 2112, x2 = 2112, y2 = 2944 },
}

function Level1.zoneAt(x, y)
  for _, z in ipairs(Level1.ZONES) do
    if x >= z.x1 and x < z.x2 and y >= z.y1 and y < z.y2 then return z end
  end
  return Level1.ZONES[2]
end

local function addProp(scene, mat, x, y, opts)
  opts = opts or {}
  local scale = opts.scale or 1
  return scene:add(TopDown.place({
    material = mat,
    layer = opts.layer or 3,
    depthPlane = opts.plane or TopDown.PLANE.objects,
    scale = scale,
    rotation = opts.rotation or 0,
    solid = opts.solid == true,
    dynamic = opts.dynamic == true,
    collisionRadius = opts.radius or 24,
    collisionOffsetY = opts.offsetY or 0,
    collider2D = opts.collider2D,
    collisionHalfWidth = opts.halfWidth or mat.width * scale * 0.30,
    collisionHalfHeight = opts.halfHeight or mat.height * scale * 0.18,
    shadowHeight = opts.height or 28,
    contactShadow = opts.shadow ~= false,
    emissionColor = opts.emission,
  }, x, y, opts.pivot or 0, opts.rise or 0))
end

-- Construye el terreno PBR 3072x2944 de 6 Capas limpias y coherentes usando TerrainLibrary (44 materiales disponibles en F8).
-- Cada capa usa una textura base limpia para máxima legibilidad de combate, fusionada con doble suavizado Gaussiano.
local function buildTerrainSplat()
  local mStone = TerrainLibrary.load("temple_stone", 2.0)
  local mGrass = TerrainLibrary.load("forest_grass", 1.8)
  local mPath = TerrainLibrary.load("gravel_dirt", 1.9)
  local mRoots = TerrainLibrary.load("forest_roots", 1.8)
  local mSanctuary = TerrainLibrary.load("gold_sanctuary", 2.1)
  local mSnow = TerrainLibrary.load("snow_drifts", 1.6)

  local splat = TerrainBlend.newSplatRenderer({
    textures = { mStone.texture, mGrass.texture, mPath.texture, mRoots.texture, mSanctuary.texture, mSnow.texture },
    normals = { mStone.normal, mGrass.normal, mPath.normal, mRoots.normal, mSanctuary.normal, mSnow.normal },
    layerNames = { "Piedra Templo", "Césped Bosque", "Sendero Grava", "Raíces/Tierra", "Santuario Oro", "Nieve" },
    worldWidth = Level1.W,
    worldHeight = Level1.H,
    splatWidth = 240,
    splatHeight = 230,
    tileScale = { Level1.W / 192, Level1.H / 192 },
    depth = 0.28,
    macroStrength = 0.10,
  })

  -- 1. Bioma Oeste: Bosque de Esporas y Senda de los Lobos (Césped + claros de Tierra batida)
  splat:paintRect(0, 0, 940, Level1.MAIN_H, 2, 0.96, 220)
  splat:paintWorld(460, 480, 230, 4, 0.58)  -- Claro embarrado en Senda de los Lobos
  splat:paintWorld(515, 760, 175, 4, 0.65)  -- Tierra junto a la hoguera de los Lobos
  splat:paintWorld(420, 1420, 210, 4, 0.45) -- Suelo terroso del Bosque de Esporas

  -- 2. Bordes naturales exteriores con degradado amplio de Césped y Musgo
  splat:paintRect(0, Level1.MAIN_H - 135, Level1.W, Level1.MAIN_H + 60, 2, 0.88, 210)
  splat:paintRect(0, 0, Level1.W, 110, 2, 0.76, 180)
  splat:paintRect(Level1.W - 150, 0, Level1.W, Level1.MAIN_H, 2, 0.78, 190)

  -- 3. Santuario Central, Ruinas del Vigía (Norte - escarcha), Claustro Arcano y Sala del Jefe
  splat:paintWorld(Level1.CENTER_X, Level1.CENTER_Y, 410, 6, 0.82)
  splat:paintRect(1020, 120, 2060, 620, 6, 0.68, 200) -- Escarcha arcana en Ruinas del Vigía
  splat:paintRect(2160, 680, 2860, 1480, 5, 0.72, 190)
  splat:paintWorld(2520, 1088, 290, 6, 0.65)
  -- Suelo rúnico y agrietado de la Cámara del Gólem Rúnico (Sala del Jefe)
  splat:paintRect(1020, 2180, 2052, 2876, 6, 0.88, 140)
  splat:paintWorld(Level1.BOSS_X, Level1.BOSS_Y, 240, 5, 0.62)
  splat:paintSpline({ { Level1.BOSS_X, 2810 }, { Level1.BOSS_X, Level1.BOSS_Y } }, 150, 3, 0.68)

  -- 4. Caminos suaves con Splines Catmull-Rom + bordes orgánicos de Tierra y Musgo
  -- Calzada principal del Atrio al Santuario: Adoquín central sobre lecho de Tierra y bordes de Musgo
  splat:paintSpline({
    { Level1.START_X, 1980 },
    { Level1.START_X - 18, 1780 },
    { Level1.START_X + 12, 1610 },
    { Level1.START_X, 1472 },
    { Level1.CENTER_X, 1240 },
  }, 215, 4, 0.56, { edgeChannel = 2, edgeWidth = 195, edgeStrength = 0.34 })
  splat:paintSpline({
    { Level1.START_X, 1980 },
    { Level1.START_X - 18, 1780 },
    { Level1.START_X + 12, 1610 },
    { Level1.START_X, 1472 },
    { Level1.CENTER_X, 1240 },
  }, 148, 3, 0.72)

  -- Senda orgánica del Santuario Oeste -> Bosque de Esporas -> Senda de los Lobos
  splat:paintSpline({
    { 1180, Level1.CENTER_Y },
    { 950, Level1.CENTER_Y },
    { 640, 1320 },
    { 480, 1120 },
    { 515, 954 },
    { 515, 680 },
    { 460, 340 },
  }, 160, 4, 0.76)

  -- Caminos del Santuario hacia Norte (Vigía) y Este (Claustro)
  splat:paintSpline({
    { Level1.CENTER_X, 820 },
    { Level1.CENTER_X, 698 },
    { Level1.CENTER_X, 420 },
    { Level1.CENTER_X, 240 },
  }, 160, 3, 0.70, { edgeChannel = 4, edgeWidth = 145, edgeStrength = 0.34 })

  splat:paintSpline({
    { 1860, Level1.CENTER_Y },
    { 2112, Level1.CENTER_Y },
    { 2440, Level1.CENTER_Y },
    { 2640, Level1.CENTER_Y },
  }, 155, 3, 0.68, { edgeChannel = 5, edgeWidth = 140, edgeStrength = 0.35 })

  -- 5. Detalles sutiles y limpios en el Atrio del Campamento (alta legibilidad):
  -- Tierra cálida suave solo bajo las hogueras y suministros
  splat:paintWorld(Level1.START_X - 185, Level1.START_Y + 32, 130, 4, 0.48)
  splat:paintWorld(Level1.START_X + 185, Level1.START_Y + 32, 130, 4, 0.48)
  -- Musgo suave en las esquinas exteriores del Atrio
  splat:paintWorld(1140, 1890, 185, 2, 0.60)
  splat:paintWorld(1920, 1885, 190, 2, 0.60)

  -- Suavizado Gaussiano separable sobre el Dual-Splatmap para transiciones sedosas entre las 6 capas
  splat:gaussianBlur(2)

  return splat
end

-- Muro horizontal 100% continuo (wall_h.png recortado a bordes opacos exactos)
-- con 6px de solapamiento para que no exista ningún espacio entre bloques ni con las puertas.
local function addDungeonWallH(scene, x1, x2, y)
  local wH = Assets.dungeonWall("wall_h")
  local scale = 0.50
  local tileW = wH.width * scale
  local tileH = math.max(28, math.floor(wH.height * scale * 0.52))
  local step = tileW - 6
  local leftX, rightX = math.min(x1, x2), math.max(x1, x2)
  local x = leftX + tileW * 0.5
  while x - tileW * 0.5 < rightX do
    local clampedX = math.min(x, rightX - tileW * 0.5)
    addProp(scene, wH, clampedX, y, {
      scale = scale, solid = true, radius = 24, offsetY = -6, height = 74,
      collider2D = { kind = "box", w = math.floor(tileW), h = tileH, offsetX = 0, offsetY = -6 },
    })
    if clampedX >= rightX - tileW * 0.5 - 1 then break end
    x = x + step
  end
end

-- Muro vertical 100% continuo (wall_v.png recortado a bordes opacos exactos)
local function addDungeonWallV(scene, x, y1, y2)
  local wV = Assets.dungeonWall("wall_v")
  local scale = 0.50
  local tileW = math.max(26, math.floor(wV.width * scale * 0.68))
  local tileH = wV.height * scale
  local step = tileH - 10
  local topY, botY = math.min(y1, y2), math.max(y1, y2)
  local y = topY + tileH * 0.5
  while y - tileH * 0.5 < botY do
    local clampedY = math.min(y, botY - tileH * 0.5)
    addProp(scene, wV, x, clampedY, {
      scale = scale, solid = true, radius = 18, offsetY = 0, height = 74,
      collider2D = { kind = "box", w = tileW, h = math.floor(tileH), offsetX = 0, offsetY = 0 },
    })
    if clampedY >= botY - tileH * 0.5 - 1 then break end
    y = y + step
  end
end

function Level1.build(scene, env)
  local terrainSplat = buildTerrainSplat()

  local fires, lights, shrines, safeCampfires, breakables, chests, interactables, windNodes = {}, {}, {}, {}, {}, {}, {}, {}
  local prop = Assets.prop
  local dprop = Assets.dungeonProp
  local dwall = Assets.dungeonWall

  local function addFire(kind, x, y, scale, radius, intensity, healing)
    local frames = kind == "bonfireA" and env.bonfireA or (kind == "bonfireB" and env.bonfireB or env.campfire)
    local ent = addProp(scene, frames[1], x, y, {
      layer = 3, scale = scale, solid = false, shadow = false,
      emission = { 1.0, 0.42, 0.14, 0.96 },
    })
    fires[#fires + 1] = { entity = ent, frames = frames, speed = kind == "campfire" and 8 or 9, phase = #fires * 0.4 }
    lights[#lights + 1] = {
      name = "Fuego " .. #fires, kind = "brazier", x = x, y = y - 10,
      radius = radius, color = { 1.0, 0.46, 0.18 }, intensity = intensity,
      height = 0.40, specular = 0.48, specPower = 18, flicker = 0.08, fSpeed = 7.2, phase = #fires * 1.1,
    }
    if healing then safeCampfires[#safeCampfires + 1] = { x = x, y = y, radius = 145 } end
  end

  local function addLamp(kind, x, y, radius, intensity)
    addProp(scene, prop(kind), x, y, {
      scale = 0.78, solid = true, radius = 10, offsetY = 16, height = 56,
      emission = { 1.0, 0.78, 0.34, 0.90 },
    })
    lights[#lights + 1] = {
      name = "Farola " .. #lights, kind = "lantern", x = x + 6, y = y - 16,
      radius = radius or 230, color = { 1.0, 0.74, 0.34 }, intensity = intensity or 0.85,
      height = 0.46, specular = 0.52, specPower = 20, flicker = 0.035, fSpeed = 6, phase = #lights * 0.9,
    }
  end

  local function addBlueBrazier(x, y)
    addProp(scene, dprop("brazier_blue_1"), x, y, {
      scale = 0.44, solid = true, radius = 20, offsetY = 4, height = 44,
      emission = { 0.24, 0.80, 1.0, 0.95 },
    })
    lights[#lights + 1] = {
      name = "Brasero azul " .. #lights, kind = "crystal", x = x, y = y - 12,
      radius = 235, color = { 0.26, 0.82, 1.0 }, intensity = 0.88,
      height = 0.44, specular = 0.65, specPower = 26, flicker = 0.06, fSpeed = 7.5, phase = #lights * 1.3,
    }
  end

  local function addChest(x, y, mossy)
    local closedMat = prop(mossy and "chest_moss_1" or "chest_closed")
    local openMat = prop("chest_treasure")
    local ent = addProp(scene, closedMat, x, y, {
      scale = 0.64, solid = true, radius = 20, offsetY = 4, height = 34,
      emission = { 1.0, 0.82, 0.36, 0.22 },
    })
    chests[#chests + 1] = { entity = ent, x = x, y = y, opened = false, closedMat = closedMat, openMat = openMat }
  end

  local function addSarcophagus(x, y)
    local closedMat, openMat = dprop("sarcophagus_1"), dprop("sarcophagus_open")
    local ent = addProp(scene, closedMat, x, y, { scale = 0.56, solid = true, radius = 26, offsetY = 6, height = 46 })
    chests[#chests + 1] = {
      entity = ent, x = x, y = y, opened = false, closedMat = closedMat, openMat = openMat, kind = "sarcophagus",
    }
  end

  local function addBreakableCrate(x, y, idx)
    local ent = addProp(scene, env.crates[(idx % #env.crates) + 1], x, y, {
      scale = 0.56, solid = true, radius = 22, offsetY = 4, height = 44,
    })
    breakables[#breakables + 1] = { entity = ent, x = x, y = y, hp = 25, maxHp = 25, broken = false, hitFlash = 0 }
  end

  local function addBreakablePot(x, y)
    local ent = addProp(scene, prop("pots_clay"), x, y, { scale = 0.62, solid = true, radius = 15, offsetY = 4, height = 32 })
    breakables[#breakables + 1] = { entity = ent, x = x, y = y, hp = 18, maxHp = 18, broken = false, hitFlash = 0 }
  end

  -- 1. Luces reservadas: [1] Farol mágico, [2] Núcleo del Santuario Central
  lights[1] = {
    name = "Farol mágico", kind = "lantern", x = Level1.START_X, y = Level1.START_Y - 26,
    radius = 355, color = { 1.0, 0.72, 0.34 }, intensity = 1.16,
    height = 0.48, specular = 0.58, specPower = 22, flicker = 0.045, fSpeed = 8, phase = 0.4,
  }
  lights[2] = {
    name = "Núcleo del santuario", kind = "sanctuary", x = Level1.CENTER_X, y = Level1.CENTER_Y,
    radius = 300, color = { 0.22, 0.82, 1.0 }, intensity = 0.70,
    height = 0.44, specular = 0.75, specPower = 30, flicker = 0.03, fSpeed = 3.5, phase = 0,
  }

  -- 2. Perímetro natural exterior (3072 x 2048) con viento orgánico en árboles y arbustos
  local idx = 1
  for x = 64, Level1.W - 64, 140 do
    local matT = (idx % 3 == 0) and env.bushes[(idx % #env.bushes) + 1] or env.trees[(idx % #env.trees) + 1]
    local matB = (idx % 3 == 1) and env.bushes[(idx % #env.bushes) + 1] or env.trees[((idx + 1) % #env.trees) + 1]
    windNodes[#windNodes + 1] = addProp(scene, matT, x, 56 + (idx % 2) * 14, { scale = 0.72, solid = true, radius = 42, offsetY = 20, height = 74 })
    windNodes[#windNodes + 1] = addProp(scene, matB, x, Level1.MAIN_H - 56 - (idx % 2) * 14, { scale = 0.72, solid = true, radius = 42, offsetY = 20, height = 74 })
    idx = idx + 1
  end
  for y = 180, Level1.MAIN_H - 180, 140 do
    local matL = (idx % 3 == 0) and env.bushes[(idx % #env.bushes) + 1] or env.trees[(idx % #env.trees) + 1]
    local matR = (idx % 3 == 1) and env.bushes[(idx % #env.bushes) + 1] or env.trees[((idx + 1) % #env.trees) + 1]
    windNodes[#windNodes + 1] = addProp(scene, matL, 60 + (idx % 2) * 14, y, { scale = 0.72, solid = true, radius = 42, offsetY = 20, height = 74 })
    windNodes[#windNodes + 1] = addProp(scene, matR, Level1.W - 60 - (idx % 2) * 14, y, { scale = 0.72, solid = true, radius = 42, offsetY = 20, height = 74 })
    idx = idx + 1
  end

  -- 3. MUROS CONTINUOS SIN HUECOS SEPARANDO LAS 6 ZONAS (pegados exactamente a puertas y esquinas)
  addDungeonWallH(scene, 955, 1418, 1472)
  addDungeonWallH(scene, 1654, 2118, 1472)
  addDungeonWallH(scene, 955, 1434, 704)
  addDungeonWallH(scene, 1638, 2118, 704)
  addDungeonWallV(scene, 960, 700, 1005)
  addDungeonWallV(scene, 960, 1175, 1478)
  addDungeonWallV(scene, 2112, 700, 1005)
  addDungeonWallV(scene, 2112, 1175, 1478)
  -- Separación entre Bosque de Esporas (SO) y Senda de los Lobos (NO) con paso central
  addDungeonWallH(scene, 120, 445, 960)
  addDungeonWallH(scene, 585, 965, 960)

  local occluders = {
    { 960, 1444, 1385, 1492 },
    { 1685, 1444, 2112, 1492 },
    { 960, 676, 1385, 724 },
    { 1685, 676, 2112, 724 },
    { 936, 720, 984, 980 },
    { 936, 1195, 984, 1450 },
    { 2088, 720, 2136, 980 },
    { 2088, 1195, 2136, 1450 },
  }

  -- 4. ZONA 1: ATRIO DEL CAMPAMENTO (Sur) — distribución simétrica y clara
  addFire("campfire", Level1.START_X - 185, Level1.START_Y + 28, 0.48, 285, 0.94, true)
  addFire("campfire", Level1.START_X + 185, Level1.START_Y + 28, 0.48, 285, 0.94, true)
  addProp(scene, prop("campfire_cauldron"), Level1.START_X - 285, Level1.START_Y + 86, { scale = 0.66, solid = true, radius = 22, height = 42, emission = { 1.0, 0.46, 0.16, 0.85 } })
  addLamp("lamp_post_1", Level1.START_X - 130, Level1.START_Y - 135, 240, 0.88)
  addLamp("lamp_post_1", Level1.START_X + 130, Level1.START_Y - 135, 240, 0.88)
  addProp(scene, prop("signpost"), Level1.START_X + 235, Level1.START_Y - 105, { scale = 0.68, solid = true, radius = 14, height = 48 })
  addProp(scene, prop("cart_crystals"), Level1.START_X - 325, Level1.START_Y - 75, { scale = 0.70, solid = true, radius = 18, offsetY = 4, height = 42, emission = { 0.30, 0.80, 1.0, 0.72 } })
  addProp(scene, prop("barrels_stack"), Level1.START_X - 365, Level1.START_Y + 18, { scale = 0.66, solid = true, radius = 24, height = 40 })
  addProp(scene, prop("barrow_empty"), Level1.START_X + 390, Level1.START_Y + 58, { scale = 0.68, solid = true, radius = 24, height = 34 })
  addProp(scene, prop("well_stone"), Level1.START_X + 350, Level1.START_Y - 68, { scale = 0.74, solid = true, radius = 28, height = 40 })
  interactables[#interactables + 1] = {
    kind = "well", x = Level1.START_X + 350, y = Level1.START_Y - 68, radius = 85, used = false,
    prompt = "[F] Beber agua rúnica (+Velocidad y Luz)",
  }
  interactables[#interactables + 1] = {
    kind = "lore", x = Level1.START_X + 235, y = Level1.START_Y - 105, radius = 82,
    prompt = "[F] Leer crónica de Asteria",
    title = "THE LAST LANTERN · EL PRIMER CUSTODIO",
    text = "Eres Lumen, aprendiz de farolero. Enciende las 3 Llamas Ancestrales (Bosque del Silencio, Minas del Eco y Abadía de Ceniza) para despertar el Portal.",
  }
  interactables[#interactables + 1] = {
    kind = "rest", x = Level1.START_X - 285, y = Level1.START_Y + 86, radius = 92,
    prompt = "[F] Descansar en la fogata (Cura 100%)",
  }
  addBreakableCrate(1250, 1690, 1)
  addBreakablePot(1205, 1850)
  addBreakableCrate(1815, 1690, 3)
  addBreakablePot(1825, 1815)
  addChest(1885, 1895, false)

  -- Entradas monumentales
  addProp(scene, dwall("grand_gate_banner"), Level1.CENTER_X, 1466, { scale = 0.64, layer = 5, solid = false, shadow = false, emission = { 1.0, 0.56, 0.20, 0.45 } })
  addProp(scene, dwall("wall_gate_open"), Level1.CENTER_X, 698, { scale = 0.68, layer = 5, solid = false, shadow = false, emission = { 1.0, 0.56, 0.20, 0.45 } })
  addProp(scene, dprop("arch_vines"), 960, Level1.CENTER_Y, { scale = 0.65, layer = 5, solid = false, shadow = false })
  addProp(scene, dwall("wall_arch"), 2112, Level1.CENTER_Y, { scale = 0.56, layer = 5, solid = false, shadow = false })
  addProp(scene, dprop("arch_vines"), 515, 954, { scale = 0.65, layer = 5, solid = false, shadow = false })

  -- 5. ZONA 2: SANTUARIO CENTRAL (Hub)
  addProp(scene, dwall("grand_runic_circle"), Level1.CENTER_X, Level1.CENTER_Y, {
    scale = 0.96, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false,
    emission = { 0.22, 0.84, 1.0, 0.65 },
  })
  local portalEnt = addProp(scene, dwall("portal_runic"), Level1.CENTER_X, Level1.CENTER_Y - 235, {
    scale = 0.52, layer = 3, solid = true, radius = 34, offsetY = 10, height = 84,
    emission = { 0.22, 0.85, 1.0, 0.22 },
  })
  local portalLight = {
    name = "Portal del Santuario", kind = "crystal", x = Level1.CENTER_X, y = Level1.CENTER_Y - 235,
    radius = 190, color = { 0.22, 0.88, 1.0 }, intensity = 0.42,
    height = 0.50, specular = 0.78, specPower = 30, flicker = 0.05, fSpeed = 5, phase = 0,
  }
  lights[#lights + 1] = portalLight
  local portal = { x = Level1.CENTER_X, y = Level1.CENTER_Y - 235, entity = portalEnt, light = portalLight, active = false }

  local ringR = 230
  for i, ang in ipairs({ 0.42, 1.15, 1.99, 2.72, 3.56, 4.29, 5.13, 5.86 }) do
    local sx = Level1.CENTER_X + math.cos(ang) * ringR
    local sy = Level1.CENTER_Y + math.sin(ang) * (ringR * 0.78)
    local isRune = (i % 2 == 1)
    local mat = isRune and env.wallsStone[(i % #env.wallsStone) + 1] or env.wallsMoss[(i % #env.wallsMoss) + 1]
    addProp(scene, mat, sx, sy, {
      scale = 0.62, solid = true, radius = 22, offsetY = 5, height = 66,
      emission = isRune and { 0.22, 0.78, 1.0, 0.58 } or { 0.28, 0.60, 0.82, 0.28 },
    })
  end
  addFire("bonfireA", Level1.CENTER_X - 335, Level1.CENTER_Y - 220, 0.42, 265, 0.86, false)
  addFire("bonfireB", Level1.CENTER_X + 335, Level1.CENTER_Y - 220, 0.42, 265, 0.86, false)
  addFire("bonfireB", Level1.CENTER_X - 335, Level1.CENTER_Y + 220, 0.42, 265, 0.86, false)
  addFire("bonfireA", Level1.CENTER_X + 335, Level1.CENTER_Y + 220, 0.42, 265, 0.86, false)
  addProp(scene, prop("statue_gargoyle"), Level1.CENTER_X - 275, Level1.CENTER_Y - 115, { scale = 0.80, solid = true, radius = 22, height = 64 })
  addProp(scene, prop("statue_gargoyle_alt"), Level1.CENTER_X + 275, Level1.CENTER_Y - 115, { scale = 0.80, solid = true, radius = 22, height = 64 })
  addLamp("lamp_stone_1", Level1.CENTER_X - 205, Level1.CENTER_Y + 265, 220, 0.80)
  addLamp("lamp_stone_1", Level1.CENTER_X + 205, Level1.CENTER_Y + 265, 220, 0.80)

  -- 6. ZONA 3: BOSQUE DE ESPORAS (Oeste-Sur -> Niebla)
  for i, p in ipairs({ {230, 1180}, {240, 1520}, {380, 1750}, {720, 1680}, {750, 1280} }) do
    windNodes[#windNodes + 1] = addProp(scene, (i % 2 == 0) and env.bushes[i] or env.trees[(i % #env.trees) + 1], p[1], p[2], { scale = 0.68, solid = true, radius = 32, offsetY = 16, height = 64 })
  end
  addProp(scene, prop("mushroom_cyan"), 560, 1240, { scale = 0.74, solid = true, radius = 16, height = 38, emission = { 0.22, 0.92, 0.86, 0.75 } })
  addProp(scene, prop("mushroom_purple"), 560, 1520, { scale = 0.74, solid = true, radius = 16, height = 38, emission = { 0.72, 0.32, 1.0, 0.75 } })
  addProp(scene, prop("mushroom_blue"), 340, 1340, { scale = 0.70, solid = true, radius = 16, height = 34, emission = { 0.28, 0.68, 1.0, 0.72 } })
  addProp(scene, prop("stump_hollow"), 360, 1540, { scale = 0.78, solid = true, radius = 24, height = 42 })
  addProp(scene, prop("flower_magic"), 440, 1450, { scale = 0.68, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false, emission = { 0.35, 0.80, 1.0, 0.82 } })
  addBreakableCrate(720, 1180, 5)
  addBreakablePot(720, 1480)
  addChest(255, 1380, true)

  -- 7. ZONA 4: SENDA DE LOS LOBOS (Noroeste -> Lluvia, territorio de Lobos Oscuros)
  for i, p in ipairs({ {220, 260}, {460, 210}, {760, 250}, {210, 620}, {790, 640} }) do
    windNodes[#windNodes + 1] = addProp(scene, env.trees[(i % #env.trees) + 1], p[1], p[2], { scale = 0.70, solid = true, radius = 32, offsetY = 16, height = 68 })
  end
  addProp(scene, prop("log_moss"), 380, 480, { scale = 0.80, solid = true, radius = 24, height = 28 })
  addProp(scene, prop("log_moss"), 660, 440, { scale = 0.80, solid = true, radius = 24, height = 28 })
  addFire("campfire", 515, 760, 0.44, 240, 0.84, true)
  addChest(320, 260, true)

  -- 8. ZONA 5: RUINAS DEL VIGÍA (Norte -> Nieve, Sarcófagos)
  addFire("bonfireA", 1235, 360, 0.40, 260, 0.84, false)
  addFire("bonfireB", 1835, 360, 0.40, 260, 0.84, false)
  addSarcophagus(1285, 225)
  addSarcophagus(1785, 225)
  addProp(scene, dprop("pillar_1"), 1175, 495, { scale = 0.56, solid = true, radius = 20, height = 64 })
  addProp(scene, dprop("rubble_1"), 1895, 495, { scale = 0.56, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false })
  addBreakableCrate(1210, 545, 7)
  addBreakablePot(1860, 545)
  addChest(1536, 175, false)

  -- 9. ZONA 6: CLAUSTRO ARCANO (Este -> Sombras, Braseros Azules y Magos Oscuros)
  addBlueBrazier(2490, 740)
  addBlueBrazier(2490, 1420)
  addLamp("lamp_post_2", 2240, 880, 230, 0.82)
  addProp(scene, prop("altar_purple"), 2790, 1088, { scale = 0.86, solid = true, radius = 26, height = 64, emission = { 0.72, 0.36, 1.0, 0.78 } })
  interactables[#interactables + 1] = {
    kind = "lore", x = 2790, y = 1088, radius = 95,
    prompt = "[F] Inspeccionar Altar Arcano",
    title = "ALTAR DEL CLAUSTRO",
    text = "Grabado antiguo: 'La Linterna Mágica atraviesa la oscuridad. Usa [3] Rayo Puro contra los guardianes acorazados.'",
  }
  addProp(scene, dwall("trapdoor_closed"), 2560, 860, { scale = 0.44, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false })
  interactables[#interactables + 1] = {
    kind = "lore", x = 2560, y = 860, radius = 78,
    prompt = "[F] Examinar trampilla sellada",
    title = "TRAMPILLA DE LAS CATACUMBAS",
    text = "Una compuerta de hierro conduce a las profundidades del Nivel 2. Está cerrada con un sello antiguo.",
  }
  addBreakableCrate(2320, 1000, 9)
  addBreakablePot(2320, 1175)
  addProp(scene, prop("barrels_pair"), 2640, 960, { scale = 0.68, solid = true, radius = 22, height = 40 })
  addProp(scene, prop("barrels_broken"), 2640, 1215, { scale = 0.68, solid = true, radius = 20, height = 36 })
  addChest(2740, 1340, false)

  -- 10. 3 LLAMAS ANCESTRALES DEL SELLO (objetivos principales de The Last Lantern)
  local shrineSpecs = {
    { x = 385, y = 1380, name = "Llama de las Raíces (Oeste)", color = { 0.34, 0.94, 0.72 } },
    { x = Level1.CENTER_X, y = 265, name = "Llama de los Recuerdos (Norte)", color = { 0.36, 0.88, 1.0 } },
    { x = 2640, y = 1088, name = "Llama de la Voluntad (Este)", color = { 0.98, 0.78, 0.34 } },
  }
  -- Ecos de Recuerdo de Asteria (narrativa ambiental legible con [F])
  interactables[#interactables + 1] = {
    kind = "lore", x = 360, y = 1540, radius = 92,
    prompt = "[F] Escuchar Recuerdo de Asteria",
    title = "RECUERDO I · LA NIEBLA DEL VACÍO",
    text = "La niebla primero borra recuerdos, después emociones y al final la identidad. La luz ancestral de tu linterna separa la corrupción de las almas recuperables.",
  }
  interactables[#interactables + 1] = {
    kind = "lore", x = 1175, y = 495, radius = 92,
    prompt = "[F] Escuchar Recuerdo de Valtherion",
    title = "RECUERDO II · EL REY VALTHERION",
    text = "Temiendo a la muerte, Valtherion halló el Vacío bajo su castillo y extrajo la voluntad de Asteria. Siete llamas ancestrales lo sellaron... pero el sello cede.",
  }
  interactables[#interactables + 1] = {
    kind = "lore", x = 2490, y = 740, radius = 96,
    prompt = "[F] Escuchar Recuerdo del Custodio",
    title = "RECUERDO III · EL SELLO INCOMPLETO",
    text = "Matar a Valtherion sin restaurar el sello liberaría al Vacío. Solo las llamas reunidas permiten separar al rey de la sombra eterna.",
  }
  -- Atajo desbloqueable de 1 sentido (Soulsborne loop: Senda de Acechadores -> Santuario)
  interactables[#interactables + 1] = {
    kind = "shortcut", x = 835, y = 460, radius = 92,
    prompt = "[F] Activar Runa de Atajo -> Santuario",
    destX = Level1.CENTER_X - 240, destY = Level1.CENTER_Y,
  }
  -- Puzles ambientales de Linterna (Kishōtenketsu): 3 braseros apagados encendibles con Orbe (1) o Rayo (3)
  local puzzleBraziers = {}
  for i, pos in ipairs({ { 640, 1210 }, { 1340, 560 }, { 2290, 1260 } }) do
    local ent = addProp(scene, dprop("brazier_blue_1"), pos[1], pos[2], {
      scale = 0.42, solid = true, radius = 20, offsetY = 4, height = 44,
      emission = { 0.12, 0.14, 0.22, 0.15 },
    })
    puzzleBraziers[#puzzleBraziers + 1] = {
      id = i, x = pos[1], y = pos[2], entity = ent, lit = false,
    }
  end
  for i, sp in ipairs(shrineSpecs) do
    local mat = (i == 3) and env.crystalPurple or env.crystalCyan
    local ent = addProp(scene, mat, sp.x, sp.y, {
      scale = 0.68, solid = true, radius = 24, offsetY = 4, height = 56,
      emission = { sp.color[1], sp.color[2], sp.color[3], 0.42 },
    })
    local light = {
      name = sp.name, kind = "crystal", x = sp.x, y = sp.y - 14,
      radius = 200, color = sp.color, intensity = 0.48,
      height = 0.48, specular = 0.74, specPower = 28, flicker = 0.04, fSpeed = 4.6, phase = i * 1.5,
    }
    lights[#lights + 1] = light
    shrines[#shrines + 1] = { x = sp.x, y = sp.y, name = sp.name, entity = ent, light = light, color = sp.color, active = false, pulse = 0 }
  end

  -- 10b. ZONA 7: SALA DEL JEFE — CÁMARA DEL GÓLEM RÚNICO (solo accesible por el Portal del Santuario)
  addDungeonWallH(scene, 1040, 2032, 2200)
  addDungeonWallH(scene, 1040, 2032, 2856)
  addDungeonWallV(scene, 1040, 2200, 2856)
  addDungeonWallV(scene, 2032, 2200, 2856)
  occluders[#occluders + 1] = { 1040, 2176, 2032, 2224 }
  occluders[#occluders + 1] = { 1040, 2832, 2032, 2880 }
  occluders[#occluders + 1] = { 1016, 2200, 1064, 2856 }
  occluders[#occluders + 1] = { 2008, 2200, 2056, 2856 }

  addProp(scene, dwall("grand_runic_circle"), Level1.BOSS_X, Level1.BOSS_Y, {
    scale = 1.05, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false,
    emission = { 0.24, 0.86, 1.0, 0.72 },
  })
  addBlueBrazier(1220, 2340)
  addBlueBrazier(1852, 2340)
  addBlueBrazier(1220, 2710)
  addBlueBrazier(1852, 2710)
  addProp(scene, prop("statue_gargoyle"), 1360, 2290, { scale = 0.82, solid = true, radius = 22, height = 66 })
  addProp(scene, prop("statue_gargoyle_alt"), 1712, 2290, { scale = 0.82, solid = true, radius = 22, height = 66 })
  local retPortalEnt = addProp(scene, dwall("portal_runic"), Level1.BOSS_X, Level1.BOSS_RETURN_Y, {
    scale = 0.48, layer = 3, solid = true, radius = 28, offsetY = 8, height = 76,
    emission = { 0.22, 0.85, 1.0, 0.20 },
  })
  local retPortalLight = {
    name = "Portal de Retorno", kind = "crystal", x = Level1.BOSS_X, y = Level1.BOSS_RETURN_Y,
    radius = 200, color = { 0.24, 0.88, 1.0 }, intensity = 0.50,
    height = 0.48, specular = 0.78, specPower = 30, flicker = 0.05, fSpeed = 5, phase = 1.2,
  }
  lights[#lights + 1] = retPortalLight
  local returnPortal = {
    x = Level1.BOSS_X, y = Level1.BOSS_RETURN_Y,
    entity = retPortalEnt, light = retPortalLight, active = false,
  }

  -- 11. Enemigos temáticos bien espaciados por zona (el Jefe espera en su propia Cámara)
  local enemySpawns = {
    -- Atrio Sur (tutorial)
    { kind = "slime", x = 1536, y = 1560, patrol = { {1450, 1560}, {1620, 1560} } },
    -- Bosque de Esporas (Oeste - Niebla Densa)
    { kind = "fungic", x = 580, y = 1380, patrol = { {520, 1300}, {650, 1460} } },
    { kind = "slime", x = 420, y = 1230, patrol = { {380, 1210}, {480, 1260} } },
    -- Senda de los Lobos (Noroeste - Lluvia): ¡manada de Lobos Oscuros!
    { kind = "dark wolf", x = 470, y = 560, patrol = { {360, 560}, {610, 560}, {490, 420} } },
    { kind = "dark wolf", x = 580, y = 330, patrol = { {420, 320}, {680, 360} } },
    -- Ruinas del Vigía (Norte - Nieve)
    { kind = "centinel", x = 1536, y = 445, patrol = { {1380, 445}, {1690, 445} } },
    { kind = "wildfire", x = 1536, y = 320, patrol = { {1400, 320}, {1670, 320} } },
    -- Claustro Arcano (Este - Sombras Densas)
    { kind = "dark wizard", x = 2475, y = 1088, patrol = { {2450, 980}, {2510, 1200} } },
    -- Jefe: Gólem Rúnico dentro de su propia Sala del Jefe (accesible por el Portal)
    { kind = "golem", boss = true, x = Level1.BOSS_X, y = Level1.BOSS_Y - 70,
      patrol = { {Level1.BOSS_X - 110, Level1.BOSS_Y - 70}, {Level1.BOSS_X + 110, Level1.BOSS_Y - 70} } },
  }

  -- 10c. Zonas Seguras Nocturnas iluminadas con Farolas + 3 Portales físicos a los Biomas (Niveles 2, 3 y 4)
  local safeZones = {}
  local lampLeftMat = Assets.biomeProp("swamp", "lamp_left", 1.8)
  local lampRightMat = Assets.biomeProp("swamp", "lamp_right", 1.8)
  local function addLampSafeZone(cx, cy, halfSpan, radius)
    addProp(scene, lampLeftMat, cx - halfSpan, cy, {
      scale = 0.50, solid = true, radius = 12, height = 56,
      emission = { 1.0, 0.80, 0.36, 0.96 },
    })
    addProp(scene, lampRightMat, cx + halfSpan, cy, {
      scale = 0.50, solid = true, radius = 12, height = 56,
      emission = { 1.0, 0.80, 0.36, 0.96 },
    })
    for _, lx in ipairs({ cx - halfSpan, cx + halfSpan }) do
      lights[#lights + 1] = {
        name = "Farola Segura", kind = "brazier", x = lx, y = cy - 16,
        radius = 285, color = { 1.0, 0.78, 0.34 }, intensity = 1.08,
        height = 0.48, specular = 0.56, specPower = 20, flicker = 0.03, fSpeed = 5.5, phase = lx * 0.01,
      }
    end
    safeCampfires[#safeCampfires + 1] = { x = cx, y = cy, radius = radius or 185 }
    safeZones[#safeZones + 1] = { x = cx, y = cy, radius = radius or 185 }
  end

  addLampSafeZone(Level1.START_X, 1695, 118, 195)
  addLampSafeZone(Level1.CENTER_X, 1195, 130, 185)
  addLampSafeZone(Level1.CENTER_X, 985, 135, 165)

  local zonePortals = {}
  local biomePortalSpecs = {
    { x = 1280, y = 1695, targetLevel = "forest", label = "Nivel 2 · Bosque del Silencio (Niebla)", color = { 0.32, 0.96, 0.72 } },
    { x = 1310, y = 1088, targetLevel = "snow",   label = "Nivel 3 · Cumbres del Eco (Nieve)",      color = { 0.62, 0.88, 1.0 } },
    { x = 1742, y = 1695, targetLevel = "swamp",  label = "Nivel 4 · Pantano de la Lluvia (Aguas)", color = { 0.36, 0.82, 1.0 } },
  }
  for _, zp in ipairs(biomePortalSpecs) do
    local pEnt = addProp(scene, dwall("portal_runic"), zp.x, zp.y, {
      scale = 0.36, layer = 3, solid = true, radius = 20, offsetY = 6, height = 58,
      emission = { zp.color[1], zp.color[2], zp.color[3], 0.85 },
    })
    lights[#lights + 1] = {
      name = "Portal " .. zp.targetLevel, kind = "crystal", x = zp.x, y = zp.y,
      radius = 220, color = zp.color, intensity = 0.92,
      height = 0.46, specular = 0.72, specPower = 26, flicker = 0.05, fSpeed = 4.6, phase = zp.x * 0.01,
    }
    zonePortals[#zonePortals + 1] = {
      x = zp.x, y = zp.y, targetLevel = zp.targetLevel, label = zp.label,
      prompt = "[F] Viajar a: " .. zp.label, color = zp.color, entity = pEnt,
    }
  end

  return {
    fires = fires, lights = lights, shrines = shrines, safeCampfires = safeCampfires,
    safeZones = safeZones, zonePortals = zonePortals,
    breakables = breakables, chests = chests, interactables = interactables,
    puzzleBraziers = puzzleBraziers,
    portal = portal, returnPortal = returnPortal, occluders = occluders, enemySpawns = enemySpawns,
    terrainSplat = terrainSplat, windNodes = windNodes,
    atmosphereId = "temple_night",
  }
end

return Level1
