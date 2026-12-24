-- EVOL Studio — Selector de Color Visual (Color Picker compacto para Inspector)
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local ColorPicker = {}
ColorPicker.__index = ColorPicker

ColorPicker.SWATCHES = {
  { 1.00, 0.80, 0.45 }, -- Ámbar antorcha
  { 1.00, 0.96, 0.88 }, -- Blanco cálido
  { 0.42, 0.78, 1.00 }, -- Azul arcano
  { 0.24, 0.92, 0.82 }, -- Cian runa
  { 0.34, 0.88, 0.42 }, -- Verde veneno/bosque
  { 0.96, 0.36, 0.28 }, -- Rojo lava/alarma
  { 0.82, 0.44, 0.98 }, -- Violeta portal
  { 1.00, 1.00, 1.00 }, -- Blanco puro
}

local function clamp01(v)
  if v < 0 then return 0 end
  if v > 1 then return 1 end
  return v
end

function ColorPicker.toHex(col)
  if not col then return "#FFFFFF" end
  local r = math.floor(clamp01(col[1] or 1) * 255 + 0.5)
  local g = math.floor(clamp01(col[2] or 1) * 255 + 0.5)
  local b = math.floor(clamp01(col[3] or 1) * 255 + 0.5)
  return string.format("#%02X%02X%02X", r, g, b)
end

function ColorPicker.fromHex(hex)
  if type(hex) ~= "string" then return nil end
  local clean = hex:gsub("^%s*#?", ""):gsub("%s+$", "")
  if #clean == 3 then
    clean = clean:sub(1, 1):rep(2) .. clean:sub(2, 2):rep(2) .. clean:sub(3, 3):rep(2)
  end
  if #clean ~= 6 or clean:find("[^%x]") then return nil end
  local r = tonumber(clean:sub(1, 2), 16) / 255
  local g = tonumber(clean:sub(3, 4), 16) / 255
  local b = tonumber(clean:sub(5, 6), 16) / 255
  return { r, g, b }
end

function ColorPicker.new()
  return setmetatable({
    open = false,
    x = 0, y = 0, w = 212, h = 152,
    color = { 1, 1, 1 },
    origColor = { 1, 1, 1 },
    draggingChannel = nil, -- 1=R, 2=G, 3=B
    onChange = nil,
    onClose = nil,
  }, ColorPicker)
end

function ColorPicker:show(x, y, color, opts, screenW, screenH)
  opts = opts or {}
  screenW = screenW or 1280
  screenH = screenH or 720
  self.x = math.max(8, math.min(x, screenW - self.w - 8))
  self.y = math.max(8, math.min(y, screenH - self.h - 8))
  self.color = { color and color[1] or 1, color and color[2] or 1, color and color[3] or 1 }
  self.origColor = { self.color[1], self.color[2], self.color[3] }
  self.onChange = opts.onChange
  self.onClose = opts.onClose
  self.draggingChannel = nil
  self.open = true
end

function ColorPicker:close()
  if not self.open then return end
  self.open = false
  self.draggingChannel = nil
  if self.onClose then
    self.onClose(self.origColor, { self.color[1], self.color[2], self.color[3] })
  end
end

function ColorPicker:contains(x, y)
  return self.open and x >= self.x and x <= self.x + self.w and y >= self.y and y <= self.y + self.h
end

function ColorPicker:_applyChannelAt(ch, mx)
  local sx = self.x + 28
  local sw = self.w - 66
  local t = clamp01((mx - sx) / math.max(1, sw))
  self.color[ch] = t
  if self.onChange then self.onChange(self.color[1], self.color[2], self.color[3]) end
end

