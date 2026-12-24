# EVOL Engine — motor 2‑D con iluminación diferida e IA local

La identidad de guardado de LÖVE sigue siendo `lumen2d` para conservar los ajustes y las capturas existentes. Las rutas históricas y los identificadores MCP se mantienen por compatibilidad.

**Repositorio:** [github.com/leonidas10009/EVOL-Engine](https://github.com/leonidas10009/EVOL-Engine) — clónalo con `git clone https://github.com/leonidas10009/EVOL-Engine.git`. Documentación clave: [Portal Web](https://leonidas10009.github.io/EVOL-Engine/) · **[EVOL Studio IDE](docs/EVOL_Studio.md)** · [Fachada `evol`](docs/EVOL_Facade_API.md) · [EVOL Scripting API (C# → Lua)](docs/Scripting_UnityAPI_Investigacion.md) · [UI `evol.Canvas`](docs/UI_Canvas_Investigacion.md) · [Perfiles de vista 2D](docs/ViewProfiles.md).

![EVOL Studio IDE — Editor Visual de 5 Paneles](docs/capturas/evol_studio_ide.png)

Motor 2D sobre **LÖVE 11.5** (LuaJIT + OpenGL) para Windows x64. Incluye:

- **Iluminación diferida 2‑D PBR estilo HD‑2D** con G‑buffer (albedo, normales automáticas Sobel `pbr_maps.lua` y emisión), buffer de luz **HDR `rgba16f`** con respaldo `rgba8`, **BRDF Cook‑Torrance GGX + Fresnel + Rim Lighting + SSS 2D**, dispersión atmosférica y haces volumétricos (`shaders/light.glsl`), **JFA → SDF en GPU + DFAO** (`src/engine/sdf_jfa.lua`), **Radiance Cascades GI** con reproyección temporal y posproceso HDR con **AgX Filmic Tone Mapping**, **Tilt‑Shift DoF**, bloom multinivel, LUT 3D, distorsión, viñeta suave y grano (`shaders/postfx_final.glsl`). [Guía de integración](docs/Integracion_MotorGfx.md)
- **Terreno PBR de 6 capas, Atmósfera Orgánica, VFX estilo Effekseer, UI Toolkit y Auditoría:**
  - `src/engine/terrain_blend.lua` + `src/engine/terrain_painter.lua` + `shaders/terrain_splat.glsl` + `shaders/terrain_splat_normal.glsl`: **Dual-Splatmap PBR de 6 capas con Mega-Tiles 2×2 (24 texturas únicas)**, *Domain Warping* FBM, *Height-Based Softmax Blending*, anti-repetición estocástica (*Inigo Quilez 2-Fetch*), *Normal Map Blending* en el G-Buffer, *Seam AO + Color Bleed*, humedad dinámica con ondas de lluvia (*ripples*), caminos por **Splines Catmull-Rom** y **Editor de Pincel en vivo (`F8`)**.
  - `src/engine/atmosphere.lua` + `shaders/volumetric_fog.glsl` + `shaders/cloud_godrays.glsl`: niebla volumétrica reactiva en espacio de mundo con *Light Scattering* (8 luces), sombras de nubes y *God Rays* acoplados, micro-vida ambiental con *Curl Noise* (luciérnagas, esporas, brasas, polvo), viento orgánico en vegetación, interpolación por bioma y ciclo día/noche.
  - `src/engine/vfx_effek.lua` + `shaders/vfx_ring.glsl`: reproductor de spritesheets exportados de **Effekseer**, cintas luminosas (*Ribbons*) y anillos energéticos con shader GLSL.
  - `src/engine/ui_toolkit.lua`: sistema GUI en *Retained Mode* inspirado en **Unity UI Toolkit** (Flexbox, hojas de estilo USS con `:hover`/`:active`/`:disabled`, 9-Slice, Data Binding reactivo, `UI.detectFillRect` para auto-detección de canales en barras, `LayeredBar` con *damage trail* y `SkillSlot` con cooldown radial).
  - `src/util/scene_audit.lua`: auditor automático de escenas y UI (`--audit-scene=ruins`) que verifica relación de aspecto, contención de barras/slots y solapamiento de props sólidos.
  - `src/engine/audio.lua`: sintetizador procedural polifónico con variación de pitch y 12 SFX RPG.
- **Demo técnica RPG cenital «El Santuario de las Ruinas» (`--ruins`):** nivel expandido de **3072 × 2048** en **6 zonas temáticas** con terreno PBR de 6 capas (editor `F8`), atmósfera volumétrica por bioma (`atmosphere.lua`) + climas con difusión orgánica (`topdown_weather.lua`), muros continuos de mazmorra sin huecos, charcos húmedos con reflejos (`shaders/water_puddle.glsl`), Portal Rúnico animado (`shaders/portal_vortex.glsl`), **7 arquetipos de enemigos** con frames separados e IA FSM (`slime`, `fungic`, `centinel`, `dark wizard`, `wildfire`, `dark wolf` y `golem` Jefe), **5 habilidades de la Linterna Mágica (`1`–`5`)** con auto-apuntado y VFX direccionales, interacciones `[F]` (cofres, sarcófagos, cristales, pozo rúnico, fogatas, lore) y HUD de fantasía con EVOL UI Toolkit.
- **Renderizado cenital** con profundidad por pivote, culling por rejilla y `SpriteBatch` reutilizados. El modo avanzado añade sombras, focos, bloom, inspector, luces temporales de VFX, perfiles de calidad y radiancia indirecta.
- **Sistemas reutilizables** de plataformas, física Box2D, animación 2D por estados, composición de sprites con diagnóstico de juntas, VFX con emisores, grafos y luces temporales, clima lateral y cenital, y director ambiental.
- **Perfiles de vista 2D** (`src/engine/view_profiles.lua`): 7 vistas (Top, Side-Scroller, Top-Down, Aérea, Isométrica, Dimétrica 45° y Oblicua), 7 movimientos, 13 tipos de juego y matriz de compatibilidad, con laboratorio visual `--profile=…`. [Guía](docs/ViewProfiles.md)
- **MCP de desarrollo** para consultar la escena, listar assets, ejecutar pruebas, obtener capturas y editar la placa con validación.
- **IA local con ONNX Runtime 1.32.0** desde LuaJIT FFI (`lua/ai/onnx.lua`), con carga de modelos por ruta o por bytes, validación de formas y conversión de tensores.
- **Demo «EVOL Engine»**: mundo de 2400 × 1500 con **644 sprites** procedurales (sin imágenes externas) y **10 luces** dinámicas.
- **Pruebas, benchmark y capturas** reproducibles por línea de comandos.

> **Estado `v1.0.1` (24 de diciembre de 2026).** **EVOL Engine** incluye **EVOL Studio IDE** (5 paneles, menú `Archivo v`, Gizmos estilo Unity, `+ Add Component`, Drag & Drop, `Ctrl+Z`, aviso de cambios sin guardar `*`, **Sprite Editor & Atlas** con 8 tiradores y `sprites-estudio-atlas` v1, **Galería Visual de 7 Perfiles de Vista 2D** y **7 proyectos plantilla en `projects/`**), **Camera Cinemachine 2D** (Dead Zone, Look-Ahead y Cámaras Virtuales), **`evol.Canvas`** (CanvasScaler, RectTransform, EventSystem y widgets), **Shader Graph**, **Animator**, **VFX**, **sistemas comerciales P0/P1/P2**, **servidor MCP con 34 integraciones**, **118 pruebas automatizadas**, **Portal Web** (<https://leonidas10009.github.io/EVOL-Engine/>), **GitHub Wiki** y **GitHub Releases** automáticas para Windows x64. [Guía de EVOL Studio](docs/EVOL_Studio.md)

![EVOL Sprite Editor — 8 tiradores y colliders 2D](docs/capturas/evol_sprite_editor.png)
![Galería de los 7 Perfiles de Visualización 2D](docs/capturas/evol_profiles_gallery.png)
![EVOL Engine — demo técnica Ruinas](docs/capturas/ruins_demo.png)

## Inicio rápido

Requisitos: **Windows 10/11 de 64 bits** con OpenGL 3.3 o superior. No hay que compilar nada: el runtime oficial de LÖVE 11.5 y ONNX Runtime ya están en el proyecto.

| Componente | Ubicación | Versión |
| --- | --- | --- |
| LÖVE (win64) | `tools/love-11.5/love-11.5-win64/` | 11.5 oficial (`love.exe`, `lovec.exe`) |
| ONNX Runtime (win‑x64, CPU) | `runtime/onnx/` | 1.32.0 (`1.32.0.20261112.3.fab30a4`) |
| Cabecera C de ORT | `runtime/onnx/include/onnxruntime_c_api.h` | 1.32.0 |
| Licencias | `tools/love-11.5/love-11.5-win64/license.txt`, `runtime/onnx/LICENSE-ONNXRuntime.txt`, `runtime/onnx/ThirdPartyNotices.txt` | — |

Desde la raíz del proyecto, en PowerShell:

```powershell
# Demo interactiva (ventana 1280×720)
.\scripts\ejecutar.ps1

# Demo técnica RPG cenital (Nivel 1: 6 zonas, PBR, GI, UI Toolkit)
.\scripts\ejecutar.ps1 --ruins

# Iluminación avanzada, plataformas y laboratorio Box2D
.\scripts\ejecutar.ps1 --lighting
.\scripts\ejecutar.ps1 --platformer
.\scripts\ejecutar.ps1 --canopy
.\scripts\ejecutar.ps1 --physics-lab

# Equivalente directo
.\tools\love-11.5\love-11.5-win64\love.exe .
```

Si la política de ejecución bloquea los scripts: `powershell -ExecutionPolicy Bypass -File scripts\ejecutar.ps1`.

> `love-main/` y `love-main.zip` son la copia de LÖVE **12.0 en desarrollo** (no se usa ni se compila en este proyecto). El runtime activo es `tools/love-11.5/`.

**Ruinas del Dosel** es el segundo nivel de plataformas. Puedes abrirlo con `--canopy` o pulsar **Enter** al alcanzar la meta de Estación de salto. Reúne tres sellos para abrir el portal. Los puntos de control recuperan los corazones y conservan los sellos recogidos cuando reapareces. Usa **A/D** o **←/→** para moverte, **↑** o **Espacio** para saltar y **X** para atacar de frente o romper cajas. Las cajas contienen un escudo de un golpe o un doble salto que dura 18 segundos. También puedes derrotar a los guardianes al caer sobre ellos. El contacto lateral te quita un corazón. Los guardianes investigan la última posición que vieron y muestran **!** antes de embestir. **F2** alterna entre ONNX y el controlador por reglas, **F3** muestra colliders y tiempos de inferencia, **F4** muestra juntas y **R** reinicia la partida.

## Controles de la demo

| Entrada | Acción |
| --- | --- |
| `W A S D` / flechas | Mover al jugador (radio 13, colisiones circulares propias). |
| `Shift` | Correr (×1.5 de velocidad). |
| Rueda del ratón | Zoom `0.6–1.8` anclado al cursor. |
| `R` | Recentrar cámara y jugador en el punto de aparición. |
| `F1` | Mostrar u ocultar el HUD. |
| `F2` | Recorrer las cinco vistas: Final → Albedo → Normales → Luz acumulada → Emisión. |
| `F3` | Muestra los pivotes que determinan la profundidad cerca del jugador. |
| `F4` | Abre el [inspector de iluminación](docs/AdvancedLighting.md) y activa los efectos. Con el inspector abierto, `Espacio` dispara un destello VFX con luz temporal en el brasero seleccionado. |
| `F7` | Activa o desactiva la contribución de luz indirecta (radiancia) en la escena cenital. |
| `Q` | Cicla el perfil de calidad `baja → media → alta` (presupuesto de partículas y resolución de radiancia). Con el inspector abierto, `Q`, `F7` y `1`–`7` no cambian la escena; pulsa `Esc` o `F4` para cerrarlo. |
| `1`–`7` | Activan o desactivan los efectos cenitales en el orden niebla, sombras, lluvia, nieve, arena, hojas y noche. Con `--environment` activo, `1`–`6` cambian el perfil ambiental. |
| `L` | Activa o desactiva la luz de barrido. |
| `M` | Activa o desactiva la música ambiental. |
| `F12` | Guardar una captura PNG en la carpeta de guardado de LÖVE (`%APPDATA%\LOVE\lumen2d\capturas`), o en `--shot-dir`. |
| `Esc` | Salir. |

La luz de barrido recorre la vista junto con su halo. Al activarla, la escena pasa de 644 a 645 sprites y de 10 a 11 luces.

El HUD muestra FPS y ms/fotograma, sprites visibles/totales, SpriteBatch y draw calls, luces visibles/totales, cámara y formato del buffer de luz.

## Línea de comandos

`lovec.exe` es la variante de consola (imprime la salida de pruebas, capturas e informes). `CLI.collect` solo reúne argumentos que empiezan por `--`, en formato `--clave=valor` o bandera.

```powershell
$lovec = ".\tools\love-11.5\love-11.5-win64\lovec.exe"
& $lovec . --help
```

| Opción | Descripción |
| --- | --- |
| `--physics-lab` | Abre el laboratorio interactivo de física 2D. |
| `--platformer` | Abre la prueba jugable de plataformas (Estación de salto). |
| `--platformer-objects=RUTA` | Carga un CSV alternativo de objetos para Estación de salto (`--platformer` o `--test`). |
| `--canopy` | Abre Ruinas del Dosel. |
| `--ruins` | Abre la demo técnica RPG cenital (3072×2048, 6 zonas, PBR 6 capas, atmósfera volumétrica, IA FSM, 5 ataques `1`–`5`, `[F]` interacciones, `F8` editor de terreno en vivo). |
| `--audit-scene[=ESCENA]` | Audita automáticamente relación de aspecto UI, contención de barras/slots y solapamientos de props sólidos (por defecto `ruins`). |
| `--canopy-map=RUTA` | Carga un CSV con las plantillas del catálogo al ejecutar `--canopy`. |
| `--lighting` | Activa la escena de iluminación avanzada: inspector, sombras, bloom, partículas y destello VFX con luz temporal. |
| `--lighting-stress` | Añade 32 luces y 32 obstáculos para medir carga. |
| `--quality=PERFIL` | Presupuesto de partículas y radiancia: `baja` (96 partículas, 128×96), `media` (160, 160×96) o `alta` (256, 192×128; por defecto). |
| `--radiance` | Activa la luz indirecta en la escena cenital (`F7` la alterna). |
| `--radiance-lab` | Abre el laboratorio interactivo de luz indirecta y campo de distancias. |
| `--radiance-bounce=N` | Ganancia de rebote de 0 a 0,9 para `--radiance-lab`. |
| `--vfx-review=NOMBRE` | Vista previa de un efecto de la biblioteca VFX (`flame_graph`, `smoke_drift`, `sparks_trail`, `magic_motes`, `shock_burst`). |
| `--vfx-seed=N` | Semilla reproducible de 0 a 2147483647 para `--vfx-review` (por defecto 7). |
| `--environment=PERFIL` | Director ambiental: `despejado`, `lluvia`, `tormenta`, `nieve`, `niebla` u `otono`; en la demo cenital o con `--canopy`. |
| `--environment-hour=N` | Hora ambiental inicial (0 ≤ N < 24); requiere `--environment`. |
| `--topdown-weather=LISTA` | Efectos cenitales separados por comas: `niebla`, `sombras`, `lluvia`, `nieve`, `arena`, `hojas`, `noche`. |
| `--profile=PERFIL` | Abre el laboratorio de vistas 2D (`top`, `side`, `topdown`, `aerial`, `isometric`, `dimetric45`, `oblique`; admite alias en español). |
| `--profile-movement=MOV` | Movimiento inicial del laboratorio (`4way`, `8way`, `diagonal45`, `free`, `platformer`, `beatEmUp`, `aerial`); requiere `--profile`. |
| `--profiles[=md\|json]` | Imprime el catálogo de vistas, movimientos, tipos de juego, compatibilidades y sistemas, y sale. |
| `--test` | Ejecuta las pruebas automatizadas y sale (código 0 = todas correctas). |
| `--test-filter=TEXTO` | Ejecuta solo las pruebas cuyo nombre contiene el texto; requiere `--test`. |
| `--review-colliders` | Abre el visor interactivo de colliders de sprites irregulares. |
| `--audit-colliders[=ID]` | Audita tolerancias y sondas sin abrir el visor (`79`, `83`, `91` o `34`). |
| `--benchmark-colliders[=N]` | Compara colliders de sprites irregulares en Box2D (1–288 cuerpos por sprite; por defecto 12). |
| `--benchmark` | Mide rendimiento con la cámara orbitando y sale. Desactiva VSync salvo `--vsync=1`. |
| `--screenshot=RUTA` | Dibuja `--frames` fotogramas, guarda un PNG en `RUTA` (absoluta o relativa) y sale. No puede combinarse con `--benchmark`; si se combina con `--test`, se ejecutan las pruebas y se ignora la captura. |
| `--seconds=N` | Duración del benchmark (por defecto 8; máximo 600). |
| `--out=RUTA` | Informe del benchmark: Markdown (`.md`) o JSON (`.json`). |
| `--frames=N` | Fotogramas antes de capturar (por defecto 6). |
| `--view=VISTA` | `0`/`final`, `1`/`albedo`, `2`/`normal`/`normales`, `3`/`luz`/`light`, `4`/`emision`/`emission`. |
| `--hud=0\|1` | Oculta o muestra el HUD (por defecto visible; las capturas de documentación usan `0`, salvo la del HUD). |
| `--time=SEGUNDOS` | Simula N segundos antes de capturar o medir (capturas reproducibles). |
| `--size=ANCHOxALTO` | Cambia el tamaño de ventana (320×240 a 7680×4320; p. ej. `1920x1080`). |
| `--vsync=0\|1` | Fuerza VSync. En benchmark el valor por defecto es `0`. |
| `--audio=0\|1` | Activa o desactiva el sonido (por defecto activado; capturas y benchmark lo silencian). |
| `--sweep` / `--sweep=1` | Activa la luz de barrido al arrancar. Por defecto está desactivada. `--sweep=0` la desactiva. |
| `--shot-dir=RUTA` | Carpeta para las capturas de `F12` en modo interactivo (debe existir). |
| `--verbose` (pruebas) | Muestra el tiempo de cada prueba y detalles. |
| `--help` | Muestra la ayuda. |

Algunas opciones son excluyentes: `--radiance-lab` y `--vfx-review` requieren un modo independiente; `--canopy-map` requiere `--canopy`; `--platformer-objects` requiere `--platformer` o `--test`; y `--environment-hour` requiere `--environment`. `--profile`, `--profile-movement` y `--profiles` también son modos independientes: no se combinan con `--test`, `--benchmark`, `--screenshot` u otros modos. `--help` muestra las reglas completas.

Ejemplos:

```powershell
& $lovec . --screenshot=docs\capturas\lumen_final.png --frames=10 --hud=0 --view=final
& $lovec . --screenshot=docs\capturas\lumen_luz.png --frames=10 --hud=0 --view=luz
& $lovec . --benchmark --seconds=8 --out=docs\benchmark.md
& $lovec . --benchmark --seconds=8 --size=1920x1080 --out=docs\benchmark_1080p.md
```

## Scripts de PowerShell

Todos se ejecutan desde la raíz del proyecto y escriben en UTF‑8 con BOM para que PowerShell 5.1 muestre bien los acentos.

| Script | Qué hace | Ejemplos |
| --- | --- | --- |
| `scripts\ejecutar.ps1` | Lanza la demo interactiva con `love.exe` y reenvía argumentos extra. | `.\scripts\ejecutar.ps1` · `.\scripts\ejecutar.ps1 --view=luz` |
| `scripts\probar.ps1` | Ejecuta `lovec.exe . --test` y reenvía argumentos. | `.\scripts\probar.ps1` · `.\scripts\probar.ps1 --verbose` |
| `scripts\capturar.ps1` | Guarda una captura PNG y sale. | `.\scripts\capturar.ps1` · `.\scripts\capturar.ps1 -Vista normal -Hud 0 -Salida docs\capturas\lumen_normales.png` · `.\scripts\capturar.ps1 -Vista luz -Tamano 1920x1080 -Tiempo 2` |
| `scripts\benchmark.ps1` | Ejecuta el benchmark y guarda el informe. | `.\scripts\benchmark.ps1` · `.\scripts\benchmark.ps1 -Segundos 8 -Salida docs\benchmark.json` · `.\scripts\benchmark.ps1 -Segundos 8 -Tamano 1920x1080 -Salida docs\benchmark_1080p.md` |

## Pruebas automatizadas

```powershell
.\scripts\probar.ps1 --verbose
# o directamente:
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test --verbose
```

La suite (`tests/run.lua`) suma **79 pruebas aprobadas**.

- **CLI y audio** (7) cubren argumentos, ayuda, alias de vistas, opciones de captura y benchmark, `--audio=0|1`, `collect` y síntesis procedural con reproducción segura.
- **Camera** (2): límites y conversión de coordenadas; seguimiento suave, salto y vibración.
- **Scene** (2): alta, culling y reutilización de la salida; colisiones circulares con compensación y deduplicación.
- **Materials** (1): identificadores, quads y mosaico.
- **Mundo** (5): texturas procedurales; composición (644 sprites, 10 luces), aforo y luces; movimiento, colisiones, orbes y luces; zoom, vista de depuración y reinicio; movimiento e iluminación de la luz de barrido.
- **Deferred** (1): canvases HDR y modo de respaldo (`allowHDR = false`).
- **Posproceso** (2): LUT procedural y bloom multinivel con umbral suave; composición con LUT, distorsión y vistas de depuración.
- **Renderer** (1): estadísticas de culling, lotes y luces.
- **App** (1): creación, teclas F1/F2, rueda, actualización y activación del barrido al arrancar.
- **ONNX** (4): disponibilidad y metadatos; inferencia por nombre, posicional y atajo; errores de entrada y liberación; apagado y reinicialización con el fixture real `tests/fixtures/tiny_add.onnx`.
- **Física y colliders** (9): 4 de `Physics` (paso fijo, contactos, sensores, filtros, consultas, formas, articulaciones, cápsulas y laboratorio) y 5 de `SpriteCollider` (cajas, malla convexa, simplificación, catálogo y fijadores).
- **Controlador y niveles de plataformas** (3): ventanas de salto y plataformas móviles; placas y compuertas enlazadas; gravedad, saltos, ascensor, meta y reaparición.
- **Editores y mapas de Ruinas del Dosel** (4): rejilla de terreno, editor de Estación de salto, editor de Ruinas del Dosel e IDs explícitos al recargar.
- **Ruinas del Dosel jugable** (2): huecos, ascenso, puntos de control, guardianes, salida condicionada, combate, cajas rompibles, potenciadores y ciclo de ataque.
- **VFX** (4): luces temporales y calidad; integración de la luz temporal en el canvas diferido del renderer; grafos de shaders con partículas visibles; ráfagas con semilla, capas, emisores, límites y limpieza.
- **Radiancia, clima y nubes** (6): cascadas de radiancia y reproyección de su historial; clima cenital; director ambiental; clima lateral de Ruinas del Dosel; niebla reactiva con deformación acotada.
- **Iluminación y profundidad** (5): sombras por píxel, oclusores acotados, focos y bloom; cobertura de sprites, normales rotadas y sombras de objetos; pivotes de profundidad en todos los buffers; persistencia y recuperación del inspector; destello de brasero con luz temporal y presupuesto de calidad.
- **Animación y sprites** (7): revisión de bandera y meta; atlas compartido con eventos; estados, interrupciones y pivotes del animador; límites alfa, proporciones y juntas de sprites; extremos, contornos y avisos de costura.
- **Report** (2): estadísticas descriptivas e informes Markdown/JSON.
- **Perfiles de vista** (11, prefijo `View profiles:`): catálogo y alias, proyección e inversa, profundidad, reglas de movimiento del artículo, tipos de juego y compatibilidades, características y sistemas, reutilización de sprites, informes Markdown/JSON, CLI y conflictos, laboratorio visual y puente con `topdown.lua`.

Los códigos de salida son `0` si todo pasa, `1` si falla alguna prueba, `2` si los argumentos son inválidos o no se cargan las pruebas, y `3` si la app no arranca (`ERROR_INICIO`).

## Benchmark

Referencia histórica anterior al orden por profundidad y a las sombras de sprites. Medida en una **NVIDIA GeForce RTX 3060** con la escena base de 644 sprites y 10 luces, barrido y VSync desactivados, cámara orbital y 45 fotogramas de calentamiento. La [guía avanzada](docs/AdvancedLighting.md#benchmark-reproducible) documenta los escenarios posteriores y los comandos para medir la versión actual.

| Resolución | FPS medio | ms/fotograma medio | p95 (ms) | p99 (ms) | Sprites visibles (medio / máx) | Luces visibles (medio / máx) | Draw calls (medio / máx) | Informe |
| --- | ---: | ---: | ---: | ---: | --- | --- | --- | --- |
| 1280×720 | 322.8 | 3.098 | 4.016 | 4.470 | 304.9 / 339 | 9.4 / 10 | 40.4 / 41 | [`docs/benchmark.md`](docs/benchmark.md) |
| 1280×720 (2.ª ejecución) | 307.4 | 3.253 | 4.103 | 5.028 | 304.8 / 341 | 9.3 / 10 | 40.4 / 41 | [`docs/benchmark.json`](docs/benchmark.json) |
| 1920×1080 | 285.4 | 3.504 | 4.537 | 5.043 | 532.8 / 576 | 10.0 / 10 | 41.0 / 41 | [`docs/benchmark_1080p.md`](docs/benchmark_1080p.md) |

En todos los casos: 28,0 lotes `SpriteBatch` y 12,0 grupos capa+material de media. El objetivo del plan (500+ sprites y 10 luces) se cumple con holgura. Las cifras dependen de la GPU y del controlador; el benchmark no usa VSync para medir el coste real por fotograma. Las mediciones se tomaron con la ventana del benchmark en primer plano: si otra ventana la tapa, el compositor de Windows puede limitar la presentación y reducir los FPS de forma artificial (se observaron caídas de ~320 a ~135 FPS con la ventana oculta).

```powershell
.\scripts\benchmark.ps1 -Segundos 8 -Salida docs\benchmark.md
.\scripts\benchmark.ps1 -Segundos 8 -Tamano 1920x1080 -Salida docs\benchmark_1080p.md
```

## Capturas

Todas están en `docs/capturas/` (1280×720, 10 fotogramas, semilla fija):

| Vista | Archivo |
| --- | --- |
| Final sin HUD | [`lumen_final.png`](docs/capturas/lumen_final.png) |
| Final con HUD | [`lumen_hud.png`](docs/capturas/lumen_hud.png) |
| Albedo | [`lumen_albedo.png`](docs/capturas/lumen_albedo.png) |
| Normales | [`lumen_normales.png`](docs/capturas/lumen_normales.png) |
| Luz acumulada | [`lumen_luz.png`](docs/capturas/lumen_luz.png) |
| Emisión | [`lumen_emision.png`](docs/capturas/lumen_emision.png) |

![Vista final con HUD](docs/capturas/lumen_hud.png)

### Capturas de los perfiles de vista

Las 7 vistas del laboratorio de perfiles (1280×720), generadas con `--profile=… --screenshot=…`:

| Vista | Archivo | Vista | Archivo |
| --- | --- | --- | --- |
| Top | [`perfil_top.png`](docs/capturas/perfil_top.png) | Aérea | [`perfil_aerial.png`](docs/capturas/perfil_aerial.png) |
| Side-Scroller | [`perfil_side.png`](docs/capturas/perfil_side.png) | Isométrica | [`perfil_isometric.png`](docs/capturas/perfil_isometric.png) |
| Top-Down | [`perfil_topdown.png`](docs/capturas/perfil_topdown.png) | Dimétrica 45° | [`perfil_dimetric45.png`](docs/capturas/perfil_dimetric45.png) |
| Oblicua | [`perfil_oblique.png`](docs/capturas/perfil_oblique.png) | Hoja de contacto | [`perfiles_contacto.png`](docs/capturas/perfiles_contacto.png) |

![Hoja de contacto de los 7 perfiles de vista](docs/capturas/perfiles_contacto.png)

## Estructura del proyecto

```text
.
├─ conf.lua                      Configuración de LÖVE (1280×720, lumen2d, módulos desactivados)
├─ main.lua                      Entrada: CLI, --help, --test y arranque de la app
├─ project_documentation.md      Documentación técnica del proyecto (actualizada)
├─ development_plan.md           Plan de fases con estado real
├─ src/
│  ├─ app.lua                    Modos demo / captura / benchmark, HUD, teclas y F12
│  ├─ engine/
│  │  ├─ camera.lua              Cámara ortográfica con zoom, límites, seguimiento y vibración
│  │  ├─ scene.lua               Rejilla espacial (celdas de 200), culling y colisiones circulares
│  │  ├─ materials.lua           Materiales (albedo, normal, emisión) y quads
│  │  ├─ deferred.lua            Pipeline diferido: G-buffer, luces, escena lineal y bloom
│  │  ├─ postfx.lua              Posproceso HDR: bloom multinivel, LUT, distorsión y pase final
│  │  ├─ renderer.lua            Culling, agrupación, SpriteBatch, luces (incl. VFX) y estadísticas
│  │  ├─ radiance_cascades.lua   Radiancia indirecta 2D, campo de distancias y reproyección
│  │  ├─ quality.lua             Perfiles de calidad: partículas y resolución de radiancia
│  │  ├─ physics.lua             Mundo Box2D, colliders, articulaciones y consultas
│  │  ├─ platformer_controller.lua / moving_platform.lua   Controlador y plataformas móviles
│  │  ├─ sprite_collider.lua / sprite_layout.lua           Colliders por alfa y ajuste de sprites
│  │  ├─ topdown.lua             Pivotes y profundidad cenital
│  │  ├─ view_profiles.lua       Catálogo de perfiles de vista 2D (proyección, compatibilidad, informes)
│  │  ├─ animator.lua / sprite_atlas.lua                   Animación por estados y atlas CSV
│  │  ├─ vfx.lua / vfx_library.lua / shader_graph.lua      VFX, luces temporales y grafos GLSL
│  │  ├─ audio.lua               Síntesis procedural y música ambiental
│  │  ├─ environment.lua         Director ambiental: perfiles, hora, viento y ciclo de día
│  │  ├─ weather.lua / ambient_effects.lua / weather_profile.lua   Clima lateral y efectos reutilizables
│  │  ├─ topdown_weather.lua     Efectos cenitales (niebla, sombras, lluvia, nieve, noche…)
│  │  └─ reactive_clouds.lua     Niebla reactiva con deformación acotada
│  ├─ demo/
│  │  ├─ world.lua               Escena «EVOL Engine»: 644 sprites, 10 luces, física circular
│  │  ├─ lighting.lua            Inspector, escena de iluminación avanzada y destello VFX
│  │  ├─ vfx_presets.lua / vfx_review.lua                  Efectos de ejemplo y vista previa
│  │  ├─ radiance_lab.lua        Laboratorio de luz indirecta
│  │  ├─ platformer.lua / platformer_objects.lua / platformer_animations.lua / levels/
│  │  ├─ canopy_ruins.lua / canopy_art.lua / canopy_map.lua / canopy_editor.lua / canopy_guards.lua
│  │  ├─ physics_lab.lua         Laboratorio de física y articulaciones
│  │  ├─ view_lab.lua            Laboratorio de vistas 2D (7 perfiles, HUD y captura)
│  │  ├─ collider_review.lua     Visor de colliders de sprites
│  │  ├─ textures.lua            Carga de los 13 materiales procedurales
│  │  └─ art/                    Generación de arte y normal maps (procgen, terrain, objects, magic)
│  ├─ ui/hud.lua                 HUD (estadísticas, vistas, controles y avisos)
│  └─ util/
│     ├─ cli.lua                 Análisis de argumentos, alias de vistas y ayuda
│     ├─ report.lua              Resumen estadístico e informes Markdown/JSON
│     ├─ animation_review.lua    Tiras de fotogramas para revisión
│     ├─ collider_benchmark.lua  Comparativa de colliders Box2D
│     └─ screenshot.lua          Captura PNG
├─ shaders/
│  ├─ deferred.lua               Cargador de shaders (no contiene la lógica del pipeline)
│  ├─ light.glsl / combine.glsl  Luz puntual/foco con normal map y presentación ACES
│  ├─ scene_hdr.glsl             Composición lineal HDR de la escena
│  ├─ postfx_down.glsl / postfx_up.glsl / postfx_final.glsl   Bloom multinivel y pase final
│  ├─ bloom.glsl                 Bloom de un nivel (referencia histórica, sin uso)
│  ├─ sprite_normal.glsl / sprite_emission.glsl / sprite_owner.glsl   Pasadas de sprites
│  └─ vfx_wave.glsl              Onda VFX
├─ lua/ai/onnx.lua               Envoltorio de ONNX Runtime para LuaJIT FFI
├─ check.py                      Verificación reproducible (suite, catálogos, capturas, docs, Git)
├─ assets/                       Arte PNG y catálogo de sprites de ejemplo
├─ tools/lumen_mcp/              Servidor MCP, catálogo de integraciones y comprobación
├─ tests/
│  ├─ run.lua                    Suite de 79 pruebas automatizadas
│  └─ fixtures/tiny_add.onnx     Modelo real de prueba: y = x + [[1,2],[3,4]]
├─ docs/
│  ├─ Lighting.md / AdvancedLighting.md    Pipeline diferido, inspector, calidad y radiancia
│  ├─ Integracion_MotorGfx.md              Revisión de motor_gfx y posproceso HDR integrado
│  ├─ VFX.md / Animation2D.md / Physics.md / Reusable2D.md
│  ├─ ONNX.md / MCP.md / PlatformerSystems.md / REVISION_DOCUMENTACION.md
│  ├─ COMPARATIVA_UNITY_Y_HOJA_DE_RUTA.md  Hoja de ruta y criterios de aceptación
│  ├─ benchmark.md / .json / benchmark_1080p.md   Resultados de rendimiento
│  └─ capturas/                  Capturas PNG de la demo y de las vistas de depuración
├─ scripts/                      ejecutar.ps1, probar.ps1, capturar.ps1, benchmark.ps1
├─ runtime/onnx/                 ONNX Runtime 1.32.0: DLL principal, DLL auxiliar, cabecera y licencias
├─ tools/love-11.5/              Runtime oficial de LÖVE 11.5 para Windows x64
├─ love-main/ y love-main.zip    Copia de LÖVE 12.0-dev (no se usa; se conserva sin modificar)
└─ .vscode/                      Configuración local de CMake para love-main (no forma parte del juego)
```

## Documentación

La [guía de animación 2D](docs/Animation2D.md) explica los clips, los pivotes y las secuencias disponibles en el catálogo de ejemplo.

La [guía de VFX](docs/VFX.md) documenta los emisores, las ráfagas, los grafos de partículas y las luces temporales que usa el pase diferido (`Espacio` en el inspector de `--lighting`).

La [guía de iluminación avanzada](docs/AdvancedLighting.md) reúne el inspector, las sombras, el bloom, los perfiles de calidad y la radiancia indirecta.

El [servidor MCP local](docs/MCP.md) permite consultar Estación de salto, listar sprites, ejecutar pruebas, recibir capturas PNG, validar el desplazamiento y los vínculos de placas, editar mapas de Ruinas del Dosel y revisar clima, animación, VFX e iluminación antes de guardar.

La [guía de sistemas reutilizables](docs/Reusable2D.md) cubre el controlador de plataformas, el movimiento de ascensores, la profundidad cenital, el ajuste de sprites, el clima y los efectos reutilizables.

| Documento | Contenido |
| --- | --- |
| [`project_documentation.md`](project_documentation.md) | Documentación técnica actualizada: requisitos, runtime, pipeline, demo, pruebas, benchmark, distribución y próximos pasos. |
| [`development_plan.md`](development_plan.md) | Plan de desarrollo por fases con estado (hecho / sustituido / pendiente) y próximos pasos priorizados. |
| [Comparativa con Unity y hoja de ruta](docs/COMPARATIVA_UNITY_Y_HOJA_DE_RUTA.md) | Investigación comparativa, prioridades y criterios de aceptación por fase. |
| [`docs/Lighting.md`](docs/Lighting.md) | Pipeline diferido, G-buffer, shaders, uniforms, luces de la demo, culling, materiales y limitaciones. |
| [`docs/AdvancedLighting.md`](docs/AdvancedLighting.md) | Inspector, sombras, bloom, perfiles de calidad, radiancia indirecta y benchmark reproducible. |
| [`docs/VFX.md`](docs/VFX.md) | Partículas, emisores, ondas, grafos de shaders y luces temporales en el render diferido. |
| [`docs/ONNX.md`](docs/ONNX.md) | Runtime 1.32.0, API de `lua/ai/onnx.lua`, tipos, opciones, errores, fixture y distribución. |
| [`docs/REVISION_DOCUMENTACION.md`](docs/REVISION_DOCUMENTACION.md) | Qué decía la documentación inicial, qué se encontró y cómo se corrigió. |
| [`docs/benchmark.md`](docs/benchmark.md) / [`docs/benchmark.json`](docs/benchmark.json) / [`docs/benchmark_1080p.md`](docs/benchmark_1080p.md) | Informes de rendimiento generados por el juego. |

## Notas y limitaciones conocidas

- **Sin empaquetado todavía**: no hay instalador ni build portable firmada; para distribuir hay que copiar el runtime de LÖVE 11.5, el proyecto y `runtime/onnx/` (**ambas** DLL: `onnxruntime.dll` y `onnxruntime_providers_shared.dll`).
- **ONNX se ejecuta en CPU de forma síncrona.** Ruinas del Dosel usa una política lineal para los guardianes. F2 alterna con la evaluación equivalente en Lua y F3 muestra la latencia media.
- **Física 2D.** La demo cenital usa colisiones circulares. El [laboratorio Box2D](docs/Physics.md) permite probar cuerpos rígidos, colliders, sensores y articulaciones.
- **Iluminación.** La escena base usa luces puntuales. El [modo avanzado](docs/AdvancedLighting.md) añade oclusores rectangulares, focos, bloom, partículas, luces temporales VFX, perfiles de calidad (`--quality` / `Q`) y radiancia indirecta (`F7` / `--radiance`). El buffer de luz admite respaldo RGBA8.
- **Módulos desactivados** en `conf.lua`: `joystick`, `touch` y `video`; el **audio está activo**: los sonidos se sintetizan proceduralmente (`src/engine/audio.lua`, sin archivos externos), con la tecla **M** para la música ambiental y `--audio=0|1` para silenciarlo.
