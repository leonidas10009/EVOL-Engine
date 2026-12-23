-- EVOL Engine — InputMap (Acciones abstractas, Gamepad/Mando y Remapeo persistente) [P0.5]
-- Desacopla el gameplay de teclas concretas:
--   * Acciones con múltiples bindings simultáneos (teclado, ratón, botones y ejes de mando SDL)
--   * Estados exactos por frame: isActionDown, isActionPressed, isActionReleased
--   * Ejes analógicos/digitales con deadzone configurable (getAxis, getMoveVector)
--   * Remapeo en vivo (`rebind`) y serialización (`serialize` / `deserialize`) compatible con SaveSystem

local evol = require("src.engine.evol")

local InputMap = {}
InputMap.__index = InputMap

local function cloneBindings(src)
  local out = {}
  for action, list in pairs(src or {}) do
    out[action] = {}
    for i, b in ipairs(list) do
      out[action][i] = {
        type = b.type,
        code = b.code,
        button = b.button,
        axis = b.axis,
        dir = b.dir,
        deadzone = b.deadzone,
      }
    end
  end
  return out
end

function InputMap.new(defaultBindings, opts)
  opts = opts or {}
  return setmetatable({
    bindings = cloneBindings(defaultBindings or {
      MoveLeft  = { { type = "key", code = "a" }, { type = "key", code = "left" }, { type = "gamepadAxis", axis = "leftx", dir = -1, deadzone = 0.25 } },
      MoveRight = { { type = "key", code = "d" }, { type = "key", code = "right" }, { type = "gamepadAxis", axis = "leftx", dir = 1, deadzone = 0.25 } },
      MoveUp    = { { type = "key", code = "w" }, { type = "key", code = "up" }, { type = "gamepadAxis", axis = "lefty", dir = -1, deadzone = 0.25 } },
      MoveDown  = { { type = "key", code = "s" }, { type = "key", code = "down" }, { type = "gamepadAxis", axis = "lefty", dir = 1, deadzone = 0.25 } },
      Attack    = { { type = "key", code = "1" }, { type = "mouse", button = 1 }, { type = "gamepad", button = "x" } },
      Interact  = { { type = "key", code = "f" }, { type = "gamepad", button = "a" } },
      Dash      = { { type = "key", code = "lshift" }, { type = "key", code = "4" }, { type = "gamepad", button = "b" } },
    }),
    deadzone = opts.deadzone or 0.25,
    curr = {},
    prev = {},
    mock = nil, -- { keys={}, mouse={}, gamepadButtons={}, gamepadAxes={} }
  }, InputMap)
end

function InputMap:setMockState(state)
  self.mock = state
end

function InputMap:bind(action, binding)
  local list = self.bindings[action]
  if not list then
    list = {}
    self.bindings[action] = list
  end
  list[#list + 1] = binding
end

function InputMap:rebind(action, newList)
  self.bindings[action] = cloneBindings({ [action] = newList })[action] or {}
end

function InputMap:unbind(action)
  self.bindings[action] = {}
end

local function readGamepadButton(self, btn)
  if self.mock and self.mock.gamepadButtons then
    return self.mock.gamepadButtons[btn] == true
  end
  local loveRef = evol and evol.getBackend and evol.getBackend()
  if loveRef and loveRef.joystick and loveRef.joystick.getJoysticks then
    for _, js in ipairs(loveRef.joystick.getJoysticks()) do
      if js:isGamepad() and js:isGamepadDown(btn) then return true end
    end
  end
  return false
end

local function readGamepadAxis(self, axis)
  if self.mock and self.mock.gamepadAxes then
    return self.mock.gamepadAxes[axis] or 0
  end
  local loveRef = evol and evol.getBackend and evol.getBackend()
  if loveRef and loveRef.joystick and loveRef.joystick.getJoysticks then
    for _, js in ipairs(loveRef.joystick.getJoysticks()) do
      if js:isGamepad() then
        local v = js:getGamepadAxis(axis)
        if math.abs(v) > 0.01 then return v end
      end
    end
  end
  return 0
end

function InputMap:_evalBindingStrength(b)
  if b.type == "key" then
    if self.mock and self.mock.keys then
      return self.mock.keys[b.code] and 1 or 0
    end
    return (evol and evol.keyboard and evol.keyboard.isDown(b.code)) and 1 or 0
  elseif b.type == "mouse" then
    if self.mock and self.mock.mouse then
      return self.mock.mouse[b.button] and 1 or 0
    end
    return (evol and evol.mouse and evol.mouse.isDown(b.button)) and 1 or 0
  elseif b.type == "gamepad" then
    return readGamepadButton(self, b.button) and 1 or 0
  elseif b.type == "gamepadAxis" then
    local dz = b.deadzone or self.deadzone
    local raw = readGamepadAxis(self, b.axis)
    local signed = raw * (b.dir or 1)
    if signed <= dz then return 0 end
    return math.min(1, (signed - dz) / math.max(0.01, 1 - dz))
  end
  return 0
end

function InputMap:getActionValue(action)
  local list = self.bindings[action]
  if not list then return 0 end
  local best = 0
  for _, b in ipairs(list) do
    local v = self:_evalBindingStrength(b)
    if v > best then best = v end
  end
  return best
end

-- Llamar una vez por frame al inicio de update(dt)
function InputMap:update()
  self.prev = self.curr
  self.curr = {}
  for action in pairs(self.bindings) do
    self.curr[action] = (self:getActionValue(action) > 0)
  end
end

function InputMap:isActionDown(action)
  return self.curr[action] == true
end

function InputMap:isActionPressed(action)
  return (self.curr[action] == true) and not (self.prev[action] == true)
end

function InputMap:isActionReleased(action)
  return not (self.curr[action] == true) and (self.prev[action] == true)
end

function InputMap:getAxis(negAction, posAction)
  return self:getActionValue(posAction) - self:getActionValue(negAction)
end

function InputMap:getMoveVector(left, right, up, down)
  local mx = self:getAxis(left or "MoveLeft", right or "MoveRight")
  local my = self:getAxis(up or "MoveUp", down or "MoveDown")
  local len = math.sqrt(mx * mx + my * my)
  if len > 1 then mx, my = mx / len, my / len end
  return mx, my
end

function InputMap:serialize()
  return cloneBindings(self.bindings)
end

function InputMap:deserialize(data)
  if type(data) == "table" then
    self.bindings = cloneBindings(data)
  end
end

return InputMap