function ColorPicker:mousepressed(x, y, button)
  if not self.open then return false end
  if not self:contains(x, y) then
    self:close()
    return true
  end
  if button ~= 1 then return true end
  -- Sliders R, G, B
  for ch = 1, 3 do
    local sy = self.y + 30 + (ch - 1) * 24
    if y >= sy - 2 and y <= sy + 18 and x >= self.x + 24 and x <= self.x + self.w - 34 then
      self.draggingChannel = ch
      self:_applyChannelAt(ch, x)
      return true
    end
  end
  -- Swatches rápidos
  local swY = self.y + 108
  for i, sw in ipairs(ColorPicker.SWATCHES) do
    local bx = self.x + 10 + (i - 1) * 24
    if x >= bx and x <= bx + 20 and y >= swY and y <= swY + 20 then
      self.color = { sw[1], sw[2], sw[3] }
      if self.onChange then self.onChange(sw[1], sw[2], sw[3]) end
      return true
    end
  end
  -- Botón Cerrar
  if x >= self.x + self.w - 24 and x <= self.x + self.w - 4 and y >= self.y + 4 and y <= self.y + 22 then
    self:close()
    return true
  end
  return true
end

function ColorPicker:mousemoved(x, y)
  if not self.open then return false end
  if self.draggingChannel then
    self:_applyChannelAt(self.draggingChannel, x)
    return true
  end
  return self:contains(x, y)
end

function ColorPicker:mousereleased()
  if self.draggingChannel then
    self.draggingChannel = nil
    return true
  end
  return false
end

function ColorPicker:draw(g, fontSmall)
  if not self.open then return end
  g.setColor(0, 0, 0, 0.45)
  g.rectangle("fill", self.x + 3, self.y + 3, self.w, self.h, 6, 6)
  g.setColor(0.10, 0.11, 0.145, 0.98)
  g.rectangle("fill", self.x, self.y, self.w, self.h, 6, 6)
  g.setColor(C.blue); g.setLineWidth(1)
  g.rectangle("line", self.x, self.y, self.w, self.h, 6, 6)

  if fontSmall then g.setFont(fontSmall) end
  -- Cabecera + muestra + HEX
  g.setColor(self.color[1], self.color[2], self.color[3], 1)
  g.rectangle("fill", self.x + 10, self.y + 7, 26, 14, 3, 3)
  g.setColor(C.border); g.rectangle("line", self.x + 10, self.y + 7, 26, 14, 3, 3)
  g.setColor(C.text); g.print("Color " .. ColorPicker.toHex(self.color), self.x + 42, self.y + 7)
  g.setColor(C.muted); g.print("x", self.x + self.w - 16, self.y + 6)

  -- Sliders R, G, B
  local labels = { { "R", C.red }, { "G", C.green }, { "B", C.blue } }
  local sx = self.x + 28
  local sw = self.w - 66
  for ch = 1, 3 do
    local sy = self.y + 30 + (ch - 1) * 24
    local val = clamp01(self.color[ch] or 0)
    g.setColor(labels[ch][2]); g.print(labels[ch][1], self.x + 11, sy + 1)
    g.setColor(C.inputBg); g.rectangle("fill", sx, sy + 2, sw, 12, 3, 3)
    g.setColor(labels[ch][2][1], labels[ch][2][2], labels[ch][2][3], 0.85)
    g.rectangle("fill", sx, sy + 2, math.max(2, sw * val), 12, 3, 3)
    g.setColor(1, 1, 1, 0.95)
    g.rectangle("fill", sx + sw * val - 2, sy, 4, 16, 2, 2)
    g.setColor(C.muted)
    g.print(tostring(math.floor(val * 255 + 0.5)), sx + sw + 6, sy + 1)
  end

  -- Presets (Swatches)
  local swY = self.y + 108
  for i, swc in ipairs(ColorPicker.SWATCHES) do
    local bx = self.x + 10 + (i - 1) * 24
    g.setColor(swc[1], swc[2], swc[3], 1)
    g.rectangle("fill", bx, swY, 20, 20, 3, 3)
    g.setColor(C.border); g.rectangle("line", bx, swY, 20, 20, 3, 3)
  end
  g.setColor(C.muted)
  g.print("Clic fuera o Esc para cerrar", self.x + 10, self.y + 133)
end

return ColorPicker
