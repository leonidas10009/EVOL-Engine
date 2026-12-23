# Ejemplos de Código — EVOL Engine (C# y Lua)

Colección de ejemplos listos para copiar y usar con la fachada oficial **`evol.*`**, la **EVOL Scripting API** (`src/engine/unity_api/`) y los subsistemas avanzados del motor (Terreno PBR, Agua con puentes, `TriggerZone`, Atmósfera y UI Toolkit).

---

## 1. Arrancar un juego mínimo con `evol.*` (Lua)

```lua
local evol = require("src.engine.evol")

local x, y = 400, 300
local speed = 220

function evol.load()
  evol.window.setTitle("Mi Juego — EVOL Engine")
  evol.applyWindowIcon()
end

function evol.update(dt)
  local dir = evol.Vector2(
    evol.Input.GetAxisRaw("Horizontal"),
    evol.Input.GetAxisRaw("Vertical")
  )
  dir = evol.Vector2.ClampMagnitude(dir, 1)
  x = x + dir.x * speed * dt
  y = y + dir.y * speed * dt
end

function evol.draw()
  evol.graphics.clear(0.05, 0.06, 0.10, 1)
  evol.graphics.setColor(1.0, 0.78, 0.34, 1)
  evol.graphics.circle("fill", x, y, 18)
end
```

---

## 2. Controlador de Jugador 2D en C# (EVOL API)

Guárdalo en `scripts_cs/PlayerController.cs` (con autocompletado gracias a `sdk/csharp/EvolEngine.Stubs`) y transpílalo con:

```powershell
python tools\cs2lua\cs2lua.py scripts_cs -o scripts_gen --watch
```

```csharp
using EvolEngine;
using System.Collections;

public class PlayerController : MonoBehaviour
{
    public float moveSpeed = 200f;
    public float dashSpeed = 520f;
    public float dashDuration = 0.16f;
    private bool isDashing = false;

    void Update()
    {
        if (isDashing) return;

        Vector2 dir = new Vector2(
            Input.GetAxisRaw("Horizontal"),
            Input.GetAxisRaw("Vertical")
        );
        dir = Vector2.ClampMagnitude(dir, 1f);

        transform.position = transform.position + dir * (moveSpeed * Time.deltaTime);

        if (Input.GetKeyDown("space") && dir.sqrMagnitude > 0.01f)
        {
            StartCoroutine(DashRoutine(dir.normalized));
        }
    }

    private IEnumerator DashRoutine(Vector2 direction)
    {
        isDashing = true;
        float t = 0f;
        while (t < dashDuration)
        {
            transform.position = transform.position + direction * (dashSpeed * Time.deltaTime);
            t += Time.deltaTime;
            yield return null;
        }
        isDashing = false;
    }
}
```

---

## 3. Enemigo con Patrulla, Persecución y Aturdimiento en C#

Ejemplo real incluido en `scripts_cs/ShadowStalker.cs` (ya verificado en LÖVE + LuaJIT):

```csharp
using EvolEngine;
using System.Collections;

public class ShadowStalker : MonoBehaviour
{
    public float moveSpeed = 120f;
    public float aggroRadius = 260f;
    public Vector2[] waypoints = new Vector2[] { new Vector2(0f, 0f), new Vector2(100f, 0f) };

    private int currentWaypoint = 0;
    private Transform player = null;
    public bool isStunned = false;
    public bool isChasing = false;

    void Start()
    {
        var playerObj = GameObject.FindWithTag("Player");
        if (playerObj != null) player = playerObj.transform;
    }

    void Update()
    {
        if (isStunned || player == null) return;

        float dist = Vector2.Distance(transform.position, player.position);
        isChasing = dist <= aggroRadius;

        Vector2 target = isChasing ? player.position : waypoints[currentWaypoint];
        transform.position = Vector2.MoveTowards(transform.position, target, moveSpeed * Time.deltaTime);

        if (!isChasing && Vector2.Distance(transform.position, target) < 8f)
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

---

## 4. Matemáticas, Interpolaciones y Seguimiento Suave (`Mathf` y `Vector2`)

```lua
local evol = require("src.engine.evol")
local Mathf, Vector2 = evol.Mathf, evol.Vector2

-- Seguimiento suave tipo resorte (ideal para cámara o compañero flotante)
local camPos = Vector2(0, 0)
local camVel = Vector2(0, 0)
local targetPos = Vector2(320, 180)
camPos, camVel = Vector2.SmoothDamp(camPos, targetPos, camVel, 0.18, math.huge, dt)

-- Interpolación de ángulos por el camino más corto (cruza 350° -> 10° sin dar la vuelta)
local angle = Mathf.LerpAngle(350, 10, 0.5) -- 360°

-- Pulso suave de luz con PingPong y SmoothStep
local pulse = Mathf.SmoothStep(0.6, 1.2, Mathf.PingPong(evol.Time.time, 1.0))

