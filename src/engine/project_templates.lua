-- EVOL Engine — Generador de Proyectos Plantilla por Perfil de Visualización 2D
-- Crea proyectos ejecutables completos (evol.project.json + scenes/main.evol.json + scripts/PlayerController.lua + README.md)
-- para cada uno de los 7 perfiles oficiales de `src/engine/view_profiles.lua`.

local ViewProfiles = require("src.engine.view_profiles")
local JSON = require("src.util.json")

local ProjectTemplates = {}

ProjectTemplates.catalog = {
  top = {
    slug = "top_arcade",
    title = "Arcade Cenital 2D (Top)",
    genre = "Arcade / Shooter 2D plano",
    movement = "4way",
    accent = "#38BDF8",
  },
  side = {
    slug = "side_platformer",
    title = "Plataformas 2D (Side-Scroller)",
    genre = "Plataformas / Metroidvania con Parallax",
    movement = "platformer",
    accent = "#4ADE80",
  },
  topdown = {
    slug = "topdown_rpg",
    title = "Aventura RPG (Top-Down)",
    genre = "Action-RPG Cenital Elevado",
    movement = "8way",
    accent = "#F59E0B",
  },
  aerial = {
    slug = "aerial_shooter",
    title = "Combate Aéreo (Aérea)",
    genre = "Shooter con Altitud Z y Sombra en Suelo",
    movement = "aerial",
    accent = "#60A5FA",
  },
  isometric = {
    slug = "isometric_tactics",
    title = "Táctico Isométrico (30°)",
    genre = "Estrategia / RPG Isométrico 120°",
    movement = "8way",
    accent = "#C084FC",
  },
  dimetric45 = {
    slug = "dimetric_adventure",
    title = "Aventura Dimétrica (45°)",
    genre = "Exploración Dimétrica 45° / Z 1.15",
    movement = "8way",
    accent = "#FB7185",
  },
  oblique = {
    slug = "oblique_beatemup",
    title = "Beat 'em Up (Oblicua / Caballera)",
    genre = "Acción / Brawler Proyección Caballera",
    movement = "beatEmUp",
    accent = "#F97316",
  },
}

local function ensureDir(path)
  if package.config:sub(1, 1) == "\\" then
    os.execute('mkdir "' .. path:gsub("/", "\\") .. '" >nul 2>nul')
  else
    os.execute('mkdir -p "' .. path .. '" >/dev/null 2>&1')
  end
end

local function writeFile(path, content)
  local f, err = io.open(path, "wb")
  if not f then return false, err end
  f:write(content)
  f:close()
  return true
end

function ProjectTemplates.buildManifest(profileId)
  local prof = assert(ViewProfiles.profiles[profileId], "Perfil desconocido: " .. tostring(profileId))
  local meta = ProjectTemplates.catalog[profileId]
  return {
    format = "evol.project",
    version = 1,
    name = meta.title,
    slug = meta.slug,
    genre = meta.genre,
    viewProfile = prof.id,
    family = prof.family,
    projection = prof.projection,
    depthMode = prof.depthMode,
    parallax = prof.parallax,
    occlusion = prof.occlusion,
    defaultMovement = meta.movement or prof.defaultMovement,
    referenceResolution = { 1280, 720 },
    scenes = {
      { name = "main_menu", title = "Menú Principal", path = "scenes/main_menu.evol.json", enabled = true },
      { name = "main",      title = meta.title,       path = "scenes/main.evol.json",      enabled = true },
    },
  }
end

function ProjectTemplates.buildMainScene(profileId)
  local prof = assert(ViewProfiles.profiles[profileId], "Perfil desconocido: " .. tostring(profileId))
  local meta = ProjectTemplates.catalog[profileId]
  return {
    format = "evol.scene",
    version = 1,
    meta = {
      project = meta.title,
      viewProfile = prof.id,
      movement = meta.movement,
      depthMode = prof.depthMode,
    },
    objects = {
      {
        name = "MainCamera",
        tag = "MainCamera",
        tags = { "MainCamera" },
        layer = 0,
        ignoreRaycast = true,
        colliderRadius = 0,
        active = true,
        x = 640, y = 360, rotation = 0,
        components = {},
      },
      {
        name = "Player",
        tag = "Player",
        tags = { "Player", "Hero" },
        layer = 0,
        ignoreRaycast = false,
        colliderRadius = 18,
        active = true,
        x = 640, y = 380, rotation = 0,
        components = {
          { type = "PlayerController", enabled = true, props = { speed = 220, viewProfile = prof.id, movement = meta.movement } },
        },
      },
      {
        name = "SpawnBeacon",
        tag = "Spawn",
        tags = { "Spawn" },
        layer = 2,
        ignoreRaycast = true,
        colliderRadius = 0,
        active = true,
        x = 640, y = 380, rotation = 0,
        components = {},
      },
    },
  }
