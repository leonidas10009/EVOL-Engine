-- EVOL Engine Unity-like API: HotReload
-- Permite recargar en caliente scripts Lua (manuales o generados por tools/cs2lua)
-- actualizando métodos y nuevos campos por defecto en todas las instancias activas
-- del World SIN perder el estado de ejecución (posición, vida, timers, corrutinas).

local evol = require("src.engine.evol")

local HotReload = {}
HotReload.__index = HotReload

function HotReload.new(world, opts)
  opts = opts or {}
  return setmetatable({
    world = world,
    interval = opts.interval or 0.5,
    timer = 0,
    watched = {}, -- moduleName -> { path, modtime, cls }
    onReload = opts.onReload,
    onError = opts.onError,
  }, HotReload)
end

local function getModTime(path)
  if evol and evol.filesystem and evol.filesystem.getInfo then
    local info = evol.filesystem.getInfo(path)
    if info and info.modtime then
      return info.modtime
    end
  end
  return nil
end

function HotReload:watch(moduleName, filePath)
  filePath = filePath or (moduleName:gsub("%.", "/") .. ".lua")
  self.watched[moduleName] = {
    path = filePath,
    modtime = getModTime(filePath),
    cls = package.loaded[moduleName],
  }
end

-- Recarga un módulo y actualiza in-place la metatable de todas las instancias vivas
-- en self.world que compartan `typeName`, conservando sus campos de estado actuales.
function HotReload:reload(moduleName, overrideClass)
  local prevLoaded = package.loaded[moduleName]
  local newClass = overrideClass

  if not newClass then
    package.loaded[moduleName] = nil
    local ok, loaded = pcall(require, moduleName)
    if not ok or type(loaded) ~= "table" then
      package.loaded[moduleName] = prevLoaded
      if self.onError then self.onError(moduleName, loaded) end
      return false, tostring(loaded)
    end
    newClass = loaded
  else
    package.loaded[moduleName] = newClass
  end

  local targetType = newClass.typeName
  local updated = 0

  if self.world and targetType then
    for _, go in ipairs(self.world.objects) do
      if not go._destroyed then
        for _, comp in ipairs(go.components) do
          if not comp._destroyed and comp.typeName == targetType then
            setmetatable(comp, newClass)
            if newClass._defaults then
              for k, v in pairs(newClass._defaults) do
                if rawget(comp, k) == nil then
                  comp[k] = v
                end
              end
            end
            if comp.OnHotReload then
              comp:OnHotReload()
            end
            updated = updated + 1
          end
        end
      end
    end
  end

  local entry = self.watched[moduleName]
  if entry then
    entry.cls = newClass
    entry.modtime = getModTime(entry.path)
  end

  if self.onReload then
    self.onReload(moduleName, updated, newClass)
  end
  return true, updated
end

function HotReload:poll(dt)
  self.timer = self.timer + (dt or 0)
  if self.timer < self.interval then return 0 end
  self.timer = 0
  local reloaded = 0
  for moduleName, entry in pairs(self.watched) do
    local mt = getModTime(entry.path)
    if mt and entry.modtime and mt ~= entry.modtime then
      local ok = self:reload(moduleName)
      if ok then reloaded = reloaded + 1 end
    elseif mt and not entry.modtime then
      entry.modtime = mt
    end
  end
  return reloaded
end

return HotReload
