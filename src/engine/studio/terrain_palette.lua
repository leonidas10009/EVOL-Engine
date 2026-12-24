-- EVOL Studio — Paleta Visual de Terreno PBR (6 capas) / Tilemap
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local TerrainPalette = {}
TerrainPalette.__index = TerrainPalette

TerrainPalette.LAYERS = {
  { id = 1, name = "1 · Hierba",  col = { 0.28, 0.68, 0.32 } },
  { id = 2, name = "2 · Tierra",  col = { 0.56, 0.38, 0.24 } },
  { id = 3, name = "3 · Piedra",  col = { 0.52, 0.55, 0.60 } },
  { id = 4, name = "4 · Arena",   col = { 0.84, 0.74, 0.48 } },
  { id = 5, name = "5 · Musgo",   col = { 0.20, 0.52, 0.38 } },
  { id = 6, name = "6 · Agua",    col = { 0.22, 0.56, 0.86 } },
}

function TerrainPalette.new()
  return setmetatable({
    activeLayer = 1,
    brushRadius = 48,
    mode = "brush", -- "brush" | "spline" | "erase"
  }, TerrainPalette)
end

function TerrainPalette:_syncToPainter(painter)
  if not painter then return end
  if painter.layer ~= nil then painter.layer = self.activeLayer end
  if painter.brushRadius ~= nil then painter.brushRadius = self.brushRadius end
  if painter.radius ~= nil then painter.radius = self.brushRadius end
  if painter.splineMode ~= nil then painter.splineMode = (self.mode == "spline") end
end

function TerrainPalette:setLayer(layerIdx, painter)
  self.activeLayer = math.max(1, math.min(#TerrainPalette.LAYERS, layerIdx))
  self:_syncToPainter(painter)
end

function TerrainPalette:adjustRadius(delta, painter)
  self.brushRadius = math.max(12, math.min(180, self.brushRadius + delta))
  self:_syncToPainter(painter)
end

function TerrainPalette:draw(studio, g, drawChip, x, y, painter)
  local pw, ph = 204, 212
  g.setColor(0.09, 0.10, 0.13, 0.95)
  g.rectangle("fill", x, y, pw, ph, 6, 6)
  g.setColor(C.amber); g.setLineWidth(1)
  g.rectangle("line", x, y, pw, ph, 6, 6)

  g.setFont(studio.fontBold)
  g.setColor(C.amber)
  g.print("Paleta de Terreno (F8)", x + 10, y + 7)
  g.setFont(studio.fontSmall)

  -- Modos de herramienta
  local my = y + 28
  drawChip(studio, g, "tp_mbr", x + 8,   my, 58, 19, "Pincel", self.mode == "brush",  function() self.mode = "brush";  self:_syncToPainter(painter) end, C.amber)
  drawChip(studio, g, "tp_msp", x + 70,  my, 62, 19, "Spline", self.mode == "spline", function() self.mode = "spline"; self:_syncToPainter(painter) end, C.cyan)
  drawChip(studio, g, "tp_mer", x + 136, my, 60, 19, "Borrar", self.mode == "erase",  function() self.mode = "erase";  self:_syncToPainter(painter) end, C.red)

  -- 6 Capas PBR (2 columnas x 3 filas)
  local ly = y + 54
  for i, layer in ipairs(TerrainPalette.LAYERS) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local lx = x + 8 + col * 96
    local lyy = ly + row * 28
    local isSel = (self.activeLayer == i)
    studio:_addBtn("tp_lay_" .. i, lx, lyy, 92, 24, function()
      self:setLayer(i, painter)
      studio.toast:show("Terreno: " .. layer.name, C.amber, 1.4)
    end)
    g.setColor(isSel and C.rowSel or C.panel)
    g.rectangle("fill", lx, lyy, 92, 24, 3, 3)
    g.setColor(isSel and C.amber or C.border); g.rectangle("line", lx, lyy, 92, 24, 3, 3)
    g.setColor(layer.col[1], layer.col[2], layer.col[3], 1)
    g.rectangle("fill", lx + 5, lyy + 5, 14, 14, 2, 2)
    g.setColor(isSel and { 1, 1, 1, 1 } or C.text)
    g.print(layer.name, lx + 23, lyy + 5)
  end

  -- Radio de pincel + Guardar Splatmap
  local ry = y + 144
  g.setColor(C.muted); g.print("Radio: " .. tostring(self.brushRadius) .. " px", x + 10, ry + 3)
  drawChip(studio, g, "tp_rm", x + 132, ry, 28, 19, "-", false, function() self:adjustRadius(-8, painter) end)
  drawChip(studio, g, "tp_rp", x + 164, ry, 28, 19, "+", false, function() self:adjustRadius(8, painter) end)

  drawChip(studio, g, "tp_sav", x + 8, y + 174, 188, 24, "Guardar Splatmap (G)", false, function()
    if painter and painter.keypressed then painter:keypressed("g") end
    studio.toast:show("Splatmap guardado", C.green, 1.6)
  end, C.green)
  g.setFont(studio.fontBody)
end

return TerrainPalette
