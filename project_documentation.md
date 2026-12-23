# Proyecto EVOL Engine — Motor 2‑D con iluminación diferida e IA local

> **Última actualización:** 23‑12‑2026. La [auditoría de documentación](docs/REVISION_DOCUMENTACION.md) conserva las decisiones de la primera revisión técnica.

EVOL Engine es un motor 2D sobre **LÖVE 11.5** (LuaJIT + OpenGL) para Windows x64. Incluye una demo cenital, dos niveles de plataformas conectados, un laboratorio de física y un catálogo de [perfiles de vista 2D](docs/ViewProfiles.md) con laboratorio visual. La [comparación del avance con el plan](development_plan.md#avance-frente-a-la-hoja-de-ruta) reúne los hitos y pendientes.

**Repositorio:** [github.com/leonidas10009/EVOL-Engine](https://github.com/leonidas10009/EVOL-Engine).

1. Ejecutar el juego con el runtime oficial de **LÖVE 11.5** (sin compilar LÖVE).
2. Integrar **ONNX Runtime 1.32.0** para inferencia local desde LuaJIT FFI (`lua/ai/onnx.lua`).
3. Renderizar con un pipeline de **iluminación 2‑D diferida** con G‑buffer, normal maps, emisión y buffer de luz HDR.
4. Optimizar el rendimiento en Windows mediante rejilla espacial, culling, agrupación por material y `SpriteBatch`.

## 1. Estado actual

| Área | Estado |
| --- | --- |
| Renderizado y demo cenital | G-buffer HDR, **PBR Cook-Torrance GGX + Fresnel + Rim + SSS 2D**, **PbrMaps** Sobel automático, **AgX Filmic Tone Mapping + Tilt-Shift DoF**, **JFA → SDF + DFAO** en GPU, **Radiance Cascades GI** con reproyección temporal, haces volumétricos, charcos reflectantes y auto-exposición. |
| Demo técnica RPG (`--ruins`) | Nivel 1 de **3072 × 2048** en **6 zonas** con **Dual-Splatmap PBR de 6 capas (24 texturas en Mega-Tiles 2×2)**, *Domain Warping*, *Softmax*, *Stochastic Tiling*, *Splines Catmull-Rom* y editor en vivo **`F8`** (`terrain_painter.lua`), **Atmosphere** (`atmosphere.lua`: niebla volumétrica GPU + *Light Scattering*, nubes + *God Rays*, humedad/ripples, *Curl Noise* y viento en vegetación), muros continuos sin huecos, **7 arquetipos de enemigos** con frames separados e IA FSM, **5 habilidades (`1`–`5`)** + **VfxEffek**, Portal Rúnico animado, interacciones `[F]` y HUD con **EVOL UI Toolkit** (`UI.detectFillRect`). |
| Estación de salto | Nivel jugable en CSV, objetos con IDs, controlador reutilizable y ascensor. La caja activa una placa que abre una compuerta. F3 muestra colliders, rayos de apoyo, pivote y estado de animación. F4 muestra juntas. |
| Ruinas del Dosel | Nivel en CSV con cajas rompibles, escudo, doble salto, tres sellos, puntos de control, combate y guardianes. Se accede con `--canopy` o desde la meta de Estación de salto. |
| Animación 2D | Clips por fotogramas, máquina de estados, transiciones, marcadores y pivotes configurables. Estación de salto los usa en el personaje, el trampolín, el portal, la antorcha y el escarabajo. [Guía de animación](docs/Animation2D.md) |
| Física y VFX | Box2D con cuerpos, colliders, sensores, raycast, articulaciones y muelles. VFX reutilizables con ráfagas, emisores, animación, ondas, grafos GLSL y luces temporales que el renderer diferido añade a la pasada de luces. |
| Sprites y superficies | Catálogo de 262 recortes y seis hojas originales. Ajuste proporcional, anclaje por los pies y extremos con centro repetible. |
| Clima y ambiente | Director de atmósfera orgánica (`atmosphere.lua`: niebla volumétrica GPU con *Light Scattering*, sombras de nubes + *God Rays*, humedad dinámica PBR, micro-vida *Curl Noise*, viento en vegetación y biomas/día-noche), director compartido (`environment.lua`), clima lateral (`weather.lua`, `ambient_effects.lua`) y cenital con difusión suave (`topdown_weather.lua`), niebla reactiva (`reactive_clouds.lua`) y perfiles de calidad (`quality.lua`). |
| MCP | **17 integraciones** descubribles y validables (`list_engine_integrations`, `validate_engine_integration`), auditoría automática de escena/UI (`audit_scene_layout`), captura de `--ruins` (`capture_ruins`), inventario de plantillas y sprites, validación de CSV, pruebas y edición validada. |
| ONNX Runtime local | Los guardianes eligen entre patrullar y perseguir con un modelo lineal local. F2 alterna entre ONNX y Lua. F3 muestra el recuento y la media de inferencia. |
| Perfiles de vista | Catálogo de 7 vistas 2D (`src/engine/view_profiles.lua`) con movimientos, tipos de juego, sistemas y compatibilidad de sprites. Laboratorio visual `--profile=…` (`src/demo/view_lab.lua`) y catálogo `--profiles=md\|json`. [Guía](docs/ViewProfiles.md) |
| Verificación | **87 pruebas** automatizadas en `tests/run.lua` (incluyendo `Ruins:`, `TerrainBlend:`, `VfxEffek:`, `PbrMaps:`, `SdfJfa:`, `UIToolkit:`, `SceneAudit:` y `Atmosphere:`) y auditoría CLI `--audit-scene=ruins`. Benchmark con escenario base, efectos y estrés. |
| Hito pendiente | Formato de niveles común con múltiples placas y compuertas enlazadas por ID, edición por MCP y validación de guardado y recarga. |

## 2. Requisitos

- **Windows 10/11 de 64 bits** con OpenGL 3.3 o superior (probado en NVIDIA GeForce RTX 3060, OpenGL 3.3.0, controlador NVIDIA 621.47).
- PowerShell 5.1 o superior para los scripts de `scripts/` (los comandos de LÖVE también pueden ejecutarse directamente).
- **No** se necesita Visual Studio, CMake, Git ni compilar nada: el runtime de LÖVE 11.5 y ONNX Runtime 1.32.0 están incluidos en el proyecto.

`love-main/` y `love-main.zip` se conservan sin modificar: son LÖVE **12.0 en desarrollo** (`src/common/version.h` → `"12.0"`, anidado en `love-main/love-main`) y no forman parte del runtime activo.

## 3. Runtime de LÖVE y arranque

| Recurso | Ruta | Versión |
| --- | --- | --- |
| LÖVE oficial win64 | `tools/love-11.5/love-11.5-win64/` | 11.5 (`love.exe`, `lovec.exe` y DLL de soporte) |
| Configuración del juego | `conf.lua` | `identity = "lumen2d"`, `t.version = "11.5"`, 1280×720, redimensionable, vsync 1, `highdpi = false`, `gammacorrect = false` |
| Módulos desactivados | `conf.lua` | `joystick`, `touch`, `video` (`audio` está activado desde el 21‑12‑2026) |

La versión inicial hablaba de compilar LÖVE 1.14/1.15 con CMake, Ninja y Vulkan. No se hizo: esas versiones no existen, los flags no se verificaron y el binario oficial 11.5 cubre todos los requisitos (LuaJIT, OpenGL 3, shaders GLSL 3, `SpriteBatch`, `Canvas`).

```powershell
# Demo interactiva
.\scripts\ejecutar.ps1
# o
.\tools\love-11.5\love-11.5-win64\love.exe .

# Ayuda de línea de comandos
.\tools\love-11.5\love-11.5-win64\lovec.exe . --help
```

## 4. IA local con ONNX Runtime

| Componente | Valor |
| --- | --- |
| Versión | **ONNX Runtime 1.32.0** (`onnxruntime.dll`, versión de archivo `1.32.0.20261112.3.fab30a4`) |
| Plataforma | Windows x64, proveedor CPU |
| Empaquetado | **Dinámico**: `onnxruntime.dll` + `onnxruntime_providers_shared.dll` (la DLL principal referencia la auxiliar) |
| Ubicación | `runtime/onnx/` (DLL, `include/onnxruntime_c_api.h`, `LICENSE-ONNXRuntime.txt`, `ThirdPartyNotices.txt`) |
| Envoltorio Lua | `lua/ai/onnx.lua` (732 líneas, LuaJIT FFI con `ffi.load`; sin `__stdcall`) |
| Modelo de prueba | `tests/fixtures/tiny_add.onnx`: `y = x + [[1,2],[3,4]]`, `float32`, 2×2 |

La API pública real va más allá de `load_model`/`run`: `init`, `is_available`, `load_model`, `load_model_from_bytes`, `run`, `model:run`, `model:release`, `runtime_version` y `shutdown`. Admite entradas posicionales, por nombre o el atajo de una sola entrada, valida dimensiones y número de elementos, y convierte las salidas a tablas Lua. La documentación completa (tipos, opciones de sesión, errores y ejemplos) está en [`docs/ONNX.md`](docs/ONNX.md).

Ruinas del Dosel conecta `assets/platformer/canopy_guard.onnx` al bucle de juego. La inferencia es síncrona y el diagnóstico muestra su coste medio. Queda por automatizar una evaluación comparativa con Lua. [Guía de ONNX](docs/ONNX.md)

## 5. Iluminación 2‑D diferida

El pipeline real está en `src/engine/deferred.lua` y el posproceso en `src/engine/postfx.lua`; `shaders/deferred.lua` es solo el cargador de `shaders/light.glsl`, `shaders/combine.glsl` y `shaders/scene_hdr.glsl`. La revisión del prototipo `motor_gfx` y las decisiones de integración están en [`docs/Integracion_MotorGfx.md`](docs/Integracion_MotorGfx.md).

| Etapa | Destino | Formato | Qué hace |
| --- | --- | --- | --- |
| 1. Geometría (G‑buffer) | `diffuse`, `normal`, `emission` | `rgba8` | Albedo de suelo y sprites; normales (fondo plano `0.5, 0.5, 1`); emisión con mezcla aditiva. |
| 2. Luces | `light` | `rgba16f` HDR (respaldo `rgba8`) | Un quad por luz visible con `light.glsl`, mezcla aditiva premultiplicada. |
| 3. Escena lineal | `scene` | `rgba16f` (respaldo `rgba8`) | `scene_hdr.glsl`: `albedo × (ambiente + luz + radiancia) + emisión × intensidad`, sin tone mapping. |
| 4. Posproceso | Pantalla | ventana | `postfx.lua`: bloom multinivel, distorsión, aberración radial, exposición, ACES, LUT, viñeta `smoothstep` y grano. Con `debugMode > 0`, `combine.glsl` dibuja la vista de depuración. |

- La posición de mundo se reconstruye con `pixcoord / u_zoom + u_camOrigin` (no se usa `localPosition` en primitivas de LÖVE 11.5).
- Detalles de shaders, uniforms, parámetros y limitaciones: [`docs/Lighting.md`](docs/Lighting.md) y [`docs/Integracion_MotorGfx.md`](docs/Integracion_MotorGfx.md).

## 6. Demo «EVOL Engine»

- **Mundo:** 2400 × 1500 unidades; aparición en `(1230, 820)`; cámara ortográfica con seguimiento suave, zoom `0.6–1.8` anclado al cursor, límites del mundo y vibración.
- **Composición (644 sprites):** 70 árboles, 128 arbustos, 116 rocas, 236 matujos, 22 cajas, 7 pilares, 12 pilares rúnicos (6 del anillo central + 6 dispersos), 4 braseros, 38 cristales (3 racimos de 4 + 26 sueltos), 8 halos, 1 jugador y 2 orbes.
- **10 luces:** 4 braseros cálidos, 3 cristales de color (cian, violeta, esmeralda), el farol del jugador y 2 orbes que orbitan; todas con parpadeo, atenuación suave y especular.
- **Materiales:** 13, generados por código en `src/demo/art/` (albedo, normal map y emisión). No hay imágenes externas para el arte.
- **Física:** colisiones circulares propias con `collisionOffsetY`, dos iteraciones de empuje y consulta a la rejilla espacial. El [laboratorio de física 2D](docs/Physics.md) usa Box2D.
- **Tonemapping:** ambiente `{0.055, 0.075, 0.14}`, exposición `1.15`, emisión `2.2`, viñeta `smoothstep` `0.30`, grano `0.018`, aberración `0.5`, umbral de bloom `0.65` y rodilla `0.2`.

| Entrada | Acción |
| --- | --- |
| `W A S D` / flechas | Mover al jugador. |
| `Shift` | Correr (×1.5). |
| Rueda | Zoom anclado al cursor. |
| `R` | Recentrar cámara y jugador. |
| `F1` | Mostrar u ocultar HUD. |
| `F2` | Cambiar vista: Final → Albedo → Normales → Luz acumulada → Emisión. |
| `F3` | Mostrar los pivotes de profundidad cercanos al personaje. |
| `F4` | Abrir o cerrar el inspector de iluminación y activar los efectos. Con el inspector abierto, `Espacio` dispara un destello VFX con luz temporal en el brasero seleccionado. |
| `F7` | Alternar la luz indirecta (radiancia) en la escena cenital; con el inspector abierto no cambia la escena. |
| `Q` | Ciclar el perfil de calidad `baja → media → alta` (con el inspector cerrado). |
| `1`–`7` | Activar o desactivar efectos cenitales: niebla, sombras, lluvia, nieve, arena, hojas y noche. Con `--environment` activo, `1`–`6` cambian el perfil ambiental. |
| `L` | Activar o desactivar la luz de barrido. |
| `M` | Activar o desactivar la música ambiental. |
| `F12` | Guardar captura PNG en `%APPDATA%\LOVE\lumen2d\capturas` (o en `--shot-dir`). |
| `Esc` | Salir (con el inspector abierto, cerrarlo). |

La luz de barrido recorre la vista junto con su halo. Al activarla, la escena pasa de 644 a 645 sprites y de 10 a 11 luces.

Capturas definitivas (1280×720, `--frames=10`): [`lumen_final.png`](docs/capturas/lumen_final.png), [`lumen_hud.png`](docs/capturas/lumen_hud.png), [`lumen_albedo.png`](docs/capturas/lumen_albedo.png), [`lumen_normales.png`](docs/capturas/lumen_normales.png), [`lumen_luz.png`](docs/capturas/lumen_luz.png) y [`lumen_emision.png`](docs/capturas/lumen_emision.png).

## 7. Optimización y rendimiento

- **Culling de sprites:** rejilla espacial de celdas 200 × 200 (`Scene`); `collectVisible` recorre solo las celdas visibles, reutiliza la tabla de salida y deduplica con un sello. Margen de vista de 180 unidades para evitar apariciones tardías de árboles y pilares.
- **Profundidad y SpriteBatch.** En la demo cenital se dibuja por plano y pivote de contacto con el suelo. El renderer agrupa materiales cuando mantiene el orden de los sprites que se solapan y reutiliza lotes por pasada.
- **Culling de luces:** solo se dibujan las luces cuyo círculo de radio intersecta el rectángulo visible.
- **LuaJIT:** ya incluido en LÖVE 11.5; es un requisito de la integración FFI de ONNX, no una tarea de activación.
- **Física.** La demo cenital usa consultas de la rejilla y colisiones propias. Estación de salto y el laboratorio usan Box2D con categorías y máscaras de colisión.
- **Estadísticas por fotograma:** `renderer.stats` (sprites, luces, grupos, lotes, draw calls) alimenta el HUD y el benchmark.

Benchmark histórico, anterior a la ordenación por profundidad y a las sombras de sprites (RTX 3060, OpenGL 3.3.0 NVIDIA 621.47, LÖVE 11.5, HDR `rgba16f`, VSync desactivado, 8 s tras 45 fotogramas de calentamiento y barrido desactivado):

| Resolución | FPS medio | ms medio | p95 (ms) | p99 (ms) | Sprites visibles (medio / máx) | Luces visibles (medio / máx) | Draw calls (medio / máx) | Informe |
| --- | ---: | ---: | ---: | ---: | --- | --- | --- | --- |
| 1280×720 | 322.8 | 3.098 | 4.016 | 4.470 | 304.9 / 339 | 9.4 / 10 | 40.4 / 41 | [`docs/benchmark.md`](docs/benchmark.md) |
| 1280×720 (2.ª) | 307.4 | 3.253 | 4.103 | 5.028 | 304.8 / 341 | 9.3 / 10 | 40.4 / 41 | [`docs/benchmark.json`](docs/benchmark.json) |
| 1920×1080 | 285.4 | 3.504 | 4.537 | 5.043 | 532.8 / 576 | 10.0 / 10 | 41.0 / 41 | [`docs/benchmark_1080p.md`](docs/benchmark_1080p.md) |

En las tres ejecuciones: 28,0 lotes `SpriteBatch` y 12,0 grupos de media. El objetivo del plan (500+ sprites y 10 luces) se supera con 644 sprites y 10 luces. Con la vista fija en el punto de aparición (1280×720): 369/644 sprites visibles, 28 lotes, 41 draw calls y 10/10 luces. Si la ventana del benchmark queda tapada por otra, el compositor de Windows limita algunas presentaciones y los FPS caen de forma artificial (~135 FPS observados): conviene dejar la ventana en primer plano al medir.

## 8. Pruebas, CLI y scripts

```powershell
.\scripts\probar.ps1 --verbose
# equivale a:
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test --verbose
```

**87 pruebas correctas.** Incluyen los dos niveles de plataformas, el combate, los potenciadores, el ciclo de ataque de los guardianes, la inferencia ONNX, las luces temporales VFX, el posproceso HDR (AgX, LUT, bloom multinivel, DoF), la reproyección de radiancia, 11 pruebas de `View profiles:`, y las pruebas de `Ruins:`, `TerrainBlend:` (6 capas + normales + splines + `F8`), `VfxEffek:`, `PbrMaps:`, `SdfJfa:`, `UIToolkit:`, `SceneAudit:` y `Atmosphere:`. El código `0` indica éxito, `1` indica fallo de pruebas, `2` indica argumentos inválidos o pruebas no cargables y `3` indica error de arranque (`ERROR_INICIO`).

| Opción de CLI | Uso |
| --- | --- |
| `--physics-lab` | Abre el laboratorio interactivo de física 2D. |
| `--platformer` | Abre la prueba jugable de plataformas (`--platformer-objects=RUTA` para un CSV alternativo). |
| `--canopy` | Abre Ruinas del Dosel (`--canopy-map=RUTA` para un CSV de plantillas). |
| `--ruins` | Abre la demo técnica RPG cenital (6 zonas, terreno PBR 6 capas con editor `F8`, atmósfera volumétrica, IA FSM y UI Toolkit). |
| `--audit-scene[=ESCENA]` | Audita relación de aspecto UI, barras/slots y solapamientos de props sólidos en formato TSV (por defecto `ruins`). |
| `--lighting` | Activa la escena de iluminación avanzada: inspector, sombras, bloom, partículas y destello VFX. `--lighting-stress` añade 32 luces y 32 obstáculos. |
| `--quality=PERFIL` | Presupuesto de partículas y radiancia: `baja` (96, 128×96), `media` (160, 160×96) o `alta` (256, 192×128; por defecto). |
| `--radiance` / `--radiance-lab` | Activa la luz indirecta en la escena cenital o abre el laboratorio independiente (`--radiance-bounce=N`, 0–0,9). |
| `--vfx-review=NOMBRE` / `--vfx-seed=N` | Vista previa reproducible de un efecto de la biblioteca VFX. |
| `--environment=PERFIL` / `--environment-hour=N` | Director ambiental (`despejado`, `lluvia`, `tormenta`, `nieve`, `niebla`, `otono`) y hora inicial (0 ≤ hora < 24). |
| `--topdown-weather=LISTA` | Efectos cenitales separados por comas: `niebla`, `sombras`, `lluvia`, `nieve`, `arena`, `hojas`, `noche`. |
| `--review-colliders` / `--audit-colliders[=ID]` / `--benchmark-colliders[=N]` | Visor, auditoría y comparativa Box2D de colliders de sprites irregulares. |
| `--test` / `--test-filter=TEXTO` | Ejecuta las pruebas y sale. `--verbose` añade tiempos; `--test-filter` limita a las que contienen el texto. |
| `--benchmark` | Mide rendimiento y sale. `--seconds=N` (def. 8, máx. 600), `--out=RUTA.md\|.json`, `--size=ANCHOxALTO`, `--vsync=0\|1`. |
| `--screenshot=RUTA` | Guarda un PNG tras `--frames=N` (def. 6) y sale. Admite `--view`, `--hud=0\|1`, `--time=SEGUNDOS` y `--size`. No puede combinarse con `--benchmark`; si se combina con `--test`, se ejecutan las pruebas y se ignora la captura. |
| `--view=VISTA` | `0`/`final`, `1`/`albedo`, `2`/`normal`/`normales`, `3`/`luz`/`light`, `4`/`emision`/`emission`. |
| `--audio=0\|1` | Activa o desactiva el sonido (por defecto activado; capturas y benchmark lo silencian). |
| `--sweep` / `--sweep=1` | Activa la luz de barrido al arrancar. Por defecto está desactivada. `--sweep=0` la desactiva. |
| `--shot-dir=RUTA` | Carpeta para las capturas de `F12` en modo interactivo (debe existir). |
| `--help` | Muestra la ayuda. |

| Script | Función |
| --- | --- |
| `scripts\ejecutar.ps1` | Lanza la demo interactiva con `love.exe` y reenvía argumentos. |
| `scripts\probar.ps1` | Ejecuta las pruebas con `lovec.exe` y devuelve su código de salida. |
| `scripts\capturar.ps1` | Parámetros `-Salida`, `-Vista`, `-Hud`, `-Frames`, `-Tamano`, `-Tiempo`. |
| `scripts\benchmark.ps1` | Parámetros `-Segundos`, `-Salida`, `-Tamano`, `-Vsync`. |

## 9. Estructura del proyecto

```text
conf.lua, main.lua              Configuración y entrada (CLI, --help, --test, app)
src/app.lua                     Modos demo / captura / benchmark, HUD y capturas
src/engine/                     Renderizado, posproceso, cámara, escena, Box2D, controlador, profundidad, sprites, VFX, clima, calidad y radiancia
src/demo/                       Demo cenital, iluminación avanzada, laboratorios, plataformas, Ruinas del Dosel y niveles CSV
src/ui/hud.lua                  HUD de la demo
src/util/                       cli.lua, report.lua, revisiones de animación/colliders y capturas
shaders/                        Luces, escena HDR, posproceso (bloom/LUT/distorsión), normales, emisión, ondas VFX y grafo de partículas
assets/                         Imágenes del plataformas y catálogo de ejemplo
tools/lumen_mcp/                Servidor MCP, catálogo de integraciones y comprobación
lua/ai/onnx.lua                 Envoltorio ONNX Runtime para LuaJIT FFI
tests/run.lua, tests/fixtures/  79 pruebas y tiny_add.onnx
runtime/onnx/                   ORT 1.32.0: DLL principal, DLL auxiliar, cabecera y licencias
tools/love-11.5/                LÖVE 11.5 oficial win64 (+ zip original)
scripts/                        ejecutar.ps1, probar.ps1, capturar.ps1, benchmark.ps1
docs/                           Lighting.md, AdvancedLighting.md, VFX.md, Reusable2D.md, Animation2D.md, Physics.md, ONNX.md, MCP.md, PlatformerSystems.md, REVISION_DOCUMENTACION.md, benchmark*.md/json y capturas/
README.md                       Guía de inicio rápido
```

## 10. Distribución para Windows (pendiente)

Todavía **no** existe build portable, instalador ni firma digital. Cuando se aborde la fase 5, el paquete debe incluir:

1. El runtime completo de LÖVE 11.5 (`tools/love-11.5/love-11.5-win64/`: `love.exe`, `love.dll`, `lua51.dll`, `SDL2.dll`, `OpenAL32.dll`, `mpg123.dll`, `msvcp120.dll`, `msvcr120.dll`, iconos y licencias).
2. El juego (`main.lua`, `conf.lua`, `src/`, `shaders/`, `lua/` y los assets que use la versión distribuida). La variante de verificación incluye `tests/` y su modelo ONNX. La redistribución de los sprites de ejemplo queda sujeta a verificar sus condiciones de uso.
3. `runtime/onnx/onnxruntime.dll` **y** `runtime/onnx/onnxruntime_providers_shared.dll` (más licencias). La búsqueda por defecto incluye `<carpeta del juego>/runtime/onnx/onnxruntime.dll`.
4. Empaquetar como carpeta portable/ZIP o con instalador NSIS/Inno Setup, firmar los ejecutables y probar en una máquina limpia (incluida la carga de ONNX Runtime).

## 11. Próximos pasos

1. **Completar el flujo de nivel.** Guardar múltiples instancias del mismo tipo, reutilizarlas en una segunda escena y validar una transición entre niveles.
2. **Evaluar un NPC con ONNX.** Comparar su comportamiento y latencia con una política implementada por reglas en el mismo escenario.
3. **Cerrar el juego de prueba.** Completar pausa, opciones y controles configurables, generar un ZIP portable y verificarlo en una máquina limpia.

El orden y los criterios por fase se mantienen en el [plan de desarrollo](development_plan.md#avance-frente-a-la-hoja-de-ruta).

## 12. Documentación relacionada

- [`README.md`](README.md) — inicio rápido, controles, CLI, scripts y capturas.
- [`development_plan.md`](development_plan.md) — fases, estado y pendientes.
- [`docs/Lighting.md`](docs/Lighting.md) — pipeline diferido, shaders, luces y limitaciones.
- [Iluminación avanzada](docs/AdvancedLighting.md) · [Integración de `motor_gfx`](docs/Integracion_MotorGfx.md) · [Física](docs/Physics.md) · [Sistemas reutilizables](docs/Reusable2D.md) · [VFX](docs/VFX.md) · [MCP](docs/MCP.md).
- [`docs/ONNX.md`](docs/ONNX.md) — runtime, API, tipos, errores y distribución.
- [Animación 2D](docs/Animation2D.md) · [Sistemas de plataformas](docs/PlatformerSystems.md) — guías de animación y catálogo de mecánicas.
- [`docs/ViewProfiles.md`](docs/ViewProfiles.md) — perfiles de vista 2D, laboratorio `--profile=…` y catálogo `--profiles=md|json`. [`docs/ViewProfilesCatalog.md`](docs/ViewProfilesCatalog.md) — catálogo generado.
- [`docs/REVISION_DOCUMENTACION.md`](docs/REVISION_DOCUMENTACION.md) — auditoría de la documentación inicial.
- [`docs/benchmark.md`](docs/benchmark.md), [`docs/benchmark.json`](docs/benchmark.json), [`docs/benchmark_1080p.md`](docs/benchmark_1080p.md) — informes de rendimiento.

## 13. Registro de cambios

- **23‑12‑2026:** integración del posproceso HDR y la reproyección de radiancia del prototipo `motor_gfx` (`src/engine/postfx.lua`, `shaders/scene_hdr.glsl`, `postfx_down.glsl`, `postfx_up.glsl` y `postfx_final.glsl`): bloom multinivel con umbral suave, LUT procedural 1024 × 32, distorsión de pantalla, aberración radial, viñeta `smoothstep`, grano y liberación de canvas al redimensionar; la radiancia conserva su historial al mover/zoomear la cámara. Guía en [`docs/Integracion_MotorGfx.md`](docs/Integracion_MotorGfx.md), suite ampliada a 79 pruebas.
- **22‑12‑2026 (II):** catálogo de perfiles de vista 2D (`src/engine/view_profiles.lua`), laboratorio visual (`src/demo/view_lab.lua`, `--profile=…`), catálogo `--profiles=md|json`, 11 pruebas `View profiles:` (suite 76), capturas de las 7 vistas y verificador `check.py`. Se publican `docs/ViewProfiles.md`, `docs/ViewProfilesCatalog.md` y la integración MCP `view_profiles`. Se sube el repositorio a [github.com/leonidas10009/EVOL-Engine](https://github.com/leonidas10009/EVOL-Engine).
- **22‑12‑2026:** luces temporales VFX integradas en el render diferido, destello `brazier_flare` en `--lighting` (`Espacio`), presupuesto de partículas por perfil de calidad (96/160/256) y suite ampliada a 65 pruebas. Se actualizan README, `docs/AdvancedLighting.md`, `docs/VFX.md`, `docs/Reusable2D.md` y el estado de los módulos de audio, clima, calidad y radiancia.
- **21‑12‑2026:** documentación reescrita con el estado real; se añaden README, guías de iluminación y ONNX, revisión de la documentación inicial, benchmark (720p y 1080p), capturas y scripts de PowerShell. Se retiran las referencias a LÖVE 1.14/1.15, compilación con Vulkan y ONNX Runtime 1.15.1 estático.

---

© 2026 El Equipo de Desarrollo
