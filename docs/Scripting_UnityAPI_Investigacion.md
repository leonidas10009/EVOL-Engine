# Investigación y Especificación: Sistema de Scripting C# → Lua (Estilo Unity) para EVOL Engine

> **Estado:** Documento de investigación y diseño arquitectónico  
> **Motor destino:** EVOL Engine (LÖVE 11.5 + LuaJIT 2.1 + OpenGL 3.3)  
> **Referencia de API:** Unity 6 Scripting API (`UnityEngine` 2D / Core)

---

## 1. Objetivo y Visión Arquitectónica

El objetivo es permitir que los desarrolladores (y agentes autónomos vía MCP) escriban la lógica de gameplay de EVOL Engine en **C# tipado y familiar al estilo Unity** —con autocompletado completo (IntelliSense) en VS Code, Rider o Visual Studio— pero ejecutándose sobre el runtime ligero, rápido y con hot-reload de **LuaJIT en LÖVE 11.5**, sin exigir al jugador final instalar .NET ni penalizar el tamaño del ejecutable.

### Arquitectura de 2 Capas (Recomendada)

```mermaid
flowchart LR
    subgraph Dev["Entorno de Desarrollo (IDE / MCP)"]
        CS["Scripts .cs\n(PlayerController.cs)"]
        Stubs["EvolEngine.Stubs.dll\n(API C# para IntelliSense)"]
        CS -.->|"Autocompletado y tipado"| Stubs
    end

    subgraph Build["Capa 2: Compilación AOT (Build / Watcher)"]
        Trans["Transpilador C# → Lua\n(Roslyn / CSharp.lua)"]
    end

    subgraph Runtime["Capa 1: Runtime EVOL Engine (LÖVE 11.5 + LuaJIT)"]
        GenLua["scripts_gen/*.lua\n(Lua limpio y legible)"]
        UAPI["src/engine/unity_api/\n(Mathf, Vector2, Time, MonoBehaviour, Coroutines)"]
        Core["Núcleo EVOL\n(Scene, Box2D, TriggerZone, Renderer, Audio, Atmosphere)"]
        GenLua --> UAPI --> Core
    end

    CS --> Trans --> GenLua
```

