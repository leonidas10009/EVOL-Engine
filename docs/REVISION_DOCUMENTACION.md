# Revisión de la documentación inicial

Esta auditoría conserva los hallazgos de la revisión inicial. Para consultar las capacidades y pruebas vigentes, usa la [documentación técnica](../project_documentation.md) y el [plan de desarrollo](../development_plan.md).

- **Fecha de revisión:** 21‑12‑2026
- **Alcance:** versiones iniciales de `project_documentation.md` (70 líneas) y `development_plan.md` (65 líneas), contrastadas con el código, el entorno y las mediciones reales.
- **Resultado:** ambos documentos se reescribieron con el estado real; además se crearon `README.md`, `docs/Lighting.md`, `docs/ONNX.md`, `docs/benchmark.md`, `docs/benchmark.json`, `docs/benchmark_1080p.md`, `docs/capturas/*.png` y `scripts/*.ps1`.

## 1. Resumen ejecutivo

La documentación inicial describía la **intención** del proyecto, pero varias afirmaciones no se correspondían con lo que existe ni con lo que se puede ejecutar:

1. **LÖVE 1.14 / 1.15 no existen** como versiones publicadas. El repositorio incluye `love-main/`, que resulta ser **LÖVE 12.0 en desarrollo** (`LOVE_VERSION_STRING "12.0"`) y no se compila de forma directa sin el megasource y sus submódulos. Se usa el binario oficial **LÖVE 11.5 win64**.
2. **ONNX Runtime 1.15.1 «estática»** era incorrecto en versión y empaquetado: el paquete oficial de Windows es dinámico, requiere una DLL auxiliar y la versión activa del proyecto es **1.32.0**.
3. **El pipeline de iluminación no es de dos *canvas* ni vive en `shaders/deferred.lua`**: hay cuatro *canvas* (G‑buffer de tres más luz HDR) coordinados por `src/engine/deferred.lua` y dos shaders GLSL (`shaders/light.glsl` y `shaders/combine.glsl`). `shaders/deferred.lua` es solo un cargador.
4. **No hay Box2D**: `conf.lua` desactiva `love.physics`; las colisiones son círculos propios sobre rejilla espacial, así que los *collision filters* del plan no aplican. (Nota: desde 21‑12‑2026, el módulo `physics` está activo en `conf.lua`, y se usa el sistema `SpriteCollider` en `src/engine/sprite_collider.lua` con pruebas en `tests/run.lua`)
5. **El empaquetado, el instalador, la firma digital, MNIST, la integración de la IA en la jugabilidad y las tareas de la fase 6 siguen pendientes.** El resto del plan (motor, demo, iluminación, optimización, pruebas, benchmark, documentación) está hecho y verificado. (Nota: desde 21‑12‑2026, el módulo `physics` está activo en `conf.lua`, y el audio también; el módulo `audio` fue activado en la fecha indicada.)

## 2. Hallazgos detallados

