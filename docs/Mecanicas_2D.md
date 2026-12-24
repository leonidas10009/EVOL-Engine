# Mecánicas Interactivas 2D (`evol.Mechanics2D`)

**EVOL Engine** incluye un conjunto de módulos reutilizables y listos para enchufar (*plug & play*) para construir puzles, plataformas móviles, superficies físicas, rayos láser, portales y combate 2D sin reescribir la lógica base.

Todos los módulos están expuestos directamente en la fachada oficial `evol.*`:

| Módulo en `evol.*` | Archivo fuente | Responsabilidad |
|---|---|---|
| `evol.Mechanics2D` | `src/engine/mechanics/init.lua` | Fachada todo-en-uno (`update` + `draw` unificados) |
| `evol.SignalNetwork` | `src/engine/mechanics/signals.lua` | Placas de presión, palancas, temporizadores, compuertas `AND/OR/NOT/XOR/NAND`, cables y `onChange` |
| `evol.LaserOptics` | `src/engine/mechanics/lasers.lua` | Emisores láser, espejos rotables, oclusión por muros/puertas/cajas y receptores |
| `evol.SurfacePhysics` | `src/engine/mechanics/surfaces.lua` | Hielo, barro, cintas transportadoras, viento, bumpers elásticos y plataformas móviles |
| `evol.PortalSystem` | `src/engine/mechanics/portals.lua` | Portales bidireccionales para jugador, proyectiles y cajas con cooldown anti-bucle |
| `evol.Combat2D` | `src/engine/mechanics/combat.lua` | Proyectiles con rebote elástico, Parry/Deflect, pinchos cíclicos, sierras y torretas Raycast |
| `evol.Geometry2D` | `src/engine/mechanics/geometry.lua` | Colisiones AABB / Círculo-AABB, Raycast contra rectángulos/segmentos y Línea de Visión |

---

## Integración rápida en 10 líneas

```lua
local evol = require("src.engine.evol")

local mech = evol.Mechanics2D.new()

-- 1. Red de señales: 2 placas -> compuerta AND -> puerta
mech.signals:addPlate({ id = "p1", x = 200, y = 200, r = 24 })
mech.signals:addPlate({ id = "p2", x = 200, y = 320, r = 24 })
mech.signals:addGate({ op = "AND", inputs = { "p1", "p2" }, output = "abrir_puerta" })
mech.signals:onChange("abrir_puerta", function(activa)
  print("Puerta abierta:", activa)
end)

-- 2. Superficies, Bumper, Portal y Láser
mech.surfaces:addSurface({ kind = "ice", x = 400, y = 120, w = 260, h = 160 })
mech.surfaces:addBumper({ x = 520, y = 200, r = 22, power = 480 })
mech.portals:addPair({ x = 120, y = 420 }, { x = 680, y = 420, exitDx = -1, exitDy = 0 })
mech.lasers:addEmitter({ x = 80, y = 520, angle = 0 })
mech.lasers:addMirror({ x = 320, y = 520, angle = math.pi * 0.25 })
mech.lasers:addReceiver({ x = 320, y = 660, signal = "laser_ok" })

-- 3. En tu bucle de juego:
function evol.update(dt)
  mech.surfaces:applyToBody(player, dt, inputX, inputY, 235)
  mech:update(dt, {
    player = player,
    walls = walls,
    doors = doors,
    crates = crates,
    onDamage = function(dmg, kx, ky) player:hit(dmg, kx, ky) end,
  })
end

function evol.draw()
  mech:draw(evol.graphics)
end
```

## Probar todas las mecánicas en vivo
Ejecuta la demo interactiva de 6 salas con:
- **`INICIAR_DEMO_MECANICAS.bat`** (doble clic en Windows)
- o desde terminal: `lovec.exe . --mechanics`
