-- EVOL Engine — Fachada oficial del runtime (`evol`)
-- Abstrae el backend nativo (LÖVE 11.5 / LuaJIT / OpenGL 3.3) bajo la nomenclatura propia
-- del motor (`evol.graphics`, `evol.physics`, `evol.audio`, `evol.load`, `evol.update`, `evol.draw`, ...),
-- además de exponer la API de gameplay estilo Unity (`evol.Vector2`, `evol.Mathf`, `evol.MonoBehaviour`, ...).
--
-- Mantener el puente con `love` encapsulado en este único archivo permite:
--   1. Escribir todo el código del motor y los juegos usando `evol.*`.
--   2. Conservar 100 % de compatibilidad con el ejecutable LÖVE 11.5 sin recompilar C++.
--   3. Facilitar una futura migración de backend sin reescribir el código de los juegos.

local BACKEND_MODULES = {
  graphics   = true,
  audio      = true,
  physics    = true,
  keyboard   = true,
  mouse      = true,
  window     = true,
  timer      = true,
  filesystem = true,
  math       = true,
  image      = true,
  data       = true,
  event      = true,
  system     = true,
  font       = true,
  sound      = true,
  thread     = true,
}

local CALLBACK_KEYS = {
  load          = true,
  update        = true,
  draw          = true,
  resize        = true,
  keypressed    = true,
  keyreleased   = true,
  mousepressed  = true,
  mousereleased = true,
  mousemoved    = true,
  wheelmoved    = true,
  textinput     = true,
  focus         = true,
  visible       = true,
  quit          = true,
  errorhandler  = true,
}

local UNITY_EXPORTS = {
  Mathf                  = true,
  Vector2                = true,
  Time                   = true,
  Color                  = true,
  Random                 = true,
  Transform              = true,
  MonoBehaviour          = true,
  GameObject             = true,
  World                  = true,
  HotReload              = true,
  LayerMask              = true,
  CoroutineRunner        = true,
  WaitForSeconds         = true,
  WaitForSecondsRealtime = true,
  WaitUntil              = true,
  WaitWhile              = true,
  Input                  = true,
  Physics2D              = true,
  Debug                  = true,
}

local P0_MODULES = {
  SceneManager    = "src.engine.scene_manager",
  SaveSystem      = "src.engine.save_system",
  NavGrid         = "src.engine.pathfinding",
  InputMap        = "src.engine.input_map",
  TriggerZone     = "src.engine.trigger_zone",
  Profiler        = "src.engine.profiler",
  ResourceManager = "src.engine.resource_manager",
  I18n            = "src.engine.i18n",
  Dialogue        = "src.engine.dialogue",
  SceneEditor     = "src.engine.scene_editor_ui",
  Skeleton2D      = "src.engine.skeleton2d",
  Animator        = "src.engine.animator",
  NetSync         = "src.engine.net_sync",
  ShaderGraph       = "src.engine.shader_graph",
  ShaderGraphEditor = "src.engine.shader_graph_editor",
  SpriteAtlas       = "src.engine.sprite_atlas",
  SpriteEditor      = "src.engine.sprite_editor",
  Canvas            = "src.engine.ui_canvas",
  ViewProfiles      = "src.engine.view_profiles",
  ProjectTemplates  = "src.engine.project_templates",
  StudioUI          = "src.engine.studio_ui",
  Mechanics2D       = "src.engine.mechanics",
  SignalNetwork     = "src.engine.mechanics.signals",
  LaserOptics       = "src.engine.mechanics.lasers",
  SurfacePhysics    = "src.engine.mechanics.surfaces",
  PortalSystem      = "src.engine.mechanics.portals",
  Combat2D          = "src.engine.mechanics.combat",
  Geometry2D        = "src.engine.mechanics.geometry",
  JSON              = "src.util.json",
}

local unityApiCache = nil
local function getUnityApi()
  if not unityApiCache then
    unityApiCache = require("src.engine.unity_api")
  end
  return unityApiCache
end

local evol = {
  name    = "EVOL Engine",
  version = "1.0",
  backend = "LÖVE 11.5",
}

function evol.getBackend()
  return _G.love
end

function evol.isAvailable()
  return _G.love ~= nil
end

-- Aplica el icono oficial de EVOL Engine a la ventana y barra de tareas de Windows.
-- Útil al arrancar y tras cualquier llamada a `evol.window.setMode(...)`.
function evol.applyWindowIcon(iconPath)
  iconPath = iconPath or "assets/branding/evol-engine-icon.png"
  if not (_G.love and _G.love.window and _G.love.image and _G.love.filesystem) then
    return false
  end
  if not _G.love.filesystem.getInfo(iconPath) then
    return false
  end
  local ok, data = pcall(_G.love.image.newImageData, iconPath)
  if ok and data then
    local applied = pcall(_G.love.window.setIcon, data)
    data:release()
    return applied
  end
  return false
end

setmetatable(evol, {
  __index = function(_, key)
    if BACKEND_MODULES[key] then
      local backend = _G.love
      return backend and backend[key] or nil
    end
    if key == "unity" then
      return getUnityApi()
    end
    if UNITY_EXPORTS[key] then
      return getUnityApi()[key]
    end
    if P0_MODULES[key] then
      return require(P0_MODULES[key])
    end
    return nil
  end,

  __newindex = function(self, key, value)
    rawset(self, key, value)
    if CALLBACK_KEYS[key] and _G.love then
      _G.love[key] = value
    end
  end,
})

-- Registra `evol` globalmente para uso directo en cualquier módulo del motor o juego.
_G.evol = evol

return evol