**Por qué separar en 2 capas es clave:**
1. **Capa 1 (`src/engine/unity_api/`)** aporta valor inmediato incluso programando directamente en Lua: estandariza matemáticas (`Mathf`), vectores (`Vector2`), ciclo de vida (`MonoBehaviour`), corrutinas (`WaitForSeconds`) y consultas de escena.
2. **Capa 2 (Transpilador C# → Lua)** traduce código `.cs` a `.lua` que invoca directamente la Capa 1. Así el código Lua generado es limpio, depurable y aprovechable por el compilador JIT de LuaJIT.

---

## 2. Comparativa de Tecnologías: C# ↔ Lua

Se evaluaron las cuatro alternativas reales de la industria para integrar C# con un motor basado en LuaJIT/LÖVE:

| Enfoque | Cómo funciona | Pros | Contras | Veredicto para EVOL |
| :--- | :--- | :--- | :--- | :--- |
| **1. CSharp.lua (Roslyn)**<br>*(github.com/yanghuan/CSharp.lua)* | Compilador open-source basado en **Roslyn** que transpila C# completo (clases, genéricos, LINQ, propiedades, lambdas, `yield`) a Lua 5.1/LuaJIT. Usado en producción en juegos móviles chinos con Unity/xLua. | - Soporta casi todo C# moderno.<br>- Genera Lua ejecutable directamente en LuaJIT.<br>- Permite mapear tipos de C# a módulos Lua propios mediante anotaciones XML/meta (`@CSharpLua.Template`).<br>- Cero dependencia de .NET en el juego distribuido. | - Incluye una pequeña biblioteca base (`CoreSystem.lua`) que añade indirección si se usa LINQ/colecciones pesadas.<br>- Requiere SDK .NET solo en la máquina de desarrollo. | **Opción sólida para C# completo** (muy madura y probada en producción). |
| **2. Transpilador Roslyn propio (Subconjunto Gameplay C#)** | Pequeña herramienta CLI en C# (`tools/cs2lua/`) usando `Microsoft.CodeAnalysis.CSharp` (Roslyn) que recorre el AST de scripts `MonoBehaviour` y emite Lua idiomático 1:1 contra `unity_api`. | - **Lua generado 100 % limpio, legible y ultrarrápido** (sin runtime pesado).<br>- Mapeo directo a `Vector2`, `Mathf`, `Time`, `TriggerZone`, `Coroutine`.<br>- Control total sobre errores, diagnósticos y hot-reload en milisegundos. | - Soporta un subconjunto curado de C# (clases, structs, métodos, propiedades, `List<T>`, `Dictionary<K,V>`, `IEnumerator`, eventos, `foreach`, `switch`), no todo .NET BCL. | **Recomendada (mejor balance)** para EVOL Engine: máxima velocidad LuaJIT, código limpio y mantenimiento sencillo. |
| **3. .NET NativeAOT + LuaJIT FFI** | Compila los scripts C# a una DLL nativa (`.dll`/`.so`) con NativeAOT y LÖVE la carga vía `ffi.load()`. | - Rendimiento nativo C#.<br>- Acceso completo a .NET. | - **Rompe el hot-reload rápido** (hay que recompilar y recargar DLL bloqueadas en Windows).<br>- Marshaling C ↔ Lua complejo para tablas/strings.<br>- Aumenta el peso de distribución y complica compilación cruzada. | Descartada para scripting de gameplay (solo útil para librerías nativas pesadas). |
| **4. NLua / MoonSharp** | Incrusta un intérprete Lua dentro de una app .NET. | - Bueno cuando el host es C# (ej. Unity o MonoGame). | - **Dirección inversa**: EVOL Engine tiene como host a **LÖVE (C++ + LuaJIT)**, no a .NET. | No aplica a la arquitectura actual. |

> [!TIP]
> **Estrategia híbrida óptima:** Construir primero la **Capa 1 (`src/engine/unity_api/`)** en Lua puro (100 % testeada con `tests/run.lua`) y, en Fase 2, crear el CLI `tools/cs2lua/` con Roslyn (o configurar `CSharp.lua` con templates personalizados hacia `unity_api`).

---

## 3. Especificación de la API Estilo Unity 6 para EVOL Engine

A continuación se documenta el diseño de cada módulo siguiendo la **API oficial de Unity 6**, adaptado a un motor 2D cenital / top-down y plataformas en LÖVE 11.5.

### 3.1 Convención de Coordenadas 2D (Nota Crítica)

En Unity, el eje `+Y` apunta hacia **arriba** (`Vector2.up = (0, 1)`), mientras que en LÖVE 2D / pantalla, el eje `+Y` apunta hacia **abajo** (`(0, -1)` es arriba en pantalla).

Para evitar confusiones matemáticas al trabajar con sprites, cámaras y física de LÖVE:
- **Espacio de mundo EVOL (Pantalla / Top-Down):** `+X` = derecha, `+Y` = abajo.
- **`Vector2.up`** = `(0, -1)` (Norte / arriba en pantalla).
- **`Vector2.down`** = `(0, 1)` (Sur / abajo en pantalla).
- **`Vector2.left`** = `(-1, 0)` (Oeste).
- **`Vector2.right`** = `(1, 0)` (Este).
- Los ángulos de rotación (`Transform.rotation`) siguen el sentido horario en radianes en LÖVE y grados en `eulerAngles` (`0°` = derecha / `+X`, `90°` = abajo / `+Y`), ofreciendo conversión automática con `Mathf.Deg2Rad` y `Mathf.Rad2Deg`.

---

### 3.2 Ciclo de Vida de `MonoBehaviour`

Orden exacto de ejecución por frame inspirado en el *Execution Order of Event Functions* oficial de Unity:

```mermaid
flowchart TD
    A["Awake()\nInicialización interna del componente"] --> B["OnEnable()\nCada vez que el objeto/script se activa"]
    B --> C["Start()\nUna sola vez antes del primer Update"]
    C --> D["FixedUpdate()\nPaso fijo (1/60 s) para física Box2D"]
    D --> E["Eventos de Física / Triggers\nOnTriggerEnter2D / Stay / Exit\nOnCollisionEnter2D / Stay / Exit"]
    E --> F["Update()\nLógica por frame (Time.deltaTime)"]
    F --> G["Coroutines\nReanudación de yield WaitForSeconds / null"]
    G --> H["LateUpdate()\nCámara, seguimiento, ajustes post-movimiento"]
    H --> I{"¿Sigue activo?"}
    I -- Sí --> D
    I -- Desactivado --> J["OnDisable()"]
    J --> K{"¿Destruido?"}
    K -- Sí --> L["OnDestroy()"]
```

#### Métodos y Propiedades de `MonoBehaviour`

| Miembro | Firma (C# / Lua) | Descripción y enlace con EVOL Engine |
| :--- | :--- | :--- |
| `gameObject` | `GameObject` | Entidad propietaria dentro de `Scene`. |
| `transform` | `Transform` | Atajo a `gameObject.transform`. |
| `enabled` | `bool` | Activa/desactiva el script disparando `OnEnable()` / `OnDisable()`. |
| `Awake()` | `void Awake()` | Llamado al instanciar el componente (aunque esté deshabilitado). |
| `OnEnable()` | `void OnEnable()` | Llamado cuando `enabled` pasa a `true`. |
| `Start()` | `void Start()` | Llamado una única vez antes del primer `Update()`. |
| `FixedUpdate()` | `void FixedUpdate()` | Ejecutado con acumulador de paso fijo (`Time.fixedDeltaTime = 1/60`). |
| `Update()` | `void Update()` | Ejecutado cada frame desde `love.update(dt)`. |
| `LateUpdate()` | `void LateUpdate()` | Ejecutado tras todos los `Update()` (ideal para `Camera` y barras flotantes). |
| `OnTriggerEnter2D(zone)` | `void OnTriggerEnter2D(TriggerZone)` | Puente directo al sistema `src/engine/trigger_zone.lua`. |
| `OnTriggerStay2D(zone)` | `void OnTriggerStay2D(TriggerZone)` | Llamado mientras la entidad permanece dentro de un `TriggerZone`. |
| `OnTriggerExit2D(zone)` | `void OnTriggerExit2D(TriggerZone)` | Llamado al salir de un `TriggerZone` (con histéresis). |
| `OnCollisionEnter2D(col)` | `void OnCollisionEnter2D(Collision2D)` | Puente a los callbacks de colisión de `love.physics` (Box2D). |
| `OnDisable()` / `OnDestroy()` | `void` | Limpieza de listeners, timers y referencias. |
| `StartCoroutine(fn)` | `Coroutine StartCoroutine(IEnumerator)` | Lanza una corrutina nativa de Lua gestionada por el `CoroutineRunner`. |
| `StopCoroutine(co)` | `void StopCoroutine(Coroutine)` | Detiene una corrutina activa. |
| `Invoke(method, delay)` | `void Invoke(string, float)` | Ejecuta un método tras `delay` segundos. |

---

### 3.3 `Mathf` — Matemáticas de Gameplay

Replica las funciones estándar de `UnityEngine.Mathf` optimizadas para LuaJIT (sin asignaciones de memoria en heap).

#### Constantes
| Constante | Valor | Uso |
| :--- | :--- | :--- |
| `Mathf.PI` | `math.pi` (`3.14159265...`) | Constante $\pi$. |
| `Mathf.Deg2Rad` | `math.pi / 180` | Convierte grados a radianes. |
| `Mathf.Rad2Deg` | `180 / math.pi` | Convierte radianes a grados. |
| `Mathf.Infinity` | `math.huge` | Infinito positivo. |
| `Mathf.NegativeInfinity` | `-math.huge` | Infinito negativo. |
| `Mathf.Epsilon` | `1e-6` | Tolerancia flotante para comparaciones. |

#### Límites e Interpolación (Lerps y Suavizado)
| Función | Firma | Comportamiento exacto |
| :--- | :--- | :--- |
| `Clamp` | `Clamp(value, min, max)` | Restringe `value` al rango `[min, max]`. |
| `Clamp01` | `Clamp01(value)` | Restringe `value` a `[0, 1]`. |
| `Lerp` | `Lerp(a, b, t)` | Interpolación lineal con `t` limitado a `[0, 1]`: $a + (b - a) \cdot \text{Clamp01}(t)$. |
| `LerpUnclamped` | `LerpUnclamped(a, b, t)` | Interpolación lineal sin limitar `t` (permite extrapolación). |
| `LerpAngle` | `LerpAngle(a, b, t)` | Interpola ángulos en grados tomando siempre el camino más corto (cruza `0°/360°` sin saltos). |
| `InverseLerp` | `InverseLerp(a, b, value)` | Devuelve el parámetro `t` en `[0, 1]` que produce `value` entre `a` y `b`. Útil para barras de vida/distancia. |
| `MoveTowards` | `MoveTowards(current, target, maxDelta)` | Acerca `current` a `target` avanzando como máximo `maxDelta`, sin pasarse nunca del objetivo. |
| `MoveTowardsAngle` | `MoveTowardsAngle(current, target, maxDelta)` | Igual que `MoveTowards` pero sobre ángulos en grados con envolvimiento `360°`. |
| `SmoothStep` | `SmoothStep(from, to, t)` | Interpolación Hermite suave ($3t^2 - 2t^3$) con aceleración al inicio y frenado al final. |
| `SmoothDamp` | `SmoothDamp(current, target, ref velocity, smoothTime, maxSpeed, dt)` | Resorte críticamente amortiguado (ideal para seguimiento de cámara, barras de vida con retardo y brillo de linterna). |
| `SmoothDampAngle` | `SmoothDampAngle(current, target, ref velocity, smoothTime, maxSpeed, dt)` | Resorte amortiguado para rotaciones suaves. |

#### Repetición, Ángulos y Utilidades
| Función | Firma | Comportamiento |
| :--- | :--- | :--- |
| `Repeat` | `Repeat(t, length)` | Envuelve `t` en `[0, length)` (módulo continuo para ciclos y UV). |
| `PingPong` | `PingPong(t, length)` | Oscila suavemente de `0` a `length` y vuelta a `0` (ideal para patrullas y pulsos de luz). |
| `DeltaAngle` | `DeltaAngle(current, target)` | Diferencia angular más corta en grados en `(-180, 180]`. |
| `Approximately` | `Approximately(a, b)` | Compara flotantes con tolerancia segura contra errores de precisión IEEE-754. |
| `Sign` | `Sign(f)` | Devuelve `1` si `f >= 0`, `-1` si `f < 0`. |
| `Abs`, `Min`, `Max`, `Sqrt`, `Pow` | Estándar | Envoltorios rápidos a `math.*`. |
| `Floor`, `Ceil`, `Round` | Estándar | Redondeo (con `Round` al entero más cercano). |
| `Sin`, `Cos`, `Tan`, `Asin`, `Acos`, `Atan2` | Radianes | Trigonometría estándar. |
| `PerlinNoise` | `PerlinNoise(x, y)` | Puente directo a `love.math.noise(x, y)` (devuelve `[0, 1]`). |

---

### 3.4 `Vector2` — Direcciones, Movimiento y Geometría 2D

Implementado como tabla/metatable ligera (o `ffi.cdef` struct en LuaJIT si se requiere máximo rendimiento en bucles masivos).

#### Constantes Direccionales
- `Vector2.zero` → `(0, 0)`
- `Vector2.one` → `(1, 1)`
- `Vector2.up` → `(0, -1)` *(arriba en pantalla LÖVE)*
- `Vector2.down` → `(0, 1)` *(abajo en pantalla LÖVE)*
- `Vector2.left` → `(-1, 0)`
- `Vector2.right` → `(1, 0)`

#### Propiedades de Instancia
- `v.x`, `v.y` — Componentes flotantes.
- `v.magnitude` — Longitud euclidiana $\sqrt{x^2 + y^2}$.
- `v.sqrMagnitude` — Longitud al cuadrado $x^2 + y^2$ (evita `sqrt` en comprobaciones de distancia).
- `v.normalized` — Devuelve un nuevo vector unitario de longitud `1` (o `(0, 0)` si la magnitud es `<= 1e-5`).
- `v:Normalize()` — Normaliza el vector *in-place*.
- `v:Set(newX, newY)` — Mutación *in-place* sin crear basura en GC.

#### Métodos Estáticos de Dirección y Movimiento
| Método | Firma | Uso en juegos 2D |
| :--- | :--- | :--- |
| `Distance` | `Vector2.Distance(a, b)` | Distancia entre dos puntos (ej. jugador y enemigo). |
| `Dot` | `Vector2.Dot(a, b)` | Producto escalar (detectar si un enemigo está dentro del cono de la linterna). |
| `Angle` | `Vector2.Angle(from, to)` | Ángulo sin signo en grados `[0, 180]` entre dos direcciones. |
| `SignedAngle` | `Vector2.SignedAngle(from, to)` | Ángulo con signo en grados `[-180, 180]` (saber si girar a izquierda o derecha). |
| `Perpendicular` | `Vector2.Perpendicular(dir)` | Vector perpendicular `(-y, x)` (strafe lateral, tangentes de splines). |
| `Reflect` | `Vector2.Reflect(inDir, normal)` | Rebote de proyectiles / rayos de luz contra muros. |
| `ClampMagnitude` | `Vector2.ClampMagnitude(v, maxLen)` | Limita la velocidad máxima diagonal (evita moverse $\sqrt{2}$ más rápido en diagonal). |
| `Lerp` / `LerpUnclamped` | `Vector2.Lerp(a, b, t)` | Interpolación lineal de posiciones o velocidades. |
| `MoveTowards` | `Vector2.MoveTowards(current, target, maxDist)` | Persecución de enemigos, patrullas por waypoints o proyectiles guiados. |
| `SmoothDamp` | `Vector2.SmoothDamp(cur, target, ref vel, smoothTime, maxSpeed, dt)` | Seguimiento suave de cámara o compañero flotante. |
| `Scale` | `Vector2.Scale(a, b)` | Multiplicación componente a componente `(a.x * b.x, a.y * b.y)`. |
| `FromAngle` *(extensión EVOL)* | `Vector2.FromAngle(rad)` | Crea vector unitario `(cos(rad), sin(rad))` desde un ángulo. |

#### Operadores Soportados (Metamétodos Lua + Sobrecarga C#)
`a + b`, `a - b`, `-a`, `a * scalar`, `scalar * a`, `a / scalar`, `a == b` (con tolerancia `1e-5` como en Unity).

---

### 3.5 `Time` — Control Temporal

| Propiedad | Descripción |
| :--- | :--- |
| `Time.deltaTime` | Tiempo del frame en segundos multiplicado por `timeScale` (con cap de seguridad `<= 0.05` para evitar tunneling). |
| `Time.unscaledDeltaTime` | Tiempo real del frame sin afectar por pausas o cámara lenta (ideal para UI y menús). |
| `Time.fixedDeltaTime` | Paso fijo de física (`1 / 60` s por defecto). |
| `Time.time` | Segundos transcurridos desde el inicio de la escena (escalado). |
| `Time.unscaledTime` | Segundos reales transcurridos. |
| `Time.timeScale` | Factor de velocidad del juego (`1.0` normal, `0.0` pausa, `0.25` cámara lenta / hitstop). |
| `Time.frameCount` | Número total de frames renderizados. |

---

### 3.6 `Transform`, `GameObject`, `Input`, `Physics2D` y `Coroutines`

- **`Transform`:** `position` (`Vector2`), `localPosition`, `rotation` (radianes), `eulerAngles` (grados), `localScale` (`Vector2`), `parent`, `Translate(delta)`, `Rotate(degrees)`, `LookAt2D(targetPos)`.
- **`GameObject`:** `name`, `tag`, `layer`, `activeSelf`, `SetActive(bool)`, `GetComponent<T>()`, `AddComponent<T>()`, `TryGetComponent<T>()`, `Instantiate(prefab, pos, rot)`, `Destroy(obj, delay)`, `FindWithTag(tag)`.
- **`Input`:** Puente a `love.keyboard` / `love.mouse` / `src/engine/input.lua`:
  - `Input.GetAxis("Horizontal")` / `Input.GetAxis("Vertical")` (suavizado) y `GetAxisRaw(...)` (respuesta instantánea).
  - `Input.GetKey(key)`, `Input.GetKeyDown(key)`, `Input.GetKeyUp(key)`.
  - `Input.GetMouseButton(btn)`, `Input.GetMouseButtonDown(btn)`, `Input.mousePosition`, `Input.mouseWorldPosition` *(extensión EVOL usando la cámara activa)*.
- **`Physics2D`:** Puente a `love.physics` y consultas espaciales de `Scene`:
  - `Physics2D.OverlapCircle(point, radius, layerMask)`
  - `Physics2D.OverlapCircleAll(point, radius, layerMask)`
  - `Physics2D.Raycast(origin, direction, distance, layerMask)`
- **`Coroutines` (Ventaja nativa de Lua):**
  - En C# se escriben con `IEnumerator` y `yield return new WaitForSeconds(1.5f);` o `yield return null;`.
  - En Lua se ejecutan con `coroutine.create` y `coroutine.yield` **sin generar máquinas de estado pesadas**, soportando `WaitForSeconds(sec)`, `WaitForSecondsRealtime(sec)`, `WaitUntil(predicate)` y `null` (siguiente frame).
- **`Random` / `Color` / `Debug`:**
  - `Random.Range(min, max)`, `Random.value` (`[0, 1]`), `Random.insideUnitCircle`.
  - `Color(r, g, b, a)`, `Color.Lerp(a, b, t)`, `Color.FromHex("#FFB347")`, presets (`white`, `black`, `red`, `cyan`, `clear`).
  - `Debug.Log(msg)`, `Debug.LogWarning(msg)`, `Debug.LogError(msg)`, `Debug.DrawLine(a, b, color, duration)`.

---

## 4. Ejemplo Real Lado a Lado (C# → Lua EVOL)

Ejemplo de un enemigo patrullero de *The Last Lantern* escrito en C# estilo Unity y el código Lua que produce el transpilador:

### Código fuente del desarrollador (`scripts/ShadowStalker.cs`)

```csharp
using EvolEngine;
using System.Collections;

public class ShadowStalker : MonoBehaviour
{
    public float moveSpeed = 120f;
    public float aggroRadius = 260f;
    public Vector2[] waypoints;

    private int currentWaypoint = 0;
    private Transform player;
    private bool isStunned = false;

    void Start()
    {
        var playerObj = GameObject.FindWithTag("Player");
        if (playerObj != null) player = playerObj.transform;
    }

    void Update()
    {
        if (isStunned || player == null) return;

        float dist = Vector2.Distance(transform.position, player.position);
        Vector2 target = dist <= aggroRadius
            ? player.position
            : waypoints[currentWaypoint];

        transform.position = Vector2.MoveTowards(
            transform.position,
            target,
            moveSpeed * Time.deltaTime
        );

        if (dist > aggroRadius && Vector2.Distance(transform.position, target) < 8f)
        {
            currentWaypoint = (currentWaypoint + 1) % waypoints.Length;
        }
    }

    public void OnTriggerEnter2D(TriggerZone zone)
    {
        if (zone.tag == "LanternBurst")
        {
            StartCoroutine(StunRoutine(1.5f));
        }
    }

    private IEnumerator StunRoutine(float duration)
    {
        isStunned = true;
        yield return new WaitForSeconds(duration);
        isStunned = false;
    }
}
```

### Salida Lua generada (`scripts_gen/ShadowStalker.lua`)

```lua
-- Auto-generado por EVOL cs2lua desde scripts/ShadowStalker.cs
local Evol = require("src.engine.unity_api")
local MonoBehaviour = Evol.MonoBehaviour
local Vector2 = Evol.Vector2
local Time = Evol.Time
local GameObject = Evol.GameObject
local WaitForSeconds = Evol.WaitForSeconds

local ShadowStalker = MonoBehaviour.define("ShadowStalker", {
    moveSpeed = 120,
    aggroRadius = 260,
    waypoints = {},
})

function ShadowStalker:Start()
    self.currentWaypoint = 1
    self.isStunned = false
    local playerObj = GameObject.FindWithTag("Player")
    if playerObj ~= nil then
        self.player = playerObj.transform
    end
end

function ShadowStalker:Update()
    if self.isStunned or self.player == nil then return end

    local dist = Vector2.Distance(self.transform.position, self.player.position)
    local target = (dist <= self.aggroRadius)
        and self.player.position
        or self.waypoints[self.currentWaypoint]

    self.transform.position = Vector2.MoveTowards(
        self.transform.position,
        target,
        self.moveSpeed * Time.deltaTime
    )

    if dist > self.aggroRadius and Vector2.Distance(self.transform.position, target) < 8 then
        self.currentWaypoint = (self.currentWaypoint % #self.waypoints) + 1
    end
end

function ShadowStalker:OnTriggerEnter2D(zone)
    if zone.tag == "LanternBurst" then
        self:StartCoroutine(function() self:StunRoutine(1.5) end)
    end
end

function ShadowStalker:StunRoutine(duration)
    self.isStunned = true
    coroutine.yield(WaitForSeconds(duration))
    self.isStunned = false
end

return ShadowStalker
```

> [!NOTE]
> Observa cómo el transpilador convierte automáticamente los índices 0-based de arrays C# (`waypoints[currentWaypoint]`) a 1-based de Lua (o usa una pequeña clase `List<T>` 0-based para eliminar cualquier desfase al migrar código desde Unity).

---

## 5. Integración con EVOL Engine y MCP

1. **Autocompletado profesional (IntelliSense):**
   - Carpeta `sdk/csharp/EvolEngine.Stubs/` con las definiciones de `MonoBehaviour`, `Mathf`, `Vector2`, `Time`, `Input`, `Transform`, `GameObject`, `TriggerZone`, `Atmosphere`, `Water` y un `.csproj` de plantilla. Al abrir `scripts/` en VS Code o Rider, el desarrollador obtiene documentación en hover y verificación de tipos en tiempo real.
2. **Compilación incremental y Hot-Reload:**
   - Un watcher (`tools/cs2lua --watch`) detecta al guardar un `.cs`, transpila solo ese archivo a `scripts_gen/*.lua` en `< 50 ms` y EVOL Engine recarga el componente en caliente manteniendo los campos públicos serializados.
3. **Integración con el servidor MCP (`tools/lumen_mcp/`):**
   - Nuevas herramientas sugeridas para agentes IA:
     - `compile_csharp_scripts`: compila `scripts/*.cs` → `scripts_gen/*.lua` y devuelve errores de Roslyn con línea y columna exacta.
     - `list_unity_api`: consulta las firmas disponibles de `EvolEngine` para que la IA escriba scripts válidos al primer intento.

---

## 6. Hoja de Ruta Recomendada por Fases

### Fase 1 — Runtime API estilo Unity en Lua (`src/engine/unity_api/`)
- Implementar módulos puros LuaJIT: `mathf.lua`, `vector2.lua`, `time.lua`, `color.lua`, `random.lua`, `transform.lua`, `game_object.lua`, `mono_behaviour.lua`, `coroutines.lua`, `input_bridge.lua`, `physics2d_bridge.lua`.
- Conectar `OnTriggerEnter2D/Stay/Exit` con `src/engine/trigger_zone.lua`.
- Añadir batería completa de pruebas unitarias en `tests/run.lua` (precisión de `LerpAngle`, `SmoothDamp`, `Vector2.Reflect`, orden de ciclo de vida y corrutinas).

### Fase 2 — SDK de Stubs C# + Transpilador `cs2lua` (`sdk/csharp/` y `tools/cs2lua/`)
- Crear el proyecto `EvolEngine.Stubs` para IntelliSense en VS Code / Rider.
- Implementar el transpilador basado en Roslyn (o integrar `CSharp.lua` con templates hacia `unity_api`).
- Validar con un script real de prueba (p. ej. un enemigo o habilidad de la linterna de *The Last Lantern* escrito 100 % en C#).

### Fase 3 — Hot-Reload, Serialización y MCP
- Watcher en tiempo real `--watch` + recarga en caliente dentro de LÖVE.
- Exponer `compile_csharp_scripts` y documentación de API en `tools/lumen_mcp/`.
- Actualizar `README.md`, `docs/MCP.md` y la guía de desarrollo.
