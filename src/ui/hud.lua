-- HUD de la demo: título, controles, estadísticas y avisos.
local CLI = require("src.util.cli")

local Hud = {}
Hud.__index = Hud

local function newFont(size)
  local ok, font = pcall(love.graphics.newFont, size)
  if ok then return font end
  return love.graphics.getFont()
end

function Hud.new()
  local self = setmetatable({}, Hud)
  self.fontTitle = newFont(20)
  self.fontBody = newFont(13)
  self.fontSmall = newFont(11)
  self.fontToast = newFont(15)
  return self
end

local function panel(x, y, w, h)
  love.graphics.setColor(0.025, 0.035, 0.07, 0.74)
  love.graphics.rectangle("fill", x, y, w, h, 10, 10)
  love.graphics.setColor(0.55, 0.72, 1.0, 0.20)
  love.graphics.setLineWidth(1)
  love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 10, 10)
end

--- Dibuja el HUD. state = { fps, ms, stats, view, zoom, camX, camY, hdr, toast, timeout }.
function Hud:draw(state)
  local W, H = love.graphics.getDimensions()
  local g = love.graphics
  local primary = { 0.90, 0.94, 1.0 }
  local dim = { 0.58, 0.66, 0.82 }
  local accent = { 1.0, 0.78, 0.44 }

  -- Panel superior izquierdo: título y vista
  local pw = 372
  panel(16, 14, pw, 74)
  g.setFont(self.fontTitle)
  g.setColor(accent[1], accent[2], accent[3])
  g.print(state.title or "EVOL Engine", 30, 22)
  g.setFont(self.fontSmall)
  g.setColor(dim[1], dim[2], dim[3])
  g.print(state.subtitle or "Motor 2D con iluminación diferida · demo nocturna", 30, 50)

  -- Insignia de vista
  local viewName = CLI.VIEW_NAMES[(state.view or 0) + 1] or "Final"
  g.setFont(self.fontSmall)
  local badgeW = self.fontSmall:getWidth(viewName) + 20
  local bx = 16 + pw - badgeW - 12
  local by = 24
  g.setColor(0.12, 0.18, 0.32, 0.9)
  g.rectangle("fill", bx, by, badgeW, 20, 6, 6)
  g.setColor(0.62, 0.82, 1.0, 0.85)
  g.printf(viewName, bx, by + 3, badgeW, "center")

  -- Panel superior derecho: estadísticas
  local stats = state.stats or {}
  local lines = {
    { "FPS", string.format("%5.1f  (%.2f ms)", state.fps or 0, state.ms or 0) },
    { "Sprites", string.format("%d / %d visibles", stats.visibleSprites or 0, stats.totalSprites or 0) },
    { "Lotes", string.format("%d SpriteBatch · %d draw calls", stats.batches or 0, stats.drawCalls or 0) },
    { "Luces", string.format("%d / %d visibles", stats.visibleLights or 0, stats.totalLights or 0) },
    { "Cámara", string.format("zoom %.2f  (%.0f, %.0f)", state.zoom or 1, state.camX or 0, state.camY or 0) },
    { "Buffer", (state.hdr and "HDR rgba16f" or "LDR rgba8") .. " · " .. (state.gpu or "OpenGL") },
  }
  -- Ancho del panel calculado con la fuente real para que ninguna fila se parta.
  g.setFont(self.fontBody)
  local labelW, valueW = 0, 0
  for _, row in ipairs(lines) do
    labelW = math.max(labelW, self.fontBody:getWidth(row[1]))
    valueW = math.max(valueW, self.fontBody:getWidth(row[2]))
  end
  local pad, gap = 16, 18
  local sw = math.ceil(math.max(286, pad + labelW + gap + valueW + pad))
  local sx = W - sw - 16
  local sh = 18 + #lines * 19
  panel(sx, 14, sw, sh)
  local valueX = sx + pad + labelW + gap
  for i, row in ipairs(lines) do
    local ly = 24 + (i - 1) * 19
    g.setColor(dim[1], dim[2], dim[3])
    g.print(row[1], sx + pad, ly)
    g.setColor(primary[1], primary[2], primary[3])
    g.printf(row[2], valueX, ly, sw - (valueX - sx) - pad, "right")
  end

  -- Ayuda de controles (abajo a la izquierda)
  local hint = "WASD mover · Shift correr · Rueda zoom · L barrido · R recentrar · F2 vista · F1 HUD · F12 captura · Esc salir"
  g.setFont(self.fontSmall)
  local hw = self.fontSmall:getWidth(hint) + 28
  panel(16, H - 44, hw, 30)
  g.setColor(dim[1], dim[2], dim[3])
  g.print(hint, 30, H - 36)

  -- Aviso temporal centrado arriba
  local toast = state.toast
  if toast and toast.time > 0 then
    local alpha = math.min(1, toast.time / 0.35)
    g.setFont(self.fontToast)
    local tw = self.fontToast:getWidth(toast.text) + 44
    local tx = (W - tw) * 0.5
    local ty = 102
    g.setColor(0.03, 0.045, 0.09, 0.82 * alpha)
    g.rectangle("fill", tx, ty, tw, 36, 10, 10)
    g.setColor(1.0, 0.84, 0.55, alpha)
    g.rectangle("line", tx + 0.5, ty + 0.5, tw - 1, 35, 10, 10)
    g.setColor(1.0, 0.93, 0.82, alpha)
    g.printf(toast.text, tx, ty + 9, tw, "center")
  end

  g.setColor(1, 1, 1, 1)
end

return Hud
