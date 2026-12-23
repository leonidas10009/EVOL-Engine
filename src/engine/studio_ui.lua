-- EVOL Engine — EVOL Studio IDE (Interfaz Acoplada de 5 Paneles estilo Unity / Unreal / Godot 4)
-- Layout profesional de 5 zonas acopladas con divisores nítidos (#111318) y paleta Dark Pro (#1E2026 / #272A32):
--   1. Barra Superior (34 px): Logo EVOL, Menú rápido, Controles centrales Play/Pausa/Paso, Guardar/Cargar y Ocultar (F10)
--   2. Hierarchy (Izquierda superior, 230 px): Árbol colapsable real de la escena (Niveles, Jugador, Luces, Enemigos, Portales)
--   3. Viewport Central (# Scene | Game | Shader Graph): Barra vertical de herramientas vectoriales + barra superior de vista (2D, GI, G-Buffer, Terreno, Triggers)
--   4. Inspector (Derecha completa, 270 px): Cabecera de selección + secciones colapsables (Transform X/Y, Luz/Componente, Render PBR, Buses de Audio)
--   5. Dock Inferior (200 px):
--        - Izquierda: Project Browser (explorador real de carpetas/archivos del proyecto) | Console (logs en vivo)
--        - Derecha:   Animator (grafo visual de estados Entry -> Idle -> Locomotion -> Attack/Dash en vivo!) | Profiler (gráfica FPS/VRAM)

local evol = require("src.engine.evol")
local Profiler = require("src.engine.profiler")
local ShaderGraphEditor = require("src.engine.shader_graph_editor")
local SpriteEditor = require("src.engine.sprite_editor")
local SceneManager = require("src.engine.scene_manager")
local ViewProfiles = require("src.engine.view_profiles")
local ProjectTemplates = require("src.engine.project_templates")
local ViewLab = require("src.demo.view_lab")
local Canvas = require("src.engine.ui_canvas")
local SaveSystem = require("src.engine.save_system")

local StudioUI = {}
StudioUI.__index = StudioUI

local C = {
  divider   = { 0.06, 0.07, 0.09, 1.00 },
  bar       = { 0.11, 0.12, 0.15, 1.00 },
  panel     = { 0.145, 0.155, 0.185, 1.00 },
  panelDark = { 0.115, 0.125, 0.150, 1.00 },
  header    = { 0.175, 0.188, 0.225, 1.00 },
  tabActive = { 0.145, 0.155, 0.185, 1.00 },
  tabIdle   = { 0.105, 0.115, 0.140, 1.00 },
  rowHover  = { 0.21, 0.23, 0.28, 1.00 },
  rowSel    = { 0.18, 0.34, 0.56, 0.95 }, -- Azul selección IDE
  inputBg   = { 0.09, 0.10, 0.12, 1.00 },
  border    = { 0.24, 0.26, 0.31, 1.00 },
  accent    = { 0.95, 0.48, 0.19, 1.00 }, -- EVOL Orange
  amber     = { 1.00, 0.76, 0.34, 1.00 },
  green     = { 0.24, 0.78, 0.44, 1.00 },
  red       = { 0.90, 0.30, 0.26, 1.00 },
  blue      = { 0.32, 0.68, 1.00, 1.00 },
  cyan      = { 0.22, 0.92, 0.96, 1.00 },
  text      = { 0.88, 0.90, 0.94, 1.00 },
  muted     = { 0.56, 0.60, 0.68, 1.00 },
}

local TOP_H   = 34
local BOT_H   = 200
local STAT_H  = 22
local LEFT_W  = 230
local RIGHT_W = 268
local TAB_H   = 24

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
    showProfilesModal = opts.showProfiles == true,
    selectedProfileId = "topdown",
    activeProfileLab = nil,
    menuCanvas = nil,
    showMenuPreview = false,
    paused = false,
    stepOnce = false,
    showTriggers = false,
    showGrid = false,
    centerTab = opts.centerTab or "scene", -- "scene" | "game" | "shader" | "sprite"
    rightTab = "inspector",    -- "inspector" | "assistant"
    bottomLeftTab = "project", -- "project" | "console"
    bottomRightTab = "animator", -- "animator" | "profiler"
    projectFolder = "assets/biomes/forest/props",
    projectFilesCache = nil,
    thumbCache = {},
    selectedAsset = nil,
    placeAsset = nil,
    placedProps = {},
    animatorClips = {},
    activeClipIdx = 1,
    mouseX = 0,
    mouseY = 0,
    activeTool = "move",       -- "pan" | "move" | "terrain" | "triggers"
    selectedKind = "player",   -- "player" | "light" | "enemy" | "portal" | "prop"
    selectedIdx = 1,
    folded = { levels = false, lights = false, enemies = true, props = false, audio = false, render = false },
    profiler = Profiler.new({ visible = true }),
    shaderEditor = ShaderGraphEditor.new({ active = false }),
    spriteEditor = nil,
    sceneManager = SceneManager.new({
      buildScenes = {
        { name = "temple", title = "Templo Nocturno",  path = "scenes/temple.evol.json", enabled = true },
        { name = "forest", title = "Bosque (Niebla)",  path = "scenes/forest.evol.json", enabled = true },
        { name = "snow",   title = "Cumbres (Nieve)",  path = "scenes/snow.evol.json",   enabled = true },
        { name = "swamp",  title = "Pantano (Lluvia)", path = "scenes/swamp.evol.json",  enabled = true },
      },
    }),
    saveSystem = SaveSystem.new({ dir = "evol_quicksaves", schemaVersion = 1 }),
    logs = {
      { level = "INFO", msg = "EVOL Studio IDE inicializado (Backend LÖVE 11.5 + LuaJIT)" },
      { level = "INFO", msg = "Renderizador PBR HD-2D + JFA/SDF + Radiance Cascades activo" },
      { level = "INFO", msg = "EVOL Scripting API (C# -> Lua) y 34 integraciones MCP listas" },
    },
    buttons = {},
    hoverId = nil,
    icon = iconImg,
    fontBold = nil,
    fontBody = nil,
    fontSmall = nil,
  }, StudioUI)
end

