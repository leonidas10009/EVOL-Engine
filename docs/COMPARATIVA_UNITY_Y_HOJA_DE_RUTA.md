# EVOL Engine frente a Unity y hoja de ruta de desarrollo

Investigación del 21 de diciembre de 2026. Referencia externa: Unity 6.0 con URP 2D y paquetes oficiales. Referencia local: EVOL Engine sobre LÖVE 11.5 para Windows x64.

## 1. Conclusión y alcance

EVOL Engine tiene una demo cenital con iluminación diferida y un plataformas con física Box2D, sprites y objetos cargados desde archivos. La brecha principal frente a Unity está en el flujo de producción de varios niveles. Estación de salto admite varias placas y compuertas enlazadas por ID. Quedan por generalizar las plantillas y las instancias para el resto de objetos, además de la edición de mapas y la distribución.

El objetivo es crear juegos 2D con ayuda de asistentes y usar esos juegos para probar modelos locales. El primer hito propuesto es un juego de dos niveles que sirva para verificar la edición mediante MCP, la integración de un modelo en la jugabilidad y la distribución. El [plan de desarrollo](../development_plan.md#avance-frente-a-la-hoja-de-ruta) recoge el estado actualizado de cada fase.

## 2. Estado comprobado de EVOL Engine

| Área | Capacidad disponible | Evidencia |
| --- | --- | --- |
| Escenas y recursos | Mundo cenital procedural, rejilla espacial y culling. Terreno y seis objetos en CSV en Estación de salto. Catálogo con recortes y hojas de sprites. | [Escena](../src/engine/scene.lua) · [Objetos del nivel](../src/demo/levels/jump_station_objects.csv) · [Catálogo](../assets/examples/sprites/README.md) |
| Renderizado | Albedo, normales, emisión, HDR con respaldo, profundidad por pivote, luces puntuales y focos, sombras, bloom e inspector. | [Guía de iluminación](AdvancedLighting.md) |
| Cámara | Seguimiento suave, zoom anclado al cursor, límites y vibración. | [Cámara](../src/engine/camera.lua) |
| Física y efectos | El laboratorio y el plataformas usan Box2D. Hay controlador reutilizable, ascensor cinemático, placa vinculada a compuerta, VFX y composición de sprites con diagnóstico de juntas. La demo cenital conserva las colisiones propias. | [Física](Physics.md) · [Sistemas reutilizables](Reusable2D.md) · [VFX](VFX.md) |
| MCP | Consulta de nivel y catálogo, captura PNG, pruebas y desplazamiento validado de la placa. | [Guía MCP](MCP.md) |
| Diagnóstico | HUD, capturas, informes de benchmark y 79 pruebas verificadas. La escena base contiene 644 sprites y 10 luces. Con el barrido activado contiene 645 sprites y 11 luces. | [Suite](../tests/run.lua) |
| Inferencia | API Lua para ONNX Runtime. Ruinas del Dosel usa un modelo lineal para decidir si un guardián patrulla o persigue, con alternativa en Lua. Queda por automatizar la evaluación comparativa. | [Guía de ONNX](ONNX.md) |
| Distribución | Runtime Windows incluido para ejecutar desde el proyecto. El paquete portable, las pruebas en máquina limpia y el instalador están pendientes. | [Plan general](../development_plan.md) |

Los primeros benchmarks miden el renderer anterior al orden por profundidad y a las sombras de sprites, con el barrido desactivado. Cada cifra corresponde a su revisión y condiciones de ejecución. Una comparación de velocidad entre motores requiere la misma escena, resolución, efectos, cámara, calentamiento y hardware. [Informes iniciales](benchmark.md) · [Escenarios posteriores y comandos](AdvancedLighting.md#benchmark-reproducible)

## 3. Comparación de capacidades

| Área | Herramientas de referencia en Unity | Brecha en EVOL Engine y efecto en un proyecto |
| --- | --- | --- |
| Escenas y prefabs | Edición visual de escenas y plantillas con instancias configurables. [Prefabs](https://docs.unity.com/en-us/engine/6000.0/manual/working-with-gameobjects/prefabs) | Estación de salto guarda objetos con IDs y vínculos y permite editar la placa mediante MCP. Faltan plantillas, escenas múltiples y un editor general con selección y deshacer. |
| Sprites y atlas | Sprite Editor, importación de hojas de sprites y empaquetado con Sprite Atlas. [Paquetes 2D](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/2d-game-development/setup-project-2d-game) · [Sprite Atlas](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/sprite/atlas/atlas-introduction) | EVOL Engine carga PNG externos, calcula límites por alfa, ancla el sprite por los pies y conserva los metadatos del catálogo. Quedan pendientes el editor de recortes y pivotes y el empaquetado automático del atlas. |
| Diseño de niveles | Tilemaps con paletas, pinceles, relleno, colisión y distintas cuadrículas. [Tilemaps](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/tilemaps) | El plataformas carga rectángulos y dibuja franjas continuas con extremos y centro configurable. Ruinas del Dosel admite celdas de suelo y plataforma en CSV. Quedan las capas decorativas, el autotiling y la edición visual. |
| Física e interacciones | `Collider2D`, `Rigidbody2D`, consultas, articulaciones y materiales físicos. [Physics 2D](https://docs.unity.com/en-us/engine/6000.0/script-reference/modules/unityengine-physics2dmodule) | Hay cuerpos, colliders, sensores, filtros, raycast, articulaciones y muelles. El plataformas crea sus cuerpos desde datos, usa un controlador reutilizable y enlaza placa y compuerta. Falta una definición genérica de componentes y articulaciones en escenas guardadas. |
| Animación | Clips, animación fotograma a fotograma, por piezas y esqueletal. [Flujo 2D](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/2d-game-development/2d-game-creation-wokflow) | Clips, estados, transiciones, eventos y pivotes por fotograma reutilizables en personajes y objetos. Quedan editor de clips y estados, importación de secuencias desde atlas y animación esquelética. [Animación 2D](Animation2D.md) |
| Iluminación y efectos | Luces 2D con formas y capas afectadas, sombras y edición visual. [Luces 2D de URP](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/2d-urp/2d-index/2d-light-properties-explained) | Hay inspector con guardado, luces puntuales y focos, oclusión rectangular, bloom y VFX reutilizables. Quedan pendientes la selección de capas por luz, oclusores con formas más precisas y un flujo de configuración de luces por escena. |
| Cámara y composición | Ordenación por capas, grupos y ejes, Pixel Perfect y Cinemachine. [Flujo 2D](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/2d-game-development/2d-game-creation-wokflow) · [Cinemachine](https://docs.unity3d.com/Packages/com.unity.cinemachine@3.1/manual/index.html) | EVOL Engine ordena por plano y pivote de contacto con el suelo. Faltan las capas físicas para atravesar pasos a distintas alturas, las transiciones entre cámaras y el modo pixel perfect dedicado. |
| Entrada, interfaz y audio | Acciones de entrada, sistemas de UI y flujo de audio de juego. [Input System](https://docs.unity3d.com/Packages/com.unity.inputsystem@1.11/manual/Actions.html) · [Flujo 2D](https://docs.unity.com/en-us/engine/6000.0/manual/unity2d/2d-game-development/2d-game-creation-wokflow) | Hacen falta acciones reutilizables, pausa, opciones y audio con volúmenes separados. Las acciones permiten conectar teclado y mando al mismo código de jugabilidad. |
| Diagnóstico y entrega | Profiler, Frame Debugger y perfiles de compilación. [Profiler](https://docs.unity.com/en-us/engine/6000.0/manual/analysis/profiler/window) · [Frame Debugger](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/FrameDebugger.html) · [Build Profiles](https://docs.unity.com/en-us/engine/6000.0/manual/building-and-publishing/build-settings/build-profiles) | La CLI, el HUD y el benchmark de estrés dan tiempos en CPU por etapa, memoria estimada y carga de sombras. Quedan pendientes la temporización GPU y un paquete reproducible verificado fuera de la carpeta de desarrollo. |

## 4. Arquitectura para asistentes y modelos locales

| Componente | Responsabilidad | Primera implementación propuesta |
| --- | --- | --- |
| Motor y herramientas de proyecto | Cargar, validar, editar y ejecutar escenas con las mismas reglas desde Lua, la CLI y MCP. | Operaciones de proyecto con entradas y resultados estructurados. Reutilizar los modos actuales de pruebas, captura y benchmark. |
| Servidor MCP de desarrollo | Permitir que un asistente descubra el proyecto, use las herramientas y compruebe el resultado. | Proceso local separado del juego, conectado al cliente por `stdio`. Exponer recursos de lectura y herramientas con esquemas de entrada y salida. Mantener el acceso a la carpeta del proyecto y a operaciones concretas del motor. |
| Inferencia de jugabilidad | Convertir observaciones del juego en decisiones para una mecánica mediante un modelo local. | Usar el adaptador ONNX existente y empezar por un NPC con un conjunto pequeño de acciones válidas. Documentar entradas, salidas y comportamiento de respaldo. |
| Evaluación de modelos | Comparar proveedores o versiones en el mismo problema y medir su impacto sobre el juego. | Ejecutar casos con escenario, semilla y secuencia de entradas registrados. Guardar informe JSON con identificación del modelo, latencia y resultado del escenario. |

El asistente de desarrollo puede ser local o externo, según el cliente que se conecte al servidor MCP. Los modelos bajo evaluación se ejecutan localmente y se prueban mediante la misma API de escenarios. El juego distribuido utiliza su runtime de inferencia. El servidor MCP se ejecuta durante la creación y las pruebas. [Especificación de herramientas MCP](https://modelcontextprotocol.io/specification/2026-07-28/server/tools) · [SDK y transporte local](https://ts.sdk.modelcontextprotocol.io/v2/) · [API ONNX de EVOL Engine](ONNX.md)

### Contrato inicial de MCP

| Capacidad | Operaciones propuestas | Resultado verificable |
| --- | --- | --- |
| Descubrir el proyecto | Consultar escenas, recursos, modelos, esquemas y documentación de uso. | IDs estables, capacidades disponibles y referencias a los archivos relevantes. |
| Editar escenas | Crear desde una plantilla, añadir o mover una entidad, ajustar una luz y validar cambios. | Resumen de cambios y errores localizables. Los cambios válidos se guardan juntos y pueden revertirse usando la versión anterior de la escena. |
| Ejecutar y observar | Lanzar un escenario, ejecutar la suite y capturar la vista final o un buffer. | Código de salida, diagnóstico, ruta de la captura y, cuando proceda, estado estructurado de las entidades relevantes. |
| Probar modelos | Listar modelos registrados, consultar metadatos y ejecutar un escenario de evaluación. | Informe por ejecución con configuración, métricas y referencia a la ejecución de control. |

El servidor usa el SDK de Python y ya se comprobó con un cliente MCP por `stdio`. Expone `inspect_platformer`, `list_example_assets`, `run_game_tests`, `capture_platformer` y `move_pressure_plate`. La creación desde plantillas y la evaluación de modelos siguen siendo propuestas del contrato. [Herramientas disponibles](MCP.md#herramientas-y-recursos)

### Protocolo de evaluación de modelos

1. Preparar un escenario local de NPC con observaciones explícitas, un objetivo y un conjunto de acciones válidas. Implementar una política de reglas como referencia.
2. Ejecutar el mismo escenario con la política de reglas y con cada modelo ONNX. Registrar el identificador de modelo, semilla, configuración, entradas y eventos relevantes, y distinguir resultados del juego de métricas de tiempo.
3. Medir finalización del objetivo, pasos hasta completarlo, acciones inválidas, fallos y latencia de inferencia, con mediana y p95. Registrar también el tiempo del fotograma, el hardware y si la medición incluye carga y calentamiento.
4. Probar una salida inválida o un fallo de inferencia y verificar el comportamiento de respaldo. Evaluar ejecución asíncrona si los resultados indican que la inferencia perjudica los tiempos de fotograma.
5. Si los modelos que queremos probar incluyen LLM locales o modelos de imagen, incorporar un adaptador apropiado para su runtime y un escenario propio. El primer hito valida el flujo completo con ONNX y deja explícito qué adaptadores adicionales están pendientes.

## 5. Plan de desarrollo propuesto

Las fases se ordenan por dependencias. Se puede preparar el empaquetado en paralelo desde el inicio. La entrega jugable se valida cuando existen dos niveles y sus recursos. Las fechas y estimaciones quedan sujetas a la capacidad del equipo y a la elección de herramientas.

### Fase 0. MCP mínimo y primera evaluación local

**Estado.** El servidor MCP por `stdio` expone inspección, capturas, pruebas, plantillas y validación de CSV. El jugador puede alternar entre ONNX y Lua y consultar la latencia media de inferencia. Quedan los informes de evaluación reproducibles. [MCP](MCP.md) · [ONNX](ONNX.md)

- **MCP de lectura y ejecución.** Exponer capacidades del proyecto, pruebas y capturas mediante un cliente MCP local. Devolver resultados estructurados sobre la CLI ya disponible.
- **Evaluación reproducible.** Crear un escenario pequeño con la política de reglas y un modelo ONNX. Usar el modelo de suma existente para verificar el adaptador. El caso de NPC requerirá un modelo que produzca acciones de juego.
- **Aceptación.** Un asistente descubre las herramientas, ejecuta las pruebas y obtiene una captura. La evaluación del NPC produce dos informes comparables con la misma configuración y deja registrada la latencia.

### Fase 1. Escenas guardables y recursos externos

**Prioridad de producción.** Estación de salto carga seis objetos interactivos desde CSV y permite mover la placa por MCP. Ruinas del Dosel carga su propio CSV con plantillas reutilizables y admite mapas alternativos. El siguiente paso es unificar ambos formatos e incorporar edición y guardado de vínculos entre instancias. [Edición de la placa](MCP.md#editar-la-placa) · [Plantillas](MCP.md#construir-niveles-con-plantillas)

- **Escenas.** Definir un formato versionado con ID de objeto, transformaciones, referencias a recursos, datos de colisión, luces y punto de aparición. Implementar carga, guardado y validación de referencias.
- **Recursos.** Cargar PNG y hojas de sprites con rectángulos y pivotes. Permitir asociar normales y emisión mediante el sistema de materiales existente.
- **Plantillas.** Crear definiciones reutilizables para elementos estáticos y luces, con valores que puedan ajustarse en cada instancia.
- **Edición asistida.** Exponer por MCP la validación de escenas y las primeras operaciones de edición sobre entidades, materiales y luces. Probar cambios válidos e inválidos y devolver la revisión guardada.
- **Aceptación.** Abrir un segundo nivel definido por datos. Guardarlo y volver a cargarlo preserva entidades, posiciones, materiales y luces. Una referencia rota devuelve un error que identifica el archivo y el recurso. La demo y sus modos CLI siguen pasando la suite.

### Fase 2. Niveles e interacciones

- **Mapas.** Implementar la carga de tilemaps rectangulares con capas visuales y de colisión. Elegir un importador externo o un editor mínimo según el coste de integración y la frecuencia de edición.
- **Edición.** Ofrecer un flujo para colocar, mover y guardar elementos con vista previa. Si se hace un editor propio, cubrir selección, ajuste a rejilla y deshacer antes de ampliar herramientas.
- **Física.** Integrar con los datos del nivel el módulo Box2D que ya usa el laboratorio. Verificar paredes, sensores, filtros y eventos con la misma habitación de prueba.
- **Aceptación.** Diseñar dos habitaciones conectadas. Una pared bloquea al jugador, una zona dispara un evento al entrar y una puerta cambia de nivel. Los datos se editan fuera de los módulos del motor. El orden de dibujo se comprueba al caminar delante y detrás de un objeto alto.

### Fase 3. Juego vertical y distribución

- **Animación y controles.** Implementar clips por fotogramas, bucles y estados de reposo y movimiento. Configurar acciones de mover, interactuar y pausar para teclado y mando.
- **Interfaz y sonido.** Añadir pausa, navegación de menú, efectos y música, con persistencia de ajustes de volumen y controles.
- **Paquete Windows.** Automatizar el ZIP portable con LÖVE, juego, licencias y las DLL necesarias si se incluye ONNX. Preparar una variante de verificación con la suite y sus recursos de prueba.
- **IA en la jugabilidad.** Automatizar la comparación de los guardianes de Ruinas del Dosel con ONNX y Lua. Conservar los informes de evaluación fuera de los archivos del juego.
- **Aceptación.** En una máquina limpia, extraer el ZIP, abrir el juego, recorrer ambos niveles, usar la pausa y guardar ajustes. La variante de verificación ejecuta la suite, genera una captura y prueba ONNX si está incluido. Registrar la versión del paquete y el resultado.

### Fase 4. Iluminación, efectos y diagnóstico

**Estado.** La [implementación y medición local](AdvancedLighting.md) incluyen inspector con guardado, luces puntuales y focos, oclusión rectangular, bloom, partículas y benchmark de estrés con tiempos por etapa en CPU.

- **Edición de luces.** Ajustar color, radio e intensidad en vivo y guardar valores en la escena. Reutilizar las vistas actuales para validar el resultado.
- **Sombras.** Probar un oclusor sencillo y medir el coste al aumentar la cantidad de luces y geometría visible. Priorizar efectos de partículas, bloom o luces adicionales según el nivel que los necesite.
- **Diagnóstico.** Registrar tiempos por subsistema y, si el backend ofrece mediciones adecuadas, por pasada de GPU. Mantener el benchmark base y añadir un escenario de estrés con parámetros documentados.
- **Aceptación.** Editar una luz, guardar y reproducir los mismos parámetros al reabrir el nivel. Una pared bloquea la luz en la escena de prueba. Documentar resolución, hardware, configuración y percentiles para que las comparaciones posteriores sean reproducibles.

## 6. Decisiones y dependencias

| Decisión | Momento | Criterio |
| --- | --- | --- |
| Importación externa o editor propio | Fase 2 | Elegir el flujo que deje diseñar y corregir un mapa completo con el menor mantenimiento. Conservar el formato de datos del motor como contrato. |
| Colisión propia o integración con `love.physics` | Fase 2 | Probar el mismo nivel con paredes, sensores y transiciones. Comparar estabilidad, coste y complejidad de integración. |
| Objetivo de rendimiento | Antes de ampliar efectos | Elegir hardware y resolución de referencia. Para un objetivo de 60 FPS, usar 16,67 ms como presupuesto de fotograma y revisar percentiles y picos además de la media. |
| Transporte y cliente MCP | Fase 0 | Probar `stdio` con un cliente real y verificar descubrimiento, resultados estructurados y errores. |
| Modelos y adaptadores | Fase 0 y fases posteriores | Empezar con una política ONNX para el NPC. Añadir adaptadores cuando haya una familia de modelos y un escenario de evaluación definidos. |
| Android, animación esqueletal y herramientas avanzadas | Después de validar el juego vertical | Adelantar una capacidad si el género, la plataforma objetivo o el flujo de arte la vuelve necesaria. |

## 7. Validación del avance

1. Ejecutar `scripts/probar.ps1 --verbose` y añadir cobertura para carga de escenas, referencias inválidas, sensores y transiciones a medida que se incorporen.
2. Conservar las capturas y mediciones históricas. Registrar nuevas ejecuciones con los mismos ajustes al tocar el pipeline y usar escenarios identificados para las cargas nuevas.
3. En cada entrega, anotar qué se pudo crear desde datos, qué todavía exige modificar módulos del motor y qué se verificó en el paquete final.

El primer resultado completo será un juego de dos niveles con arte externo y un NPC que pueda usar un modelo local o una política de reglas. Un asistente podrá modificar una escena mediante MCP, ejecutar el escenario, revisar una captura y comparar los informes de ambos comportamientos. El paquete de Windows cerrará la prueba de distribución.
