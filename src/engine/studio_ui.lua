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

local MENU_H  = 22
local TOOL_H  = 30
local TOP_H   = MENU_H + TOOL_H
local BOT_H   = 194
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
    playState = (opts.open == true) and "edit" or "playing", -- "edit" | "playing" | "paused"
    paused = (opts.open == true),
    stepOnce = false,
    showTriggers = false,
    showLightsGizmo = true,
    showCollidersGizmo = true,
    showGrid = false,
    centerTab = opts.centerTab or "scene", -- "scene" | "game" | "shader" | "sprite"
    rightTab = "inspector",    -- "inspector" | "scenes" | "assistant"
    bottomLeftTab = "project", -- "project" | "console"
    bottomRightTab = "animator", -- "animator" | "profiler"
    projectFolder = "assets/biomes/forest/props",
    projectFilesCache = nil,
    thumbCache = {},
    selectedAsset = nil,
    placeAsset = nil,
    assetDrag = nil,
    placedProps = {},
    animatorClips = {},
    activeClipIdx = 1,
    mouseX = 0,
    mouseY = 0,
    activeTool = "move",       -- "hand" | "move" | "rotate" | "scale" | "rect" | "terrain"
    gizmoPivot = "pivot",      -- "pivot" | "center"
    gizmoSpace = "global",     -- "global" | "local"
    layoutMode = "default",    -- "default" | "wide"
    selectedKind = "player",   -- "player" | "light" | "enemy" | "prop" | "entity"
    selectedIdx = 1,
    selectedEntity = nil,
    showAddComponent = false,
    showFileMenu = false,
    showWindowMenu = false,
    dirty = false,
    unsavedModal = nil, -- { title, onContinue }
    showCreateMenu = false,
    hierScroll = 0,
    inspScroll = 0,
    projScroll = 0,
    consoleFilter = "ALL", -- "ALL" | "INFO" | "WARN" | "ERROR"
    undoStack = {},
    scrub = nil,
    sceneDrag = nil,
    _visScratch = {},
    folded = { levels = false, lights = false, enemies = true, props = false, transform = false, audio = true, render = true },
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