function StudioUI:log(level, msg)
  self.logs[#self.logs + 1] = { level = level or "INFO", msg = tostring(msg) }
  if #self.logs > 40 then table.remove(self.logs, 1) end
end

function StudioUI:toggle()
  self.open = not self.open
  if not self.open then self.shaderEditor.active = false end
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
  if self.centerTab == "shader" and self.shaderEditor then
    self.shaderEditor.active = true
    self.shaderEditor:update(dt)
  elseif self.shaderEditor then
    self.shaderEditor.active = false
  end
  for _, clip in ipairs(self.animatorClips) do
    clip.time = (clip.time or 0) + (dt or 0)
  end
  if self.activeProfileLab and not self.paused then
    self.activeProfileLab:update(dt or (1 / 60))
  end
end

function StudioUI:openProfilePreview(profileId)
  if self.activeProfileLab and self.activeProfileLab.release then
    self.activeProfileLab:release()
  end
  self.selectedProfileId = profileId or self.selectedProfileId or "topdown"
  self.activeProfileLab = ViewLab.new({ profile = self.selectedProfileId, hud = false, audio = false })
  self.centerTab = "scene"
  self.showProfilesModal = false
  local prof = ViewProfiles.profiles[self.selectedProfileId]
  self:log("INFO", "Vista en vivo activa: " .. (prof and prof.name or self.selectedProfileId))
  return self.activeProfileLab
end

function StudioUI:closeProfilePreview()
  if self.activeProfileLab and self.activeProfileLab.release then
    self.activeProfileLab:release()
  end
  self.activeProfileLab = nil
  self:log("INFO", "Vista restaurada a escena principal")
end

function StudioUI:createAnimatorClipFromSpriteEditor()
  local se = self:_ensureSpriteEditor()
  local clip = se:buildClip(nil, 8, 8)
  if not clip then
    self:log("WARN", "Animator: no hay sprites recortados para crear un clip")
    return nil
  end
  self.animatorClips[#self.animatorClips + 1] = clip
  self.activeClipIdx = #self.animatorClips
  self.bottomRightTab = "animator"
  self:log("INFO", string.format("Animator: clip '%s' creado (%d frames @ %d FPS)", clip.name, #clip.frames, clip.fps))
  return clip
end

function StudioUI:startPlacingAsset(path)
  if not path then return false end
  self.placeAsset = path
  self.centerTab = "scene"
  self:log("INFO", "Escena: haz clic en # Scene para colocar " .. (path:match("([^/\\]+)$") or path))
  return true
end

function StudioUI:placePropAtScreen(sx, sy)
  if not self.placeAsset then return nil end
  local img = self:_getThumb(self.placeAsset)
  if not img then return nil end
  local w = self.app and self.app.world
  local wx, wy = sx, sy
  if w and w.camera and w.camera.toWorld then
    wx, wy = w.camera:toWorld(sx, sy)
  end
  local iw, ih = img:getDimensions()
  local prop = {
    name = (self.placeAsset:match("([^/\\]+)%.") or "prop") .. "_" .. (#self.placedProps + 1),
    path = self.placeAsset,
    image = img,
    x = wx, y = wy,
    scale = math.min(1.0, 96 / math.max(1, math.max(iw, ih))),
    pivotX = iw * 0.5,
    pivotY = ih * 0.9,
  }
  self.placedProps[#self.placedProps + 1] = prop
  self.selectedKind = "prop"
  self.selectedIdx = #self.placedProps
  self.placeAsset = nil
  self:log("INFO", string.format("Escena: colocado '%s' en (%.0f, %.0f)", prop.name, wx, wy))
  return prop
end

function StudioUI:quickSave()
  local w = self.app and self.app.world
  if not w then return false end
  local ok, err = self.saveSystem:save("quicksave", {
    levelId = w.levelId or "temple",
    x = w.feetX or 0, y = w.feetY or 0,
    hp = w.hp or 100, energy = w.lanternEnergy or 100,
    xp = w.xp or 0, level = w.level or 1,
  }, { savedFrom = "EVOL Studio" })
  self:log(ok and "INFO" or "ERROR", ok and "SaveSystem: guardado rápido en ranura 'quicksave'" or ("Error al guardar: " .. tostring(err)))
  if self.app and self.app.setToast then
    self.app:setToast(ok and "Partida guardada (quicksave)" or ("Error: " .. tostring(err)))
  end
  return ok
end

function StudioUI:quickLoad()
  local w = self.app and self.app.world
  if not w then return false end
  local data, err = self.saveSystem:load("quicksave")
  if not data then
    self:log("WARN", "SaveSystem: " .. tostring(err))
    if self.app and self.app.setToast then self.app:setToast("Sin guardado previo") end
    return false
  end
  if w.loadLevel and data.levelId and data.levelId ~= w.levelId then w:loadLevel(data.levelId) end
  if data.x and data.y and w.feetX then w.feetX, w.feetY = data.x, data.y end
  if data.hp then w.hp = data.hp end
  if data.energy then w.lanternEnergy = data.energy end
  if data.xp then w.xp = data.xp end
  if data.level then w.level = data.level end
  self:log("INFO", "SaveSystem: partida cargada (" .. tostring(data.levelId) .. ")")
  if self.app and self.app.setToast then self.app:setToast("Partida cargada") end
  return true
end

function StudioUI:_addBtn(id, x, y, w, h, onClick)
  self.buttons[#self.buttons + 1] = { id = id, x = x, y = y, w = w, h = h, onClick = onClick }
end

function StudioUI:_ensureFonts()
  if not self.fontBody and evol and evol.graphics then
    self.fontBold  = evol.graphics.newFont(12)
    self.fontBody  = evol.graphics.newFont(11)
    self.fontSmall = evol.graphics.newFont(10)
  end
end

-- === Iconos vectoriales limpios (sin depender de emojis ausentes en la fuente) ===
local function drawPlayIcon(g, cx, cy, col)
  g.setColor(col)
  g.polygon("fill", cx - 4, cy - 5, cx - 4, cy + 5, cx + 5, cy)
end

local function drawPauseIcon(g, cx, cy, col)
  g.setColor(col)
  g.rectangle("fill", cx - 4, cy - 5, 3, 10)
  g.rectangle("fill", cx + 1, cy - 5, 3, 10)
end

local function drawStepIcon(g, cx, cy, col)
  g.setColor(col)
  g.polygon("fill", cx - 5, cy - 5, cx - 5, cy + 5, cx + 2, cy)
  g.rectangle("fill", cx + 3, cy - 5, 2, 10)
end

local function drawMoveIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.5)
  g.line(cx - 6, cy, cx + 6, cy)
  g.line(cx, cy - 6, cx, cy + 6)
end

local function drawTab(self, g, id, x, y, w, label, active, onClick)
  self:_addBtn(id, x, y, w, TAB_H, onClick)
  local hover = (self.hoverId == id)
  g.setColor(active and C.tabActive or (hover and C.rowHover or C.tabIdle))
  g.rectangle("fill", x, y, w, TAB_H)
  if active then
    g.setColor(C.accent)
    g.rectangle("fill", x, y, w, 2)
  end
  g.setColor(C.divider)
  g.line(x + w, y, x + w, y + TAB_H)
  g.setColor(active and C.text or C.muted)
  g.printf(label, x + 4, y + 5, w - 8, "center")
end

local function drawChip(self, g, id, x, y, w, h, label, active, onClick, accentCol)
  self:_addBtn(id, x, y, w, h, onClick)
  local hover = (self.hoverId == id)
  if active then
    local ac = accentCol or C.accent
    g.setColor(ac[1], ac[2], ac[3], 0.24)
    g.rectangle("fill", x, y, w, h, 3, 3)
    g.setColor(ac)
    g.setLineWidth(1)
    g.rectangle("line", x, y, w, h, 3, 3)
    g.setColor(1, 0.96, 0.90, 1)
  else
    g.setColor(hover and C.rowHover or C.header)
    g.rectangle("fill", x, y, w, h, 3, 3)
    g.setColor(C.border)
    g.setLineWidth(1)
    g.rectangle("line", x, y, w, h, 3, 3)
    g.setColor(C.text)
  end
  g.printf(label, x + 2, y + math.floor((h - 12) * 0.5), w - 4, "center")
end

function StudioUI:_ensureSpriteEditor()
  if not self.spriteEditor then
    self.spriteEditor = SpriteEditor.new()
  end
  return self.spriteEditor
end

function StudioUI:_getThumb(path)
  if self.thumbCache[path] ~= nil then
    return self.thumbCache[path] or nil
  end
  if evol and evol.graphics and evol.filesystem and evol.filesystem.getInfo(path) then
    local ok, img = pcall(evol.graphics.newImage, path)
    if ok and img then
      self.thumbCache[path] = img
      return img
    end
  end
  self.thumbCache[path] = false
  return nil
end

function StudioUI:_listProjectFiles(folder)
  if self.projectFilesCache and self.projectFilesCache.folder == folder then
    return self.projectFilesCache.items
  end
  local items = {}
  if evol and evol.filesystem and evol.filesystem.getDirectoryItems then
    local ok, list = pcall(evol.filesystem.getDirectoryItems, folder)
    if ok and list then
      table.sort(list)
      for _, name in ipairs(list) do
        items[#items + 1] = name
      end
    end
  end
  self.projectFilesCache = { folder = folder, items = items }
  return items
end

-- === Dibujo Principal ===
function StudioUI:draw(stats)
  if not (evol and evol.graphics) then return end
  self:_ensureFonts()
  local g = evol.graphics
  local W, H = g.getDimensions()
  local app = self.app
  local w = app and app.world
  self.buttons = {}

  -- Overlay Triggers sobre el viewport
  if self.showTriggers and w and w.triggers and w.camera then
    w.triggers:drawDebug(w.camera)
  end

  g.push("all")
  g.setFont(self.fontBody)

  -- Modo colapsado (jugando): solo una píldora elegante arriba
  if not self.open then
    drawChip(self, g, "open_studio", 190, 8, 122, 24, "EVOL Studio [F10]", false, function() self:toggle() end)
    g.pop()
    return
  end

  local midH = H - TOP_H - BOT_H - STAT_H
  local vpX, vpY, vpW, vpH = LEFT_W, TOP_H, W - LEFT_W - RIGHT_W, midH

  -- Si estamos en pestaña Shader Graph o Sprite Editor, renderizarlos recortados en el viewport central
  if self.centerTab == "shader" and self.shaderEditor then
    g.setScissor(vpX, vpY + TAB_H, vpW, vpH - TAB_H)
    g.push()
    g.translate(vpX, vpY + TAB_H)
    self.shaderEditor:draw()
    g.pop()
    g.setScissor()
  elseif self.centerTab == "sprite" then
    local se = self:_ensureSpriteEditor()
    g.setScissor(vpX, vpY + TAB_H, vpW, vpH - TAB_H)
    g.push()
    g.translate(vpX, vpY + TAB_H)
    se:draw(vpW, vpH - TAB_H, function(lvl, msg) self:log(lvl, msg) end)
    g.pop()
    g.setScissor()
  elseif self.centerTab == "scene" and self.activeProfileLab then
    -- Renderizar en vivo la proyección del perfil de vista elegido dentro del viewport # Scene
    local lab = self.activeProfileLab
    g.push("all")
    g.setCanvas(lab.scene)
    g.origin()
    g.clear(0.05, 0.074, 0.115, 1)
    pcall(lab.drawScene, lab, g)
    g.setCanvas()
    g.pop()
    g.setScissor(vpX, vpY + TAB_H, vpW, vpH - TAB_H)
    g.setColor(0.04, 0.05, 0.08, 1)
    g.rectangle("fill", vpX, vpY + TAB_H, vpW, vpH - TAB_H)
    local lw, lh = lab.scene:getDimensions()
    local sc = math.min((vpW - 12) / math.max(1, lw), (vpH - TAB_H - 12) / math.max(1, lh))
    g.setColor(1, 1, 1, 1)
    g.draw(lab.scene, vpX + math.floor((vpW - lw * sc) * 0.5), vpY + TAB_H + math.floor((vpH - TAB_H - lh * sc) * 0.5), 0, sc, sc)
    g.setScissor()
  elseif self.showGrid and self.centerTab == "scene" then
    g.setScissor(vpX, vpY + TAB_H, vpW, vpH - TAB_H)
    g.setColor(1, 1, 1, 0.06)
    for gx = vpX, vpX + vpW, 32 do g.line(gx, vpY + TAB_H, gx, vpY + vpH) end
    for gy = vpY + TAB_H, vpY + vpH, 32 do g.line(vpX, gy, vpX + vpW, gy) end
    g.setScissor()
  end

  -- Dibujar props colocados desde Project Browser dentro de la vista Scene/Game
  if (self.centerTab == "scene" or self.centerTab == "game") and (#self.placedProps > 0 or self.placeAsset) then
    g.setScissor(vpX, vpY + TAB_H, vpW, vpH - TAB_H)
    for i, prop in ipairs(self.placedProps) do
      local sx, sy = prop.x, prop.y
      local zoom = 1
      if w and w.camera and w.camera.toScreen then
        sx, sy = w.camera:toScreen(prop.x, prop.y)
        zoom = w.camera.zoom or 1
      end
      g.setColor(1, 1, 1, 1)
      g.draw(prop.image, sx, sy, 0, prop.scale * zoom, prop.scale * zoom, prop.pivotX, prop.pivotY)
      if self.centerTab == "scene" and self.selectedKind == "prop" and self.selectedIdx == i then
        local pw = prop.image:getWidth() * prop.scale * zoom
        local ph = prop.image:getHeight() * prop.scale * zoom
        g.setColor(C.accent)
        g.setLineWidth(1.5)
        g.rectangle("line", sx - prop.pivotX * prop.scale * zoom, sy - prop.pivotY * prop.scale * zoom, pw, ph)
      end
    end
    if self.centerTab == "scene" and self.placeAsset then
      local ghost = self:_getThumb(self.placeAsset)
      if ghost then
        local iw, ih = ghost:getDimensions()
        local sc = math.min(1.0, 96 / math.max(1, math.max(iw, ih)))
        g.setColor(0.75, 0.95, 1.0, 0.65)
        g.draw(ghost, self.mouseX, self.mouseY, 0, sc, sc, iw * 0.5, ih * 0.9)
      end
    end
    g.setScissor()
  end

  -- === 1. BARRA SUPERIOR (34 px) ===
  g.setColor(C.bar)
  g.rectangle("fill", 0, 0, W, TOP_H)
  g.setColor(C.divider)
  g.line(0, TOP_H, W, TOP_H)

  if self.icon then
    g.setColor(1, 1, 1, 1)
    g.draw(self.icon, 8, 6, 0, 22 / self.icon:getWidth(), 22 / self.icon:getHeight())
  end
  g.setFont(self.fontBold)
  g.setColor(C.amber)
  g.print("EVOL Studio", 36, 9)
  g.setFont(self.fontBody)

  -- Controles centrales Play / Pausa / Paso (estilo Unity/UE5)
  local cx = math.floor(W * 0.5) - 52
  self:_addBtn("btn_play", cx, 5, 32, 24, function() self.paused = false end)
  g.setColor((not self.paused) and C.rowSel or C.header)
  g.rectangle("fill", cx, 5, 32, 24, 3, 3)
  drawPlayIcon(g, cx + 16, 17, (not self.paused) and C.green or C.text)

  self:_addBtn("btn_pause", cx + 36, 5, 32, 24, function() self.paused = not self.paused end)
  g.setColor(self.paused and C.rowSel or C.header)
  g.rectangle("fill", cx + 36, 5, 32, 24, 3, 3)
  drawPauseIcon(g, cx + 52, 17, self.paused and C.amber or C.text)

  self:_addBtn("btn_step", cx + 72, 5, 32, 24, function() self.paused = true; self.stepOnce = true end)
  g.setColor(C.header)
  g.rectangle("fill", cx + 72, 5, 32, 24, 3, 3)
  drawStepIcon(g, cx + 88, 17, C.text)

  -- Acciones rápidas derecha de la barra superior
  drawChip(self, g, "top_prof",  W - 320, 5, 72, 24, "Perfiles", self.showProfilesModal, function() self.showProfilesModal = not self.showProfilesModal end, C.blue)
  drawChip(self, g, "top_save",  W - 242, 5, 68, 24, "Guardar", false, function() self:quickSave() end)
  drawChip(self, g, "top_load",  W - 168, 5, 64, 24, "Cargar", false, function() self:quickLoad() end)
  drawChip(self, g, "top_close", W - 98,  5, 90, 24, "Salir [F10]", false, function() self:toggle() end)

  -- === 2. CABECERA DEL VIEWPORT CENTRAL (# Scene | Game | Shader Graph | Sprite Editor) ===
  g.setColor(C.bar)
  g.rectangle("fill", vpX, vpY, vpW, TAB_H)
  drawTab(self, g, "ctab_scene",  vpX,       vpY, 76,  "# Scene",       self.centerTab == "scene",  function() self.centerTab = "scene" end)
  drawTab(self, g, "ctab_game",   vpX + 76,  vpY, 64,  "Game",          self.centerTab == "game",   function() self.centerTab = "game" end)
  drawTab(self, g, "ctab_shader", vpX + 140, vpY, 98,  "Shader Graph",  self.centerTab == "shader", function() self.centerTab = "shader" end)
  drawTab(self, g, "ctab_sprite", vpX + 238, vpY, 98,  "Sprite Editor", self.centerTab == "sprite", function() self.centerTab = "sprite"; self:_ensureSpriteEditor() end)

  -- Controles contextuales del viewport (derecha de las pestañas)
  local vx = vpX + vpW - 280
  if self.activeProfileLab then
    drawChip(self, g, "vp_back_main", vx - 102, vpY + 3, 98, 18, "Volver Escena", false, function() self:closeProfilePreview() end, C.amber)
  end
  drawChip(self, g, "vp_grid", vx,       vpY + 3, 44, 18, "Grid",     self.showGrid,     function() self.showGrid = not self.showGrid end)
  drawChip(self, g, "vp_trig", vx + 48,  vpY + 3, 62, 18, "Triggers", self.showTriggers, function() self.showTriggers = not self.showTriggers end)
  drawChip(self, g, "vp_f2",   vx + 114, vpY + 3, 62, 18, "G-Buffer", app and (app.view or 0) > 0, function() if app then app:keypressed("f2") end end)
  drawChip(self, g, "vp_gi",   vx + 180, vpY + 3, 42, 18, "GI",       app and app.renderer and app.renderer.radiance ~= nil, function() if app then app:keypressed("f7") end end)
  local terrOn = w and w.terrainPainter and w.terrainPainter.active
  drawChip(self, g, "vp_f8",   vx + 226, vpY + 3, 50, 18, "F8",       terrOn, function() if w and w.terrainPainter then w.terrainPainter:keypressed("f8") end end)

  -- Barra vertical flotante de herramientas dentro de Scene View (exacto a Unity/Blender)
  if self.centerTab == "scene" then
    local tx, ty = vpX + 10, vpY + TAB_H + 10
    g.setColor(0.10, 0.11, 0.14, 0.90)
    g.rectangle("fill", tx, ty, 30, 114, 4, 4)
    g.setColor(C.border)
    g.rectangle("line", tx, ty, 30, 114, 4, 4)
    local tools = {
      { id = "move",     label = "+",  fn = function() self.activeTool = "move" end },
      { id = "terrain",  label = "F8", fn = function() self.activeTool = "terrain"; if w and w.terrainPainter then w.terrainPainter:keypressed("f8") end end },
      { id = "triggers", label = "TZ", fn = function() self.activeTool = "triggers"; self.showTriggers = not self.showTriggers end },
      { id = "shader",   label = "SG", fn = function() self.centerTab = "shader" end },
    }
    for i, tl in ipairs(tools) do
      local by = ty + 4 + (i - 1) * 27
      local isOn = (self.activeTool == tl.id) or (tl.id == "terrain" and terrOn) or (tl.id == "triggers" and self.showTriggers)
      self:_addBtn("vtool_" .. tl.id, tx + 3, by, 24, 24, tl.fn)
      g.setColor(isOn and C.rowSel or C.header)
      g.rectangle("fill", tx + 3, by, 24, 24, 3, 3)
      if tl.id == "move" then
        drawMoveIcon(g, tx + 15, by + 12, C.text)
      else
        g.setFont(self.fontSmall)
        g.setColor(C.text)
        g.printf(tl.label, tx + 3, by + 6, 24, "center")
        g.setFont(self.fontBody)
      end
    end
  end

  -- === 3. PANEL IZQUIERDO SUPERIOR: HIERARCHY (230 px) ===
  g.setColor(C.panel)
  g.rectangle("fill", 0, TOP_H, LEFT_W, midH)
  g.setColor(C.bar)
  g.rectangle("fill", 0, TOP_H, LEFT_W, TAB_H)
  drawTab(self, g, "tab_hier", 0, TOP_H, 102, "Hierarchy", true, function() end)

  local hy = TOP_H + TAB_H + 6
  local function drawTreeRow(id, indent, label, selected, dotCol, onClick)
    if hy > TOP_H + midH - 20 then return end
    self:_addBtn(id, 2, hy, LEFT_W - 4, 19, onClick)
    local hover = (self.hoverId == id)
    if selected then
      g.setColor(C.rowSel)
      g.rectangle("fill", 2, hy, LEFT_W - 4, 19)
    elseif hover then
      g.setColor(C.rowHover)
      g.rectangle("fill", 2, hy, LEFT_W - 4, 19)
    end
    if dotCol then
      g.setColor(dotCol)
      g.circle("fill", 12 + indent, hy + 9.5, 3.2)
    end
    g.setColor(selected and { 1, 1, 1, 1 } or C.text)
    g.print(label, 20 + indent, hy + 3)
    hy = hy + 20
  end

  -- Nodo raíz de la Escena (Niveles)
  drawTreeRow("fold_lvls", 0, (self.folded.levels and "> " or "v ") .. "Niveles (4)", false, C.accent, function()
    self.folded.levels = not self.folded.levels
  end)
  if not self.folded.levels and w and w.loadLevel then
    for _, lv in ipairs({
      { id = "temple", n = "1 · Templo Nocturno" },
      { id = "forest", n = "2 · Bosque (Niebla)" },
      { id = "snow",   n = "3 · Cumbres (Nieve)" },
      { id = "swamp",  n = "4 · Pantano (Lluvia)" },
    }) do
      drawTreeRow("hlvl_" .. lv.id, 14, lv.n, w.levelId == lv.id, C.amber, function() w:loadLevel(lv.id) end)
    end
  end

  -- Jugador
  drawTreeRow("h_player", 0, "Lumen (Player)", self.selectedKind == "player", C.green, function()
    self.selectedKind = "player"; self.selectedIdx = 1
  end)

  -- Luces
  local lights = (w and w.lights) or {}
  drawTreeRow("fold_lights", 0, (self.folded.lights and "> " or "v ") .. "Luces (" .. #lights .. ")", false, C.amber, function()
    self.folded.lights = not self.folded.lights
  end)
  if not self.folded.lights then
    for i = 1, math.min(#lights, 10) do
      local l = lights[i]
      drawTreeRow("hlight_" .. i, 14, (l.name or ("Luz " .. i)):sub(1, 22), self.selectedKind == "light" and self.selectedIdx == i, C.amber, function()
        self.selectedKind = "light"; self.selectedIdx = i
      end)
    end
  end

  -- Enemigos
  local enemies = (w and w.enemies) or {}
  drawTreeRow("fold_enemies", 0, (self.folded.enemies and "> " or "v ") .. "Enemigos (" .. #enemies .. ")", false, C.red, function()
    self.folded.enemies = not self.folded.enemies
  end)
  if not self.folded.enemies then
    for i = 1, math.min(#enemies, 8) do
      local e = enemies[i]
      drawTreeRow("henemy_" .. i, 14, (e.kind or "Enemigo") .. " #" .. i, self.selectedKind == "enemy" and self.selectedIdx == i, C.red, function()
        self.selectedKind = "enemy"; self.selectedIdx = i
      end)
    end
  end

  -- Props colocados desde Project Browser
  if #self.placedProps > 0 then
    drawTreeRow("fold_props", 0, (self.folded.props and "> " or "v ") .. "Props (" .. #self.placedProps .. ")", false, C.cyan, function()
      self.folded.props = not self.folded.props
    end)
    if not self.folded.props then
      for i, prop in ipairs(self.placedProps) do
        drawTreeRow("hprop_" .. i, 14, prop.name:sub(1, 22), self.selectedKind == "prop" and self.selectedIdx == i, C.cyan, function()
          self.selectedKind = "prop"; self.selectedIdx = i
        end)
      end
    end
  end

  -- === 4. PANEL DERECHO: INSPECTOR | ESCENAS | ASISTENTE (altura completa sobre Status Bar) ===
  local rx = W - RIGHT_W
  local rH = H - TOP_H - STAT_H
  g.setColor(C.panel)
  g.rectangle("fill", rx, TOP_H, RIGHT_W, rH)
  g.setColor(C.bar)
  g.rectangle("fill", rx, TOP_H, RIGHT_W, TAB_H)
  drawTab(self, g, "tab_insp", rx,       TOP_H, 86,  "Inspector", self.rightTab == "inspector", function() self.rightTab = "inspector" end)
  drawTab(self, g, "tab_scn",  rx + 86,  TOP_H, 78,  "Escenas",   self.rightTab == "scenes",    function() self.rightTab = "scenes" end)
  drawTab(self, g, "tab_asst", rx + 164, TOP_H, 104, "Asistente", self.rightTab == "assistant", function() self.rightTab = "assistant" end)

  local iy = TOP_H + TAB_H + 8
  local function sectionHeader(id, title, isFolded, onToggle)
    self:_addBtn(id, rx + 2, iy, RIGHT_W - 4, 21, onToggle)
    g.setColor(C.header)
    g.rectangle("fill", rx + 2, iy, RIGHT_W - 4, 21)
    g.setColor(C.amber)
    g.setFont(self.fontBold)
    g.print((isFolded and "> " or "v ") .. title, rx + 10, iy + 3)
    g.setFont(self.fontBody)
    iy = iy + 26
  end

  if self.rightTab == "scenes" then
    local sm = self.sceneManager
    g.setColor(C.inputBg)
    g.rectangle("fill", rx + 10, iy, RIGHT_W - 20, 38, 4, 4)
    g.setColor(C.green)
    g.rectangle("fill", rx + 10, iy, 4, 38, 2, 2)
    g.setFont(self.fontBold)
    g.setColor(C.text)
    g.print("Orden de Inicio (Build)", rx + 20, iy + 5)
    g.setFont(self.fontSmall)
    local firstSc = sm:getStartScene()
    g.setColor(C.muted)
    g.print("Inicial #0: " .. (firstSc and firstSc.title or "Ninguna"), rx + 20, iy + 21)
    g.setFont(self.fontBody)
    iy = iy + 46

    sectionHeader("sec_scn_list", "Escenas del Proyecto (" .. #sm.buildScenes .. ")", false, function() end)
    for i, sc in ipairs(sm.buildScenes) do
      if iy > H - STAT_H - 96 then break end
      local isStart = (sc == firstSc)
      g.setColor(isStart and { 0.14, 0.24, 0.18, 0.95 } or C.inputBg)
      g.rectangle("fill", rx + 8, iy, RIGHT_W - 16, 26, 3, 3)
      g.setFont(self.fontSmall)
      g.setColor(isStart and C.green or C.amber)
      g.print("#" .. (i - 1), rx + 13, iy + 7)
      g.setColor(sc.enabled and C.text or C.muted)
      g.print(sc.title:sub(1, 14), rx + 34, iy + 7)
      g.setFont(self.fontBody)
      drawChip(self, g, "sc_up_" .. i, rx + RIGHT_W - 118, iy + 3, 20, 20, "^", false, function() sm:moveScene(i, -1) end)
      drawChip(self, g, "sc_dn_" .. i, rx + RIGHT_W - 95,  iy + 3, 20, 20, "v", false, function() sm:moveScene(i, 1) end)
      drawChip(self, g, "sc_en_" .. i, rx + RIGHT_W - 72,  iy + 3, 30, 20, sc.enabled and "On" or "Off", sc.enabled, function() sm:setSceneEnabled(i, not sc.enabled) end, C.green)
      drawChip(self, g, "sc_go_" .. i, rx + RIGHT_W - 39,  iy + 3, 28, 20, "Ir", false, function()
        if w and w.loadLevel then w:loadLevel(sc.name) end
        self:log("INFO", "Escenas: cargada #" .. (i - 1) .. " (" .. sc.title .. ")")
      end, C.blue)
      iy = iy + 30
    end

    iy = iy + 6
    drawChip(self, g, "sc_add", rx + 10,  iy, 120, 24, "+ Nueva Escena", false, function()
      local idx = #sm.buildScenes + 1
      sm:addBuildScene({ name = "escena_" .. idx, title = "Escena " .. idx, enabled = true })
      self:log("INFO", "Escenas: añadida Escena " .. idx)
    end, C.blue)
    drawChip(self, g, "sc_run0", rx + 136, iy, 122, 24, "Iniciar desde #0", false, function()
      local stSc = sm:getStartScene()
      if stSc and w and w.loadLevel then w:loadLevel(stSc.name) end
      self:log("INFO", "Escenas: iniciado desde #0 -> " .. (stSc and stSc.title or "?"))
    end, C.green)
    iy = iy + 30
    drawChip(self, g, "sc_save", rx + 10, iy, RIGHT_W - 20, 24, "Guardar Orden (evol.project.json)", false, function()
      local ok, p = sm:saveBuildSettings("evol.project.json")
      self:log(ok and "INFO" or "ERROR", ok and ("Escenas: guardado orden en " .. tostring(p)) or ("Error: " .. tostring(p)))
    end, C.amber)
  elseif self.rightTab == "assistant" then
    g.setColor(C.inputBg)
    g.rectangle("fill", rx + 10, iy, RIGHT_W - 20, 44, 4, 4)
    g.setColor(C.blue)
    g.rectangle("fill", rx + 10, iy, 4, 44, 2, 2)
    g.setFont(self.fontBold)
    g.setColor(C.text)
    g.print("EVOL MCP · 34 Integraciones", rx + 20, iy + 6)
    g.setFont(self.fontSmall)
    g.setColor(C.muted)
    g.print("C# -> Lua · Shader Graph · NavGrid · PBR", rx + 20, iy + 24)
    g.setFont(self.fontBody)
    iy = iy + 54

    sectionHeader("sec_mcp_act", "Acciones Rápidas", false, function() end)
    drawChip(self, g, "mcp_sg",   rx + 10, iy, RIGHT_W - 20, 24, "Abrir Shader Graph Visual", self.centerTab == "shader", function()
      self.centerTab = "shader"; self:log("INFO", "Asistente: Shader Graph abierto en viewport")
    end, C.blue)
    iy = iy + 30
    drawChip(self, g, "mcp_prof", rx + 10, iy, RIGHT_W - 20, 24, "Mostrar Profiler de Fotogramas", self.bottomRightTab == "profiler", function()
      self.bottomRightTab = "profiler"; self:log("INFO", "Asistente: Profiler activo en dock inferior")
    end, C.green)
    iy = iy + 30
    drawChip(self, g, "mcp_trig", rx + 10, iy, RIGHT_W - 20, 24, "Alternar Volúmenes TriggerZone", self.showTriggers, function()
      self.showTriggers = not self.showTriggers; self:log("INFO", "Asistente: Triggers " .. (self.showTriggers and "visibles" or "ocultos"))
    end, C.amber)
    iy = iy + 30
    drawChip(self, g, "mcp_save", rx + 10, iy, RIGHT_W - 20, 24, "Guardar Instantánea (SaveSystem)", false, function()
      self:quickSave()
    end)
    iy = iy + 30
    drawChip(self, g, "mcp_clr",  rx + 10, iy, RIGHT_W - 20, 24, "Limpiar Consola de Logs", false, function()
      self.logs = { { level = "INFO", msg = "Consola limpiada desde Asistente MCP" } }
      self.bottomLeftTab = "console"
    end)
    iy = iy + 38

    sectionHeader("sec_mcp_st", "Estado de Subsistemas", false, function() end)
    g.setFont(self.fontSmall)
    for _, st in ipairs({
      { k = "Render PBR + GI", v = "Activo", c = C.green },
      { k = "Scripting C#->Lua", v = "Listo", c = C.green },
      { k = "Animator 2D", v = "En vivo", c = C.amber },
      { k = "Audio Buses", v = "4 buses", c = C.blue },
      { k = "SaveSystem FNV-1a", v = "Verificado", c = C.green },
    }) do
      g.setColor(C.muted); g.print(st.k, rx + 12, iy)
      g.setColor(st.c);    g.printf(st.v, rx + 12, iy, RIGHT_W - 24, "right")
      iy = iy + 18
    end
    g.setFont(self.fontBody)
  elseif self.centerTab == "sprite" then
    -- Inspector contextual del Sprite Editor (Recorte, Pivote, Collider 2D y Slicer)
    local se = self:_ensureSpriteEditor()
    local sp = se:getSelected()
    g.setColor(C.inputBg)
    g.rectangle("fill", rx + 10, iy, RIGHT_W - 20, 24, 3, 3)
    g.setColor(C.cyan)
    g.rectangle("fill", rx + 10, iy, 4, 24, 2, 2)
    g.setFont(self.fontBold)
    g.setColor(C.text)
    g.print(sp and sp.name or "Sin sprite seleccionado", rx + 20, iy + 5)
    g.setFont(self.fontBody)
    iy = iy + 32

    if sp then
      sectionHeader("sec_sp_rect", "Recorte (Rect)", false, function() end)
      g.setColor(C.muted); g.print(string.format("X: %d   Y: %d", sp.x, sp.y), rx + 12, iy)
      iy = iy + 18
      g.print(string.format("W: %d px   H: %d px", sp.w, sp.h), rx + 12, iy)
      iy = iy + 24

      sectionHeader("sec_sp_piv", "Pivote (Cian)", false, function() end)
      g.setColor(C.cyan); g.print(string.format("Pivote: (%d, %d)", sp.pivot.x, sp.pivot.y), rx + 12, iy + 2)
      iy = iy + 22
      drawChip(self, g, "sp_pc", rx + 10,  iy, 76, 20, "Centro", false, function()
        sp.pivot.x, sp.pivot.y = math.floor(sp.w * 0.5), math.floor(sp.h * 0.5)
      end, C.cyan)
      drawChip(self, g, "sp_pf", rx + 92,  iy, 76, 20, "Pies", false, function()
        sp.pivot.x, sp.pivot.y = math.floor(sp.w * 0.5), math.floor(sp.h * 0.92)
      end, C.cyan)
      drawChip(self, g, "sp_pt", rx + 174, iy, 82, 20, "Editar", se.editLayer == "pivot", function()
        se.editLayer = "pivot"
      end, C.cyan)
      iy = iy + 28

      sectionHeader("sec_sp_col", "Collider 2D (Verde)", false, function() end)
      g.setColor(C.green)
      g.print(string.format("Box: %d,%d · %dx%d", sp.collider.x, sp.collider.y, sp.collider.w, sp.collider.h), rx + 12, iy + 2)
      iy = iy + 22
      drawChip(self, g, "sp_cf", rx + 10,  iy, 82, 20, "Completo", false, function()
        sp.collider.x, sp.collider.y, sp.collider.w, sp.collider.h = 0, 0, sp.w, sp.h
      end, C.green)
      drawChip(self, g, "sp_cb", rx + 98,  iy, 74, 20, "Base", false, function()
        sp.collider.x, sp.collider.y = math.floor(sp.w * 0.15), math.floor(sp.h * 0.55)
        sp.collider.w, sp.collider.h = math.max(4, math.floor(sp.w * 0.7)), math.max(4, math.floor(sp.h * 0.42))
      end, C.green)
      drawChip(self, g, "sp_ce", rx + 178, iy, 78, 20, "Editar", se.editLayer == "collider", function()
        se.editLayer = "collider"
      end, C.green)
      iy = iy + 28
    end

    sectionHeader("sec_sp_sl", "Slicer (Sprites Estudio)", false, function() end)
    g.setColor(C.muted); g.print("Fusión (mergeGap): " .. se.mergeGap .. " px", rx + 12, iy + 3)
    drawChip(self, g, "sp_gm", rx + RIGHT_W - 72, iy, 28, 20, "-", false, function() se.mergeGap = math.max(0, se.mergeGap - 2); se:autoSlice() end)
    drawChip(self, g, "sp_gp", rx + RIGHT_W - 40, iy, 28, 20, "+", false, function() se.mergeGap = math.min(64, se.mergeGap + 2); se:autoSlice() end)
    iy = iy + 26
    g.setColor(C.muted); g.print(string.format("Cuadrícula: %dx%d", se.gridCols, se.gridRows), rx + 12, iy + 3)
    drawChip(self, g, "sp_cm", rx + RIGHT_W - 72, iy, 28, 20, "-", false, function() se.gridCols = math.max(1, se.gridCols - 1); se.gridRows = se.gridCols; if se.sliceMode == "grid" then se:autoSlice() end end)
    drawChip(self, g, "sp_cp", rx + RIGHT_W - 40, iy, 28, 20, "+", false, function() se.gridCols = math.min(16, se.gridCols + 1); se.gridRows = se.gridCols; if se.sliceMode == "grid" then se:autoSlice() end end)
    iy = iy + 28
    drawChip(self, g, "sp_del", rx + 10,  iy, 118, 24, "Eliminar Caja", false, function() se:deleteSelected() end, C.red)
    drawChip(self, g, "sp_sav", rx + 134, iy, 122, 24, "Exportar Atlas", false, function() se:exportAtlas(function(l, m) self:log(l, m) end) end, C.green)
    iy = iy + 30
    drawChip(self, g, "sp_clip", rx + 10, iy, RIGHT_W - 20, 24, "Crear Clip -> Animator", false, function()
      self:createAnimatorClipFromSpriteEditor()
    end, C.blue)
    iy = iy + 30
    drawChip(self, g, "sp_place", rx + 10, iy, RIGHT_W - 20, 24, "Colocar en # Scene", false, function()
      self:startPlacingAsset(se.imagePath)
    end, C.amber)
  else
  -- Cabecera de objeto seleccionado
  local selTitle, selX, selY, selObj = "Lumen (Player)", (w and w.feetX) or 0, (w and w.feetY) or 0, nil
  if self.selectedKind == "light" and lights[self.selectedIdx] then
    selObj = lights[self.selectedIdx]
    selTitle = selObj.name or ("Luz #" .. self.selectedIdx)
    selX, selY = selObj.x or 0, selObj.y or 0
  elseif self.selectedKind == "enemy" and enemies[self.selectedIdx] then
    selObj = enemies[self.selectedIdx]
    selTitle = (selObj.kind or "Enemigo") .. " #" .. self.selectedIdx
    selX, selY = selObj.x or 0, selObj.y or 0
  elseif self.selectedKind == "prop" and self.placedProps[self.selectedIdx] then
    selObj = self.placedProps[self.selectedIdx]
    selTitle = selObj.name
    selX, selY = selObj.x or 0, selObj.y or 0
  end

  g.setColor(C.inputBg)
  g.rectangle("fill", rx + 10, iy, RIGHT_W - 20, 24, 3, 3)
  g.setColor(C.accent)
  g.rectangle("fill", rx + 10, iy, 4, 24, 2, 2)
  g.setFont(self.fontBold)
  g.setColor(C.text)
  g.print(selTitle, rx + 20, iy + 5)
  g.setFont(self.fontBody)
  iy = iy + 32

  -- Sección Transform (X rojo, Y verde)
  sectionHeader("sec_tr", "Transform", false, function() end)
  g.setColor(C.red);   g.print("X", rx + 14, iy + 3)
  g.setColor(C.inputBg); g.rectangle("fill", rx + 28, iy, 88, 20, 2, 2)
  g.setColor(C.text);  g.print(string.format("%.1f", selX), rx + 34, iy + 3)
  g.setColor(C.green); g.print("Y", rx + 130, iy + 3)
  g.setColor(C.inputBg); g.rectangle("fill", rx + 144, iy, 88, 20, 2, 2)
  g.setColor(C.text);  g.print(string.format("%.1f", selY), rx + 150, iy + 3)
  iy = iy + 28

  -- Propiedades específicas de la Luz seleccionada
  if self.selectedKind == "light" and selObj then
    g.setColor(C.muted); g.print(string.format("Radio: %.0f px", selObj.radius or 200), rx + 12, iy + 3)
    drawChip(self, g, "lr_m", rx + RIGHT_W - 72, iy, 28, 20, "-", false, function() selObj.radius = math.max(40, (selObj.radius or 200) - 30) end)
    drawChip(self, g, "lr_p", rx + RIGHT_W - 40, iy, 28, 20, "+", false, function() selObj.radius = math.min(800, (selObj.radius or 200) + 30) end)
    iy = iy + 24
    g.setColor(C.muted); g.print(string.format("Intensidad: %.2f", selObj.intensity or 1), rx + 12, iy + 3)
    drawChip(self, g, "li_m", rx + RIGHT_W - 72, iy, 28, 20, "-", false, function() selObj.intensity = math.max(0.05, (selObj.intensity or 1) - 0.15) end)
    drawChip(self, g, "li_p", rx + RIGHT_W - 40, iy, 28, 20, "+", false, function() selObj.intensity = math.min(3.0, (selObj.intensity or 1) + 0.15) end)
    iy = iy + 28
  elseif self.selectedKind == "prop" and selObj then
    g.setColor(C.muted); g.print(string.format("Escala: %.2f", selObj.scale or 1), rx + 12, iy + 3)
    drawChip(self, g, "pr_sm", rx + RIGHT_W - 106, iy, 26, 20, "-", false, function() selObj.scale = math.max(0.2, (selObj.scale or 1) - 0.15) end)
    drawChip(self, g, "pr_sp", rx + RIGHT_W - 76,  iy, 26, 20, "+", false, function() selObj.scale = math.min(3.0, (selObj.scale or 1) + 0.15) end)
    drawChip(self, g, "pr_rm", rx + RIGHT_W - 46,  iy, 36, 20, "Del", false, function()
      table.remove(self.placedProps, self.selectedIdx)
      self.selectedKind = "player"; self.selectedIdx = 1
    end, C.red)
    iy = iy + 28
  elseif self.selectedKind == "player" and w then
    g.setColor(C.muted); g.print(string.format("HP: %.0f/%.0f · Luz: %.0f", w.hp or 100, w.maxHp or 100, w.lanternEnergy or 100), rx + 12, iy + 3)
    iy = iy + 24
  end

  -- Sección Render PBR
  sectionHeader("sec_ren", "Renderizador PBR", self.folded.render, function() self.folded.render = not self.folded.render end)
  if not self.folded.render then
    g.setColor(C.muted); g.print("Calidad: " .. tostring((app and app.quality) or "alta"), rx + 12, iy + 3)
    drawChip(self, g, "insp_q", rx + RIGHT_W - 82, iy, 70, 20, "Cambiar", false, function() if app then app:keypressed("q") end end)
    iy = iy + 24
    local exp = (w and w.frame and w.frame.exposure) or 1.24
    g.setColor(C.muted); g.print(string.format("Exposición HDR: %.2f", exp), rx + 12, iy + 3)
    drawChip(self, g, "ex_m", rx + RIGHT_W - 72, iy, 28, 20, "-", false, function() if w and w.frame then w.frame.exposure = math.max(0.5, (w.frame.exposure or 1.2) - 0.1) end end)
    drawChip(self, g, "ex_p", rx + RIGHT_W - 40, iy, 28, 20, "+", false, function() if w and w.frame then w.frame.exposure = math.min(2.2, (w.frame.exposure or 1.2) + 0.1) end end)
    iy = iy + 28
  end

  -- Sección Audio Buses
  sectionHeader("sec_aud", "Audio · Buses", self.folded.audio, function() self.folded.audio = not self.folded.audio end)
  if not self.folded.audio and app and app.audio and app.audio.getBusVolume then
    local audio = app.audio
    for _, bus in ipairs({ { id = "master", n = "Master" }, { id = "music", n = "Música" }, { id = "sfx", n = "SFX" } }) do
      local vol = audio:getBusVolume(bus.id)
      local muted = audio.muted and audio.muted[bus.id]
      g.setColor(muted and C.muted or C.text)
      g.print(string.format("%s: %d%%", bus.n, math.floor(vol * 100 + 0.5)), rx + 12, iy + 3)
      drawChip(self, g, "am_" .. bus.id, rx + RIGHT_W - 106, iy, 24, 20, "-", false, function() audio:setBusVolume(bus.id, vol - 0.1) end)
      drawChip(self, g, "ap_" .. bus.id, rx + RIGHT_W - 78,  iy, 24, 20, "+", false, function() audio:setBusVolume(bus.id, vol + 0.1) end)
      drawChip(self, g, "ax_" .. bus.id, rx + RIGHT_W - 50,  iy, 38, 20, muted and "Off" or "On", not muted, function() audio:setBusMuted(bus.id, not muted) end, C.green)
      iy = iy + 24
    end
  end
  end -- fin rightTab == "inspector"

  -- === 5. DOCK INFERIOR (200 px, ancho hasta Inspector) ===
  local by = H - BOT_H - STAT_H
  local dockW = W - RIGHT_W
  local leftDockW = math.floor(dockW * 0.44)
  local rightDockX = leftDockW
  local rightDockW = dockW - leftDockW

  -- 5A. Izquierda Inferior: Project Browser | Console
  g.setColor(C.panelDark)
  g.rectangle("fill", 0, by, leftDockW, BOT_H)
  g.setColor(C.bar)
  g.rectangle("fill", 0, by, leftDockW, TAB_H)
  drawTab(self, g, "btab_proj", 0,  by, 90, "Project", self.bottomLeftTab == "project", function() self.bottomLeftTab = "project" end)
  drawTab(self, g, "btab_cons", 90, by, 90, "Console", self.bottomLeftTab == "console", function() self.bottomLeftTab = "console" end)

  if self.bottomLeftTab == "project" then
    local folders = {
      "projects",
      "assets/ruins/dungeon_props",
      "assets/biomes/forest/props",
      "assets/branding",
      "src/engine",
      "shaders",
      "scripts_cs",
      "docs",
    }
    local fy = by + TAB_H + 4
    for _, fld in ipairs(folders) do
      local isSel = (self.projectFolder == fld)
      self:_addBtn("pf_" .. fld, 4, fy, 134, 19, function() self.projectFolder = fld end)
      if isSel then g.setColor(C.rowSel); g.rectangle("fill", 4, fy, 134, 19) end
      g.setColor(C.amber); g.rectangle("fill", 9, fy + 5, 9, 7, 1, 1)
      g.setFont(self.fontSmall)
      g.setColor(C.text);  g.print(fld:gsub("^assets/", ""):gsub("^src/", ""), 23, fy + 3)
      fy = fy + 20
    end
    -- Breadcrumb y tarjetas de assets con miniaturas PNG reales (clic para abrir en Sprite Editor)
    g.setColor(C.divider); g.line(140, by + TAB_H, 140, by + BOT_H)
    g.setColor(C.bar); g.rectangle("fill", 141, by + TAB_H, leftDockW - 141, 20)
    g.setFont(self.fontSmall)
    g.setColor(C.muted)
    g.print("EVOL > " .. self.projectFolder:gsub("/", " > "), 148, by + TAB_H + 4)
    if self.selectedAsset and self.selectedAsset:lower():match("%.png$") then
      drawChip(self, g, "proj_place", leftDockW - 104, by + TAB_H + 1, 98, 18, "+ Colocar Escena", self.placeAsset ~= nil, function()
        self:startPlacingAsset(self.selectedAsset)
      end, C.green)
    end

    local files = self:_listProjectFiles(self.projectFolder)
    local areaX, areaY = 148, by + TAB_H + 26
    local cardW, cardH = 88, 66
    local cols = math.max(2, math.floor((leftDockW - 154) / (cardW + 6)))
    for i = 1, math.min(#files, cols * 2) do
      local fname = files[i]
      local fullPath = self.projectFolder .. "/" .. fname
      local colIdx = (i - 1) % cols
      local rowIdx = math.floor((i - 1) / cols)
      local cxCard = areaX + colIdx * (cardW + 6)
      local cyCard = areaY + rowIdx * (cardH + 6)
      if cyCard + cardH <= by + BOT_H - 4 then
        local ext = (fname:match("%.([^%.]+)$") or "dir"):lower()
        local isAssetSel = (self.selectedAsset == fullPath)
        self:_addBtn("asset_" .. i, cxCard, cyCard, cardW, cardH, function()
          self.selectedAsset = fullPath
          if ext == "png" then
            self.centerTab = "sprite"
            local se = self:_ensureSpriteEditor()
            se:loadImage(fullPath, true)
            self:log("INFO", "SpriteEditor: abierto " .. fullPath)
          else
            self:log("INFO", "Project: seleccionado " .. fullPath)
          end
        end)
        g.setColor(isAssetSel and C.rowSel or C.panel)
        g.rectangle("fill", cxCard, cyCard, cardW, cardH, 4, 4)
        g.setColor(isAssetSel and C.accent or C.border)
        g.setLineWidth(1)
        g.rectangle("line", cxCard, cyCard, cardW, cardH, 4, 4)

        local thumb = (ext == "png") and self:_getThumb(fullPath) or nil
        if thumb then
          local tw, th = thumb:getDimensions()
          local sc = math.min(62 / math.max(1, tw), 36 / math.max(1, th))
          g.setColor(1, 1, 1, 1)
          g.draw(thumb, cxCard + math.floor((cardW - tw * sc) * 0.5), cyCard + 6 + math.floor((36 - th * sc) * 0.5), 0, sc, sc)
        else
          local badgeCol = ext == "lua" and C.blue
            or (ext == "glsl" and { 0.72, 0.44, 0.96, 1.0 })
            or (ext == "cs" and C.green)
            or ((ext == "png" or ext == "svg") and C.amber)
            or C.muted
          g.setColor(badgeCol[1], badgeCol[2], badgeCol[3], 0.22)
          g.rectangle("fill", cxCard + 26, cyCard + 8, 36, 32, 4, 4)
          g.setColor(badgeCol)
          g.rectangle("line", cxCard + 26, cyCard + 8, 36, 32, 4, 4)
          g.printf(ext:upper():sub(1, 4), cxCard + 26, cyCard + 18, 36, "center")
        end
        g.setColor(C.text)
        g.printf(fname:sub(1, 13), cxCard + 2, cyCard + 46, cardW - 4, "center")
      end
    end
    g.setFont(self.fontBody)
  else
    local ly = by + TAB_H + 6
    g.setFont(self.fontSmall)
    local startIdx = math.max(1, #self.logs - 7)
    for i = startIdx, #self.logs do
      local item = self.logs[i]
      g.setColor(item.level == "ERROR" and C.red or (item.level == "WARN" and C.amber or C.green))
      g.print("[" .. item.level .. "]", 8, ly)
      g.setColor(C.text)
      g.print(item.msg:sub(1, 56), 54, ly)
      ly = ly + 19
    end
    g.setFont(self.fontBody)
  end

  -- 5B. Derecha Inferior: Animator (grafo visual de estados) | Profiler
  g.setColor(C.panelDark)
  g.rectangle("fill", rightDockX, by, rightDockW, BOT_H)
  g.setColor(C.bar)
  g.rectangle("fill", rightDockX, by, rightDockW, TAB_H)
  drawTab(self, g, "btab_anim", rightDockX,      by, 96, "Animator", self.bottomRightTab == "animator", function() self.bottomRightTab = "animator" end)
  drawTab(self, g, "btab_prof", rightDockX + 96, by, 96, "Profiler", self.bottomRightTab == "profiler", function() self.bottomRightTab = "profiler" end)

  if self.bottomRightTab == "animator" then
    -- Rejilla tipo Animator Controller + grafo de estados real del jugador en vivo!
    local ax, ay, aw, ah = rightDockX, by + TAB_H, rightDockW, BOT_H - TAB_H
    g.setColor(1, 1, 1, 0.04)
    for gx = ax, ax + aw, 20 do g.line(gx, ay, gx, ay + ah) end
    for gy = ay, ay + ah, 20 do g.line(ax, gy, ax + aw, gy) end

    -- Determinar estado actual real de Lumen en vivo
    local curState = "idle"
    if w then
      if (w.dashTimer or 0) > 0 then curState = "dash"
      elseif (w.castTimer or 0) > 0 then curState = "cast"
      elseif w.moving then curState = "locomotion"
      end
    end

    local nodes = {
      { id = "entry",      label = "Entry",          x = ax + 24,  y = ay + 18, w = 96,  col = C.green },
      { id = "idle",       label = "Idle",           x = ax + 150, y = ay + 18, w = 104, col = C.accent },
      { id = "locomotion", label = "BlendTree 2D",   x = ax + 150, y = ay + 74, w = 118, col = C.accent },
      { id = "cast",       label = "Lantern Cast",   x = ax + 312, y = ay + 30, w = 112, col = C.blue },
      { id = "dash",       label = "Dash",           x = ax + 312, y = ay + 86, w = 112, col = C.blue },
    }
    -- Conexiones entre estados
    g.setColor(C.muted); g.setLineWidth(1.6)
    g.line(ax + 120, ay + 31, ax + 150, ay + 31) -- Entry -> Idle
    g.line(ax + 202, ay + 44, ax + 202, ay + 74) -- Idle <-> BlendTree
    g.line(ax + 254, ay + 31, ax + 312, ay + 43) -- Idle -> Cast
    g.line(ax + 268, ay + 87, ax + 312, ay + 99) -- BlendTree -> Dash

    for _, nd in ipairs(nodes) do
      local isCur = (nd.id == curState)
      g.setColor(nd.id == "entry" and { 0.16, 0.52, 0.28, 0.95 } or (isCur and C.accent or C.header))
      g.rectangle("fill", nd.x, nd.y, nd.w, 26, 4, 4)
      g.setColor(isCur and C.amber or C.border)
      g.setLineWidth(isCur and 2 or 1)
      g.rectangle("line", nd.x, nd.y, nd.w, 26, 4, 4)
      g.setColor(1, 1, 1, 0.95)
      g.printf(nd.label, nd.x + 2, nd.y + 6, nd.w - 4, "center")
    end
    g.setFont(self.fontSmall)
    g.setColor(C.muted)
    g.print(string.format("Estado activo: %s · facing: %s · Clips: %d", curState, (w and w.facing) or "down", #self.animatorClips), ax + 14, ay + ah - 20)

    -- Vista previa animada en vivo del clip creado desde Sprite Editor
    local clip = self.animatorClips[self.activeClipIdx]
    if clip and clip.image and #clip.quads > 0 then
      local pvW, pvH = 112, 118
      local pvX, pvY = ax + aw - pvW - 12, ay + 12
      g.setColor(C.inputBg)
      g.rectangle("fill", pvX, pvY, pvW, pvH, 4, 4)
      g.setColor(C.blue)
      g.rectangle("line", pvX, pvY, pvW, pvH, 4, 4)
      local fIdx = 1 + math.floor((clip.time or 0) * (clip.fps or 8)) % #clip.quads
      local frame = clip.frames[fIdx]
      local sc = math.min((pvW - 16) / math.max(1, frame.w), (pvH - 36) / math.max(1, frame.h))
      g.setColor(1, 1, 1, 1)
      g.draw(clip.image, clip.quads[fIdx], pvX + math.floor((pvW - frame.w * sc) * 0.5), pvY + 20 + math.floor((pvH - 36 - frame.h * sc) * 0.5), 0, sc, sc)
      g.setColor(C.amber)
      g.printf(clip.name:sub(1, 16), pvX + 2, pvY + 4, pvW - 4, "center")
      g.setColor(C.muted)
      g.printf(string.format("Frame %d/%d", fIdx, #clip.quads), pvX + 2, pvY + pvH - 15, pvW - 4, "center")
    end
    g.setFont(self.fontBody)
  else
    -- Profiler integrado limpiamente en el dock inferior derecho
    local sum = self.profiler:getSummary()
    local px, py = rightDockX + 12, by + TAB_H + 8
    g.setColor(C.amber)
    g.print(string.format("%.1f FPS · %.2f ms (p95 %.2f ms) · DrawCalls: %d · VRAM: %.1f MB",
      sum.fps, sum.avgMs, sum.p95Ms, (stats and stats.drawCalls) or sum.drawCalls, sum.textureMemMB), px, py)
    local gx, gy, gw, gh = px, py + 24, rightDockW - 24, 92
    g.setColor(C.inputBg); g.rectangle("fill", gx, gy, gw, gh)
    local guideY = gy + gh - math.min(1, 16.67 / 33.33) * gh
    g.setColor(0.30, 0.85, 0.45, 0.45); g.line(gx, guideY, gx + gw, guideY)
    local hist = self.profiler.history
    if #hist > 0 then
      local bw = gw / self.profiler.historySize
      for i = 1, #hist do
        local ms = hist[i]
        local bh = math.min(1, ms / 33.33) * gh
        g.setColor(ms > 20 and C.red or (ms > 16.67 and C.amber or C.green))
        g.rectangle("fill", gx + (i - 1) * bw, gy + gh - bh, math.max(1, bw - 0.5), bh)
      end
    end
  end

  -- Divisores nítidos estilo IDE (2 px)
  g.setColor(C.divider)
  g.setLineWidth(2)
  g.line(LEFT_W, TOP_H, LEFT_W, by)
  g.line(rx, TOP_H, rx, H - STAT_H)
  g.line(0, by, rx, by)
  g.line(rightDockX, by, rightDockX, H - STAT_H)

  -- === 6. BARRA INFERIOR DE ESTADO (22 px) ===
  g.setFont(self.fontSmall)
  g.setColor(C.bar)
  g.rectangle("fill", 0, H - STAT_H, W, STAT_H)
  g.setColor(C.divider)
  g.line(0, H - STAT_H, W, H - STAT_H)
  g.setColor(C.muted)
  g.print(string.format("EVOL Studio IDE · Nivel: %s · Pos: (%.0f, %.0f) · %.0f FPS (%.1f ms) · DrawCalls: %d · %s",
    (w and w.levelId) or "demo", (w and w.feetX) or 0, (w and w.feetY) or 0,
    (app and app.fpsSmooth) or 0, (app and app.msSmooth) or 0, (stats and stats.drawCalls) or 0,
    self.paused and "PAUSADO" or "PLAY"), 10, H - STAT_H + 5)
  -- === 7. VENTANA MODAL: GALERÍA VISUAL DE PERFILES DE VISTA 2D Y ESCENARIOS ===
  if self.showProfilesModal then
    g.setColor(0.03, 0.04, 0.06, 0.78)
    g.rectangle("fill", 0, 0, W, H)
    local mw, mh = 960, 560
    local mx, my = math.floor((W - mw) * 0.5), math.floor((H - mh) * 0.5)
    g.setColor(C.panel)
    g.rectangle("fill", mx, my, mw, mh, 8, 8)
    g.setColor(C.blue)
    g.setLineWidth(1.5)
    g.rectangle("line", mx, my, mw, mh, 8, 8)

    g.setColor(C.bar)
    g.rectangle("fill", mx, my, mw, 36, 8, 8)
    g.setFont(self.fontBold)
    g.setColor(C.amber)
    g.print("Galería de Perfiles de Visualización 2D y Escenarios", mx + 16, my + 10)
    g.setFont(self.fontBody)
    drawChip(self, g, "pm_close", mx + mw - 78, my + 7, 68, 22, "Cerrar", false, function() self.showProfilesModal = false end)

    -- Izquierda: Rejilla visual de tarjetas con capturas reales de los 7 perfiles
    g.setFont(self.fontSmall)
    g.setColor(C.muted)
    g.print("ELIGE EL TIPO DE VISTA / PROYECCIÓN DE TU JUEGO (7 PERFILES)", mx + 16, my + 46)
    local cardW, cardH = 148, 108
    local gx0, gy0 = mx + 16, my + 64
    for idx, pid in ipairs(ViewProfiles.order) do
      local prof = ViewProfiles.profiles[pid]
      local col = (idx - 1) % 3
      local row = math.floor((idx - 1) / 3)
      local cxCard = gx0 + col * (cardW + 10)
      local cyCard = gy0 + row * (cardH + 10)
      local isSel = (self.selectedProfileId == pid)
      self:_addBtn("pm_prof_" .. pid, cxCard, cyCard, cardW, cardH, function()
        self.selectedProfileId = pid
      end)
      g.setColor(isSel and C.rowSel or C.inputBg)
      g.rectangle("fill", cxCard, cyCard, cardW, cardH, 6, 6)
      local thumb = self:_getThumb("docs/capturas/perfil_" .. pid .. ".png")
      if thumb then
        local tw, th = thumb:getDimensions()
        local sc = math.min((cardW - 8) / math.max(1, tw), 76 / math.max(1, th))
        g.setColor(1, 1, 1, 1)
        g.draw(thumb, cxCard + math.floor((cardW - tw * sc) * 0.5), cyCard + 4 + math.floor((76 - th * sc) * 0.5), 0, sc, sc)
      end
      g.setColor(isSel and C.accent or C.border)
      g.setLineWidth(isSel and 2 or 1)
      g.rectangle("line", cxCard, cyCard, cardW, cardH, 6, 6)
      g.setFont(self.fontSmall)
      g.setColor(isSel and { 1, 1, 1, 1 } or C.text)
      g.printf(prof.name, cxCard + 4, cyCard + 84, cardW - 8, "center")
      g.setColor(C.muted)
      g.printf(prof.family, cxCard + 4, cyCard + 95, cardW - 8, "center")
    end

    -- Derecha: Vista previa ampliada de la imagen del perfil seleccionado + ficha técnica
    local dx = mx + 498
    local dy = my + 46
    local dw = mw - 514
    local selProf = ViewProfiles.profiles[self.selectedProfileId] or ViewProfiles.profiles.topdown
    g.setColor(C.muted); g.print("VISTA PREVIA DEL PERFIL SELECCIONADO", dx, dy)
    local pvY, pvH = dy + 18, 210
    g.setColor(C.inputBg)
    g.rectangle("fill", dx, pvY, dw, pvH, 6, 6)
    local bigThumb = self:_getThumb("docs/capturas/perfil_" .. selProf.id .. ".png")
    if bigThumb then
      local tw, th = bigThumb:getDimensions()
      local sc = math.min((dw - 12) / math.max(1, tw), (pvH - 12) / math.max(1, th))
      g.setColor(1, 1, 1, 1)
      g.draw(bigThumb, dx + math.floor((dw - tw * sc) * 0.5), pvY + math.floor((pvH - th * sc) * 0.5), 0, sc, sc)
    end
    g.setColor(C.border); g.setLineWidth(1); g.rectangle("line", dx, pvY, dw, pvH, 6, 6)

    -- Ficha técnica debajo de la vista previa
    local fy = pvY + pvH + 10
    g.setColor(C.inputBg)
    g.rectangle("fill", dx, fy, dw, 132, 6, 6)
    g.setFont(self.fontBold)
    g.setColor(C.amber)
    g.print(selProf.name .. " · " .. selProf.tagline, dx + 12, fy + 8)
    g.setFont(self.fontSmall)
    g.setColor(C.muted)
    g.printf(selProf.summary, dx + 12, fy + 26, dw - 24, "left")
    g.setColor(C.cyan)
    g.print("Proyección: " .. selProf.projection, dx + 12, fy + 76)
    g.print(string.format("Profundidad: %s · Parallax: %s · Oclusión: %s",
      selProf.depthMode, selProf.parallax and "Sí" or "No", selProf.occlusion), dx + 12, fy + 94)
    g.setColor(C.green)
    g.print("Movimientos: " .. table.concat(selProf.movements or {}, ", "), dx + 12, fy + 112)

    -- Fila inferior completa: Escenarios disponibles + Botones de acción
    local sy = my + mh - 122
    g.setColor(C.divider); g.line(mx + 14, sy - 6, mx + mw - 14, sy - 6)
    g.setFont(self.fontSmall)
    g.setColor(C.muted); g.print("ESCENARIOS LISTOS PARA CARGAR", mx + 16, sy)
    g.setFont(self.fontBody)
    local scenarios = {
      { id = "temple", label = "1 · Templo Nocturno", prof = "topdown" },
      { id = "forest", label = "2 · Bosque (Niebla)", prof = "topdown" },
      { id = "snow",   label = "3 · Cumbres (Nieve)", prof = "topdown" },
      { id = "swamp",  label = "4 · Pantano (Lluvia)", prof = "topdown" },
    }
    for idxSc, sc in ipairs(scenarios) do
      local bx = mx + 16 + (idxSc - 1) * 234
      drawChip(self, g, "pm_sc_" .. sc.id, bx, sy + 20, 224, 28, sc.label, w and w.levelId == sc.id, function()
        self.selectedProfileId = sc.prof
        if w and w.loadLevel then w:loadLevel(sc.id) end
        self.showProfilesModal = false
        self:log("INFO", "Perfiles: cargado escenario '" .. sc.label .. "' (" .. sc.prof .. ")")
      end, C.accent)
    end

    drawChip(self, g, "pm_apply",  mx + 16,  my + mh - 46, 290, 32, "Abrir Vista '" .. selProf.name .. "' en Vivo", false, function()
      self:openProfilePreview(selProf.id)
    end, C.green)
    drawChip(self, g, "pm_create", mx + 318, my + mh - 46, 280, 32, "Crear Proyecto '" .. selProf.id .. "'", false, function()
      local ok, res = ProjectTemplates.generateProject(selProf.id, "projects")
      self.projectFilesCache = nil
      self:log(ok and "INFO" or "ERROR", ok and ("Proyecto creado en " .. tostring(res)) or ("Error: " .. tostring(res)))
      if ok then self:openProfilePreview(selProf.id) end
    end, C.amber)
    drawChip(self, g, "pm_menu",   mx + 610, my + mh - 46, 260, 32, "Probar Menú UI (evol.Canvas)", self.showMenuPreview, function()
      self.showProfilesModal = false
      self.showMenuPreview = not self.showMenuPreview
      if self.showMenuPreview and not self.menuCanvas then
        self.menuCanvas = Canvas.createMainMenu({
          title = "THE LAST LANTERN · MENÚ",
          volume = (app and app.audio and app.audio.getBusVolume) and app.audio:getBusVolume("master") or 0.8,
          onPlay = function() self.showMenuPreview = false end,
          onVolume = function(v) if app and app.audio and app.audio.setBusVolume then app.audio:setBusVolume("master", v) end end,
          onQuality = function() if app then app:keypressed("q") end end,
          onQuit = function() self.showMenuPreview = false end,
        })
      end
    end, C.blue)
  end

  -- === 8. VISTA PREVIA EN VIVO DE MENÚ UI (evol.Canvas) ===
  if self.showMenuPreview and self.menuCanvas then
    self.menuCanvas:draw()
  end

  g.pop()
end

function StudioUI:mousepressed(x, y, button)
  if self.showMenuPreview and self.menuCanvas then
    return self.menuCanvas:mousepressed(x, y, button)
  end
  if button == 1 then
    for i = #self.buttons, 1, -1 do
      local b = self.buttons[i]
      if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
        if b.onClick then b.onClick() end
        return true
      end
    end
  end
  if self.showProfilesModal then return true end
  if self.open and self.centerTab == "shader" and self.shaderEditor then
    return self.shaderEditor:mousepressed(x - LEFT_W, y - (TOP_H + TAB_H), button)
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor then
    local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
    if x > LEFT_W and x < W - RIGHT_W and y > TOP_H + TAB_H and y < H - BOT_H - STAT_H then
      return self.spriteEditor:mousepressed(x - LEFT_W, y - (TOP_H + TAB_H), button)
    end
  elseif self.open and self.centerTab == "scene" and self.placeAsset and button == 1 then
    local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
    if x > LEFT_W and x < W - RIGHT_W and y > TOP_H + TAB_H and y < H - BOT_H - STAT_H then
      self:placePropAtScreen(x, y)
      return true
    end
  end
  if self.open then
    local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
    if y <= TOP_H + TAB_H or y >= H - BOT_H - STAT_H or x <= LEFT_W or x >= W - RIGHT_W then
      return true
    end
  end
  return false
end

function StudioUI:mousemoved(x, y)
  self.mouseX, self.mouseY = x, y
  if self.showMenuPreview and self.menuCanvas then
    return self.menuCanvas:mousemoved(x, y)
  end
  self.hoverId = nil
  for i = #self.buttons, 1, -1 do
    local b = self.buttons[i]
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      self.hoverId = b.id
      break
    end
  end
  if self.open and self.centerTab == "shader" and self.shaderEditor then
    return self.shaderEditor:mousemoved(x - LEFT_W, y - (TOP_H + TAB_H))
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor then
    return self.spriteEditor:mousemoved(x - LEFT_W, y - (TOP_H + TAB_H))
  end
  return false
end

function StudioUI:mousereleased(x, y, button)
  if self.showMenuPreview and self.menuCanvas then
    return self.menuCanvas:mousereleased(x, y, button)
  end
  if self.open and self.centerTab == "shader" and self.shaderEditor then
    return self.shaderEditor:mousereleased(x - LEFT_W, y - (TOP_H + TAB_H), button)
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor then
    return self.spriteEditor:mousereleased(x - LEFT_W, y - (TOP_H + TAB_H), button)
  end
  return false
end

function StudioUI:wheelmoved(dx, dy)
  if self.open and self.centerTab == "sprite" and self.spriteEditor then
    return self.spriteEditor:wheelmoved(dy)
  end
  return false
end

function StudioUI:keypressed(key)
  if self.showMenuPreview and self.menuCanvas then
    if key == "escape" then self.showMenuPreview = false; return true end
    return self.menuCanvas:keypressed(key)
  end
  if self.showProfilesModal and key == "escape" then
    self.showProfilesModal = false
    return true
  end
  if key == "f10" then
    self:toggle()
    return true
  end
  return false
end

return StudioUI
