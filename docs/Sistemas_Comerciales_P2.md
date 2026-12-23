# Sistemas Comerciales P2 de EVOL Engine (Editor, Esqueleto 2D y Multijugador)

Los 3 módulos P2 completan el ecosistema de escala de **EVOL Engine** y se exponen directamente en **`evol.*`**:

---

## 1. `SceneEditor` — Editor Visual Unificado (`src/engine/scene_editor_ui.lua`)

Jerarquía de escena (*Hierarchy*), Inspector de propiedades, gizmos 2D de transformación (ejes X rojo / Y verde), historial `Undo`/`Redo` y exportación a `.evol.json`:

```lua
local evol = require("src.engine.evol")
local editor = evol.SceneEditor.new(world, { active = true })

-- Conectar a callbacks de ratón y renderizado:
-- editor:mousepressed(x, y, button, camera)
-- editor:mousemoved(x, y, camera)
-- editor:mousereleased(button)
-- editor:draw(camera)

local jsonEscena = editor:exportJSON({ name = "Nivel 1" })
```

---

## 2. `Skeleton2D` — Animación Esquelética FK / 2-Bone IK (`src/engine/skeleton2d.lua`)

Huesos jerárquicos 2D con Cinemática Directa (FK), Cinemática Inversa analítica de 2 huesos (`solveTwoBoneIK`) y clips por keyframes con *crossfade*:

```lua
local evol = require("src.engine.evol")
local skel = evol.Skeleton2D.new({
  { name = "torso", x = 0,  y = 0, length = 20, angle = 0 },
  { name = "brazo", parent = "torso", x = 0,  y = 0, length = 42, angle = 0 },
  { name = "mano",  parent = "brazo", x = 42, y = 0, length = 36, angle = 0 },
}, { x = 320, y = 240 })

-- Apuntar la mano automáticamente hacia el ratón con 2-Bone IK:
skel:solveTwoBoneIK("brazo", "mano", mouseWorldX, mouseWorldY, false)
skel:draw(camera)
skel:drawDebug(camera)
```

---

## 3. `NetSync` — Multijugador 2D sobre ENet / Loopback (`src/engine/net_sync.lua`)

Replicación Host/Client con **Delta Compression**, **interpolación de entidades remotas** y **RPCs nombrados** (usa `enet` incluido en LÖVE 11.5 o `transport = "memory"` para pruebas locales):

```lua
local evol = require("src.engine.evol")
local host = evol.NetSync.new({ role = "host", transport = "enet", tickRate = 20 })
host:startHost("*:27015")

local hero = host:registerEntity("player_1", { x = 100, y = 200, hp = 100 })
host:registerRPC("cast_spell", function(payload) print("Hechizo:", payload.spell) end)

-- En update(dt):
host:update(dt)
```
