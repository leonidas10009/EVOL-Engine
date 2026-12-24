-- Constructor modular de los 4 Niveles Diferenciados de The Last Lantern (EVOL Engine).
-- Cada nivel tiene su propio ambiente dedicado (sin mezcla aleatoria), templo central con
-- Portal sellado hacia la Cámara del Jefe, mecánica única y enemigos exclusivos:
--   1. temple -> Templo del Alba      (Despejado cálido · 3 Llamas Ancestrales · Slime/Fúngico/Lobo/Centinela/Mago)
--   2. forest -> Bosque del Silencio  (Niebla densa + radio de visión · 3 Braseros de Niebla · Fúngico/Lobo/Slime)
--   3. snow   -> Cumbres del Eco      (Nieve + Frío extremo · 3 Monolitos Helados · Centinela/Wildfire)
--   4. swamp  -> Pantano de la Lluvia (Lluvia + Aguas que ralentizan + Puentes · 3 Tótems · Mago/Fúngico/Slime)
local TopDown = require("src.engine.topdown")
local TerrainBlend = require("src.engine.terrain_blend")
local TerrainLibrary = require("src.engine.terrain_library")
local Assets = require("src.demo.ruins.assets")
local Level1 = require("src.demo.ruins.level1")

local Levels = {}

Levels.ORDER = { "temple", "forest", "snow", "swamp" }
Levels.ALIASES = {
  ["1"] = "temple", temple = "temple", templo = "temple",
  ["2"] = "forest", forest = "forest", bosque = "forest",
  ["3"] = "snow", snow = "snow", nieve = "snow",
  ["4"] = "swamp", swamp = "swamp", pantano = "swamp",
}

function Levels.resolve(id)
  if not id then return "temple" end
  return Levels.ALIASES[tostring(id):lower()] or "temple"
end

