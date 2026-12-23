-- EVOL UI Toolkit: sistema GUI profesional en Retained Mode inspirado en Unity UI Toolkit.
-- Características:
--   * Árbol declarativo de VisualElements (box, panel, image, label, button, bar, skill)
--   * Layout Flexbox real (row/column, justify, align, gap, padding, absolute/relative, %)
--   * Hojas de estilo tipo USS/CSS con herencia de clases y pseudo-estados (:hover, :active, :disabled)
--   * Escalado 9-Slice (9-Patch) sin deformar esquinas ornamentales
--   * Data Binding reactivo (bind = { value, text, visible, disabled, cooldown, maxCooldown })
--   * Barras multicapa con clipping exacto + damage trail y Slots de habilidad con cooldown radial
local evol = require("src.engine.evol")
local UI = {}
UI.__index = UI

local nineSliceCache = {}
local fontCache = {}

local function getFont(size)
  size = size or 13
  if not fontCache[size] then fontCache[size] = evol.graphics.newFont(size) end
  return fontCache[size]
end

local function resolveSize(val, parentSize)
  if type(val) == "number" then return val end
  if type(val) == "string" then
    local pct = val:match("^([%d%.]+)%%$")
    if pct then return parentSize * (tonumber(pct) / 100) end
  end
  return nil
end

local function parsePadding(p)
  if type(p) == "number" then return p, p, p, p end
  if type(p) == "table" then
    return p.top or p[1] or 0, p.right or p[2] or 0, p.bottom or p[3] or 0, p.left or p[4] or 0
  end
  return 0, 0, 0, 0
end

-- Auto-detecta el canal transparente interior de un marco de barra (ej. lantern_frame.png)
-- para calcular fillRect automáticamente sin adivinar coordenadas a mano.
function UI.detectFillRect(imageData, opts)
  opts = opts or {}
  local w, h = imageData:getDimensions()
  local sampleX = math.floor(w * (opts.sampleX or 0.55))
  local alphaThresh = opts.alphaThreshold or 0.5
  local bleed = opts.bleed or 0.012
  local inOpaque, lastOpaque = false, nil
  local bestY0, bestY1, bestSpan = nil, nil, 0
  for y = 0, h - 1 do
    local _, _, _, a = imageData:getPixel(sampleX, y)
    if a >= alphaThresh then
      if not inOpaque and lastOpaque and (y - lastOpaque) > bestSpan and (y - lastOpaque) >= h * 0.08 then
        bestY0, bestY1, bestSpan = lastOpaque + 1, y - 1, y - lastOpaque
      end
      inOpaque = true
      lastOpaque = y
    else
      inOpaque = false
    end
  end
  if not bestY0 then return nil end
  local midY = math.floor((bestY0 + bestY1) * 0.5)
  local x0, x1 = sampleX, sampleX
  while x0 > 0 do
    local _, _, _, a = imageData:getPixel(x0, midY)
    if a >= alphaThresh then break end
    x0 = x0 - 1
  end
  while x1 < w - 1 do
    local _, _, _, a = imageData:getPixel(x1, midY)
    if a >= alphaThresh then break end
    x1 = x1 + 1
  end
  return {
    x = math.max(0, (x0 + 1) / w - bleed),
    y = math.max(0, bestY0 / h - bleed),
    w = math.min(1, (x1 - x0 - 1) / w + bleed * 2),
    h = math.min(1, (bestY1 - bestY0 + 1) / h + bleed * 2),
  }
end

