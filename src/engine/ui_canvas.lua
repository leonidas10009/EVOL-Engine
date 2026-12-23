-- EVOL Engine — evol.Canvas (Sistema de UI, Menús, Anchors, EventSystem y Widgets estilo UGUI)
-- Fases 1 y 2 completas:
--   * Canvas + CanvasScaler (ScreenSpaceOverlay / WorldSpace, ScaleWithScreenSize + matchWidthOrHeight)
--   * RectTransform con Anchors (presets + min/max) y Pivot
--   * LayoutGroups automáticos (Vertical, Horizontal, Grid) con padding y spacing
--   * EventSystem + GraphicRaycaster (isPointerOverUI, foco, navegación Ratón + Teclado + Mando)
--   * Widgets interactivos: Panel, Label, ProgressBar, Button, Toggle, Slider, Dropdown, InputField, ScrollView
--   * Plantilla lista: Canvas.createMainMenu(opts) para Menú Principal / Pausa

local evol = require("src.engine.evol")

local Canvas = {}
Canvas.__index = Canvas

local THEME = {
  panelBg   = { 0.11, 0.12, 0.15, 0.94 },
  panelHead = { 0.16, 0.18, 0.22, 1.00 },
  border    = { 0.28, 0.31, 0.38, 1.00 },
  normal    = { 0.18, 0.20, 0.25, 1.00 },
  hover     = { 0.24, 0.27, 0.34, 1.00 },
  pressed   = { 0.14, 0.26, 0.44, 1.00 },
  focused   = { 0.95, 0.48, 0.19, 1.00 },
  accent    = { 0.95, 0.48, 0.19, 1.00 },
  green     = { 0.24, 0.80, 0.46, 1.00 },
  blue      = { 0.32, 0.68, 1.00, 1.00 },
  inputBg   = { 0.08, 0.09, 0.11, 1.00 },
  text      = { 0.92, 0.94, 0.97, 1.00 },
  muted     = { 0.58, 0.62, 0.70, 1.00 },
}

local ANCHOR_PRESETS = {
  TopLeft      = { 0,   0,   0,   0,   0,   0   },
  TopCenter    = { 0.5, 0,   0.5, 0,   0.5, 0   },
  TopRight     = { 1,   0,   1,   0,   1,   0   },
  MiddleLeft   = { 0,   0.5, 0,   0.5, 0,   0.5 },
  Center       = { 0.5, 0.5, 0.5, 0.5, 0.5, 0.5 },
  MiddleRight  = { 1,   0.5, 1,   0.5, 1,   0.5 },
  BottomLeft   = { 0,   1,   0,   1,   0,   1   },
  BottomCenter = { 0.5, 1,   0.5, 1,   0.5, 1   },
  BottomRight  = { 1,   1,   1,   1,   1,   1   },
  Stretch      = { 0,   0,   1,   1,   0.5, 0.5 },
}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function pointInRect(px, py, r)
  return r and px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h
end

local Node = {}
Node.__index = Node

