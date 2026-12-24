-- EVOL Studio — Widgets interactivos (Evaluador aritmético, TextInput/NumberField, ContextMenu y Toast)
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local Widgets = {}

-- === 1. Evaluador seguro de expresiones aritméticas simples (estilo Inspector Unity) ===
-- Soporta: números decimales, signos unarios (+ / -), +, -, *, / y paréntesis. Ej: "128+32", "512/2", "(10+5)*2"
function Widgets.evalExpr(str)
  if type(str) == "number" then return str end
  if type(str) ~= "string" then return nil end
  local s = str:gsub(",", "."):gsub("%s+", "")
  if s == "" then return nil end
  -- Si es un número puro, atajo inmediato
  local direct = tonumber(s)
  if direct and direct == direct and math.abs(direct) < math.huge then
    return direct
  end
  -- Validar caracteres permitidos únicamente
  if s:find("[^%d%.%+%-%*/%(%)]") then return nil end

  local pos, len = 1, #s
  local parseExpr

  local function parseFactor()
    if pos > len then return nil end
    local ch = s:sub(pos, pos)
    if ch == "+" then
      pos = pos + 1
      return parseFactor()
    elseif ch == "-" then
      pos = pos + 1
      local v = parseFactor()
      return v and -v or nil
    elseif ch == "(" then
      pos = pos + 1
      local v = parseExpr()
      if not v or s:sub(pos, pos) ~= ")" then return nil end
      pos = pos + 1
      return v
    end
    local numStr = s:match("^%d*%.?%d+", pos)
    if not numStr then return nil end
    pos = pos + #numStr
    return tonumber(numStr)
  end

  local function parseTerm()
    local left = parseFactor()
    if not left then return nil end
    while pos <= len do
      local op = s:sub(pos, pos)
      if op ~= "*" and op ~= "/" then break end
      pos = pos + 1
      local right = parseFactor()
      if not right then return nil end
      if op == "*" then
        left = left * right
      else
        if right == 0 then return nil end
        left = left / right
      end
    end
    return left
  end

  parseExpr = function()
    local left = parseTerm()
    if not left then return nil end
    while pos <= len do
      local op = s:sub(pos, pos)
      if op ~= "+" and op ~= "-" then break end
      pos = pos + 1
      local right = parseTerm()
      if not right then return nil end
      left = (op == "+") and (left + right) or (left - right)
    end
    return left
  end

  local val = parseExpr()
  if not val or pos <= len or val ~= val or math.abs(val) >= math.huge then
    return nil
  end
  return val
end

-- === 2. Gestor de Campo de Texto / Numérico Activo (TextInput / NumberField) ===
local TextFocus = {}
TextFocus.__index = TextFocus

function TextFocus.new()
  return setmetatable({
    active = nil, -- { id, text, origText, numeric, onCommit, onCancel, nextId }
    blink = 0,
    order = {},
  }, TextFocus)
end

function TextFocus:beginFrame()
  self.order = {}
end

