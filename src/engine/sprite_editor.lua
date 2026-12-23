-- EVOL Engine — Sprite Editor Visual (integrado en EVOL Studio IDE)
-- Combina el flujo de Unity Sprite Editor con los algoritmos de `Sprites Estudio`:
--   - Auto-Slice por Silueta (componentes conexos + mergeGap) y por Cuadrícula
--   - Edición visual de Cajas de Recorte, Punto de Pivote y Caja de Colisión 2D (Collider)
--   - Ajuste al contenido (`fitRectToContent`)
--   - Exportación directa a `.atlas.json` compatible con `sprites-estudio-atlas` v1

local evol = require("src.engine.evol")
local SpriteAtlas = require("src.engine.sprite_atlas")

local SpriteEditor = {}
SpriteEditor.__index = SpriteEditor

local C = {
  bg        = { 0.10, 0.11, 0.13, 1.00 },
  bar       = { 0.13, 0.14, 0.17, 1.00 },
  header    = { 0.18, 0.19, 0.23, 1.00 },
  border    = { 0.26, 0.28, 0.34, 1.00 },
  accent    = { 0.95, 0.48, 0.19, 1.00 },
  blue      = { 0.30, 0.72, 1.00, 1.00 },
  cyan      = { 0.22, 0.92, 0.96, 1.00 },
  green     = { 0.26, 0.84, 0.46, 1.00 },
  amber     = { 1.00, 0.78, 0.34, 1.00 },
  text      = { 0.90, 0.92, 0.95, 1.00 },
  muted     = { 0.56, 0.60, 0.68, 1.00 },
}

local TOOLBAR_H = 30

function SpriteEditor.new(opts)
  opts = opts or {}
  local self = setmetatable({
    imagePath = nil,
    imageData = nil,
    image = nil,
    imgW = 0,
    imgH = 0,
    sprites = {},
    selectedIdx = 1,
    sliceMode = "silhouette", -- "silhouette" | "grid"
    editLayer = "rect",       -- "rect" | "pivot" | "collider"
    mergeGap = 6,
    gridCols = 4,
    gridRows = 4,
    zoom = 1.0,
    panX = 24,
    panY = 48,
    drag = nil,
    buttons = {},
    statusMsg = "Listo · Abre un PNG desde Project o pulsa Auto-Slice",
    lastExportPath = nil,
    vpW = 760,
    vpH = 440,
  }, SpriteEditor)

  local defaultPath = opts.imagePath or "assets/ruins/dungeon_props/sheet.png"
  if evol and evol.filesystem and evol.filesystem.getInfo and evol.filesystem.getInfo(defaultPath) then
    self:loadImage(defaultPath, true)
  end
  return self
end

