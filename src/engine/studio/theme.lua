-- EVOL Studio — Paleta de colores, métricas base y cursores del sistema
local evol = require("src.engine.evol")

local Theme = {}

Theme.C = {
  canvasBg   = { 0.055, 0.060, 0.075, 1.00 }, -- Fondo raíz oscuro para canalones estilo Unreal 5 / Blender 4
  divider    = { 0.06, 0.07, 0.09, 1.00 },
  bar        = { 0.095, 0.102, 0.128, 1.00 },
  pillBg     = { 0.070, 0.076, 0.098, 1.00 }, -- Cápsulas segmentadas de la barra de herramientas
  playBar    = { 0.09, 0.17, 0.27, 1.00 },    -- Tinte sutil Play Mode estilo Unity
  playBorder = { 0.22, 0.62, 0.96, 0.85 },
  panel      = { 0.135, 0.145, 0.175, 1.00 },
  panelDark  = { 0.105, 0.114, 0.140, 1.00 },
  header     = { 0.170, 0.184, 0.222, 1.00 },
  tabActive  = { 0.135, 0.145, 0.175, 1.00 },
  tabIdle    = { 0.095, 0.102, 0.128, 1.00 },
  rowHover   = { 0.20, 0.22, 0.27, 1.00 },
  rowSel     = { 0.18, 0.34, 0.56, 0.95 },    -- Azul selección IDE
  inputBg    = { 0.075, 0.082, 0.102, 1.00 },
  inputFocus = { 0.11, 0.16, 0.25, 1.00 },
  border     = { 0.22, 0.24, 0.29, 0.85 },
  splitter   = { 0.32, 0.68, 1.00, 0.85 },
  accent     = { 0.95, 0.48, 0.19, 1.00 },    -- EVOL Orange
  amber      = { 1.00, 0.76, 0.34, 1.00 },
  green      = { 0.24, 0.78, 0.44, 1.00 },
  red        = { 0.90, 0.30, 0.26, 1.00 },
  blue       = { 0.32, 0.68, 1.00, 1.00 },
  cyan       = { 0.22, 0.92, 0.96, 1.00 },
  text       = { 0.89, 0.91, 0.95, 1.00 },
  muted      = { 0.56, 0.60, 0.68, 1.00 },
}

Theme.METRICS = {
  MENU_H  = 22,
  TOOL_H  = 30,
  TOP_H   = 52,
  BOT_H   = 194,
  STAT_H  = 22,
  LEFT_W  = 230,
  RIGHT_W = 268,
  TAB_H   = 24,
}

local cursorCache = {}
local lastCursorKind = nil

function Theme.setCursor(kind)
  kind = kind or "arrow"
  if kind == lastCursorKind then return end
  lastCursorKind = kind
  if not (evol and evol.mouse and evol.mouse.getSystemCursor and evol.mouse.setCursor) then
    return
  end
  local cur = cursorCache[kind]
  if cur == nil then
    local ok, c = pcall(evol.mouse.getSystemCursor, kind)
    cur = ok and c or false
    cursorCache[kind] = cur
  end
  if cur then
    pcall(evol.mouse.setCursor, cur)
  end
end

return Theme
