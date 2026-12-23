# Animación 2D por fotogramas

Cada instancia de [Animator](../src/engine/animator.lua) conserva su estado, fotograma y tiempo. Una definición se puede compartir entre instancias. Los clips declaran duración por fotograma y pueden repetirse con `loop = true`. Un clip de una sola pasada conserva su pose final hasta que cambia de estado. Las transiciones se evalúan en orden y pueden consultar parámetros de juego y el estado del animador. Las reglas con `onFinish = true` también se evalúan justo al terminar un clip.

## Pivotes y escala

Cada fotograma admite `pivotX` y `pivotY` en píxeles desde la esquina superior izquierda del **PNG original**. El animador aplica el desplazamiento del recorte transparente al dibujarlo. Por defecto utiliza el centro inferior del área visible. `draw(x, y, scale, facing)` coloca el pivote en la posición del mundo y permite reflejar la imagen con `facing = -1`. Usa un mismo factor de escala a lo largo de la secuencia para conservar las proporciones relativas.

- Para personajes, coloca el pivote en la línea de apoyo, bajo el eje del cuerpo. En el aire, usa la posición de apoyo virtual coherente con la pose. En Estación de salto, la posición de dibujo viene del pie del collider.
- Para objetos apoyados, usa la base. Si chispas, proyectiles o humo descentrados alteran los límites visibles, indica el pivote en la base física del objeto.
- Para comprobar una secuencia, reproduce todas sus poses en los dos sentidos y compara el punto de contacto. En Estación de salto, **F3** muestra el pivote del personaje, su estado y el índice de fotograma.

## Ejemplos reutilizables

| Ejemplo | Disparador | Comportamiento |
| --- | --- | --- |
| Personaje | Velocidad, contacto con suelo y aterrizaje | Reposo, carrera, subida, caída y aterrizaje. La carrera emite marcadores de pisada. |
| Trampolín | Lanzamiento confirmado por la física | Reproduce una compresión y un rebote. Vuelve al reposo al acabar. |
| Portal | Cambio efectivo de la compuerta | Abre y cierra por fotogramas. Al invertir el movimiento mantiene la pose actual. |
| Antorcha | Tiempo | Repite el fuego con una escala común y base alineada. |
| Escarabajo | Tiempo | Ciclo de marcha con orientación según el sentido de desplazamiento de la decoración. |

Los marcadores se recogen con `drainEvents()`. Cada evento indica nombre, estado e índice del fotograma. La cola admite hasta 128 eventos pendientes. Los marcadores son apropiados para audio y VFX. La física sigue determinando lanzamientos, contactos y el estado efectivo de la compuerta. Las definiciones de la demo viven en [platformer_animations.lua](../src/demo/platformer_animations.lua).

### Añadir una secuencia

Carga los sprites una vez al preparar la escena. Este ejemplo usa los cuatro fotogramas de marcha de un escarabajo. Cada instancia conserva su posición en el clip y se puede dibujar donde lo necesite el juego.

```lua
local Animator = require("src.engine.animator")
local Layout = require("src.engine.sprite_layout")

local walk = { loop = true }
for number = 9, 12 do
  local path = ("assets/examples/sprites/enemies/sprite_%03d.png"):format(number)
  walk[#walk + 1] = { asset = Layout.load(path), duration = 0.125 }
end
local beetle = Animator.new({ initial = "walk", clips = { walk = walk } })

-- En update, pasar segundos.
beetle:update(dt)
-- En draw, colocar la base del sprite en el suelo.
beetle:draw(groundX, groundY, 0.25, facing)
```

Para una acción de una sola pasada, crea un clip sin `loop` y llama a `setState("action", true)` cuando ocurra el evento que la dispara. Una transición condicionada por `anim.finished` puede devolver la instancia a reposo. Para cambiar el pivote de un fotograma concreto, añade `pivotX` y `pivotY` a su definición.

