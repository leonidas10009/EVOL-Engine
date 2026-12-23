-- EVOL Engine Unity-like API: Puentes Input, Physics2D y Debug
-- Conectan la API estilo Unity con LÖVE (teclado/ratón/gráficos) y el World de GameObjects,
-- manteniendo soporte 100% testeable en modo headless.

local evol = require("src.engine.evol")
local Vector2 = require("src.engine.unity_api.vector2")
local Color = require("src.engine.unity_api.color")
local GameObjectMod = require("src.engine.unity_api.game_object")
local LayerMask = require("src.engine.unity_api.layer_mask")

-- === Input ===
local Input = {
  _down = {},
  _prev = {},
  _mouseDown = {},
  _mousePrev = {},
  _mockKeys = nil,
  _mockMousePos = nil,
}

local function isKeyDownRaw(key)
  if Input._mockKeys then
    return Input._mockKeys[key] == true
  end
  if evol and evol.keyboard and evol.keyboard.isDown then
    return evol.keyboard.isDown(key)
  end
  return false
end

local function isMouseDownRaw(btn)
  if evol and evol.mouse and evol.mouse.isDown then
    return evol.mouse.isDown(btn)
  end
  return false
end

-- Debe llamarse al inicio de cada frame si se usan GetKeyDown / GetKeyUp
function Input.poll()
  Input._prev = {}
  for k, v in pairs(Input._down) do
    Input._prev[k] = v
  end
  Input._mousePrev = {}
  for k, v in pairs(Input._mouseDown) do
    Input._mousePrev[k] = v
  end
end

function Input.onKeyPressed(key)
  Input._down[key] = true
end

function Input.onKeyReleased(key)
  Input._down[key] = false
end

function Input.setMockKeys(map)
  Input._mockKeys = map
end

function Input.GetKey(key)
  return isKeyDownRaw(key) or Input._down[key] == true
end

function Input.GetKeyDown(key)
  return (Input._down[key] == true) and not (Input._prev[key] == true)
end

function Input.GetKeyUp(key)
  return not (Input._down[key] == true) and (Input._prev[key] == true)
end

function Input.GetAxisRaw(axisName)
  if axisName == "Horizontal" then
    local left = (Input.GetKey("a") or Input.GetKey("left")) and 1 or 0
    local right = (Input.GetKey("d") or Input.GetKey("right")) and 1 or 0
    return right - left
  elseif axisName == "Vertical" then
    local up = (Input.GetKey("w") or Input.GetKey("up")) and 1 or 0
    local down = (Input.GetKey("s") or Input.GetKey("down")) and 1 or 0
    return down - up -- Convención EVOL/LÖVE: +Y abajo
  end
  return 0
end

Input.GetAxis = Input.GetAxisRaw

function Input.GetMouseButton(btn)
  -- Unity usa 0=izq, 1=der, 2=centro; LÖVE usa 1, 2, 3
  return isMouseDownRaw((btn or 0) + 1)
end

function Input.GetMousePosition()
  if Input._mockMousePos then
    return Input._mockMousePos:Clone()
  end
  if evol and evol.mouse and evol.mouse.getPosition then
    local mx, my = evol.mouse.getPosition()
    return Vector2.new(mx, my)
  end
  return Vector2.new(0, 0)
end

function Input.GetMouseWorldPosition(camera)
  local screen = Input.GetMousePosition()
  if camera and camera.screenToWorld then
    local wx, wy = camera:screenToWorld(screen.x, screen.y)
    return Vector2.new(wx, wy)
  end
  return screen
end

-- === Physics2D ===
local Physics2D = {}

local function matchesTagSpec(go, tagSpec)
  if type(tagSpec) == "string" then
    return go:HasTag(tagSpec)
  elseif type(tagSpec) == "table" then
    for _, t in ipairs(tagSpec) do
      if go:HasTag(t) then return true end
    end
  end
  return false
end

local function isIgnoredObject(go, ignoreSpec)
  if not ignoreSpec then return false end
  if ignoreSpec == go then return true end
  if type(ignoreSpec) == "table" and not ignoreSpec.transform then
    for _, item in ipairs(ignoreSpec) do
      if item == go then return true end
    end
  end
  return false
end

local function matchesQuery(go, opts, isRaycast)
  if type(opts) == "function" then
    return opts(go)
  end
  opts = opts or {}
  if isIgnoredObject(go, opts.ignore) then return false end
  if isRaycast and not opts.includeIgnoreRaycast then
    if go.ignoreRaycast then return false end
    local mask = opts.layerMask
    if mask == nil then
      mask = LayerMask.DefaultRaycastLayers
    end
    if not LayerMask.Matches(mask, go.layer) then return false end
  elseif opts.layerMask ~= nil then
    if not LayerMask.Matches(opts.layerMask, go.layer) then return false end
  end
  if opts.tag and not matchesTagSpec(go, opts.tag) then return false end
  if opts.excludeTag and matchesTagSpec(go, opts.excludeTag) then return false end
  if opts.filter and not opts.filter(go) then return false end
  return true
end

