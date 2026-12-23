-- EVOL Engine Unity-like API: MonoBehaviour
-- Clase base para scripts de gameplay (manuales en Lua o transpilados desde C#).
-- Soporta ciclo de vida completo: Awake, OnEnable, Start, FixedUpdate, Update, LateUpdate,
-- OnTriggerEnter2D/Stay/Exit, OnCollisionEnter2D, OnDisable, OnDestroy, Coroutines e Invoke.

local MonoBehaviour = {}
MonoBehaviour.__index = MonoBehaviour

local function deepCopy(val)
  if type(val) ~= "table" then return val end
  if getmetatable(val) and val.Clone then
    return val:Clone()
  end
  local copy = {}
  for k, v in pairs(val) do
    copy[k] = deepCopy(v)
  end
  return copy
end

-- Define una nueva subclase de MonoBehaviour:
--   local Player = MonoBehaviour.define("Player", { speed = 180 })
function MonoBehaviour.define(typeName, defaults)
  assert(type(typeName) == "string" and #typeName > 0, "MonoBehaviour.define requiere un nombre de clase")
  local cls = {
    typeName = typeName,
    _defaults = defaults or {},
    _isMonoBehaviourClass = true,
  }
  cls.__index = cls
  setmetatable(cls, { __index = MonoBehaviour })
  return cls
end

function MonoBehaviour._instantiate(cls, gameObject, overrides)
  local instance = setmetatable({}, cls)
  if cls._defaults then
    for k, v in pairs(cls._defaults) do
      instance[k] = deepCopy(v)
    end
  end
  if overrides then
    for k, v in pairs(overrides) do
      instance[k] = v
    end
  end
  instance.gameObject = gameObject
  instance.transform = gameObject.transform
  instance.enabled = (instance.enabled ~= false)
  instance._awoken = false
  instance._started = false
  instance._enabledActive = false
  instance._destroyed = false
  return instance
end

function MonoBehaviour:SetEnabled(flag)
  flag = flag == true
  if self.enabled == flag then return end
  self.enabled = flag
  if self.gameObject and self.gameObject._world then
    self.gameObject._world:_syncComponentActive(self)
  end
end

function MonoBehaviour:GetComponent(typeOrName)
  return self.gameObject:GetComponent(typeOrName)
end

function MonoBehaviour:TryGetComponent(typeOrName)
  local c = self.gameObject:GetComponent(typeOrName)
  return c ~= nil, c
end

function MonoBehaviour:AddComponent(cls, overrides)
  return self.gameObject:AddComponent(cls, overrides)
end

function MonoBehaviour:StartCoroutine(fn)
  local world = self.gameObject and self.gameObject._world
  if not world then
    error("StartCoroutine requiere que el GameObject pertenezca a un World activo", 2)
  end
  return world.coroutines:start(fn, self)
end

function MonoBehaviour:StopCoroutine(handle)
  local world = self.gameObject and self.gameObject._world
  if world then
    world.coroutines:stop(handle)
  end
end

function MonoBehaviour:StopAllCoroutines()
  local world = self.gameObject and self.gameObject._world
  if world then
    world.coroutines:stopByOwner(self)
  end
end

function MonoBehaviour:Invoke(methodName, delay)
  local world = self.gameObject and self.gameObject._world
  if not world then return end
  world:_scheduleInvoke(self, methodName, math.max(0, delay or 0))
end

function MonoBehaviour:CancelInvoke(methodName)
  local world = self.gameObject and self.gameObject._world
  if not world then return end
  world:_cancelInvoke(self, methodName)
end

return MonoBehaviour