function StudioUI:pushUndo(entry)
  self.undoStack[#self.undoStack + 1] = entry
  if #self.undoStack > 30 then table.remove(self.undoStack, 1) end
end

function StudioUI:undo()
  local item = table.remove(self.undoStack)
  if not item then return false end
  if item.kind == "move" and item.apply then
    item.apply(item.ox, item.oy)
    self:log("INFO", "Deshacer (Ctrl+Z): posición restaurada")
    return true
  end
  return false
end

function StudioUI:createSceneObject(kind)
  local w = self.app and self.app.world
  local cam = w and w.camera
  local wx = (cam and cam.x) or (w and w.feetX) or 500
  local wy = (cam and cam.y) or (w and w.feetY) or 500
  self.showCreateMenu = false
  if kind == "light" and w and w.lights then
    local idx = #w.lights + 1
    w.lights[idx] = { name = "Luz Nueva " .. idx, x = wx, y = wy, radius = 240, intensity = 1.1, color = { 1.0, 0.80, 0.45 }, height = 0.45 }
    self.selectedKind, self.selectedIdx, self.selectedEntity = "light", idx, nil
    self:markDirty("create_light")
    self:log("INFO", "Hierarchy (+): creada Luz 2D en (" .. math.floor(wx) .. ", " .. math.floor(wy) .. ")")
    return true
  elseif kind == "prop" then
    self.placeAsset = "assets/biomes/forest/props/bush.png"
    local p = self:placePropAtScreen(640, 320)
    if p then p.x, p.y = wx, wy end
    return true
  elseif kind == "trigger" and w and w.lights then
    self.placeAsset = "assets/branding/evol-engine-icon.png"
    local p = self:placePropAtScreen(640, 320)
    if p then
      p.x, p.y = wx, wy
      p.name = "TriggerZone_" .. #self.placedProps
      self:_attachComponent(p, "TriggerZone2D")
    end
    return true
  end
  return false
end

function StudioUI:markDirty(reason)
  self.dirty = true
  if reason then self._lastDirtyReason = reason end
end

function StudioUI:requestWithSaveGuard(title, onContinue)
  if not self.dirty then
    if onContinue then onContinue() end
    return true
  end
  self.unsavedModal = { title = title or "Hay cambios sin guardar en la escena", onContinue = onContinue }
  return false
end

function StudioUI:deleteSelectedObject()
  local w = self.app and self.app.world
  if self.selectedKind == "prop" and self.placedProps[self.selectedIdx] then
    local name = self.placedProps[self.selectedIdx].name
    table.remove(self.placedProps, self.selectedIdx)
    self.selectedKind, self.selectedIdx, self.selectedEntity = "player", 1, nil
    self:markDirty("delete_prop")
    self:log("INFO", "Eliminado prop: " .. tostring(name))
    return true
  elseif self.selectedKind == "entity" and self.selectedEntity then
    local e = self.selectedEntity
    if w and w.scene and w.scene.remove then w.scene:remove(e) end
    self.selectedKind, self.selectedIdx, self.selectedEntity = "player", 1, nil
    self:markDirty("delete_entity")
    self:log("INFO", "Eliminado sprite #" .. tostring(e.id or "?"))
    return true
  elseif self.selectedKind == "light" and w and w.lights and w.lights[self.selectedIdx] and self.selectedIdx > 1 then
    local name = w.lights[self.selectedIdx].name or ("Luz #" .. self.selectedIdx)
    table.remove(w.lights, self.selectedIdx)
    self.selectedKind, self.selectedIdx = "player", 1
    self:markDirty("delete_light")
    self:log("INFO", "Eliminada luz: " .. tostring(name))
    return true
  end
  return false
end

function StudioUI:toggle(force)
  if self.open and self.dirty and not force then
    self:requestWithSaveGuard("Tienes cambios sin guardar antes de salir de EVOL Studio", function()
      self:toggle(true)
    end)
    return self.open
  end
  self.open = not self.open
  if not self.open then
    self.shaderEditor.active = false
    self.playState = "playing"
    self.paused = false
  end
  return self.open
end

function StudioUI:play()
  self.playState = "playing"
  self.paused = false
  self:log("INFO", "Simulación: PLAY")
end

function StudioUI:pause()
  if self.playState == "paused" then
    self.playState = "playing"
    self.paused = false
  else
    self.playState = "paused"
    self.paused = true
  end
  self:log("INFO", self.paused and "Simulación: PAUSADA" or "Simulación: REANUDADA")
end

function StudioUI:stop()
  self.playState = "edit"
  self.paused = true
  self.stepOnce = false
  local w = self.app and self.app.world
  if w and w.reset then w:reset() end
  self.centerTab = "scene"
  self:log("INFO", "Simulación: STOP (Modo Edición · Escena restaurada)")
end

function StudioUI:stepFrame()
  self.playState = "paused"
  self.paused = true
  self.stepOnce = true
end

function StudioUI:shouldUpdateWorld()
  if not self.open then return true end
  if self.playState == "playing" and not self.paused then return true end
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

function StudioUI:_attachComponent(obj, compKind)
  if not obj then return false end
  obj.components = obj.components or {}
  obj.componentOrder = obj.componentOrder or {}
  local w = self.app and self.app.world
  local already = obj.components[compKind] ~= nil
  if compKind == "Collider2D" then
    obj.solid = true
    obj.collider2D = obj.collider2D or { kind = "box", offsetX = 0, offsetY = obj.collisionOffsetY or 0, radius = obj.collisionRadius or 20, w = 40, h = 40 }
    obj.components.Collider2D = obj.collider2D
  elseif compKind == "Light2D" then
    local light = {
      name = "Luz (" .. tostring(obj.id or obj.name or "Obj") .. ")",
      x = obj.x or (w and w.feetX) or 0, y = obj.y or (w and w.feetY) or 0,
      radius = 220, intensity = 1.1,
      color = { 1.0, 0.78, 0.42 }, height = 0.45,
    }
    if w and w.lights then w.lights[#w.lights + 1] = light end
    if w and w.scene and w.scene.setParent and obj.material then w.scene:setParent(light, obj) end
    obj.components.Light2D = light
  elseif compKind == "AudioSource2D" then
    obj.components.AudioSource2D = { clip = "select", bus = "sfx", volume = 0.8, maxDist = 420, loop = false }
  elseif compKind == "ParticleEmitter2D" then
    obj.components.ParticleEmitter2D = { preset = "Chispas", rate = 18, color = { 1.0, 0.68, 0.25 }, active = true }
  elseif compKind == "TriggerZone2D" then
    obj.components.TriggerZone2D = { radius = 72, event = "onEnterZone", active = true }
  elseif compKind == "Script" then
    obj.components.Script = { file = "ShadowStalker.cs", enabled = true }
  end
  if not already then
    obj.componentOrder[#obj.componentOrder + 1] = compKind
  end
  self.showAddComponent = false
  self:markDirty("add_" .. tostring(compKind))
  self:log("INFO", "AddComponent: añadido '" .. compKind .. "'")
  return true
end

function StudioUI:_moveComponent(obj, compKind, delta)
  if not (obj and obj.componentOrder) then return false end
  for i, k in ipairs(obj.componentOrder) do
    if k == compKind then
      local tgt = i + delta
      if tgt >= 1 and tgt <= #obj.componentOrder then
        obj.componentOrder[i], obj.componentOrder[tgt] = obj.componentOrder[tgt], obj.componentOrder[i]
        self:markDirty("reorder_comp")
        return true
      end
      break
    end
  end
  return false
end

function StudioUI:_removeComponent(obj, compKind)
  if not (obj and obj.components) then return false end
  local w = self.app and self.app.world
  if compKind == "Collider2D" then
    obj.solid = false
    obj.collider2D = nil
  elseif compKind == "Light2D" and obj.components.Light2D and w and w.lights then
    local target = obj.components.Light2D
    for i = #w.lights, 1, -1 do
      if w.lights[i] == target then table.remove(w.lights, i); break end
    end
  end
  obj.components[compKind] = nil
  if obj.componentOrder then
    for i = #obj.componentOrder, 1, -1 do
      if obj.componentOrder[i] == compKind then table.remove(obj.componentOrder, i); break end
    end
  end
  self:markDirty("rm_" .. tostring(compKind))
  self:log("INFO", "Componente eliminado: " .. compKind)
  return true
end

function StudioUI:_getSelectedTarget()
  local w = self.app and self.app.world
  if self.selectedKind == "camera" and w and w.camera then
    local c = w.camera
    return c, "MainCamera", c.x or 0, c.y or 0, 0, c.zoom or 1
  elseif self.selectedKind == "prop" and self.placedProps[self.selectedIdx] then
    local p = self.placedProps[self.selectedIdx]
    return p, p.name, p.x or 0, p.y or 0, p.rotation or 0, p.scale or 1
  elseif self.selectedKind == "entity" and self.selectedEntity then
    local e = self.selectedEntity
    return e, "Sprite #" .. tostring(e.id or "?"), e.x or 0, e.y or 0, e.rotation or 0, e.scale or 1
  elseif self.selectedKind == "camera" and w and w.camera then
    if w.camera.moveTo then w.camera:moveTo(wx, wy) else w.camera.x, w.camera.y = wx, wy end
  elseif self.selectedKind == "light" and w and w.lights and w.lights[self.selectedIdx] then
    local l = w.lights[self.selectedIdx]
    return l, l.name or ("Luz #" .. self.selectedIdx), l.x or 0, l.y or 0, 0, 1
  elseif self.selectedKind == "enemy" and w and w.enemies and w.enemies[self.selectedIdx] then
    local en = w.enemies[self.selectedIdx]
    return en, (en.kind or "Enemigo") .. " #" .. self.selectedIdx, en.x or 0, en.y or 0, 0, 1
  end
  return w, "Lumen (Player)", (w and w.feetX) or 0, (w and w.feetY) or 0, 0, 1
end

function StudioUI:_setSelectedPos(wx, wy)
  local w = self.app and self.app.world
  if self.selectedKind == "prop" and self.placedProps[self.selectedIdx] then
    local p = self.placedProps[self.selectedIdx]
    local dx, dy = wx - (p.x or 0), wy - (p.y or 0)
    p.x, p.y = wx, wy
    if p.children then
      for _, ch in ipairs(p.children) do ch.x, ch.y = (ch.x or 0) + dx, (ch.y or 0) + dy end
    end
  elseif self.selectedKind == "entity" and self.selectedEntity then
    local e = self.selectedEntity
    local dx, dy = wx - (e.x or 0), wy - (e.y or 0)
    if w and w.scene and w.scene.move then
      w.scene:move(e, wx, wy)
    else
      e.x, e.y = wx, wy
    end
    -- Sincronizar también si esta entidad pertenece a un enemigo, portal o cristal
    if w and w.enemies then
      for _, en in ipairs(w.enemies) do
        if en.entity == e then en.x, en.y = (en.x or 0) + dx, (en.y or 0) + dy end
      end
    end
    if w and w.portal and w.portal.entity == e then
      w.portal.x, w.portal.y = (w.portal.x or 0) + dx, (w.portal.y or 0) + dy
      if w.portal.light then w.portal.light.x, w.portal.light.y = w.portal.light.x + dx, w.portal.light.y + dy end
    end
  elseif self.selectedKind == "camera" and w and w.camera then
    if w.camera.moveTo then w.camera:moveTo(wx, wy) else w.camera.x, w.camera.y = wx, wy end
  elseif self.selectedKind == "light" and w and w.lights and w.lights[self.selectedIdx] then
    w.lights[self.selectedIdx].x, w.lights[self.selectedIdx].y = wx, wy
  elseif self.selectedKind == "enemy" and w and w.enemies and w.enemies[self.selectedIdx] then
    local en = w.enemies[self.selectedIdx]
    local dx, dy = wx - (en.x or 0), wy - (en.y or 0)
    en.x, en.y = wx, wy
    if en.entity then
      if w.scene and w.scene.move then
        w.scene:move(en.entity, (en.entity.x or 0) + dx, (en.entity.y or 0) + dy)
      else
        en.entity.x, en.entity.y = (en.entity.x or 0) + dx, (en.entity.y or 0) + dy
      end
    end
  elseif self.selectedKind == "player" and w and w.feetX then
    local dx, dy = wx - w.feetX, wy - w.feetY
    w.feetX, w.feetY = wx, wy
    if w.player then
      if w.scene and w.scene.move then
        w.scene:move(w.player, (w.player.x or 0) + dx, (w.player.y or 0) + dy)
      else
        w.player.x, w.player.y = (w.player.x or 0) + dx, (w.player.y or 0) + dy
      end
    end
    -- Mover también la luz hija del farol del jugador
    if w.lights and w.lights[1] then
      w.lights[1].x = (w.lights[1].x or 0) + dx
      w.lights[1].y = (w.lights[1].y or 0) + dy
    end
  end
end

function StudioUI:frameSelected()
  local w = self.app and self.app.world
  if not (w and w.camera and w.camera.moveTo) then return false end
  local _, name, sxW, syW = self:_getSelectedTarget()
  if sxW and syW then
    w.camera:moveTo(sxW, syW)
    self:log("INFO", "Cámara centrada en " .. tostring(name))
    return true
  end
  return false
end

function StudioUI:_getCameraBounds(cam)
  if cam.getVisibleBounds then return cam:getVisibleBounds(64) end
  if cam.getBounds then return cam:getBounds() end
  return nil
end

function StudioUI:_pickSceneObject(sx, sy, cycleOverlap)
  local w = self.app and self.app.world
  if not (w and w.camera and w.camera.toScreen) then return false end
  local cam = w.camera
  local zoom = cam.zoom or 1
  local candidates = {}

  -- 1. Props colocados
  for i = #self.placedProps, 1, -1 do
    local p = self.placedProps[i]
    local px, py = cam:toScreen(p.x, p.y)
    local pw = (p.image and p.image:getWidth() * (p.scale or 1) * zoom) or 48
    local ph = (p.image and p.image:getHeight() * (p.scale or 1) * zoom) or 48
    local x0 = px - (p.pivotX or 0) * (p.scale or 1) * zoom
    local y0 = py - (p.pivotY or 0) * (p.scale or 1) * zoom
    if sx >= x0 and sx <= x0 + pw and sy >= y0 and sy <= y0 + ph then
      candidates[#candidates + 1] = { kind = "prop", idx = i, entity = nil, sortKey = 100000 + i }
    end
  end

  -- 2. Luces 2D (si están visibles en el editor)
  if self.showLightsGizmo and w.lights then
    for i, l in ipairs(w.lights) do
      local lx, ly = cam:toScreen(l.x or 0, l.y or 0)
      if (sx - lx) ^ 2 + (sy - ly) ^ 2 <= 14 * 14 then
        candidates[#candidates + 1] = { kind = "light", idx = i, entity = nil, sortKey = 90000 + i }
      end
    end
  end

  -- 3. Enemigos
  if w.enemies then
    for i, en in ipairs(w.enemies) do
      if not en.dead then
        local ex, ey = cam:toScreen(en.x or 0, en.y or 0)
        if (sx - ex) ^ 2 + (sy - ey) ^ 2 <= 26 * 26 then
          candidates[#candidates + 1] = { kind = "enemy", idx = i, entity = nil, sortKey = 80000 + (en.y or 0) }
        end
      end
    end
  end

  -- 4. Jugador
  if w.feetX and w.feetY then
    local px, py = cam:toScreen(w.feetX, w.feetY - 18)
    if (sx - px) ^ 2 + (sy - py) ^ 2 <= 24 * 24 then
      candidates[#candidates + 1] = { kind = "player", idx = 1, entity = nil, sortKey = 70000 + w.feetY }
    end
  end

  -- 5. TODOS los sprites/entidades visibles de la escena (w.scene:collectVisible) por bounding box real
  local enemyByEntity = {}
  for i, en in ipairs(w.enemies or {}) do
    if en.entity then enemyByEntity[en.entity] = i end
  end
  local bounds = self:_getCameraBounds(cam)
  if w.scene and w.scene.collectVisible and bounds then
    local vis = w.scene:collectVisible(bounds, self._visScratch)
    for i = 1, #vis do
      local e = vis[i]
      if e ~= w.player and (e.layer or 1) >= 1 then
        local ex, ey = cam:toScreen(e.x or 0, e.y or 0)
        local sc = (e.scale or 1) * zoom
        local mw = ((e.material and e.material.width) or (e.boundRadius or 24) * 2) * sc
        local mh = ((e.material and e.material.height) or (e.boundRadius or 24) * 2) * sc
        local halfW, halfH = math.max(14, mw * 0.5), math.max(14, mh * 0.5)
        if sx >= ex - halfW and sx <= ex + halfW and sy >= ey - halfH and sy <= ey + halfH then
          local enIdx = enemyByEntity[e]
          if enIdx then
            candidates[#candidates + 1] = {
              kind = "enemy", idx = enIdx, entity = nil,
              sortKey = 85000 + (e.y or 0),
            }
          else
            candidates[#candidates + 1] = {
              kind = "entity", idx = e.id or i, entity = e,
              sortKey = (e.layer or 1) * 10000 + (e.y or 0),
            }
          end
        end
      end
    end
  end

  if #candidates == 0 then return false end
  table.sort(candidates, function(a, b) return a.sortKey > b.sortKey end)

  local pick = candidates[1]
  if cycleOverlap and #candidates > 1 then
    for i, c in ipairs(candidates) do
      if c.kind == self.selectedKind and c.idx == self.selectedIdx and c.entity == self.selectedEntity then
        pick = candidates[(i % #candidates) + 1]
        break
      end
    end
  end

  self.selectedKind, self.selectedIdx, self.selectedEntity = pick.kind, pick.idx, pick.entity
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
  self:markDirty("place_prop")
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
  if ok then self.dirty = false end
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

local function drawStopIcon(g, cx, cy, col)
  g.setColor(col)
  g.rectangle("fill", cx - 4, cy - 4, 9, 9, 1, 1)
end

local function drawStepIcon(g, cx, cy, col)
  g.setColor(col)
  g.polygon("fill", cx - 5, cy - 5, cx - 5, cy + 5, cx + 2, cy)
  g.rectangle("fill", cx + 3, cy - 5, 2, 10)
end

local function drawMoveIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.5)
  g.line(cx - 7, cy, cx + 7, cy)
  g.line(cx, cy - 7, cx, cy + 7)
  g.polygon("fill", cx + 8, cy, cx + 4, cy - 3, cx + 4, cy + 3)
  g.polygon("fill", cx - 8, cy, cx - 4, cy - 3, cx - 4, cy + 3)
  g.polygon("fill", cx, cy - 8, cx - 3, cy - 4, cx + 3, cy - 4)
  g.polygon("fill", cx, cy + 8, cx - 3, cy + 4, cx + 3, cy + 4)
end

local function drawHandIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.5)
  -- Palma + 4 dedos + pulgar
  g.rectangle("fill", cx - 4, cy, 8, 6, 2, 2)
  g.line(cx - 4, cy, cx - 4, cy - 5)
  g.line(cx - 1.5, cy, cx - 1.5, cy - 7)
  g.line(cx + 1.5, cy, cx + 1.5, cy - 7)
  g.line(cx + 4, cy, cx + 4, cy - 5)
  g.line(cx - 4, cy + 3, cx - 7, cy)
end

local function drawRotateIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.6)
  g.arc("line", "open", cx, cy, 6.5, -math.pi * 0.8, math.pi * 0.65)
  g.polygon("fill", cx + 6, cy - 5, cx + 2, cy - 7, cx + 6, cy - 1)
end

local function drawScaleIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.5)
  g.rectangle("line", cx - 6, cy - 6, 12, 12, 1, 1)
  g.rectangle("fill", cx - 7, cy - 7, 4, 4)
  g.rectangle("fill", cx + 3, cy + 3, 4, 4)
  g.line(cx - 3, cy - 3, cx + 3, cy + 3)
end

local function drawRectToolIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.4)
  g.rectangle("line", cx - 6, cy - 6, 12, 12)
  g.circle("fill", cx - 6, cy - 6, 2)
  g.circle("fill", cx + 6, cy - 6, 2)
  g.circle("fill", cx - 6, cy + 6, 2)
  g.circle("fill", cx + 6, cy + 6, 2)
  g.circle("line", cx, cy, 2.5)
end

local function drawBrushIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.8)
  g.line(cx - 5, cy + 5, cx + 5, cy - 5)
  g.circle("fill", cx - 5, cy + 5, 3)
  g.polygon("fill", cx + 3, cy - 6, cx + 7, cy - 3, cx + 5, cy - 1)
end

-- === Iconos de Gizmos de Escena estilo Unity (Sol Luz, Altavoz Audio, Cámara, Partículas, Trigger) ===
local function drawSunGizmo(g, cx, cy, r, col)
  g.setColor(0.06, 0.07, 0.10, 0.72)
  g.circle("fill", cx, cy, r + 4)
  g.setColor(col)
  g.setLineWidth(1.5)
  g.circle("fill", cx, cy, r * 0.45)
  for k = 0, 7 do
    local a = k * (math.pi * 0.25)
    g.line(cx + math.cos(a) * (r * 0.68), cy + math.sin(a) * (r * 0.68),
           cx + math.cos(a) * (r * 1.15), cy + math.sin(a) * (r * 1.15))
  end
end

local function drawSpeakerGizmo(g, cx, cy, col)
  g.setColor(0.06, 0.07, 0.10, 0.78)
  g.circle("fill", cx, cy, 11)
  g.setColor(col)
  g.setLineWidth(1.4)
  g.rectangle("fill", cx - 6, cy - 3, 4, 6)
  g.polygon("fill", cx - 2, cy - 3, cx + 2, cy - 6, cx + 2, cy + 6, cx - 2, cy + 3)
  g.arc("line", "open", cx + 2, cy, 4.5, -0.7, 0.7)
  g.arc("line", "open", cx + 2, cy, 7.5, -0.75, 0.75)
end

local function drawCameraGizmo(g, cx, cy, col)
  g.setColor(0.06, 0.07, 0.10, 0.78)
  g.circle("fill", cx, cy, 12)
  g.setColor(col)
  g.setLineWidth(1.3)
  g.rectangle("fill", cx - 6, cy - 2, 9, 6, 1, 1)
  g.circle("fill", cx - 4, cy - 5, 2.5)
  g.circle("fill", cx + 1, cy - 5, 2.5)
  g.polygon("fill", cx + 3, cy, cx + 8, cy - 3, cx + 8, cy + 5, cx + 3, cy + 2)
end

local function drawParticlesGizmo(g, cx, cy, col)
  g.setColor(0.06, 0.07, 0.10, 0.75)
  g.circle("fill", cx, cy, 10)
  g.setColor(col)
  g.polygon("fill", cx, cy - 6, cx + 1.8, cy - 1.8, cx + 6, cy, cx + 1.8, cy + 1.8, cx, cy + 6, cx - 1.8, cy + 1.8, cx - 6, cy, cx - 1.8, cy - 1.8)
  g.circle("fill", cx + 5, cy - 5, 1.5)
  g.circle("fill", cx - 5, cy + 4, 1.3)
end

local function drawTriggerGizmo(g, cx, cy, col)
  g.setColor(0.06, 0.07, 0.10, 0.75)
  g.circle("fill", cx, cy, 10)
  g.setColor(col)
  g.setLineWidth(1.5)
  g.polygon("line", cx, cy - 6, cx + 6, cy, cx, cy + 6, cx - 6, cy)
  g.circle("fill", cx, cy, 2)
end

local function drawGridIcon(g, cx, cy, col)
  g.setColor(col); g.setLineWidth(1.2)
  g.line(cx - 5, cy - 2, cx + 5, cy - 2); g.line(cx - 5, cy + 2, cx + 5, cy + 2)
  g.line(cx - 2, cy - 5, cx - 2, cy + 5); g.line(cx + 2, cy - 5, cx + 2, cy + 5)
end

local function drawColliderIcon(g, cx, cy, col)
  g.setColor(col); g.setLineWidth(1.4)
  g.rectangle("line", cx - 5, cy - 5, 10, 10)
  g.circle("fill", cx - 5, cy - 5, 1.6); g.circle("fill", cx + 5, cy - 5, 1.6)
  g.circle("fill", cx - 5, cy + 5, 1.6); g.circle("fill", cx + 5, cy + 5, 1.6)
end

local function drawLayersIcon(g, cx, cy, col)
  g.setColor(col); g.setLineWidth(1.3)
  g.polygon("line", cx, cy - 5, cx + 6, cy - 2, cx, cy + 1, cx - 6, cy - 2)
  g.line(cx - 6, cy + 2, cx, cy + 5, cx + 6, cy + 2)
end

local function drawGIIcon(g, cx, cy, col)
  g.setColor(col); g.setLineWidth(1.3)
  g.circle("line", cx, cy, 5)
  g.circle("fill", cx, cy, 2)
  g.line(cx - 7, cy, cx - 5, cy); g.line(cx + 5, cy, cx + 7, cy)
  g.line(cx, cy - 7, cx, cy - 5); g.line(cx, cy + 5, cx, cy + 7)
end

local function drawLightMiniIcon(g, cx, cy, col)
  g.setColor(col); g.setLineWidth(1.3)
  g.circle("fill", cx, cy, 2.5)
  for k = 0, 7 do
    local a = k * math.pi * 0.25
    g.line(cx + math.cos(a) * 4, cy + math.sin(a) * 4, cx + math.cos(a) * 6.5, cy + math.sin(a) * 6.5)
  end
end

local function drawTriggerMiniIcon(g, cx, cy, col)
  g.setColor(col); g.setLineWidth(1.4)
  g.polygon("line", cx, cy - 5.5, cx + 5.5, cy, cx, cy + 5.5, cx - 5.5, cy)
end

local function drawNodesIcon(g, cx, cy, col)
  g.setColor(col)
  g.setLineWidth(1.4)
  g.rectangle("fill", cx - 7, cy - 5, 5, 4, 1, 1)
  g.rectangle("fill", cx + 2, cy + 1, 5, 4, 1, 1)
  g.line(cx - 2, cy - 3, cx + 2, cy + 3)
  g.circle("fill", cx - 6, cy + 4, 2)
  g.line(cx - 4, cy + 4, cx + 2, cy + 3)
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

  local curBotH = (self.layoutMode == "wide") and 0 or BOT_H
  local midH = H - TOP_H - curBotH - STAT_H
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
  elseif self.centerTab == "animator" then
    -- Vista completa de Animator Controller en el panel central superior (exacto a Unity)
    local ax, ay, aw, ah = vpX, vpY + TAB_H, vpW, vpH - TAB_H
    g.setScissor(ax, ay, aw, ah)
    g.setColor(C.panelDark)
    g.rectangle("fill", ax, ay, aw, ah)
    g.setColor(1, 1, 1, 0.045)
    for gx = ax, ax + aw, 24 do g.line(gx, ay, gx, ay + ah) end
    for gy = ay, ay + ah, 24 do g.line(ax, gy, ax + aw, gy) end

    local curState = "idle"
    if w then
      if (w.dashTimer or 0) > 0 then curState = "dash"
      elseif (w.castTimer or 0) > 0 then curState = "cast"
      elseif w.moving then curState = "locomotion"
      end
    end

    local ox, oy = ax + 48, ay + 64
    local nodes = {
      { id = "entry",      label = "Entry",          x = ox,       y = oy,       w = 110, col = C.green },
      { id = "idle",       label = "Idle",           x = ox + 160, y = oy,       w = 128, col = C.accent },
      { id = "locomotion", label = "BlendTree 2D",   x = ox + 160, y = oy + 92,  w = 138, col = C.accent },
      { id = "cast",       label = "Lantern Cast",   x = ox + 350, y = oy + 20,  w = 136, col = C.blue },
      { id = "dash",       label = "Dash",           x = ox + 350, y = oy + 112, w = 136, col = C.blue },
    }
    g.setColor(C.muted); g.setLineWidth(1.8)
    g.line(ox + 110, oy + 15, ox + 160, oy + 15)
    g.line(ox + 224, oy + 30, ox + 224, oy + 92)
    g.line(ox + 288, oy + 15, ox + 350, oy + 35)
    g.line(ox + 298, oy + 107, ox + 350, oy + 127)

    for _, nd in ipairs(nodes) do
      local isCur = (nd.id == curState)
      g.setColor(nd.id == "entry" and { 0.16, 0.52, 0.28, 0.95 } or (isCur and C.accent or C.header))
      g.rectangle("fill", nd.x, nd.y, nd.w, 30, 5, 5)
      g.setColor(isCur and C.amber or C.border)
      g.setLineWidth(isCur and 2 or 1)
      g.rectangle("line", nd.x, nd.y, nd.w, 30, 5, 5)
      g.setColor(1, 1, 1, 0.96)
      g.printf(nd.label, nd.x + 2, nd.y + 8, nd.w - 4, "center")
    end

    local clip = self.animatorClips[self.activeClipIdx]
    if clip and clip.image and #clip.quads > 0 then
      local pvW, pvH = 148, 152
      local pvX, pvY = ax + aw - pvW - 20, ay + 24
      g.setColor(C.inputBg); g.rectangle("fill", pvX, pvY, pvW, pvH, 6, 6)
      g.setColor(C.blue); g.rectangle("line", pvX, pvY, pvW, pvH, 6, 6)
      local fIdx = 1 + math.floor((clip.time or 0) * (clip.fps or 8)) % #clip.quads
      local frame = clip.frames[fIdx]
      local sc = math.min((pvW - 20) / math.max(1, frame.w), (pvH - 40) / math.max(1, frame.h))
      g.setColor(1, 1, 1, 1)
      g.draw(clip.image, clip.quads[fIdx], pvX + math.floor((pvW - frame.w * sc) * 0.5), pvY + 22 + math.floor((pvH - 40 - frame.h * sc) * 0.5), 0, sc, sc)
      g.setFont(self.fontSmall)
      g.setColor(C.amber); g.printf(clip.name:sub(1, 18), pvX + 4, pvY + 5, pvW - 8, "center")
      g.setColor(C.muted); g.printf(string.format("Frame %d/%d", fIdx, #clip.quads), pvX + 4, pvY + pvH - 16, pvW - 8, "center")
    end
    g.setFont(self.fontSmall)
    g.setColor(C.muted)
    g.print(string.format("Animator Controller · Estado activo: %s · facing: %s · Clips: %d", curState, (w and w.facing) or "down", #self.animatorClips), ax + 16, ay + ah - 22)
    g.setFont(self.fontBody)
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
      g.draw(prop.image, sx, sy, prop.rotation or 0, prop.scale * zoom, prop.scale * zoom, prop.pivotX, prop.pivotY)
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

  -- === OVERLAYS DE EDITOR EN # SCENE: LUCES 2D, COLLIDERS Y GIZMOS INTERACTIVOS (MOVER/ROTAR/ESCALAR) ===
  if self.centerTab == "scene" and not self.activeProfileLab and w and w.camera and w.camera.toScreen then
    local cam = w.camera
    local zoom = cam.zoom or 1
    g.setScissor(vpX, vpY + TAB_H, vpW, vpH - TAB_H)

    -- Capa Colliders 2D (sprites sólidos + jugador + enemigos)
    if self.showCollidersGizmo then
      g.setLineWidth(1.2)
      local bounds = self:_getCameraBounds(cam)
      if w.scene and w.scene.collectVisible and bounds then
        local vis = w.scene:collectVisible(bounds, self._visScratch)
        for i = 1, #vis do
          local e = vis[i]
          if e.solid and ((e.collisionRadius or 0) > 0 or e.collider2D) then
            local c2 = e.collider2D
            local ox = (c2 and c2.offsetX) or 0
            local oy = (c2 and c2.offsetY) or (e.collisionOffsetY or 0)
            local cx, cy = cam:toScreen(e.x + ox, e.y + oy)
            if c2 and c2.kind == "box" then
              local bw = (c2.w or 32) * zoom
              local bh = (c2.h or 32) * zoom
              g.setColor(C.green[1], C.green[2], C.green[3], 0.16)
              g.rectangle("fill", cx - bw * 0.5, cy - bh * 0.5, bw, bh)
              g.setColor(C.green[1], C.green[2], C.green[3], 0.85)
              g.rectangle("line", cx - bw * 0.5, cy - bh * 0.5, bw, bh)
            else
              local r = ((c2 and c2.radius) or e.collisionRadius or 16) * zoom
              g.setColor(C.green[1], C.green[2], C.green[3], 0.14)
              g.circle("fill", cx, cy, r)
              g.setColor(C.green[1], C.green[2], C.green[3], 0.80)
              g.circle("line", cx, cy, r)
            end
          end
        end
      end
      if w.feetX and w.feetY then
        local px, py = cam:toScreen(w.feetX, w.feetY)
        g.setColor(C.cyan); g.circle("line", px, py, 16 * zoom)
      end
      for _, en in ipairs(w.enemies or {}) do
        if not en.dead then
          local ex, ey = cam:toScreen(en.x, en.y)
          g.setColor(C.red); g.circle("line", ex, ey, (en.radius or 18) * zoom)
        end
      end
    end

    -- Capa Luces 2D (Gizmo de Sol estilo Unity + radio de la luz seleccionada)
    if self.showLightsGizmo and w.lights then
      for i, l in ipairs(w.lights) do
        local lx, ly = cam:toScreen(l.x or 0, l.y or 0)
        local isSelL = (self.selectedKind == "light" and self.selectedIdx == i)
        if isSelL then
          g.setColor(C.amber[1], C.amber[2], C.amber[3], 0.10)
          g.circle("fill", lx, ly, (l.radius or 200) * zoom)
          g.setColor(C.amber[1], C.amber[2], C.amber[3], 0.72)
          g.setLineWidth(1.2)
          g.circle("line", lx, ly, (l.radius or 200) * zoom)
        end
        drawSunGizmo(g, lx, ly, isSelL and 9 or 6.5, isSelL and C.accent or C.amber)
      end
    end

    -- Gizmo de MainCamera estilo Unity + Marco de Encuadre (Frustum) y Dead Zone al seleccionarla
    if cam.x and cam.y then
      local camSx, camSy = cam:toScreen(cam.x, cam.y - 110)
      local isCamSel = (self.selectedKind == "camera")
      drawCameraGizmo(g, camSx, camSy, isCamSel and C.amber or { 0.85, 0.90, 0.98, 0.88 })
      if isCamSel then
        -- Marco blanco de encuadre de cámara (Camera Frustum)
        g.setColor(1, 1, 1, 0.55)
        g.setLineWidth(1.5)
        g.rectangle("line", vpX + 16, vpY + TAB_H + 16, vpW - 32, vpH - TAB_H - 32)
        -- Caja cian de Dead Zone (si deadZoneW/H > 0)
        local dw = (cam.deadZoneW or 0) * zoom
        local dh = (cam.deadZoneH or 0) * zoom
        if dw > 4 or dh > 4 then
          local cx0, cy0 = cam:toScreen(cam.x, cam.y)
          g.setColor(C.cyan[1], C.cyan[2], C.cyan[3], 0.14)
          g.rectangle("fill", cx0 - dw * 0.5, cy0 - dh * 0.5, dw, dh)
          g.setColor(C.cyan)
          g.rectangle("line", cx0 - dw * 0.5, cy0 - dh * 0.5, dw, dh)
        end
      end
    end

    -- Renderizar gizmos estilo Unity de componentes acoplados (ParticleEmitter2D, TriggerZone2D, AudioSource2D)
    local boundsC = self:_getCameraBounds(cam)
    if w.scene and w.scene.collectVisible and boundsC then
      local visC = w.scene:collectVisible(boundsC, self._visScratch)
      local tNow = (evol.timer and evol.timer.getTime and evol.timer.getTime()) or 0
      for i = 1, #visC do
        local e = visC[i]
        if e.components then
          local ex, ey = cam:toScreen(e.x, e.y)
          local pe = e.components.ParticleEmitter2D
          if pe and pe.active then
            drawParticlesGizmo(g, ex + 16, ey - 16, pe.color)
            for k = 1, 6 do
              local ph = (tNow * 1.8 + k * 0.17) % 1
              local px = ex + math.sin(k * 2.3 + tNow * 3) * 14 * ph * zoom
              local py = ey - ph * 34 * zoom
              g.setColor(pe.color[1], pe.color[2], pe.color[3], (1 - ph) * 0.9)
              g.circle("fill", px, py, (3.2 * (1 - ph * 0.6)) * zoom)
            end
          end
          local tz = e.components.TriggerZone2D
          if tz and tz.active then
            g.setColor(C.cyan[1], C.cyan[2], C.cyan[3], 0.12)
            g.circle("fill", ex, ey, tz.radius * zoom)
            g.setColor(C.cyan[1], C.cyan[2], C.cyan[3], 0.78)
            g.circle("line", ex, ey, tz.radius * zoom)
            drawTriggerGizmo(g, ex, ey - 18, C.cyan)
          end
          local aud = e.components.AudioSource2D
          if aud then
            drawSpeakerGizmo(g, ex - 16, ey - 16, C.blue)
          end
        end
      end
    end

    -- Gizmo de Transformación (Mover / Rotar / Escalar) + marco de selección sobre el objeto seleccionado
    local selObjRef, selName, sxW, syW, selRot, selSc = self:_getSelectedTarget()
    if sxW and syW then
      local gx, gy = cam:toScreen(sxW, syW)
      if self.selectedKind == "entity" and selObjRef and selObjRef.material then
        local bw = (selObjRef.material.width or 32) * (selObjRef.scale or 1) * zoom
        local bh = (selObjRef.material.height or 32) * (selObjRef.scale or 1) * zoom
        g.setColor(C.cyan[1], C.cyan[2], C.cyan[3], 0.85)
        g.setLineWidth(1.5)
        g.rectangle("line", gx - bw * 0.5, gy - bh * 0.5, bw, bh)
      end
      g.setLineWidth(2)
      if self.activeTool == "rotate" then
        g.setColor(C.blue)
        g.circle("line", gx, gy, 34)
        local ax, ay = gx + math.cos(selRot) * 34, gy + math.sin(selRot) * 34
        g.line(gx, gy, ax, ay)
        g.circle("fill", ax, ay, 5)
      elseif self.activeTool == "scale" then
        g.setColor(C.amber)
        g.rectangle("line", gx - 22, gy - 22, 44, 44)
        g.rectangle("fill", gx + 18, gy + 18, 8, 8)
      elseif self.activeTool == "rect" then
        -- Herramienta RectTool (T): rectángulo azul con 4 puntos de esquina (estilo Unity 2D)
        local rw = (selObjRef and selObjRef.material and selObjRef.material.width or 48) * (selSc or 1) * zoom
        local rh = (selObjRef and selObjRef.material and selObjRef.material.height or 48) * (selSc or 1) * zoom
        local rx0, ry0 = gx - rw * 0.5, gy - rh * 0.5
        g.setColor(C.blue)
        g.setLineWidth(1.5)
        g.rectangle("line", rx0, ry0, rw, rh)
        g.circle("fill", rx0, ry0, 4); g.circle("fill", rx0 + rw, ry0, 4)
        g.circle("fill", rx0, ry0 + rh, 4); g.circle("fill", rx0 + rw, ry0 + rh, 4)
        g.circle("line", gx, gy, 5)
      else
        -- Eje X rojo + Eje Y verde (respeta espacio Local/Global)
        local ang = (self.gizmoSpace == "local") and (selRot or 0) or 0
        local cosA, sinA = math.cos(ang), math.sin(ang)
        local x2, y2 = gx + cosA * 44, gy + sinA * 44
        local u2, v2 = gx + sinA * 44, gy - cosA * 44
        g.setColor(C.red)
        g.line(gx, gy, x2, y2)
        g.circle("fill", x2, y2, 4)
        g.setColor(C.green)
        g.line(gx, gy, u2, v2)
        g.circle("fill", u2, v2, 4)
        g.setColor(C.amber)
        g.rectangle("fill", gx - 4, gy - 4, 8, 8)
      end
      g.setFont(self.fontSmall)
      g.setColor(0.08, 0.09, 0.12, 0.88)
      g.rectangle("fill", gx - 40, gy + 14, 110, 16, 3, 3)
      g.setColor(C.amber)
      g.print(selName:sub(1, 16), gx - 36, gy + 16)
      g.setFont(self.fontBody)
    end

    g.setScissor()
  end

  -- === 1A. FILA 1: BARRA DE MENÚ SUPERIOR (Logo + Archivo + Ventana) ===
  g.setColor(0.085, 0.092, 0.115, 1)
  g.rectangle("fill", 0, 0, W, MENU_H)
  g.setColor(C.divider)
  g.line(0, MENU_H, W, MENU_H)

  if self.icon then
    g.setColor(1, 1, 1, 1)
    g.draw(self.icon, 8, 2, 0, 18 / self.icon:getWidth(), 18 / self.icon:getHeight())
  end
  g.setFont(self.fontBold)
  g.setColor(C.amber)
  g.print(self.dirty and "EVOL Studio*" or "EVOL Studio", 32, 3)
  g.setFont(self.fontSmall)
  drawChip(self, g, "top_menu", 122, 2, 74, 18, self.dirty and "Archivo* v" or "Archivo v", self.showFileMenu or self.dirty, function()
    self.showFileMenu = not self.showFileMenu
    self.showWindowMenu = false
  end, self.dirty and C.amber or C.blue)
  drawChip(self, g, "top_win",  200, 2, 74, 18, "Ventana v", self.showWindowMenu, function()
    self.showWindowMenu = not self.showWindowMenu
    self.showFileMenu = false
  end, C.blue)
  g.setFont(self.fontBody)

  -- === 1B. FILA 2 (DEBAJO DEL LOGO): BARRA DE HERRAMIENTAS (Pivot/Global · Play/Pause/Stop/Step · Layout) ===
  local tbY = MENU_H
  g.setColor(C.bar)
  g.rectangle("fill", 0, tbY, W, TOOL_H)
  g.setColor(C.divider)
  g.line(0, TOP_H, W, TOP_H)

  drawChip(self, g, "top_piv", 8,  tbY + 4, 56, 22, self.gizmoPivot == "pivot" and "Pivot" or "Center", self.gizmoPivot == "center", function()
    self.gizmoPivot = (self.gizmoPivot == "pivot") and "center" or "pivot"
  end, C.blue)
  drawChip(self, g, "top_spc", 68, tbY + 4, 56, 22, self.gizmoSpace == "local" and "Local" or "Global", self.gizmoSpace == "local", function()
    self.gizmoSpace = (self.gizmoSpace == "global") and "local" or "global"
  end, C.blue)

  local cx = math.floor(W * 0.5) - 70
  local isPlaying = (self.playState == "playing")
  local isPaused  = (self.playState == "paused")
  local isEdit    = (self.playState == "edit")

  self:_addBtn("btn_play", cx, tbY + 3, 32, 24, function() self:play() end)
  g.setColor(isPlaying and C.rowSel or C.header)
  g.rectangle("fill", cx, tbY + 3, 32, 24, 3, 3)
  drawPlayIcon(g, cx + 16, tbY + 15, isPlaying and C.green or C.text)

  self:_addBtn("btn_pause", cx + 36, tbY + 3, 32, 24, function() self:pause() end)
  g.setColor(isPaused and C.rowSel or C.header)
  g.rectangle("fill", cx + 36, tbY + 3, 32, 24, 3, 3)
  drawPauseIcon(g, cx + 52, tbY + 15, isPaused and C.amber or C.text)

  self:_addBtn("btn_stop", cx + 72, tbY + 3, 32, 24, function() self:stop() end)
  g.setColor(isEdit and C.rowSel or C.header)
  g.rectangle("fill", cx + 72, tbY + 3, 32, 24, 3, 3)
  drawStopIcon(g, cx + 88, tbY + 15, isEdit and C.red or C.text)

  self:_addBtn("btn_step", cx + 108, tbY + 3, 32, 24, function() self:stepFrame() end)
  g.setColor(C.header)
  g.rectangle("fill", cx + 108, tbY + 3, 32, 24, 3, 3)
  drawStepIcon(g, cx + 124, tbY + 15, C.text)

  drawChip(self, g, "top_lay", W - 94, tbY + 4, 86, 22, self.layoutMode == "wide" and "Layout: Wide" or "Layout: Def", self.layoutMode == "wide", function()
    self.layoutMode = (self.layoutMode == "default") and "wide" or "default"
  end, C.cyan)

  -- === 2. CABECERA DEL VIEWPORT CENTRAL (# Scene | Game | Animator | Shader Graph | Sprite Editor) ===
  g.setColor(C.bar)
  g.rectangle("fill", vpX, vpY, vpW, TAB_H)
  drawTab(self, g, "ctab_scene",  vpX,       vpY, 72, "# Scene",       self.centerTab == "scene",    function() self.centerTab = "scene" end)
  drawTab(self, g, "ctab_game",   vpX + 72,  vpY, 58, "Game",          self.centerTab == "game",     function() self.centerTab = "game" end)
  drawTab(self, g, "ctab_anim",   vpX + 130, vpY, 74, "Animator",      self.centerTab == "animator", function() self.centerTab = "animator" end)
  drawTab(self, g, "ctab_shader", vpX + 204, vpY, 92, "Shader Graph",  self.centerTab == "shader",   function() self.centerTab = "shader" end)
  drawTab(self, g, "ctab_sprite", vpX + 296, vpY, 92, "Sprite Editor", self.centerTab == "sprite",   function() self.centerTab = "sprite"; self:_ensureSpriteEditor() end)

  -- Controles contextuales del viewport como ICONOS VECTORIALES compactos + tooltip al pasar el ratón
  local terrOn = w and w.terrainPainter and w.terrainPainter.active
  local vpIcons = {
    { id = "vp_lgt",  tip = "Luces 2D",          active = self.showLightsGizmo,    col = C.amber,  draw = drawLightMiniIcon,   fn = function() self.showLightsGizmo = not self.showLightsGizmo end },
    { id = "vp_col",  tip = "Colliders 2D",      active = self.showCollidersGizmo, col = C.green,  draw = drawColliderIcon,    fn = function() self.showCollidersGizmo = not self.showCollidersGizmo end },
    { id = "vp_grid", tip = "Rejilla (Grid)",    active = self.showGrid,           col = C.blue,   draw = drawGridIcon,        fn = function() self.showGrid = not self.showGrid end },
    { id = "vp_trig", tip = "Volúmenes Trigger", active = self.showTriggers,       col = C.cyan,   draw = drawTriggerMiniIcon, fn = function() self.showTriggers = not self.showTriggers end },
    { id = "vp_f2",   tip = "G-Buffer (F2)",     active = app and (app.view or 0) > 0, col = C.blue, draw = drawLayersIcon,    fn = function() if app then app:keypressed("f2") end end },
    { id = "vp_gi",   tip = "Iluminación GI (F7)", active = app and app.renderer and app.renderer.radiance ~= nil, col = C.accent, draw = drawGIIcon, fn = function() if app then app:keypressed("f7") end end },
    { id = "vp_f8",   tip = "Pincel Terreno (F8)", active = terrOn,                col = C.amber,  draw = drawBrushIcon,       fn = function() if w and w.terrainPainter then w.terrainPainter:keypressed("f8") end end },
  }
  local vx = vpX + vpW - (#vpIcons * 27 + 6)
  if self.activeProfileLab then
    drawChip(self, g, "vp_back_main", vx - 88, vpY + 3, 82, 18, "Volver", false, function() self:closeProfilePreview() end, C.amber)
  end
  local vpTip, vpTipX = nil, nil
  for i, ic in ipairs(vpIcons) do
    local bx = vx + (i - 1) * 27
    local isHov = (self.hoverId == ic.id)
    self:_addBtn(ic.id, bx, vpY + 2, 24, 20, ic.fn)
    if ic.active then
      g.setColor(ic.col[1], ic.col[2], ic.col[3], 0.24)
      g.rectangle("fill", bx, vpY + 2, 24, 20, 3, 3)
      g.setColor(ic.col)
      g.setLineWidth(1)
      g.rectangle("line", bx, vpY + 2, 24, 20, 3, 3)
      ic.draw(g, bx + 12, vpY + 12, ic.col)
    else
      g.setColor(isHov and C.rowHover or C.header)
      g.rectangle("fill", bx, vpY + 2, 24, 20, 3, 3)
      g.setColor(C.border)
      g.setLineWidth(1)
      g.rectangle("line", bx, vpY + 2, 24, 20, 3, 3)
      ic.draw(g, bx + 12, vpY + 12, C.muted)
    end
    if isHov then vpTip, vpTipX = ic.tip, bx end
  end
  if vpTip then
    g.setFont(self.fontSmall)
    local tw = self.fontSmall:getWidth(vpTip) + 12
    local txTip = math.min(vpX + vpW - tw - 4, math.max(vpX + 4, vpTipX - tw * 0.35))
    g.setColor(0.08, 0.09, 0.12, 0.96)
    g.rectangle("fill", txTip, vpY + TAB_H + 4, tw, 19, 3, 3)
    g.setColor(C.blue); g.rectangle("line", txTip, vpY + TAB_H + 4, tw, 19, 3, 3)
    g.setColor(C.text); g.print(vpTip, txTip + 6, vpY + TAB_H + 7)
    g.setFont(self.fontBody)
  end

  -- Barra vertical flotante de herramientas dentro de Scene View con iconos vectoriales descriptivos + tooltips
  if self.centerTab == "scene" then
    local tx, ty = vpX + 10, vpY + TAB_H + 10
    g.setColor(0.10, 0.11, 0.14, 0.94)
    g.rectangle("fill", tx, ty, 32, 206, 5, 5)
    g.setColor(C.border)
    g.setLineWidth(1)
    g.rectangle("line", tx, ty, 32, 206, 5, 5)
    local tools = {
      { id = "hand",    tip = "Mover cámara (Q)",    draw = drawHandIcon,     fn = function() self.activeTool = "hand" end },
      { id = "move",    tip = "Mover objeto (W)",    draw = drawMoveIcon,     fn = function() self.activeTool = "move" end },
      { id = "rotate",  tip = "Rotar objeto (E)",    draw = drawRotateIcon,   fn = function() self.activeTool = "rotate" end },
      { id = "scale",   tip = "Escalar objeto (R)",  draw = drawScaleIcon,    fn = function() self.activeTool = "scale" end },
      { id = "rect",    tip = "Rectángulo 2D (T)",   draw = drawRectToolIcon, fn = function() self.activeTool = "rect" end },
      { id = "terrain", tip = "Pintar terreno (F8)", draw = drawBrushIcon,    fn = function() self.activeTool = "terrain"; if w and w.terrainPainter then w.terrainPainter:keypressed("f8") end end },
      { id = "shader",  tip = "Shader Graph (Nodos)", draw = drawNodesIcon,   fn = function() self.centerTab = "shader" end },
    }
    local hoveredTip, hoveredY = nil, nil
    for i, tl in ipairs(tools) do
      local by = ty + 4 + (i - 1) * 28
      local btnId = "vtool_" .. tl.id
      local isOn = (self.activeTool == tl.id) or (tl.id == "terrain" and terrOn)
      local isHov = (self.hoverId == btnId)
      self:_addBtn(btnId, tx + 3, by, 26, 25, tl.fn)
      g.setColor(isOn and C.rowSel or (isHov and C.rowHover or C.header))
      g.rectangle("fill", tx + 3, by, 26, 25, 3, 3)
      tl.draw(g, tx + 16, by + 12.5, isOn and { 1, 1, 1, 1 } or C.text)
      if isHov then hoveredTip, hoveredY = tl.tip, by end
    end
    if hoveredTip then
      g.setFont(self.fontSmall)
      local tw = self.fontSmall:getWidth(hoveredTip) + 14
      g.setColor(0.08, 0.09, 0.12, 0.96)
      g.rectangle("fill", tx + 38, hoveredY + 2, tw, 21, 4, 4)
      g.setColor(C.blue)
      g.setLineWidth(1)
      g.rectangle("line", tx + 38, hoveredY + 2, tw, 21, 4, 4)
      g.setColor(C.text)
      g.print(hoveredTip, tx + 45, hoveredY + 6)
      g.setFont(self.fontBody)
    end
  end

  -- === 3. PANEL IZQUIERDO SUPERIOR: HIERARCHY (230 px, con botón + Crear y scroll) ===
  g.setColor(C.panel)
  g.rectangle("fill", 0, TOP_H, LEFT_W, midH)
  g.setColor(C.bar)
  g.rectangle("fill", 0, TOP_H, LEFT_W, TAB_H)
  drawTab(self, g, "tab_hier", 0, TOP_H, 102, "Hierarchy", true, function() end)
  drawChip(self, g, "hier_add", LEFT_W - 68, TOP_H + 3, 62, 18, "+ Crear", self.showCreateMenu, function()
    self.showCreateMenu = not self.showCreateMenu
  end, C.blue)

  local hyStart = TOP_H + TAB_H + 4
  if self.showCreateMenu then
    drawChip(self, g, "hc_light", 6, hyStart,      LEFT_W - 12, 20, "+ Luz 2D (PointLight)", false, function() self:createSceneObject("light") end, C.amber)
    drawChip(self, g, "hc_prop",  6, hyStart + 22, LEFT_W - 12, 20, "+ Sprite / Prop 2D",    false, function() self:createSceneObject("prop") end, C.green)
    drawChip(self, g, "hc_trig",  6, hyStart + 44, LEFT_W - 12, 20, "+ Trigger Zone 2D",     false, function() self:createSceneObject("trigger") end, C.cyan)
    hyStart = hyStart + 70
  end

  g.setScissor(0, hyStart, LEFT_W, math.max(1, TOP_H + midH - hyStart))
  local hy = hyStart + 2 - (self.hierScroll or 0)
  local function drawTreeRow(id, indent, label, selected, dotCol, onClick)
    if hy + 19 >= hyStart and hy <= TOP_H + midH then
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
    end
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

  -- MainCamera (como Unity Hierarchy)
  drawTreeRow("h_camera", 0, "MainCamera", self.selectedKind == "camera", C.blue, function()
    self.selectedKind = "camera"; self.selectedIdx = 1; self.selectedEntity = nil
  end)

  -- Jugador
  drawTreeRow("h_player", 0, "Lumen (Player)", self.selectedKind == "player", C.green, function()
    self.selectedKind = "player"; self.selectedIdx = 1; self.selectedEntity = nil
  end)

  -- Luces (todas accesibles con scroll!)
  local lights = (w and w.lights) or {}
  drawTreeRow("fold_lights", 0, (self.folded.lights and "> " or "v ") .. "Luces (" .. #lights .. ")", false, C.amber, function()
    self.folded.lights = not self.folded.lights
  end)
  if not self.folded.lights then
    for i = 1, #lights do
      local l = lights[i]
      drawTreeRow("hlight_" .. i, 14, (l.name or ("Luz " .. i)):sub(1, 22), self.selectedKind == "light" and self.selectedIdx == i, C.amber, function()
        self.selectedKind = "light"; self.selectedIdx = i; self.selectedEntity = nil
      end)
    end
  end

  -- Enemigos
  local enemies = (w and w.enemies) or {}
  drawTreeRow("fold_enemies", 0, (self.folded.enemies and "> " or "v ") .. "Enemigos (" .. #enemies .. ")", false, C.red, function()
    self.folded.enemies = not self.folded.enemies
  end)
  if not self.folded.enemies then
    for i = 1, #enemies do
      local e = enemies[i]
      drawTreeRow("henemy_" .. i, 14, (e.kind or "Enemigo") .. " #" .. i, self.selectedKind == "enemy" and self.selectedIdx == i, C.red, function()
        self.selectedKind = "enemy"; self.selectedIdx = i; self.selectedEntity = nil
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
          self.selectedKind = "prop"; self.selectedIdx = i; self.selectedEntity = nil
        end)
      end
    end
  end
  g.setScissor()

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

  local iy = TOP_H + TAB_H + 8 - (self.rightTab == "inspector" and self.centerTab ~= "sprite" and (self.inspScroll or 0) or 0)
  g.setScissor(rx, TOP_H + TAB_H, RIGHT_W, rH - TAB_H)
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
      local function nudgeRow(idPrefix, label, val, onDec, onInc, col)
        g.setFont(self.fontSmall)
        g.setColor(col or C.muted); g.print(string.format("%s: %d", label, val), rx + 12, iy + 3)
        g.setFont(self.fontBody)
        drawChip(self, g, idPrefix .. "_m4", rx + RIGHT_W - 116, iy, 26, 18, "-4", false, function() onDec(4) end)
        drawChip(self, g, idPrefix .. "_m1", rx + RIGHT_W - 88,  iy, 24, 18, "-",  false, function() onDec(1) end)
        drawChip(self, g, idPrefix .. "_p1", rx + RIGHT_W - 62,  iy, 24, 18, "+",  false, function() onInc(1) end)
        drawChip(self, g, idPrefix .. "_p4", rx + RIGHT_W - 36,  iy, 26, 18, "+4", false, function() onInc(4) end)
        iy = iy + 21
      end

      sectionHeader("sec_sp_rect", "Recorte · X/Y/W/H", false, function() end)
      nudgeRow("sr_x", "X", sp.x, function(d) sp.x = math.max(0, sp.x - d) end, function(d) sp.x = math.min(se.imgW - sp.w, sp.x + d) end)
      nudgeRow("sr_y", "Y", sp.y, function(d) sp.y = math.max(0, sp.y - d) end, function(d) sp.y = math.min(se.imgH - sp.h, sp.y + d) end)
      nudgeRow("sr_w", "W", sp.w, function(d) sp.w = math.max(4, sp.w - d) end, function(d) sp.w = math.min(se.imgW - sp.x, sp.w + d) end)
      nudgeRow("sr_h", "H", sp.h, function(d) sp.h = math.max(4, sp.h - d) end, function(d) sp.h = math.min(se.imgH - sp.y, sp.h + d) end)
      iy = iy + 4

      sectionHeader("sec_sp_piv", "Pivote (Cian)", false, function() end)
      nudgeRow("sp_px", "PX", sp.pivot.x, function(d) sp.pivot.x = math.max(0, sp.pivot.x - d) end, function(d) sp.pivot.x = math.min(sp.w, sp.pivot.x + d) end, C.cyan)
      nudgeRow("sp_py", "PY", sp.pivot.y, function(d) sp.pivot.y = math.max(0, sp.pivot.y - d) end, function(d) sp.pivot.y = math.min(sp.h, sp.pivot.y + d) end, C.cyan)
      drawChip(self, g, "sp_pc", rx + 10,  iy, 76, 20, "Centro", false, function()
        sp.pivot.x, sp.pivot.y = math.floor(sp.w * 0.5), math.floor(sp.h * 0.5)
      end, C.cyan)
      drawChip(self, g, "sp_pf", rx + 92,  iy, 76, 20, "Pies", false, function()
        sp.pivot.x, sp.pivot.y = math.floor(sp.w * 0.5), math.floor(sp.h * 0.92)
      end, C.cyan)
      drawChip(self, g, "sp_pt", rx + 174, iy, 82, 20, "Editar", se.editLayer == "pivot", function()
        se.editLayer = "pivot"
      end, C.cyan)
      iy = iy + 26

      sectionHeader("sec_sp_col", "Collider 2D (Verde)", false, function() end)
      drawChip(self, g, "sp_kbox", rx + 10,  iy, 76, 19, "Box",     (sp.collider.kind or "box") == "box",    function() sp.collider.kind = "box" end, C.green)
      drawChip(self, g, "sp_kcir", rx + 92,  iy, 76, 19, "Círculo", sp.collider.kind == "circle",            function() sp.collider.kind = "circle" end, C.green)
      drawChip(self, g, "sp_ce",   rx + 174, iy, 82, 19, "Editar",  se.editLayer == "collider",              function() se.editLayer = "collider"; se:focusSelected() end, C.green)
      iy = iy + 23
      nudgeRow("sc_x", "CX", sp.collider.x, function(d) sp.collider.x = math.max(0, sp.collider.x - d) end, function(d) sp.collider.x = math.min(sp.w - sp.collider.w, sp.collider.x + d) end, C.green)
      nudgeRow("sc_y", "CY", sp.collider.y, function(d) sp.collider.y = math.max(0, sp.collider.y - d) end, function(d) sp.collider.y = math.min(sp.h - sp.collider.h, sp.collider.y + d) end, C.green)
      nudgeRow("sc_w", "CW", sp.collider.w, function(d) sp.collider.w = math.max(4, sp.collider.w - d) end, function(d) sp.collider.w = math.min(sp.w - sp.collider.x, sp.collider.w + d) end, C.green)
      nudgeRow("sc_h", "CH", sp.collider.h, function(d) sp.collider.h = math.max(4, sp.collider.h - d) end, function(d) sp.collider.h = math.min(sp.h - sp.collider.y, sp.collider.h + d) end, C.green)
      drawChip(self, g, "sp_cf", rx + 10,  iy, 76, 20, "Completo", false, function()
        sp.collider.x, sp.collider.y, sp.collider.w, sp.collider.h = 0, 0, sp.w, sp.h
      end, C.green)
      drawChip(self, g, "sp_cb", rx + 92,  iy, 76, 20, "Base", false, function()
        sp.collider.x, sp.collider.y = math.floor(sp.w * 0.15), math.floor(sp.h * 0.55)
        sp.collider.w, sp.collider.h = math.max(4, math.floor(sp.w * 0.7)), math.max(4, math.floor(sp.h * 0.42))
      end, C.green)
      drawChip(self, g, "sp_ca", rx + 174, iy, 82, 20, "Auto-Alfa", false, function()
        se:fitColliderToAlpha()
      end, C.green)
      iy = iy + 26
    end

    sectionHeader("sec_sp_sl", "Slicer & Exportación", false, function() end)
    g.setColor(C.muted); g.print("Fusión (gap): " .. se.mergeGap .. " px", rx + 12, iy + 2)
    drawChip(self, g, "sp_gm", rx + RIGHT_W - 72, iy, 28, 19, "-", false, function() se.mergeGap = math.max(0, se.mergeGap - 2); se:autoSlice() end)
    drawChip(self, g, "sp_gp", rx + RIGHT_W - 40, iy, 28, 19, "+", false, function() se.mergeGap = math.min(64, se.mergeGap + 2); se:autoSlice() end)
    iy = iy + 23
    drawChip(self, g, "sp_del",  rx + 10,  iy, 118, 22, "Eliminar Caja", false, function() se:deleteSelected() end, C.red)
    drawChip(self, g, "sp_sav",  rx + 134, iy, 122, 22, "Exportar Atlas", false, function() se:exportAtlas(function(l, m) self:log(l, m) end) end, C.green)
    iy = iy + 26
    drawChip(self, g, "sp_clip",  rx + 10,  iy, 118, 22, "Clip -> Anim", false, function() self:createAnimatorClipFromSpriteEditor() end, C.blue)
    drawChip(self, g, "sp_place", rx + 134, iy, 122, 22, "Colocar Scene", false, function() self:startPlacingAsset(se.imagePath) end, C.amber)
  else
  -- Cabecera de objeto seleccionado
  local selObj, selTitle, selX, selY, selRot, selSc = self:_getSelectedTarget()

  g.setColor(C.inputBg)
  g.rectangle("fill", rx + 10, iy, RIGHT_W - 20, 24, 3, 3)
  g.setColor(C.accent)
  g.rectangle("fill", rx + 10, iy, 4, 24, 2, 2)
  g.setFont(self.fontBold)
  g.setColor(C.text)
  g.print(selTitle, rx + 20, iy + 5)
  g.setFont(self.fontBody)
  iy = iy + 28

  -- Fila Tag y Layer (como la cabecera de Inspector en Unity)
  if selObj then
    local tags = { "Untagged", "Player", "Enemy", "Prop", "Trigger" }
    local curTag = selObj.tag or (self.selectedKind == "player" and "Player" or (self.selectedKind == "enemy" and "Enemy" or "Prop"))
    g.setFont(self.fontSmall)
    g.setColor(C.muted); g.print("Tag", rx + 12, iy + 4)
    drawChip(self, g, "insp_tag", rx + 36, iy, 88, 19, curTag, false, function()
      local nxt = 1
      for ti, tv in ipairs(tags) do if tv == curTag then nxt = (ti % #tags) + 1; break end end
      selObj.tag = tags[nxt]
    end)
    g.setColor(C.muted); g.print("Layer", rx + 132, iy + 4)
    local curLayer = selObj.layer or 1
    drawChip(self, g, "insp_lay", rx + 166, iy, 90, 19, "Capa " .. tostring(curLayer), false, function()
      selObj.layer = ((curLayer) % 5) + 1
    end)
    g.setFont(self.fontBody)
    iy = iy + 25
  end

  -- Sección Transform plegable con arrastre numérico (drag-scrubbing) en X e Y
  sectionHeader("sec_tr", "Transform", self.folded.transform, function() self.folded.transform = not self.folded.transform end)
  if not self.folded.transform then
    self:_addBtn("scrub_x", rx + 12, iy, 106, 20, function()
      self.scrub = { axis = "x", startMouseX = self.mouseX, origX = selX, origY = selY }
    end)
    self:_addBtn("scrub_y", rx + 128, iy, 106, 20, function()
      self.scrub = { axis = "y", startMouseX = self.mouseX, origX = selX, origY = selY }
    end)
    g.setColor(C.red);   g.print("X", rx + 14, iy + 3)
    g.setColor(C.inputBg); g.rectangle("fill", rx + 28, iy, 88, 20, 2, 2)
    g.setColor(C.text);  g.print(string.format("%.1f", selX), rx + 34, iy + 3)
    g.setColor(C.green); g.print("Y", rx + 130, iy + 3)
    g.setColor(C.inputBg); g.rectangle("fill", rx + 144, iy, 88, 20, 2, 2)
    g.setColor(C.text);  g.print(string.format("%.1f", selY), rx + 150, iy + 3)
    iy = iy + 26
  end

  if (self.selectedKind == "entity" or self.selectedKind == "prop") and selObj then
    local deg = math.floor(math.deg(selRot or 0) + 0.5)
    g.setColor(C.blue); g.print(string.format("Rot: %d°", deg), rx + 12, iy + 3)
    drawChip(self, g, "tr_rm", rx + RIGHT_W - 110, iy, 30, 20, "-15", false, function() selObj.rotation = (selObj.rotation or 0) - math.rad(15) end)
    drawChip(self, g, "tr_r0", rx + RIGHT_W - 76,  iy, 28, 20, "0°",  false, function() selObj.rotation = 0 end)
    drawChip(self, g, "tr_rp", rx + RIGHT_W - 44,  iy, 32, 20, "+15", false, function() selObj.rotation = (selObj.rotation or 0) + math.rad(15) end)
    iy = iy + 24
    g.setColor(C.amber); g.print(string.format("Escala: %.2f", selSc or 1), rx + 12, iy + 3)
    drawChip(self, g, "tr_sm", rx + RIGHT_W - 76, iy, 28, 20, "-", false, function() selObj.scale = math.max(0.2, (selObj.scale or 1) - 0.15) end)
    drawChip(self, g, "tr_sp", rx + RIGHT_W - 44, iy, 32, 20, "+", false, function() selObj.scale = math.min(3.5, (selObj.scale or 1) + 0.15) end)
    iy = iy + 24
    if self.selectedKind == "entity" then
      -- Componente Collider2D acoplado al propio sprite (como Unity BoxCollider2D / CircleCollider2D)
      sectionHeader("sec_en_col", "Collider2D (Componente)", false, function() end)
      local c2 = selObj.collider2D
      if not c2 then
        c2 = { kind = "circle", offsetX = 0, offsetY = selObj.collisionOffsetY or 0, radius = selObj.collisionRadius or 18, w = 36, h = 36 }
        selObj.collider2D = c2
      end
      drawChip(self, g, "en_sol",  rx + 10,  iy, 68, 19, selObj.solid and "Activo" or "Inactivo", selObj.solid == true, function() selObj.solid = not selObj.solid end, C.green)
      drawChip(self, g, "en_kbox", rx + 84,  iy, 78, 19, "Box",     c2.kind == "box",    function() c2.kind = "box"; selObj.solid = true end, C.green)
      drawChip(self, g, "en_kcir", rx + 168, iy, 88, 19, "Círculo", c2.kind ~= "box",    function() c2.kind = "circle"; selObj.solid = true end, C.green)
      iy = iy + 23
      g.setColor(C.green)
      if c2.kind == "box" then
        g.print(string.format("Box: %dx%d · Off:(%d,%d)", c2.w, c2.h, c2.offsetX, c2.offsetY), rx + 12, iy + 2)
        iy = iy + 20
        drawChip(self, g, "en_wm", rx + 10,  iy, 56, 18, "W -4", false, function() c2.w = math.max(8, c2.w - 4); selObj.collisionRadius = math.max(c2.w, c2.h) * 0.5 end)
        drawChip(self, g, "en_wp", rx + 70,  iy, 56, 18, "W +4", false, function() c2.w = math.min(256, c2.w + 4); selObj.collisionRadius = math.max(c2.w, c2.h) * 0.5 end)
        drawChip(self, g, "en_hm", rx + 132, iy, 58, 18, "H -4", false, function() c2.h = math.max(8, c2.h - 4); selObj.collisionRadius = math.max(c2.w, c2.h) * 0.5 end)
        drawChip(self, g, "en_hp", rx + 194, iy, 62, 18, "H +4", false, function() c2.h = math.min(256, c2.h + 4); selObj.collisionRadius = math.max(c2.w, c2.h) * 0.5 end)
      else
        g.print(string.format("Radio: %.0f · Off:(%d,%d)", c2.radius, c2.offsetX, c2.offsetY), rx + 12, iy + 2)
        drawChip(self, g, "en_cm", rx + RIGHT_W - 66, iy, 26, 19, "-", false, function() c2.radius = math.max(4, c2.radius - 4); selObj.collisionRadius = c2.radius end)
        drawChip(self, g, "en_cp", rx + RIGHT_W - 36, iy, 26, 19, "+", false, function() c2.radius = math.min(180, c2.radius + 4); selObj.collisionRadius = c2.radius end)
      end
      iy = iy + 22
      drawChip(self, g, "en_oym", rx + 10,  iy, 58, 18, "OffY -", false, function() c2.offsetY = c2.offsetY - 4; selObj.collisionOffsetY = c2.offsetY end)
      drawChip(self, g, "en_oyp", rx + 72,  iy, 58, 18, "OffY +", false, function() c2.offsetY = c2.offsetY + 4; selObj.collisionOffsetY = c2.offsetY end)
      drawChip(self, g, "en_foc", rx + 136, iy, 58, 18, "Foco",   false, function() self:frameSelected() end, C.blue)
      drawChip(self, g, "en_del", rx + 198, iy, 58, 18, "Borrar", false, function()
        if w and w.scene and w.scene.remove then w.scene:remove(selObj) end
        self.selectedKind, self.selectedIdx, self.selectedEntity = "player", 1, nil
        self:log("INFO", "Escena: sprite eliminado")
      end, C.red)
      iy = iy + 23
      local hasParent = selObj.parent ~= nil
      drawChip(self, g, "en_par", rx + 10, iy, RIGHT_W - 20, 20,
        hasParent and "Desemparentar (Hijo de Player)" or "Emparentar a Player (Padre->Hijo)",
        hasParent,
        function()
          if w and w.scene and w.scene.setParent and w.player then
            w.scene:setParent(selObj, hasParent and nil or w.player)
            self:log("INFO", hasParent and "Jerarquía: sprite desemparentado" or "Jerarquía: sprite emparentado a Player")
          end
        end, C.cyan)
      iy = iy + 26
    end
  end

  -- Propiedades propias del tipo de GameObject (siempre ANTES de "+ Add Component", como Unity)
  if self.selectedKind == "camera" and selObj then
    sectionHeader("sec_cam2d", "Camera2D · Cinemachine", false, function() end)
    g.setColor(C.blue); g.print(string.format("Zoom: %.2fx", selObj.zoom or 1), rx + 12, iy + 3)
    drawChip(self, g, "cm_zm", rx + RIGHT_W - 72, iy, 28, 19, "-", false, function() if selObj.setZoom then selObj:setZoom((selObj.zoom or 1) - 0.15) end end)
    drawChip(self, g, "cm_zp", rx + RIGHT_W - 40, iy, 28, 19, "+", false, function() if selObj.setZoom then selObj:setZoom((selObj.zoom or 1) + 0.15) end end)
    iy = iy + 23
    g.setColor(C.muted); g.print(string.format("Damping (Follow): %.1f", selObj.followSpeed or 0), rx + 12, iy + 3)
    drawChip(self, g, "cm_fm", rx + RIGHT_W - 72, iy, 28, 19, "-", false, function() selObj.followSpeed = math.max(0, (selObj.followSpeed or 5) - 1) end)
    drawChip(self, g, "cm_fp", rx + RIGHT_W - 40, iy, 28, 19, "+", false, function() selObj.followSpeed = math.min(20, (selObj.followSpeed or 5) + 1) end)
    iy = iy + 23
    g.setColor(C.cyan); g.print(string.format("Dead Zone: %dx%d", selObj.deadZoneW or 0, selObj.deadZoneH or 0), rx + 12, iy + 3)
    drawChip(self, g, "cm_dm", rx + RIGHT_W - 72, iy, 28, 19, "-", false, function() selObj.deadZoneW = math.max(0, (selObj.deadZoneW or 0) - 20); selObj.deadZoneH = math.max(0, (selObj.deadZoneH or 0) - 16) end)
    drawChip(self, g, "cm_dp", rx + RIGHT_W - 40, iy, 28, 19, "+", false, function() selObj.deadZoneW = math.min(400, (selObj.deadZoneW or 0) + 20); selObj.deadZoneH = math.min(260, (selObj.deadZoneH or 0) + 16) end)
    iy = iy + 23
    g.setColor(C.muted); g.print(string.format("Look-Ahead: %.0f px", selObj.lookAhead or 0), rx + 12, iy + 3)
    drawChip(self, g, "cm_lm", rx + RIGHT_W - 72, iy, 28, 19, "-", false, function() selObj.lookAhead = math.max(0, (selObj.lookAhead or 0) - 15) end)
    drawChip(self, g, "cm_lp", rx + RIGHT_W - 40, iy, 28, 19, "+", false, function() selObj.lookAhead = math.min(200, (selObj.lookAhead or 0) + 15) end)
    iy = iy + 25
    drawChip(self, g, "cm_shk", rx + 10,  iy, 118, 22, "Probar Shake", false, function() if selObj.shake then selObj:shake(10, 0.35) end end, C.amber)
    drawChip(self, g, "cm_rst", rx + 134, iy, 122, 22, "Reset Zoom 1x", false, function() if selObj.setZoom then selObj:setZoom(1) end end, C.blue)
    iy = iy + 28
  elseif self.selectedKind == "light" and selObj then
    sectionHeader("sec_l2d", "PointLight2D (Componente)", false, function() end)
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
    drawChip(self, g, "pr_rm", rx + RIGHT_W - 46,  iy, 36, 20, "Del", false, function() self:deleteSelectedObject() end, C.red)
    iy = iy + 28
  elseif self.selectedKind == "player" and w then
    sectionHeader("sec_pctrl", "PlayerController (Componente)", false, function() end)
    g.setColor(C.muted); g.print(string.format("Salud (HP): %.0f / %.0f", w.hp or 100, w.maxHp or 100), rx + 12, iy + 2)
    iy = iy + 18
    g.setColor(C.amber); g.print(string.format("Energía Linterna: %.0f", w.lanternEnergy or 100), rx + 12, iy + 2)
    iy = iy + 24
  end

  -- Componentes añadidos dinámicamente (plegables y reordenables ^ / v / x)
  if selObj and selObj.components then
    local comps = selObj.components
    local order = selObj.componentOrder or {}
    if #order == 0 then
      for k in pairs(comps) do order[#order + 1] = k end
    end
    for _, cKey in ipairs(order) do
      local cVal = comps[cKey]
      if cVal then
        local fKey = "comp_" .. cKey
        local isFold = self.folded[fKey] == true
        self:_addBtn("cfold_" .. cKey, rx + 2, iy, RIGHT_W - 76, 20, function() self.folded[fKey] = not self.folded[fKey] end)
        g.setColor(C.header); g.rectangle("fill", rx + 2, iy, RIGHT_W - 4, 20)
        g.setFont(self.fontBold); g.setColor(C.cyan)
        g.print((isFold and "> " or "v ") .. cKey, rx + 10, iy + 3)
        g.setFont(self.fontBody)
        drawChip(self, g, "cup_" .. cKey, rx + RIGHT_W - 70, iy + 1, 20, 18, "^", false, function() self:_moveComponent(selObj, cKey, -1) end)
        drawChip(self, g, "cdn_" .. cKey, rx + RIGHT_W - 48, iy + 1, 20, 18, "v", false, function() self:_moveComponent(selObj, cKey, 1) end)
        local xBtnId = (cKey == "Light2D" and "c_l_x") or (cKey == "AudioSource2D" and "c_a_x") or (cKey == "ParticleEmitter2D" and "c_p_x") or (cKey == "TriggerZone2D" and "c_t_x") or ("cx_" .. cKey)
        drawChip(self, g, xBtnId, rx + RIGHT_W - 26, iy + 1, 22, 18, "x", false, function() self:_removeComponent(selObj, cKey) end, C.red)
        iy = iy + 23
        if not isFold then
          if cKey == "Light2D" then
            g.setColor(C.amber); g.print(string.format("Radio: %.0f · Int: %.1f", cVal.radius, cVal.intensity), rx + 12, iy + 2)
            drawChip(self, g, "c_l_m", rx + RIGHT_W - 60, iy, 24, 18, "-", false, function() cVal.radius = math.max(60, cVal.radius - 30) end)
            drawChip(self, g, "c_l_p", rx + RIGHT_W - 34, iy, 24, 18, "+", false, function() cVal.radius = math.min(600, cVal.radius + 30) end)
            iy = iy + 22
          elseif cKey == "AudioSource2D" then
            g.setColor(C.blue); g.print("Clip: " .. cVal.clip .. " (" .. cVal.bus .. ")", rx + 12, iy + 2)
            drawChip(self, g, "c_a_t", rx + RIGHT_W - 68, iy, 58, 18, "Probar", false, function()
              if app and app.audio and app.audio.playSfx then app.audio:playSfx(cVal.clip) end
            end, C.blue)
            iy = iy + 22
          elseif cKey == "ParticleEmitter2D" then
            g.setColor(C.accent); g.print("Preset: " .. cVal.preset, rx + 12, iy + 2)
            drawChip(self, g, "c_p_t", rx + RIGHT_W - 58, iy, 48, 18, cVal.active and "On" or "Off", cVal.active, function() cVal.active = not cVal.active end, C.green)
            iy = iy + 22
          elseif cKey == "TriggerZone2D" then
            g.setColor(C.cyan); g.print(string.format("Radio Trigger: %d px", cVal.radius), rx + 12, iy + 2)
            drawChip(self, g, "c_t_m", rx + RIGHT_W - 60, iy, 24, 18, "-", false, function() cVal.radius = math.max(20, cVal.radius - 12) end)
            drawChip(self, g, "c_t_p", rx + RIGHT_W - 34, iy, 24, 18, "+", false, function() cVal.radius = math.min(300, cVal.radius + 12) end)
            iy = iy + 22
          elseif cKey == "Script" then
            g.setColor(C.green); g.print("Archivo: " .. cVal.file, rx + 12, iy + 2)
            iy = iy + 20
          elseif cKey == "Collider2D" then
            g.setColor(C.green); g.print(string.format("Forma: %s · R:%.0f", cVal.kind or "box", cVal.radius or 20), rx + 12, iy + 2)
            iy = iy + 20
          end
        end
      end
    end
  end

  -- Botón "+ Add Component" SIEMPRE AL FINAL de los componentes del GameObject (exacto a Unity)
  if selObj then
    iy = iy + 6
    g.setColor(C.divider); g.line(rx + 12, iy, rx + RIGHT_W - 12, iy); iy = iy + 8
    drawChip(self, g, "insp_add_comp", rx + 18, iy, RIGHT_W - 36, 26,
      self.showAddComponent and "Cerrar Add Component" or "+ Add Component",
      self.showAddComponent,
      function() self.showAddComponent = not self.showAddComponent end, C.blue)
    iy = iy + 30
    if self.showAddComponent then
      local menuItems = {
        { id = "Collider2D",        label = "Collider 2D (Box/Círculo)" },
        { id = "Light2D",           label = "Luz 2D (Light2D)" },
        { id = "AudioSource2D",     label = "Audio 2D (AudioSource)" },
        { id = "ParticleEmitter2D", label = "Partículas 2D (VFX)" },
        { id = "TriggerZone2D",     label = "Trigger Zone 2D" },
        { id = "Script",            label = "Script (C# / Lua)" },
      }
      for _, item in ipairs(menuItems) do
        drawChip(self, g, "addc_" .. item.id, rx + 22, iy, RIGHT_W - 44, 21, "+ " .. item.label, false, function()
          self:_attachComponent(selObj, item.id)
        end)
        iy = iy + 23
      end
    end
  end

  -- Ajustes globales de Escena (plegados al fondo del Inspector para no mezclar con el GameObject)
  iy = iy + 8
  sectionHeader("sec_ren", "Ajustes · Render PBR", self.folded.render, function() self.folded.render = not self.folded.render end)
  if not self.folded.render then
    g.setColor(C.muted); g.print("Calidad: " .. tostring((app and app.quality) or "alta"), rx + 12, iy + 3)
    drawChip(self, g, "insp_q", rx + RIGHT_W - 82, iy, 70, 20, "Cambiar", false, function() if app then app:keypressed("q") end end)
    iy = iy + 24
    local exp = (w and w.frame and w.frame.exposure) or 1.24
    g.setColor(C.muted); g.print(string.format("Exposición HDR: %.2f", exp), rx + 12, iy + 3)
    drawChip(self, g, "ex_m", rx + RIGHT_W - 72, iy, 28, 20, "-", false, function() if w and w.frame then w.frame.exposure = math.max(0.5, (w.frame.exposure or 1.2) - 0.1) end end)
    drawChip(self, g, "ex_p", rx + RIGHT_W - 40, iy, 28, 20, "+", false, function() if w and w.frame then w.frame.exposure = math.min(2.2, (w.frame.exposure or 1.2) + 0.1) end end)
    iy = iy + 26
  end

  sectionHeader("sec_aud", "Ajustes · Audio Buses", self.folded.audio, function() self.folded.audio = not self.folded.audio end)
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
  g.setScissor()

  -- === 5. DOCK INFERIOR COMPLETO (Project | Console | Profiler, exactamente como Unity 6) ===
  local by = H - curBotH - STAT_H
  local dockW = W - RIGHT_W

  if curBotH > 0 then
    g.setColor(C.panelDark)
    g.rectangle("fill", 0, by, dockW, curBotH)
    g.setColor(C.bar)
    g.rectangle("fill", 0, by, dockW, TAB_H)
    drawTab(self, g, "btab_proj", 0,   by, 90, "Project",  self.bottomLeftTab == "project",  function() self.bottomLeftTab = "project" end)
    drawTab(self, g, "btab_cons", 90,  by, 90, "Console",  self.bottomLeftTab == "console",  function() self.bottomLeftTab = "console" end)
    drawTab(self, g, "btab_prof", 180, by, 90, "Profiler", self.bottomLeftTab == "profiler", function() self.bottomLeftTab = "profiler"; self.bottomRightTab = "profiler" end)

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
        self:_addBtn("pf_" .. fld, 4, fy, 152, 19, function() self.projectFolder = fld; self.projScroll = 0 end)
        if isSel then g.setColor(C.rowSel); g.rectangle("fill", 4, fy, 152, 19) end
        g.setColor(C.amber); g.rectangle("fill", 9, fy + 5, 9, 7, 1, 1)
        g.setFont(self.fontSmall)
        g.setColor(C.text);  g.print(fld:gsub("^assets/", ""):gsub("^src/", ""), 23, fy + 3)
        fy = fy + 20
      end
      g.setColor(C.divider); g.line(160, by + TAB_H, 160, by + curBotH)
      g.setColor(C.bar); g.rectangle("fill", 161, by + TAB_H, dockW - 161, 20)
      g.setFont(self.fontSmall)
      g.setColor(C.muted)
      g.print("EVOL > " .. self.projectFolder:gsub("/", " > "), 168, by + TAB_H + 4)
      if self.selectedAsset and self.selectedAsset:lower():match("%.png$") then
        drawChip(self, g, "proj_edit",  dockW - 192, by + TAB_H + 1, 86, 18, "Sprite Editor", false, function()
          self.centerTab = "sprite"
          local se = self:_ensureSpriteEditor()
          se:loadImage(self.selectedAsset, true)
          self:log("INFO", "SpriteEditor: abierto " .. self.selectedAsset)
        end, C.blue)
        drawChip(self, g, "proj_place", dockW - 102, by + TAB_H + 1, 96, 18, "+ Colocar Escena", self.placeAsset ~= nil, function()
          self:startPlacingAsset(self.selectedAsset)
        end, C.green)
      end

      local files = self:_listProjectFiles(self.projectFolder)
      local areaX, areaY = 168, by + TAB_H + 26
      local cardW, cardH = 92, 68
      local cols = math.max(3, math.floor((dockW - 176) / (cardW + 8)))
      g.setScissor(161, by + TAB_H + 21, dockW - 161, curBotH - TAB_H - 22)
      for i = 1, #files do
        local fname = files[i]
        local fullPath = self.projectFolder .. "/" .. fname
        local colIdx = (i - 1) % cols
        local rowIdx = math.floor((i - 1) / cols)
        local cxCard = areaX + colIdx * (cardW + 8)
        local cyCard = areaY + rowIdx * (cardH + 8) - (self.projScroll or 0)
        if cyCard + cardH >= by + TAB_H + 20 and cyCard <= by + curBotH then
          local ext = (fname:match("%.([^%.]+)$") or "dir"):lower()
          local isAssetSel = (self.selectedAsset == fullPath)
          self:_addBtn("asset_" .. i, cxCard, cyCard, cardW, cardH, function()
            self.selectedAsset = fullPath
            if ext == "png" then
              self.assetDrag = { path = fullPath, startX = self.mouseX, startY = self.mouseY, dragging = false }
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
            local sc = math.min(64 / math.max(1, tw), 38 / math.max(1, th))
            g.setColor(1, 1, 1, 1)
            g.draw(thumb, cxCard + math.floor((cardW - tw * sc) * 0.5), cyCard + 6 + math.floor((38 - th * sc) * 0.5), 0, sc, sc)
          else
            local badgeCol = ext == "lua" and C.blue
              or (ext == "glsl" and { 0.72, 0.44, 0.96, 1.0 })
              or (ext == "cs" and C.green)
              or ((ext == "png" or ext == "svg") and C.amber)
              or C.muted
            g.setColor(badgeCol[1], badgeCol[2], badgeCol[3], 0.22)
            g.rectangle("fill", cxCard + 28, cyCard + 8, 36, 32, 4, 4)
            g.setColor(badgeCol)
            g.rectangle("line", cxCard + 28, cyCard + 8, 36, 32, 4, 4)
            g.printf(ext:upper():sub(1, 4), cxCard + 28, cyCard + 18, 36, "center")
          end
          g.setColor(C.text)
          g.printf(fname:sub(1, 14), cxCard + 2, cyCard + 48, cardW - 4, "center")
        end
      end
      g.setScissor()
      g.setFont(self.fontBody)
    elseif self.bottomLeftTab == "console" then
      g.setColor(C.bar); g.rectangle("fill", 0, by + TAB_H, dockW, 22)
      drawChip(self, g, "con_clr", 6,   by + TAB_H + 2, 54, 18, "Limpiar", false, function() self.logs = {} end)
      drawChip(self, g, "con_all", 66,  by + TAB_H + 2, 46, 18, "Todo",    self.consoleFilter == "ALL",   function() self.consoleFilter = "ALL" end, C.blue)
      drawChip(self, g, "con_inf", 116, by + TAB_H + 2, 46, 18, "Info",    self.consoleFilter == "INFO",  function() self.consoleFilter = "INFO" end, C.green)
      drawChip(self, g, "con_wrn", 166, by + TAB_H + 2, 48, 18, "Warn",    self.consoleFilter == "WARN",  function() self.consoleFilter = "WARN" end, C.amber)
      drawChip(self, g, "con_err", 218, by + TAB_H + 2, 50, 18, "Error",   self.consoleFilter == "ERROR", function() self.consoleFilter = "ERROR" end, C.red)

      local ly = by + TAB_H + 26
      g.setFont(self.fontSmall)
      local shown = {}
      for _, item in ipairs(self.logs) do
        if self.consoleFilter == "ALL" or item.level == self.consoleFilter then shown[#shown + 1] = item end
      end
      local startIdx = math.max(1, #shown - 6)
      for i = startIdx, #shown do
        local item = shown[i]
        g.setColor(item.level == "ERROR" and C.red or (item.level == "WARN" and C.amber or C.green))
        g.print("[" .. item.level .. "]", 10, ly)
        g.setColor(C.text)
        g.print(item.msg:sub(1, 120), 60, ly)
        ly = ly + 19
      end
      g.setFont(self.fontBody)
    else
      local sum = self.profiler:getSummary()
      local px, py = 14, by + TAB_H + 8
      g.setColor(C.amber)
      g.print(string.format("%.1f FPS · %.2f ms (p95 %.2f ms) · DrawCalls: %d · VRAM: %.1f MB",
        sum.fps, sum.avgMs, sum.p95Ms, (stats and stats.drawCalls) or sum.drawCalls, sum.textureMemMB), px, py)
      local gx, gy, gw, gh = px, py + 24, dockW - 28, 108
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
  end

  -- Divisores nítidos estilo IDE (2 px)
  g.setColor(C.divider)
  g.setLineWidth(2)
  g.line(LEFT_W, TOP_H, LEFT_W, by)
  g.line(rx, TOP_H, rx, H - STAT_H)
  if curBotH > 0 then
    g.line(0, by, rx, by)
  end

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
    self.playState == "edit" and "MODO EDICIÓN" or (self.playState == "paused" and "PAUSADO" or "PLAY")), 10, H - STAT_H + 5)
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

  -- === 9. PREVISUALIZACIÓN FLOTANTE DE DRAG & DROP DESDE PROJECT BROWSER ===
  if self.assetDrag and self.assetDrag.dragging then
    local ghost = self:_getThumb(self.assetDrag.path)
    if ghost then
      local iw, ih = ghost:getDimensions()
      local sc = math.min(1.0, 96 / math.max(1, math.max(iw, ih)))
      local inVp = (self.mouseX > vpX and self.mouseX < vpX + vpW and self.mouseY > vpY + TAB_H and self.mouseY < vpY + vpH)
      g.setColor(inVp and 0.85 or 0.9, inVp and 1.0 or 0.7, inVp and 0.85 or 0.7, 0.82)
      g.draw(ghost, self.mouseX, self.mouseY, 0, sc, sc, iw * 0.5, ih * 0.9)
      if inVp then
        g.setFont(self.fontSmall)
        g.setColor(0.06, 0.14, 0.08, 0.92)
        g.rectangle("fill", self.mouseX + 12, self.mouseY - 12, 118, 18, 3, 3)
        g.setColor(C.green)
        g.print("+ Soltar en # Scene", self.mouseX + 18, self.mouseY - 10)
        g.setFont(self.fontBody)
      end
    end
  end

  -- === 10B. MENÚS DESPLEGABLES "ARCHIVO v" Y "VENTANA v" (SIEMPRE POR ENCIMA) ===
  if self.showFileMenu then
    local fx, fy, fw = 122, MENU_H + 1, 186
    local items = {
      { id = "top_save",  label = self.dirty and "Guardar* (Ctrl+S)" or "Guardar (Ctrl+S)", fn = function() self.showFileMenu = false; self:quickSave() end },
      { id = "top_load",  label = "Cargar partida",                                           fn = function() self.showFileMenu = false; self:quickLoad() end },
      { id = "top_prof",  label = "Perfiles de Vista 2D...",                                  fn = function() self.showFileMenu = false; self.showProfilesModal = true end },
      { id = "top_lay_m", label = "Layout: " .. (self.layoutMode == "wide" and "Default" or "Wide"), fn = function() self.showFileMenu = false; self.layoutMode = (self.layoutMode == "default") and "wide" or "default" end },
      { id = "top_close", label = "Salir de Studio (F10)",                                    fn = function() self.showFileMenu = false; self:toggle() end },
    }
    local fh = #items * 26 + 8
    g.setColor(0.10, 0.11, 0.14, 0.98)
    g.rectangle("fill", fx, fy, fw, fh, 5, 5)
    g.setColor(C.blue); g.setLineWidth(1); g.rectangle("line", fx, fy, fw, fh, 5, 5)
    for i, it in ipairs(items) do
      local iyItem = fy + 4 + (i - 1) * 26
      self:_addBtn(it.id, fx + 4, iyItem, fw - 8, 22, it.fn)
      if self.hoverId == it.id then g.setColor(C.rowSel); g.rectangle("fill", fx + 4, iyItem, fw - 8, 22, 3, 3) end
      g.setColor(C.text); g.print(it.label, fx + 12, iyItem + 4)
    end
  end
  if self.showWindowMenu then
    local fx, fy, fw = 200, MENU_H + 1, 174
    local items = {
      { id = "win_sc", label = "# Scene",       fn = function() self.showWindowMenu = false; self.centerTab = "scene" end },
      { id = "win_gm", label = "Game",          fn = function() self.showWindowMenu = false; self.centerTab = "game" end },
      { id = "win_an", label = "Animator",      fn = function() self.showWindowMenu = false; self.centerTab = "animator" end },
      { id = "win_sg", label = "Shader Graph",  fn = function() self.showWindowMenu = false; self.centerTab = "shader" end },
      { id = "win_sp", label = "Sprite Editor", fn = function() self.showWindowMenu = false; self.centerTab = "sprite"; self:_ensureSpriteEditor() end },
      { id = "win_pr", label = "Profiler",      fn = function() self.showWindowMenu = false; self.bottomLeftTab = "profiler" end },
    }
    local fh = #items * 24 + 8
    g.setColor(0.10, 0.11, 0.14, 0.98)
    g.rectangle("fill", fx, fy, fw, fh, 5, 5)
    g.setColor(C.blue); g.setLineWidth(1); g.rectangle("line", fx, fy, fw, fh, 5, 5)
    for i, it in ipairs(items) do
      local iyItem = fy + 4 + (i - 1) * 24
      self:_addBtn(it.id, fx + 4, iyItem, fw - 8, 20, it.fn)
      if self.hoverId == it.id then g.setColor(C.rowSel); g.rectangle("fill", fx + 4, iyItem, fw - 8, 20, 3, 3) end
      g.setColor(C.text); g.print(it.label, fx + 12, iyItem + 3)
    end
  end

  -- === 10. AVISO MODAL DE CAMBIOS SIN GUARDAR ===
  if self.unsavedModal then
    g.setColor(0.03, 0.04, 0.06, 0.76)
    g.rectangle("fill", 0, 0, W, H)
    local mw, mh = 460, 152
    local mx, my = math.floor((W - mw) * 0.5), math.floor((H - mh) * 0.5)
    g.setColor(C.panel)
    g.rectangle("fill", mx, my, mw, mh, 8, 8)
    g.setColor(C.amber)
    g.setLineWidth(1.5)
    g.rectangle("line", mx, my, mw, mh, 8, 8)
    g.setFont(self.fontBold)
    g.setColor(C.amber)
    g.print("Cambios sin guardar", mx + 18, my + 14)
    g.setFont(self.fontBody)
    g.setColor(C.text)
    g.printf(self.unsavedModal.title, mx + 18, my + 44, mw - 36, "left")
    drawChip(self, g, "uns_save", mx + 18,  my + mh - 42, 154, 28, "Guardar y continuar", true, function()
      local cb = self.unsavedModal and self.unsavedModal.onContinue
      self:quickSave()
      self.unsavedModal = nil
      if cb then cb() end
    end, C.green)
    drawChip(self, g, "uns_disc", mx + 182, my + mh - 42, 130, 28, "Descartar", false, function()
      local cb = self.unsavedModal and self.unsavedModal.onContinue
      self.dirty = false
      self.unsavedModal = nil
      if cb then cb() end
    end, C.red)
    drawChip(self, g, "uns_canc", mx + 322, my + mh - 42, 120, 28, "Cancelar", false, function()
      self.unsavedModal = nil
    end)
  end

  g.pop()
end

function StudioUI:mousepressed(x, y, button)
  self.mouseX, self.mouseY = x, y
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
  if self.open and self.centerTab == "scene" and self.sceneDrag then
    local d = self.sceneDrag
    local w = self.app and self.app.world
    local cam = w and w.camera
    if d.tool == "pan" and cam and cam.moveTo then
      local zoom = cam.zoom or 1
      cam:moveTo(d.origCamX - (x - d.startMouseX) / zoom, d.origCamY - (y - d.startMouseY) / zoom)
    elseif d.tool == "rotate" and d.obj and (self.selectedKind == "entity" or self.selectedKind == "prop") then
      local cx, cy = d.origX, d.origY
      if cam and cam.toScreen then cx, cy = cam:toScreen(d.origX, d.origY) end
      d.obj.rotation = math.atan2(y - cy, x - cx)
      self:markDirty("rotate")
    elseif (d.tool == "scale" or d.tool == "rect") and d.obj and (self.selectedKind == "entity" or self.selectedKind == "prop") then
      d.obj.scale = math.max(0.2, math.min(3.5, d.origScale + (x - d.startMouseX) * 0.008))
      self:markDirty("scale")
    else
      local wx, wy = x, y
      if cam and cam.toWorld then wx, wy = cam:toWorld(x, y) end
      self:_setSelectedPos(d.origX + (wx - d.startWorldX), d.origY + (wy - d.startWorldY))
      self:markDirty("move")
    end
    return true
  end
  if self.open and self.centerTab == "shader" and self.shaderEditor then
    return self.shaderEditor:mousepressed(x - LEFT_W, y - (TOP_H + TAB_H), button)
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor then
    local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
    if x > LEFT_W and x < W - RIGHT_W and y > TOP_H + TAB_H and y < H - BOT_H - STAT_H then
      return self.spriteEditor:mousepressed(x - LEFT_W, y - (TOP_H + TAB_H), button)
    end
  elseif self.open and self.centerTab == "scene" then
    local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
    if x > LEFT_W and x < W - RIGHT_W and y > TOP_H + TAB_H and y < H - BOT_H - STAT_H then
      local w = self.app and self.app.world
      local cam = w and w.camera
      -- Navegación libre de cámara estilo Unity 6: Botón Derecho (RMB), Central (MMB) o herramienta Mano (Q)
      if (button == 2 or button == 3 or (button == 1 and self.activeTool == "hand")) and cam then
        self.sceneDrag = {
          tool = "pan",
          startMouseX = x, startMouseY = y,
          origCamX = cam.x or 0, origCamY = cam.y or 0,
        }
        return true
      end
      if button == 1 then
        if self.placeAsset then
          self:placePropAtScreen(x, y)
          return true
        end
        if self.activeTool ~= "terrain" and not self.activeProfileLab then
          local altDown = evol and evol.keyboard and evol.keyboard.isDown and evol.keyboard.isDown("lalt", "ralt")
          if self:_pickSceneObject(x, y, altDown) then
            local obj, _, ox, oy, orot, osc = self:_getSelectedTarget()
            local wx, wy = x, y
            if cam and cam.toWorld then wx, wy = cam:toWorld(x, y) end
            self.sceneDrag = {
              tool = self.activeTool,
              obj = obj,
              startMouseX = x, startMouseY = y,
              startWorldX = wx, startWorldY = wy,
              origX = ox, origY = oy,
              origRot = orot or 0,
              origScale = osc or 1,
            }
            return true
          end
        end
      end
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
  if self.scrub then
    local dx = (x - self.scrub.startMouseX) * 1.5
    if self.scrub.axis == "x" then
      self:_setSelectedPos(self.scrub.origX + dx, self.scrub.origY)
    else
      self:_setSelectedPos(self.scrub.origX, self.scrub.origY + dx)
    end
    self:markDirty("scrub")
    return true
  end
  if self.assetDrag then
    if not self.assetDrag.dragging and ((x - self.assetDrag.startX) ^ 2 + (y - self.assetDrag.startY) ^ 2) >= 64 then
      self.assetDrag.dragging = true
      if self.centerTab ~= "scene" then self.centerTab = "scene" end
    end
    return true
  end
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
  if self.open and self.centerTab == "scene" and self.sceneDrag then
    local d = self.sceneDrag
    local w = self.app and self.app.world
    local cam = w and w.camera
    if d.tool == "pan" and cam and cam.moveTo then
      local zoom = cam.zoom or 1
      cam:moveTo(d.origCamX - (x - d.startMouseX) / zoom, d.origCamY - (y - d.startMouseY) / zoom)
    elseif d.tool == "rotate" and d.obj and (self.selectedKind == "entity" or self.selectedKind == "prop") then
      local cx, cy = d.origX, d.origY
      if cam and cam.toScreen then cx, cy = cam:toScreen(d.origX, d.origY) end
      d.obj.rotation = math.atan2(y - cy, x - cx)
      self:markDirty("rotate")
    elseif (d.tool == "scale" or d.tool == "rect") and d.obj and (self.selectedKind == "entity" or self.selectedKind == "prop") then
      d.obj.scale = math.max(0.2, math.min(3.5, d.origScale + (x - d.startMouseX) * 0.008))
      self:markDirty("scale")
    else
      local wx, wy = x, y
      if cam and cam.toWorld then wx, wy = cam:toWorld(x, y) end
      self:_setSelectedPos(d.origX + (wx - d.startWorldX), d.origY + (wy - d.startWorldY))
      self:markDirty("move")
    end
    return true
  end
  if self.open and self.centerTab == "shader" and self.shaderEditor then
    return self.shaderEditor:mousemoved(x - LEFT_W, y - (TOP_H + TAB_H))
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor then
    return self.spriteEditor:mousemoved(x - LEFT_W, y - (TOP_H + TAB_H))
  end
  return false
end

function StudioUI:mousereleased(x, y, button)
  if self.sceneDrag and self.sceneDrag.tool == "move" then
    local d = self.sceneDrag
    local kind, idx, ent = self.selectedKind, self.selectedIdx, self.selectedEntity
    self:pushUndo({ kind = "move", ox = d.origX, oy = d.origY, apply = function(ox, oy)
      self.selectedKind, self.selectedIdx, self.selectedEntity = kind, idx, ent
      self:_setSelectedPos(ox, oy)
    end })
  end
  self.sceneDrag = nil
  self.scrub = nil
  if self.scrub then
    local dx = (x - self.scrub.startMouseX) * 1.5
    if self.scrub.axis == "x" then
      self:_setSelectedPos(self.scrub.origX + dx, self.scrub.origY)
    else
      self:_setSelectedPos(self.scrub.origX, self.scrub.origY + dx)
    end
    self:markDirty("scrub")
    return true
  end
  if self.assetDrag then
    local drag = self.assetDrag
    self.assetDrag = nil
    if drag.dragging then
      local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
      local curBotH = (self.layoutMode == "wide") and 0 or BOT_H
      if x > LEFT_W and x < W - RIGHT_W and y > TOP_H + TAB_H and y < H - curBotH - STAT_H then
        self.placeAsset = drag.path
        self:placePropAtScreen(x, y)
        return true
      end
    end
  end
  if self.showMenuPreview and self.menuCanvas then
    return self.menuCanvas:mousereleased(x, y, button)
  end
  if self.open and self.centerTab == "scene" and self.sceneDrag then
    local d = self.sceneDrag
    local w = self.app and self.app.world
    local cam = w and w.camera
    if d.tool == "pan" and cam and cam.moveTo then
      local zoom = cam.zoom or 1
      cam:moveTo(d.origCamX - (x - d.startMouseX) / zoom, d.origCamY - (y - d.startMouseY) / zoom)
    elseif d.tool == "rotate" and d.obj and (self.selectedKind == "entity" or self.selectedKind == "prop") then
      local cx, cy = d.origX, d.origY
      if cam and cam.toScreen then cx, cy = cam:toScreen(d.origX, d.origY) end
      d.obj.rotation = math.atan2(y - cy, x - cx)
      self:markDirty("rotate")
    elseif (d.tool == "scale" or d.tool == "rect") and d.obj and (self.selectedKind == "entity" or self.selectedKind == "prop") then
      d.obj.scale = math.max(0.2, math.min(3.5, d.origScale + (x - d.startMouseX) * 0.008))
      self:markDirty("scale")
    else
      local wx, wy = x, y
      if cam and cam.toWorld then wx, wy = cam:toWorld(x, y) end
      self:_setSelectedPos(d.origX + (wx - d.startWorldX), d.origY + (wy - d.startWorldY))
      self:markDirty("move")
    end
    return true
  end
  if self.open and self.centerTab == "shader" and self.shaderEditor then
    return self.shaderEditor:mousereleased(x - LEFT_W, y - (TOP_H + TAB_H), button)
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor then
    return self.spriteEditor:mousereleased(x - LEFT_W, y - (TOP_H + TAB_H), button)
  end
  return false
end

function StudioUI:wheelmoved(dx, dy)
  if not self.open then return false end
  local W, H = (evol and evol.graphics) and evol.graphics.getDimensions() or 1280, 720
  local curBotH = (self.layoutMode == "wide") and 0 or BOT_H
  local mx, my = self.mouseX or 0, self.mouseY or 0
  -- Scroll independiente por panel (Hierarchy, Inspector, Project Browser)
  if mx <= LEFT_W and my > TOP_H and my < H - curBotH - STAT_H then
    self.hierScroll = math.max(0, (self.hierScroll or 0) - dy * 28)
    return true
  elseif mx >= W - RIGHT_W and my > TOP_H and my < H - STAT_H then
    self.inspScroll = math.max(0, (self.inspScroll or 0) - dy * 28)
    return true
  elseif curBotH > 0 and my >= H - curBotH - STAT_H and mx < (W - RIGHT_W) * 0.44 then
    self.projScroll = math.max(0, (self.projScroll or 0) - dy * 28)
    return true
  end
  if self.centerTab == "sprite" and self.spriteEditor then
    return self.spriteEditor:wheelmoved(dy)
  elseif self.centerTab == "scene" and not self.activeProfileLab then
    local w = self.app and self.app.world
    local cam = w and w.camera
    if cam and cam.setZoom then
      cam.minZoom = math.min(cam.minZoom or 0.5, 0.25)
      cam.maxZoom = math.max(cam.maxZoom or 2.0, 3.5)
      cam:setZoom((cam.zoom or 1) * (1.14 ^ dy), self.mouseX, self.mouseY)
      return true
    end
  end
  return false
end

function StudioUI:keypressed(key)
  if self.unsavedModal then
    if key == "escape" then self.unsavedModal = nil; return true end
    return true
  end
  if self.open and evol and evol.keyboard and evol.keyboard.isDown and evol.keyboard.isDown("lctrl", "rctrl") then
    if key == "s" then self:quickSave(); return true
    elseif key == "z" then return self:undo()
    end
  end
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
  elseif self.open and self.centerTab == "sprite" and self.spriteEditor and self.spriteEditor.keypressed then
    if self.spriteEditor:keypressed(key) then return true end
  elseif self.open and self.centerTab == "scene" and self.playState == "edit" then
    if key == "delete" then return self:deleteSelectedObject()
    elseif key == "q" then self.activeTool = "hand"; return true
    elseif key == "w" then self.activeTool = "move"; return true
    elseif key == "e" then self.activeTool = "rotate"; return true
    elseif key == "r" then self.activeTool = "scale"; return true
    elseif key == "t" then self.activeTool = "rect"; return true
    elseif key == "f" then return self:frameSelected()
    end
  end
  return false
end

return StudioUI