function Levels.nextId(currentId)
  for i, id in ipairs(Levels.ORDER) do
    if id == currentId then return Levels.ORDER[(i % #Levels.ORDER) + 1] end
  end
  return "temple"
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

-- Constructor común para los niveles de bioma dedicado (forest, snow, swamp): 2240 x 2600 (1760 mundo + Cámara del Jefe)
local function buildBiomeLevel(scene, env, cfg)
  local W, MAIN_H, H = 2240, 1760, 2600
  local CX, CY = 1120, 880
  local START_X, START_Y = 1120, 1430
  local BOSS_X, BOSS_Y = 1120, 2180
  local BOSS_SPAWN_Y, BOSS_RETURN_Y = 2350, 2425

  local fires, lights, shrines, safeCampfires, breakables, chests, interactables, windNodes, puzzleBraziers, puddles =
    {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
  local bprop = function(name) return Assets.biomeProp(cfg.biome, name, 1.9) end
  local dwall = Assets.dungeonWall
  local dprop = Assets.dungeonProp
  local rprop = Assets.prop

  -- 1. Terreno Dual-Splatmap PBR dedicado del bioma
  local splat = TerrainBlend.newSplatRenderer({
    textures = cfg.textures,
    normals = cfg.normals,
    layerNames = cfg.layerNames,
    layerTypes = cfg.layerTypes,
    worldWidth = W, worldHeight = H,
    splatWidth = 200, splatHeight = 220,
    tileScale = { W / 192, H / 192 },
    depth = 0.28, macroStrength = 0.11,
  })
  -- Templo central de piedra
  splat:paintRect(CX - 280, CY - 240, CX + 280, CY + 240, 3, 0.90, 140)
  splat:paintWorld(CX, CY, 190, 5, 0.78)
  -- Caminos orgánicos en cruz hacia los 3 objetivos del nivel y el punto de inicio
  splat:paintSpline({ { START_X, START_Y + 90 }, { CX, CY + 120 } }, 155, 2, 0.80)
  splat:paintSpline({ { CX - 180, CY }, { 420, CY - 160 }, { 320, 440 } }, 140, 2, 0.76)
  splat:paintSpline({ { CX, CY - 180 }, { CX, 320 } }, 140, 2, 0.76)
  splat:paintSpline({ { CX + 180, CY }, { 1820, CY - 120 }, { 1900, 1280 } }, 140, 2, 0.76)
  -- Zonas secundarias / mecánicas de terreno (ej. agua pantanosa o hielo)
  if cfg.paintExtra then cfg.paintExtra(splat, CX, CY, W, MAIN_H) end
  -- Suelo rúnico de la Cámara del Jefe
  splat:paintRect(620, 1860, 1620, 2510, 5, 0.90, 130)
  splat:paintSpline({ { BOSS_X, 2440 }, { BOSS_X, BOSS_Y } }, 140, 3, 0.68)
  splat:gaussianBlur(2)

  -- 2. Luces base: [1] Linterna de Lumen, [2] Núcleo del Templo Central
  lights[1] = {
    name = "Linterna de Lumen", kind = "lantern", x = START_X, y = START_Y - 26,
    radius = 355, color = { 1.0, 0.72, 0.34 }, intensity = 1.16,
    height = 0.48, specular = 0.58, specPower = 22, flicker = 0.045, fSpeed = 8, phase = 0.4,
  }
  lights[2] = {
    name = "Núcleo del Templo", kind = "sanctuary", x = CX, y = CY,
    radius = 290, color = cfg.accentColor, intensity = 0.72,
    height = 0.44, specular = 0.74, specPower = 28, flicker = 0.03, fSpeed = 3.5, phase = 0,
  }

  local function addFire(x, y, healing)
    local ent = addProp(scene, env.campfire[1], x, y, {
      layer = 3, scale = 0.46, solid = false, shadow = false,
      emission = { 1.0, 0.46, 0.16, 0.96 },
    })
    fires[#fires + 1] = { entity = ent, frames = env.campfire, speed = 8, phase = #fires * 0.5 }
    lights[#lights + 1] = {
      name = "Fogata " .. #fires, kind = "brazier", x = x, y = y - 10,
      radius = 290, color = { 1.0, 0.52, 0.20 }, intensity = 0.96,
      height = 0.42, specular = 0.50, specPower = 18, flicker = 0.07, fSpeed = 7.0, phase = #fires,
    }
    if healing then safeCampfires[#safeCampfires + 1] = { x = x, y = y, radius = 165 } end
  end

  local function addChest(x, y)
    local closedMat, openMat = rprop("chest_closed"), rprop("chest_treasure")
    local ent = addProp(scene, closedMat, x, y, {
      scale = 0.62, solid = true, radius = 20, offsetY = 4, height = 34,
      emission = { 1.0, 0.84, 0.38, 0.24 },
    })
    chests[#chests + 1] = { entity = ent, x = x, y = y, opened = false, closedMat = closedMat, openMat = openMat }
  end

  -- 3. Perímetro natural del bioma (árboles exclusivos del bioma con viento orgánico)
  local treeMats = {}
  for _, tn in ipairs(cfg.trees) do treeMats[#treeMats + 1] = bprop(tn) end
  local idx = 1
  for x = 80, W - 80, 175 do
    windNodes[#windNodes + 1] = addProp(scene, treeMats[(idx % #treeMats) + 1], x, 72 + (idx % 2) * 16, { scale = 0.62, solid = true, radius = 40, offsetY = 24, height = 78 })
    windNodes[#windNodes + 1] = addProp(scene, treeMats[((idx + 1) % #treeMats) + 1], x, MAIN_H - 64 - (idx % 2) * 14, { scale = 0.62, solid = true, radius = 40, offsetY = 24, height = 78 })
    idx = idx + 1
  end
  for y = 220, MAIN_H - 220, 175 do
    windNodes[#windNodes + 1] = addProp(scene, treeMats[(idx % #treeMats) + 1], 76 + (idx % 2) * 14, y, { scale = 0.62, solid = true, radius = 40, offsetY = 24, height = 78 })
    windNodes[#windNodes + 1] = addProp(scene, treeMats[((idx + 1) % #treeMats) + 1], W - 76 - (idx % 2) * 14, y, { scale = 0.62, solid = true, radius = 40, offsetY = 24, height = 78 })
    idx = idx + 1
  end

  -- 4. Templo Central del Nivel (muros con 4 entradas abiertas + Círculo Rúnico + Portal Sellado)
  addDungeonWallH(scene, CX - 300, CX - 110, CY + 230)
  addDungeonWallH(scene, CX + 110, CX + 300, CY + 230)
  addDungeonWallH(scene, CX - 300, CX - 110, CY - 230)
  addDungeonWallH(scene, CX + 110, CX + 300, CY - 230)
  addDungeonWallV(scene, CX - 300, CY - 230, CY - 85)
  addDungeonWallV(scene, CX - 300, CY + 85, CY + 230)
  addDungeonWallV(scene, CX + 300, CY - 230, CY - 85)
  addDungeonWallV(scene, CX + 300, CY + 85, CY + 230)

  local occluders = {
    { CX - 300, CY + 210, CX - 110, CY + 250 }, { CX + 110, CY + 210, CX + 300, CY + 250 },
    { CX - 300, CY - 250, CX - 110, CY - 210 }, { CX + 110, CY - 250, CX + 300, CY - 210 },
  }

  addProp(scene, dwall("grand_runic_circle"), CX, CY, {
    scale = 0.90, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false,
    emission = { cfg.accentColor[1], cfg.accentColor[2], cfg.accentColor[3], 0.60 },
  })
  local portalEnt = addProp(scene, dwall("portal_runic"), CX, CY - 145, {
    scale = 0.50, layer = 3, solid = true, radius = 32, offsetY = 10, height = 82,
    emission = { cfg.accentColor[1], cfg.accentColor[2], cfg.accentColor[3], 0.22 },
  })
  local portalLight = {
    name = "Portal del Templo", kind = "crystal", x = CX, y = CY - 145,
    radius = 200, color = cfg.accentColor, intensity = 0.45,
    height = 0.50, specular = 0.78, specPower = 30, flicker = 0.05, fSpeed = 5, phase = 0,
  }
  lights[#lights + 1] = portalLight
  local portal = { x = CX, y = CY - 145, entity = portalEnt, light = portalLight, active = false }

  -- Campamento inicial con fogata segura y señal de lore del bioma
  addFire(START_X - 165, START_Y + 24, true)
  addFire(START_X + 165, START_Y + 24, true)
  addProp(scene, rprop("signpost"), START_X + 195, START_Y - 88, { scale = 0.68, solid = true, radius = 14, height = 46 })
  interactables[#interactables + 1] = {
    kind = "lore", x = START_X + 195, y = START_Y - 88, radius = 88,
    prompt = "[F] Leer crónica de la región",
    title = cfg.loreTitle, text = cfg.loreText,
  }
  addChest(START_X - 245, START_Y + 75)

  -- 5. Decoración y landmarks exclusivos del bioma
  for _, p in ipairs(cfg.props or {}) do
    local ent = addProp(scene, bprop(p.name), p.x, p.y, {
      scale = p.scale or 0.55,
      layer = p.ground and 1 or 3,
      plane = p.ground and TopDown.PLANE.ground or TopDown.PLANE.objects,
      solid = p.solid == true,
      radius = p.radius or 24,
      offsetY = p.offsetY or 8,
      shadow = not p.ground,
      emission = p.emission,
    })
    if p.wind then windNodes[#windNodes + 1] = ent end
  end
  for _, fpos in ipairs(cfg.extraFires or {}) do addFire(fpos[1], fpos[2], true) end
  for _, cpos in ipairs(cfg.extraChests or {}) do addChest(cpos[1], cpos[2]) end
  for _, pd in ipairs(cfg.puddles or {}) do puddles[#puddles + 1] = pd end

  -- 6. 3 Objetivos únicos del nivel para abrir el Portal del Templo Central
  for i, sp in ipairs(cfg.shrines) do
    local mat = sp.propName and bprop(sp.propName) or env.crystalCyan
    local ent = addProp(scene, mat, sp.x, sp.y, {
      scale = sp.scale or 0.52, solid = true, radius = 24, offsetY = 4, height = 54,
      emission = { cfg.accentColor[1], cfg.accentColor[2], cfg.accentColor[3], 0.45 },
    })
    local light = {
      name = sp.name, kind = "crystal", x = sp.x, y = sp.y - 12,
      radius = 210, color = cfg.accentColor, intensity = 0.52,
      height = 0.48, specular = 0.74, specPower = 28, flicker = 0.04, fSpeed = 4.6, phase = i * 1.4,
    }
    lights[#lights + 1] = light
    shrines[#shrines + 1] = {
      x = sp.x, y = sp.y, name = sp.name, entity = ent, light = light,
      color = cfg.accentColor, active = false, pulse = 0,
      igniteBySpell = cfg.mechanic == "fog_braziers",
    }
  end

  -- 7. Cámara del Jefe del nivel (aislada al sur, accesible únicamente por el Portal)
  addDungeonWallH(scene, 640, 1600, 1870)
  addDungeonWallH(scene, 640, 1600, 2500)
  addDungeonWallV(scene, 640, 1870, 2500)
  addDungeonWallV(scene, 1600, 1870, 2500)
  occluders[#occluders + 1] = { 640, 1850, 1600, 1890 }
  occluders[#occluders + 1] = { 640, 2480, 1600, 2520 }
  addProp(scene, dwall("grand_runic_circle"), BOSS_X, BOSS_Y, {
    scale = 1.0, layer = 1, plane = TopDown.PLANE.ground, solid = false, shadow = false,
    emission = { cfg.accentColor[1], cfg.accentColor[2], cfg.accentColor[3], 0.72 },
  })
  for _, bp in ipairs({ { 800, 2010 }, { 1440, 2010 }, { 800, 2360 }, { 1440, 2360 } }) do
    addProp(scene, dprop("brazier_blue_1"), bp[1], bp[2], {
      scale = 0.44, solid = true, radius = 20, offsetY = 4, height = 44,
      emission = { cfg.accentColor[1], cfg.accentColor[2], cfg.accentColor[3], 0.92 },
    })
    lights[#lights + 1] = {
      name = "Brasero Jefe", kind = "crystal", x = bp[1], y = bp[2] - 12,
      radius = 250, color = cfg.accentColor, intensity = 0.90,
      height = 0.46, specular = 0.65, specPower = 26, flicker = 0.06, fSpeed = 7, phase = bp[1] * 0.01,
    }
  end
  local retEnt = addProp(scene, dwall("portal_runic"), BOSS_X, BOSS_RETURN_Y, {
    scale = 0.48, layer = 3, solid = true, radius = 28, offsetY = 8, height = 76,
    emission = { cfg.accentColor[1], cfg.accentColor[2], cfg.accentColor[3], 0.22 },
  })
  local retLight = {
    name = "Portal Siguiente Nivel", kind = "crystal", x = BOSS_X, y = BOSS_RETURN_Y,
    radius = 210, color = cfg.accentColor, intensity = 0.55,
    height = 0.48, specular = 0.78, specPower = 30, flicker = 0.05, fSpeed = 5, phase = 1.2,
  }
  lights[#lights + 1] = retLight
  local returnPortal = { x = BOSS_X, y = BOSS_RETURN_Y, entity = retEnt, light = retLight, active = false }

  local enemySpawns = {}
  for _, sp in ipairs(cfg.enemies) do enemySpawns[#enemySpawns + 1] = sp end
  enemySpawns[#enemySpawns + 1] = {
    kind = "golem", boss = true, x = BOSS_X, y = BOSS_Y - 65,
    patrol = { { BOSS_X - 105, BOSS_Y - 65 }, { BOSS_X + 105, BOSS_Y - 65 } },
  }

  local mainZone = { id = cfg.atmosphereId, name = cfg.name, subtitle = cfg.subtitle, weather = cfg.weather }
  local bossZone = { id = "boss_arena", name = cfg.bossTitle, subtitle = "Sala del Jefe · Derrota al Guardián", weather = nil }

  -- Portal físico de retorno al Templo Nocturno (Nivel 1) junto al punto de inicio del bioma
  local backX, backY = START_X - 255, START_Y - 12
  local backEnt = addProp(scene, dwall("portal_runic"), backX, backY, {
    scale = 0.36, layer = 3, solid = true, radius = 20, offsetY = 6, height = 58,
    emission = { 1.0, 0.82, 0.36, 0.85 },
  })
  lights[#lights + 1] = {
    name = "Portal Retorno Templo", kind = "crystal", x = backX, y = backY,
    radius = 220, color = { 1.0, 0.82, 0.36 }, intensity = 0.90,
    height = 0.46, specular = 0.70, specPower = 24, flicker = 0.04, fSpeed = 4.5, phase = 0.8,
  }
  local zonePortals = {
    {
      x = backX, y = backY, targetLevel = "temple",
      label = "Nivel 1 · Templo Nocturno",
      prompt = "[F] Volver al Templo Nocturno (Nivel 1)",
      color = { 1.0, 0.82, 0.36 }, entity = backEnt,
    },
  }

  return {
    id = cfg.id, name = cfg.name, subtitle = cfg.subtitle,
    mechanic = cfg.mechanic, objectiveLabel = cfg.objectiveLabel,
    bossTitle = cfg.bossTitle, weather = cfg.weather, atmosphereId = cfg.atmosphereId,
    W = W, H = H, MAIN_H = MAIN_H,
    CENTER_X = CX, CENTER_Y = CY, START_X = START_X, START_Y = START_Y,
    BOSS_X = BOSS_X, BOSS_Y = BOSS_Y, BOSS_SPAWN_Y = BOSS_SPAWN_Y,
    bossBounds = { x = 560, y = 1810, w = 1120, h = 760 },
    zoneAt = function(_, y) return y >= MAIN_H and bossZone or mainZone end,
    fires = fires, lights = lights, shrines = shrines, safeCampfires = safeCampfires,
    safeZones = {}, zonePortals = zonePortals, bridges = cfg.bridges or {},
    breakables = breakables, chests = chests, interactables = interactables,
    puzzleBraziers = puzzleBraziers, puddles = puddles,
    portal = portal, returnPortal = returnPortal, occluders = occluders,
    enemySpawns = enemySpawns, terrainSplat = splat, windNodes = windNodes,
  }
end

function Levels.build(levelId, scene, env)
  local id = Levels.resolve(levelId)
  if id == "temple" then
    local b = Level1.build(scene, env)
    b.id = "temple"
    b.name = "NIVEL 1 · TEMPLO DEL ALBA"
    b.subtitle = "Despejado · Enciende las 3 Llamas Ancestrales"
    b.mechanic = "temple"
    b.objectiveLabel = "Llamas"
    b.bossTitle = "GUARDIÁN DEL ALBA"
    b.W, b.H, b.MAIN_H = Level1.W, Level1.H, Level1.MAIN_H
    b.CENTER_X, b.CENTER_Y = Level1.CENTER_X, Level1.CENTER_Y
    b.START_X, b.START_Y = Level1.START_X, Level1.START_Y
    b.BOSS_X, b.BOSS_Y, b.BOSS_SPAWN_Y = Level1.BOSS_X, Level1.BOSS_Y, Level1.BOSS_SPAWN_Y
    b.bossBounds = { x = 960, y = 2140, w = 1152, h = 780 }
    b.zoneAt = Level1.zoneAt
    return b
  elseif id == "forest" then
    local t0 = Assets.biomeTile("forest", 0, 0, 1.8)
    local t1 = Assets.biomeTile("forest", 0, 2, 1.8)
    local t2 = Assets.biomeTile("forest", 0, 4, 2.2)
    local t3 = Assets.biomeTile("forest", 0, 3, 1.8)
    local t4 = TerrainLibrary.load("gold_sanctuary", 2.1)
    local t5 = TerrainLibrary.load("spore_forest", 2.0)
    return buildBiomeLevel(scene, env, {
      id = "forest", biome = "forest", atmosphereId = "spores", weather = nil,
      name = "NIVEL 2 · BOSQUE DEL SILENCIO",
      subtitle = "Niebla Densa · Enciende 3 Braseros con la Linterna",
      mechanic = "fog_braziers", objectiveLabel = "Braseros",
      bossTitle = "GUARDIÁN DE LAS RAÍCES",
      accentColor = { 0.34, 0.94, 0.72 },
      loreTitle = "BOSQUE DEL SILENCIO · LA NIEBLA",
      loreText = "La niebla del Vacío oculta el bosque. Tu Linterna abre un radio de visión claro. Enciende los 3 Braseros del Bosque (con [F], Pulso [2] o Rayo [3]) para abrir el Portal del Templo.",
      textures = { t0.texture, t1.texture, t2.texture, t3.texture, t4.texture, t5.texture },
      normals = { t0.normal, t1.normal, t2.normal, t3.normal, t4.normal, t5.normal },
      layerNames = { "Césped", "Tierra", "Piedra", "Hojas", "Templo", "Esporas" },
      layerTypes = { "static", "static", "static", "static", "static", "arcane" },
      trees = { "tree_oak", "tree_pines", "tree_round", "tree_hollow" },
      paintExtra = function(splat)
        splat:paintWorld(360, 460, 230, 6, 0.72)
        splat:paintWorld(1860, 1260, 240, 4, 0.75)
      end,
      props = {
        { name = "tree_oak", x = 520, y = 1180, scale = 0.62, solid = true, radius = 34, wind = true },
        { name = "tree_pines", x = 1680, y = 520, scale = 0.64, solid = true, radius = 36, wind = true },
        { name = "tree_hollow", x = 660, y = 480, scale = 0.56, solid = true, radius = 26, wind = true },
        { name = "log", x = 440, y = 860, scale = 0.55, solid = true, radius = 26 },
        { name = "stump", x = 1580, y = 1180, scale = 0.52, solid = true, radius = 22 },
        { name = "rock_moss", x = 760, y = 1280, scale = 0.54, solid = true, radius = 26 },
        { name = "cave", x = 1120, y = 210, scale = 0.66, solid = true, radius = 44 },
        { name = "flowers", x = 940, y = 1320, scale = 0.52, ground = true },
        { name = "mushrooms", x = 420, y = 560, scale = 0.55, ground = true, emission = { 0.30, 0.95, 0.78, 0.80 } },
        { name = "fern_big", x = 1420, y = 1340, scale = 0.50, ground = true },
        { name = "pond", x = 1660, y = 960, scale = 0.56, ground = true },
      },
      extraChests = { { 410, 1280 }, { 1820, 440 } },
      shrines = {
        { x = 340, y = 440, name = "Brasero del Claro (NO)", propName = "monolith", scale = 0.54 },
        { x = 1120, y = 340, name = "Brasero de la Gruta (Norte)", propName = "monolith", scale = 0.54 },
        { x = 1880, y = 1280, name = "Brasero de las Raíces (SE)", propName = "monolith", scale = 0.54 },
      },
      enemies = {
        { kind = "slime", x = 920, y = 1220, patrol = { {840, 1220}, {1000, 1220} } },
        { kind = "fungic", x = 480, y = 580, patrol = { {420, 520}, {560, 640} } },
        { kind = "dark wolf", x = 620, y = 380, patrol = { {500, 380}, {760, 420} } },
        { kind = "dark wolf", x = 1480, y = 440, patrol = { {1360, 440}, {1620, 480} } },
        { kind = "fungic", x = 1740, y = 1180, patrol = { {1660, 1140}, {1820, 1220} } },
      },
    })
  elseif id == "snow" then
    local t0 = TerrainLibrary.load("snow_drifts", 1.5)
    local t1 = TerrainLibrary.load("gravel_dirt", 1.8)
    local t2 = Assets.biomeTile("snow", 0, 4, 2.0)
    local t3 = TerrainLibrary.load("cracked_ice", 1.8)
    local t4 = TerrainLibrary.load("gold_sanctuary", 2.1)
    local t5 = TerrainLibrary.load("crystal_ice_tiles", 2.0)
    return buildBiomeLevel(scene, env, {
      id = "snow", biome = "snow", atmosphereId = "watch", weather = "nieve",
      name = "NIVEL 3 · CUMBRES DEL ECO",
      subtitle = "Nieve y Frío Extremo · Usa Fogatas y 3 Monolitos",
      mechanic = "frost_cold", objectiveLabel = "Monolitos",
      bossTitle = "DEVORADOR DE RECUERDOS",
      accentColor = { 0.42, 0.88, 1.0 },
      loreTitle = "CUMBRES DEL ECO · FRÍO DEL VACÍO",
      loreText = "El frío extremo consume la energía de tu Linterna lejos del fuego. Descansa junto a las fogatas para recuperar calor y sintoniza los 3 Monolitos Helados para abrir el Portal.",
      textures = { t0.texture, t1.texture, t2.texture, t3.texture, t4.texture, t5.texture },
      normals = { t0.normal, t1.normal, t2.normal, t3.normal, t4.normal, t5.normal },
      layerNames = { "Nieve", "Senda Helada", "Piedra Nevada", "Hielo", "Templo", "Cristal" },
      layerTypes = { "static", "static", "static", "static", "static", "arcane" },
      trees = { "tree_oak", "tree_pines", "tree_round", "tree_hollow" },
      paintExtra = function(splat)
        splat:paintWorld(440, 560, 260, 4, 0.82)
        splat:paintWorld(1780, 1160, 260, 4, 0.82)
        splat:paintWorld(1120, 340, 220, 6, 0.72)
      end,
      props = {
        { name = "rock_snow", x = 580, y = 1140, scale = 0.56, solid = true, radius = 28 },
        { name = "rock_tall", x = 1660, y = 620, scale = 0.58, solid = true, radius = 30 },
        { name = "tree_pines", x = 480, y = 840, scale = 0.62, solid = true, radius = 36, wind = true },
        { name = "tree_oak", x = 1680, y = 960, scale = 0.60, solid = true, radius = 34, wind = true },
        { name = "log", x = 1520, y = 1280, scale = 0.54, solid = true, radius = 24 },
        { name = "cave", x = 1120, y = 210, scale = 0.66, solid = true, radius = 44 },
        { name = "pond", x = 680, y = 520, scale = 0.58, ground = true },
        { name = "bridge", x = 1520, y = 880, scale = 0.54, ground = true },
        { name = "fern_big", x = 900, y = 1320, scale = 0.48, ground = true },
      },
      extraFires = { { 460, 680 }, { 1120, 460 }, { 1740, 1140 } },
      extraChests = { { 360, 1180 }, { 1840, 420 } },
      shrines = {
        { x = 340, y = 440, name = "Monolito del Glaciar (NO)", propName = "monolith", scale = 0.58 },
        { x = 1120, y = 320, name = "Monolito del Eco (Norte)", propName = "monolith", scale = 0.58 },
        { x = 1880, y = 1280, name = "Monolito de Escarcha (SE)", propName = "monolith", scale = 0.58 },
      },
      enemies = {
        { kind = "centinel", x = 520, y = 540, patrol = { {440, 540}, {620, 540} } },
        { kind = "wildfire", x = 1120, y = 420, patrol = { {1000, 420}, {1240, 420} } },
        { kind = "centinel", x = 1680, y = 780, patrol = { {1600, 740}, {1760, 820} } },
        { kind = "wildfire", x = 1780, y = 1220, patrol = { {1680, 1220}, {1860, 1220} } },
        { kind = "centinel", x = 880, y = 1220, patrol = { {800, 1220}, {960, 1220} } },
      },
    })
  else -- "swamp"
    local t0 = Assets.biomeTile("swamp", 0, 0, 1.8)
    local t1 = Assets.biomeTile("swamp", 0, 2, 1.8)
    local t2 = Assets.biomeTile("swamp", 0, 4, 2.2)
    local t3 = Assets.biomeTile("swamp", 0, 3, 1.5)
    local t4 = TerrainLibrary.load("gold_sanctuary", 2.1)
    local t5 = TerrainLibrary.load("toxic_swamp", 1.8)
    return buildBiomeLevel(scene, env, {
      id = "swamp", biome = "swamp", atmosphereId = "wolves", weather = "lluvia",
      name = "NIVEL 4 · PANTANO DE LA LLUVIA",
      subtitle = "Lluvia Intensa · Aguas Profundas, Puentes y 3 Tótems",
      mechanic = "swamp_waters", objectiveLabel = "Tótems",
      bossTitle = "REINA AHOGADA DEL PANTANO",
      accentColor = { 0.36, 0.84, 1.0 },
      loreTitle = "PANTANO DE LA LLUVIA · AGUAS SUMERGIDAS",
      loreText = "La lluvia inunda las ruinas. Las aguas fangosas ralentizan tus pasos: usa las pasarelas de madera y Desplazamiento [4] mientras purificas los 3 Tótems del Pantano.",
      textures = { t0.texture, t1.texture, t2.texture, t3.texture, t4.texture, t5.texture },
      normals = { t0.normal, t1.normal, t2.normal, t3.normal, t4.normal, t5.normal },
      layerNames = { "Hierba Húmeda", "Barro", "Piedra Musgo", "Agua Pantano", "Templo", "Ciénaga" },
      layerTypes = { "static", "static", "static", "water", "static", "poison" },
      trees = { "tree_oak", "tree_willow", "tree_dead", "tree_mangrove" },
      paintExtra = function(splat)
        splat:paintWorld(520, 680, 270, 4, 0.88)
        splat:paintWorld(1700, 1080, 270, 4, 0.88)
        splat:paintWorld(1120, 440, 230, 4, 0.82)
      end,
      props = {
        { name = "bridge_rope", x = 580, y = 760, scale = 0.62, ground = true },
        { name = "bridge_plank", x = 1620, y = 1040, scale = 0.62, ground = true },
        { name = "raft", x = 1120, y = 470, scale = 0.60, ground = true },
        { name = "lilypads", x = 440, y = 620, scale = 0.56, ground = true },
        { name = "reeds", x = 680, y = 840, scale = 0.54, ground = true },
        { name = "ruin_flooded", x = 1580, y = 520, scale = 0.58, solid = true, radius = 34 },
        { name = "tree_willow", x = 560, y = 1220, scale = 0.62, solid = true, radius = 34, wind = true },
        { name = "tree_dead", x = 1760, y = 720, scale = 0.58, solid = true, radius = 28, wind = true },
        { name = "tent", x = 820, y = 1430, scale = 0.56, solid = true, radius = 30 },
        { name = "lamp_left", x = 980, y = 1310, scale = 0.52, solid = true, radius = 12, emission = { 1.0, 0.78, 0.34, 0.90 } },
        { name = "lamp_right", x = 1260, y = 1310, scale = 0.52, solid = true, radius = 12, emission = { 1.0, 0.78, 0.34, 0.90 } },
        { name = "mushrooms", x = 1740, y = 1260, scale = 0.54, ground = true, emission = { 0.36, 0.90, 0.95, 0.80 } },
      },
      extraChests = { { 420, 1240 }, { 1840, 480 } },
      puddles = {
        { x = 835, y = 1265, scale = 0.48, animated = true },
        { x = 1410, y = 1270, scale = 0.46, animated = true },
        { x = 520, y = 680, scale = 0.62, animated = true },
        { x = 1680, y = 1120, scale = 0.58, animated = true },
      },
      bridges = {
        { x = 580, y = 760, w = 185, h = 115, castShadow = true },
        { x = 1620, y = 1040, w = 185, h = 115, castShadow = true },
        { x = 1120, y = 470, w = 160, h = 115, castShadow = true },
      },
      shrines = {
        { x = 340, y = 440, name = "Tótem de la Ciénaga (NO)", propName = "totem", scale = 0.56 },
        { x = 1120, y = 320, name = "Tótem de la Lluvia (Norte)", propName = "totem", scale = 0.56 },
        { x = 1880, y = 1280, name = "Tótem Sumergido (SE)", propName = "totem", scale = 0.56 },
      },
      enemies = {
        { kind = "dark wizard", x = 520, y = 540, patrol = { {440, 520}, {600, 560} } },
        { kind = "fungic", x = 920, y = 1220, patrol = { {840, 1220}, {1000, 1220} } },
        { kind = "dark wizard", x = 1720, y = 1160, patrol = { {1640, 1120}, {1800, 1200} } },
        { kind = "slime", x = 1120, y = 400, patrol = { {1020, 400}, {1220, 400} } },
        { kind = "fungic", x = 1620, y = 680, patrol = { {1540, 680}, {1700, 680} } },
      },
    })
  end
end

return Levels
