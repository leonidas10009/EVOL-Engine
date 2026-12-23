# Iluminación interactiva, efectos y diagnóstico

## Probar la escena

```powershell
.\scripts\ejecutar.ps1 --lighting
```

Pulsa **F4** para abrir el inspector. También puedes abrirlo con F4 desde la demo base para activar los efectos. El círculo del inspector marca el alcance de la luz seleccionada en el mundo.

| Entrada | Acción |
| --- | --- |
| Tab | Selecciona la siguiente luz. |
| ↑ / ↓ | Selecciona un parámetro. |
| ← / → | Cambia el valor. Los límites se aplican al editar. |
| Retroceso | Restaura el valor seleccionado. |
| Espacio | Dispara un destello de brasero (`brazier_flare`) con partículas, onda y luz temporal en el brasero seleccionado; si la luz seleccionada no es un brasero, usa el primero disponible. |
| S | Guarda las modificaciones locales. |
| Q | Alterna el perfil de calidad `baja`, `media` o `alta` (con el inspector cerrado). |
| F2 | Cambia entre composición, albedo, normales, luz acumulada y emisión. |
| F3 | Muestra los pivotes de profundidad próximos al personaje. |
| F7 | Activa o desactiva la luz indirecta (radiancia) en la escena cenital (con el inspector cerrado). |
| F12 | Captura el estado visible, incluido el inspector si está abierto. |
| F4 o Esc | Cierra el inspector. |

Cada luz admite radio, multiplicador de intensidad y color RGB. Una apertura de 0° usa luz puntual. De 15° a 180° usa un foco con la dirección seleccionada y una transición suave en el borde del cono. El multiplicador conserva la animación de intensidad de la escena. El inspector también controla las sombras, el bloom y las partículas.

Los cambios se guardan por nombre de luz en el directorio de guardado de LÖVE para `lumen2d`. El archivo tiene versión y revisión. Se alternan dos copias y, al cargar, se elige la revisión válida más reciente. Si la escritura se interrumpe, la revisión anterior sigue disponible. El benchmark y las capturas por CLI usan los valores de referencia de cada escenario. Para capturar los cambios guardados usa F12 en la demo.

## Comportamiento del renderizador

| Función | Implementación |
| --- | --- |
| Sombras de paredes y objetos | Cada fragmento comprueba si el segmento entre la luz y el receptor cruza un oclusor. Los objetos sólidos proyectan desde su huella en el suelo y su altura estimada limita la longitud de la sombra. Se seleccionan hasta los 12 obstáculos más cercanos por luz y se informa de los omitidos. |
| Normales y recepción de luz | La pasada de normales respeta la silueta del albedo y gira las normales con el sprite. Cuando se activan las sombras de objetos, un buffer identifica el sprite visible en cada píxel para que su propia huella no apague su superficie. |
| Paredes de prueba | La escena con efectos añade tres rectángulos visibles que también bloquean al jugador. El escenario de estrés añade 32 paredes y 32 luces. Las sombras afectan a la contribución directa de la luz. La iluminación ambiental y la emisión conservan su propio comportamiento. |
| Bloom | Pirámide multinivel de hasta 6 niveles sobre la escena lineal HDR: reducción de 13 tomas con umbral y rodilla suave en el primer nivel y ampliación con filtro tienda 3 × 3 acumulada de forma aditiva. El pase final normaliza la suma por el número de niveles y conserva el significado de `frame.bloom`. Usa el formato HDR del pipeline cuando está disponible y admite el respaldo RGBA8. |
| Partículas | Cuatro emisores de brasero y el destello `brazier_flare` (partículas, onda y luz temporal). El presupuesto global de partículas lo fija el perfil de calidad: 96 en `baja`, 160 en `media` y 256 en `alta` (por defecto). Las partículas se dibujan en la pasada de emisión y la luz del destello se añade a la pasada diferida de luces. Las gestiona el [módulo VFX reutilizable](VFX.md). |
| Calidad | `Q` en la demo (con el inspector cerrado) o `--quality=baja`, `--quality=media` o `--quality=alta` al arrancar cambian el presupuesto de partículas y la cadencia de emisión, además de la resolución del campo de radiancia. |
| Diagnóstico | El inspector muestra tiempos de CPU por etapa del render, pares luz/oclusor, partículas y memoria estimada por LÖVE para texturas y canvases. Los informes incluyen además la actualización del mundo y la preparación de efectos. |

