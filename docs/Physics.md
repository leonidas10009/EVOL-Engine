# Física 2D

EVOL Engine expone Box2D de LÖVE 11.5 mediante [`src/engine/physics.lua`](../src/engine/physics.lua). El laboratorio usa la nueva API. La demo cenital usa su controlador circular de escena.

## Laboratorio

Desde PowerShell, en la raíz del proyecto:

```powershell
.\scripts\ejecutar.ps1 --physics-lab
```

| Tecla | Acción |
| --- | --- |
| Espacio | Suelta una pelota y una caja. |
| B | Tira del peso suspendido para ver oscilar el muelle. |
| M | Invierte el motor de la guía deslizante. |
| P | Pausa o reanuda la simulación. |
| R | Reinicia el mundo de física. |
| Esc | Sale del laboratorio. |

El naranja indica un sensor. El cian indica cuerpos móviles. El violeta marca anclajes de articulación. El contador aumenta cuando un cuerpo entra en el sensor. La pelota muestra cómo atraviesa el sensor y rebota sobre el suelo.

## Prueba jugable de plataformas

```powershell
.\scripts\ejecutar.ps1 --platformer
```

En **Estación de salto**, muévete con **A/D** o **←/→** y salta con **↑** o **Espacio**. Mantén pulsada la tecla para un salto más alto. **F3** muestra los contornos, los rayos de apoyo, el pivote, el estado de animación y el fotograma del personaje. **R** reinicia y **Esc** sale. La plataforma ámbar te lleva hacia la baliza de meta. Caer bajo el mapa devuelve al personaje al inicio.

El personaje es un cuerpo dinámico con un collider rectangular y rotación fija. El ascensor es cinemático, el terreno usa colliders estáticos y la baliza es un sensor. El controlador incluye tolerancia al saltar justo después de dejar un borde y guarda una pulsación de salto hecha justo antes de aterrizar. Los rectángulos del terreno se leen del [CSV del nivel](../src/demo/levels/jump_station.csv).