## Secuencias del catálogo

Los números corresponden a `sprite_NNN.png` en el [catálogo de arte de ejemplo](../assets/examples/sprites/README.md).

| Familia | Fotogramas e identificación visual |
| --- | --- |
| Objetos | 002–006, caja que se rompe. 015–020, variantes de cajas y destello. 022–027, muelle. 028–033, bandera. 034–039, portal. 040–047, antorcha y base. 049–055, cañón y proyectil. 056–074, polvo. 075–081, destellos. |
| Enemigos | 001–008, criatura bellota. 009–016, escarabajo. 017–025, baba. 028–036, insecto volador. 037–050, criatura espinosa. 053–061, robot. |

Los rangos pueden tener huecos. Cada grupo reúne poses candidatas de marcha, ataque, impacto o derrota según el arte. Estación de salto usa el ciclo de marcha de un escarabajo decorativo. Ruinas del Dosel usa ciclos de escarabajo, baba y avispa para sus guardianes, además de fotogramas de rotura de cajas y una bandera animada para los puntos de control. [Guardianes](../src/demo/canopy_guards.lua) · [Arte del nivel](../src/demo/canopy_art.lua)

El flujo actual usa PNG recortados y definiciones Lua. El editor visual de estados y pivotes, el importador de secuencias desde atlas, la exposición por MCP y la animación esquelética siguen en el plan.
# Importar una hoja de sprites

`src.engine.sprite_atlas` convierte una imagen y un manifiesto CSV en clips para el animador. Todos los fotogramas comparten una textura.

```csv
atlas,1
walk,1,0,0,32,32,16,30,100,
walk,1,32,0,32,32,16,30,100,footstep
```

Cada fila contiene el nombre del clip, bucle (0 o 1), rectángulo `x,y,ancho,alto`, pivote `x,y` relativo al recorte, duración en milisegundos y evento opcional. Si ambos campos del pivote se dejan vacíos, se usa el centro inferior. El orden de las filas define el orden de reproducción de cada clip.

```lua
local Atlas = require("src.engine.sprite_atlas")
local Animator = require("src.engine.animator")
local clips = Atlas.load("assets/player.png", "assets/player.csv")
local player = Animator.new({ clips = clips, initial = "walk" })
```

---

## Animator Controller: Parámetros, Triggers y Blend Trees 2D

`evol.Animator` (`src/engine/animator.lua`) soporta parámetros persistentes (`SetFloat`, `SetInt`, `SetBool`, `SetTrigger` auto-consumible), condiciones declarativas (`conditions`), `exitTime` (`0..1`), multiplicador de velocidad (`speed`) y **Blend Trees 2D direccionales** para locomoción cenital sin `if/else` manuales:

```lua
local evol = require("src.engine.evol")
local anim = evol.Animator.new({
  initial = "idle",
  clips = clips,
  blendTrees = {
    locomotion = {
      paramX = "moveX", paramY = "moveY",
      children = {
        { clip = "walk_up",    x = 0,  y = -1 },
        { clip = "walk_down",  x = 0,  y = 1 },
        { clip = "walk_left",  x = -1, y = 0 },
        { clip = "walk_right", x = 1,  y = 0 },
      },
    },
  },
  transitions = {
    { from = "idle", to = "locomotion", conditions = { { param = "speed", op = ">", value = 0.1 } } },
    { from = "locomotion", to = "idle", conditions = { { param = "speed", op = "<=", value = 0.1 } } },
    { from = "*", to = "attack", conditions = { { param = "attack", op = "trigger" } } },
    { from = "attack", to = "idle", onFinish = true, when = function() return true end },
  },
})

-- En update(dt):
anim:SetFloat("speed", speed)
anim:SetFloat("moveX", dir.x)
anim:SetFloat("moveY", dir.y)
if attackPressed then anim:SetTrigger("attack") end
anim:update(dt)
```


