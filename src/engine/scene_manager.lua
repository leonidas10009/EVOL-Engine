-- EVOL Engine — SceneManager y Serialización de Escenas (.evol.json) [P0.1]
-- Permite:
--   * Registrar escenas por nombre y cambiar entre ellas con transiciones suaves (fade out -> cambio -> fade in)
--   * Pila de escenas (pushScene / popScene) para menús de pausa o inventario sin destruir el nivel
--   * Serializar y deserializar Worlds de EVOL Scripting API (GameObject, Transform, Tags, Layer, Componentes) a JSON

local evol = require("src.engine.evol")
local JSON = require("src.util.json")

local SceneManager = {}
SceneManager.__index = SceneManager

function SceneManager.new(opts)
  opts = opts or {}
  local self = setmetatable({
    registry = {},      -- sceneName -> factory(params) -> sceneObj
    stack = {},         -- pila de escenas activas (última = actual)
    buildScenes = {},   -- lista ordenada de inicio: { { name, title, path, enabled } }
    currentIndex = nil,
    transition = nil,   -- { phase="out"|"in", timer, halfDur, targetName, params, color }
    onTransition = opts.onTransition,
  }, SceneManager)
  if opts.buildScenes then self:setBuildScenes(opts.buildScenes) end
  return self
end

-- === Gestión de Orden de Escenas de Inicio (Build Settings / evol.project.json) ===

