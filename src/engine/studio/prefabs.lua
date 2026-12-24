-- EVOL Studio — Sistema de Prefabs (.prefab.json) con Overrides (Revert / Apply All)
local evol = require("src.engine.evol")
local JSON = require("src.util.json")

local Prefabs = {}
Prefabs.__index = Prefabs

local TRACKED_FIELDS = { "scale", "rotation", "radius", "intensity", "tag", "layer", "path" }

local function cloneTable(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do
    out[k] = (type(v) == "table") and cloneTable(v) or v
  end
  return out
end

local function valuesEqual(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) == "number" then return math.abs(a - b) < 1e-4 end
  if type(a) == "table" then
    for k, v in pairs(a) do if not valuesEqual(v, b[k]) then return false end end
    for k, v in pairs(b) do if not valuesEqual(v, a[k]) then return false end end
    return true
  end
  return a == b
end

function Prefabs.new(opts)
  opts = opts or {}
  return setmetatable({
    dir = opts.dir or "prefabs",
    registry = {}, -- id -> { id, kind, name, data = {...} }
    order = {},
  }, Prefabs)
end

function Prefabs:createFromObject(obj, kind, customName)
  if not obj then return nil end
  local baseName = (customName or obj.name or (kind or "Prefab")):gsub("[^%w_%-]", "_")
  local id = baseName
  local data = {}
  for _, f in ipairs(TRACKED_FIELDS) do
    if obj[f] ~= nil then data[f] = cloneTable(obj[f]) end
  end
  if obj.color then data.color = cloneTable(obj.color) end
  if obj.components then data.components = cloneTable(obj.components) end

  local entry = {
    id = id,
    kind = kind or "prop",
    name = customName or obj.name or id,
    data = data,
  }
  if not self.registry[id] then
    self.order[#self.order + 1] = id
  end
  self.registry[id] = entry
  obj.prefabId = id

  -- Persistir a disco en formato .prefab.json si el sistema de archivos está disponible
  if evol and evol.filesystem and evol.filesystem.write then
    if evol.filesystem.createDirectory then
      pcall(evol.filesystem.createDirectory, self.dir)
    end
    local encoded = JSON.encode({
      format = "evol-prefab",
      version = 1,
      id = entry.id,
      kind = entry.kind,
      name = entry.name,
      data = entry.data,
    })
    pcall(evol.filesystem.write, self.dir .. "/" .. id .. ".prefab.json", encoded)
  end
  return entry
end

function Prefabs:get(id)
  return id and self.registry[id] or nil
end

function Prefabs:list()
  local out = {}
  for _, id in ipairs(self.order) do
    if self.registry[id] then out[#out + 1] = self.registry[id] end
  end
  return out
end

function Prefabs:instantiate(id, wx, wy)
  local entry = self.registry[id]
  if not entry then return nil end
  local inst = {
    name = entry.name,
    prefabId = entry.id,
    x = wx or 0,
    y = wy or 0,
  }
  for k, v in pairs(entry.data) do
    inst[k] = cloneTable(v)
  end
  return inst, entry.kind
end

function Prefabs:getOverrides(instance)
  if not (instance and instance.prefabId) then return {} end
  local entry = self.registry[instance.prefabId]
  if not entry then return {} end
  local diffs = {}
  for _, f in ipairs(TRACKED_FIELDS) do
    if not valuesEqual(instance[f], entry.data[f]) then
      diffs[#diffs + 1] = { field = f, prefabVal = entry.data[f], instanceVal = instance[f] }
    end
  end
  if not valuesEqual(instance.color, entry.data.color) then
    diffs[#diffs + 1] = { field = "color", prefabVal = entry.data.color, instanceVal = instance.color }
  end
  return diffs
end

function Prefabs:revertInstance(instance)
  if not (instance and instance.prefabId) then return false end
  local entry = self.registry[instance.prefabId]
  if not entry then return false end
  for _, f in ipairs(TRACKED_FIELDS) do
    instance[f] = cloneTable(entry.data[f])
  end
  if entry.data.color then
    instance.color = cloneTable(entry.data.color)
  end
  if entry.data.components then
    instance.components = cloneTable(entry.data.components)
  end
  return true
end

function Prefabs:applyOverrides(instance, allInstances)
  if not (instance and instance.prefabId) then return false, 0 end
  local entry = self.registry[instance.prefabId]
  if not entry then return false, 0 end
  for _, f in ipairs(TRACKED_FIELDS) do
    if instance[f] ~= nil then entry.data[f] = cloneTable(instance[f]) end
  end
  if instance.color then entry.data.color = cloneTable(instance.color) end
  if instance.components then entry.data.components = cloneTable(instance.components) end

  local updated = 0
  for _, other in ipairs(allInstances or {}) do
    if other ~= instance and other.prefabId == entry.id then
      self:revertInstance(other)
      updated = updated + 1
    end
  end
  return true, updated
end

return Prefabs