local function drawNineSlice(spec, x, y, w, h, color)
  local img = spec.image
  local l, r, t, b = spec.left or 12, spec.right or 12, spec.top or 12, spec.bottom or 12
  local iw, ih = img:getDimensions()
  local key = tostring(img) .. ":" .. l .. "," .. r .. "," .. t .. "," .. b
  local quads = nineSliceCache[key]
  if not quads then
    local cw, ch = math.max(1, iw - l - r), math.max(1, ih - t - b)
    quads = {
      evol.graphics.newQuad(0, 0, l, t, iw, ih),
      evol.graphics.newQuad(l, 0, cw, t, iw, ih),
      evol.graphics.newQuad(iw - r, 0, r, t, iw, ih),
      evol.graphics.newQuad(0, t, l, ch, iw, ih),
      evol.graphics.newQuad(l, t, cw, ch, iw, ih),
      evol.graphics.newQuad(iw - r, t, r, ch, iw, ih),
      evol.graphics.newQuad(0, ih - b, l, b, iw, ih),
      evol.graphics.newQuad(l, ih - b, cw, b, iw, ih),
      evol.graphics.newQuad(iw - r, ih - b, r, b, iw, ih),
    }
    nineSliceCache[key] = quads
  end
  local g = evol.graphics
  local cw, ch = math.max(1, iw - l - r), math.max(1, ih - t - b)
  local midW = math.max(0, w - l - r)
  local midH = math.max(0, h - t - b)
  local sx, sy = midW / cw, midH / ch
  if color then g.setColor(color[1], color[2], color[3], color[4] or 1) else g.setColor(1, 1, 1, 1) end
  -- Fila superior
  g.draw(img, quads[1], x, y)
  if midW > 0 then g.draw(img, quads[2], x + l, y, 0, sx, 1) end
  g.draw(img, quads[3], x + l + midW, y)
  -- Fila media
  if midH > 0 then
    g.draw(img, quads[4], x, y + t, 0, 1, sy)
    if midW > 0 then g.draw(img, quads[5], x + l, y + t, 0, sx, sy) end
    g.draw(img, quads[6], x + l + midW, y + t, 0, 1, sy)
  end
  -- Fila inferior
  g.draw(img, quads[7], x, y + t + midH)
  if midW > 0 then g.draw(img, quads[8], x + l, y + t + midH, 0, sx, 1) end
  g.draw(img, quads[9], x + l + midW, y + t + midH)
end

-- === VisualElement ===
local Element = {}
Element.__index = Element