end

function ProjectTemplates.buildPlayerScript(profileId)
  local prof = assert(ViewProfiles.profiles[profileId], "Perfil desconocido: " .. tostring(profileId))
  local meta = ProjectTemplates.catalog[profileId]
  return string.format([[-- %s · PlayerController generado por EVOL Engine
-- Perfil de visualización: %s (%s) · Movimiento: %s
local evol = require("src.engine.evol")
local VP = evol.ViewProfiles

local PlayerController = {}
PlayerController.profileId = "%s"
PlayerController.movement = "%s"
PlayerController.speed = 220

function PlayerController.projectToScreen(x, y, z, originX, originY, zoom)
  local p = VP.profiles[PlayerController.profileId]
  local a = p.axes
  zoom = zoom or 1
  return (originX or 0) + (a.x[1] * x + a.y[1] * y + a.z[1] * (z or 0)) * zoom,
         (originY or 0) + (a.x[2] * x + a.y[2] * y + a.z[2] * (z or 0)) * zoom
end

function PlayerController.step(state, inputX, inputY, jumpPressed, dt)
  dt = dt or (1 / 60)
  if PlayerController.movement == "platformer" then
    state.x = (state.x or 0) + inputX * PlayerController.speed * dt
    state.vz = (state.vz or 0) - 980 * dt
    if jumpPressed and (state.z or 0) <= 0.01 then state.vz = 420 end
    state.z = math.max(0, (state.z or 0) + state.vz * dt)
  elseif PlayerController.movement == "aerial" then
    state.x = (state.x or 0) + inputX * PlayerController.speed * dt
    state.y = (state.y or 0) + inputY * PlayerController.speed * dt
    state.z = 1.6 + math.sin((state.t or 0) * 3) * 0.25
    state.t = (state.t or 0) + dt
  else
    local len = math.sqrt(inputX * inputX + inputY * inputY)
    if len > 1 then inputX, inputY = inputX / len, inputY / len end
    state.x = (state.x or 0) + inputX * PlayerController.speed * dt
    state.y = (state.y or 0) + inputY * PlayerController.speed * dt
  end
  return state
end

return PlayerController
]], meta.title, prof.name, prof.projection, meta.movement, prof.id, meta.movement)
end

function ProjectTemplates.generateProject(profileId, baseDir)
  local prof = ViewProfiles.profiles[profileId]
  local meta = ProjectTemplates.catalog[profileId]
  if not (prof and meta) then return false, "Perfil inválido: " .. tostring(profileId) end
  baseDir = baseDir or "projects"
  local root = baseDir .. "/" .. meta.slug
  ensureDir(root)
  ensureDir(root .. "/scenes")
  ensureDir(root .. "/scripts")

  local ok1, err1 = writeFile(root .. "/evol.project.json", JSON.encode(ProjectTemplates.buildManifest(profileId)))
  if not ok1 then return false, err1 end
  local ok2, err2 = writeFile(root .. "/scenes/main.evol.json", JSON.encode(ProjectTemplates.buildMainScene(profileId)))
  if not ok2 then return false, err2 end
  local ok3, err3 = writeFile(root .. "/scripts/PlayerController.lua", ProjectTemplates.buildPlayerScript(profileId))
  if not ok3 then return false, err3 end

  local readme = string.format(
    "# %s\n\n- **Perfil de vista:** `%s` (%s)\n- **Movimiento base:** `%s`\n- **Profundidad:** `%s` · **Parallax:** `%s` · **Oclusión:** `%s`\n\n## Ejecutar vista en vivo\n```bat\n.\\tools\\love-11.5\\love-11.5-win64\\lovec.exe . --profile=%s\n```\n",
    meta.title, prof.name, prof.projection, meta.movement, prof.depthMode,
    prof.parallax and "sí" or "no", prof.occlusion, prof.id
  )
  writeFile(root .. "/README.md", readme)
  return true, root
end

function ProjectTemplates.generateAll(baseDir)
  local created = {}
  for _, pid in ipairs(ViewProfiles.order) do
    local ok, rootOrErr = ProjectTemplates.generateProject(pid, baseDir)
    if not ok then return false, rootOrErr end
    created[#created + 1] = { id = pid, path = rootOrErr }
  end
  return true, created
end

return ProjectTemplates
