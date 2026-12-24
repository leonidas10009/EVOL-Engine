# EVOL Engine

**Motor de videojuegos 2D** con **EVOL Studio IDE** integrado, iluminación diferida PBR estilo HD-2D, terreno PBR de 6 capas, Sprite Editor visual, `evol.Canvas`, Camera Cinemachine 2D, scripting **C# → Lua (`evol.*`)** con Hot-Reload, IA local (ONNX Runtime) y servidor **MCP**.

![EVOL Studio IDE — Editor Visual de 5 Paneles](capturas/evol_studio_ide.png)

---

## Inicio Rápido

```powershell
# Clonar el repositorio
git clone https://github.com/leonidas10009/EVOL-Engine.git
cd EVOL-Engine

# Abrir EVOL Hub (gestor externo de proyectos recientes y plantillas)
.\INICIAR_EVOL_HUB.bat

# Abrir EVOL Studio IDE (Modo Edición + The Last Lantern)
.\tools\love-11.5\love-11.5-win64\lovec.exe . --ruins --studio

# Demo técnica RPG cenital «The Last Lantern»
.\scripts\ejecutar.ps1 --ruins

# Demo interactiva de Sistemas y Mecánicas 2D (6 salas)
.\INICIAR_DEMO_MECANICAS.bat

# Ejecutar la suite de 129 pruebas automatizadas
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test
```

---

## Secciones Principales

| Sección | Contenido |
| :--- | :--- |
| **[EVOL Studio IDE & EVOL Hub](EVOL_Studio.md)** | Gestor externo de proyectos (`EVOL Hub`), editor Pro IDE con **Docking reposicionable**, `Edit Collider`, `Animator Preview` + **BlendTree 2D**, `Prefabs`, `Quick Search (Ctrl+K)` y `Sprite Editor` bajo demanda. |
| **[Mecánicas Interactivas 2D (`evol.Mechanics2D`)](Mecanicas_2D.md)** | Módulos reutilizables *plug & play* (`SignalNetwork`, `LaserOptics`, `SurfacePhysics`, `PortalSystem`, `Combat2D`) + Demo Sandbox de 6 salas (`--mechanics`). |
| **[Fachada `evol.*`](EVOL_Facade_API.md)** | API oficial del runtime (`evol.graphics`, `evol.physics`, `evol.audio`, `evol.Canvas`, `evol.SpriteAtlas`, `evol.SceneManager`). |
| **[EVOL Scripting API (C# → Lua)](Scripting_UnityAPI_Investigacion.md)** | `Mathf`, `Vector2`, `Time`, `MonoBehaviour`, `Coroutines`, `HotReload`, stubs C# y transpilador `cs2lua`. |
| **[Investigación UI y `evol.Canvas`](UI_Canvas_Investigacion.md)** | `CanvasScaler`, `RectTransform` (Anchors/Pivot), `EventSystem` (ratón/teclado/mando) y widgets interactivos. |
| **[Ejemplos de Código (C# y Lua)](Ejemplos_Codigo.md)** | Recetario práctico listo para copiar: jugador, enemigo IA, `TriggerZone`, agua con puentes, terreno PBR y `HotReload`. |
| **[Motor Gráfico PBR](Integracion_MotorGfx.md)** | G-Buffer HDR, Cook-Torrance GGX, JFA→SDF/DFAO, Radiance Cascades GI, AgX Filmic y Terreno PBR de 6 capas. |
| **[Sistemas 2D y Física](Physics.md)** | Box2D, colliders automáticos por canal alfa, animación por estados, `TriggerZone`, agua y clima orgánico. |
| **[Servidor MCP Local](MCP.md)** | 34 integraciones del motor, auditoría automática de escenas/UI, compilación C# y capturas reproducibles para IA. |
| **[Auditoría Nivel Comercial](Auditoria_Motor_Comercial.md)** | Estado real auditado y módulos comerciales P0 / P1 / P2 completados. |
| **[IA Local (ONNX)](ONNX.md)** | Inferencia ONNX Runtime 1.32.0 desde LuaJIT FFI sin dependencias externas. |

---

## Demo Técnica *The Last Lantern*

![EVOL Engine — The Last Lantern](capturas/ruins_demo.png)

- **Atajos útiles en la demo (`--ruins`):**
  - `F10` abrir/ocultar **EVOL Studio IDE**
  - `WASD` moverse · `1`–`5` habilidades de la Linterna Mágica · `F` interactuar
  - `F2` vistas del G-Buffer · `F7` Radiance Cascades GI · `F8` Editor de Terreno PBR · `F9` cambiar entre los 4 niveles
