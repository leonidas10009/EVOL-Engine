# Efectos visuales reutilizables

[`src/engine/vfx.lua`](../src/engine/vfx.lua) gestiona efectos breves y emisores continuos. Las definiciones se expresan como datos Lua. Las escenas deciden cuándo dispararlos y dónde dibujarlos. Las [definiciones de ejemplo](../src/demo/vfx_presets.lua) muestran partículas, secuencias de sprites y ondas generadas por shader.

## Probar los ejemplos

| Demo | Qué observar |
| --- | --- |
| `scripts\ejecutar.ps1 --platformer` | Salta y aterriza para generar polvo. Empuja la caja para ver una estela de polvo bajo su base. Usa el trampolín para ver una ráfaga con onda y lleva la caja a la placa para disparar chispas. Pulsa **1**, **2** o **3** para previsualizar polvo, trampolín o chispas junto al personaje. |
| `scripts\ejecutar.ps1 --lighting` | Los braseros usan emisores continuos. Sus chispas se dibujan en emisión y contribuyen al bloom. Con **F4** abierto, pulsa **Espacio** para lanzar un destello de brasero con luz temporal que ilumina la escena durante 0,6 s. El ajuste **Partículas** de **F4** permite desactivar partículas y luces VFX; para cambiar el presupuesto (96, 160 o 256 partículas), cierra el inspector y pulsa `Q` o arranca con `--quality`. |

El polvo al aterrizar usa la velocidad previa a la toma de contacto. La caja crea polvo a intervalos mientras se mueve cerca del suelo. La compuerta dispara chispas al abrirse, una vez por transición.

## Uso desde otro juego

```lua
local VFX = require("src.engine.vfx")
local presets = require("src.demo.vfx_presets")
local fx = VFX.new(presets.platformer, { seed = 164, maxParticles = 192, maxAnimations = 32 })

-- Evento de juego. Las coordenadas están en el espacio del nivel.
fx:play("landing_dust", player.x, player.feetY, { strength = 1.2 })

-- Cada fotograma.
fx:update(dt)
fx:draw("ground")      -- Después del terreno y antes de los personajes.
-- Draw sprites here.
fx:draw("foreground")  -- Después de los personajes y antes de la interfaz.
```

En un renderer diferido se puede pasar `frame.vfx = fx`. El renderer de EVOL Engine conecta las tres capas y añade las luces temporales de `fx.lights` a la pasada de iluminación diferida. En una aplicación con renderizado directo, el juego llama a `draw` con su transformación de cámara ya aplicada; si el efecto incluye `light`, puede dibujar halos aditivos recorriendo `fx.lights` (como hace la demo lateral).

Los emisores continuos se registran con `fx:setEmitter("fire_1", "brazier_embers", x, y)`, usando las definiciones de iluminación. Volver a pasar el ID actualiza su posición. `fx:setEmitter("fire_1")` detiene la emisión y deja que las chispas existentes terminen. `fx:clear()` reinicia todos los efectos, las luces y la semilla al cambiar de escena.

## Componentes y capas

| Componente | Campos principales |
| --- | --- |
| Partículas | Cantidad, rangos de vida, velocidad y tamaño, gravedad, dispersión, color y tamaño final. Se dibujan con un lote por capa. |
| Secuencia de sprites | Imágenes, FPS, ancho y color. Reutiliza imágenes cargadas al inicializar las definiciones. |
| Onda | Diámetro inicial y final, duración y color. Un shader dibuja el anillo con expansión y desvanecimiento. |
| Emisor continuo | Una definición de partículas con frecuencia por segundo y un ID que puede seguir a un objeto. |
| Luz temporal | `light = { life, radius, intensity, color }`. Añade una luz puntual a `fx.lights` al llamar a `play`; se atenúa y desaparece al agotar su vida. |

`ground` sitúa el efecto detrás de los personajes. `foreground` lo sitúa por delante. `emission` es un pase aditivo que alimenta la composición y el bloom. Estas capas se aplican al efecto completo. La oclusión individual de partículas por geometría queda como ampliación.

La vida y las velocidades se expresan en segundos y píxeles. La semilla y la misma secuencia de pasos y eventos reproducen el patrón. Los presupuestos limitan las partículas y las animaciones simultáneas. Al llenarse el presupuesto se descartan nuevas instancias. `fx:count()` devuelve los recuentos activos y `fx.dropped` registra descartes desde la última limpieza.