La caja, la placa, la compuerta, el trampolín, el ascensor y la baliza se cargan del [CSV de objetos](../src/demo/levels/jump_station_objects.csv). Su primera fila declara la versión. Los centros y tamaños están en píxeles. `target` enlaza la placa con el ID de la compuerta. `speed` se usa para la velocidad de la caja, el impulso del trampolín y la velocidad del ascensor. `limit_y` define la cota superior del ascensor. Para mover la placa con verificación automática, usa el [servidor MCP](MCP.md#editar-la-placa).

- **Trampolín rosa.** El sensor impulsa hacia arriba al jugador al entrar mientras cae.
- **Caja ámbar y placa de presión.** Empuja la caja hasta la placa para abrir la compuerta. Al retirar la caja, la placa se desactiva y la compuerta se cierra cuando el paso queda libre.

La escena usa los [assets de ejemplo del plataformas](../assets/platformer/README.md) para mostrar un personaje animado y nubes. Con **F3** se ve el collider del personaje sobre el sprite.

## API

```lua
local Physics = require("src.engine.physics")
local physics = Physics.new({ gravityY = 650 })

local floor = physics:addBody({ x = 320, y = 450 })
physics:addCollider(floor, "box", { width = 600, height = 20, data = "floor" })

local player = physics:addBody({ type = "dynamic", x = 320, y = 100, fixedRotation = true })
physics:addCollider(player, "circle", { radius = 15, data = "player" })

-- Call this once from the game's update loop.
physics:update(dt)
for _, event in ipairs(physics:drainEvents()) do
  print(event.kind, event.a, event.b, event.sensor)
end

local x, y = player:getPosition()
```

Las posiciones, dimensiones, velocidades lineales y gravedad se pasan en píxeles y segundos. Los ángulos se pasan en radianes. El paso por defecto es de 1/120 s con un máximo de ocho pasos por actualización. Ante un atasco largo se descarta el exceso de tiempo. El juego puede leer posición y rotación de un cuerpo y aplicarlas al sprite que representa.

### Cuerpos y colliders

- **Cuerpos.** `static`, `dynamic` y `kinematic`. Se puede fijar la rotación, ajustar amortiguación lineal y angular, y modificar la escala de gravedad. `bullet` activa el modo de detección continua de Box2D en el cuerpo.
- **Formas.** `box` con ancho, alto y desplazamiento local, `circle` con radio y desplazamiento, `polygon` convexo con hasta ocho vértices y `edge` o `chain` con puntos locales. La cadena admite `loop`.
- **Material y filtro.** Cada collider permite densidad, fricción, rebote, sensor, bits de categoría, máscara y grupo. Los sensores generan eventos de contacto sin resolver una respuesta física.
- **Eventos.** `drainEvents()` devuelve entradas `begin` y salidas `end`, con los datos asociados a ambos colliders y el indicador de sensor. Se consumen tras el paso de física, cuando el mundo permite modificaciones. Conviene usar IDs de entidad en `data`.
- **Consultas.** `raycast(x1, y1, x2, y2, includeSensors)` devuelve el impacto más cercano con posición, normal y fracción. `queryBounds(left, top, right, bottom)` devuelve candidatos por caja envolvente. Para confirmar un solapamiento exacto se requiere una prueba individual de la forma.

### Articulaciones

| Tipo | Parámetros de `addJoint` |
| --- | --- |
| `hinge` | `x, y` del pivote. Admite límites y motor mediante la articulación devuelta. |
| `distance` | `ax, ay, bx, by` para los dos anclajes. |
| `spring` | Los mismos anclajes, más `frequency` en Hz, `dampingRatio` entre 0 y 1 y `length` opcional en píxeles. La longitud por defecto es la distancia inicial entre los anclajes. |
| `slider` | `x, y, axisX, axisY` para el anclaje común y la dirección. Admite límites y motor. |
| `weld` | `x, y` del anclaje común. |
| `rope` | `ax, ay, bx, by, maxLength` para los anclajes y la longitud máxima. |

Los anclajes se dan en coordenadas del mundo. `collideConnected` es opcional y vale `false` por defecto. Los métodos nativos del cuerpo y de la articulación devueltos por la API permiten aplicar fuerzas, impulsos, velocidades, límites y motores. `physics:destroy()` libera el mundo al cerrar o reiniciar una escena.

## Colisión de sprites

`SpriteCollider.buildConvexMesh` traza los bordes de los píxeles que superan el umbral alfa y elimina vértices colineales. Conserva las siluetas convexas de hasta ocho vértices y triangula los contornos cóncavos. Ante huecos o contactos diagonales ambiguos, usa una cobertura rectangular exacta para conservar los espacios transparentes.

```lua
local Collider = require("src.engine.sprite_collider")
local first, fixtures, mesh = Collider.attachConvexMesh(body, "assets/atlas.png", {
  rect = { x = 64, y = 0, w = 32, h = 48 },
  pivotX = 16, pivotY = 48, scale = 1,
  threshold = 0.5, tolerance = 0.5, friction = 0.55,
})
```

El recorte está en coordenadas del atlas y el pivote se mide desde la esquina superior izquierda del recorte. `mesh.contours` contiene los contornos trazados, `mesh.pieces` las piezas físicas en píxeles locales y `mesh.exactCover` indica si se usó la cobertura rectangular. `attach` conserva la API de cajas para los consumidores que la usan.

En Estación de salto, **F3** muestra las piezas físicas de la caja en verde y el contorno trazado en naranja cuando está disponible.

`tolerance` controla la simplificación hacia el interior en píxeles de la imagen antes de aplicar la escala. Su valor por defecto es 0. Las piezas vecinas se fusionan cuando el resultado sigue siendo convexo y tiene hasta ocho vértices. Usa `merge = false` para comparar la triangulación sin fusiones. La cobertura rectangular de huecos y contactos diagonales se conserva sin simplificar.

### Medición de colliders

Abre el visor interactivo con `--review-colliders`. Compara la malla base y la optimizada sobre el mismo sprite. Cambia de sprite con ←/→, ajusta la tolerancia con ↑/↓ y activa o desactiva las piezas con **M** y el contorno con **C**. Un clic verifica el mismo punto en ambas mallas mediante Box2D. Las sondas numeradas muestran si los resultados coinciden con la cobertura esperada en puntas, huecos y bordes de los cuatro sprites.

```powershell
& .\tools\love-11.5\love-11.5-win64\lovec.exe . --benchmark-colliders=12
```

La prueba usa pinchos (`079`), zarza espinosa (`083`), enemigo espinoso (`091`) y pendiente (`034`) del catálogo `tiles-and-props`. Por defecto simula 12 cuerpos dinámicos por sprite. Compara la triangulación sin fusiones y con tolerancia cero contra una tolerancia de 1,5 píxeles y fusión convexa. Alterna el orden en cinco rondas de 45 pasos de calentamiento y 180 medidos a 120 Hz.

El informe incluye piezas, vértices, porcentaje de área conservada, tiempo de generación, percentiles del paso de Box2D y contactos. Los tiempos de paso excluyen renderizado, creación de cuerpos e impulsos. El área conservada mide cobertura total y puede ocultar cambios locales en las puntas. La tolerancia del benchmark no cambia la configuración de los objetos jugables.

---

## Verificación y alcance

`scripts/probar.ps1 --verbose` cubre paso fijo, contactos, sensores, filtros, consultas, articulaciones, reinicio del laboratorio y el comportamiento del plataformas. Estación de salto carga cuerpos concretos desde CSV y permite editar la placa mediante MCP. Queda pendiente generalizar la serialización y edición de cuerpos y articulaciones. La demo cenital usa su controlador de colisión propio.

[Referencia de love.physics](https://love2d.org/wiki/love.physics) · [Referencia de raycast](https://www.love2d.org/wiki/World%3ArayCast)
· [Articulación de distancia y parámetros de muelle](https://love2d.org/wiki/DistanceJoint)