function TextFocus:registerField(id, opts)
  self.order[#self.order + 1] = { id = id, opts = opts }
end

function TextFocus:isActive(id)
  if not self.active then return false end
  if id == nil then return true end
  return self.active.id == id
end

function TextFocus:open(id, initialText, opts)
  opts = opts or {}
  self.active = {
    id = id,
    text = tostring(initialText or ""),
    origText = tostring(initialText or ""),
    numeric = opts.numeric == true,
    onCommit = opts.onCommit,
    onCancel = opts.onCancel,
  }
  self.blink = 0
end

function TextFocus:commit(advanceTab)
  local a = self.active
  if not a then return false end
  self.active = nil
  local ok = true
  if a.numeric then
    local val = Widgets.evalExpr(a.text)
    if val ~= nil then
      if a.onCommit then a.onCommit(val, a.text) end
    else
      ok = false
      if a.onCancel then a.onCancel() end
    end
  else
    if a.onCommit then a.onCommit(a.text) end
  end
  if advanceTab and #self.order > 1 then
    for i, item in ipairs(self.order) do
      if item.id == a.id then
        local nxt = self.order[(i % #self.order) + 1]
        if nxt and nxt.opts and nxt.opts.openNow then
          nxt.opts.openNow()
        end
        break
      end
    end
  end
  return ok
end

function TextFocus:cancel()
  local a = self.active
  if not a then return false end
  self.active = nil
  if a.onCancel then a.onCancel() end
  return true
end

function TextFocus:update(dt)
  if self.active then
    self.blink = (self.blink + (dt or 0)) % 1.0
  end
end

function TextFocus:textinput(ch)
  if not self.active then return false end
  if type(ch) ~= "string" or ch == "" then return false end
  if self.active.numeric then
    if ch:find("[^%d%.%,%+%-%*/%(%) ]") then return true end
  end
  self.active.text = self.active.text .. ch
  self.blink = 0
  return true
end

function TextFocus:keypressed(key)
  if not self.active then return false end
  if key == "return" or key == "kpenter" then
    self:commit(false)
    return true
  elseif key == "tab" then
    self:commit(true)
    return true
  elseif key == "escape" then
    self:cancel()
    return true
  elseif key == "backspace" then
    local t = self.active.text
    if #t > 0 then
      -- Borrar último código UTF-8 seguro
      local b = #t
      while b > 1 and t:byte(b) >= 128 and t:byte(b) < 192 do
        b = b - 1
      end
      self.active.text = t:sub(1, b - 1)
    end
    self.blink = 0
    return true
  end
  return true -- Captura el resto de teclas mientras se edita texto para no disparar atajos W/E/R/F/Supr
end

Widgets.TextFocus = TextFocus

-- === 3. Menú Contextual Flotante (Clic Derecho) ===
local ContextMenu = {}
ContextMenu.__index = ContextMenu

function ContextMenu.new()
  return setmetatable({
    open = false,
    x = 0,
    y = 0,
    w = 210,
    items = {},
    hoverIdx = nil,
  }, ContextMenu)
end

function ContextMenu:show(x, y, items, screenW, screenH)
  if not items or #items == 0 then
    self:close()
    return
  end
  local w = 216
  local h = 8
  for _, it in ipairs(items) do
    h = h + (it.separator and 7 or 22)
  end
  screenW = screenW or 1280
  screenH = screenH or 720
  self.x = math.max(4, math.min(x, screenW - w - 4))
  self.y = math.max(4, math.min(y, screenH - h - 4))
  self.w = w
  self.h = h
  self.items = items
  self.hoverIdx = nil
  self.open = true
end

function ContextMenu:close()
  self.open = false
  self.items = {}
  self.hoverIdx = nil
end

function ContextMenu:contains(x, y)
  return self.open and x >= self.x and x <= self.x + self.w and y >= self.y and y <= self.y + self.h
end

function ContextMenu:mousemoved(x, y)
  if not self.open then return false end
  self.hoverIdx = nil
  if not self:contains(x, y) then return false end
  local cy = self.y + 4
  for i, it in ipairs(self.items) do
    local ih = it.separator and 7 or 22
    if not it.separator and not it.disabled and y >= cy and y <= cy + ih then
      self.hoverIdx = i
      break
    end
    cy = cy + ih
  end
  return true
end

function ContextMenu:mousepressed(x, y, button)
  if not self.open then return false end
  if not self:contains(x, y) then
    self:close()
    return true
  end
  if button == 1 then
    local cy = self.y + 4
    for _, it in ipairs(self.items) do
      local ih = it.separator and 7 or 22
      if not it.separator and not it.disabled and y >= cy and y <= cy + ih then
        local fn = it.onClick
        self:close()
        if fn then fn() end
        return true
      end
      cy = cy + ih
    end
  end
  return true
end

function ContextMenu:draw(g, fontSmall)
  if not self.open then return end
  -- Sombra y panel
  g.setColor(0, 0, 0, 0.45)
  g.rectangle("fill", self.x + 3, self.y + 3, self.w, self.h, 5, 5)
  g.setColor(0.10, 0.11, 0.145, 0.98)
  g.rectangle("fill", self.x, self.y, self.w, self.h, 5, 5)
  g.setColor(C.blue)
  g.setLineWidth(1)
  g.rectangle("line", self.x, self.y, self.w, self.h, 5, 5)

  if fontSmall then g.setFont(fontSmall) end
  local cy = self.y + 4
  for i, it in ipairs(self.items) do
    if it.separator then
      g.setColor(C.border)
      g.line(self.x + 8, cy + 3, self.x + self.w - 8, cy + 3)
      cy = cy + 7
    else
      if self.hoverIdx == i and not it.disabled then
        g.setColor(C.rowSel)
        g.rectangle("fill", self.x + 4, cy + 1, self.w - 8, 20, 3, 3)
      end
      if it.disabled then
        g.setColor(C.muted[1], C.muted[2], C.muted[3], 0.55)
      elseif it.danger then
        g.setColor(C.red)
      else
        g.setColor(self.hoverIdx == i and { 1, 1, 1, 1 } or C.text)
      end
      g.print(it.label or "", self.x + 12, cy + 4)
      if it.shortcut then
        g.setColor(C.muted)
        g.printf(it.shortcut, self.x + 12, cy + 4, self.w - 24, "right")
      end
      cy = cy + 22
    end
  end
end

Widgets.ContextMenu = ContextMenu

-- === 4. Notificaciones Toast ===
local Toast = {}
Toast.__index = Toast

function Toast.new()
  return setmetatable({
    msg = nil,
    timer = 0,
    duration = 2.0,
    color = C.blue,
  }, Toast)
end

function Toast:show(msg, color, duration)
  self.msg = tostring(msg or "")
  self.color = color or C.blue
  self.duration = duration or 2.0
  self.timer = self.duration
end

function Toast:update(dt)
  if self.timer > 0 then
    self.timer = math.max(0, self.timer - (dt or 0))
    if self.timer == 0 then self.msg = nil end
  end
end

function Toast:draw(g, fontSmall, xRight, yBottom)
  if not self.msg or self.timer <= 0 then return end
  local alpha = math.min(1, self.timer * 2.5)
  if fontSmall then g.setFont(fontSmall) end
  local tw = (fontSmall and fontSmall:getWidth(self.msg) or (#self.msg * 7)) + 24
  local th = 24
  local tx = xRight - tw - 12
  local ty = yBottom - th - 10
  g.setColor(0.08, 0.09, 0.12, 0.94 * alpha)
  g.rectangle("fill", tx, ty, tw, th, 4, 4)
  g.setColor(self.color[1], self.color[2], self.color[3], alpha)
  g.rectangle("fill", tx, ty, 4, th, 2, 2)
  g.rectangle("line", tx, ty, tw, th, 4, 4)
  g.setColor(C.text[1], C.text[2], C.text[3], alpha)
  g.print(self.msg, tx + 12, ty + 5)
end

Widgets.Toast = Toast

-- === 5. Slider Numérico Relleno (estilo Blender 4 / Unreal Engine 5) ===
local SliderState = {}
SliderState.__index = SliderState

function SliderState.new()
  return setmetatable({
    dragging = nil, -- { id, x, w, min, max, origVal, lastVal, label, onChange, onCommit }
  }, SliderState)
end

function SliderState:begin(opts, mx)
  self.dragging = {
    id = opts.id,
    x = opts.x,
    w = math.max(1, opts.w),
    min = opts.min or 0,
    max = opts.max or 1,
    origVal = opts.value or opts.min or 0,
    lastVal = opts.value or opts.min or 0,
    label = opts.label or "Propiedad",
    onChange = opts.onChange,
    onCommit = opts.onCommit,
  }
  self:mousemoved(mx)
end

function SliderState:mousemoved(mx)
  local d = self.dragging
  if not d then return false end
  local t = (mx - d.x) / d.w
  if t < 0 then t = 0 elseif t > 1 then t = 1 end
  local val = d.min + (d.max - d.min) * t
  d.lastVal = val
  if d.onChange then d.onChange(val) end
  return true
end

function SliderState:mousereleased()
  local d = self.dragging
  if not d then return nil end
  self.dragging = nil
  if math.abs(d.lastVal - d.origVal) > 1e-4 and d.onCommit then
    return d.onCommit(d.origVal, d.lastVal)
  end
  return nil
end

function SliderState:draw(studio, g, opts)
  local x, y, w, h = opts.x, opts.y, opts.w, opts.h or 19
  local minV, maxV = opts.min or 0, opts.max or 1
  local val = opts.value or minV
  local t = (val - minV) / math.max(1e-6, maxV - minV)
  if t < 0 then t = 0 elseif t > 1 then t = 1 end
  local col = opts.color or C.blue
  local isDrag = self.dragging and self.dragging.id == opts.id
  local isHov = (studio.hoverId == opts.id)

  studio:_addBtn(opts.id, x, y, w, h, function()
    self:begin(opts, studio.mouseX or x)
  end)

  g.setColor(C.inputBg)
  g.rectangle("fill", x, y, w, h, 4, 4)
  if t > 0.005 then
    g.setColor(col[1], col[2], col[3], isDrag and 0.55 or (isHov and 0.42 or 0.30))
    g.rectangle("fill", x + 1, y + 1, math.max(3, (w - 2) * t), h - 2, 3, 3)
  end
  g.setColor(isDrag and col or (isHov and C.border or { 0.16, 0.18, 0.22, 0.9 }))
  g.setLineWidth(1)
  g.rectangle("line", x, y, w, h, 4, 4)

  g.setFont(studio.fontSmall)
  g.setColor(C.text)
  local txt = opts.fmt and string.format(opts.fmt, val) or string.format("%.2f", val)
  g.printf(txt, x + 4, y + 3, w - 8, "center")
  g.setFont(studio.fontBody)
end

Widgets.SliderState = SliderState

-- === 6. Mini-Iconos Vectoriales Limpios para Hierarchy (Ojo, Candado y Tipos) ===

function Widgets.drawEyeIcon(g, cx, cy, hidden, col)
  g.setColor(col)
  g.setLineWidth(1.2)
  g.ellipse("line", cx, cy, 5.2, 3.0)
  if not hidden then
    g.circle("fill", cx, cy, 1.7)
  else
    g.line(cx - 4.5, cy + 3.5, cx + 4.5, cy - 3.5)
  end
end

function Widgets.drawLockIcon(g, cx, cy, locked, col)
  g.setColor(col)
  g.setLineWidth(1.2)
  g.rectangle(locked and "fill" or "line", cx - 3.5, cy - 0.5, 7, 5, 1, 1)
  if locked then
    g.arc("line", "open", cx, cy - 1, 2.5, math.pi, 0)
  else
    g.arc("line", "open", cx + 1.5, cy - 1.5, 2.5, math.pi, -0.3)
  end
end

function Widgets.drawHierarchyKindIcon(g, cx, cy, kind, col)
  g.setColor(col)
  g.setLineWidth(1.2)
  if kind == "camera" then
    g.rectangle("fill", cx - 4.5, cy - 2.5, 6.5, 5, 1, 1)
    g.polygon("fill", cx + 2, cy, cx + 5.5, cy - 2.5, cx + 5.5, cy + 2.5)
  elseif kind == "light" then
    g.circle("fill", cx, cy, 2.6)
    for a = 0, 3 do
      local ang = a * math.pi * 0.5
      g.line(cx + math.cos(ang) * 3.8, cy + math.sin(ang) * 3.8, cx + math.cos(ang) * 5.2, cy + math.sin(ang) * 5.2)
    end
  elseif kind == "player" then
    g.circle("fill", cx, cy - 2.5, 2.1)
    g.arc("fill", "closed", cx, cy + 4, 3.8, math.pi, 0)
  elseif kind == "enemy" then
    g.polygon("fill", cx, cy - 4.5, cx + 4.5, cy, cx, cy + 4.5, cx - 4.5, cy)
  elseif kind == "prop" then
    g.rectangle("line", cx - 3.8, cy - 3.8, 7.6, 7.6, 1.5, 1.5)
    g.line(cx - 3.8, cy, cx + 3.8, cy)
  else
    g.circle("fill", cx, cy, 3.0)
  end
end

return Widgets
