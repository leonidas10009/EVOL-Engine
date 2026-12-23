# MCP local de EVOL Engine

El servidor de desarrollo usa el SDK de MCP para Python y se conecta por `stdio`. Expone plantillas de plataformas, validación de mapas CSV, inventario de sprites, pruebas y capturas. También permite editar posiciones y vínculos de placas por ID con validación y revisar la bandera y la puerta de meta mediante tiras de fotogramas. [Documentación del SDK](https://py.sdk.modelcontextprotocol.io/v1/)

## Preparación

Desde PowerShell, en la raíz del proyecto:

```powershell
python -m venv .venv-mcp
.\.venv-mcp\Scripts\python.exe -m pip install -r tools\lumen_mcp\requirements.txt
.\.venv-mcp\Scripts\python.exe tools\lumen_mcp\smoke_test.py
```

La comprobación inicia el servidor, consulta las plantillas, prueba la carga de un mapa válido y el rechazo de otro inválido, ejecuta las pruebas de ambos niveles y comprueba la captura PNG y la edición aislada de la placa.

## Conectar un cliente

Configura un servidor local con transporte `stdio` y el alias `evol-engine`. Si ya tienes una entrada `lumen2d`, puedes cambiarle el alias en tu cliente MCP. Usa el Python del entorno virtual del proyecto como ejecutable y la ruta de `server.py` como argumento. En clientes con configuración JSON, la entrada tiene este aspecto:

```json
{
  "mcpServers": {
    "evol-engine": {
      "command": "E:/ProyectoProgramacion/Proyectos/motor juego 2d/.venv-mcp/Scripts/python.exe",
      "args": ["E:/ProyectoProgramacion/Proyectos/motor juego 2d/tools/lumen_mcp/server.py"]
    }
  }
}
```

El cliente inicia el proceso cuando necesita conectarse. Usa rutas absolutas si el proyecto se mueve a otra carpeta. La instalación de paquetes se realiza una vez. Las llamadas a las herramientas se ejecutan localmente y usan el LÖVE incluido.

## Herramientas y recursos

| Herramienta | Resultado |
| --- | --- |
| `inspect_platformer` | Terreno, posiciones, dimensiones e identificadores de los objetos de Estación de salto. Los datos se leen de los CSV del nivel. |
| `list_example_assets` | Categorías y archivos leídos de los manifiestos de sprites. |
| `run_game_tests` | Pruebas de Estación de salto (`"platformer"`), Ruinas del Dosel (`"canopy"`), Demo Ruinas RPG (`"ruins"`), auditoría (`"engine"`) o suite completa (`"all"`). |
| `list_platformer_presets` | Plantillas que consume el motor, dimensiones por defecto, punto de anclaje, recompensa y ejemplos del nivel de referencia. |
| `validate_platformer_map` | Recibe `level_csv`, abre el candidato en LÖVE y verifica que se pueda dibujar. Devuelve los errores de carga sobre una copia temporal. |
| `capture_platformer` | PNG incrustado de la escena al inicio, a 960×540. El archivo temporal se elimina tras leerlo. |
| `move_pressure_plate` | Valida una nueva coordenada horizontal `x` en píxeles. Con `apply: true`, guarda el cambio si el nivel pasa la prueba jugable. |
| `link_pressure_plate` | Valida un vínculo `plate_id` → `gate_id`. Con `apply: true`, lo guarda si el nivel pasa la prueba jugable. |
| `move_canopy_object` | Mueve un objeto por ID en un CSV de Ruinas del Dosel y devuelve el candidato, el `undo` y el resultado de la validación. No escribe el mapa. |
| `load_canopy_map` / `save_canopy_map` | Carga un mapa de usuario con su revisión o valida y guarda un CSV en `appdata/evol-engine/maps`, rechazando conflictos de revisión. |
| `configure_canopy_weather` | Sustituye viento y efectos del clima en un CSV, lo valida en LÖVE y devuelve el borrador listo para guardar. |
| `review_animation` | Tira PNG con los fotogramas de `flag` o `goal` para revisar la animación y el disparador de la meta. |
| `review_vfx` | PNG reproducible de un efecto de la biblioteca VFX (`flame_graph`, `smoke_drift`, `sparks_trail`, `magic_motes`, `shock_burst`) con `seed` y `frame`. |
| `review_scene_lighting` / `review_radiance_lighting` | Capturas de la escena cenital con y sin luz indirecta (`indirect`) y del laboratorio de radiancia con `bounce` (0–0,9). |
| `review_topdown_weather` / `review_environment` | Capturas de una combinación de efectos cenitales o de un perfil ambiental (`side` o `topdown`) con hora. |
| `audit_sprite_collider` | Audita un sprite irregular (34, 79, 83 o 91), sus sondas y tolerancias y recomienda la malla más ligera. |
| `audit_scene_layout` | Ejecuta `--audit-scene=ruins` y devuelve un JSON estructurado (`ok`, `ui_checked`, `props_checked`, `issue_count`, `issues`) verificando deformación UI, barras/slots y solapamientos de props sólidos. |
| `capture_ruins` | Captura PNG (1280×720) de la demo técnica RPG cenital (`--ruins`) con PBR, terreno de 6 capas, atmósfera volumétrica y EVOL UI Toolkit. |
| `compile_csharp_scripts` | Transpila scripts C# estilo Unity (`scripts_cs/` → `scripts_gen/`) mediante `tools/cs2lua/cs2lua.py` y devuelve el listado compilado o errores con línea y columna. |
| `list_unity_api` | Devuelve todas las firmas y módulos disponibles en la API estilo Unity de EVOL (`evol.*`, `Mathf`, `Vector2`, `MonoBehaviour`, `Coroutines`, `HotReload`, `Physics2D`, `Input`). |
| `list_engine_integrations` / `validate_engine_integration` | Descubre las **22 integraciones** del motor (`view_profiles`, `environment`, `vfx`, `weather`, `reactive_mist`, `topdown_weather`, `lighting`, `colliders`, `animation`, `scene_editor`, `pbr_lighting`, `terrain_blend`, `vfx_effek`, `ui_toolkit`, `scene_audit`, `ruins_demo`, `atmosphere`, `water`, `trigger_zone`, `evol_facade`, `unity_api`, `cs2lua`) y ejecuta sus filtros de aceptación en LÖVE. |

Los recursos `lumen://docs/physics` y `lumen://docs/roadmap` exponen documentación y contexto para el asistente.

Ejemplo de uso: «Ejecuta la prueba del plataformas y dime si la caja activa la placa y si la compuerta se cierra al retirar la caja». La prueba también verifica que la compuerta espere si el jugador ocupa el paso. La captura muestra el estado inicial, mientras que el resultado de la interacción se comprueba en la prueba.

Las herramientas de prueba y captura arrancan una instancia de LÖVE. En Windows puede aparecer una ventana brevemente. El servidor expone operaciones concretas del motor, con argumentos acotados, y concentra sus capturas en una carpeta temporal.

## Editar la placa

1. Consulta `inspect_platformer` y localiza `station_plate` y su destino `station_gate`.
2. Prueba `move_pressure_plate` con `{"x":224}`. La herramienta construye un CSV temporal, lo carga en LÖVE y ejecuta la prueba jugable. El resultado incluye `valid`, `saved` y el registro.
3. Envía `{"x":224,"apply":true}` para guardar. Una posición inválida o una prueba fallida deja intacto el archivo de trabajo. Una captura nueva o un nuevo arranque del plataformas usa la posición guardada.

La placa debe quedar sobre el tramo de suelo de la caja y dejar espacio para empujarla. El motor valida la referencia a la compuerta. La edición sustituye el archivo completo solo después de comprobar el candidato y comprobar que el original no cambió durante la prueba.

## Construir niveles con plantillas

Pide al asistente que consulte `list_platformer_presets`, construya un candidato con esas piezas y llame a `validate_platformer_map`. Las columnas son `kind,x,y,w,h,min_x,max_x`. El suelo usa esquina superior izquierda, las cajas y los personajes se colocan por los pies, y el ascensor y los sellos se colocan por el centro. Con `w,h` a cero se usan los tamaños por defecto de la plantilla. Para el ascensor, `min_x` es la coordenada Y superior y `max_x` es la velocidad.

El mapa requiere un `spawn`, terreno y un `portal`. Admite un ascensor opcional y varias cajas, guardias, sellos y puntos de control. Si no colocas sellos, el portal abre desde el inicio. La validación comprueba carga y dibujo. Los saltos y la progresión de un mapa nuevo se verifican jugando.

```csv
kind,x,y,w,h,min_x,max_x
spawn,90,466,0,0,0,0
ground,0,466,960,74,0,0
shieldbox,200,466,0,0,0,0
beetle,530,466,0,0,440,650
portal,850,466,0,0,0,0
```

Para jugar un CSV local, ejecuta `.\scripts\ejecutar.ps1 --canopy "--canopy-map=RUTA"`. El catálogo compartido está en [mechanics.tsv](../assets/platformer/mechanics.tsv).

Para definir terreno por celdas en Ruinas del Dosel, añade `grid,1,16` antes de la cabecera habitual. El último número fija el tamaño de celda en píxeles (de 8 a 128). Combina las filas de objetos con `tile,ground,columna,fila` o `tile,ledge,columna,fila`. Las coordenadas de celda empiezan en cero. Las dos capas son sólidas y una celda admite una sola pieza. El motor combina las celdas horizontales contiguas de una misma capa en un tramo.

```csv
grid,1,16
kind,x,y,w,h,min_x,max_x
spawn,24,480,0,0,0,0
portal,56,480,0,0,0,0
tile,ground,0,30
tile,ground,1,30
tile,ground,2,30
tile,ground,3,30
```

Puedes enviar el mismo CSV a `validate_platformer_map` para comprobar la carga y el dibujo antes de usarlo.

Para editar objetos por ID en Ruinas del Dosel, usa la cabecera `id,kind,x,y,w,h,min_x,max_x` y da un ID único a cada fila de objeto. Las filas `tile` conservan su formato. `move_canopy_object` recibe el CSV completo, `object_id`, `x` e `y`. Si el candidato carga y se dibuja, devuelve el CSV actualizado y las coordenadas anteriores en `undo`. Para revertir, envía el CSV actualizado con los parámetros de `undo`. La herramienta no escribe sobre el mapa original.

Guarda el candidato con `save_canopy_map`, indicando `name` y `level_csv`. El mapa se valida antes de escribirse en `appdata/evol-engine/maps`. Para editar un mapa existente, cárgalo con `load_canopy_map` y envía la revisión recibida como `expected_revision` al guardar. Si otra edición cambió el mapa entretanto, vuelve a cargarlo para resolver el conflicto. La ruta devuelta se puede usar con `--canopy-map`.

En Ruinas del Dosel, **F6** abre el editor visual y pausa la partida. La rueda desplaza el mapa horizontalmente.

- **Seleccionar (1)** permite elegir un objeto con clic, moverlo con las flechas y eliminarlo con Supr. Usa **[ / ]** para cambiar la propiedad activa y **- / =** para ajustarla. Mayús aplica pasos de 16.
- **Suelo (2)** y **Plataforma (3)** pintan una celda al hacer clic. **Borrar celda (4)** elimina celdas pintadas. Los bloques rectangulares del mapa se editan con Seleccionar.
- **Colocar (5)** añade un objeto del catálogo. **Tab** cambia la plantilla. Cada instancia recibe un ID.
- **Ctrl+Z / Ctrl+Y** deshacen y rehacen movimientos, propiedades, altas, borrados y cambios de terreno. Una edición inválida conserva el borrador anterior.
- **F5** abre una partida de prueba con el borrador en memoria. F5 o F6 vuelven al editor. **Ctrl+S** guarda una copia CSV en la carpeta `maps` del directorio de guardado de LÖVE. Usa la ruta mostrada con `--canopy-map` para volver a abrirla.

En Estación de salto, **F6** abre el editor de objetos. La herramienta **Vincular (2)** dibuja los vínculos actuales. Haz clic en una placa y después en su compuerta para cambiar el destino. En **Seleccionar (1)** puedes mover objetos, ajustar sus propiedades y duplicar placas o compuertas con **Ctrl+D**. El historial incluye los vínculos y el editor rechaza, por ejemplo, eliminar una compuerta que todavía tiene una placa asociada. **F5** prueba el borrador. Para abrir una copia guardada con **Ctrl+S**, usa `--platformer --platformer-objects=RUTA`.

El terreno por celdas de Ruinas del Dosel une tramos horizontales y apila tramos del mismo ancho y material. Así evita dibujar un borde de superficie en cada fila interior de un bloque.

La plantilla `mist` coloca niebla que se aparta al atravesarla y recupera su forma. Su ancla es el centro. `w` fija el radio en píxeles (8–96) y `min_x` la amplitud de deriva horizontal (0–80). Por ejemplo, `mist,277,446,30,30,10,0` coloca niebla cerca del primer tramo. Está disponible en el catálogo MCP y en la herramienta Colocar del editor de Ruinas del Dosel.

Durante la partida de Ruinas del Dosel, las teclas **1–7** alternan niebla ambiental, hojas, nieve, lluvia, relámpagos, noche y luciérnagas, en ese orden. Las luciérnagas se activan al entrar. La lluvia y la nieve usan las superficies del mapa. Son efectos visuales que se dibujan antes del HUD y se pueden combinar.

Para configurar una escena desde una IA, llama a `configure_canopy_weather` con `level_csv`, `wind` y un diccionario `effects`, por ejemplo `{"lluvia":155,"rayo":0.045,"noche":0.3}`. Cada llamada sustituye el perfil anterior. El motor carga y dibuja el candidato antes de devolverlo. Si pasa la validación, la IA puede guardarlo con `save_canopy_map` y volver a cargarlo con `load_canopy_map`. Los valores de viento admiten −200 a 200. Hojas, niebla, nieve, lluvia y luciérnagas reciben cantidades enteras; noche recibe oscuridad de 0 a 1 y rayos intensidad de destello de 0 a 0,1. El valor cero desactiva un efecto al cargar.

Otros niveles pueden instanciar `src.engine.weather` con superficies, luces y un perfil. Cada efecto también se puede usar por separado desde `src.engine.ambient_effects`.

## Revisión visual de animaciones

Llama a `review_animation` con `{"animation":"flag"}` o `{"animation":"goal"}`. Recibirás una tira PNG con los fotogramas de izquierda a derecha, anclados en el mismo punto. La prueba comprueba que cada transición cambie los píxeles y que el sensor de meta active la apertura.

Para ajustar la bandera, edita la secuencia, el pivote o el tiempo en `src/demo/canopy_art.lua`. Para ajustar la puerta, edita los fotogramas y tiempos del portal en `src/demo/platformer_animations.lua`. Vuelve a solicitar la tira para comparar los cambios.
## Auditoría automática de colliders

`audit_sprite_collider` permite evaluar un recurso sin abrir el visor. Acepta `sprite` 34 (pendiente), 79 (pinchos), 83 (zarza) o 91 (enemigo espinoso), `minimum_area` (0,93 por defecto) y `max_pieces` (32 por defecto). Prueba 17 tolerancias entre 0 y 4 píxeles. La respuesta incluye el estado, el mejor candidato y los resultados de las sondas de Box2D por tolerancia.

`accepted` indica que la propuesta cumple las sondas, el área mínima y el presupuesto. `needs_review` indica que debe revisarse la silueta, las sondas o el presupuesto antes de aplicar un ajuste. La auditoría devuelve la recomendación y conserva los archivos de los sprites.

## Efectos para vista cenital

`review_topdown_weather` renderiza una combinación de `niebla`, `sombras`, `lluvia`, `nieve`, `arena`, `hojas` y `noche` y devuelve el PNG. En la demo cenital se pueden alternar con **1–7** en ese orden. Para arrancar con una combinación usa `--topdown-weather=lluvia,niebla`. La niebla y la noche ajustan la visibilidad alrededor del jugador.

El módulo `src.engine.topdown_weather` permite instanciar los efectos por separado en otras escenas cenitales. Recibe el tamaño del visor, el desplazamiento de cámara en píxeles y la posición del foco de visión. Los efectos laterales de Ruinas del Dosel conservan su propio flujo de configuración.

## Integraciones reutilizables y controles de aceptación

Usa `list_engine_integrations` para descubrir los módulos, tipos de vista, parámetros y herramientas disponibles. Después de un cambio, ejecuta `validate_engine_integration` indicando el módulo. Cada comprobación devuelve el filtro ejecutado, cuántas pruebas pasaron o fallaron, el código de salida y el registro. Si el filtro no ejecuta ninguna prueba, la validación falla.

Usa la herramienta de revisión anunciada por el catálogo antes de guardar. Para VFX, `review_vfx` devuelve un PNG reproducible a partir de `preset`, `seed` y `frame`. Puedes comparar estados cambiando el fotograma o repetir exactamente la misma simulación manteniendo los tres valores. La prueba automática verifica píxeles visibles, presupuestos y grafos inválidos. La integración `vfx` incluye las luces temporales: una luz VFX ilumina el canvas diferido del renderer, se atenúa, expira y no se cuenta como visible si queda fuera de cámara. La integración `lighting` añade el destello `brazier_flare` de `--lighting` (`Espacio` con el inspector abierto), el presupuesto de calidad del perfil activo y las pruebas de sombras, bloom, profundidad y persistencia. La imagen sirve para comprobar el aspecto en una revisión posterior.

Al incorporar un módulo, añade sus comprobaciones a `tests/run.lua` y registra los filtros y las herramientas compatibles en `tools/lumen_mcp/integration_catalog.py`. Usa casos válidos, errores esperados y una prueba sobre el resultado visible cuando corresponda.

La integración `view_profiles` valida el catálogo de vistas 2D con el filtro `View profiles:` (11 pruebas): alias, proyecciones e inversas, profundidad, reglas de movimiento del artículo, tipos de juego, características, reutilización de sprites, informes, CLI, laboratorio visual y puente con `topdown.lua`. No necesita herramienta de revisión MCP: el laboratorio se abre con `--profile=PERFIL` y se captura con `--profile=PERFIL --screenshot=RUTA --frames=N [--hud=0]`; el catálogo se consulta con `--profiles=md` o `--profiles=json`. La guía está en [ViewProfiles.md](ViewProfiles.md).

## Director ambiental compartido

Usa `review_environment` con `view` (`side` o `topdown`), `preset` y `hour` para renderizar un ambiente estabilizado. `validate_engine_integration` admite `environment` para comprobar transiciones, cambios de perfil durante un fundido, viento, hora y ambos adaptadores.

Actívalo con `--environment=tormenta --environment-hour=20`. Añade `--canopy` para Ruinas del Dosel. Con el director activo, **1–6** cambian entre despejado, lluvia, tormenta, nieve, niebla y otoño. La transición dura dos segundos. Ambas vistas comparten los pesos de clima y las ráfagas; los relámpagos se dibujan en la vista lateral.

