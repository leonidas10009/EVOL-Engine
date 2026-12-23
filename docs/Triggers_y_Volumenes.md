# Sistema de Triggers y Volúmenes (`src/engine/trigger_zone.lua`)

El sistema **`TriggerZone`** de EVOL Engine unifica los patrones de **volúmenes de área** (*Unbound / Global*, *Priority*, *BlendRadius*) y **triggers de eventos** (*Multi-Actor*, *Layer/Tag Filtering*, *Cooldown*, *Histéresis* y *One-Shot*) en un módulo ligero en LuaJIT reutilizable en cualquier juego 2D.

---

## 1. Arquitectura y Capacidades

| Característica | Propiedad en `TriggerZone:add(spec)` | Comportamiento |
| :--- | :--- | :--- |
| **Formas** | `shape = "rect" \| "circle" \| "unbound"` | Rectángulo, círculo o volumen global infinito (`unbound = true`). |
| **Prioridad** | `priority = 0` | Al solaparse dos zonas, prevalece siempre la de mayor prioridad. |
| **Transición suave** | `blendRadius = 40` | Genera un peso continuo `0..1` (*smoothstep*) en el borde exterior para interpolar climas, música o posproceso sin cortes bruscos. |
| **Multi-actor** | `tz:update(x, y, dt, actor, tag)` | Mantiene estado independiente por actor (`activeByActor`), permitiendo que jugador, enemigos y proyectiles disparen triggers simultáneamente sin pisarse. |
| **Filtrado (LayerMask)** | `acceptTags = { "player" }` / `filter = fn` | Ignora actores que no pertenezcan a las etiquetas permitidas. |
| **Anti-parpadeo** | `hysteresis = 20` | Exige alejarse `N` píxeles del borde para disparar `onExit`. |
| **Cooldown y One-Shot** | `cooldown = 1.5`, `once = true` | Evita reactivaciones repetidas o limita emboscadas/diálogos a un solo disparo. |
| **Orden estricto** | `onExit` → `onEnter` → `onStay` | Limpia siempre la zona anterior antes de activar la nueva para evitar mezclas de efectos. |

---

## 2. Ejemplo de Uso (Volumen Global + Zona con BlendRadius + Filtro)

```lua
local TriggerZone = require("src.engine.trigger_zone")
local tz = TriggerZone.new()

-- Volumen base global (prioridad 0)
tz:add({ id = "noche_templo", tag = "biome", unbound = true, priority = 0 })

-- Zona local con transición suave de 60 px solo para el jugador
tz:add({
  id = "santuario_seguro",
  tag = "biome",
  shape = "circle", x = 1536, y = 1195, radius = 180,
  priority = 5,
  blendRadius = 60,
  hysteresis = 16,
  acceptTags = { "player" },
  onEnter = function(z, actor) print("Entrando en zona segura") end,
  onExit  = function(z, actor) print("Saliendo de zona segura") end,
})

-- En update(dt):
tz:update(player.x, player.y, dt, player, "player")

-- Evaluar pila de volúmenes mezclados (de menor a mayor prioridad):
local stack = tz:evaluateVolumeStack(player.x, player.y, "biome")
for _, item in ipairs(stack) do
  -- item.zone.id, item.weight (0..1), item.priority
end
```

---

## 3. Triggers de Eventos Desacoplados (`EventBus`, `delay` y `EventGate`)

Además de zonas y volúmenes, `TriggerZone` incluye un **Bus de Eventos con nombre**, **secuencias declarativas con retardo (`delay`)** y **compuertas lógicas (`addGate`)** para emboscadas, puertas, trampas y puzzles sin acoplar código:

```lua
local TriggerZone = require("src.engine.trigger_zone")
local tz = TriggerZone.new()

-- 1. Suscribir sistemas a eventos por nombre
tz:on("reja_cerrada",   function() gate:close() end)
tz:on("oleada_enemiga", function(p) spawner:spawn(p.count) end)
tz:on("puerta_tesoro",  function() treasureDoor:open() end)

-- 2. Trigger de emboscada con secuencia temporal (0.0s cierra reja -> 0.5s suelta 3 enemigos)
tz:add({
  id = "trampa_cripta",
  shape = "circle", x = 600, y = 400, radius = 80,
  once = true,
  acceptTags = { "player" },
  onEnterActions = {
    { event = "reja_cerrada",   delay = 0 },
    { event = "oleada_enemiga", delay = 0.5, payload = { count = 3 } },
  },
})

-- 3. Compuerta lógica AND: abrir puerta del tesoro solo cuando se pisan las 2 placas
tz:add({ id = "placa_izq", shape = "circle", x = 200, y = 300, radius = 24, once = true, emitOnEnter = "placa_1_ok" })
tz:add({ id = "placa_der", shape = "circle", x = 400, y = 300, radius = 24, once = true, emitOnEnter = "placa_2_ok" })
tz:addGate({
  id = "puzzle_placas",
  listen = { "placa_1_ok", "placa_2_ok" },
  mode = "all",            -- "all" (AND), "any" (OR) o "count" (con required = N)
  emit = "puerta_tesoro",
  delay = 0.2,
})
```