function SpriteEditor:loadImage(path, autoSlice)
  if not (evol and evol.image and evol.graphics and evol.filesystem) then return false end
  if not evol.filesystem.getInfo(path) then return false end
  local okData, data = pcall(evol.image.newImageData, path)
  if not okData or not data then return false end
  local okImg, img = pcall(evol.graphics.newImage, data)
  if not okImg or not img then return false end

  self.imagePath = path
  self.imageData = data
  self.image = img
  self.imgW, self.imgH = data:getDimensions()
  self.sprites = {}
  self.selectedIdx = 1
  self:fitView()

  if autoSlice ~= false then
    self:autoSlice()
  else
    self.sprites = {
      {
        name = (path:match("([^/\\]+)%.") or "sprite") .. "_001",
        x = 0, y = 0, w = self.imgW, h = self.imgH,
        pivot = { x = math.floor(self.imgW * 0.5), y = math.floor(self.imgH * 0.9) },
        collider = { kind = "box", x = math.floor(self.imgW * 0.15), y = math.floor(self.imgH * 0.55), w = math.floor(self.imgW * 0.7), h = math.floor(self.imgH * 0.4) },
      }
    }
  end
  self.statusMsg = string.format("%s (%dx%d) · %d sprites", path:match("([^/\\]+)$") or path, self.imgW, self.imgH, #self.sprites)
  return true
end

function SpriteEditor:fitView()
  if self.imgW <= 0 or self.imgH <= 0 then return end
  local availW = math.max(120, self.vpW - 40)
  local availH = math.max(120, self.vpH - TOOLBAR_H - 40)
  self.zoom = math.min(2.5, math.max(0.15, math.min(availW / self.imgW, availH / self.imgH)))
  self.panX = math.floor((self.vpW - self.imgW * self.zoom) * 0.5)
  self.panY = TOOLBAR_H + math.floor((self.vpH - TOOLBAR_H - self.imgH * self.zoom) * 0.5)
end

function SpriteEditor:autoSlice()
  if not self.imageData then return 0 end
  local prefix = (self.imagePath and self.imagePath:match("([^/\\]+)%.") or "sprite")
  if self.sliceMode == "silhouette" then
    self.sprites = SpriteAtlas.sliceBySilhouette(self.imageData, {
      mergeGap = self.mergeGap,
      minSize = 8,
      prefix = prefix,
      fitToContent = true,
    })
  else
    self.sprites = SpriteAtlas.sliceByGrid(self.imageData, {
      cols = self.gridCols,
      rows = self.gridRows,
      prefix = prefix,
      skipEmpty = true,
      trimToContent = false,
    })
  end
  self.selectedIdx = math.min(math.max(1, self.selectedIdx), math.max(1, #self.sprites))
  self.statusMsg = string.format("Auto-Slice (%s): %d sprites detectados",
    self.sliceMode == "silhouette" and ("silueta gap=" .. self.mergeGap) or (self.gridCols .. "x" .. self.gridRows),
    #self.sprites)
  return #self.sprites
end

function SpriteEditor:fitSelectedToContent()
  local s = self:getSelected()
  if not (s and self.imageData) then return false end
  local fitted = SpriteAtlas.fitRectToContent(self.imageData, s, 0.05)
  if not fitted then return false end
  local dx, dy = fitted.x - s.x, fitted.y - s.y
  s.x, s.y, s.w, s.h = fitted.x, fitted.y, fitted.w, fitted.h
  s.pivot.x = math.max(0, math.min(s.w, s.pivot.x - dx))
  s.pivot.y = math.max(0, math.min(s.h, s.pivot.y - dy))
  s.collider.x = math.max(0, math.min(s.w - 4, s.collider.x - dx))
  s.collider.y = math.max(0, math.min(s.h - 4, s.collider.y - dy))
  s.collider.w = math.min(s.w - s.collider.x, s.collider.w)
  s.collider.h = math.min(s.h - s.collider.y, s.collider.h)
  self.statusMsg = string.format("Ajustado al contenido: %dx%d", s.w, s.h)
  return true
end

function SpriteEditor:deleteSelected()
  if #self.sprites == 0 then return false end
  table.remove(self.sprites, self.selectedIdx)
  self.selectedIdx = math.max(1, math.min(self.selectedIdx, #self.sprites))
  return true
end

function SpriteEditor:getSelected()
  return self.sprites[self.selectedIdx]
end

--- Crea un clip de animación listo para el Animator a partir de los sprites recortados.
function SpriteEditor:buildClip(clipName, fps, maxFrames)
  if not (self.image and #self.sprites > 0) then return nil end
  local quads, frames = {}, {}
  local startIdx = math.max(1, math.min(self.selectedIdx, #self.sprites))
  local limit = math.min(#self.sprites, startIdx + (maxFrames or 8) - 1)
  for i = startIdx, limit do
    local s = self.sprites[i]
    frames[#frames + 1] = s
    if evol and evol.graphics and evol.graphics.newQuad and self.imgW > 0 and self.imgH > 0 then
      quads[#quads + 1] = evol.graphics.newQuad(s.x, s.y, s.w, s.h, self.imgW, self.imgH)
    end
  end
  local base = (self.imagePath and self.imagePath:match("([^/\\]+)%.") or "clip")
  return {
    name = clipName or (base .. "_clip"),
    image = self.image,
    frames = frames,
    quads = quads,
    fps = fps or 8,
    time = 0,
  }
end

function SpriteEditor:exportAtlas(onLog)
  if #self.sprites == 0 then return false, "No hay sprites para exportar" end
  local baseName = (self.imagePath and self.imagePath:match("([^/\\]+)%.") or "spritesheet")
  local outDir = "evol_atlases"
  if evol and evol.filesystem and evol.filesystem.createDirectory then
    evol.filesystem.createDirectory(outDir)
  end
  local outPath = outDir .. "/" .. baseName .. ".atlas.json"
  local atlas = SpriteAtlas.fromManifest({
    format = "sprites-estudio-atlas",
    version = 1,
    image = self.imagePath or (baseName .. ".png"),
    width = self.imgW,
    height = self.imgH,
    sheet = baseName,
    mode = self.sliceMode == "silhouette" and "components" or "grid",
    sprites = self.sprites,
  }, self.image)
  local ok, savedOrErr = atlas:save(outPath)
  if ok then
    self.lastExportPath = savedOrErr or outPath
    self.statusMsg = "Exportado: " .. self.lastExportPath .. " (" .. #self.sprites .. " sprites)"
    if onLog then onLog("INFO", "SpriteEditor: exportado " .. self.lastExportPath .. " (formato sprites-estudio-atlas v1)") end
  else
    self.statusMsg = "Error al exportar: " .. tostring(savedOrErr)
    if onLog then onLog("ERROR", self.statusMsg) end
  end
  return ok, self.lastExportPath or outPath
end

function SpriteEditor:_screenToImg(sx, sy)
  return (sx - self.panX) / self.zoom, (sy - self.panY) / self.zoom
end

function SpriteEditor:_imgToScreen(ix, iy)
  return self.panX + ix * self.zoom, self.panY + iy * self.zoom
end

function SpriteEditor:_btn(g, id, x, y, w, h, label, active, onClick, accent)
  self.buttons[#self.buttons + 1] = { id = id, x = x, y = y, w = w, h = h, onClick = onClick }
  if active then
    local ac = accent or C.accent
    g.setColor(ac[1], ac[2], ac[3], 0.25)
    g.rectangle("fill", x, y, w, h, 3, 3)
    g.setColor(ac)
    g.rectangle("line", x, y, w, h, 3, 3)
    g.setColor(1, 0.96, 0.92, 1)
  else
    g.setColor(C.header)
    g.rectangle("fill", x, y, w, h, 3, 3)
    g.setColor(C.border)
    g.rectangle("line", x, y, w, h, 3, 3)
    g.setColor(C.text)
  end
  g.printf(label, x + 2, y + 4, w - 4, "center")
end

function SpriteEditor:draw(vpW, vpH, onLog)
  if not (evol and evol.graphics) then return end
  self.vpW = vpW or self.vpW
  self.vpH = vpH or self.vpH
  local g = evol.graphics
  self.buttons = {}

  -- Fondo oscuro con rejilla tipo tablero de ajedrez
  g.setColor(C.bg)
  g.rectangle("fill", 0, 0, self.vpW, self.vpH)

  -- Patrón checkerboard solo detrás del rectángulo de la imagen
  if self.image then
    local ix0, iy0 = self:_imgToScreen(0, 0)
    local iw, ih = self.imgW * self.zoom, self.imgH * self.zoom
    g.setColor(0.16, 0.17, 0.20, 1)
    g.rectangle("fill", ix0, iy0, iw, ih)
    g.setColor(0.21, 0.22, 0.26, 1)
    local tile = 16
    local cols = math.min(80, math.ceil(iw / tile))
    local rows = math.min(60, math.ceil(ih / tile))
    for r = 0, rows - 1 do
      for c = 0, cols - 1 do
        if (r + c) % 2 == 0 then
          local rx = ix0 + c * tile
          local ry = iy0 + r * tile
          g.rectangle("fill", rx, ry, math.min(tile, ix0 + iw - rx), math.min(tile, iy0 + ih - ry))
        end
      end
    end
    g.setColor(1, 1, 1, 1)
    g.draw(self.image, ix0, iy0, 0, self.zoom, self.zoom)
    g.setColor(C.border)
    g.setLineWidth(1)
    g.rectangle("line", ix0, iy0, iw, ih)
  end

  -- Dibujar todas las cajas de recorte, colliders y pivotes
  for i, s in ipairs(self.sprites) do
    local isSel = (i == self.selectedIdx)
    local sx, sy = self:_imgToScreen(s.x, s.y)
    local sw, sh = s.w * self.zoom, s.h * self.zoom

    -- Caja de recorte
    g.setColor(isSel and { C.accent[1], C.accent[2], C.accent[3], 0.14 } or { C.blue[1], C.blue[2], C.blue[3], 0.06 })
    g.rectangle("fill", sx, sy, sw, sh)
    g.setColor(isSel and C.accent or C.blue)
    g.setLineWidth(isSel and 2 or 1)
    g.rectangle("line", sx, sy, sw, sh)

    -- Caja de colisión 2D (verde)
    local col = s.collider
    if col and (isSel or self.editLayer == "collider") then
      local cx, cy = self:_imgToScreen(s.x + col.x, s.y + col.y)
      local cw, ch = col.w * self.zoom, col.h * self.zoom
      g.setColor(C.green[1], C.green[2], C.green[3], isSel and 0.22 or 0.10)
      g.rectangle("fill", cx, cy, cw, ch)
      g.setColor(C.green)
      g.setLineWidth(isSel and 1.5 or 1)
      g.rectangle("line", cx, cy, cw, ch)
      if isSel and self.editLayer == "collider" then
        g.rectangle("fill", cx + cw - 4, cy + ch - 4, 8, 8)
      end
    end

    -- Cruz de pivote (cian)
    if s.pivot and (isSel or self.editLayer == "pivot") then
      local px, py = self:_imgToScreen(s.x + s.pivot.x, s.y + s.pivot.y)
      g.setColor(C.cyan)
      g.setLineWidth(1.5)
      g.line(px - 6, py, px + 6, py)
      g.line(px, py - 6, px, py + 6)
      g.circle("line", px, py, 3.5)
    end

    -- Tirador de esquina para redimensionar recorte
    if isSel and self.editLayer == "rect" then
      g.setColor(C.amber)
      g.rectangle("fill", sx + sw - 4, sy + sh - 4, 8, 8)
    end

    if isSel and sw > 24 then
      g.setColor(0.08, 0.09, 0.11, 0.85)
      g.rectangle("fill", sx, sy - 16, math.min(130, math.max(60, sw)), 15, 2, 2)
      g.setColor(C.amber)
      g.print(s.name, sx + 4, sy - 15)
    end
  end

  -- === Barra superior de herramientas del Sprite Editor ===
  g.setColor(C.bar)
  g.rectangle("fill", 0, 0, self.vpW, TOOLBAR_H)
  g.setColor(C.border)
  g.line(0, TOOLBAR_H, self.vpW, TOOLBAR_H)

  local x = 8
  self:_btn(g, "se_sil", x, 4, 58, 22, "Silueta", self.sliceMode == "silhouette", function() self.sliceMode = "silhouette"; self:autoSlice() end, C.accent); x = x + 62
  self:_btn(g, "se_grd", x, 4, 72, 22, "Cuadrícula", self.sliceMode == "grid", function() self.sliceMode = "grid"; self:autoSlice() end, C.accent); x = x + 78

  -- Botón Auto-Slice + Fit
  self:_btn(g, "se_run", x, 4, 72, 22, "Auto-Slice", false, function() self:autoSlice() end); x = x + 76
  self:_btn(g, "se_fit", x, 4, 42, 22, "Fit", false, function() self:fitSelectedToContent() end); x = x + 48

  -- Selector de capa de edición: Recorte | Pivote | Collider
  self:_btn(g, "se_lrec", x, 4, 58, 22, "Recorte",  self.editLayer == "rect",     function() self.editLayer = "rect" end, C.accent); x = x + 62
  self:_btn(g, "se_lpiv", x, 4, 52, 22, "Pivote",   self.editLayer == "pivot",    function() self.editLayer = "pivot" end, C.cyan); x = x + 56
  self:_btn(g, "se_lcol", x, 4, 62, 22, "Collider", self.editLayer == "collider", function() self.editLayer = "collider" end, C.green); x = x + 68

  -- Zoom + Exportar a la derecha
  self:_btn(g, "se_zm",  self.vpW - 186, 4, 24, 22, "-", false, function() self.zoom = math.max(0.15, self.zoom * 0.8) end)
  self:_btn(g, "se_zp",  self.vpW - 158, 4, 24, 22, "+", false, function() self.zoom = math.min(6.0, self.zoom * 1.25) end)
  self:_btn(g, "se_z1",  self.vpW - 130, 4, 38, 22, "FitV", false, function() self:fitView() end)
  self:_btn(g, "se_exp", self.vpW - 88,  4, 82, 22, "Exportar", false, function() self:exportAtlas(onLog) end, C.green)

  -- Pie de estado dentro del visor
  g.setColor(0.08, 0.09, 0.11, 0.85)
  g.rectangle("fill", 0, self.vpH - 20, self.vpW, 20)
  g.setColor(C.muted)
  g.print(self.statusMsg .. string.format(" · Zoom: %d%%", math.floor(self.zoom * 100 + 0.5)), 8, self.vpH - 17)
end

function SpriteEditor:mousepressed(x, y, button)
  if button == 1 then
    for _, b in ipairs(self.buttons) do
      if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
        if b.onClick then b.onClick() end
        return true
      end
    end
  end
  if y < TOOLBAR_H then return true end
  if button == 2 or button == 3 then
    self.drag = { kind = "pan", sx = x, sy = y, ox = self.panX, oy = self.panY }
    return true
  end

  local ix, iy = self:_screenToImg(x, y)
  local sel = self:getSelected()

  -- 1. Si estamos editando Pivote o Collider dentro del sprite seleccionado
  if sel and self.editLayer == "pivot" and ix >= sel.x and ix <= sel.x + sel.w and iy >= sel.y and iy <= sel.y + sel.h then
    sel.pivot.x = math.floor(ix - sel.x + 0.5)
    sel.pivot.y = math.floor(iy - sel.y + 0.5)
    self.drag = { kind = "pivot", sprite = sel }
    return true
  elseif sel and self.editLayer == "collider" then
    local cx, cy = self:_imgToScreen(sel.x + sel.collider.x, sel.y + sel.collider.y)
    local cw, ch = sel.collider.w * self.zoom, sel.collider.h * self.zoom
    if math.abs(x - (cx + cw)) <= 9 and math.abs(y - (cy + ch)) <= 9 then
      self.drag = { kind = "resize_col", sprite = sel, sx = ix, sy = iy, ow = sel.collider.w, oh = sel.collider.h }
      return true
    elseif ix >= sel.x + sel.collider.x and ix <= sel.x + sel.collider.x + sel.collider.w
       and iy >= sel.y + sel.collider.y and iy <= sel.y + sel.collider.y + sel.collider.h then
      self.drag = { kind = "move_col", sprite = sel, sx = ix, sy = iy, ox = sel.collider.x, oy = sel.collider.y }
      return true
    end
  elseif sel and self.editLayer == "rect" then
    local sx, sy = self:_imgToScreen(sel.x + sel.w, sel.y + sel.h)
    if math.abs(x - sx) <= 9 and math.abs(y - sy) <= 9 then
      self.drag = { kind = "resize_rect", sprite = sel, sx = ix, sy = iy, ow = sel.w, oh = sel.h }
      return true
    end
  end

  -- 2. Seleccionar una caja por clic
  for i, s in ipairs(self.sprites) do
    if ix >= s.x and ix <= s.x + s.w and iy >= s.y and iy <= s.y + s.h then
      self.selectedIdx = i
      if self.editLayer == "rect" then
        self.drag = { kind = "move_rect", sprite = s, sx = ix, sy = iy, ox = s.x, oy = s.y }
      end
      return true
    end
  end
  return true
end

function SpriteEditor:mousemoved(x, y)
  if not self.drag then return false end
  local d = self.drag
  if d.kind == "pan" then
    self.panX = d.ox + (x - d.sx)
    self.panY = d.oy + (y - d.sy)
    return true
  end
  local ix, iy = self:_screenToImg(x, y)
  local s = d.sprite
  if d.kind == "move_rect" then
    s.x = math.max(0, math.min(self.imgW - s.w, math.floor(d.ox + (ix - d.sx) + 0.5)))
    s.y = math.max(0, math.min(self.imgH - s.h, math.floor(d.oy + (iy - d.sy) + 0.5)))
  elseif d.kind == "resize_rect" then
    s.w = math.max(4, math.min(self.imgW - s.x, math.floor(d.ow + (ix - d.sx) + 0.5)))
    s.h = math.max(4, math.min(self.imgH - s.y, math.floor(d.oh + (iy - d.sy) + 0.5)))
  elseif d.kind == "pivot" then
    s.pivot.x = math.max(0, math.min(s.w, math.floor(ix - s.x + 0.5)))
    s.pivot.y = math.max(0, math.min(s.h, math.floor(iy - s.y + 0.5)))
  elseif d.kind == "move_col" then
    s.collider.x = math.max(0, math.min(s.w - s.collider.w, math.floor(d.ox + (ix - d.sx) + 0.5)))
    s.collider.y = math.max(0, math.min(s.h - s.collider.h, math.floor(d.oy + (iy - d.sy) + 0.5)))
  elseif d.kind == "resize_col" then
    s.collider.w = math.max(4, math.min(s.w - s.collider.x, math.floor(d.ow + (ix - d.sx) + 0.5)))
    s.collider.h = math.max(4, math.min(s.h - s.collider.y, math.floor(d.oh + (iy - d.sy) + 0.5)))
  end
  return true
end

function SpriteEditor:mousereleased()
  self.drag = nil
  return false
end

function SpriteEditor:wheelmoved(dy)
  if dy == 0 then return false end
  self.zoom = math.min(6.0, math.max(0.15, self.zoom * (dy > 0 and 1.15 or 0.87)))
  return true
end

return SpriteEditor