-- Rebote de un rayo mágico contra un muro con normal (0, -1)
local reflected = Vector2.Reflect(Vector2(1, 1), Vector2.up) -- (1, -1)
```

---

## 5. Volúmenes de Trigger por Zona (`TriggerZone`)

Evita mezclas de climas o música al cruzar fronteras disparando siempre `onExit` antes que `onEnter` y con histéresis en los bordes:

```lua
local TriggerZone = require("src.engine.trigger_zone")
local triggers = TriggerZone.new()

triggers:add({
  id = "bosque_niebla",
  tag = "biome",
  shape = "rect",
  x1 = 0, y1 = 0, x2 = 1200, y2 = 900,
  priority = 1,
  hysteresis = 24,
  onEnter = function() atmosphere:setBiome("spores") end,
  onExit  = function() atmosphere:setBiome("temple_night") end,
})

-- En cada frame:
triggers:update(player.x, player.y, dt, player)
```

---

## 6. Agua Estilizada con Espuma, Profundidad y Puentes Transitables

```lua
local Water = require("src.engine.water")

local water = Water.new({ deepThreshold = 0.76 })

-- Puente transitable sobre un río profundo (proyecta sombra y anula el bloqueo del agua)
water:addBridge({ x = 580, y = 760, w = 185, h = 115, castShadow = true })

-- Antes de mover al jugador a (nx, ny):
if not water:isDeepBlocked(nx, ny, terrainSplat) then
  player.x, player.y = nx, ny
end

-- En update y draw:
water:update(dt, player.x, player.y, terrainSplat)
water:draw(camera, lights, atmosphere.wetness)
water:drawSurfaceEffects(camera, player.x, player.y)
```

---

## 7. Terreno PBR de 6 Capas + Caminos por Splines (`TerrainBlend`)

```lua
local TerrainBlend = require("src.engine.terrain_blend")
local TerrainLibrary = require("src.engine.terrain_library")

local mStone = TerrainLibrary.load("temple_stone", 2.0)
local mGrass = TerrainLibrary.load("forest_grass", 1.8)
local mPath  = TerrainLibrary.load("gravel_dirt", 1.9)
local mWater = TerrainLibrary.load("water_swamp", 1.5)
local mGold  = TerrainLibrary.load("gold_sanctuary", 2.1)
local mSnow  = TerrainLibrary.load("snow_drifts", 1.6)

local splat = TerrainBlend.newSplatRenderer({
  textures = { mStone.texture, mGrass.texture, mPath.texture, mWater.texture, mGold.texture, mSnow.texture },
  normals  = { mStone.normal,  mGrass.normal,  mPath.normal,  mWater.normal,  mGold.normal,  mSnow.normal },
  layerTypes = { "static", "static", "static", "water", "static", "static" },
  worldWidth = 2048, worldHeight = 2048,
})

-- Pintar un camino orgánico con spline Catmull-Rom y un lago animado con espuma en orillas
splat:paintSpline({ { 200, 1800 }, { 700, 1200 }, { 1200, 900 } }, 140, 3, 0.80)
splat:paintWorld(1500, 1100, 260, 4, 0.90)
splat:gaussianBlur(2)
```

---

## 8. Recarga en Caliente de Scripts (`HotReload`)

Permite modificar tus scripts `.cs` → `.lua` y ver los cambios al instante sin perder la posición ni la vida del personaje:

```lua
local evol = require("src.engine.evol")
local world = evol.World.new()
local hotReload = evol.HotReload.new(world, { interval = 0.5 })

local ShadowStalker = require("scripts_gen.ShadowStalker")
hotReload:watch("scripts_gen.ShadowStalker", "scripts_gen/ShadowStalker.lua")

-- En evol.update(dt):
hotReload:poll(dt)
world:step(dt)
```

---

## 9. Tags, `LayerMask`, `IgnoreRaycast` y `Physics2D.RaycastAll`

```lua
local evol = require("src.engine.evol")
local LM, Physics2D, Vector2 = evol.LayerMask, evol.Physics2D, evol.Vector2

-- Un prop decorativo en la capa IgnoreRaycast (o con ignoreRaycast = true) nunca bloquea disparos ni interacciones
local arbusto = evol.GameObject.new("Arbusto", { tag = "Prop", layer = "IgnoreRaycast", x = 80, y = 0 })
local enemigo = evol.GameObject.new("Slime", { tag = "Enemy", tags = { "Flammable" }, layer = "Enemy", x = 160, y = 0 })
enemigo.colliderRadius = 18

-- Raycast desde el jugador ignorándose a sí mismo y filtrando solo Enemigos e Interactuables
local mask = LM.GetMask("Enemy", "Interactable")
local hit = Physics2D.Raycast(player.transform.position, Vector2.right, 320, {
  ignore = player,
  layerMask = mask,
})
if hit and hit.gameObject:CompareTag("Enemy") then
  -- Impacto válido sobre el enemigo (el arbusto en IgnoreRaycast fue saltado automáticamente)
end

-- Rayo penetrante (todos los impactos ordenados de más cercano a más lejano)
local hits = Physics2D.RaycastAll(player.transform.position, Vector2.right, 400, {
  ignore = player,
  tag = "Enemy",
})
```

