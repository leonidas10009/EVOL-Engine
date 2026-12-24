-- EVOL Engine — InputMap (Acciones abstractas, Gamepad/Mando, Precisión ApolloInput Nova y Remapeo persistente) [P0.5]
-- Desacopla el gameplay de teclas concretas:
--   * Acciones con múltiples bindings simultáneos (teclado, ratón, botones, ejes y gatillos de mando SDL)
--   * Estados exactos por frame: isActionDown, isActionPressed, isActionReleased
--   * Precisión anti-drift (inspirado en ApolloInput Nova): deadzone radial en sticks, center-snap (0,0),
--     reescalado suave del recorrido, deadzone independiente de gatillos y neutralización tras pausa
--   * Catálogo de 11 perfiles de mando (Xbox, DualShock/DualSense, Switch Pro, Steam Deck) + prompts HUD dinámicos
--   * Vibración háptica (`rumble` / `stopRumble`) y serialización (`serialize` / `deserialize`) compatible con SaveSystem

local evol = require("src.engine.evol")

local InputMap = {}
InputMap.__index = InputMap

-- === Catálogo de perfiles de mando (compatible con ApolloInput Nova) ===
InputMap.PROFILES = {
  xbox_360         = { id = "xbox_360",         family = "xbox",        aliases = { "x360", "xbox360", "xbox 360" } },
  xbox_one         = { id = "xbox_one",         family = "xbox",        aliases = { "xone", "xboxone", "xbox one" } },
  xbox_series      = { id = "xbox_series",      family = "xbox",        aliases = { "xseries", "xboxseries", "xbox series" } },
  xbox_elite       = { id = "xbox_elite",       family = "xbox",        aliases = { "elite", "elite_2", "xboxelite", "xbox elite" } },
  dualshock4       = { id = "dualshock4",       family = "playstation", aliases = { "ds4", "ps4", "dualshock 4", "wireless controller" } },
  dualsense        = { id = "dualsense",        family = "playstation", aliases = { "ds5", "ps5", "dualsense" } },
  dualsense_edge   = { id = "dualsense_edge",   family = "playstation", aliases = { "ds5_edge", "ps5_edge", "dualsense edge" } },
  switch_pro       = { id = "switch_pro",       family = "nintendo",    aliases = { "switch", "pro_controller", "nintendo switch", "joy-con" } },
  steam_controller = { id = "steam_controller", family = "xbox",        aliases = { "steam", "valve_steam_controller", "steam controller" } },
  steam_deck       = { id = "steam_deck",       family = "xbox",        aliases = { "deck", "steamdeck", "steam deck" } },
  generic          = { id = "generic",          family = "generic",     aliases = { "hid", "generic" } },
}

local PROFILE_ORDER = {
  "dualsense_edge", "dualsense", "dualshock4",
  "xbox_elite", "xbox_series", "xbox_one", "xbox_360",
  "switch_pro", "steam_deck", "steam_controller", "generic",
}

local BUTTON_GLYPHS = {
  xbox = {
    a = "A", b = "B", x = "X", y = "Y",
    leftshoulder = "LB", rightshoulder = "RB",
    back = "View", start = "Menu",
    leftstick = "LS", rightstick = "RS",
    dpup = "D-Up", dpdown = "D-Down", dpleft = "D-Left", dpright = "D-Right",
  },
  playstation = {
    a = "✕", b = "○", x = "□", y = "△",
    leftshoulder = "L1", rightshoulder = "R1",
    back = "Create", start = "Options",
    leftstick = "L3", rightstick = "R3",
    dpup = "D-Up", dpdown = "D-Down", dpleft = "D-Left", dpright = "D-Right",
  },
  nintendo = {
    a = "B", b = "A", x = "Y", y = "X",
    leftshoulder = "L", rightshoulder = "R",
    back = "-", start = "+",
    leftstick = "LS", rightstick = "RS",
    dpup = "D-Up", dpdown = "D-Down", dpleft = "D-Left", dpright = "D-Right",
  },
}
BUTTON_GLYPHS.generic = BUTTON_GLYPHS.xbox

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- === Filtros Anti-Drift y Precisión (ApolloInput Nova) ===

--- Aplica deadzone radial a un stick 2D con center-snap exacto (0, 0) y reescalado suave del recorrido.
function InputMap.sanitizeStick(x, y, deadzone)
  x = tonumber(x) or 0
  y = tonumber(y) or 0
  local dz = clamp(tonumber(deadzone) or 0.15, 0, 0.95)
  local mag = math.sqrt(x * x + y * y)
  if mag <= dz or mag <= 1e-6 then
    return 0, 0
  end
  local scaled = math.min(1, (mag - dz) / math.max(0.001, 1 - dz))
  return (x / mag) * scaled, (y / mag) * scaled
end

--- Aplica deadzone independiente a un gatillo analógico (0..1).
function InputMap.sanitizeTrigger(raw, deadzone)
  raw = clamp(tonumber(raw) or 0, 0, 1)
  local dz = clamp(tonumber(deadzone) or 0.05, 0, 0.95)
  if raw <= dz then return 0 end
  return math.min(1, (raw - dz) / math.max(0.001, 1 - dz))
end

--- Detecta el perfil canónico de mando a partir de un nombre de dispositivo o alias.
function InputMap.detectProfile(nameOrAlias)
  if type(nameOrAlias) ~= "string" or nameOrAlias == "" then
    return "generic"
  end
  local s = nameOrAlias:lower():match("^%s*(.-)%s*$")
  if InputMap.PROFILES[s] then return s end
  for _, id in ipairs(PROFILE_ORDER) do
    local p = InputMap.PROFILES[id]
    if s:find(id, 1, true) then return id end
    for _, al in ipairs(p.aliases) do
      if s == al or s:find(al, 1, true) then
        return id
      end
    end
  end
  if s:find("xbox", 1, true) then return "xbox_one" end
  if s:find("playstation", 1, true) or s:find("sony", 1, true) then return "dualshock4" end
  if s:find("nintendo", 1, true) then return "switch_pro" end
  return "generic"
