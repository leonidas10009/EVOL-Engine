local Map = require("src.demo.canopy_map")
local StationObjects = require("src.demo.platformer_objects")
local Editor = {}
Editor.__index = Editor
local TOOLS = { "Seleccionar", "Suelo", "Plataforma", "Borrar celda", "Colocar" }
local PROPERTIES = { "X", "Y", "Ancho", "Alto", "Min X / Cota", "Max X / Velocidad" }
local HEADER_Y = 102

function Editor.new(source, stationTerrain)
  local self = setmetatable({
    rows = {}, objects = {}, history = {}, future = {}, scroll = 0,
    catalog = Map.loadCatalog(), palette = {}, paletteIndex = 1, tool = 1, stationTerrain = stationTerrain,
  }, Editor)
  self.tools = stationTerrain and { "Seleccionar", "Vincular" } or TOOLS
  self.properties = stationTerrain and { "X", "Y", "Ancho", "Alto", "Velocidad", "Cota superior" } or PROPERTIES
  for kind, preset in pairs(self.catalog) do
    if preset.group ~= "terrain" then table.insert(self.palette, kind) end
  end
  table.sort(self.palette)
  local identified, header = false, false
  for line in source:gmatch("[^\r\n]+") do
    table.insert(self.rows, line)
    if line == Map.header or line == Map.identifiedHeader then
      identified, header = line == Map.identifiedHeader, true
      self.rows[#self.rows] = Map.identifiedHeader
    elseif (header or (stationTerrain and #self.rows > 2))
      and not line:match("^tile,") and not line:match("^weather,") then
      if not identified and not stationTerrain then line = "object_" .. #self.rows .. "," .. line end
      local fields = {}
      for field in (line .. ","):gmatch("([^,]*),") do table.insert(fields, field) end
      table.insert(self.objects, { fields = fields, row = #self.rows })
      self.rows[#self.rows] = line
    end
  end
  if stationTerrain then
    StationObjects.parse(self:serialize(), stationTerrain, 960, Map.height)
    self.map = { width = 960, terrain = {}, objectsById = {} }
    for _, block in ipairs(stationTerrain) do
      table.insert(self.map.terrain, { x = block.x - block.w / 2, y = block.y - block.h / 2,
        w = block.w, h = block.h, kind = "ground" })
    end
    for _, object in ipairs(self.objects) do
      local f = object.fields
      self.map.objectsById[f[1]] = { id = f[1], kind = f[2], x = tonumber(f[3]), y = tonumber(f[4]),
        w = tonumber(f[5]), h = tonumber(f[6]), target = f[7], preset = { group = f[2], anchor = "center" } }
    end
  else
    self.map = Map.parse(self:serialize(), self.catalog)
  end
  self.status = "Selecciona un objeto para editarlo."
  return self
end

function Editor:serialize()
  return table.concat(self.rows, "\n") .. "\n"
end

function Editor:loadDraft(source, selectedId)
  local ok, draft = pcall(Editor.new, source, self.stationTerrain)
  if not ok then
    self.status = tostring(draft):match(":%d+: (.*)") or tostring(draft)
    return false
  end
  self.rows, self.objects, self.map = draft.rows, draft.objects, draft.map
  self.selected = nil
  for _, object in ipairs(self.objects) do
    if object.fields[1] == selectedId then self.selected = object; break end
  end
  self.status = "Borrador validado."
  return true
end

function Editor:snapshot()
  return { source = self:serialize(), id = self.selected and self.selected.fields[1] }
end

function Editor:commit(rows, selectedId)
  local before = self:snapshot()
  local source = table.concat(rows, "\n") .. "\n"
  if source == before.source then return false end
  if not self:loadDraft(source, selectedId) then return false end
  table.insert(self.history, before)
  if #self.history > 100 then table.remove(self.history, 1) end
  self.future = {}
  return true
end

function Editor:restore(from, to)
  local change = from[#from]
  if not change then return end
  local inverse = self:snapshot()
  if self:loadDraft(change.source, change.id) then
    table.remove(from)
    table.insert(to, inverse)
  end
end

function Editor:setProperties(values)
  if not self.selected then return end
  local object = self.selected
  local fields = { unpack(object.fields) }
  for column, value in pairs(values) do fields[column] = tostring(value) end
  local rows = { unpack(self.rows) }
  rows[object.row] = table.concat(fields, ",")
  return self:commit(rows, fields[1])
end

function Editor:move(dx, dy)
  if not self.selected then return end
  local fields = self.selected.fields
  return self:setProperties({ [3] = tonumber(fields[3]) + dx, [4] = tonumber(fields[4]) + dy })
end

function Editor:remove()
  if not self.selected then return end
  local rows = { unpack(self.rows) }
  table.remove(rows, self.selected.row)
  return self:commit(rows)
end

function Editor:link(plate, gate)
  if not self.stationTerrain or plate.fields[2] ~= "plate" or gate.fields[2] ~= "gate" then return false end
  local fields, rows = { unpack(plate.fields) }, { unpack(self.rows) }
  fields[7] = gate.fields[1]
  rows[plate.row] = table.concat(fields, ",")
  return self:commit(rows, fields[1])
end

function Editor:duplicateStationObject()
  local object = self.selected
  if not self.stationTerrain or not object then return end
  local fields = { unpack(object.fields) }
  local kind = fields[2]
  if kind ~= "plate" and kind ~= "gate" then return end
  local index = 1
  while self.map.objectsById[kind .. "_" .. index] do index = index + 1 end
  fields[1] = kind .. "_" .. index
  fields[3] = tostring(tonumber(fields[3]) + tonumber(fields[5]) + 4)
  local rows = { unpack(self.rows) }
  table.insert(rows, table.concat(fields, ","))
  return self:commit(rows, fields[1])
end

function Editor:propertyColumn()
  local index = self.property or 1
  return index + ((self.stationTerrain and index > 4) and 3 or 2)
end

function Editor:place(kind, x, y)
  local preset = assert(self.catalog[kind])
  local index = 1
  while self.map.objectsById[kind .. "_" .. index] do index = index + 1 end
  local id = kind .. "_" .. index
  local minValue, maxValue = 0, 0
  if preset.group == "enemy" then
    minValue, maxValue = math.max(0, x - 96), math.min(20000, x + 96)
  elseif preset.group == "lift" then
    minValue, maxValue = math.max(math.ceil(preset.h / 2), y - 96), 90
  elseif preset.group == "mist" then
    minValue = 10
  end
  local rows = { unpack(self.rows) }
  table.insert(rows, table.concat({ id, kind, x, y, 0, 0, minValue, maxValue }, ","))
  return self:commit(rows, id)
end

function Editor:paint(layer, x, y)
  local grid = tonumber(self.rows[1]:match("^grid,1,(%d+)$")) or 16
  local column, row = math.floor(x / grid), math.floor(y / grid)
  if column < 0 or row < 0 or (row + 1) * grid > Map.height then return end
  local rows = { unpack(self.rows) }
  local cell = "," .. column .. "," .. row .. "$"
  for index = #rows, 1, -1 do
    if rows[index]:match("^tile,%a+" .. cell) then table.remove(rows, index) end
  end
  if layer then
    if not rows[1]:match("^grid,") then table.insert(rows, 1, "grid,1," .. grid) end
    table.insert(rows, ("tile,%s,%d,%d"):format(layer, column, row))
  end
  return self:commit(rows, self.selected and self.selected.fields[1])
end

function Editor:save()
  local directory = "maps"
  local ok, err = love.filesystem.createDirectory(directory)
  if not ok then return nil, err end
  local base = directory .. (self.stationTerrain and "/station-" or "/canopy-") .. os.date("%Y%m%d-%H%M%S")
  local path = base .. ".csv"
  local suffix = 1
  while love.filesystem.getInfo(path) do
    path = base .. "-" .. suffix .. ".csv"
    suffix = suffix + 1
  end
  ok, err = love.filesystem.write(path, self:serialize())
  if not ok then return nil, err end
  return love.filesystem.getSaveDirectory() .. "/" .. path
end

function Editor:keypressed(key)
  local step = love.keyboard.isDown("lshift", "rshift") and 16 or 1
  local ctrl = love.keyboard.isDown("lctrl", "rctrl")
  if key == "z" and ctrl then self:restore(self.history, self.future)
  elseif key == "y" and ctrl then self:restore(self.future, self.history)
  elseif key == "delete" then self:remove()
  elseif key == "d" and ctrl then self:duplicateStationObject()
  elseif key == "tab" and not self.stationTerrain then
    self.paletteIndex = self.paletteIndex % #self.palette + 1
    self.tool = 5
  elseif key == "[" or key == "]" then
    local delta = key == "[" and -1 or 1
    self.property = ((self.property or 1) - 1 + delta) % #self.properties + 1
  elseif key == "-" or key == "=" then
    local column = self:propertyColumn()
    if self.selected then
      local current = tonumber(self.selected.fields[column])
      if current then self:setProperties({ [column] = current + (key == "-" and -step or step) }) end
    end
  elseif key:match("^[1-5]$") and tonumber(key) <= #self.tools then self.tool = tonumber(key)
  elseif key == "left" and self.tool == 1 then self:move(-step, 0)
  elseif key == "right" and self.tool == 1 then self:move(step, 0)
  elseif key == "up" and self.tool == 1 then self:move(0, -step)
  elseif key == "down" and self.tool == 1 then self:move(0, step)
  elseif key == "s" and ctrl then
    local path, reason = self:save()
    self.status = path and ("Guardado: " .. path) or ("Error al guardar: " .. tostring(reason))
  end
end

local function viewport()
  local width, height = love.graphics.getDimensions()
  return width, math.max(0.1, (height - HEADER_Y - 70) / Map.height)
end

local function bounds(entry)
  local w, h = math.max(18, entry.w), math.max(18, entry.h)
  local anchor = entry.preset.anchor
  if anchor == "top_left" then return entry.x, entry.y, w, h end
  return entry.x - w / 2, entry.y - (anchor == "feet" and h or h / 2), w, h
end

function Editor:mousepressed(x, y, button)
  if button ~= 1 then return end
  if y >= 33 and y < 63 and x >= 14 and x < 14 + #self.tools * 115 then
    self.tool = math.floor((x - 14) / 115) + 1
    return
  end
  if y < HEADER_Y then return end
  local _, scale = viewport()
  x, y = math.floor(x / scale + self.scroll), math.floor((y - HEADER_Y) / scale)
  if y >= Map.height then return end
  if self.tool == 2 and not self.stationTerrain then return self:paint("ground", x, y) end
  if self.tool == 3 then return self:paint("ledge", x, y) end
  if self.tool == 4 then return self:paint(nil, x, y) end
  if self.tool == 5 then return self:place(self.palette[self.paletteIndex], x, y) end
  local previous = self.selected
  self.selected = nil
  -- Draw and hit-test objects over terrain regardless of source row order.
  for _, terrain in ipairs({ false, true }) do
    for i = #self.objects, 1, -1 do
      local object = self.objects[i]
      local entry = self.map.objectsById[object.fields[1]]
      local bx, by, w, h = bounds(entry)
      if (entry.preset.group == "terrain") == terrain
        and x >= bx and x <= bx + w and y >= by and y <= by + h then
        if self.stationTerrain and self.tool == 2 and previous
          and previous.fields[2] == "plate" and entry.kind == "gate" then
          self.selected = previous
          return self:link(previous, object)
        end
        self.selected = object
        self.status = entry.id .. " · " .. entry.kind
        return
      end
    end
  end
end

function Editor:wheelmoved(_, dy)
  local width, scale = viewport()
  self.scroll = math.max(0, math.min(self.scroll - dy * 160, self.map.width - width / scale))
end

function Editor:draw()
  local g = love.graphics
  local width, scale = viewport()
  g.clear(0.055, 0.065, 0.095)
  g.push("all")
  g.setScissor(0, HEADER_Y, width, Map.height * scale)
  g.translate(0, HEADER_Y)
  g.scale(scale)
  g.translate(-self.scroll, 0)
  g.setColor(0.20, 0.29, 0.39)
  for _, terrain in ipairs(self.map.terrain) do
    if terrain.kind == "ground" then g.setColor(0.20, 0.29, 0.39)
    else g.setColor(0.31, 0.38, 0.50) end
    g.rectangle("fill", terrain.x, terrain.y, terrain.w, terrain.h)
  end
  if not self.stationTerrain and self.tool >= 2 and self.tool <= 4 then
    local grid = tonumber(self.rows[1]:match("^grid,1,(%d+)$")) or 16
    g.setColor(0.65, 0.79, 0.90, 0.18)
    for x = math.floor(self.scroll / grid) * grid, self.scroll + width / scale, grid do
      g.line(x, 0, x, Map.height)
    end
    for y = 0, Map.height, grid do g.line(self.scroll, y, self.scroll + width / scale, y) end
  end
  if self.stationTerrain then
    g.setColor(1, 0.74, 0.28, 0.62)
    for _, object in ipairs(self.objects) do
      local entry = self.map.objectsById[object.fields[1]]
      local gate = self.map.objectsById[entry.target]
      if gate then g.line(entry.x, entry.y, gate.x, gate.y) end
    end
  end
  for _, object in ipairs(self.objects) do
    local entry = self.map.objectsById[object.fields[1]]
    local x, y, w, h = bounds(entry)
    g.setColor(0.38, 0.79, 0.75)
    if object == self.selected then g.setColor(1, 0.74, 0.28) end
    g.rectangle("line", x, y, w, h)
    if entry.preset.group ~= "terrain" or object == self.selected then g.print(entry.kind, x, y - 16) end
  end
  g.pop()
  g.setColor(1, 1, 1)
  g.print(self.stationTerrain and "Editor de Estación de salto" or "Editor de Ruinas del Dosel", 14, 10)
  for index, tool in ipairs(self.tools) do
    local x = 14 + (index - 1) * 115
    if self.tool == index then g.setColor(0.20, 0.47, 0.49)
    else g.setColor(0.12, 0.19, 0.26) end
    g.rectangle("fill", x, 33, 110, 30, 4)
    g.setColor(1, 1, 1)
    g.print(index .. "  " .. tool, x + 6, 40)
  end
  local hint = self.stationTerrain and "Vincular: placa → compuerta · Ctrl+D: duplicar · Supr: eliminar"
    or ("Tab: plantilla (" .. self.palette[self.paletteIndex] .. ") · Supr: eliminar · Rueda: desplazar")
  g.printf(hint .. " · F5: probar · F6: salir",
    14, 70, width - 28)
  local bottom = HEADER_Y + Map.height * scale
  if self.selected then
    local fields, index = self.selected.fields, self.property or 1
    g.printf(fields[1] .. " · " .. self.properties[index] .. ": " .. fields[self:propertyColumn()]
      .. " · [ ]: propiedad · -/=: ajustar · Flechas: mover · Mayús: 16 px", 14, bottom + 4, width - 28)
  end
  g.printf("Ctrl+Z/Y: deshacer/rehacer · Ctrl+S: guardar", 14, bottom + 23, width - 28)
  g.printf(self.status, 14, bottom + 42, width - 28)
end

return Editor