La suite comprueba límites, cadencia de emisores, limpieza, reproducción con semilla y píxeles de la onda. Las pruebas del plataformas verifican además que el trampolín y la compuerta disparen sus efectos.

## Luces temporales en el render diferido

Una definición puede incluir `light` con `life` (0,01–10 s), `radius` (1–512), `intensity` (0–4) y `color`. Al llamar a `fx:play`, la luz se guarda en `fx.lights` con posición, color, radio e intensidad inicial; `fx:update(dt)` envejece las luces, reduce su intensidad con `(1 - age / life)^2` y las retira al cumplir su vida. El número de luces simultáneas está acotado por `maxAnimations`. `fx.lights` es una lista normal: un juego con render directo puede recorrerla para dibujar halos aditivos.

El renderer diferido de EVOL Engine concatena las luces de `frame.vfx.lights` que tocan la vista a las luces visibles de la escena. Por eso una luz temporal participa en la acumulación de `light`, respeta normales, especulares y oclusores, y se contabiliza en `stats.visibleLights` y `stats.totalLights`. Las luces fuera de la vista solo suman al total.

En `--lighting`, `Presets.lighting.brazier_flare` combina partículas, una onda y una luz cálida (`life = 0.6`, `radius = 420`, `intensity = 1.35`). Con el inspector abierto (**F4**), **Espacio** la dispara en el brasero seleccionado; si la luz seleccionada no es un brasero, usa el primer brasero disponible. El guardado de ajustes no cambia el presupuesto: con el inspector cerrado, `Q` o `--quality=baja`, `media` o `alta` al arrancar fijan el perfil de calidad y `fx:setQuality` limita las partículas a 96, 160 o 256 y ajusta su cadencia. Al desactivar **Partículas** se ocultan las partículas y las luces VFX y se limpia el efecto; con partículas desactivadas, `Espacio` no dispara el destello.

La prueba de integración del renderer dispara una luz VFX, comprueba que ilumina el canvas diferido, que se atenúa al envejecer, que se apaga al expirar y que una luz fuera de la vista no se cuenta como visible. La prueba de iluminación verifica además que el destello del brasero añade la luz al frame, que el presupuesto llega a 256 con calidad alta y que se limpia al desactivar partículas.

## Materiales de partículas mediante grafos

`src.engine.shader_graph` compila tablas de nodos a GLSL. La entrada define tipos, parámetros y conexiones; el compilador rechaza referencias inexistentes, ciclos y más de una salida. Una definición de partículas puede incluir `graph`, `endColor`, `drag` y `stretch`. La máscara del pincel sigue aplicándose al shader del grafo.

`src.engine.vfx_library` incluye llama, humo, chispas, motas mágicas y explosión (`shock_burst`, con luz temporal). Los efectos usan los presupuestos, emisores, luces y capas del sistema VFX existente. Las antorchas visibles de Ruinas del Dosel emiten la llama del grafo y las cajas rompibles usan la explosión. Además, el editor visual de nodos está disponible en `src.engine.shader_graph_editor` (ver [EVOL Shader Graph](Shader_Graph.md)).

## Módulos avanzados de partículas 2D (Shape, Gradients, Noise, Collision y Sub-Emitters)

Cualquier definición de `particles` en `src/engine/vfx.lua` acepta opcionalmente estos 5 módulos comerciales (100 % retrocompatibles):

- **`shape`:** `{ kind = "cone" | "ring" | "circle" | "box" | "line", angle, arc, speed, radius, radialSpeed, width, height, length }`.
- **`colorOverLifetime` y `sizeOverLifetime`:** curvas y gradientes multipunto `{ { 0.0, {1,1,1,1} }, { 0.4, {1,0.6,0.1,0.9} }, { 1.0, {0.1,0.1,0.1,0} } }`.
- **`noise`:** turbulencia orgánica por partícula `{ strength = 45, frequency = 2.2 }` y rotación angular `angularVelocity = { -4, 4 }`.
- **`collision`:** rebote 2D contra `floorY` o un callback `check(x, y) -> hit, nx, ny`, con `bounce`, `dampen`, `maxBounces` y `killOnBounce`.
- **`subEmitters`:** `{ onCollision = "sparks", onDeath = "smoke" }` dispara automáticamente otro efecto al impactar o expirar (con límite de profundidad anti-recursión).