end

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
    triggerDeadzone = opts.triggerDeadzone or 0.05,
    profileOverride = opts.profile or nil,
    lastRumble = nil,
    _neutralized = false,
    curr = {},
    prev = {},
    mock = nil, -- { keys={}, mouse={}, gamepadButtons={}, gamepadAxes={}, profile="..." }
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

--- Lee un stick completo ("left" o "right") con deadzone radial anti-drift.
function InputMap:getStick(side, deadzone)
  local ax = (side == "right") and "rightx" or "leftx"
  local ay = (side == "right") and "righty" or "lefty"
  return InputMap.sanitizeStick(readGamepadAxis(self, ax), readGamepadAxis(self, ay), deadzone or self.deadzone)
end

--- Lee un gatillo analógico ("left" o "right") con deadzone independiente.
function InputMap:getTrigger(side, deadzone)
  local ax = (side == "right") and "triggerright" or "triggerleft"
  return InputMap.sanitizeTrigger(readGamepadAxis(self, ax), deadzone or self.triggerDeadzone)
end

--- Neutraliza el estado de entradas (útil al reanudar desde pausa para evitar falsos disparos o drift).
function InputMap:neutralize()
  self.curr = {}
  self.prev = {}
  self._neutralized = true
end

function InputMap:getActiveProfile()
  if self.profileOverride then
    return InputMap.detectProfile(self.profileOverride)
  end
  if self.mock and self.mock.profile then
    return InputMap.detectProfile(self.mock.profile)
  end
  local loveRef = evol and evol.getBackend and evol.getBackend()
  if loveRef and loveRef.joystick and loveRef.joystick.getJoysticks then
    for _, js in ipairs(loveRef.joystick.getJoysticks()) do
      if js:isGamepad() and js.getName then
        return InputMap.detectProfile(js:getName())
      end
    end
  end
  return "generic"
end

function InputMap:getButtonLabel(gamepadButton, profileId)
  local pid = profileId and InputMap.detectProfile(profileId) or self:getActiveProfile()
  local prof = InputMap.PROFILES[pid] or InputMap.PROFILES.generic
  local map = BUTTON_GLYPHS[prof.family] or BUTTON_GLYPHS.xbox
  return map[gamepadButton] or tostring(gamepadButton or ""):upper()
end

--- Devuelve la etiqueta lista para mostrar en el HUD/UI (ej. "[✕]", "[A]", "[F]").
function InputMap:getPrompt(action, preferGamepad)
  local list = self.bindings[action]
  if not list then return "" end
  if preferGamepad then
    for _, b in ipairs(list) do
      if b.type == "gamepad" then
        return "[" .. self:getButtonLabel(b.button) .. "]"
      elseif b.type == "gamepadTrigger" then
        local prof = InputMap.PROFILES[self:getActiveProfile()] or InputMap.PROFILES.generic
        if prof.family == "playstation" then
          return b.side == "right" and "[R2]" or "[L2]"
        elseif prof.family == "nintendo" then
          return b.side == "right" and "[ZR]" or "[ZL]"
        end
        return b.side == "right" and "[RT]" or "[LT]"
      end
    end
  end
  for _, b in ipairs(list) do
    if b.type == "key" then
      return "[" .. tostring(b.code or ""):upper() .. "]"
    elseif b.type == "mouse" then
      return "[M" .. tostring(b.button or 1) .. "]"
    end
  end
  return ""
end

--- Activa vibración háptica en los mandos conectados (y registra estado en lastRumble).
function InputMap:rumble(left, right, duration)
  local l = clamp(tonumber(left) or 0, 0, 1)
  local r = clamp(tonumber(right) or l, 0, 1)
  local dur = math.max(0, tonumber(duration) or 0.15)
  self.lastRumble = { left = l, right = r, duration = dur }
  local applied = false
  local loveRef = evol and evol.getBackend and evol.getBackend()
  if loveRef and loveRef.joystick and loveRef.joystick.getJoysticks then
    for _, js in ipairs(loveRef.joystick.getJoysticks()) do
      if js:isGamepad() and js.isVibrationSupported and js:isVibrationSupported() then
        pcall(js.setVibration, js, l, r, dur)
        applied = true
      end
    end
  end
  return applied or (self.mock ~= nil)
end

function InputMap:stopRumble()
  return self:rumble(0, 0, 0)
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
  elseif b.type == "gamepadTrigger" then
    return self:getTrigger(b.side or "right", b.deadzone)
  elseif b.type == "gamepadAxis" then
    local dz = b.deadzone or self.deadzone
    local ax = b.axis
    if ax == "leftx" or ax == "lefty" then
      local sx, sy = self:getStick("left", dz)
      local val = (ax == "leftx") and sx or sy
      local signed = val * (b.dir or 1)
      return signed > 0 and signed or 0
    elseif ax == "rightx" or ax == "righty" then
      local sx, sy = self:getStick("right", dz)
      local val = (ax == "rightx") and sx or sy
      local signed = val * (b.dir or 1)
      return signed > 0 and signed or 0
    end
    local raw = readGamepadAxis(self, ax)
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
  if self._neutralized then
    -- Evita falsos isActionPressed justo en el primer frame tras volver de pausa
    for action, down in pairs(self.curr) do
      if down then self.prev[action] = true end
    end
    self._neutralized = false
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
