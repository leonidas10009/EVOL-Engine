-- EVOL Engine — ResourceManager (Caché de Assets y Conteo de Referencias) [P1.3]
-- Evita cargas duplicadas de imágenes, shaders, fuentes o recursos personalizados en VRAM,
-- soporta precarga por lotes y liberación segura cuando el contador de referencias llega a 0.

local evol = require("src.engine.evol")

local ResourceManager = {}
ResourceManager.__index = ResourceManager

function ResourceManager.new()
  return setmetatable({
    entries = {}, -- key -> { resource, refs, kind }
    hits = 0,
    misses = 0,
  }, ResourceManager)
end

function ResourceManager:acquire(key, loader, kind)
  assert(type(key) == "string" and type(loader) == "function", "acquire requiere (key, loader)")
  local entry = self.entries[key]
  if entry then
    entry.refs = entry.refs + 1
    self.hits = self.hits + 1
    return entry.resource
  end
  local res = loader()
  self.entries[key] = { resource = res, refs = 1, kind = kind or "custom" }
  self.misses = self.misses + 1
  return res
end

function ResourceManager:loadImage(path)
  return self:acquire("img:" .. path, function()
    return evol.graphics.newImage(path)
  end, "image")
end

function ResourceManager:loadShader(path)
  return self:acquire("shd:" .. path, function()
    return evol.graphics.newShader(path)
  end, "shader")
end

function ResourceManager:loadFont(size, path)
  local key = "fnt:" .. tostring(path or "default") .. ":" .. tostring(size)
  return self:acquire(key, function()
    if path then return evol.graphics.newFont(path, size) end
    return evol.graphics.newFont(size)
  end, "font")
end

function ResourceManager:release(key, disposeImmediately)
  local entry = self.entries[key]
  if not entry then return false end
  entry.refs = math.max(0, entry.refs - 1)
  if entry.refs == 0 and disposeImmediately then
    if entry.resource and type(entry.resource) == "userdata" and entry.resource.release then
      pcall(entry.resource.release, entry.resource)
    elseif type(entry.resource) == "table" and entry.resource.release then
      pcall(entry.resource.release, entry.resource)
    end
    self.entries[key] = nil
  end
  return true
end

function ResourceManager:clearUnused()
  local freed = 0
  for key, entry in pairs(self.entries) do
    if entry.refs <= 0 then
      if entry.resource and entry.resource.release then
        pcall(entry.resource.release, entry.resource)
      end
      self.entries[key] = nil
      freed = freed + 1
    end
  end
  return freed
end

function ResourceManager:releaseAll()
  for key, entry in pairs(self.entries) do
    if entry.resource and entry.resource.release then
      pcall(entry.resource.release, entry.resource)
    end
    self.entries[key] = nil
  end
end

function ResourceManager:stats()
  local total, active, unused = 0, 0, 0
  for _, e in pairs(self.entries) do
    total = total + 1
    if e.refs > 0 then active = active + 1 else unused = unused + 1 end
  end
  return {
    total = total,
    active = active,
    unused = unused,
    hits = self.hits,
    misses = self.misses,
  }
end

return ResourceManager
