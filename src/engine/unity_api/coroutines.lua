-- EVOL Engine Unity-like API: Coroutines
-- Corrutinas nativas de Lua con instrucciones yield estilo Unity:
--   coroutine.yield(nil)                      -> espera al siguiente frame
--   coroutine.yield(WaitForSeconds(1.5))      -> espera tiempo escalado (Time.deltaTime)
--   coroutine.yield(WaitForSecondsRealtime(1))-> espera tiempo real (Time.unscaledDeltaTime)
--   coroutine.yield(WaitUntil(predicate))     -> espera hasta que predicate() sea true
--   coroutine.yield(WaitWhile(predicate))     -> espera mientras predicate() sea true

local Coroutines = {}

function Coroutines.WaitForSeconds(seconds)
  return { _wait = "seconds", remaining = math.max(0, seconds or 0) }
end

function Coroutines.WaitForSecondsRealtime(seconds)
  return { _wait = "realtime", remaining = math.max(0, seconds or 0) }
end

function Coroutines.WaitUntil(predicate)
  assert(type(predicate) == "function", "WaitUntil requiere una función predicado")
  return { _wait = "until", fn = predicate }
end

function Coroutines.WaitWhile(predicate)
  assert(type(predicate) == "function", "WaitWhile requiere una función predicado")
  return { _wait = "while", fn = predicate }
end

local Runner = {}
Runner.__index = Runner

function Coroutines.newRunner()
  return setmetatable({
    list = {},
    nextId = 1,
  }, Runner)
end

local function stepEntry(entry)
  if entry.cancelled then return false end
  if coroutine.status(entry.co) == "dead" then return false end
  local ok, yielded = coroutine.resume(entry.co)
  if not ok then
    error("Error en Coroutine: " .. tostring(yielded), 2)
  end
  if coroutine.status(entry.co) == "dead" then
    return false
  end
  entry.wait = yielded
  return true
end

-- Inicia una corrutina ejecutando hasta el primer yield de forma síncrona (igual que Unity).
function Runner:start(fn, owner)
  assert(type(fn) == "function", "StartCoroutine requiere una función")
  local entry = {
    id = self.nextId,
    co = coroutine.create(fn),
    owner = owner,
    wait = nil,
    cancelled = false,
  }
  self.nextId = self.nextId + 1
  if stepEntry(entry) then
    self.list[#self.list + 1] = entry
    return entry
  end
  return nil
end

function Runner:stop(handle)
  if not handle then return end
  handle.cancelled = true
end

function Runner:stopByOwner(owner)
  if not owner then return end
  for _, entry in ipairs(self.list) do
    if entry.owner == owner then
      entry.cancelled = true
    end
  end
end

function Runner:stopAll()
  for _, entry in ipairs(self.list) do
    entry.cancelled = true
  end
  self.list = {}
end

function Runner:activeCount()
  local count = 0
  for _, entry in ipairs(self.list) do
    if not entry.cancelled and coroutine.status(entry.co) ~= "dead" then
      count = count + 1
    end
  end
  return count
end

function Runner:update(dt, unscaledDt)
  dt = dt or 0
  unscaledDt = unscaledDt or dt
  local alive = {}
  -- Iteramos sobre snapshot para permitir que una corrutina inicie otra durante su ejecución
  local snapshot = self.list
  self.list = {}

  for _, entry in ipairs(snapshot) do
    if not entry.cancelled and coroutine.status(entry.co) ~= "dead" then
      local ready = false
      local w = entry.wait
      if w == nil then
        ready = true
      elseif type(w) == "table" and w._wait == "seconds" then
        w.remaining = w.remaining - dt
        ready = (w.remaining <= 0)
      elseif type(w) == "table" and w._wait == "realtime" then
        w.remaining = w.remaining - unscaledDt
        ready = (w.remaining <= 0)
      elseif type(w) == "table" and w._wait == "until" then
        ready = (w.fn() == true)
      elseif type(w) == "table" and w._wait == "while" then
        ready = (not w.fn())
      else
        ready = true
      end

      if ready then
        if stepEntry(entry) and not entry.cancelled then
          alive[#alive + 1] = entry
        end
      else
        alive[#alive + 1] = entry
      end
    end
  end

  -- Conserva corrutinas nuevas lanzadas dentro de este frame
  for _, extra in ipairs(self.list) do
    if not extra.cancelled and coroutine.status(extra.co) ~= "dead" then
      alive[#alive + 1] = extra
    end
  end
  self.list = alive
end

Coroutines.Runner = Runner
return Coroutines
