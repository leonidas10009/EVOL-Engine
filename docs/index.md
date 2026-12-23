# EVOL Engine

**Motor de videojuegos 2D** con iluminación diferida PBR estilo HD-2D, terreno PBR de 6 capas con editor en vivo, atmósfera volumétrica, scripting **C# → Lua (EVOL API)** con Hot-Reload, IA local (ONNX Runtime) y servidor **MCP** integrado.

---

## Inicio Rápido

```powershell
# Clonar el repositorio
git clone https://github.com/leonidas10009/EVOL-Engine.git
cd EVOL-Engine

# Demo técnica RPG cenital «The Last Lantern» (4 niveles, PBR, Terreno 6 capas, UI Toolkit)
.\scripts\ejecutar.ps1 --ruins

# Transpilar scripts C# de EVOL a Lua
python tools\cs2lua\cs2lua.py scripts_cs -o scripts_gen --watch

# Ejecutar la suite de pruebas automatizadas
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test
```

---

## Secciones Principales

| Sección | Contenido |
| :--- | :--- |
| **[Fachada `evol.*`](EVOL_Facade_API.md)** | API oficial del runtime (`evol.graphics`, `evol.physics`, `evol.audio`, callbacks y accesos directos). |
| **[EVOL Scripting API (C# → Lua)](Scripting_UnityAPI_Investigacion.md)** | `Mathf`, `Vector2`, `Time`, `MonoBehaviour`, `Coroutines`, `HotReload`, stubs C# y transpilador `cs2lua`. |
| **[Ejemplos de Código (C# y Lua)](Ejemplos_Codigo.md)** | Recetario práctico listo para copiar: jugador, enemigo IA, `TriggerZone`, agua con puentes, terreno PBR y `HotReload`. |
| **[Motor Gráfico PBR](Integracion_MotorGfx.md)** | G-Buffer HDR, Cook-Torrance GGX, JFA→SDF/DFAO, Radiance Cascades GI, AgX Filmic y Terreno PBR de 6 capas. |
| **[Sistemas 2D y Física](Physics.md)** | Box2D, colliders automáticos por canal alfa, animación por estados, `TriggerZone`, agua y clima orgánico. |
| **[Servidor MCP Local](MCP.md)** | 22 integraciones del motor, auditoría automática de escenas/UI, compilación C# y capturas reproducibles para IA. |
| **[Auditoría Nivel Comercial](Auditoria_Motor_Comercial.md)** | Estado real auditado (51 módulos, 23 shaders, 98 pruebas) y hoja de ruta priorizada (P0/P1/P2). |
| **[IA Local (ONNX)](ONNX.md)** | Inferencia ONNX Runtime 1.32.0 desde LuaJIT FFI sin dependencias externas. |

---

## Demo Técnica *The Last Lantern*

![EVOL Engine — The Last Lantern](capturas/ruins_demo.png)

- **Atajos útiles en la demo (`--ruins`):**
  - `WASD` moverse · `1`–`5` habilidades de la Linterna Mágica · `F` interactuar
  - `F2` vistas del G-Buffer · `F7` Radiance Cascades GI · `F8` Editor de Terreno PBR · `F9` cambiar entre los 4 niveles
