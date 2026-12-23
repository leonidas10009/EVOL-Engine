-- EVOL Engine — EVOL Studio UI (Interfaz Profesional de Motor estilo UE5 / Unity / Godot 4)
-- Arquitectura de 4 zonas con paleta Dark Slate + acento EVOL Orange (#F27A30):
--   1. Barra Superior (38 px): Logo, Play/Pausa/Paso, Terreno (F8), Shader Graph, Triggers, Profiler, G-Buffer, GI, Guardar/Cargar
--   2. Panel Izquierdo (Outliner, 225 px): Selector de Niveles (1-4) + Árbol de Luces y Zonas de la escena
--   3. Panel Derecho (Inspector, 245 px): Render/GI/Calidad, Buses de Audio (Master/Music/SFX) y propiedades del objeto seleccionado
--   4. Barra Inferior de Estado (24 px): FPS, ms, Draw Calls, coordenadas y estado
-- En modo juego se pliega a una píldora discreta (F10) para respetar el "Sacred Center" del viewport.

local evol = require("src.engine.evol")
local Profiler = require("src.engine.profiler")
local ShaderGraphEditor = require("src.engine.shader_graph_editor")
local SaveSystem = require("src.engine.save_system")
local Quality = require("src.engine.quality")

local StudioUI = {}
StudioUI.__index = StudioUI

local PAL = {
  bg      = { 0.075, 0.085, 0.115, 0.94 },
  panel   = { 0.095, 0.108, 0.145, 0.92 },
  card    = { 0.135, 0.152, 0.200, 0.95 },
  hover   = { 0.195, 0.220, 0.285, 0.98 },
  border  = { 0.220, 0.250, 0.320, 0.90 },
  accent  = { 0.949, 0.478, 0.188, 1.00 }, -- EVOL Orange #F27A30
  amber   = { 1.000, 0.740, 0.320, 1.00 },
  green   = { 0.260, 0.860, 0.520, 1.00 },
  text    = { 0.910, 0.935, 0.975, 1.00 },
  muted   = { 0.600, 0.655, 0.750, 1.00 },
}

local TOP_H = 38
local BOT_H = 24
local LEFT_W = 224
local RIGHT_W = 246

function StudioUI.new(app, opts)
  opts = opts or {}
  local iconImg = nil
  if evol and evol.filesystem and evol.filesystem.getInfo("assets/branding/evol-engine-icon.png") then
    local ok, im = pcall(evol.graphics.newImage, "assets/branding/evol-engine-icon.png")
    if ok then iconImg = im end
  end
  return setmetatable({
    app = app,
    open = opts.open == true,
    paused = false,
    stepOnce = false,
    showTriggers = false,
    showOutliner = true,
    showInspector = true,
    profiler = Profiler.new({ visible = false }),
    shaderEditor = ShaderGraphEditor.new({ active = false }),
    saveSystem = SaveSystem.new({ dir = "evol_quicksaves", schemaVersion = 1 }),
    selectedLightIdx = nil,
    buttons = {},
    hoverId = nil,
    icon = iconImg,
    fontTitle = nil,
    fontBody = nil,
    fontSmall = nil,
  }, StudioUI)
end

function StudioUI:toggle()
  self.open = not self.open
  if not self.open and self.shaderEditor then
    self.shaderEditor.active = false
  end
  return self.open
end

function StudioUI:shouldUpdateWorld()
  if not self.paused then return true end
  if self.stepOnce then
    self.stepOnce = false
    return true
  end
  return false
end

function StudioUI:update(dt)
  if self.shaderEditor and self.shaderEditor.active then
    self.shaderEditor:update(dt)
  end
end

function StudioUI:quickSave()
  local w = self.app and self.app.world
  if not w then return false end
  local payload = {
    levelId = w.levelId or "temple",
    x = w.feetX or 0,
    y = w.feetY or 0,
    hp = w.hp or 100,
    energy = w.lanternEnergy or 100,
    xp = w.xp or 0,
    level = w.level or 1,
  }
  local ok, err = self.saveSystem:save("quicksave", payload, { savedFrom = "EVOL Studio" })
  if self.app and self.app.setToast then
    self.app:setToast(ok and "Partida guardada (SaveSystem · quicksave)" or ("Error al guardar: " .. tostring(err)))
  end
  return ok
end

function StudioUI:quickLoad()
  local w = self.app and self.app.world
  if not w then return false end
  local data, err = self.saveSystem:load("quicksave")
  if not data then
    if self.app and self.app.setToast then
      self.app:setToast("No hay guardado rápido (" .. tostring(err) .. ")")
    end
    return false
  end
  if w.loadLevel and data.levelId and data.levelId ~= w.levelId then
    w:loadLevel(data.levelId)
  end
  if data.x and data.y and w.feetX then
    w.feetX, w.feetY = data.x, data.y
  end
  if data.hp then w.hp = data.hp end
  if data.energy then w.lanternEnergy = data.energy end
  if data.xp then w.xp = data.xp end
  if data.level then w.level = data.level end
  if self.app and self.app.setToast then
    self.app:setToast("Partida cargada (" .. tostring(data.levelId) .. ")")
  end
  return true
end

function StudioUI:_addButton(id, x, y, w, h, label, active, onClick, accentCol)
  self.buttons[#self.buttons + 1] = {
    id = id, x = x, y = y, w = w, h = h,
    label = label, active = active == true, onClick = onClick,
    accentCol = accentCol,
  }
end

function StudioUI:_drawButton(g, b)
  local isHover = (self.hoverId == b.id)
  if b.active then
    local ac = b.accentCol or PAL.accent
    g.setColor(ac[1], ac[2], ac[3], 0.28)
    g.rectangle("fill", b.x, b.y, b.w, b.h, 5, 5)
    g.setColor(ac[1], ac[2], ac[3], 0.95)
    g.setLineWidth(1.2)
    g.rectangle("line", b.x, b.y, b.w, b.h, 5, 5)
    g.setColor(1, 0.96, 0.90, 1)
  else
    g.setColor(isHover and PAL.hover or PAL.card)
    g.rectangle("fill", b.x, b.y, b.w, b.h, 5, 5)
    g.setColor(PAL.border)
    g.setLineWidth(1)
    g.rectangle("line", b.x, b.y, b.w, b.h, 5, 5)
    g.setColor(PAL.text)
  end
  g.printf(b.label, b.x + 2, b.y + math.floor((b.h - 13) * 0.5), b.w - 4, "center")
end

function StudioUI:_ensureFonts()
  if not self.fontTitle and evol and evol.graphics then
    self.fontTitle = evol.graphics.newFont(13)
    self.fontBody  = evol.graphics.newFont(11)
    self.fontSmall = evol.graphics.newFont(10)
  end
end

function StudioUI:draw(stats)
  if not (evol and evol.graphics) then return end
  self:_ensureFonts()
  local g = evol.graphics
  local W, H = g.getDimensions()
  local app = self.app
  local w = app and app.world
  self.buttons = {}

  -- Overlay de Triggers Debug (si está activo, visible incluso con Studio cerrado)
  if self.showTriggers and w and w.triggers and w.camera then
    w.triggers:drawDebug(w.camera)
  end

  -- Editor Visual de Shaders (pantalla completa debajo de la barra superior)
  if self.shaderEditor and self.shaderEditor.active then
    self.shaderEditor:draw()
  end

  g.push("all")
  g.setFont(self.fontBody)

  -- Modo colapsado: píldora discreta arriba al centro-izquierda para no tapar el juego
  if not self.open then
    local px, py, pw, ph = 188, 8, 126, 26
    self:_addButton("toggle_studio", px, py, pw, ph, "EVOL Studio [F10]", false, function() self:toggle() end)
    self:_drawButton(g, self.buttons[#self.buttons])
    if self.profiler and self.profiler.visible then
      self.profiler:drawOverlay(14, 44)
    end
    g.pop()
    return
  end

  -- === 1. BARRA SUPERIOR (38 px) ===
  g.setColor(PAL.bg)
  g.rectangle("fill", 0, 0, W, TOP_H)
  g.setColor(PAL.border)
  g.line(0, TOP_H, W, TOP_H)

  -- Logo + Marca
  if self.icon then
    g.setColor(1, 1, 1, 1)
    g.draw(self.icon, 10, 7, 0, 24 / self.icon:getWidth(), 24 / self.icon:getHeight())
  end
  g.setFont(self.fontTitle)
  g.setColor(PAL.amber)
  g.print("EVOL Studio", 40, 11)
  g.setFont(self.fontBody)

  local x = 136
  local function topBtn(id, label, width, active, fn, col)
    self:_addButton(id, x, 6, width, 26, label, active, fn, col)
    x = x + width + 6
  end

  -- Controles de Reproducción (Play / Pausa / Paso)
  topBtn("play_pause", self.paused and "> Play" or "|| Pausa", 68, self.paused, function()
    self.paused = not self.paused
  end, PAL.green)
  topBtn("step", ">| Paso", 60, false, function()
    self.paused = true
    self.stepOnce = true
  end)

  x = x + 8
  -- Herramientas del Motor
  local terrainOn = w and w.terrainPainter and w.terrainPainter.active
  topBtn("terrain", "Terreno F8", 78, terrainOn, function()
    if w and w.terrainPainter then w.terrainPainter:keypressed("f8") end
  end)
  topBtn("shader_graph", "Shader Graph", 92, self.shaderEditor.active, function()
    self.shaderEditor:toggle()
  end)
  topBtn("triggers", "Triggers", 68, self.showTriggers, function()
    self.showTriggers = not self.showTriggers
  end)
  topBtn("profiler", "Profiler", 64, self.profiler.visible, function()
    self.profiler:toggle()
  end)
  topBtn("gbuffer", "G-Buffer F2", 82, app and (app.view or 0) > 0, function()
    if app and app.keypressed then app:keypressed("f2") end
  end)
  topBtn("gi", "GI F7", 52, app and app.renderer and app.renderer.radiance ~= nil, function()
    if app and app.keypressed then app:keypressed("f7") end
  end)
  topBtn("save", "Guardar", 64, false, function() self:quickSave() end)
  topBtn("load", "Cargar", 58, false, function() self:quickLoad() end)

  -- Botón cerrar Studio a la derecha
  self:_addButton("close_studio", W - 96, 6, 86, 26, "Ocultar F10", false, function() self:toggle() end)

  -- === 2. PANEL IZQUIERDO: OUTLINER (solo si ShaderGraph no ocupa pantalla) ===
  if self.showOutliner and not self.shaderEditor.active then
    local py, ph = TOP_H, H - TOP_H - BOT_H
    g.setColor(PAL.panel)
    g.rectangle("fill", 0, py, LEFT_W, ph)
    g.setColor(PAL.border)
    g.line(LEFT_W, py, LEFT_W, py + ph)

    local cy = py + 10
    g.setFont(self.fontTitle)
    g.setColor(PAL.amber)
    g.print("NIVELES (THE LAST LANTERN)", 10, cy)
    g.setFont(self.fontBody)
    cy = cy + 22

    if w and w.loadLevel then
      local lvls = {
        { id = "temple", label = "1 · Templo Nocturno" },
        { id = "forest", label = "2 · Bosque (Niebla)" },
        { id = "snow",   label = "3 · Cumbres (Nieve)" },
        { id = "swamp",  label = "4 · Pantano (Lluvia)" },
      }
      for _, lv in ipairs(lvls) do
        self:_addButton("lvl_" .. lv.id, 10, cy, LEFT_W - 20, 24, lv.label, w.levelId == lv.id, function()
          w:loadLevel(lv.id)
        end)
        cy = cy + 28
      end
    end

    cy = cy + 8
    g.setFont(self.fontTitle)
    g.setColor(PAL.amber)
    g.print("OUTLINER · LUCES", 10, cy)
    g.setFont(self.fontBody)
    cy = cy + 22
    local lights = (w and w.lights) or {}
    local maxList = math.min(#lights, math.floor((py + ph - cy - 12) / 24))
    for i = 1, maxList do
      local l = lights[i]
      local lbl = string.format("#%d %s", i, (l.name or l.kind or "Luz"):sub(1, 20))
      self:_addButton("light_" .. i, 10, cy, LEFT_W - 20, 21, lbl, self.selectedLightIdx == i, function()
        self.selectedLightIdx = i
      end)
      cy = cy + 24
    end
  end

  -- === 3. PANEL DERECHO: INSPECTOR ===
  if self.showInspector and not self.shaderEditor.active then
    local rx, py, ph = W - RIGHT_W, TOP_H, H - TOP_H - BOT_H
    g.setColor(PAL.panel)
    g.rectangle("fill", rx, py, RIGHT_W, ph)
    g.setColor(PAL.border)
    g.line(rx, py, rx, py + ph)

    local cy = py + 10
    g.setFont(self.fontTitle)
    g.setColor(PAL.amber)
    g.print("INSPECTOR · MOTOR", rx + 12, cy)
    g.setFont(self.fontBody)
    cy = cy + 24

    -- Calidad
    local qual = (app and app.quality) or "media"
    g.setColor(PAL.muted)
    g.print("Calidad gráfica: " .. qual, rx + 12, cy)
    self:_addButton("qual_next", rx + RIGHT_W - 82, cy - 3, 70, 20, "Cambiar", false, function()
      if app and app.keypressed then app:keypressed("q") end
    end)
    cy = cy + 28

    -- Exposición HDR
    local exp = (w and w.frame and w.frame.exposure) or 1.24
    g.setColor(PAL.muted)
    g.print(string.format("Exposición HDR: %.2f", exp), rx + 12, cy)
    self:_addButton("exp_minus", rx + RIGHT_W - 72, cy - 3, 28, 20, "-", false, function()
      if w and w.frame then w.frame.exposure = math.max(0.5, (w.frame.exposure or 1.2) - 0.1) end
    end)
    self:_addButton("exp_plus", rx + RIGHT_W - 40, cy - 3, 28, 20, "+", false, function()
      if w and w.frame then w.frame.exposure = math.min(2.2, (w.frame.exposure or 1.2) + 0.1) end
    end)
    cy = cy + 32

    -- Buses de Audio
    g.setFont(self.fontTitle)
    g.setColor(PAL.amber)
    g.print("AUDIO · BUSES", rx + 12, cy)
    g.setFont(self.fontBody)
    cy = cy + 24
    local audio = app and app.audio
    if audio and audio.getBusVolume then
      for _, bus in ipairs({ { id = "master", label = "Master" }, { id = "music", label = "Música" }, { id = "sfx", label = "SFX" } }) do
        local vol = audio:getBusVolume(bus.id)
        local muted = audio.muted and audio.muted[bus.id]
        g.setColor(muted and PAL.muted or PAL.text)
        g.print(string.format("%s: %d%%", bus.label, math.floor(vol * 100 + 0.5)), rx + 12, cy)
        self:_addButton("aud_m_" .. bus.id, rx + RIGHT_W - 104, cy - 3, 26, 20, "-", false, function()
          audio:setBusVolume(bus.id, vol - 0.1)
        end)
        self:_addButton("aud_p_" .. bus.id, rx + RIGHT_W - 74, cy - 3, 26, 20, "+", false, function()
          audio:setBusVolume(bus.id, vol + 0.1)
        end)
        self:_addButton("aud_x_" .. bus.id, rx + RIGHT_W - 44, cy - 3, 32, 20, muted and "Off" or "On", not muted, function()
          audio:setBusMuted(bus.id, not muted)
        end, PAL.green)
        cy = cy + 26
      end
    end

    -- Luz seleccionada en Outliner
    cy = cy + 8
    g.setFont(self.fontTitle)
    g.setColor(PAL.amber)
    g.print("PROPIEDADES DE SELECCIÓN", rx + 12, cy)
    g.setFont(self.fontBody)
    cy = cy + 24
    local sel = (w and w.lights and self.selectedLightIdx) and w.lights[self.selectedLightIdx] or nil
    if sel then
      g.setColor(PAL.text)
      g.print(sel.name or sel.kind or "Luz", rx + 12, cy); cy = cy + 18
      g.setColor(PAL.muted)
      g.print(string.format("Pos: (%.0f, %.0f)", sel.x or 0, sel.y or 0), rx + 12, cy); cy = cy + 18
      g.print(string.format("Radio: %.0f px", sel.radius or 200), rx + 12, cy)
      self:_addButton("lrad_m", rx + RIGHT_W - 72, cy - 3, 28, 20, "-", false, function()
        sel.radius = math.max(40, (sel.radius or 200) - 30)
      end)
      self:_addButton("lrad_p", rx + RIGHT_W - 40, cy - 3, 28, 20, "+", false, function()
        sel.radius = math.min(800, (sel.radius or 200) + 30)
      end)
      cy = cy + 24
      g.setColor(PAL.muted)
      g.print(string.format("Intensidad: %.2f", sel.intensity or 1), rx + 12, cy)
      self:_addButton("lint_m", rx + RIGHT_W - 72, cy - 3, 28, 20, "-", false, function()
        sel.intensity = math.max(0.05, (sel.intensity or 1) - 0.15)
      end)
      self:_addButton("lint_p", rx + RIGHT_W - 40, cy - 3, 28, 20, "+", false, function()
        sel.intensity = math.min(3.0, (sel.intensity or 1) + 0.15)
      end)
    else
      g.setColor(PAL.muted)
      g.printf("Selecciona una luz en el Outliner para inspeccionar y ajustar sus propiedades en vivo.", rx + 12, cy, RIGHT_W - 24)
    end
  end

  -- Dibujar todos los botones registrados
  for _, b in ipairs(self.buttons) do
    self:_drawButton(g, b)
  end

  -- Profiler flotante sobre el viewport (esquina superior izquierda del viewport)
  if self.profiler and self.profiler.visible then
    self.profiler:drawOverlay(self.showOutliner and (LEFT_W + 12) or 14, TOP_H + 12)
  end

  -- === 4. BARRA INFERIOR DE ESTADO (24 px) ===
  g.setFont(self.fontSmall)
  g.setColor(PAL.bg)
  g.rectangle("fill", 0, H - BOT_H, W, BOT_H)
  g.setColor(PAL.border)
  g.line(0, H - BOT_H, W, H - BOT_H)
  g.setColor(PAL.muted)
  local fps = (app and app.fpsSmooth) or 0
  local ms = (app and app.msSmooth) or 0
  local dc = (stats and stats.drawCalls) or 0
  local lvl = (w and w.levelId) or "demo"
  local px = (w and w.feetX) or 0
  local py = (w and w.feetY) or 0
  g.print(string.format("EVOL Engine · Nivel: %s · Jugador: (%.0f, %.0f) · %.0f FPS (%.1f ms) · DrawCalls: %d · %s",
    lvl, px, py, fps, ms, dc, self.paused and "PAUSADO" or "EN EJECUCIÓN"), 12, H - BOT_H + 6)
  g.pop()
end

function StudioUI:mousepressed(x, y, button)
  if button == 1 then
    for _, b in ipairs(self.buttons) do
      if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
        if b.onClick then b.onClick() end
        return true
      end
    end
  end
  if self.shaderEditor and self.shaderEditor.active then
    return self.shaderEditor:mousepressed(x, y, button)
  end
  if self.open then
    local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
    if y <= TOP_H or y >= H - BOT_H then return true end
    if self.showOutliner and x <= LEFT_W then return true end
    if self.showInspector and x >= W - RIGHT_W then return true end
  end
  return false
end

function StudioUI:mousemoved(x, y)
  self.hoverId = nil
  for _, b in ipairs(self.buttons) do
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      self.hoverId = b.id
      break
    end
  end
  if self.shaderEditor and self.shaderEditor.active then
    return self.shaderEditor:mousemoved(x, y)
  end
  return false
end

function StudioUI:mousereleased(x, y, button)
  if self.shaderEditor and self.shaderEditor.active then
    return self.shaderEditor:mousereleased(x, y, button)
  end
  return false
end

function StudioUI:keypressed(key)
  if key == "f10" then
    self:toggle()
    return true
  end
  return false
end

return StudioUI
