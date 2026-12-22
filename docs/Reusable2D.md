# Sistemas reutilizables para juegos 2D

Las demos muestran cómo conectar piezas del motor con el contenido de un juego. Estación de salto conserva sus mapas y objetos en CSV. La demo cenital conserva sus materiales y su escena procedural.

El [catálogo de interacciones de plataformas](PlatformerSystems.md) distingue sistemas reutilizables, comportamientos de la demo y trabajo pendiente, con referencias y pruebas de aceptación.

## Controlador de plataformas

[`platformer_controller.lua`](../src/engine/platformer_controller.lua) controla un cuerpo dinámico de Box2D y recibe un eje de movimiento normalizado. Se actualiza antes de cada paso fijo. Incluye aceleración, frenado, límite de caída, detección de suelo, salto variable, tolerancia al salir de un borde y salto anticipado al aterrizar. El juego decide qué entradas usan `pressJump()` y `releaseJump()`, qué hace con `onLand` y cuándo aplica un impulso con `launch(speed)`.

[`moving_platform.lua`](../src/engine/moving_platform.lua) mueve un cuerpo cinemático entre dos puntos, a velocidad configurable. El controlador puede usar el movimiento planificado para que el jugador acompañe la plataforma. El ascensor de Estación de salto usa ambos módulos.

```lua
local move = liftMotion:plan(step)
controller:step(step, inputAxis, move)
liftMotion:apply()
```

Estos pasos van dentro del callback de `physics:update(dt, beforeStep)`. La caja, la placa, la compuerta y el trampolín aportan las reglas del nivel mediante cuerpos, sensores y eventos de la API de física.

## Animación por fotogramas y estados

[`animator.lua`](../src/engine/animator.lua) reproduce clips con tiempo por fotograma. Cada instancia tiene su propio estado. El juego proporciona parámetros a `update(dt, parameters)`, consulta los marcadores con `drainEvents()` y coloca el dibujo con `draw(x, y, scale, facing)`. Estación de salto conecta esta API al movimiento del personaje y a los eventos físicos del trampolín y la compuerta. [Guía, pivotes y secuencias de ejemplo](Animation2D.md)

## Colocación y profundidad cenital

[`topdown.lua`](../src/engine/topdown.lua) ancla el sprite a un punto del suelo con `place(entity, groundX, groundY, pivotOffsetY, rise)`. El desplazamiento visual y la elevación aparente mueven el dibujo hacia arriba. El pivote de profundidad sigue en la coordenada del suelo. El renderer ordena por plano, por el pivote vertical y por ID estable en caso de empate.

La demo usa el módulo al colocar decoración, props, jugador y muros bajos. **F3** permite ver los pivotes cerca del jugador. La elevación de dibujo sirve para tapas, muros y decoraciones. Un puente que admita tránsito simultáneo por arriba y por debajo necesita planos físicos de colisión, además de la profundidad visual.

## Tamaño, cobertura y superficies continuas

[`sprite_layout.lua`](../src/engine/sprite_layout.lua) analiza el canal alfa para seleccionar los límites visibles. `drawFit` encaja un objeto con escala uniforme. `drawAtFeet` ancla un sprite por la base visible. Para fotogramas con un punto de apoyo definido en el arte, el animador admite un pivote explícito. `cover` recorta el encuadre del fondo conservando la proporción. Para terreno continuo, `strip` recorta los márgenes de repetición, usa la misma escala en ambos ejes y recorta la última repetición al borde del collider.

Estación de salto separa los tramos según las dimensiones de los rectángulos del mapa. Los muros estrechos repiten el arte en vertical. Suelo y plataformas lo repiten en horizontal. Solo se unen los tramos que comparten sección, estilo y borde. Una base opaca debajo de cada franja evita que se vea el fondo por píxeles transparentes en la unión. Los saltos entre rectángulos conservan su separación y los colliders se siguen construyendo desde el CSV original.

### Extremos, centro y diagnóstico de juntas

Usa `stripStyle` para definir el extremo inicial, el centro repetible y el extremo final. Puedes cortar los extremos del mismo sprite con `startPixels` y `endPixels` o pasar imágenes independientes con `startAsset` y `endAsset`. Cada pieza mantiene su proporción. Si el tramo es más corto que ambos extremos, se recortan por dentro y conservan sus siluetas exteriores.