Los oclusores son rectángulos alineados con los ejes. Las sombras de los sprites se aproximan mediante su huella y altura, de modo que no reproducen la silueta completa del dibujo. Las luces ligadas al farol, los braseros y los cristales principales omiten el oclusor que las porta. Las vistas de diagnóstico del G-buffer excluyen el bloom y permiten ver la iluminación acumulada en crudo.

## Profundidad en niveles cenitales

- **Hyper Light Drifter.** La charla de su diseñadora Lisa Brown examina cómo aplicar principios de diseño espacial 3D a un juego cenital. Para EVOL Engine sirve de referencia para organizar vistas previas, recorridos y hitos entre ruinas. [Charla de diseño de niveles en GDC](https://gdcvault.com/play/1024306/Level-Design-Workshop-Applying-3D)
- **The Legend of Zelda: A Link to the Past.** El manual muestra rutas exteriores y habitaciones con límites y entradas legibles. La explicación de Nintendo sobre la Torre de Hera ilustra cómo la altura también puede estructurar el recorrido. [Manual de A Link to the Past](https://www.nintendo.com/es-es/games/oms/snes-classic/manuals/zelda/manual.pdf) · [Entrevista de Nintendo](https://iwataasks.nintendo.com/interviews/3ds/a-link-between-worlds/0/4/)
- **Happy Harvest.** El ejemplo técnico de Unity documenta el uso de pivotes, tilemaps, mapas de normales, máscaras y sombras de contacto. Es una referencia pública para combinar superposición, iluminación y lectura del suelo. [Pivot de orden de sprites](https://docs.unity3d.com/ja/6000.0/ScriptReference/SpriteSortPoint.Pivot.html) · [Luces y sombras del ejemplo](https://discussions.unity.com/t/2d-light-and-shadow-techniques-with-the-universal-render-pipeline/1641848)

En EVOL Engine, decoraciones bajas y halos del terreno se dibujan antes que los objetos de altura. Los objetos y el jugador se ordenan por el pivote de contacto con el suelo. Las pasadas de albedo, normales, emisión e identificadores respetan ese mismo orden. Las superficies opacas cubren la emisión situada detrás. Los muros tienen material de piedra con tapa y frente, y comparten el orden de los objetos en vez de dibujarse al final de la escena.

El renderer agrupa sprites del mismo material cuando puede moverlos sin cambiar el orden de objetos que se solapan. Un recorrido local de tres segundos a 1920×1080 en RTX 3060 dio 152 FPS en base y 117 FPS con iluminación, con p95 de 7,69 y 10,04 ms respectivamente. La escena todavía necesita un diseño por tramos para tener rutas con contraste, umbrales y un punto focal. Puentes y pasos superpuestos requerirán planos explícitos de altura y colisión.

### Cajas y perspectiva

Las referencias de [Kronbits](https://kronbits.itch.io/crates) muestran cómo cambia la misma clase de objeto entre una proyección frontal, cenital e isométrica. Los [estudios de SilverVoidArt](https://www.deviantart.com/silvervoidart/art/Pixel-Fantasy-Crates-01-923150605) sirven para comparar siluetas y refuerzos de madera. EVOL Engine usa un material procedural propio con tapa y frente visibles, juntas en direcciones distintas y normales independientes para ambas caras. Las aristas de las cajas siguen la cámara cenital.

La caja usa una huella rectangular en el suelo. Esa huella define la colisión, el punto de ordenación y el oclusor de la sombra. Una sombra de contacto corta refuerza el apoyo sobre el pavimento. **F3** permite ver la huella y compararla con el sprite proyectado.

## Benchmark reproducible

```powershell
$lovec = ".\tools\love-11.5\love-11.5-win64\lovec.exe"
& $lovec . --benchmark --seconds=8 --size=1280x720 --out=base.json
& $lovec . --benchmark --lighting --seconds=8 --size=1280x720 --out=lighting.json
& $lovec . --benchmark --lighting-stress --seconds=8 --size=1280x720 --out=lighting-stress.json
```

Referencia inicial del 21 de diciembre de 2026, tomada con sombras solo de paredes, antes de incorporar las de los sprites. RTX 3060, OpenGL 3.3, LÖVE 11.5, 1280×720, HDR RGBA16F, VSync desactivado, cámara orbital y 45 fotogramas de calentamiento. Cada escenario se midió durante ocho segundos. Los comandos generan informes nuevos con las sombras actuales.

| Escenario | Luces totales | FPS medio | p95 frame (ms) | p99 frame (ms) | p95 CPU luces (ms) | Texturas y canvases (MiB) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Base | 10 | 308,4 | 4,059 | 4,635 | 0,140 | 19,09 |
| Iluminación con efectos | 10 | 290,9 | 4,263 | 4,836 | 0,178 | 22,60 |
| Estrés | 42 | 221,9 | 6,018 | 7,216 | 0,767 | 22,60 |

El escenario de estrés observó hasta 358 pares luz/oclusor seleccionados y un máximo de 12 pares omitidos en un fotograma. Los tiempos por etapa se miden en CPU e incluyen el envío de trabajo al renderer y posibles esperas del controlador. El informe no incluye temporización GPU por pasada. La memoria es la estimación de texturas de LÖVE, no la ocupación total de VRAM. El tiempo de fotograma mide el comportamiento global del juego en esa ejecución.

## Verificación

La suite comprueba píxeles iluminados y bloqueados por una pared, la exclusión fuera del cono, el límite de oclusores y el bloom en RGBA8. Comprueba también el contorno transparente, las normales rotadas, la sombra de la caja y el cruce delante y detrás de un pilar en todos los buffers. Para VFX, una luz temporal debe iluminar el canvas diferido, atenuarse, apagarse al expirar y no contarse como visible si queda fuera de cámara; el destello del brasero añade su luz al frame y respeta el presupuesto de calidad. El posproceso comprueba la LUT procedural, la pirámide de bloom con umbral suave, la distorsión y las vistas de depuración. Los 79 casos se ejecutan con `scripts/probar.ps1 --verbose`.

## Laboratorio de luz indirecta

`--radiance-lab` abre el laboratorio experimental. Usa clic izquierdo para añadir un muro, clic derecho para fijar una luz, **R** para comparar con y sin rebote y **V** para ver el campo de distancias. El módulo `src.engine.radiance_cascades` recibe callbacks para dibujar superficies, oclusores y emisores. Usa canvases HDR a una resolución fija inferior a la de la ventana.

Una IA puede llamar a `review_radiance_lighting` con `bounce` entre 0 y 0,9 para comparar capturas del laboratorio.

En la escena cenital, **F7** alterna la aportación indirecta de radiancia. También se puede iniciar con `--lighting --radiance` o `--radiance` en la demo cenital. La pasada usa las luces visibles (incluidas las luces temporales de VFX) y los muros configurados, calcula un buffer auxiliar cuya resolución depende del perfil de calidad —128 × 96 en `baja`, 160 × 96 en `media` y 192 × 128 en `alta`— y suma una contribución limitada antes del tone mapping. Las vistas de diagnóstico conservan los buffers originales. El historial de rebote se reproyecta al desplazar o zoomear la cámara (también con su vibración), de modo que se conserva mientras el desplazamiento quede dentro del campo; solo se reinicia ante saltos grandes (más de 4× de zoom o un desplazamiento superior a 1,25 veces el campo) o al redimensionar la ventana. Si el equipo no admite la pasada auxiliar, la escena sigue con iluminación directa.

`review_scene_lighting` permite a una IA pedir la misma escena con `indirect` activado o desactivado. La integración usa oclusores rectangulares y emisores isotrópicos en la pasada indirecta; las sombras de silueta y los focos direccionales se siguen calculando en la pasada directa.

