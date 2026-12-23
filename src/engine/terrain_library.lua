-- Biblioteca reutilizable de Materiales PBR de Terreno para EVOL Engine (28 texturas en assets/terrain/).
-- Carga cualquier material con su Normal Map Sobel cacheado listo para Dual-Splatmap y el editor F8.
local evol = require("src.engine.evol")
local PbrMaps = require("src.engine.pbr_maps")

local TerrainLibrary = {}

local ROOT = "assets/terrain/"
local cache = {}
local dataCache = {}

TerrainLibrary.CATALOG = {
  { id = "temple_stone", name = "Piedra Templo", category = "stone" },
  { id = "mossy_bricks", name = "Ladrillo Musgo", category = "stone" },
  { id = "rubble_dirt", name = "Escombros", category = "stone" },
  { id = "runic_relief", name = "Relieve Rúnico", category = "stone" },
  { id = "forest_grass", name = "Césped Bosque", category = "forest" },
  { id = "forest_roots", name = "Raíces y Tierra", category = "forest" },
  { id = "autumn_leaves", name = "Hojas Otoño", category = "forest" },
  { id = "thorny_moss", name = "Zarzal Musgo", category = "forest" },
  { id = "cracked_cavern", name = "Roca Caverna", category = "stone" },
  { id = "gravel_dirt", name = "Sendero Grava", category = "earth" },
  { id = "snow_drifts", name = "Nieve", category = "winter" },
  { id = "cracked_ice", name = "Hielo Agrietado", category = "winter" },
  { id = "lava_cracks", name = "Lava", category = "volcanic", flowType = "lava" },
  { id = "volcanic_ash", name = "Ceniza Volcán", category = "volcanic" },
  { id = "scorched_earth", name = "Tierra Árida", category = "volcanic", flowType = "lava" },
  { id = "charred_camp", name = "Brasas Carbón", category = "volcanic", flowType = "lava" },
  { id = "corrupted_void", name = "Vacío Arcano", category = "arcane", flowType = "arcane" },
  { id = "toxic_swamp", name = "Pantano Tóxico", category = "swamp", flowType = "poison" },
  { id = "bone_crypt", name = "Cripta Huesos", category = "crypt" },
  { id = "spore_forest", name = "Setas Esporas", category = "arcane", flowType = "arcane" },
  { id = "terracotta_mosaic", name = "Mosaico Arena", category = "desert" },
  { id = "gold_sanctuary", name = "Santuario Oro", category = "arcane" },
  { id = "sewer_bricks", name = "Cloaca Musgo", category = "stone" },
  { id = "obsidian_shattered", name = "Obsidiana Rota", category = "arcane" },
  { id = "crimson_autumn", name = "Otoño Carmesí", category = "forest" },
  { id = "desert_sand", name = "Arena Desierto", category = "desert" },
  { id = "shallow_stream", name = "Arroyo Somero", category = "water", flowType = "water" },
  { id = "crystal_ice_tiles", name = "Cristal Arcano", category = "arcane", flowType = "arcane" },
  -- Líquidos (16 materiales PBR listos para terreno, ríos, lagos y src/engine/water.lua)
  { id = "water_ocean", name = "Océano Profundo", category = "liquid", flowType = "water" },
  { id = "water_river", name = "Río Pedregoso", category = "liquid", flowType = "water" },
  { id = "water_shore", name = "Orilla Cristalina", category = "liquid", flowType = "water" },
  { id = "water_rapids", name = "Rápidos Espuma", category = "liquid", flowType = "water" },
  { id = "water_temple_pool", name = "Estanque Templo", category = "liquid", flowType = "arcane" },
  { id = "water_cavern", name = "Poza Caverna", category = "liquid", flowType = "water" },
  { id = "water_arcane_lotus", name = "Estanque Loto", category = "liquid", flowType = "arcane" },
  { id = "water_canal", name = "Canal de Piedra", category = "liquid", flowType = "water" },
  { id = "water_swamp", name = "Ciénaga Bosque", category = "liquid", flowType = "water" },
  { id = "water_acid", name = "Ácido Burbujeante", category = "liquid", flowType = "poison" },
  { id = "water_muddy", name = "Agua Fangosa", category = "liquid", flowType = "water" },
  { id = "water_abyss", name = "Abismo Oscuro", category = "liquid", flowType = "arcane" },
  { id = "water_icy_floes", name = "Agua Helada", category = "liquid", flowType = "water" },
  { id = "water_lava_river", name = "Río de Lava", category = "liquid", flowType = "lava" },
  { id = "water_blood", name = "Sangre Carmesí", category = "liquid", flowType = "water" },
  { id = "water_bioluminescent", name = "Mar Bioluminiscente", category = "liquid", flowType = "arcane" },
}

local byId = {}
for idx, entry in ipairs(TerrainLibrary.CATALOG) do
  entry.index = idx
  byId[entry.id] = entry
end

function TerrainLibrary.list()
  return TerrainLibrary.CATALOG
end

function TerrainLibrary.getMeta(id)
  return byId[id]
end

function TerrainLibrary.loadImageData(id)
  assert(byId[id], "Material de terreno desconocido: " .. tostring(id))
  if not dataCache[id] then
    dataCache[id] = evol.image.newImageData(ROOT .. id .. ".png")
  end
  return dataCache[id]
end

function TerrainLibrary.load(id, normalStrength)
  assert(byId[id], "Material de terreno desconocido: " .. tostring(id))
  if not cache[id] then
    local data = TerrainLibrary.loadImageData(id)
    local tex = evol.graphics.newImage(data)
    tex:setFilter("linear", "linear")
    tex:setWrap("repeat", "repeat")
    local norm = PbrMaps.normalFromImageData(data, normalStrength or 2.2)
    norm:setWrap("repeat", "repeat")
    cache[id] = {
      id = id,
      name = byId[id].name,
      category = byId[id].category,
      texture = tex,
      normal = norm,
    }
  end
  return cache[id]
end

return TerrainLibrary
