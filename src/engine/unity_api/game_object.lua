-- EVOL Engine Unity-like API: GameObject y ScriptWorld
-- Gestiona entidades, componentes MonoBehaviour, orden de ejecución estilo Unity,
-- acumulador de paso fijo (FixedUpdate), puente con TriggerZone y destrucción diferida.

local Time = require("src.engine.unity_api.time")
local Transform = require("src.engine.unity_api.transform")
local MonoBehaviour = require("src.engine.unity_api.mono_behaviour")
local Coroutines = require("src.engine.unity_api.coroutines")
local LayerMask = require("src.engine.unity_api.layer_mask")

local GameObject = {}
GameObject.__index = GameObject

local World = {}
World.__index = World
World.current = nil

function World.new(opts)
  opts = opts or {}
  local w = setmetatable({
    objects = {},
    coroutines = Coroutines.newRunner(),
    invokes = {},
    destroyQueue = {},
    triggerTrackers = {}, -- { triggerZone, actorTag }
    fixedAccumulator = 0,
    nextId = 1,
  }, World)
  if opts.setAsCurrent ~= false then
    World.current = w
  end
  return w
end

function World.setCurrent(world)
  World.current = world
end

function World.getCurrent()
  if not World.current then
    World.current = World.new()
  end
  return World.current
end

-- === GameObject ===

