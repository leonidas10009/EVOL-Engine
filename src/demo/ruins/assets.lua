-- Cargador centralizado y cacheado de todos los sprites de assets/ruins/.
local Materials = require("src.engine.materials")
local PbrMaps = require("src.engine.pbr_maps")

local Assets = {}
local ROOT = "assets/ruins/"
local materialCache, spriteCache, enemyClipCache, playerClipCache = {}, {}, {}, nil

function Assets.fileFor(folder, order)
  local key = folder .. ":" .. order
  if spriteCache[key] then return spriteCache[key] end
  local manifest = assert(love.filesystem.read(ROOT .. folder .. "/sprites.json"), "Falta catálogo " .. folder)
  for file, itemOrder in manifest:gmatch('"file"%s*:%s*"([^"]+)".-"order"%s*:%s*(%d+)') do
    if tonumber(itemOrder) == order then
      local path = ROOT .. folder .. "/" .. file
      assert(love.filesystem.getInfo(path), "Falta recurso " .. path)
      spriteCache[key] = path
      return path
    end
  end
  error("Falta sprite " .. folder .. " #" .. order)
end

function Assets.material(folder, order, name, wrap, normalStrength)
  local key = folder .. ":" .. order
  if not materialCache[key] then
    local path = Assets.fileFor(folder, order)
    local image = love.graphics.newImage(path)
    image:setFilter("linear", "linear")
    local norm = normalStrength and PbrMaps.normalFromPath(path, normalStrength) or nil
    materialCache[key] = Materials.new({ name = name or key, texture = image, normal = norm, wrap = wrap })
  end
  return materialCache[key]
end

function Assets.materialFromPath(path, name, normalStrength)
  if not materialCache[path] then
    assert(love.filesystem.getInfo(path), "Falta recurso " .. path)
    local image = love.graphics.newImage(path)
    image:setFilter("linear", "linear")
    local norm = normalStrength and PbrMaps.normalFromPath(path, normalStrength) or nil
    materialCache[path] = Materials.new({ name = name or path, texture = image, normal = norm })
  end
  return materialCache[path]
end

function Assets.floorMaterial(order)
  local key = "floor:" .. order
  if materialCache[key] then return materialCache[key] end
  local source = love.image.newImageData(Assets.fileFor("ground", order))
  local width, height = source:getDimensions()
  local inset = 2
  local trimmed = love.image.newImageData(width - inset * 2, height - inset * 2)
  for y = 0, height - inset * 2 - 1 do
    for x = 0, width - inset * 2 - 1 do
      trimmed:setPixel(x, y, source:getPixel(x + inset, y + inset))
    end
  end
  local image = love.graphics.newImage(trimmed)
  image:setFilter("linear", "linear")
  image:setWrap("repeat", "repeat")
  local norm = PbrMaps.normalFromImageData(trimmed, 1.8)
  norm:setWrap("repeat", "repeat")
  local floor = Materials.new({ name = "Ruins · suelo " .. order, texture = image, normal = norm, wrap = "repeat" })
  materialCache[key] = floor
  source:release(); trimmed:release()
  return floor
end

