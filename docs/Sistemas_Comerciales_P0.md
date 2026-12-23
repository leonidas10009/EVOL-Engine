# Sistemas Comerciales P0 de EVOL Engine

Los 5 módulos P0 completan la infraestructura de producción de **EVOL Engine** y están disponibles directamente desde la fachada oficial **`evol.*`**:

---

## 1. `SceneManager` y Serialización `.evol.json` (`src/engine/scene_manager.lua`)

Gestiona el cambio de escenas con transiciones *fade*, pila de escenas (`pushScene`/`popScene` para pausa/menús) y serialización completa de `World` + `GameObject` + componentes `MonoBehaviour`:

```lua
local evol = require("src.engine.evol")
local sm = evol.SceneManager.new()

sm:register("temple", function(params) return TempleScene.new(params) end)
sm:register("pause",  function() return PauseMenu.new() end)

sm:loadScene("temple")
sm:pushScene("pause")          -- Pausa la escena inferior sin destruirla
sm:popScene()                  -- Reanuda "temple"
sm:transitionTo("temple", { duration = 0.4, params = { level = 2 } })

-- Guardar y restaurar un World completo en JSON
local jsonStr = evol.SceneManager.serializeWorld(world, { level = "temple" })
local restoredWorld, meta = evol.SceneManager.deserializeWorld(jsonStr, { ShadowStalker = ShadowStalker })
```

---

## 2. `SaveSystem` (`src/engine/save_system.lua`)

Sistema de guardado por ranuras JSON con **checksum FNV-1a anti-corrupción** y **migraciones automáticas de versión de esquema**:

```lua
local evol = require("src.engine.evol")
local saves = evol.SaveSystem.new({ dir = "saves", schemaVersion = 2 })

saves:registerMigration(1, function(data)
  data.maxHp = data.maxHp or 100
  return data
end)

saves:save("slot_1", { hp = 90, level = "forest", keys = 2 }, { title = "Bosque del Silencio" })
local data, err, meta = saves:load("slot_1")
```

---

## 3. `NavGrid` — Pathfinding A\* 2D (`src/engine/pathfinding.lua`)

Rejilla de navegación 2D con **A\* en 8 direcciones** (heap binario), prevención de corte de esquinas, costes ponderados y suavizado de ruta (*Line-of-Sight*):

```lua
local evol = require("src.engine.evol")
local nav = evol.NavGrid.new(2240, 1760, 32)

-- Hornea automáticamente sólidos de Scene + agua profunda de Water (respetando puentes!)
nav:bakeFromWorld(scene, water, terrainSplat)

local path = nav:findPath(enemy.x, enemy.y, player.x, player.y, { smooth = true })
if path then
  local nextPoint = path[1]
  -- Mover al enemigo hacia (nextPoint.x, nextPoint.y)
end
```

---

## 4. `Audio` con Buses, Crossfade y Espacialización 2D (`src/engine/audio.lua`)

Mezclador independiente por buses (`master`, `music`, `sfx`, `ambient`), *crossfade* musical al cambiar de zona o entrar en combate y atenuación estéreo 2D por distancia:

```lua
audio:setBusVolume("master", 0.9)
audio:setBusVolume("music", 0.5)
audio:setBusMuted("sfx", false)

-- Crossfade suave de 1.5 s hacia nueva música
audio:playMusicCrossfade(bossTrack, 1.5)
-- En update(dt):
audio:update(dt)

-- SFX espacializado 2D según posición de la fuente y del jugador
audio:playSpatial2D("explosion", fx.x, fx.y, player.x, player.y, 520)
```

---

## 5. `InputMap` — Acciones, Gamepad y Remapeo (`src/engine/input_map.lua`)

Acciones desacopladas con soporte simultáneo de teclado, ratón y mando SDL (*deadzone* configurable) y remapeo persistente:

```lua
local evol = require("src.engine.evol")
local input = evol.InputMap.new()

-- En update(dt):
input:update()
local mx, my = input:getMoveVector()
if input:isActionPressed("Interact") then interact() end

-- Remapear y guardar junto con la partida en SaveSystem
input:rebind("Interact", { { type = "key", code = "e" }, { type = "gamepad", button = "a" } })
local cfg = input:serialize()
```