```lua
local Layout = require("src.engine.sprite_layout")
local asset = Layout.load("assets/examples/sprites/tiles-and-props/sprite_001.png", {
  analyzeSeams = true,
})
local style = Layout.stripStyle(asset, "x", { startPixels = 12, endPixels = 12 })
local platform = Layout.planStrip(style, 266, 42)

-- Dibujar cada fotograma. Recalcular el plan solo si cambia el tamaño.
Layout.drawStrip(platform, 0, 468)
```

El centro se propone a partir de la cobertura alfa. Si el recorte necesita ajuste, `centerRange = {inicio, fin}` selecciona un intervalo manual en píxeles relativos al área visible. El fondo opaco cubre las juntas internas y deja los extremos transparentes donde corresponde.

En Estación de salto, **F4** muestra las juntas sobre el nivel. Verde indica que la muestra no encontró problemas, ámbar marca diferencias de color y rojo indica transparencia en la junta original. El diagnóstico compara muestras a ambos lados del corte. Ayuda a detectar discontinuidades, pero la continuidad del dibujo se verifica mirando la franja completa. El gris indica que un asset se cargó sin análisis de juntas.

Las pruebas comprueban salto anticipado, tolerancia al borde, cambio de dirección del ascensor, orden por pivote, proporción del sprite y opacidad de las juntas al escalar a 1,5×. La suite completa tiene 76 casos. Las vistas 2D (top, cenital, isométrica…) se documentan en [ViewProfiles.md](ViewProfiles.md) y su catálogo en `src/engine/view_profiles.lua`.

## Sistemas gráficos y de ambiente

Estos módulos siguen la misma idea: datos y estado en Lua, sin depender de la demo concreta.

- [`quality.lua`](../src/engine/quality.lua) define los perfiles `baja`, `media` y `alta` (presupuesto de partículas, cadencia de emisión y resolución del campo de radiancia). `Q` y `--quality` los aplican en la demo: `VFX:setQuality` usa el presupuesto de partículas y `Renderer:setRadiance` recibe la resolución del campo de radiancia.
- [`radiance_cascades.lua`](../src/engine/radiance_cascades.lua) calcula luz indirecta 2D y campo de distancias a partir de oclusores rectangulares y emisores. Se puede activar con `F7` o `--radiance`; el laboratorio independiente es `--radiance-lab`.
- [`environment.lua`](../src/engine/environment.lua) es el director ambiental compartido: perfiles `despejado`, `lluvia`, `tormenta`, `nieve`, `niebla` y `otono`, viento, hora y transiciones suaves. Se activa con `--environment=PERFIL` y `--environment-hour=N`; sus adaptadores son [`weather.lua`](../src/engine/weather.lua) (vista lateral) y [`topdown_weather.lua`](../src/engine/topdown_weather.lua) (vista cenital).
- [`ambient_effects.lua`](../src/engine/ambient_effects.lua) reúne los efectos laterales (lluvia, nieve, niebla, hojas, noche, luciérnagas y rayo) para usarlos por separado o a través de `weather.lua`.
- [`topdown_weather.lua`](../src/engine/topdown_weather.lua) ofrece niebla, sombras, lluvia, nieve, arena, hojas y noche para escenas cenitales; se controla con `1`–`7` o `--topdown-weather=LISTA`.
- [`reactive_clouds.lua`](../src/engine/reactive_clouds.lua) implementa niebla que se deforma al atravesarla y vuelve a su forma con pasos fijos y deformación acotada.
- [`vfx.lua`](../src/engine/vfx.lua), [`vfx_library.lua`](../src/engine/vfx_library.lua) y [`shader_graph.lua`](../src/engine/shader_graph.lua) cubren partículas, emisores, ondas, grafos GLSL y luces temporales que el renderer diferido añade a la pasada de luces. La guía está en [`VFX.md`](VFX.md).
- [`audio.lua`](../src/engine/audio.lua) sintetiza efectos y música ambiental sin archivos externos; `--audio=0|1` silencia el juego y `M` alterna la música.

Los detalles de integración con LÖVE y los controles de `--lighting` están en [iluminación avanzada](AdvancedLighting.md) y [VFX](VFX.md).
