local Map = {}
local WeatherProfile = require("src.engine.weather_profile")

Map.defaultPath = "src/demo/levels/canopy_ruins.csv"
Map.catalogPath = "assets/platformer/mechanics.tsv"
Map.header = "kind,x,y,w,h,min_x,max_x"
Map.identifiedHeader = "id," .. Map.header
Map.height = 540

local GROUPS = {
  terrain = "terrain", enemy = "enemies", seal = "seals",
  checkpoint = "checkpoints", crate = "crates", prop = "props", mist = "mist",
}

function Map.loadCatalog()
  local data = assert(love.filesystem.read(Map.catalogPath))
  local catalog = {}
  local header = "id\tgroup\tanchor\twidth\theight\treward\tseconds\tdescription"
  for row in data:gmatch("[^\r\n]+") do
    if row ~= header then
      local id, group, anchor, w, h, reward, seconds = row:match(
        "^(%a+)\t(%a+)\t([%a_]+)\t(%d+)\t(%d+)\t([%a_]+)\t(%d+)\t[^\t]+$")
      assert(id and not catalog[id] and (GROUPS[group] or group == "point" or group == "lift"),
        "Invalid preset row: " .. row)
      catalog[id] = { group = group, anchor = anchor, w = tonumber(w), h = tonumber(h),
        reward = reward, seconds = tonumber(seconds) }
    end
  end
  return catalog
end

function Map.parse(data, catalog)
  catalog = catalog or Map.loadCatalog()
  local map = { terrain = {}, enemies = {}, seals = {}, checkpoints = {}, props = {}, crates = {}, mist = {}, width = 960 }
  local rowNumber, hasHeader = 0, false
  local hasIds = false
  map.weather = {}
  map.objectsById = {}
  local gridSize, cells, tileRows = nil, {}, {}
  for line in data:gmatch("[^\r\n]+") do
    rowNumber = rowNumber + 1
    if rowNumber == 1 and line:match("^grid,") then
      gridSize = tonumber(line:match("^grid,1,(%d+)$"))
      assert(gridSize and gridSize >= 8 and gridSize <= 128, "Invalid grid version or cell size")
    elseif not hasHeader then
      assert(line == Map.header or line == Map.identifiedHeader, "Invalid map header")
      hasIds = line == Map.identifiedHeader
      hasHeader = true
    elseif line:match("^weather,") then
      WeatherProfile.parse(line, map.weather)
    elseif line:match("^tile,") then
      assert(gridSize, "Tile rows require a grid header")
      local layer, column, row = line:match("^tile,(%a+),(%d+),(%d+)$")
      assert(layer == "ground" or layer == "ledge", "Unknown tile layer at row " .. rowNumber)
      column, row = tonumber(column), tonumber(row)
      assert((column + 1) * gridSize <= 20000 and (row + 1) * gridSize <= Map.height,
        "Tile outside the map at row " .. rowNumber)
      local key = column .. ":" .. row
      assert(not cells[key], "Duplicate solid tile at row " .. rowNumber)
      cells[key] = true
      tileRows[#tileRows + 1] = { layer = layer, column = column, row = row }
    else
      local id
      if hasIds then
        id, line = line:match("^([%w_%-]+),(.+)$")
        assert(id, "Invalid object ID at row " .. rowNumber)
        assert(not map.objectsById[id], "Duplicate object ID: " .. id)
      end
      local kind, x, y, w, h, minX, maxX = line:match("^(%a+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)$")
      local preset = catalog[kind]
      assert(preset, ("Invalid row %d or unknown preset: %s"):format(rowNumber, line))
      x, y, w, h, minX, maxX = tonumber(x), tonumber(y), tonumber(w), tonumber(h), tonumber(minX), tonumber(maxX)
      w, h = w == 0 and preset.w or w, h == 0 and preset.h or h
      local group = preset.group
      assert(x <= 20000 and y <= Map.height and w <= 20000 and h <= Map.height,
        "Coordinates or dimensions out of range at row " .. rowNumber)
      if group == "terrain" or group == "crate" or group == "lift" then
        assert(w > 0 and h > 0, "Solid preset needs positive dimensions at row " .. rowNumber)
      end
      if group == "terrain" then
        assert(y + h <= Map.height, "Terrain extends below the map at row " .. rowNumber)
      elseif group == "enemy" then
        assert(minX < maxX and minX <= x and x <= maxX and maxX <= 20000,
          "Patrol must contain the enemy spawn at row " .. rowNumber)
      elseif group == "lift" then
        assert(minX >= h / 2 and minX < y and maxX > 0 and maxX <= 600,
          "Lift needs an upper endpoint and a valid speed at row " .. rowNumber)
      elseif group == "mist" then
        assert(w >= 8 and w <= 96 and minX <= 80,
          "Mist needs a radius of 8 to 96 and drift of 0 to 80 at row " .. rowNumber)
      end
      local entry = { id = id, kind = kind, x = x, y = y, w = w, h = h, minX = minX, maxX = maxX, preset = preset }
      if id then map.objectsById[id] = entry end
      local collection = GROUPS[group]
      if collection then
        local items = map[collection]
        items[#items + 1] = entry
      else
        assert(not map[kind], "Duplicate map preset: " .. kind)
        map[kind] = entry
      end
      local right = group == "terrain" and x + w or x + w / 2
      map.width = math.max(map.width, right, group == "enemy" and maxX or 0)
    end
  end
  table.sort(tileRows, function(a, b)
    if a.row == b.row then return a.column < b.column end
    return a.row < b.row
  end)
  local run, runs = nil, {}
  for _, tile in ipairs(tileRows) do
    local x, y = tile.column * gridSize, tile.row * gridSize
    if run and run.kind == tile.layer and run.y == y and run.x + run.w == x then
      run.w = run.w + gridSize
    else
      run = { kind = tile.layer, x = x, y = y, w = gridSize, h = gridSize, preset = catalog[tile.layer] }
      runs[#runs + 1] = run
    end
    map.width = math.max(map.width, x + gridSize)
  end
  -- Stack matching runs into one block so internal rows do not get surface caps.
  local columns = {}
  for _, strip in ipairs(runs) do
    local key = strip.kind .. ":" .. strip.x .. ":" .. strip.w
    local block = columns[key]
    if block and block.y + block.h == strip.y then
      block.h = block.h + strip.h
    else
      columns[key] = strip
      map.terrain[#map.terrain + 1] = strip
    end
  end
  assert(hasHeader and map.spawn and map.portal and #map.terrain > 0, "Map needs spawn, portal and terrain")
  return map
end

function Map.read(path)
  if not path then
    local data = assert(love.filesystem.read(Map.defaultPath))
    return data
  end
  local file = assert(io.open(path, "rb"))
  local data = file:read("*a")
  file:close()
  return assert(data)
end

function Map.load(path)
  return Map.parse(Map.read(path))
end

return Map