function GameObject.new(name, opts)
  opts = opts or {}
  local world = opts.world or World.getCurrent()
  local layerIdx = 0
  if type(opts.layer) == "string" then
    local resolved = LayerMask.NameToLayer(opts.layer)
    layerIdx = (resolved >= 0) and resolved or 0
  elseif type(opts.layer) == "number" then
    layerIdx = opts.layer
  end
  local extraTags = {}
  if type(opts.tags) == "table" then
    for _, t in ipairs(opts.tags) do extraTags[t] = true end
  end
  local go = setmetatable({
    id = world.nextId,
    name = name or ("GameObject_" .. world.nextId),
    tag = opts.tag or "Untagged",
    _tags = extraTags,
    layer = layerIdx,
    ignoreRaycast = opts.ignoreRaycast == true,
    activeSelf = (opts.active ~= false),
    components = {},
    _world = world,
    _destroyed = false,
  }, GameObject)
  world.nextId = world.nextId + 1
  go.transform = Transform.new(go, opts.x or 0, opts.y or 0, opts.rotation or 0)
  world.objects[#world.objects + 1] = go
  return go
end

function GameObject:CompareTag(tag)
  return self.tag == tag or (self._tags and self._tags[tag] == true)
end

GameObject.HasTag = GameObject.CompareTag

function GameObject:AddTag(tag)
  if type(tag) == "string" and #tag > 0 then
    self._tags = self._tags or {}
    self._tags[tag] = true
  end
end

function GameObject:RemoveTag(tag)
  if self._tags then self._tags[tag] = nil end
  if self.tag == tag then self.tag = "Untagged" end
end

function GameObject:isActiveInHierarchy()
  if not self.activeSelf or self._destroyed then return false end
  local p = self.transform.parent
  while p do
    if p.gameObject and (not p.gameObject.activeSelf or p.gameObject._destroyed) then
      return false
    end
    p = p.parent
  end
  return true
end

function GameObject:SetActive(flag)
  flag = flag == true
  if self.activeSelf == flag then return end
  self.activeSelf = flag
  if self._world then
    self._world:_syncObjectHierarchy(self)
  end
end

function GameObject:AddComponent(cls, overrides)
  assert(cls and cls._isMonoBehaviourClass, "AddComponent requiere una clase creada con MonoBehaviour.define")
  local comp = MonoBehaviour._instantiate(cls, self, overrides)
  self.components[#self.components + 1] = comp
  if self._world then
    self._world:_initComponent(comp)
  end
  return comp
end

function GameObject:GetComponent(typeOrName)
  local targetName = (type(typeOrName) == "table") and typeOrName.typeName or typeOrName
  for _, c in ipairs(self.components) do
    if not c._destroyed and (c.typeName == targetName or getmetatable(c) == typeOrName) then
      return c
    end
  end
  return nil
end

function GameObject:TryGetComponent(typeOrName)
  local c = self:GetComponent(typeOrName)
  return c ~= nil, c
end

function GameObject:GetComponents(typeOrName)
  local res = {}
  local targetName = (type(typeOrName) == "table") and typeOrName.typeName or typeOrName
  for _, c in ipairs(self.components) do
    if not c._destroyed and (not targetName or c.typeName == targetName or getmetatable(c) == typeOrName) then
      res[#res + 1] = c
    end
  end
  return res
end

-- Métodos estáticos estilo Unity (operan sobre World.current por defecto)
function GameObject.Find(name, world)
  world = world or World.getCurrent()
  for _, go in ipairs(world.objects) do
    if not go._destroyed and go:isActiveInHierarchy() and go.name == name then
      return go
    end
  end
  return nil
end

function GameObject.FindWithTag(tag, world)
  world = world or World.getCurrent()
  for _, go in ipairs(world.objects) do
    if not go._destroyed and go:isActiveInHierarchy() and go:HasTag(tag) then
      return go
    end
  end
  return nil
end

function GameObject.FindGameObjectsWithTag(tag, world)
  world = world or World.getCurrent()
  local res = {}
  for _, go in ipairs(world.objects) do
    if not go._destroyed and go:isActiveInHierarchy() and go:HasTag(tag) then
      res[#res + 1] = go
    end
  end
  return res
end

-- Instancia un prefab (tabla declarativa { name, tag, layer, components = { { cls, props }, ... } } o función factory)
function GameObject.Instantiate(prefab, pos, rotation, world)
  world = world or World.getCurrent()
  if type(prefab) == "function" then
    return prefab(pos, rotation, world)
  end
  local go = GameObject.new(prefab.name or "Clone", {
    world = world,
    tag = prefab.tag,
    layer = prefab.layer,
    x = pos and pos.x or 0,
    y = pos and pos.y or 0,
    rotation = rotation or 0,
  })
  if prefab.components then
    for _, entry in ipairs(prefab.components) do
      if entry._isMonoBehaviourClass then
        go:AddComponent(entry)
      else
        go:AddComponent(entry[1] or entry.class, entry[2] or entry.props)
      end
    end
  end
  return go
end

function GameObject.Destroy(target, delay, world)
  if not target then return end
  world = world or (target._world or (target.gameObject and target.gameObject._world) or World.getCurrent())
  world:destroy(target, delay)
end

-- === World Lifecycle & Execution Order ===

function World:_initComponent(comp)
  if not comp._awoken then
    comp._awoken = true
    if comp.Awake then comp:Awake() end
  end
  self:_syncComponentActive(comp)
end

function World:_syncComponentActive(comp)
  if comp._destroyed then return end
  local shouldBeActive = comp.enabled and comp.gameObject:isActiveInHierarchy()
  if shouldBeActive and not comp._enabledActive then
    comp._enabledActive = true
    if comp.OnEnable then comp:OnEnable() end
  elseif not shouldBeActive and comp._enabledActive then
    comp._enabledActive = false
    if comp.OnDisable then comp:OnDisable() end
  end
end

function World:_syncObjectHierarchy(go)
  for _, comp in ipairs(go.components) do
    self:_syncComponentActive(comp)
  end
  for _, childTransform in ipairs(go.transform.children) do
    if childTransform.gameObject then
      self:_syncObjectHierarchy(childTransform.gameObject)
    end
  end
end

function World:_scheduleInvoke(comp, methodName, delay)
  self.invokes[#self.invokes + 1] = {
    comp = comp,
    methodName = methodName,
    remaining = delay,
    cancelled = false,
  }
end

function World:_cancelInvoke(comp, methodName)
  for _, item in ipairs(self.invokes) do
    if item.comp == comp and (not methodName or item.methodName == methodName) then
      item.cancelled = true
    end
  end
end

function World:destroy(target, delay)
  delay = delay or 0
  self.destroyQueue[#self.destroyQueue + 1] = {
    target = target,
    remaining = delay,
  }
end

-- Conecta una instancia de src/engine/trigger_zone.lua para que dispare
-- OnTriggerEnter2D / OnTriggerStay2D / OnTriggerExit2D en los MonoBehaviour del actor.
function World:bindTriggerZone(triggerZone, targetGameObject)
  assert(triggerZone and targetGameObject, "bindTriggerZone requiere (triggerZone, gameObject)")
  -- Envolvemos los callbacks de cada zona registrada para reenviar al GameObject
  local function dispatch(methodName, zone, actor, dt)
    if not actor or actor._destroyed or not actor:isActiveInHierarchy() then return end
    for _, comp in ipairs(actor.components) do
      if not comp._destroyed and comp._enabledActive and comp[methodName] then
        comp[methodName](comp, zone, dt)
      end
    end
  end
  for _, z in ipairs(triggerZone.zones) do
    if not z._unityBound then
      z._unityBound = true
      local origEnter, origStay, origExit = z.onEnter, z.onStay, z.onExit
      z.onEnter = function(zone, actor)
        if origEnter then origEnter(zone, actor) end
        dispatch("OnTriggerEnter2D", zone, actor)
      end
      z.onStay = function(zone, actor, dt)
        if origStay then origStay(zone, actor, dt) end
        dispatch("OnTriggerStay2D", zone, actor, dt)
      end
      z.onExit = function(zone, actor)
        if origExit then origExit(zone, actor) end
        dispatch("OnTriggerExit2D", zone, actor)
      end
    end
  end
  self.triggerTrackers[#self.triggerTrackers + 1] = {
    tz = triggerZone,
    actor = targetGameObject,
  }
end

function World:_iterActiveComponents(fn)
  -- Snapshot para tolerar instanciaciones/destrucciones en medio del frame
  local comps = {}
  for _, go in ipairs(self.objects) do
    if not go._destroyed and go:isActiveInHierarchy() then
      for _, c in ipairs(go.components) do
        if not c._destroyed and c._enabledActive then
          comps[#comps + 1] = c
        end
      end
    end
  end
  for _, c in ipairs(comps) do
    if not c._destroyed and c._enabledActive then
      fn(c)
    end
  end
end

function World:_flushDestroyQueue(dt)
  if #self.destroyQueue == 0 then return end
  local remaining = {}
  local toDestroy = {}
  for _, item in ipairs(self.destroyQueue) do
    item.remaining = item.remaining - dt
    if item.remaining <= 0 then
      toDestroy[#toDestroy + 1] = item.target
    else
      remaining[#remaining + 1] = item
    end
  end
  self.destroyQueue = remaining

  for _, target in ipairs(toDestroy) do
    if target.components then
      -- Es un GameObject
      if not target._destroyed then
        target._destroyed = true
        for _, c in ipairs(target.components) do
          if not c._destroyed then
            self.coroutines:stopByOwner(c)
            if c._enabledActive then
              c._enabledActive = false
              if c.OnDisable then c:OnDisable() end
            end
            c._destroyed = true
            if c.OnDestroy then c:OnDestroy() end
          end
        end
      end
    elseif not target._destroyed then
      -- Es un componente individual
      self.coroutines:stopByOwner(target)
      if target._enabledActive then
        target._enabledActive = false
        if target.OnDisable then target:OnDisable() end
      end
      target._destroyed = true
      if target.OnDestroy then target:OnDestroy() end
    end
  end

  -- Compactar objetos destruidos
  if #toDestroy > 0 then
    local alive = {}
    for _, go in ipairs(self.objects) do
      if not go._destroyed then
        alive[#alive + 1] = go
      end
    end
    self.objects = alive
  end
end

-- Ejecuta un frame completo respetando el orden oficial de Unity:
-- Start -> FixedUpdate -> Triggers -> Update -> Invoke & Coroutines -> LateUpdate -> Destroy
function World:step(rawDt)
  local dt = Time.step(rawDt)
  local unscaledDt = Time.unscaledDeltaTime

  -- 1. Start (una única vez antes del primer FixedUpdate/Update)
  self:_iterActiveComponents(function(c)
    if not c._started then
      c._started = true
      if c.Start then c:Start() end
    end
  end)

  -- 2. FixedUpdate con acumulador determinista
  self.fixedAccumulator = self.fixedAccumulator + dt
  local fixedDt = Time.fixedDeltaTime
  local steps = 0
  while self.fixedAccumulator >= fixedDt and steps < 8 do
    self.fixedAccumulator = self.fixedAccumulator - fixedDt
    steps = steps + 1
    self:_iterActiveComponents(function(c)
      if c.FixedUpdate then c:FixedUpdate() end
    end)
  end

  -- 3. TriggerZone bridge (OnTriggerExit2D -> OnTriggerEnter2D -> OnTriggerStay2D)
  for _, tracker in ipairs(self.triggerTrackers) do
    local actor = tracker.actor
    if actor and not actor._destroyed and actor:isActiveInHierarchy() then
      local pos = actor.transform.position
      tracker.tz:update(pos.x, pos.y, dt, actor)
    end
  end

  -- 4. Update
  self:_iterActiveComponents(function(c)
    if c.Update then c:Update() end
  end)

  -- 5. Invoke timers
  if #self.invokes > 0 then
    local nextInvokes = {}
    for _, item in ipairs(self.invokes) do
      if not item.cancelled and not item.comp._destroyed then
        item.remaining = item.remaining - dt
        if item.remaining <= 0 then
          local fn = item.comp[item.methodName]
          if fn then fn(item.comp) end
        else
          nextInvokes[#nextInvokes + 1] = item
        end
      end
    end
    self.invokes = nextInvokes
  end

  -- 6. Coroutines
  self.coroutines:update(dt, unscaledDt)

  -- 7. LateUpdate
  self:_iterActiveComponents(function(c)
    if c.LateUpdate then c:LateUpdate() end
  end)

  -- 8. Limpieza de destrucción diferida
  self:_flushDestroyQueue(dt)
end

return {
  GameObject = GameObject,
  World = World,
}
