# Catálogo de sistemas reutilizables para plataformas 2D

Revisión del 22 de diciembre de 2026. El catálogo reúne interacciones de plataformas clásicos, de precisión, de puzles, de acción y de exploración. La prioridad sigue las dependencias del primer juego de EVOL Engine.

## 1. Referencias y criterios de diseño

| Referencia | Qué aporta al motor |
| --- | --- |
| *Super Mario World* | Bloques golpeables, recompensas e interruptores ilustran una misma estructura de entrada, condición y consecuencia. Podemos reutilizar esas reglas para objetos y niveles originales. [Manual de Nintendo](https://www.nintendo.co.jp/clvs/manuals/common/pdf/CLV-P-SAAAE.pdf#page=22) |
| *Celeste* | Documenta tolerancia al borde, pulsación anticipada, gravedad en el ápice, corrección de esquinas, salto de pared y herencia de impulso de plataformas. Cada asistencia puede ser un parámetro o una habilidad optativa del controlador. [Celeste & Forgiveness](https://www.maddymakesgames.com/articles/celeste_and_forgiveness/index.html) |
| Unity 2D Game Kit | Muestra plataformas con rutas, placas vinculadas a puertas por eventos, objetos destruibles, enemigos y transiciones. Es una referencia para separar definición, instancia y vínculo de nivel. [Guía oficial del 2D Game Kit](https://learn.unity.com/tutorial/2d-game-kit-walkthrough-1?language=es) |
| Unity y Godot | El efector de Unity define plataformas de una dirección y filtros. Godot diferencia suelo, pared y techo y expone las velocidades de las superficies móviles. EVOL Engine puede aplicar esas distinciones a su API de Box2D y a las sondas del controlador. [Platform Effector 2D](https://docs.unity.com/en-us/engine/6000.3/manual/unity2d/2d-physics/effectors-2d/platform-effector-2d-reference) · [CharacterBody2D](https://docs.godotengine.org/en/stable/tutorials/physics/physics_introduction.html) |
| Tiled | Capas de baldosas, objetos con propiedades, formas de colisión, plantillas y reglas de unión por bordes y esquinas. Permite distinguir terreno, arte y lógica al diseñar un importador. [Capas](https://docs.mapeditor.org/en/latest/manual/layers/) · [Plantillas](https://docs.mapeditor.org/en/latest/manual/using-templates/) · [Terrenos](https://docs.mapeditor.org/en/latest/manual/terrain/) |
| *Hollow Knight* | Sus creadores explican un recorrido estructurado alrededor de zonas, habilidades y rutas que se vuelven accesibles después. Para EVOL Engine sugiere separar la condición de un acceso de la transición y del guardado. [Entrevista sobre el mapa](https://www.pcgamer.com/how-to-design-a-great-metroidvania-map/) |
| Xbox Accessibility Guidelines | Los controles reasignables, las alternativas a mantener botones y la dificultad ajustable afectan al diseño de acciones y tiempos desde el principio. [Entrada](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/107) · [Dificultad](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/108) |

## 2. Auditoría de lo que ya existe

| Sistema | Estado | Evidencia y límite |
| --- | --- | --- |
| Controlador de personaje | **Reutilizable** | Aceleración, freno, salto variable, tolerancia al borde, pulsación anticipada, detección de suelo, impulso externo y evento de aterrizaje. El juego entrega el eje y las acciones. [Controlador](../src/engine/platformer_controller.lua) |
| Física y consultas | **Reutilizable** | Box2D con paso fijo, cuerpos, formas, filtros, sensores, raycast, consulta por caja, articulaciones y muelles. Los eventos expuestos son de inicio y fin, con los datos de las dos formas y un indicador de sensor. El API todavía debe exponer contactos con información suficiente para resolver golpes direccionales y superficies unidireccionales. [Física](../src/engine/physics.lua) |
| Plataforma móvil | **Reutilizable** | Componente cinemático de ida y vuelta entre dos puntos, con velocidad planificada y transporte del jugador. Faltan rutas con varias paradas, espera, activación y opciones de impulso de salida. [Plataforma móvil](../src/engine/moving_platform.lua) |
| Trampolín y caja | **En la demo** | La caja tiene velocidad y freno ajustados. El sensor del trampolín llama al impulso reutilizable del controlador. Las reglas de activación, recuperación y efectos se ejecutan en Estación de salto. [Escena del plataformas](../src/demo/platformer.lua) |
| Placa y compuerta | **Reutilizable en CSV** | La caja abre la compuerta mientras ocupa la placa y el cierre espera a que el paso quede libre. El cargador admite varias placas y compuertas enlazadas por ID mediante `target`, como en el caso de dos pares de `tests/fixtures/two_gates.csv`. [Cargador de objetos](../src/demo/platformer_objects.lua) · [Nivel de ejemplo](../src/demo/levels/jump_station_objects.csv) |
| Meta y reaparición | **En las demos** | La meta de Estación de salto permite pasar a Ruinas del Dosel. El segundo nivel tiene puntos de control que recuperan corazones y conservan los sellos durante la partida. Falta un gestor de sesiones con guardado persistente. [Ruinas del Dosel](../src/demo/canopy_ruins.lua) |
| Combate y guardianes | **En Ruinas del Dosel** | Contacto lateral, ataque frontal, pisotón e invulnerabilidad temporal. Los guardianes patrullan, investigan la última posición vista, avisan, atacan y se recuperan. F2 alterna ONNX y Lua. [Guardianes](../src/demo/canopy_guards.lua) |
| Cajas y potenciadores | **Plantillas CSV** | Las cajas bloquean el paso hasta que el jugador las rompe. Pueden soltar un escudo de un golpe o un doble salto de duración limitada. [Catálogo](../assets/platformer/mechanics.tsv) |
| Sprites, animación y VFX | **Reutilizable** | Detección alfa, proporciones, extremos y centro, diagnóstico de juntas, clips, estados, pivotes por fotograma, partículas, ondas, grafos GLSL y luces temporales. El personaje, un enemigo decorativo y varios objetos de la demo usan el animador. [Animación](Animation2D.md) · [VFX](VFX.md) |
| Edición asistida | **Parcial** | MCP consulta las plantillas, valida, carga y guarda mapas CSV, ejecuta pruebas, captura PNG, mueve y vincula placas y compuertas con guardado validado y edita objetos de Ruinas del Dosel por ID. Falta un formato común de escena y la edición visual de todos los objetos. [MCP](MCP.md) |

El catálogo ejecutable cubre un subconjunto del arte de ejemplo. Las trampas configurables, las monedas como economía y el guardado entre sesiones siguen pendientes.

## 3. Inventario de interacciones

**P0** consolida el formato compartido y el ciclo de partida. **P1** amplía la base de un juego lateral. **P2** reúne variantes que se activan según el género.

### Movimiento y superficies

| Prioridad | Interacciones | Sistema reutilizable y comprobación |
| --- | --- | --- |
| P0 | Caminar, correr, acelerar, frenar, control en aire, salto alto o corto, tolerancia de borde y pulsación anticipada | Preset de movimiento sobre el controlador actual. Verificar distancias y altura de salto con los mismos pasos de simulación. |
| P1 | Suelos, paredes, techos, pendientes y uniones entre baldosas | Clasificar contactos por normal y política de suelo. Probar pendientes a ambos lados, transición a suelo plano, esquinas y techo bajo. |
| P1 | Plataformas unidireccionales y bajar a través de ellas | Política de contacto y sonda que comparten filtros. Subir desde debajo, aterrizar desde arriba y atravesar una plataforma por orden del jugador. Probar varias alturas y velocidades. |
| P1 | Ascensores y plataformas móviles con ida y vuelta, circuito, espera e interruptor | Extender el componente de movimiento por puntos. Sujetar al pasajero al invertir dirección y decidir si hereda velocidad al saltar. |
| P1 | Trampolines, muelles, rebote por impacto, impulso direccional y cañones de lanzamiento | Componente de impulso con dirección, potencia, activadores y tiempo de recarga. Verificar una activación por entrada y el resultado al reingresar. |
| P1 | Cintas transportadoras, hielo, barro y pegajosidad | Material de superficie con aceleración, freno y velocidad adicional. Probar el cambio de superficie sobre un borde y durante el salto. |
| P1 | Plataformas que caen, temporizadas, que se rompen y reaparecen | Máquina de estados para espera, aviso, caída, ausencia y retorno. Probar salida antes del disparo y reinicio durante cada estado. |
| P2 | Elevación y descenso de escaleras, lianas, cuerdas, balanceo y gancho | Habilidades asociadas a volúmenes o articulaciones. Verificar qué ocurre al entrar, soltar, saltar y perder el anclaje. |
| P2 | Salto doble, deslizamiento y salto de pared, agarre de borde, trepar con resistencia | Habilidades configurables sobre el controlador. Probar exclusión mutua, consumo y restauración en suelo o checkpoint. |
| P2 | Dash, embestida, caída rápida, planeo y corrección de esquinas | Modificadores temporales del movimiento con reglas explícitas de prioridad. Probar colisiones a máxima velocidad y transiciones entre habilidades. |
| P2 | Nado, corrientes, viento, gravedad local y cambios de tamaño | Volúmenes de movimiento. Definir qué política domina cuando se solapan y cuándo es seguro ampliar el collider. |

### Objetos, señales y puzles

| Prioridad | Interacciones | Sistema reutilizable y comprobación |
| --- | --- | --- |
| P0 | Sensores de entrada, salida, permanencia y ejecución única | Volumen configurable con filtros, conjunto de ocupantes y evento tipado. Verificar entradas simultáneas, contacto con múltiples colliders y destrucción del ocupante. |
| P0 | Caja empujable, placa de presión y compuerta | Componentes que conservan las reglas actuales. Dos placas y dos compuertas con IDs distintos deben funcionar de forma independiente. Una puerta que se cierra espera a que quede libre su paso. |
| P1 | Palanca, botón por interacción, botón temporizado, receptor tras un golpe y pestillo | Productores de la misma señal lógica. Ajustar si se mantiene, se alterna, dura un tiempo o se activa una vez. |
| P1 | Varias placas para una puerta, un interruptor para varios objetivos, retardo y secuencia | Reglas de combinación de señales, como cualquiera, todas y temporizador. Probar liberación parcial, reinicio y referencias rotas. |
| P1 | Bloque golpeable, destructible, desplazable, caída por peso y fragmentación visual | Separar condición de golpe, estado físico y efecto visual. Probar golpe desde arriba o debajo, daño repetido y bloqueo al reaparecer. |
| P1 | Llaves, cerraduras, puertas manuales, portales y teletransporte | Condición de apertura y destino de transición. Probar inventario insuficiente, destino ausente, doble activación y posición de llegada despejada. |
| P2 | Objetos transportables, lanzar cajas, contrapesos, poleas y balancines | Componer agarre, masa y articulaciones. Probar entrega, abandono y descarte cuando el objeto cae fuera del nivel. |
| P2 | Puzles por color, tiempo, orden, energía o secuencias | Combinar filtros, lógica de señales y componentes de estado. Evitar acoplar la secuencia a coordenadas o al nombre visual del sprite. |

### Peligros, progreso y acción

| Prioridad | Interacciones | Sistema reutilizable y comprobación |
| --- | --- | --- |
| P0 | Caída al vacío, checkpoint, meta, reaparición y segundo nivel | Gestor de sesión y transiciones con ID de entrada. Probar qué estado se conserva y qué se restaura al morir, reiniciar y cambiar de nivel. |
| P1 | Pinchos, zonas dañinas, lava, aplastamiento, peligros móviles y temporizados | Daño o retorno a checkpoint según tipo de zona. Aviso visual y prioridades claras cuando se activan varios peligros en el mismo paso. |
| P1 | Monedas, gemas, llaves, salud, recargas y recogibles únicos | Recogible con efecto y alcance de persistencia explícitos, como vida actual, nivel o partida. Dos contactos simultáneos deben otorgar una sola recompensa. |
| P1 | Enemigo de patrulla, detectar borde, cambio de dirección, pisotón y daño lateral | Preset de comportamiento con estados. Distinguir el lado real del contacto y la velocidad relativa para separar pisar, rozar y chocar. |
| P1 | Vida, daño, retroceso, invulnerabilidad breve y reintento | Separar zona de ataque, zona vulnerable y reglas de vida. Probar daño repetido y caída en peligro durante invulnerabilidad. |
| P2 | Proyectiles, ataques cuerpo a cuerpo, rebotes, escudos, inmunidades y reflejos | Componentes de impacto con filtros, duración y respuesta. Probar colisiones rápidas y limpieza de entidades fuera del área activa. |
| P2 | Persecución, enemigos voladores, torretas, oleadas y jefes por fases | Estados con señales comunes de alerta, ataque y salida. Las políticas por reglas y ONNX pueden emitir las mismas acciones comprobables. |
| P2 | Potenciadores temporales, habilidades permanentes, secretos y rutas con retorno | Progreso persistente separado de la física del acceso. Probar regresar a una sala y conservar únicamente el estado previsto. |
| P2 | Clasificación por tiempo, objetivos opcionales, puntuación, repetición y fantasmas | Cronómetro de simulación y registro de entradas o resultados. Probar reinicios, pausas, marcas parciales y formatos versionados. |

### Herramientas, presentación y accesibilidad

| Prioridad | Interacciones del sistema | Criterio de aceptación |
| --- | --- | --- |
| P0 | Plantillas, varias instancias por tipo, IDs, capas de objetos y validación de vínculos | Dos niveles originales comparten definiciones. Cambiar una instancia conserva las otras. Un ID duplicado o ausente se rechaza antes de guardar. |
| P0 | Inspeccionar, colocar, mover, enlazar y probar desde CLI o MCP | La edición y la validación usan las mismas reglas del cargador que el juego. Un cambio inválido deja intacto el archivo. |
| P1 | Terreno por capas, colisión separada, autotiling, plataformas decoradas y rampas | El mapa distingue arte y física. Un cambio de tile visual conserva el collider salvo que se edite explícitamente. Las franjas siguen disponibles para plataformas rectangulares. |
| P1 | Acciones de entrada, teclado y mando, reasignación y persistencia de ajustes | Teclado y mando producen las mismas acciones. Desconectar un mando o cambiar de menú libera las acciones mantenidas. |
| P1 | Cámara de seguimiento, zona muerta, anticipo, límites, anclajes y salas | Una cámara estable durante saltos y respawn. Una transición respeta el encuadre y los límites sin mostrar áreas involuntarias. |
| P1 | Estados de animación, orientación, capas, polvo, destellos, audio y vibración | Los efectos reaccionan a eventos de juego. Cambiar una animación o desactivar un efecto conserva el resultado del salto, la placa y el daño. |
| P1 | Pausa, resultados y opciones de accesibilidad | Pausar controla los subsistemas apropiados. Ajustar tolerancias, mantener o alternar acciones, reducir destellos y cambiar dificultad sin perder progreso. |
| P2 | Paralaje, cámara de zonas especiales, cinemáticas, pantallas partidas, coop y competición | Activar cada extensión solo en las escenas que la requieran. Definir qué controla a cada jugador, cada cámara y cada transición. |

## 4. Orden de implementación recomendado

1. **Componentes por datos y señales.** Extraer de Estación de salto el volumen de activación, la placa, la compuerta y el trampolín. Conservar su comportamiento y habilitar múltiples instancias con IDs. El caso de aceptación son dos placas con compuertas distintas, con activación, retirada de la caja y paso ocupado.
2. **Ciclo de partida y autoría.** Persistir progreso y puntos de control entre sesiones, importar mapas por capas y exponer creación, enlace y guardado de instancias por MCP.
3. **Movimiento y acción habituales.** Añadir plataformas unidireccionales, pendientes, materiales de superficie, peligros y rutas cinemáticas con varias paradas.
4. **Evaluación de guardianes.** Exponer los parámetros de los arquetipos por datos y automatizar la comparación de reglas y ONNX sobre un escenario con las mismas entradas y métricas.

### Reglas que evitan duplicar sistemas

- **Observación, señal y respuesta.** Un sensor observa ocupantes y emite una transición. Una puerta interpreta una señal, resuelve el cierre y devuelve su estado. Una placa, un interruptor y un temporizador pueden activar la misma puerta.
- **Identidad y ciclo de vida.** Los IDs son estables dentro del mapa. Cada componente declara si se reinicia al morir, al recargar la sala o al empezar una partida. Guardar la partida conserva los estados que correspondan.
- **Determinismo verificable.** Las pruebas de interacción avanzan el paso fijo con entradas registradas. Para comparar modelos se registra semilla, acciones, objetivo y latencia. Las pruebas comparan resultados observables y tolerancias físicas.
- **Escena de ejemplo.** Cada sistema entra al catálogo con una escena pequeña, configuración de datos, controles visibles, una prueba de éxito y una de borde. Así se demuestra la reutilización en el juego y desde MCP.

El inventario amplía la [fase de niveles e interacciones](../development_plan.md#avance-frente-a-la-hoja-de-ruta). Los elementos marcados como P0, P1 o P2 describen trabajo propuesto y criterios de aceptación. El estado implementado está en la auditoría.