local function createNode(canvas, kind, opts)
  opts = opts or {}
  local preset = ANCHOR_PRESETS[opts.anchor or "TopLeft"] or ANCHOR_PRESETS.TopLeft
  local size = opts.size or { opts.w or 160, opts.h or 32 }
  local node = setmetatable({
    canvas = canvas,
    kind = kind,
    id = opts.id or (kind .. "_" .. tostring(canvas:_nextId())),
    visible = opts.visible ~= false,
    interactable = opts.interactable ~= false,
    selectable = (kind == "button" or kind == "toggle" or kind == "slider" or kind == "dropdown" or kind == "input"),
    -- RectTransform
    anchorMinX = opts.anchorMinX or preset[1],
    anchorMinY = opts.anchorMinY or preset[2],
    anchorMaxX = opts.anchorMaxX or preset[3],
    anchorMaxY = opts.anchorMaxY or preset[4],
    pivotX = opts.pivotX or preset[5],
    pivotY = opts.pivotY or preset[6],
    x = opts.x or 0,
    y = opts.y or 0,
    w = opts.w or size[1],
    h = opts.h or size[2],
    -- LayoutGroup
    layout = opts.layout, -- "Vertical" | "Horizontal" | "Grid" | nil
    padding = opts.padding or 12,
    spacing = opts.spacing or 8,
    cols = opts.cols or 2,
    -- Propiedades por tipo
    text = opts.text or opts.label or "",
    label = opts.label or "",
    placeholder = opts.placeholder or "Escribe aquí...",
    align = opts.align or "left",
    fontSize = opts.fontSize or 13,
    color = opts.color,
    bgColor = opts.bgColor,
    value = opts.value,
    min = opts.min or 0,
    max = opts.max or 1,
    step = opts.step or 0,
    options = opts.options or {},
    selectedIndex = opts.index or opts.selectedIndex or 1,
    dropdownOpen = false,
    scrollY = 0,
    contentHeight = 0,
    maxChars = opts.maxChars or 64,
    group = opts.group,
    -- Callbacks
    onClick = opts.onClick,
    onChanged = opts.onChanged,
    -- Jerarquía y rectángulo calculado
    parent = nil,
    children = {},
    rect = { x = 0, y = 0, w = 0, h = 0 },
  }, Node)
  if kind == "toggle" and node.value == nil then node.value = false end
  if kind == "slider" and node.value == nil then node.value = node.min end
  if kind == "progressbar" and node.value == nil then node.value = 0.5 end
  if kind == "input" and node.value == nil then node.value = opts.text or "" end
  return node
end