function UI.Element(spec)
  spec = spec or {}
  local el = setmetatable({
    id = spec.id,
    type = spec.type or "box",
    classes = spec.classes or {},
    style = spec.style or {},
    bind = spec.bind,
    onClick = spec.onClick,
    text = spec.text,
    image = spec.image,
    nineSlice = spec.nineSlice,
    -- Propiedades de barra multicapa
    frameImage = spec.frameImage,
    fillImage = spec.fillImage,
    fillUnderFrame = spec.fillUnderFrame == true,
    overlayImage = spec.overlayImage,
    overlayRect = spec.overlayRect,
    fillRect = spec.fillRect or { x = 0.05, y = 0.15, w = 0.90, h = 0.70 },
    value = spec.value or 1,
    trailValue = spec.value or 1,
    -- Propiedades de slot de habilidad
    icon = spec.icon,
    hotkey = spec.hotkey,
    cooldown = 0,
    maxCooldown = spec.maxCooldown or 1,
    -- Estado interactivo y layout calculado
    visible = spec.visible ~= false,
    disabled = spec.disabled == true,
    hovered = false,
    active = false,
    rect = { x = 0, y = 0, w = 0, h = 0 },
    children = {},
  }, Element)
  for _, child in ipairs(spec.children or {}) do
    el.children[#el.children + 1] = getmetatable(child) == Element and child or UI.Element(child)
  end
  return el
end

function Element:resolveStyle(stylesheet)
  local out = {}
  local function apply(tbl)
    if not tbl then return end
    for k, v in pairs(tbl) do out[k] = v end
  end
  if stylesheet then
    apply(stylesheet[self.type])
    for _, cls in ipairs(self.classes) do
      apply(stylesheet["." .. cls])
      if self.hovered then apply(stylesheet["." .. cls .. ":hover"]) end
      if self.active then apply(stylesheet["." .. cls .. ":active"]) end
      if self.disabled then apply(stylesheet["." .. cls .. ":disabled"]) end
    end
  end
  apply(self.style)
  return out
end

-- === Document (árbol raíz + Flexbox layout + Data Binding + eventos) ===
local Document = {}
Document.__index = Document

function UI.Document(opts)
  opts = opts or {}
  local root = opts.root
  if root and getmetatable(root) ~= Element then root = UI.Element(root) end
  return setmetatable({
    stylesheet = opts.stylesheet or {},
    root = root or UI.Element({ type = "box", style = { width = "100%", height = "100%" } }),
    width = opts.width or evol.graphics.getWidth(),
    height = opts.height or evol.graphics.getHeight(),
  }, Document)
end

local function layoutNode(node, px, py, pw, ph, stylesheet)
  if not node.visible then
    node.rect.x, node.rect.y, node.rect.w, node.rect.h = px, py, 0, 0
    return
  end
  local st = node:resolveStyle(stylesheet)
  node._st = st

  local w = resolveSize(st.width, pw) or pw
  local h = resolveSize(st.height, ph) or ph
  local x, y = px, py

  if st.position == "absolute" then
    if st.left ~= nil then x = px + (resolveSize(st.left, pw) or 0)
    elseif st.right ~= nil then x = px + pw - w - (resolveSize(st.right, pw) or 0)
    elseif st.centerX then x = px + (pw - w) * 0.5 end

    if st.top ~= nil then y = py + (resolveSize(st.top, ph) or 0)
    elseif st.bottom ~= nil then y = py + ph - h - (resolveSize(st.bottom, ph) or 0)
    elseif st.centerY then y = py + (ph - h) * 0.5 end
  end

  node.rect.x, node.rect.y, node.rect.w, node.rect.h = x, y, w, h

  local pt, pr, pb, pl = parsePadding(st.padding)
  local innerX, innerY = x + pl, y + pt
  local innerW, innerH = math.max(0, w - pl - pr), math.max(0, h - pt - pb)
  local isRow = (st.direction == "row")
  local gap = st.gap or 0

  -- Separar hijos relativos (Flexbox) y absolutos (anclados)
  local flow, abs = {}, {}
  for _, c in ipairs(node.children) do
    if c.visible then
      local cst = c:resolveStyle(stylesheet)
      c._st = cst
      if cst.position == "absolute" then abs[#abs + 1] = c else flow[#flow + 1] = c end
    end
  end

  -- Medición Flexbox para hijos en flujo
  local totalMain = math.max(0, #flow - 1) * gap
  for _, c in ipairs(flow) do
    local cw = resolveSize(c._st.width, innerW) or (isRow and (innerW / math.max(1, #flow)) or innerW)
    local ch = resolveSize(c._st.height, innerH) or (isRow and innerH or (innerH / math.max(1, #flow)))
    c._mw, c._mh = cw, ch
    totalMain = totalMain + (isRow and cw or ch)
  end

  local justify = st.justify or "start"
  local align = st.align or "start"
  local cursor = 0
  local extraGap = 0
  local free = (isRow and innerW or innerH) - totalMain
  if justify == "center" then cursor = free * 0.5
  elseif justify == "end" then cursor = free
  elseif justify == "space-between" and #flow > 1 then extraGap = math.max(0, free / (#flow - 1)) end

  for _, c in ipairs(flow) do
    local cw, ch = c._mw, c._mh
    local cx, cy
    if isRow then
      cx = innerX + cursor
      if align == "center" then cy = innerY + (innerH - ch) * 0.5
      elseif align == "end" then cy = innerY + innerH - ch
      elseif align == "stretch" then cy = innerY; ch = innerH
      else cy = innerY end
      cursor = cursor + cw + gap + extraGap
    else
      cy = innerY + cursor
      if align == "center" then cx = innerX + (innerW - cw) * 0.5
      elseif align == "end" then cx = innerX + innerW - cw
      elseif align == "stretch" then cx = innerX; cw = innerW
      else cx = innerX end
      cursor = cursor + ch + gap + extraGap
    end
    layoutNode(c, cx, cy, cw, ch, stylesheet)
  end

  for _, c in ipairs(abs) do
    layoutNode(c, innerX, innerY, innerW, innerH, stylesheet)
  end
end

local function updateNode(node, dt, mx, my, mouseDown)
  if node.bind then
    if node.bind.visible then node.visible = node.bind.visible() == true end
    if node.bind.disabled then node.disabled = node.bind.disabled() == true end
    if node.bind.text then node.text = node.bind.text() end
    if node.bind.value then node.value = math.max(0, math.min(1, node.bind.value() or 0)) end
    if node.bind.cooldown then node.cooldown = math.max(0, node.bind.cooldown() or 0) end
    if node.bind.maxCooldown then node.maxCooldown = math.max(0.001, node.bind.maxCooldown() or 1) end
  end

  -- Interpolación suave del damage trail para barras
  if node.type == "bar" then
    if node.trailValue > node.value then
      node.trailValue = math.max(node.value, node.trailValue - (dt or 0) * 0.45)
    else
      node.trailValue = node.value
    end
  end

  local r = node.rect
  local inside = node.visible and mx and my and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
  node.hovered = inside and not node.disabled
  node.active = node.hovered and mouseDown == true

  for _, c in ipairs(node.children) do
    updateNode(c, dt, mx, my, mouseDown)
  end
end

function Document:layout(w, h)
  self.width = w or self.width
  self.height = h or self.height
  layoutNode(self.root, 0, 0, self.width, self.height, self.stylesheet)
end

function Document:update(dt, mx, my, mouseDown)
  if mx == nil and evol.mouse then
    mx, my = evol.mouse.getPosition()
    mouseDown = evol.mouse.isDown(1)
  end
  updateNode(self.root, dt, mx, my, mouseDown)
  self:layout(evol.graphics.getWidth(), evol.graphics.getHeight())
end

local function clickNode(node, x, y, button)
  if not node.visible or node.disabled then return false end
  for i = #node.children, 1, -1 do
    if clickNode(node.children[i], x, y, button) then return true end
  end
  local r = node.rect
  if node.onClick and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
    node.onClick(node, button)
    return true
  end
  return false
end

function Document:mousepressed(x, y, button)
  return clickNode(self.root, x, y, button)
end

local function drawNode(node)
  if not node.visible then return end
  local g = evol.graphics
  local st = node._st or {}
  local r = node.rect
  local alpha = st.opacity or 1

  -- Fondo sólido o 9-Slice o imagen
  if node.nineSlice then
    drawNineSlice(node.nineSlice, r.x, r.y, r.w, r.h, st.tint)
  elseif st.background then
    local bg = st.background
    g.setColor(bg[1], bg[2], bg[3], (bg[4] or 1) * alpha)
    g.rectangle("fill", r.x, r.y, r.w, r.h, st.radius or 0, st.radius or 0)
  end

  if node.image then
    local tint = st.tint or { 1, 1, 1, 1 }
    g.setColor(tint[1], tint[2], tint[3], (tint[4] or 1) * alpha)
    g.draw(node.image, r.x, r.y, 0, r.w / node.image:getWidth(), r.h / node.image:getHeight())
  end

  -- Widget: LayeredBar (soporta relleno debajo o encima del marco + damage trail + overlay)
  if node.type == "bar" then
    local fr = node.fillRect
    local fx, fy, fw, fh = r.x + r.w * fr.x, r.y + r.h * fr.y, r.w * fr.w, r.h * fr.h
    local function drawFill()
      if node.trailValue > node.value + 0.005 then
        g.setColor(1.0, 0.94, 0.72, 0.75 * alpha)
        g.rectangle("fill", fx, fy + fh * 0.15, fw * node.trailValue, fh * 0.70, 3, 3)
      end
      if node.fillImage and node.value > 0.001 then
        local clipW = math.max(1, math.floor(fw * node.value))
        g.push("all")
        g.intersectScissor(fx, fy, clipW, fh)
        g.setColor(1, 1, 1, alpha)
        g.draw(node.fillImage, fx, fy, 0, fw / node.fillImage:getWidth(), fh / node.fillImage:getHeight())
        g.pop()
      end
    end
    local function drawFrame()
      if node.frameImage then
        g.setColor(1, 1, 1, alpha)
        g.draw(node.frameImage, r.x, r.y, 0, r.w / node.frameImage:getWidth(), r.h / node.frameImage:getHeight())
      end
    end
    if node.fillUnderFrame then
      g.setColor(0.08, 0.07, 0.06, 0.90 * alpha)
      g.rectangle("fill", fx, fy, fw, fh, 4, 4)
      drawFill()
      drawFrame()
    else
      drawFrame()
      drawFill()
    end
    if node.overlayImage and node.overlayRect then
      local ov = node.overlayRect
      local ox, oy, ow, oh = r.x + r.w * ov.x, r.y + r.h * ov.y, r.w * ov.w, r.h * ov.h
      g.setColor(1, 1, 1, alpha)
      g.draw(node.overlayImage, ox, oy, 0, ow / node.overlayImage:getWidth(), oh / node.overlayImage:getHeight())
    end
  end

  -- Widget: SkillSlot (fondo + icono de habilidad + cooldown radial + hotkey)
  if node.type == "skill" then
    local ready = node.cooldown <= 0 and not node.disabled
    if node.frameImage then
      g.setColor(1, 1, 1, ready and alpha or 0.55 * alpha)
      g.draw(node.frameImage, r.x, r.y, 0, r.w / node.frameImage:getWidth(), r.h / node.frameImage:getHeight())
    end
    if node.icon then
      local pad = 4
      local iw, ih = node.icon:getDimensions()
      local br = ready and 1.0 or 0.42
      g.setColor(br, br, br, alpha)
      g.draw(node.icon, r.x + pad, r.y + pad, 0, (r.w - pad * 2) / iw, (r.h - pad * 2) / ih)
    end
    -- Cooldown radial tipo reloj
    if node.cooldown > 0 then
      local ratio = math.min(1, node.cooldown / math.max(0.001, node.maxCooldown))
      local cx, cy = r.x + r.w * 0.5, r.y + r.h * 0.5
      g.setColor(0.02, 0.03, 0.06, 0.72)
      g.arc("fill", "pie", cx, cy, r.w * 0.46, -math.pi * 0.5, -math.pi * 0.5 + math.pi * 2 * ratio, 24)
      local f = getFont(14)
      g.setFont(f)
      g.setColor(1.0, 0.90, 0.55, 1)
      g.printf(string.format("%.1f", node.cooldown), r.x, cy - 8, r.w, "center")
    end
    if node.hotkey then
      local f = getFont(11)
      g.setFont(f)
      g.setColor(0.02, 0.03, 0.06, 0.85)
      g.rectangle("fill", r.x + 4, r.y + 4, 22, 16, 4, 4)
      g.setColor(1.0, 0.88, 0.46, ready and 1 or 0.5)
      g.printf(node.hotkey, r.x + 4, r.y + 5, 22, "center")
    end
  end

  -- Borde CSS
  if st.borderColor then
    local bc = st.borderColor
    g.setColor(bc[1], bc[2], bc[3], (bc[4] or 1) * alpha)
    g.setLineWidth(st.borderWidth or 1.2)
    g.rectangle("line", r.x, r.y, r.w, r.h, st.radius or 0, st.radius or 0)
  end

  -- Texto (label, button o barra con texto)
  if node.text and #tostring(node.text) > 0 then
    local font = getFont(st.fontSize or 13)
    g.setFont(font)
    local tc = st.color or { 0.96, 0.94, 0.88, 1 }
    local pt, pr, pb, pl = parsePadding(st.textPadding or st.padding)
    local tx, ty, tw
    if node.type == "bar" and node.fillRect and not st.textPadding then
      local fr = node.fillRect
      tx = r.x + r.w * fr.x
      tw = math.max(10, r.w * fr.w)
      ty = r.y + r.h * fr.y + (r.h * fr.h - font:getHeight()) * 0.5
    else
      tx = r.x + pl
      ty = r.y + pt
      tw = math.max(10, r.w - pl - pr)
      if st.textAlignV == "center" then
        ty = r.y + pt + (r.h - pt - pb - font:getHeight()) * 0.5
      end
    end
    g.setColor(0, 0, 0, 0.72 * alpha)
    g.printf(tostring(node.text), tx + 1, ty + 1, tw, st.textAlign or "left")
    g.setColor(tc[1], tc[2], tc[3], (tc[4] or 1) * alpha)
    g.printf(tostring(node.text), tx, ty, tw, st.textAlign or "left")
  end

  for _, c in ipairs(node.children) do
    drawNode(c)
  end
  g.setColor(1, 1, 1, 1)
end

function Document:draw()
  drawNode(self.root)
end

UI.Document = Document.new or UI.Document

return UI
