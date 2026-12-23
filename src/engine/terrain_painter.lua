-- Editor de pincel de terreno en vivo (F8) para EVOL Engine.
-- Permite pintar 6 capas PBR sobre el splatmap GPU, cambiar cualquier capa entre las
-- 28 texturas de TerrainLibrary con Tab, trazar Splines Catmull-Rom y guardar a disco.
local evol = require("src.engine.evol")
local TerrainLibrary = require("src.engine.terrain_library")

local TerrainPainter = {}
TerrainPainter.__index = TerrainPainter

local CHANNEL_COLORS = {
  { 0.72, 0.74, 0.78 }, -- 1: Piedra
  { 0.34, 0.84, 0.44 }, -- 2: Césped / Musgo
  { 0.56, 0.68, 0.74 }, -- 3: Adoquín
  { 0.78, 0.56, 0.36 }, -- 4: Tierra
  { 0.62, 0.58, 0.54 }, -- 5: Ruinas
  { 0.36, 0.84, 1.00 }, -- 6: Rúnica
}

function TerrainPainter.new(splat, opts)
  opts = opts or {}
  return setmetatable({
    splat = splat,
    active = false,
    channel = 2,
    radius = opts.radius or 96,
    strength = opts.strength or 0.62,
    splineMode = false,
    splinePoints = {},
    libIndex = 0,
    toast = nil,
    toastTimer = 0,
    font = nil,
    saveName = opts.saveName or "ruins_splatmap.png",
  }, TerrainPainter)
end

function TerrainPainter:toggle()
  self.active = not self.active
  self.splinePoints = {}
  return self.active
end

function TerrainPainter:setToast(msg)
  self.toast = msg
  self.toastTimer = 2.4
end

function TerrainPainter:update(dt, camera)
  if self.toastTimer > 0 then
    self.toastTimer = math.max(0, self.toastTimer - (dt or 0))
    if self.toastTimer == 0 then self.toast = nil end
  end
  if not self.active or not self.splat or not camera then return end
  if not self.splineMode and evol.mouse and evol.mouse.isDown(1) then
    local mx, my = evol.mouse.getPosition()
    local wx, wy = camera:toWorld(mx, my)
    self.splat:paintWorld(wx, wy, self.radius, self.channel, math.min(1, self.strength * (dt or 1/60) * 18))
  end
end