function Node:add(kind, opts)
  local child = createNode(self.canvas, kind, opts)
  child.parent = self
  self.children[#self.children + 1] = child
  self.canvas._dirty = true
  return child
end

function Node:addPanel(opts)       return self:add("panel", opts) end
function Node:addLabel(opts)       return self:add("label", opts) end
function Node:addButton(opts)      return self:add("button", opts) end
function Node:addToggle(opts)      return self:add("toggle", opts) end
function Node:addSlider(opts)      return self:add("slider", opts) end
function Node:addDropdown(opts)    return self:add("dropdown", opts) end
function Node:addInputField(opts)  return self:add("input", opts) end
function Node:addScrollView(opts)  return self:add("scrollview", opts) end
function Node:addProgressBar(opts) return self:add("progressbar", opts) end

function Node:setValue(v)
  if self.kind == "slider" then
    v = clamp(tonumber(v) or self.min, self.min, self.max)
    if self.step and self.step > 0 then
      v = self.min + math.floor((v - self.min) / self.step + 0.5) * self.step
      v = clamp(v, self.min, self.max)
    end
  elseif self.kind == "toggle" then
    v = v == true
    if v and self.group and self.parent then
      for _, sib in ipairs(self.parent.children) do
        if sib ~= self and sib.kind == "toggle" and sib.group == self.group then
          sib.value = false
        end
      end
    end
  elseif self.kind == "progressbar" then
    v = clamp(tonumber(v) or 0, 0, 1)
  end
  if self.value ~= v then
    self.value = v
    if self.onChanged then self.onChanged(v, self) end
  end
  return self.value
end

-- === Canvas ===

function Canvas.new(opts)
  opts = opts or {}
  local ref = opts.referenceResolution or { 1280, 720 }
  local self = setmetatable({
    renderMode = opts.renderMode or "ScreenSpaceOverlay", -- "ScreenSpaceOverlay" | "WorldSpace"
    refW = ref[1] or 1280,
    refH = ref[2] or 720,
    matchWidthOrHeight = opts.matchWidthOrHeight or 0.5,
    scale = 1,
    virtualW = ref[1] or 1280,
    virtualH = ref[2] or 720,
    visible = opts.visible ~= false,
    _seq = 0,
    _dirty = true,
    hoverNode = nil,
    focusNode = nil,
    pressedNode = nil,
    dragSlider = nil,
    openDropdown = nil,
    fonts = {},
  }, Canvas)
  self.root = createNode(self, "root", { anchor = "Stretch", w = self.refW, h = self.refH })
  return self
end

function Canvas:_nextId()
  self._seq = self._seq + 1
  return self._seq
end

function Canvas:_getFont(size)
  size = size or 13
  if not self.fonts[size] and evol and evol.graphics then
    self.fonts[size] = evol.graphics.newFont(size)
  end
  return self.fonts[size]
end

function Canvas:addPanel(opts)       return self.root:addPanel(opts) end
function Canvas:addLabel(opts)       return self.root:addLabel(opts) end
function Canvas:addButton(opts)      return self.root:addButton(opts) end
function Canvas:addToggle(opts)      return self.root:addToggle(opts) end
function Canvas:addSlider(opts)      return self.root:addSlider(opts) end
function Canvas:addDropdown(opts)    return self.root:addDropdown(opts) end
function Canvas:addInputField(opts)  return self.root:addInputField(opts) end
function Canvas:addScrollView(opts)  return self.root:addScrollView(opts) end
function Canvas:addProgressBar(opts) return self.root:addProgressBar(opts) end

function Canvas:updateScaler(screenW, screenH)
  if not screenW or not screenH then
    if evol and evol.graphics then
      screenW, screenH = evol.graphics.getDimensions()
    else
      screenW, screenH = self.refW, self.refH
    end
  end
  local sw = screenW / math.max(1, self.refW)
  local sh = screenH / math.max(1, self.refH)
  local m = clamp(self.matchWidthOrHeight, 0, 1)
  self.scale = (sw ^ (1 - m)) * (sh ^ m)
  if self.scale <= 0 then self.scale = 1 end
  self.virtualW = screenW / self.scale
  self.virtualH = screenH / self.scale
end

function Canvas:screenToVirtual(sx, sy)
  return sx / self.scale, sy / self.scale
end

local layoutChildren

local function layoutNode(node, parentRect)
  if not node.visible then return end
  local r = node.rect
  if node.kind == "root" then
    r.x, r.y, r.w, r.h = parentRect.x, parentRect.y, parentRect.w, parentRect.h
  else
    local ax0 = parentRect.x + parentRect.w * node.anchorMinX
    local ay0 = parentRect.y + parentRect.h * node.anchorMinY
    local ax1 = parentRect.x + parentRect.w * node.anchorMaxX
    local ay1 = parentRect.y + parentRect.h * node.anchorMaxY
    local stretchX = math.abs(node.anchorMaxX - node.anchorMinX) > 0.001
    local stretchY = math.abs(node.anchorMaxY - node.anchorMinY) > 0.001
    r.w = stretchX and math.max(0, (ax1 - ax0) - node.x * 2) or node.w
    r.h = stretchY and math.max(0, (ay1 - ay0) - node.y * 2) or node.h
    r.x = stretchX and (ax0 + node.x) or (ax0 + node.x - r.w * node.pivotX)
    r.y = stretchY and (ay0 + node.y) or (ay0 + node.y - r.h * node.pivotY)
  end
  layoutChildren(node)
end

layoutChildren = function(node)
  if #node.children == 0 then return end
  local r = node.rect
  local pad = node.padding or 0
  local gap = node.spacing or 0
  local innerX, innerY = r.x + pad, r.y + pad
  local innerW, innerH = math.max(0, r.w - pad * 2), math.max(0, r.h - pad * 2)

  if node.kind == "scrollview" then
    local cy = innerY - (node.scrollY or 0)
    local totalH = 0
    for _, ch in ipairs(node.children) do
      if ch.visible then
        ch.rect.x = innerX
        ch.rect.y = cy
        ch.rect.w = innerW - 10
        ch.rect.h = ch.h
        cy = cy + ch.h + gap
        totalH = totalH + ch.h + gap
        layoutChildren(ch)
      end
    end
    node.contentHeight = math.max(0, totalH - gap + pad * 2)
    return
  end

  if node.layout == "Vertical" then
    local cy = innerY
    for _, ch in ipairs(node.children) do
      if ch.visible then
        ch.rect.x = innerX
        ch.rect.y = cy
        ch.rect.w = innerW
        ch.rect.h = ch.h
        cy = cy + ch.h + gap
        layoutChildren(ch)
      end
    end
  elseif node.layout == "Horizontal" then
    local visibleCount = 0
    for _, ch in ipairs(node.children) do if ch.visible then visibleCount = visibleCount + 1 end end
    local cx = innerX
    local cellW = visibleCount > 0 and ((innerW - gap * (visibleCount - 1)) / visibleCount) or innerW
    for _, ch in ipairs(node.children) do
      if ch.visible then
        local w = ch.w > 0 and math.min(ch.w, innerW) or cellW
        ch.rect.x = cx
        ch.rect.y = innerY
        ch.rect.w = w
        ch.rect.h = math.min(ch.h, innerH)
        cx = cx + w + gap
        layoutChildren(ch)
      end
    end
  elseif node.layout == "Grid" then
    local cols = math.max(1, node.cols or 2)
    local cellW = (innerW - gap * (cols - 1)) / cols
    local idx = 0
    for _, ch in ipairs(node.children) do
      if ch.visible then
        local c = idx % cols
        local row = math.floor(idx / cols)
        ch.rect.x = innerX + c * (cellW + gap)
        ch.rect.y = innerY + row * (ch.h + gap)
        ch.rect.w = cellW
        ch.rect.h = ch.h
        idx = idx + 1
        layoutChildren(ch)
      end
    end
  else
    for _, ch in ipairs(node.children) do
      layoutNode(ch, r)
    end
  end
end

function Canvas:layout(screenW, screenH)
  self:updateScaler(screenW, screenH)
  layoutNode(self.root, { x = 0, y = 0, w = self.virtualW, h = self.virtualH })
  self._dirty = false
end

function Canvas:_collectSelectables(node, out)
  if not node.visible then return end
  if node.selectable and node.interactable then out[#out + 1] = node end
  for _, ch in ipairs(node.children) do
    self:_collectSelectables(ch, out)
  end
end

function Canvas:getSelectables()
  local list = {}
  self:_collectSelectables(self.root, list)
  return list
end

function Canvas:_hitTest(node, vx, vy)
  if not node.visible then return nil end
  if node.kind == "scrollview" and not pointInRect(vx, vy, node.rect) then return nil end
  for i = #node.children, 1, -1 do
    local hit = self:_hitTest(node.children[i], vx, vy)
    if hit then return hit end
  end
  if node.kind ~= "root" and pointInRect(vx, vy, node.rect) then
    return node
  end
  return nil
end

function Canvas:isPointerOverUI(sx, sy)
  if not self.visible then return false end
  if self._dirty then self:layout() end
  local vx, vy = self:screenToVirtual(sx, sy)
  if self.openDropdown then return true end
  return self:_hitTest(self.root, vx, vy) ~= nil
end

-- === Entrada / EventSystem (Ratón + Teclado + Mando) ===

function Canvas:mousemoved(sx, sy)
  if not self.visible then return false end
  if self._dirty then self:layout() end
  local vx, vy = self:screenToVirtual(sx, sy)
  if self.dragSlider then
    local sl = self.dragSlider
    local t = clamp((vx - sl.rect.x) / math.max(1, sl.rect.w), 0, 1)
    sl:setValue(sl.min + t * (sl.max - sl.min))
    return true
  end
  self.hoverNode = self:_hitTest(self.root, vx, vy)
  return self.hoverNode ~= nil
end

function Canvas:mousepressed(sx, sy, button)
  if not self.visible or button ~= 1 then return false end
  if self._dirty then self:layout() end
  local vx, vy = self:screenToVirtual(sx, sy)

  -- Dropdown desplegado tiene prioridad sobre el resto
  if self.openDropdown then
    local dd = self.openDropdown
    local r = dd.rect
    for i, opt in ipairs(dd.options) do
      local itemR = { x = r.x, y = r.y + r.h + (i - 1) * 26, w = r.w, h = 26 }
      if pointInRect(vx, vy, itemR) then
        dd.selectedIndex = i
        dd.dropdownOpen = false
        self.openDropdown = nil
        if dd.onChanged then dd.onChanged(i, opt, dd) end
        return true
      end
    end
    dd.dropdownOpen = false
    self.openDropdown = nil
    return true
  end

  local hit = self:_hitTest(self.root, vx, vy)
  if not hit then
    self.focusNode = nil
    return false
  end

  if hit.selectable and hit.interactable then
    self.focusNode = hit
    self.pressedNode = hit
    if hit.kind == "button" then
      if hit.onClick then hit.onClick(hit) end
    elseif hit.kind == "toggle" then
      hit:setValue(not hit.value)
    elseif hit.kind == "slider" then
      local t = clamp((vx - hit.rect.x) / math.max(1, hit.rect.w), 0, 1)
      hit:setValue(hit.min + t * (hit.max - hit.min))
      self.dragSlider = hit
    elseif hit.kind == "dropdown" then
      hit.dropdownOpen = not hit.dropdownOpen
      self.openDropdown = hit.dropdownOpen and hit or nil
    end
    return true
  end
  return true
end

function Canvas:mousereleased()
  self.pressedNode = nil
  self.dragSlider = nil
  return false
end

function Canvas:wheelmoved(dx, dy, sx, sy)
  if not self.visible or dy == 0 then return false end
  if self._dirty then self:layout() end
  local mx, my = sx, sy
  if not mx and evol and evol.mouse then mx, my = evol.mouse.getPosition() end
  local vx, vy = self:screenToVirtual(mx or 0, my or 0)
  local hit = self:_hitTest(self.root, vx, vy)
  local cur = hit
  while cur do
    if cur.kind == "scrollview" then
      local maxScroll = math.max(0, (cur.contentHeight or 0) - cur.rect.h)
      cur.scrollY = clamp((cur.scrollY or 0) - dy * 28, 0, maxScroll)
      self._dirty = true
      return true
    end
    cur = cur.parent
  end
  return false
end

function Canvas:moveFocus(delta)
  local list = self:getSelectables()
  if #list == 0 then return nil end
  local idx = 1
  for i, n in ipairs(list) do
    if n == self.focusNode then idx = i; break end
  end
  if self.focusNode then
    idx = ((idx - 1 + delta) % #list) + 1
  end
  self.focusNode = list[idx]
  return self.focusNode
end

function Canvas:keypressed(key)
  if not self.visible then return false end
  if self.focusNode and self.focusNode.kind == "input" then
    if key == "backspace" then
      local s = tostring(self.focusNode.value or "")
      self.focusNode:setValue(s:sub(1, math.max(0, #s - 1)))
      return true
    elseif key == "escape" or key == "return" then
      self.focusNode = nil
      return true
    end
  end

  if key == "tab" or key == "down" then
    self:moveFocus(1)
    return true
  elseif key == "up" then
    self:moveFocus(-1)
    return true
  elseif key == "left" or key == "right" then
    local f = self.focusNode
    if f and f.kind == "slider" then
      local step = (f.step and f.step > 0) and f.step or ((f.max - f.min) * 0.1)
      f:setValue(f.value + (key == "right" and step or -step))
      return true
    elseif f and f.kind == "dropdown" and #f.options > 0 then
      local nxt = ((f.selectedIndex - 1 + (key == "right" and 1 or -1)) % #f.options) + 1
      f.selectedIndex = nxt
      if f.onChanged then f.onChanged(nxt, f.options[nxt], f) end
      return true
    end
  elseif key == "return" or key == "space" then
    local f = self.focusNode
    if f and f.interactable then
      if f.kind == "button" and f.onClick then f.onClick(f); return true
      elseif f.kind == "toggle" then f:setValue(not f.value); return true
      elseif f.kind == "dropdown" then
        f.dropdownOpen = not f.dropdownOpen
        self.openDropdown = f.dropdownOpen and f or nil
        return true
      end
    end
  elseif key == "escape" and self.openDropdown then
    self.openDropdown.dropdownOpen = false
    self.openDropdown = nil
    return true
  end
  return false
end

function Canvas:textinput(txt)
  if not self.visible then return false end
  if self.focusNode and self.focusNode.kind == "input" and self.focusNode.interactable then
    local cur = tostring(self.focusNode.value or "")
    if #cur < self.focusNode.maxChars then
      self.focusNode:setValue(cur .. txt)
    end
    return true
  end
  return false
end

function Canvas:gamepadpressed(btn)
  if btn == "dpdown" then return self:keypressed("down")
  elseif btn == "dpup" then return self:keypressed("up")
  elseif btn == "dpleft" then return self:keypressed("left")
  elseif btn == "dpright" then return self:keypressed("right")
  elseif btn == "a" then return self:keypressed("return")
  elseif btn == "b" then return self:keypressed("escape")
  end
  return false
end

-- === Dibujo ===

local function drawNode(self, g, node)
  if not node.visible then return end
  local r = node.rect
  local isHover = (self.hoverNode == node)
  local isFocus = (self.focusNode == node)
  local isPress = (self.pressedNode == node)

  if node.kind == "panel" then
    g.setColor(node.bgColor or THEME.panelBg)
    g.rectangle("fill", r.x, r.y, r.w, r.h, 6, 6)
    g.setColor(THEME.border)
    g.setLineWidth(1)
    g.rectangle("line", r.x, r.y, r.w, r.h, 6, 6)
  elseif node.kind == "label" then
    g.setFont(self:_getFont(node.fontSize))
    g.setColor(node.color or THEME.text)
    g.printf(node.text, r.x, r.y + math.max(0, (r.h - node.fontSize - 2) * 0.5), r.w, node.align)
  elseif node.kind == "button" then
    g.setColor(isPress and THEME.pressed or (isHover and THEME.hover or (node.bgColor or THEME.normal)))
    g.rectangle("fill", r.x, r.y, r.w, r.h, 4, 4)
    g.setColor(isFocus and THEME.focused or THEME.border)
    g.setLineWidth(isFocus and 2 or 1)
    g.rectangle("line", r.x, r.y, r.w, r.h, 4, 4)
    g.setFont(self:_getFont(node.fontSize))
    g.setColor(node.interactable and (node.color or THEME.text) or THEME.muted)
    g.printf(node.text, r.x + 6, r.y + math.floor((r.h - node.fontSize - 2) * 0.5), r.w - 12, "center")
  elseif node.kind == "toggle" then
    local box = 18
    local bx, by = r.x + 4, r.y + math.floor((r.h - box) * 0.5)
    g.setColor(node.value and THEME.green or THEME.inputBg)
    g.rectangle("fill", bx, by, box, box, 3, 3)
    g.setColor(isFocus and THEME.focused or THEME.border)
    g.rectangle("line", bx, by, box, box, 3, 3)
    if node.value then
      g.setColor(0.05, 0.08, 0.06, 1)
      g.setLineWidth(2)
      g.line(bx + 4, by + 9, bx + 8, by + 13, bx + 14, by + 5)
    end
    g.setFont(self:_getFont(node.fontSize))
    g.setColor(THEME.text)
    g.print(node.text, bx + box + 10, r.y + math.floor((r.h - node.fontSize - 2) * 0.5))
  elseif node.kind == "slider" then
    local t = clamp((node.value - node.min) / math.max(0.0001, node.max - node.min), 0, 1)
    g.setFont(self:_getFont(11))
    g.setColor(THEME.muted)
    g.print(string.format("%s: %.2f", node.label ~= "" and node.label or node.text, node.value), r.x, r.y)
    local ty = r.y + r.h - 10
    g.setColor(THEME.inputBg)
    g.rectangle("fill", r.x, ty, r.w, 6, 3, 3)
    g.setColor(THEME.accent)
    g.rectangle("fill", r.x, ty, r.w * t, 6, 3, 3)
    g.setColor(isFocus and THEME.focused or THEME.text)
    g.circle("fill", r.x + r.w * t, ty + 3, 6)
  elseif node.kind == "dropdown" then
    g.setColor(isHover and THEME.hover or THEME.inputBg)
    g.rectangle("fill", r.x, r.y, r.w, r.h, 4, 4)
    g.setColor(isFocus and THEME.focused or THEME.border)
    g.rectangle("line", r.x, r.y, r.w, r.h, 4, 4)
    g.setFont(self:_getFont(node.fontSize))
    g.setColor(THEME.text)
    local curOpt = node.options[node.selectedIndex] or "-"
    local txt = (node.label ~= "" and (node.label .. ": ") or "") .. tostring(curOpt)
    g.print(txt, r.x + 8, r.y + math.floor((r.h - node.fontSize - 2) * 0.5))
    g.setColor(THEME.muted)
    g.print("v", r.x + r.w - 16, r.y + math.floor((r.h - node.fontSize - 2) * 0.5))
  elseif node.kind == "input" then
    g.setColor(THEME.inputBg)
    g.rectangle("fill", r.x, r.y, r.w, r.h, 4, 4)
    g.setColor(isFocus and THEME.blue or THEME.border)
    g.rectangle("line", r.x, r.y, r.w, r.h, 4, 4)
    g.setFont(self:_getFont(node.fontSize))
    local val = tostring(node.value or "")
    g.setColor(#val > 0 and THEME.text or THEME.muted)
    g.print(#val > 0 and (val .. (isFocus and "|" or "")) or node.placeholder, r.x + 8, r.y + math.floor((r.h - node.fontSize - 2) * 0.5))
  elseif node.kind == "progressbar" then
    g.setColor(THEME.inputBg)
    g.rectangle("fill", r.x, r.y, r.w, r.h, 4, 4)
    g.setColor(node.color or THEME.green)
    g.rectangle("fill", r.x, r.y, r.w * clamp(node.value or 0, 0, 1), r.h, 4, 4)
    g.setColor(THEME.border)
    g.rectangle("line", r.x, r.y, r.w, r.h, 4, 4)
  elseif node.kind == "scrollview" then
    g.setColor(THEME.inputBg)
    g.rectangle("fill", r.x, r.y, r.w, r.h, 4, 4)
    g.setColor(THEME.border)
    g.rectangle("line", r.x, r.y, r.w, r.h, 4, 4)
    g.setScissor(r.x * self.scale, r.y * self.scale, r.w * self.scale, r.h * self.scale)
    for _, ch in ipairs(node.children) do drawNode(self, g, ch) end
    g.setScissor()
    return
  end

  for _, ch in ipairs(node.children) do
    drawNode(self, g, ch)
  end
end

function Canvas:draw()
  if not (self.visible and evol and evol.graphics) then return end
  if self._dirty then self:layout() end
  local g = evol.graphics
  g.push("all")
  g.scale(self.scale, self.scale)
  drawNode(self, g, self.root)

  -- Dibujar Dropdown desplegado siempre por encima de toda la UI
  if self.openDropdown then
    local dd = self.openDropdown
    local r = dd.rect
    g.setFont(self:_getFont(dd.fontSize))
    for i, opt in ipairs(dd.options) do
      local iy = r.y + r.h + (i - 1) * 26
      g.setColor(i == dd.selectedIndex and THEME.pressed or THEME.panelHead)
      g.rectangle("fill", r.x, iy, r.w, 26)
      g.setColor(THEME.border)
      g.rectangle("line", r.x, iy, r.w, 26)
      g.setColor(THEME.text)
      g.print(tostring(opt), r.x + 8, iy + 6)
    end
  end
  g.pop()
end

-- === Plantilla lista: Menú Principal / Pausa conectado a SceneManager y Audio ===
function Canvas.createMainMenu(opts)
  opts = opts or {}
  local c = Canvas.new({ referenceResolution = opts.referenceResolution or { 1280, 720 } })
  local panel = c:addPanel({ anchor = "Center", w = 360, h = 340, layout = "Vertical", padding = 20, spacing = 10 })
  panel:addLabel({ text = opts.title or "EVOL ENGINE · MENÚ", fontSize = 18, align = "center", h = 28, color = THEME.accent })
  panel:addButton({ text = opts.playLabel or "Iniciar Juego", h = 34, onClick = opts.onPlay })
  panel:addSlider({ label = "Volumen Master", min = 0, max = 1, value = opts.volume or 0.8, h = 34, onChanged = opts.onVolume })
  panel:addToggle({ text = "Pantalla Completa", value = opts.fullscreen == true, h = 28, onChanged = opts.onFullscreen })
  panel:addDropdown({ label = "Calidad", options = { "Baja", "Media", "Alta" }, index = opts.qualityIndex or 3, h = 30, onChanged = opts.onQuality })
  panel:addInputField({ placeholder = "Nombre de perfil...", value = opts.profileName or "Lumen", h = 30, onChanged = opts.onProfileName })
  panel:addButton({ text = opts.quitLabel or "Salir", h = 34, onClick = opts.onQuit })
  c:layout()
  return c
end

return Canvas
