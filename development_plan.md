# Plan de Desarrollo — EVOL Engine

**Última revisión:** 23 de diciembre de 2026.

EVOL Engine es un motor 2D sobre LÖVE 11.5 para crear juegos con ayuda de asistentes y probar modelos locales. El primer hito de producto sigue siendo un juego de dos niveles con arte externo, edición asistida mediante MCP, un NPC evaluable con un modelo local y un paquete portable para Windows.

## Avance frente a la hoja de ruta

La [animación 2D](docs/Animation2D.md) tiene una base reutilizable de clips, estados, transiciones, eventos y pivotes. El animador importa clips desde un atlas PNG con manifiesto CSV. MCP devuelve tiras para revisar la bandera y la puerta de meta. Quedan la edición visual, el empaquetado automático y los ajustes desde MCP.

| Fase de la [comparativa con Unity](docs/COMPARATIVA_UNITY_Y_HOJA_DE_RUTA.md) | Estado | Implementado y comprobado | Qué falta para cerrar el hito |
| --- | --- | --- | --- |
| **0. MCP y modelos locales** | **Parcial** | MCP expone plantillas, validación de CSV por carga y dibujo, pruebas, captura de Estación de salto y edición validada de su placa. Los guardianes de Ruinas del Dosel alternan entre ONNX y la política equivalente en Lua con F2. F3 muestra el recuento y la media de inferencia. | Crear y enlazar instancias por MCP, guardar cambios validados y automatizar la comparación de IA con entradas y métricas repetibles. [MCP](docs/MCP.md) · [ONNX](docs/ONNX.md) |
| **1. Escenas guardables y recursos externos** | **Parcial** | Estación de salto usa un CSV de objetos con IDs. Ruinas del Dosel usa un catálogo compartido con MCP y admite mapas CSV alternativos con varias instancias de cajas, enemigos, sellos y puntos de control. | Unificar formatos, asignar IDs estables, guardar vínculos y añadir importación de atlas y mapas por capas. [Catálogo de mecánicas](assets/platformer/mechanics.tsv) |
| **2. Niveles e interacciones** | **Parcial** | Los dos niveles están conectados por la meta de Estación de salto. Hay Box2D, controlador de plataformas, ascensor, unión visual de terreno, combate, cajas rompibles, potenciadores, sellos y puntos de control. | Generalizar placas y compuertas vinculadas, añadir plataformas unidireccionales, pendientes, materiales de superficie y peligros configurables. [Física](docs/Physics.md) · [Sistemas reutilizables](docs/Reusable2D.md) |
| **3. Juego vertical y distribución** | **Parcial** | Dos niveles jugables con arte externo, animación, audio procedural y VFX. Ruinas del Dosel conserva los sellos al reaparecer durante la partida. | Guardar entre sesiones, añadir pausa, opciones, controles configurables y mando, y validar un ZIP portable en una máquina limpia. Verificar los derechos de redistribución del arte de ejemplo. |
| **4. Iluminación, efectos y diagnóstico** | **Funcional en la demo** | Inspector con guardado local, luces puntuales y focos, sombras de paredes y objetos, bloom multinivel, posproceso HDR (LUT, distorsión, viñeta suave y grano), VFX reutilizables con luces temporales, perfiles de calidad, radiancia indirecta con reproyección y benchmark de estrés con tiempos en CPU. Pruebas de píxeles para sombras, profundidad, emisión, luces VFX y juntas. | Medición GPU por pasada y extensión de los ajustes de luz a escenas guardadas independientes. [Iluminación avanzada](docs/AdvancedLighting.md) · [Integración de `motor_gfx`](docs/Integracion_MotorGfx.md) |

**Verificación actual.** La suite de LÖVE tiene 79 pruebas, incluidas la integración de la luz temporal VFX en el canvas diferido, el destello del brasero con presupuesto de calidad, el posproceso HDR (LUT procedural, bloom multinivel, distorsión y depuración), la reproyección del historial de radiancia y 11 pruebas de `View profiles:` sobre el catálogo de vistas 2D (`src/engine/view_profiles.lua`, guía en `docs/ViewProfiles.md`). La integración MCP cubre el catálogo, mapas CSV válidos y rechazados, pruebas jugables, captura PNG y edición de la placa sobre una copia. Las cifras de rendimiento conservan las condiciones originales de medición. [Suite](tests/run.lua) · [Verificación MCP](tools/lumen_mcp/smoke_test.py)

**Próximo hito.** Unificar los formatos de ambos niveles y añadir edición visual con validación y deshacer. Los vínculos por ID ya se prueban con dos pares de placas y compuertas y se pueden editar por MCP.

