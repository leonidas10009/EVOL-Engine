-- EVOL Engine — SaveSystem (Sistema de Guardado Comercial) [P0.2]
-- Características:
--   * Múltiples ranuras (slots) en JSON con metadatos (timestamp, versión de esquema)
--   * Checksum FNV-1a 32-bit anti-corrupción para detectar archivos alterados o truncados
--   * Migraciones automáticas de esquema (`registerMigration(fromVersion, fn)`)
--   * Almacenamiento enchufable: `evol.filesystem` (por defecto) o en memoria (`memory = true` para tests/web)

local evol = require("src.engine.evol")
local JSON = require("src.util.json")

local SaveSystem = {}
SaveSystem.__index = SaveSystem

-- Checksum FNV-1a 32-bit determinista (sin dependencias)
local function fnv1a(str)
  local hash = 2166136261
  for i = 1, #str do
    hash = (hash + str:byte(i)) % 4294967296
    -- Mezcla multiplicativa segura en aritmética entera Lua 5.1/LuaJIT
    local lo = hash % 65536
    local hi = math.floor(hash / 65536)
    hash = ((lo * 16777619) + ((hi * 16777619) % 65536) * 65536) % 4294967296
  end
  return string.format("%08x", hash)
end

function SaveSystem.new(opts)
  opts = opts or {}
  return setmetatable({
    dir = opts.dir or "saves",
    schemaVersion = opts.schemaVersion or 1,
    memoryMode = opts.memory == true,
    memoryStore = {},
    migrations = {}, -- fromVersion -> function(payload) -> newPayload
  }, SaveSystem)
end

function SaveSystem:registerMigration(fromVersion, fn)
  assert(type(fromVersion) == "number" and type(fn) == "function", "registerMigration requiere (fromVersion, fn)")
  self.migrations[fromVersion] = fn
end

local function sanitizeSlot(slot)
  return tostring(slot or "slot_1"):gsub("[^%w_%-]", "_")
end

function SaveSystem:_slotPath(slot)
  return self.dir .. "/" .. sanitizeSlot(slot) .. ".sav.json"
end

function SaveSystem:_writeRaw(slot, content)
  if self.memoryMode then
    self.memoryStore[sanitizeSlot(slot)] = content
    return true
  end
  local fs = evol and evol.filesystem
  if not fs then return false, "filesystem no disponible" end
  fs.createDirectory(self.dir)
  local path = self:_slotPath(slot)
  local tmp = path .. ".tmp"
  local ok, err = fs.write(tmp, content)
  if not ok then return false, err end
  local ok2, err2 = fs.write(path, content)
  pcall(fs.remove, tmp)
  return ok2, err2
end

function SaveSystem:_readRaw(slot)
  if self.memoryMode then
    return self.memoryStore[sanitizeSlot(slot)]
  end
  local fs = evol and evol.filesystem
  if not fs then return nil, "filesystem no disponible" end
  local path = self:_slotPath(slot)
  if not fs.getInfo(path) then return nil, "no existe la ranura" end
  return fs.read(path)
end

function SaveSystem:save(slot, payload, meta)
  assert(type(payload) == "table", "SaveSystem:save requiere una tabla payload")
  local bodyJson = JSON.encode(payload)
  local envelope = {
    format = "evol.save",
    version = self.schemaVersion,
    savedAt = os.time(),
    checksum = fnv1a(bodyJson),
    meta = meta or {},
    payload = payload,
  }
  local full = JSON.encode(envelope)
  local ok, err = self:_writeRaw(slot, full)
  if not ok then return false, err end
  return true, envelope.checksum
end

function SaveSystem:load(slot)
  local raw, err = self:_readRaw(slot)
  if not raw then return nil, err or "ranura inexistente" end
  local ok, env = pcall(JSON.decode, raw)
  if not ok or type(env) ~= "table" or env.format ~= "evol.save" then
    return nil, "archivo de guardado corrupto o formato inválido"
  end
  local expected = fnv1a(JSON.encode(env.payload))
  if env.checksum ~= expected then
    return nil, "checksum inválido (archivo alterado o corrupto)"
  end

  local ver = env.version or 1
  local payload = env.payload
  while ver < self.schemaVersion do
    local mig = self.migrations[ver]
    if not mig then
      return nil, "falta migración de esquema para versión " .. tostring(ver)
    end
    payload = mig(payload)
    ver = ver + 1
  end
  return payload, nil, env.meta
end

function SaveSystem:exists(slot)
  if self.memoryMode then
    return self.memoryStore[sanitizeSlot(slot)] ~= nil
  end
  local fs = evol and evol.filesystem
  return fs and fs.getInfo(self:_slotPath(slot)) ~= nil or false
end

function SaveSystem:deleteSlot(slot)
  if self.memoryMode then
    self.memoryStore[sanitizeSlot(slot)] = nil
    return true
  end
  local fs = evol and evol.filesystem
  if fs and fs.getInfo(self:_slotPath(slot)) then
    return fs.remove(self:_slotPath(slot))
  end
  return false
end

function SaveSystem:listSlots()
  local out = {}
  if self.memoryMode then
    for k in pairs(self.memoryStore) do out[#out + 1] = k end
  else
    local fs = evol and evol.filesystem
    if fs and fs.getInfo(self.dir) then
      for _, name in ipairs(fs.getDirectoryItems(self.dir)) do
        local stem = name:match("^(.+)%.sav%.json$")
        if stem then out[#out + 1] = stem end
      end
    end
  end
  table.sort(out)
  return out
end

return SaveSystem