function Assets.loadPlayerClips()
  if playerClipCache then return playerClipCache end
  local function range(first, last, label)
    local frames = {}
    for i = first, last do
      frames[#frames + 1] = Assets.material("player", i, "Ruins · player " .. label .. " " .. i)
    end
    return frames
  end
  playerClipCache = {
    idle = range(17, 22, "idle"),
    walk_down = range(37, 44, "down"),
    walk_right = range(59, 66, "right"),
    walk_left = range(81, 88, "left"),
    walk_up = range(102, 109, "up"),
    cast = range(118, 123, "cast"),
    dash = range(133, 138, "dash"),
  }
  return playerClipCache
end

local ENEMY_SPECS = {
  golem = { count = 6, anims = { "walk_down", "walk_right", "walk_left", "walk_up", "attack", "death" } },
  slime = { count = 6, anims = { "idle", "jump", "walk_right", "walk_left", "walk_up", "attack", "death" } },
  ["dark wizard"] = { count = 8, anims = { "walk_down", "walk_right", "walk_left", "walk_up", "attack", "death" } },
  centinel = { count = 8, anims = { "walk_down", "walk_right", "walk_left", "walk_up", "attack", "death" } },
  fungic = { count = 8, anims = { "walk_down", "walk_right", "walk_left", "walk_up", "attack", "death" } },
  wildfire = { count = 8, anims = { "idle", "walk_down", "walk_right", "walk_left", "walk_up", "attack", "death" } },
  ["dark wolf"] = { count = 8, anims = { "walk_down", "walk_right", "walk_left", "walk_up", "attack", "death" } },
}

function Assets.loadEnemyClips(enemyName)
  if enemyClipCache[enemyName] then return enemyClipCache[enemyName] end
  local spec = assert(ENEMY_SPECS[enemyName], "Enemigo desconocido: " .. tostring(enemyName))
  local clips = {}
  local base = ROOT .. "enemis ruins/" .. enemyName .. "/frames/"
  for _, anim in ipairs(spec.anims) do
    local frames = {}
    for i = 1, spec.count do
      local path = string.format("%s%s_%02d.png", base, anim, i)
      frames[#frames + 1] = Assets.materialFromPath(path, "Ruins · " .. enemyName .. " " .. anim .. " " .. i)
    end
    clips[anim] = frames
  end
  clips.idle = clips.idle or clips.walk_down
  clips.walk_down = clips.walk_down or clips.idle
  enemyClipCache[enemyName] = clips
  return clips
end

function Assets.loadEnvironment()
  local function group(ids, prefix)
    local out = {}
    for _, id in ipairs(ids) do
      out[#out + 1] = Assets.material("enviroment", id, "Ruins · " .. prefix .. " " .. id)
    end
    return out
  end
  local campfire, bonfireA, bonfireB = {}, {}, {}
  for i = 0, 5 do
    campfire[#campfire + 1] = Assets.material("fire_light/campfire", i, "Ruins · campfire " .. i)
    bonfireA[#bonfireA + 1] = Assets.material("fire_light/bonfire", i, "Ruins · bonfireA " .. i)
    bonfireB[#bonfireB + 1] = Assets.material("fire_light/bonfire", i + 6, "Ruins · bonfireB " .. i)
  end
  return {
    trees = group({ 38, 40, 42, 45 }, "árbol"),
    bushes = group({ 37, 41, 43, 44, 46 }, "arbusto"),
    grass = Assets.material("enviroment", 39, "Ruins · hierba"),
    crates = group({ 8, 9, 10, 17, 18 }, "caja"),
    barrels = group({ 11, 16, 19, 27, 32, 33, 34, 35 }, "prop madera"),
    wallsMoss = group({ 4, 6, 12, 13, 24, 26 }, "muro musgo"),
    wallsStone = group({ 5, 14, 25 }, "muro piedra"),
    rock = Assets.material("enviroment", 23, "Ruins · roca"),
    crystalCyan = Assets.material("enviroment", 20, "Ruins · cristal cian"),
    crystalPurple = Assets.material("enviroment", 21, "Ruins · cristal morado"),
    crystalCluster = Assets.material("enviroment", 22, "Ruins · cristal azul"),
    crystalOrb = Assets.material("enviroment", 7, "Ruins · orbe cian"),
    crystalSmall = Assets.material("enviroment", 36, "Ruins · cristal pequeño"),
    runeRelic = Assets.material("enviroment", 31, "Ruins · reliquia"),
    campfire = campfire,
    bonfireA = bonfireA,
    bonfireB = bonfireB,
  }
end

function Assets.prop(name)
  return Assets.materialFromPath(ROOT .. "props/" .. name .. ".png", "Ruins · prop " .. name, 1.8)
end

function Assets.dungeonProp(name)
  return Assets.materialFromPath(ROOT .. "dungeon_props/" .. name .. ".png", "Ruins · dprop " .. name, 2.0)
end

function Assets.dungeonWall(name)
  return Assets.materialFromPath(ROOT .. "dungeon_walls/" .. name .. ".png", "Ruins · dwall " .. name, 2.4)
end

function Assets.dungeonTile(r, c)
  local path = string.format("%sdungeon_tiles/tile_r%d_c%d.png", ROOT, r, c)
  return Assets.materialFromPath(path, string.format("Ruins · dtile %d,%d", r, c), 2.3)
end

function Assets.biomeProp(biome, name, normalStrength)
  local path = string.format("assets/biomes/%s/props/%s.png", biome, name)
  return Assets.materialFromPath(path, "Biome · " .. biome .. " " .. name, normalStrength or 1.8)
end

local biomeTileCache = {}
function Assets.biomeTile(biome, r, c, normalStrength)
  local key = string.format("%s:%d:%d", biome, r, c)
  if not biomeTileCache[key] then
    local path = string.format("assets/biomes/%s/tiles/t_%d_%d.png", biome, r, c)
    local data = love.image.newImageData(path)
    local tex = love.graphics.newImage(data)
    tex:setFilter("linear", "linear")
    tex:setWrap("repeat", "repeat")
    local norm = PbrMaps.normalFromImageData(data, normalStrength or 2.0)
    norm:setWrap("repeat", "repeat")
    data:release()
    biomeTileCache[key] = { texture = tex, normal = norm }
  end
  return biomeTileCache[key]
end

local tileDataCache = {}
function Assets.dungeonTileData(r, c)
  local path = string.format("%sdungeon_tiles/tile_r%d_c%d.png", ROOT, r, c)
  if not tileDataCache[path] then tileDataCache[path] = love.image.newImageData(path) end
  return tileDataCache[path]
end

function Assets.groundTileData(order)
  local path = Assets.fileFor("ground", order)
  if not tileDataCache[path] then
    local src = love.image.newImageData(path)
    local w, h = src:getDimensions()
    local trimmed = love.image.newImageData(w - 4, h - 4)
    for y = 0, h - 5 do
      for x = 0, w - 5 do trimmed:setPixel(x, y, src:getPixel(x + 2, y + 2)) end
    end
    src:release()
    tileDataCache[path] = trimmed
  end
  return tileDataCache[path]
end

local lanternVfxCache = nil
function Assets.loadLanternVfx()
  if lanternVfxCache then return lanternVfxCache end
  local out = {}
  for _, name in ipairs({ "flash", "beam", "orb", "barrier", "cast", "sweep" }) do
    local frames = {}
    for i = 1, 6 do
      local path = string.format("%slantern_vfx/%s_%02d.png", ROOT, name, i)
      local img = love.graphics.newImage(path)
      img:setFilter("linear", "linear")
      frames[i] = img
    end
    out[name] = frames
  end
  lanternVfxCache = out
  return out
end

local rainCache = nil
function Assets.loadRainAssets()
  if rainCache then return rainCache end
  local out = {}
  for _, name in ipairs({ "splash", "ripple", "puddle_static", "puddle_rain" }) do
    local frames = {}
    for i = 1, 8 do
      local path = string.format("%srain/%s_%02d.png", ROOT, name, i)
      local img = love.graphics.newImage(path)
      img:setFilter("linear", "linear")
      frames[i] = img
    end
    out[name] = frames
  end
  rainCache = out
  return out
end

local pickupCache = nil
function Assets.loadPickups()
  if pickupCache then return pickupCache end
  local function loadOne(name)
    local img = love.graphics.newImage(ROOT .. "pickups/" .. name .. ".png")
    img:setFilter("linear", "linear")
    return img
  end
  local vfxHeal, vfxXp = {}, {}
  for i = 1, 6 do
    vfxHeal[i] = loadOne(string.format("vfx_heal_%02d", i))
    vfxXp[i] = loadOne(string.format("vfx_xp_%02d", i))
  end
  pickupCache = {
    heal = loadOne("hp_heart_bottle"),
    potion = loadOne("hp_potion_small"),
    energy = loadOne("xp_orb_small"),
    xp = loadOne("xp_crystal"),
    vfxHeal = vfxHeal,
    vfxXp = vfxXp,
  }
  return pickupCache
end

return Assets