El [catálogo de sistemas de plataformas](docs/PlatformerSystems.md) audita qué componentes ya se pueden reutilizar y prioriza sus variantes y casos de prueba.

## Plan técnico original

La numeración de las secciones siguientes conserva el plan inicial. Sus fases 3 y 4 describen la base gráfica y la optimización original. La tabla anterior sigue las prioridades de producción de la comparativa con Unity. [Auditoría del borrador original](docs/REVISION_DOCUMENTACION.md)

**Estados:** `Hecho` · `Hecho parcial` · `Sustituido` (se resolvió de otra forma) · `Pendiente` · `No aplica`.

| Fase | Estado |
| --- | --- |
| 1. Base de LÖVE | **Completada** usando el binario oficial 11.5 (sin compilar). |
| 2. ONNX Runtime | **Integrado en la jugabilidad** mediante la política de guardianes. Queda la evaluación automatizada. |
| 3. Iluminación 2‑D diferida | **Completada y ampliada** (G‑buffer, normal maps, emisión, HDR, ACES, depuración). |
| 4. Optimización general | **Base funcional** con culling, lotes y diagnóstico en CPU. Medición GPU e inferencia en segundo plano pendientes de evaluación. |
| 5. Build y distribución | **Pendiente**. |
| 6. Próximos proyectos | **Parcial** con VFX e inspector de luces disponibles. Android e IA generativa pendientes. |

## 1. Base de LÖVE

| Tarea | Descripción | Estado | Notas |
| --- | --- | --- | --- |
| 1.1 Obtener LÖVE | Elegir versión y runtime | **Hecho** | Binario oficial **LÖVE 11.5 win64** en `tools/love-11.5/love-11.5-win64/`. Se descartaron LÖVE 1.14/1.15 (no existen) y `love-main/` (LÖVE 12.0‑dev, no compilado). |
| 1.2 Compilar en Windows | CMake + Ninja/VS | **No aplica** | No fue necesario; los flags `-DLIBLOVE_ENABLE_VULKAN=ON` / `SDL2` no se verificaron. Se usa el runtime oficial. |
| 1.3 Prueba inicial | Arrancar la demo base | **Hecho** | `love.exe .`, `--help`, demo interactiva y modo captura funcionando. |
| 1.4 Configuración del juego | `conf.lua` | **Hecho** | `lumen2d`, `t.version = "11.5"`, 1280×720, redimensionable, vsync 1; módulos `joystick`, `touch`, `video` desactivados; `audio` activado. |
| 1.5 Empaquetado del runtime | Copiar LÖVE + DLL de ONNX | **Pendiente** | Trasladado a la fase 5. |

## 2. Integrar ONNX Runtime

| Tarea | Descripción | Estado | Notas |
| --- | --- | --- | --- |
| 2.1 Obtener ONNX Runtime | Paquete para Windows x64 | **Hecho** | **1.32.0** dinámico (no 1.15.1 estático) en `runtime/onnx/`: `onnxruntime.dll`, `onnxruntime_providers_shared.dll`, cabecera C, licencias. |
| 2.2 Configurar FFI en Lua | Envoltorio `lua/ai/onnx.lua` | **Hecho** | 732 líneas; `ffi.load` + `OrtGetApiBase`; sin `__stdcall`. API: `init`, `is_available`, `load_model`, `load_model_from_bytes`, `run`, `model:run`, `model:release`, `runtime_version`, `shutdown`. |
| 2.3 Probar con modelo real | Carga, inferencia y errores | **Hecho** | Fixture real `tests/fixtures/tiny_add.onnx` (`y = x + [[1,2],[3,4]]`); 4 pruebas automatizadas. |
| 2.4 Documentar | Guía de uso | **Hecho** | [`docs/ONNX.md`](docs/ONNX.md): API, tipos, opciones, errores, distribución. |
| 2.5 Probar un modelo de juego | Conectar un modelo útil al bucle | **Hecho** | `canopy_guard.onnx` selecciona patrullar o perseguir en Ruinas del Dosel. MNIST queda como prueba opcional del plan original. |
| 2.6 Medir y optimizar inferencia | Coste por inferencia y evaluación reproducible | **Parcial** | F3 muestra el número de inferencias y su media. Faltan informes automáticos y mediciones de impacto por fotograma. |

## 3. Iluminación 2‑D diferida