function TerrainPainter:mousepressed(x, y, button, camera)
  if not self.active or not self.splat or not camera then return false end
  if button == 1 then
    local wx, wy = camera:toWorld(x, y)
    if self.splineMode then
      self.splinePoints[#self.splinePoints + 1] = { wx, wy }
      self:setToast(string.format("Punto Spline #%d añadido (Enter para pintar)", #self.splinePoints))
    else
      self.splat:paintWorld(wx, wy, self.radius, self.channel, self.strength)
    end
    return true
  elseif button == 2 and self.splineMode and #self.splinePoints > 0 then
    self.splinePoints[#self.splinePoints] = nil
    return true
  end
  return true
end

function TerrainPainter:wheelmoved(dy)
  if not self.active then return false end
  self.radius = math.max(32, math.min(260, self.radius + dy * 14))
  return true
end

function TerrainPainter:keypressed(key)
  if key == "f8" then
    self:toggle()
    return true
  end
  if not self.active then return false end
  if key == "1" or key == "2" or key == "3" or key == "4" or key == "5" or key == "6" then
    local ch = tonumber(key)
    if ch <= (self.splat.layerCount or 6) then
      self.channel = ch
      self:setToast("Capa: " .. (self.splat.layerNames[self.channel] or key))
    end
    return true
  elseif key == "[" or key == "-" then
    self.radius = math.max(32, self.radius - 16)
    return true
  elseif key == "]" or key == "=" or key == "+" then
    self.radius = math.min(260, self.radius + 16)
    return true
  elseif key == "p" then
    self.splineMode = not self.splineMode
    self.splinePoints = {}
    self:setToast(self.splineMode and "Modo Spline activado: clic para trazar, Enter para aplicar" or "Modo Pincel libre")
    return true
  elseif (key == "return" or key == "kpenter") and self.splineMode then
    if #self.splinePoints >= 2 then
      self.splat:paintSpline(self.splinePoints, self.radius * 1.4, self.channel, math.max(0.75, self.strength), {
        edgeChannel = self.channel == 3 and 2 or nil,
      })
      self:setToast("Camino Spline horneado en el terreno")
      self.splinePoints = {}
    end
    return true
  elseif key == "backspace" and self.splineMode and #self.splinePoints > 0 then
    self.splinePoints[#self.splinePoints] = nil
    return true
  elseif key == "tab" then
    local catalog = TerrainLibrary.list()
    local step = (evol.keyboard and evol.keyboard.isDown("lshift", "rshift")) and -1 or 1
    self.libIndex = ((self.libIndex + step - 1) % #catalog) + 1
    local meta = catalog[self.libIndex]
    local mat = TerrainLibrary.load(meta.id)
    self.splat.textures[self.channel] = mat.texture
    self.splat.normals[self.channel] = mat.normal
    self.splat.layerNames[self.channel] = meta.name
    if self.splat.setLayerType then self.splat:setLayerType(self.channel, meta.flowType or "static") end
    self:setToast(string.format("Capa %d -> %s (%d/%d)", self.channel, meta.name, self.libIndex, #catalog))
    return true
  elseif key == "g" then
    local ok = self.splat:save(self.saveName)
    self:setToast(ok and ("Splatmap guardado: " .. self.saveName) or "Error al guardar splatmap")
    return true
  elseif key == "escape" then
    self.active = false
    self.splinePoints = {}
    return true
  end
  return false
end

function TerrainPainter:drawOverlay(camera)
  if not self.active or not self.splat or not camera then return end
  local g = evol.graphics
  if not self.font then self.font = g.newFont(12) end
  local col = CHANNEL_COLORS[self.channel] or { 1, 1, 1 }

  g.push("all")
  -- Retícula del pincel en pantalla
  if evol.mouse then
    local mx, my = evol.mouse.getPosition()
    local screenR = self.radius * (camera.zoom or 1)
    g.setColor(col[1], col[2], col[3], 0.16)
    g.circle("fill", mx, my, screenR)
    g.setLineWidth(2)
    g.setColor(col[1], col[2], col[3], 0.92)
    g.circle("line", mx, my, screenR)
  end

  -- Previsualización de curva Spline
  if self.splineMode and #self.splinePoints > 0 then
    g.setLineWidth(2.5)
    g.setColor(col[1], col[2], col[3], 0.9)
    for i = 1, #self.splinePoints do
      local sx, sy = camera:toScreen(self.splinePoints[i][1], self.splinePoints[i][2])
      g.circle("fill", sx, sy, 5)
      if i > 1 then
        local px, py = camera:toScreen(self.splinePoints[i - 1][1], self.splinePoints[i - 1][2])
        g.line(px, py, sx, sy)
      end
    end
  end

  -- Barra superior del Editor de Terreno (F8)
  local W = g.getWidth()
  local count = math.min(6, self.splat.layerCount or 6)
  local bw, bh = math.max(580, count * 106 + 24), 56
  local bx, by = math.floor((W - bw) * 0.5), 10
  g.setColor(0.03, 0.05, 0.09, 0.88)
  g.rectangle("fill", bx, by, bw, bh, 8, 8)
  g.setLineWidth(1.5)
  g.setColor(col[1], col[2], col[3], 0.85)
  g.rectangle("line", bx, by, bw, bh, 8, 8)

  g.setFont(self.font)
  local modeLabel = self.splineMode and "SPLINE (Clic: nodo · Enter: pintar)" or "PINCEL LIBRE (Arrastra clic izq.)"
  g.setColor(1, 0.96, 0.86, 1)
  g.printf(string.format("EDITOR DE TERRENO [F8]  ·  %s  ·  Radio: %dpx  ·  [Tab] Textura (%d)  [P] Spline  [G] Guardar",
    modeLabel, self.radius, #TerrainLibrary.list()), bx + 10, by + 8, bw - 20, "center")

  -- Selector visual de las 6 capas
  local names = self.splat.layerNames
  local slotW = math.floor((bw - 24) / count)
  for i = 1, count do
    local c = CHANNEL_COLORS[i] or { 0.8, 0.8, 0.8 }
    local sx = bx + 12 + (i - 1) * slotW
    local sy = by + 30
    g.setColor(c[1], c[2], c[3], i == self.channel and 0.92 or 0.25)
    g.rectangle("fill", sx, sy, slotW - 6, 20, 4, 4)
    g.setColor(i == self.channel and 0.04 or 0.88, i == self.channel and 0.06 or 0.90, i == self.channel and 0.10 or 0.96, 1)
    g.printf(string.format("[%d] %s", i, names[i] or i), sx, sy + 3, slotW - 6, "center")
  end

  if self.toast then
    g.setColor(0.03, 0.05, 0.09, 0.86)
    g.rectangle("fill", bx + 90, by + bh + 6, bw - 180, 24, 6, 6)
    g.setColor(0.55, 0.95, 1.0, 1)
    g.printf(self.toast, bx + 90, by + bh + 10, bw - 180, "center")
  end
  g.pop()
end

return TerrainPainter