| # | Documento / sección | Decía | Realidad comprobada | Corrección o decisión |
| ---: | --- | --- | --- | --- |
| 1 | `project_documentation.md` §1–3; `development_plan.md` fase 1 | Clonar LÖVE 1.14/1.15, `git checkout 1.14.0`, compilar con CMake + Ninja y `-DLIBLOVE_ENABLE_VULKAN=ON -DLIBLOVE_ENABLE_SDL2=ON`. | No hay etiquetas 1.14/1.15. `love-main/love-main/src/common/version.h` declara `LOVE_VERSION_STRING "12.0"` (desarrollo). El código está anidado en `love-main/love-main`, no se compiló ni se modificó. Los flags citados no se comprobaron contra el CMake real y no eran necesarios para el objetivo; LÖVE 11.x usa OpenGL. | Usar el runtime oficial **LÖVE 11.5 win64** en `tools/love-11.5/love-11.5-win64/` y fijar `t.version = "11.5"` en `conf.lua`. `love-main/` y `love-main.zip` se conservan sin tocar y quedan fuera del runtime del juego. |
| 2 | `project_documentation.md` §4; `development_plan.md` fase 2 | Descargar ONNX Runtime 1.15.1 «estática» y copiar `onnxruntime.dll` a la raíz; «código de referencia incluido en el repositorio». | El paquete oficial de ONNX Runtime para Windows es **dinámico** (DLL + biblioteca de importación). `onnxruntime.dll` referencia además `onnxruntime_providers_shared.dll`. No existía ningún código de integración en el repositorio. | Usar **ONNX Runtime 1.32.0** (`1.32.0.20261112.3.fab30a4`, win‑x64, proveedor CPU) en `runtime/onnx/`: `onnxruntime.dll`, `onnxruntime_providers_shared.dll`, `include/onnxruntime_c_api.h`, licencias y avisos de terceros. `lua/ai/onnx.lua` se escribió desde cero (806 líneas) con LuaJIT FFI y `ffi.load`. |
| 3 | `project_documentation.md` §4; `development_plan.md` 2.2 y 2.4 | API mínima `load_model` y `run`; `docs/ONNX.md` citado pero inexistente. | La capa implementada expone `init`, `is_available`, `load_model`, `load_model_from_bytes`, `run`, `model:run`, `model:release`, `runtime_version` y `shutdown`, con validación de formas, tipos y errores. `docs/ONNX.md` no existía. | Se documenta la API real en [`docs/ONNX.md`](ONNX.md), incluida la lista de tipos, opciones de sesión, errores y el fixture de prueba. |
| 4 | `project_documentation.md` §5; `development_plan.md` 3.1–3.2 | Dos *canvas* (`diffuse`, `light`); shader deferred en `shaders/deferred.lua`. | La implementación real tiene **cuatro canvas**: `diffuse`, `normal` y `emission` (`rgba8`) y `light` (`rgba16f` HDR, con respaldo `rgba8`). Las pasadas (G‑buffer → luces → composición) están en `src/engine/deferred.lua`; la iluminación en `shaders/light.glsl` y la composición/tonemap en `shaders/combine.glsl`. `shaders/deferred.lua` solo carga ambos shaders. | Se mantiene la arquitectura real y se documenta en [`docs/Lighting.md`](Lighting.md) y en `project_documentation.md`. |
| 5 | `project_documentation.md` §6; `development_plan.md` 4.1–4.3 | «Habilitar LuaJIT (incluido en LOVE 1.14+)»; usar *collision filters* de Box2D. | LÖVE 11.5 ya incluye LuaJIT; no hay nada que habilitar y el módulo ONNX depende de `jit`/`ffi`. `conf.lua` desactiva `t.modules.physics = false`: no hay Box2D. Las colisiones son círculos propios con `collisionOffsetY`, dos iteraciones de empuje y consulta a la rejilla espacial con deduplicación por sello. | LuaJIT se documenta como requisito ya cubierto por LÖVE 11.5. La tarea de física se sustituye por la solución real (rejilla espacial de celdas de 200, colisiones circulares propias); no hay *collision filters*. |
| 6 | `project_documentation.md` §7; `development_plan.md` fase 5 | Copiar `love.exe`, `love.dll` y `onnxruntime.dll`; instalador NSIS/Inno Setup; firma con `signtool`/`openssl`; pruebas de build final. | No se ha generado ninguna distribución, instalador ni firma. Copiar solo `onnxruntime.dll` es insuficiente: también hace falta `onnxruntime_providers_shared.dll`. | Todo el empaquetado queda como **pendiente** en el plan, con la lista mínima de archivos a incluir (runtime completo de LÖVE 11.5 + proyecto + `runtime/onnx/`). |
| 7 | `development_plan.md` 2.3 | Probar con un modelo MNIST. | No se incluyó MNIST (requiere descarga y un modelo externo). Se creó un modelo ONNX real y mínimo, `tests/fixtures/tiny_add.onnx` (`y = x + [[1,2],[3,4]]`, `float32`, 2×2), que valida carga por ruta y por bytes, inferencia, formas, errores y reinicialización. | Se documenta el fixture y se deja MNIST + integración en la jugabilidad como pendiente. |
| 8 | `development_plan.md` 3.4 | Medir FPS con 500 sprites + 10 luces. | La demo tiene **644 sprites** y **10 luces**. Benchmark ejecutado a 1280×720 (dos veces) y 1920×1080: 322.8 / 307.4 / 285.4 FPS medios en una RTX 3060 (ventana en primer plano). | Objetivo superado; resultados en `docs/benchmark.md`, `docs/benchmark.json`, `docs/benchmark_1080p.md` y resumen en [`docs/Lighting.md`](Lighting.md#10-rendimiento-medido). |
| 9 | `development_plan.md` 4.3 (segunda) / threading | Mover la inferencia a un hilo de C++ si es lenta. | No se ha hecho: la inferencia es síncrona, en el hilo principal de LÖVE. El benchmark de la demo no ejecuta modelos ONNX. | Se mantiene como pendiente; se documenta el riesgo de bloquear el fotograma con modelos grandes. |
| 10 | `project_documentation.md` §8; `development_plan.md` fase 6 | Android, UI para ajustar luces, *particle system*, IA generativa local; hitos por semanas. | Nada de la fase 6 está iniciado. Además, Android requiere revisar `conf.lua` (hay módulos desactivados), el runtime ONNX win‑x64 incluido no sirve allí y el empaquetado queda para después. | Se conserva como líneas futuras, sin marcar nada como hecho. Los hitos semanales originales se sustituyen por el estado real por fases. |
| 11 | `development_plan.md` (formato) | Dos tareas numeradas «4.3»; filas con celdas de más o de menos; rango «1‑14». | Errores de edición del borrador. | Corregido al reescribir el plan. |

## 3. Qué se conservó de la documentación original

- El objetivo general: motor 2‑D sobre LÖVE con iluminación diferida estilo Unity eficiente en Windows e inferencia ONNX local.
- La plataforma principal (Windows 10/11 x64) y el enfoque en rendimiento (culling, SpriteBatch, LuaJIT).
- La estructura de fases del plan (base LÖVE, ONNX, iluminación, optimización, distribución, próximos proyectos), ahora con estado real y sin estimaciones ficticias.
- Los próximos pasos de fase 6 (Android, UI de parámetros de luz, *particle system*, IA generativa local) como trabajo futuro.
- La nota de autoría final («© 2026 El Equipo de Desarrollo»).

## 4. Verificación realizada

| Comprobación | Resultado |
| --- | --- |
| `scripts/probar.ps1 --verbose` | **24 correctas, 0 fallidas** (~1,0 s), incluidas las cuatro pruebas de ONNX. |
| Captura y benchmark con `--sweep` | Se generó un PNG y terminó un benchmark de 1 s a 1280×720. El informe confirmó 645 sprites y 11 luces en la escena. |
| `lovec.exe . --help` | Ayuda completa con modos, opciones y controles. |
| Capturas de documentación (6 PNG en `docs/capturas/`) | Generadas con `--frames=10 --hud=0\|1` y vistas `final`, `albedo`, `normal`, `luz`, `emision`; revisadas visualmente (incluido el panel del HUD sin cortes). |
| Benchmark 1280×720 | `docs/benchmark.md` (322.8 FPS) y `docs/benchmark.json` (307.4 FPS, JSON válido). |
| Benchmark 1920×1080 | `docs/benchmark_1080p.md` (285.4 FPS). |
| Inspección de `love-main/love-main/src/common/version.h` | `LOVE_VERSION_STRING "12.0"`, `VERSION_MAJOR = 12`. |
| Inspección de `runtime/onnx/onnxruntime.dll` | Versión de archivo `1.32.0.20261112.3.fab30a4`; referencia a `onnxruntime_providers_shared.dll`. |
| Recuento de la escena (`World:getCounts`) | 644 sprites y 10 luces por defecto. Con el barrido activado hay 645 sprites y 11 luces. Los informes publicados miden la escena base. |
| Scripts `scripts/*.ps1` | Ejecutados con `probar.ps1 --verbose`, `capturar.ps1 -Vista luz`, `benchmark.ps1 -Segundos 1` y `ejecutar.ps1 --screenshot=...`; los cuatro terminan con código 0 (BOM UTF‑8 verificado). |

## 5. Archivos nuevos y actualizados

| Archivo | Estado |
| --- | --- |
| `README.md` | Nuevo: inicio rápido, controles, CLI, scripts, pruebas, benchmark, capturas, estructura y limitaciones. |
| `project_documentation.md` | Actualizado: documento técnico vigente. |
| `development_plan.md` | Actualizado: fases con estado real, pendientes y próximos pasos priorizados. |
| `docs/Lighting.md` | Nuevo: pipeline diferido, shaders y uniforms, luces de la demo, culling, materiales, rendimiento y limitaciones. |
| `docs/ONNX.md` | Nuevo: runtime 1.32.0, API, tipos, opciones, errores, fixture, pruebas, distribución y próximos pasos. |
| `docs/REVISION_DOCUMENTACION.md` | Nuevo: este documento. |
| `docs/benchmark.md`, `docs/benchmark.json`, `docs/benchmark_1080p.md` | Nuevos: informes reales generados por `--benchmark`. |
| `docs/capturas/lumen_*.png` | Nuevos: 6 capturas (final, HUD, albedo, normales, luz, emisión). |
| `scripts/ejecutar.ps1`, `probar.ps1`, `capturar.ps1`, `benchmark.ps1` | Nuevos: envoltorios de PowerShell probados. |