-- Consulta circular sobre GameObjects activos del World (acepta filterFn o tabla { layerMask, tag, excludeTag, ignore, filter })
function Physics2D.OverlapCircleAll(point, radius, filterOrOpts, world)
  local opts = (type(filterOrOpts) == "table") and filterOrOpts or nil
  world = world or (opts and opts.world) or GameObjectMod.World.getCurrent()
  local hits = {}
  local px, py = point.x or 0, point.y or 0
  for _, go in ipairs(world.objects) do
    if not go._destroyed and go:isActiveInHierarchy() then
      if matchesQuery(go, filterOrOpts, false) then
        local pos = go.transform.position
        local dx, dy = pos.x - px, pos.y - py
        local r = radius + (go.colliderRadius or 0)
        if dx * dx + dy * dy <= r * r then
          hits[#hits + 1] = go
        end
      end
    end
  end
  return hits
end

function Physics2D.OverlapCircle(point, radius, filterOrOpts, world)
  local hits = Physics2D.OverlapCircleAll(point, radius, filterOrOpts, world)
  return hits[1]
end

-- RaycastAll 2D: devuelve todos los impactos ordenados por distancia ascendente.
-- Ignora automáticamente objetos en capa `IgnoreRaycast` o con `go.ignoreRaycast = true` (salvo includeIgnoreRaycast = true).
function Physics2D.RaycastAll(origin, direction, distance, opts)
  opts = opts or {}
  distance = distance or 1000
  local dir = direction.normalized
  if dir.sqrMagnitude == 0 then return {} end

  -- Si se entrega un evol.physics.World, delegamos a Box2D
  if opts.loveWorld and opts.loveWorld.rayCast then
    local hits = {}
    local x1, y1 = origin.x, origin.y
    local x2, y2 = x1 + dir.x * distance, y1 + dir.y * distance
    opts.loveWorld:rayCast(x1, y1, x2, y2, function(fixture, x, y, xn, yn, fraction)
      hits[#hits + 1] = {
        fixture = fixture,
        point = Vector2.new(x, y),
        normal = Vector2.new(xn, yn),
        distance = fraction * distance,
        fraction = fraction,
      }
      return 1
    end)
    table.sort(hits, function(a, b) return a.distance < b.distance end)
    return hits
  end

  local world = opts.world or GameObjectMod.World.getCurrent()
  local hits = {}
  local ox, oy = origin.x, origin.y
  for _, go in ipairs(world.objects) do
    if not go._destroyed and go:isActiveInHierarchy() and (go.colliderRadius or 0) > 0 then
      if matchesQuery(go, opts, true) then
        local c = go.transform.position
        local r = go.colliderRadius
        local mx, my = ox - c.x, oy - c.y
        local b = mx * dir.x + my * dir.y
        local cTerm = mx * mx + my * my - r * r
        if not (cTerm > 0 and b > 0) then
          local discr = b * b - cTerm
          if discr >= 0 then
            local t = math.max(0, -b - math.sqrt(discr))
            if t <= distance then
              local hx, hy = ox + dir.x * t, oy + dir.y * t
              local n = Vector2.new(hx - c.x, hy - c.y).normalized
              hits[#hits + 1] = {
                gameObject = go,
                transform = go.transform,
                point = Vector2.new(hx, hy),
                normal = n,
                distance = t,
              }
            end
          end
        end
      end
    end
  end
  table.sort(hits, function(a, b) return a.distance < b.distance end)
  return hits
end

function Physics2D.Raycast(origin, direction, distance, opts)
  local hits = Physics2D.RaycastAll(origin, direction, distance, opts)
  return hits[1]
end

-- === Debug ===
local Debug = {
  _logs = {},
  _lines = {},
  silent = false,
}

local function pushLog(level, msg)
  local entry = { level = level, message = tostring(msg) }
  Debug._logs[#Debug._logs + 1] = entry
  if not Debug.silent then
    print(string.format("[%s] %s", level, entry.message))
  end
end

function Debug.Log(msg)        pushLog("INFO", msg) end
function Debug.LogWarning(msg) pushLog("WARN", msg) end
function Debug.LogError(msg)   pushLog("ERROR", msg) end

function Debug.getLogs() return Debug._logs end
function Debug.clearLogs() Debug._logs = {} end

function Debug.DrawLine(a, b, color, duration)
  Debug._lines[#Debug._lines + 1] = {
    x1 = a.x, y1 = a.y,
    x2 = b.x, y2 = b.y,
    color = color or Color.green,
    remaining = duration or 0,
  }
end

function Debug.update(dt)
  local alive = {}
  for _, l in ipairs(Debug._lines) do
    l.remaining = l.remaining - (dt or 0)
    if l.remaining > 0 then
      alive[#alive + 1] = l
    end
  end
  Debug._lines = alive
end

function Debug.draw(camera)
  if not (evol and evol.graphics) or #Debug._lines == 0 then return end
  local g = evol.graphics
  g.push("all")
  g.setLineWidth(1.5)
  for _, l in ipairs(Debug._lines) do
    g.setColor(l.color.r, l.color.g, l.color.b, l.color.a)
    if camera and camera.worldToScreen then
      local sx1, sy1 = camera:worldToScreen(l.x1, l.y1)
      local sx2, sy2 = camera:worldToScreen(l.x2, l.y2)
      g.line(sx1, sy1, sx2, sy2)
    else
      g.line(l.x1, l.y1, l.x2, l.y2)
    end
  end
  g.pop()
end

return {
  Input = Input,
  Physics2D = Physics2D,
  Debug = Debug,
}