| Tarea | Descripción | Estado | Notas |
| --- | --- | --- | --- |
| 3.1 Canvas del pipeline | G‑buffer, luz y escena | **Hecho** | Cinco canvas: `diffuse`, `normal`, `emission` (`rgba8`), y `light` y `scene` (`rgba16f` HDR con respaldo `rgba8`). `scene` guarda la composición lineal para el posproceso. Sustituye a los dos canvas del borrador. |
| 3.2 Shaders | Pasadas de geometría, luz, escena y posproceso | **Hecho** | Lógica en `src/engine/deferred.lua` y `src/engine/postfx.lua`; shaders en `shaders/light.glsl`, `shaders/scene_hdr.glsl`, `shaders/postfx_down.glsl`, `shaders/postfx_up.glsl`, `shaders/postfx_final.glsl` y `shaders/combine.glsl` (respaldo y depuración). `shaders/deferred.lua` es solo el cargador. |
| 3.3 Integrar al juego | `love.draw` / bucle de la demo | **Hecho** | `src/app.lua`, `src/engine/renderer.lua`, `src/demo/world.lua`; 13 materiales procedurales con albedo, normal map y emisión. |
| 3.4 Pruebas de rendimiento | 500+ sprites y 10 luces | **Hecho** | El benchmark inicial midió **644 sprites y 10 luces**. La [guía avanzada](docs/AdvancedLighting.md#benchmark-reproducible) recoge escenarios posteriores y permite medir el renderer actual. |
| 3.5 Optimizar culling y lotes | Rejilla, culling, SpriteBatch | **Hecho** | Rejilla de 200×200, margen 180, culling de luces y lotes reutilizados que respetan la profundidad al solapar sprites. |
| 3.6 Documentar | Guía de iluminación | **Hecho** | [`docs/Lighting.md`](docs/Lighting.md). |
| 3.7 Extras | Normal maps, emisión, tonemap, depuración | **Hecho** | Emisión aditiva, viñeta, ACES, gamma, 5 vistas con `F2`/`--view`, benchmark CLI e informes Markdown/JSON. |
| 3.8 Posproceso HDR y radiancia | Bloom multinivel, LUT, distorsión, reproyección | **Hecho** | `src/engine/postfx.lua`, escena lineal HDR, LUT procedural 1024 × 32, distorsión en pantalla, aberración radial, viñeta `smoothstep`, grano y reproyección del historial de radiancia. Ver [`docs/Integracion_MotorGfx.md`](docs/Integracion_MotorGfx.md). |

## 4. Optimización general

| Tarea | Descripción | Estado | Notas |
| --- | --- | --- | --- |
| 4.1 LuaJIT | Confirmar que LÖVE usa LuaJIT | **Hecho** | LÖVE 11.5 ya lo incluye; es requisito de `lua/ai/onnx.lua` (FFI) y funciona en las pruebas. No hay que «habilitarlo». |
| 4.2 SpriteBatch | Agrupar draw calls | **Hecho** | Lotes cacheados por pasada y grupo. El número de lotes depende de la profundidad y los sprites visibles. |
| 4.3 Filtros de física | *Collision filters* en Box2D | **Hecho** | El [módulo Box2D](docs/Physics.md) ofrece filtros, sensores y articulaciones. Lo usan el laboratorio y Estación de salto. La demo cenital conserva sus colisiones propias. |
| 4.4 Threading | Mover inferencia a hilo/C++ si es lenta | **Pendiente** | Sin integrar aún; ver tarea 2.6. |
| 4.5 Medición e informes | Benchmark reproducible | **Hecho** | `--benchmark` con `--seconds`, `--size`, `--out` (.md/.json) y `src/util/report.lua`; informes en `docs/`. |

## 5. Build y distribución (pendiente)

| Tarea | Descripción | Estado | Notas |
| --- | --- | --- | --- |
| 5.1 Paquete portable / `.love` | LÖVE 11.5 + juego + `runtime/onnx/` | **Pendiente** | Incluir **ambas** DLL de ORT (`onnxruntime.dll` y `onnxruntime_providers_shared.dll`) y las DLL de soporte de LÖVE. Valorar un `.love` o carpeta con `love.exe`. |
| 5.2 Instalador | NSIS o Inno Setup | **Pendiente** | No iniciado. |
| 5.3 Firma digital | `signtool` u OpenSSL | **Pendiente** | No iniciado. |
| 5.4 Pruebas en build final | Máquina limpia | **Pendiente** | Ejecutar `--test`, demo, capturas y benchmark desde la build empaquetada. |

## 6. Próximos proyectos

| Tarea | Descripción | Estado | Notas |
| --- | --- | --- | --- |
| 6.1 Compatibilidad Android | LÖVE Android + ONNX para Android | **Pendiente** | Requiere revisar módulos desactivados en `conf.lua`, un runtime ONNX Android y empaquetado propio; no es solo compilar. |
| 6.2 Particle system | Motor de partículas simple | **Hecho** | [VFX reutilizables](docs/VFX.md) con ráfagas, emisores, animación, ondas, grafos GLSL y luces temporales. Ejemplos en ambas demos. |
| 6.3 IA generativa local | GAN, difusión u otros modelos | **Pendiente** | No iniciado; antes conviene completar 2.5–2.6. |
| 6.4 UI de parámetros de luz | Ajustar ambiente, exposición, luces… | **Parcial** | [Inspector F4](docs/AdvancedLighting.md) con radio, RGB, intensidad, foco, sombras, bloom y partículas, guardado local, destello VFX (`Espacio`), perfiles de calidad y radiancia indirecta. Ambiente y exposición siguen en la configuración de la escena. |
| 6.5 Capturas, scripts y documentación | Material reproducible | **Hecho** | `docs/capturas/`, `scripts/*.ps1`, `README.md`, `docs/Lighting.md`, `docs/AdvancedLighting.md`, `docs/VFX.md`, `docs/ONNX.md`, `docs/REVISION_DOCUMENTACION.md`. |

## Hitos: previsión original y estado real

| Hito original | Estado real |
| --- | --- |
| Semana 1–2: clonar/compilar LÖVE y empaquetar | Runtime oficial **11.5** listo; compilación descartada; empaquetado trasladado a la fase 5. |
| Semana 3–4: integrar ONNX Runtime y probar con MNIST | Núcleo ONNX probado con un fixture real y usado por los guardianes. MNIST queda como prueba opcional. |
| Semana 5–6: iluminación 2‑D diferida | **Completado y superado** (G‑buffer de 4 canvas, HDR, normal maps, emisión, ACES, vistas de depuración). |
| Semana 7: optimización (culling, batch, JIT) | **Completado**: rejilla espacial, SpriteBatch cacheados, culling de luces, benchmark. LuaJIT ya venía en LÖVE. |
| Semana 8: build final y distribución | **Pendiente** (fase 5). |

## Próximos pasos priorizados

1. **Formato común y edición asistida.** Unificar plantillas, IDs y vínculos. Validar como primer caso dos placas y dos compuertas independientes, editadas y guardadas mediante MCP.
2. **Autoría de niveles.** Importar mapas por capas y atlas con pivotes y animaciones. Generalizar plataformas unidireccionales, pendientes, superficies y peligros.
3. **Evaluación de IA.** Configurar los arquetipos por datos y comparar reglas y ONNX con las mismas entradas y métricas. Medir el coste por fotograma.
4. **Partida y distribución.** Guardar progreso y opciones, añadir pausa y mando, y verificar una entrega portable de Windows en una máquina limpia.
5. **Herramientas gráficas.** Asociar los ajustes de luz a escenas guardadas y medir el tiempo de GPU por pasada.

## Registro de cambios

- **23‑12‑2026:** integración del posproceso HDR de `motor_gfx` (`postfx.lua`, escena lineal HDR, bloom multinivel, LUT procedural, distorsión, aberración, viñeta suave y grano) y reproyección del historial de radiancia al mover la cámara. Guía `docs/Integracion_MotorGfx.md` y suite ampliada a 79 pruebas.
- **22‑12‑2026 (II):** perfiles de vista 2D (`view_profiles.lua`), laboratorio `--profile=…` (`view_lab.lua`), catálogo `--profiles=md|json`, 11 pruebas `View profiles:` (suite 76) y capturas de las 7 vistas. Guías `docs/ViewProfiles.md` y `docs/ViewProfilesCatalog.md`.
- **22‑12‑2026:** luces temporales de VFX conectadas al render diferido: el renderer añade `frame.vfx.lights` a las luces visibles, `--lighting` incorpora el destello `brazier_flare` (`Espacio` con el inspector abierto), el presupuesto de partículas sigue los perfiles de calidad (96/160/256) y la suite pasa a 65 pruebas. Se actualizan README, guías de iluminación avanzada, VFX y documentación técnica.
- **22‑12‑2026:** se documentan los dos niveles conectados, el combate y los potenciadores de Ruinas del Dosel, el catálogo compartido, la validación MCP y la política ONNX de los guardianes.
- **21‑12‑2026:** audio integrado: `t.modules.audio` activado en `conf.lua`, nuevo motor `src/engine/audio.lua` con sonidos procedurales (sin assets externos), tecla M para la música ambiental, opción `--audio=0|1` y pruebas de síntesis/reproducción segura.
- **21‑12‑2026:** plan reescrito con el estado real. Se sustituyen las tareas de compilación de LÖVE 1.14/1.15, ONNX «estático» y filtros de Box2D por las decisiones y soluciones realmente adoptadas; se añaden estado por tarea, hitos reales y próximos pasos priorizados.
