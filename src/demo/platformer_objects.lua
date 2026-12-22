local Objects = {}

local DEFAULT = "src/demo/levels/jump_station_objects.csv"
local HEADER = "id,type,x,y,width,height,target,speed,limit_y"
local TYPES = { crate = true, plate = true, gate = true, trampoline = true, lift = true, goal = true }

local function number(value, lower, upper, field, id)
  local n = tonumber(value)
  if not n then
    error(string.format("Object %s: invalid %s ('%s')", id, field, tostring(value)))
  end
  if n < lower or n > upper then
    error(string.format("Object %s: %s out of range (%s)", id, field, tostring(n)))
  end
  return n
end

function Objects.read(path)
  local contents
  if path then
    local file = assert(io.open(path, "rb"))
    contents = file:read("*a")
    file:close()
  else
    contents = assert(love.filesystem.read(DEFAULT))
  end

  return assert(contents)
end

function Objects.load(path, terrain, width, height)
  return Objects.parse(Objects.read(path), terrain, width, height)
end

function Objects.parse(contents, terrain, width, height)
  local byId, byType = {}, {}
  local instances = { plate = {}, gate = {} }
  local version, header, lineNumber
  lineNumber = 0
  
  for line in contents:gmatch("[^\r\n]+") do
    lineNumber = lineNumber + 1
    if not version then
      assert(line == "version,1", "Unsupported object file version")
      version = true
    elseif not header then
      assert(line == HEADER, "Invalid object file header")
      header = true
    else
      local id, kind, x, y, w, h, target, speed, limit = line:match(
        "^([%w_]+),([%w_]+),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*)$")
      
      assert(id and TYPES[kind], "Invalid platformer object at row " .. lineNumber)
      assert(not byId[id], "Duplicate platformer object ID: " .. id)
      assert(instances[kind] or not byType[kind], "Duplicate platformer object type: " .. kind)
      do
        local entity = {
          id = id, 
          x = number(x, 0, width, "x", id), 
          y = number(y, 0, height, "y", id),
          width = number(w, 1, width, "width", id), 
          height = number(h, 1, height, "height", id),
        }
        if kind == "crate" or kind == "trampoline" or kind == "lift" then
          entity.speed = number(speed, 1, 2000, "speed", id)
        end
        if kind == "lift" then
          entity.top = number(limit, 0, entity.y, "limit_y", id)
        end
        if kind == "plate" then
          entity.target = target
        end
        byId[id] = kind
        byType[kind] = byType[kind] or entity
        if instances[kind] then
          table.insert(instances[kind], entity)
        end
      end
    end
  end

  for kind in pairs(TYPES) do 
    if not byType[kind] then
      error("Missing platformer object: " .. kind)
    end
  end
  
  local crate = byType.crate
  for _, plate in ipairs(instances.plate) do
  assert(byId[plate.target] == "gate", plate.id .. ": target must refer to a gate")
  
  local hasSurface = false
  if terrain then
    for _, block in ipairs(terrain) do
      local x, y, w, h = block.x, block.y, block.w, block.h
      local top = y - h / 2
      if math.abs(plate.x - x) + plate.width / 2 <= w / 2
        and top >= plate.y and top <= plate.y + plate.height / 2 + 1
        and math.abs(crate.x - x) + crate.width / 2 <= w / 2
        and crate.y < top and crate.y + crate.height / 2 >= top - 8 then
        hasSurface = true
        break
      end
    end
  end
  assert(hasSurface, plate.id .. ": put the plate on the same ground surface as the crate")
  end
  
  return byType, instances
end

return Objects