function SceneManager:setBuildScenes(list)
  self.buildScenes = {}
  for _, item in ipairs(list or {}) do
    self.buildScenes[#self.buildScenes + 1] = {
      name = item.name or item.id or ("scene_" .. (#self.buildScenes + 1)),
      title = item.title or item.name or ("Escena " .. (#self.buildScenes + 1)),
      path = item.path or ("scenes/" .. (item.name or "scene") .. ".evol.json"),
      enabled = item.enabled ~= false,
    }
  end
  return self.buildScenes
end

function SceneManager:addBuildScene(entry)
  assert(type(entry) == "table" and entry.name, "addBuildScene requiere { name, ... }")
  self.buildScenes[#self.buildScenes + 1] = {
    name = entry.name,
    title = entry.title or entry.name,
    path = entry.path or ("scenes/" .. entry.name .. ".evol.json"),
    enabled = entry.enabled ~= false,
  }
  return #self.buildScenes
end

function SceneManager:removeBuildScene(index)
  if index < 1 or index > #self.buildScenes then return false end
  table.remove(self.buildScenes, index)
  return true
end

function SceneManager:moveScene(index, delta)
  local target = index + delta
  if index < 1 or index > #self.buildScenes or target < 1 or target > #self.buildScenes then
    return false
  end
  self.buildScenes[index], self.buildScenes[target] = self.buildScenes[target], self.buildScenes[index]
  return true
end

function SceneManager:setSceneEnabled(index, enabled)
  local sc = self.buildScenes[index]
  if not sc then return false end
  sc.enabled = enabled == true
  return true
end

function SceneManager:setStartScene(index)
  if index < 1 or index > #self.buildScenes then return false end
  local sc = table.remove(self.buildScenes, index)
  sc.enabled = true
  table.insert(self.buildScenes, 1, sc)
  return true
end

function SceneManager:getStartScene()
  for i, sc in ipairs(self.buildScenes) do
    if sc.enabled then return sc, i end
  end
  return nil, nil
end

function SceneManager:startFirstScene(params)
  local sc, idx = self:getStartScene()
  assert(sc, "No hay ninguna escena habilitada en buildScenes")
  self.currentIndex = idx
  return self:loadScene(sc.name, params)
end

function SceneManager:loadByIndex(index, params)
  local sc = self.buildScenes[index]
  assert(sc and sc.enabled, "Índice de escena inválido o deshabilitado: " .. tostring(index))
  self.currentIndex = index
  return self:loadScene(sc.name, params)
end

function SceneManager:loadNextScene(opts)
  opts = opts or {}
  local curIdx = self.currentIndex or 0
  for i = curIdx + 1, #self.buildScenes do
    local sc = self.buildScenes[i]
    if sc.enabled then
      self.currentIndex = i
      if opts.fade then
        self:transitionTo(sc.name, opts)
        return sc
      end
      return self:loadScene(sc.name, opts.params)
    end
  end
  return nil
end

function SceneManager:saveBuildSettings(path)
  path = path or "evol.project.json"
  local payload = JSON.encode({
    format = "evol.project",
    version = 1,
    scenes = self.buildScenes,
  })
  if evol and evol.filesystem and evol.filesystem.write then
    local ok = evol.filesystem.write(path, payload)
    if ok then return true, path, payload end
  end
  local f, err = io.open(path, "wb")
  if not f then return false, err end
  f:write(payload)
  f:close()
  return true, path, payload
end

function SceneManager:loadBuildSettings(path)
  path = path or "evol.project.json"
  local raw = nil
  if evol and evol.filesystem and evol.filesystem.read then
    raw = evol.filesystem.read(path)
  end
  if not raw then
    local f = io.open(path, "rb")
    if f then raw = f:read("*a"); f:close() end
  end
  if not raw then return false, "No se encontró " .. path end
  local ok, data = pcall(JSON.decode, raw)
  if not ok or type(data) ~= "table" or type(data.scenes) ~= "table" then
    return false, "Formato evol.project.json inválido"
  end
  self:setBuildScenes(data.scenes)
  return true, self.buildScenes
end

function SceneManager:register(name, factory)
  assert(type(name) == "string" and type(factory) == "function", "SceneManager:register requiere (name, factory)")
  self.registry[name] = factory
end

function SceneManager:current()
  return self.stack[#self.stack]
end

function SceneManager:depth()
  return #self.stack
end

local function activateScene(self, name, params, replaceTop)
  local factory = assert(self.registry[name], "Escena no registrada: " .. tostring(name))
  if replaceTop and #self.stack > 0 then
    local prev = table.remove(self.stack)
    if prev.onExit then prev:onExit() end
    if prev.release then prev:release() end
  elseif #self.stack > 0 then
    local prev = self.stack[#self.stack]
    if prev.onPause then prev:onPause() end
  end
  local scene = factory(params)
  scene._sceneName = name
  self.stack[#self.stack + 1] = scene
  if scene.onEnter then scene:onEnter(params) end
  if self.onTransition then self.onTransition(name, scene) end
  return scene
end

function SceneManager:loadScene(name, params)
  return activateScene(self, name, params, true)
end

function SceneManager:pushScene(name, params)
  return activateScene(self, name, params, false)
end

function SceneManager:popScene()
  if #self.stack == 0 then return nil end
  local top = table.remove(self.stack)
  if top.onExit then top:onExit() end
  if top.release then top:release() end
  local resumed = self.stack[#self.stack]
  if resumed and resumed.onResume then resumed:onResume() end
  return resumed
end

-- Cambio de escena con transición suave (fade out -> loadScene -> fade in)
function SceneManager:transitionTo(name, opts)
  opts = opts or {}
  assert(self.registry[name], "Escena no registrada: " .. tostring(name))
  local dur = math.max(0.02, opts.duration or 0.4)
  self.transition = {
    phase = "out",
    timer = 0,
    halfDur = dur * 0.5,
    targetName = name,
    params = opts.params,
    color = opts.color or { 0.02, 0.03, 0.06 },
  }
end

function SceneManager:isTransitioning()
  return self.transition ~= nil
end

function SceneManager:update(dt)
  dt = dt or 0
  local tr = self.transition
  if tr then
    tr.timer = tr.timer + dt
    if tr.phase == "out" and tr.timer >= tr.halfDur then
      self:loadScene(tr.targetName, tr.params)
      tr.phase = "in"
      tr.timer = 0
    elseif tr.phase == "in" and tr.timer >= tr.halfDur then
      self.transition = nil
    end
  end
  local cur = self:current()
  if cur and cur.update then cur:update(dt) end
end

function SceneManager:draw()
  for _, s in ipairs(self.stack) do
    if s.draw then s:draw() end
  end
  local tr = self.transition
  if tr and evol and evol.graphics then
    local t = math.min(1, tr.timer / math.max(0.001, tr.halfDur))
    local alpha = (tr.phase == "out") and t or (1 - t)
    local g = evol.graphics
    g.push("all")
    g.setColor(tr.color[1], tr.color[2], tr.color[3], alpha)
    g.rectangle("fill", 0, 0, g.getWidth(), g.getHeight())
    g.pop()
  end
end

-- === Serialización de Worlds de EVOL Scripting API (.evol.json) ===

local function serializeValue(v)
  local tv = type(v)
  if tv == "number" or tv == "string" or tv == "boolean" then return v end
  if tv == "table" then
    if type(v.x) == "number" and type(v.y) == "number" and getmetatable(v) ~= nil then
      return { __vec2 = true, x = v.x, y = v.y }
    end
    local out = {}
    for k, sub in pairs(v) do
      if type(k) == "string" or type(k) == "number" then
        local sv = serializeValue(sub)
        if sv ~= nil then out[k] = sv end
      end
    end
    return out
  end
  return nil
end

local function deserializeValue(v, Vector2)
  if type(v) ~= "table" then return v end
  if v.__vec2 then return Vector2.new(v.x or 0, v.y or 0) end
  local out = {}
  for k, sub in pairs(v) do
    out[k] = deserializeValue(sub, Vector2)
  end
  return out
end

function SceneManager.serializeWorld(world, meta)
  local objects = {}
  for _, go in ipairs(world.objects or {}) do
    if not go._destroyed then
      local extraTags = {}
      for t, on in pairs(go._tags or {}) do
        if on then extraTags[#extraTags + 1] = t end
      end
      table.sort(extraTags)
      local comps = {}
      for _, c in ipairs(go.components or {}) do
        if not c._destroyed then
          local props = {}
          if c._defaults then
            for k in pairs(c._defaults) do
              local val = rawget(c, k)
              if val ~= nil then props[k] = serializeValue(val) end
            end
          end
          comps[#comps + 1] = {
            type = c.typeName,
            enabled = c.enabled ~= false,
            props = props,
          }
        end
      end
      local pos = go.transform.position
      objects[#objects + 1] = {
        name = go.name,
        tag = go.tag,
        tags = extraTags,
        layer = go.layer,
        ignoreRaycast = go.ignoreRaycast == true,
        colliderRadius = go.colliderRadius or 0,
        active = go.activeSelf ~= false,
        x = pos.x,
        y = pos.y,
        rotation = go.transform.rotation,
        components = comps,
      }
    end
  end
  return JSON.encode({
    format = "evol.scene",
    version = 1,
    meta = meta or {},
    objects = objects,
  })
end

function SceneManager.deserializeWorld(jsonStr, componentRegistry, opts)
  local Evol = require("src.engine.unity_api")
  local data = JSON.decode(jsonStr)
  assert(type(data) == "table" and data.format == "evol.scene", "Formato .evol.json inválido")
  local world = Evol.World.new(opts)
  componentRegistry = componentRegistry or {}
  for _, o in ipairs(data.objects or {}) do
    local go = Evol.GameObject.new(o.name, {
      world = world,
      tag = o.tag,
      tags = o.tags,
      layer = o.layer,
      ignoreRaycast = o.ignoreRaycast,
      active = o.active,
      x = o.x,
      y = o.y,
      rotation = o.rotation,
    })
    go.colliderRadius = o.colliderRadius or 0
    for _, cd in ipairs(o.components or {}) do
      local cls = componentRegistry[cd.type]
      if cls then
        local props = deserializeValue(cd.props or {}, Evol.Vector2)
        props.enabled = (cd.enabled ~= false)
        go:AddComponent(cls, props)
      end
    end
  end
  return world, data.meta
end

return SceneManager
