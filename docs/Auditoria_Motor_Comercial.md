# Auditoría Técnica de EVOL Engine — Nivel Motor Comercial 2D

> **Fecha de auditoría:** 23 de diciembre de 2026  
> **Métricas verificadas:** **51 módulos** en `src/engine/` · **23 shaders GLSL** · **44 materiales PBR** · **98 pruebas automatizadas** · **22 integraciones MCP** · Auditoría `--audit-scene=ruins` (`0` incidencias)

---

## 1. Inventario Actual del Motor (Verificado)

| Pilar del Motor | Estado en EVOL Engine | Nivel Actual |
| :--- | :--- | :--- |
| **Renderizado 2.5D PBR HD-2D** | G-Buffer HDR (`rgba16f`), Cook-Torrance GGX, Normales Sobel (`pbr_maps.lua`), JFA→SDF + DFAO, Radiance Cascades GI temporal, AgX Filmic, Tilt-Shift DoF, Bloom multinivel y LUT 3D. | **Comercial / AAA Indie** |
| **Terreno PBR de 6 Capas** | Dual-Splatmap, Domain Warping FBM, Gaussiano 13-tap + Softmax, Stochastic Tiling, Normal Blending, Dual-Phase Flow (`water`/`lava`/`poison`/`arcane`), Splines Catmull-Rom, 44 materiales y pincel `F8`. | **Comercial** |
| **Atmósfera y Agua Estilizada** | Niebla volumétrica GPU con radio de visión y *Light Scattering*, nubes + *God Rays*, Curl Noise, viento orgánico, agua con espuma en orillas, gradiente de profundidad, destellos, sumersión y puentes transitables. | **Comercial** |
| **Física, Colliders y Triggers** | Box2D, generación automática de colliders convexos por canal alfa (`sprite_collider.lua`), `TriggerZone` multi-actor con `LayerMask`, `unbound`, `priority`, `blendRadius`, `EventBus`, `delay` y `EventGate`. | **Comercial** |
| **EVOL Scripting API (C# → Lua)** | Fachada `evol.*`, `Mathf`, `Vector2`, `Time`, `Color`, `Random`, `Transform`, `GameObject` (multi-tag), `LayerMask` (`IgnoreRaycast`), `Physics2D.RaycastAll`, `MonoBehaviour`, `Coroutines`, `HotReload`, stubs C# y transpilador `cs2lua`. | **Comercial (Fase 3 completada)** |
| **Interfaz (EVOL UI Toolkit)** | Retained Mode Flexbox, hojas de estilo USS (`:hover`/`:active`), 9-Slice, Data Binding reactivo y auto-detección de canales (`UI.detectFillRect`). | **Comercial** |
| **IA Local, MCP y Calidad** | ONNX Runtime 1.32.0 vía FFI, servidor MCP con **22 integraciones**, auditoría automática `--audit-scene`, **98 pruebas**, Portal Web (GitHub Pages) y GitHub Wiki sincronizados. | **Diferenciador único** |

---

## 2. Qué Falta para Alcanzar un Motor Comercial Completo

Comparando EVOL Engine frente a motores comerciales consolidados (Godot 4, GameMaker, Defold y flujos 2D de Unity/Unreal), estas son las **brechas reales** priorizadas por impacto:

### Prioridad P0 — Esenciales para producir y lanzar un juego completo

| # | Módulo Faltante | Por qué es crítico en producción | Diseño sugerido en EVOL |
| :--- | :--- | :--- | :--- |
| **1** | **Serialización de Escenas y `SceneManager`** | Hoy los niveles se construyen por código Lua o CSV parcial. Un motor comercial guarda/carga escenas completas y prefabs en formato declarativo con transiciones limpias. | `src/engine/scene_manager.lua` + formato `.evol.json` (entidades, componentes, luces, triggers, splatmap) con *fade* y carga asíncrona. |
| **2** | **Sistema de Guardado (`SaveSystem`)** | Indispensable para cualquier RPG/aventura: progreso del jugador, inventario, llaves/cristales, nivel actual y configuración de usuario. | `src/engine/save_system.lua`: ranuras múltiples JSON, versionado de esquema, checksum anti-corrupción y escritura atómica. |
| **3** | **Pathfinding 2D (`NavGrid` / A\*)** | Actualmente los enemigos patrullan waypoints o persiguen en línea recta. Sin A\*, se atascan en muros, esquinas o ríos. | `src/engine/pathfinding.lua`: rejilla de navegación generada automáticamente desde colisiones y agua profunda (`Water:isDeepBlocked`) + suavizado de ruta (*funnel/line-of-sight*). |
| **4** | **Audio Avanzado con Buses y Espacialización 2D** | `audio.lua` sintetiza SFX procedurales con pitch, pero faltan buses independientes (`Master`/`Music`/`SFX`/`Ambient`), *crossfade* musical por bioma/combate y atenuación por distancia 2D. | Ampliar `src/engine/audio.lua` con mezclador por buses, `playMusicCrossfade(track, sec)` y `playSpatial2D(sfx, x, y, listenerX, listenerY)`. |
| **5** | **Input Actions + Mando (Gamepad) + Remapeo** | `Input` soporta teclas fijas y ratón, pero un juego comercial necesita acciones abstractas (`"Attack"`, `"Interact"`, `"Dash"`) con soporte de mando (Xbox/PS/Steam Deck) y remapeo persistente. | `src/engine/input_map.lua`: acciones con múltiples bindings (teclado + ratón + gamepad + *deadzone*) y guardado en configuración. |

### Prioridad P1 — Productividad, Diagnóstico y Distribución

| # | Módulo Faltante | Impacto | Diseño sugerido |
| :--- | :--- | :--- | :--- |
| **6** | **Profiler Visual en Vivo (`F10`)** | Medir en tiempo real cuántos milisegundos consume cada pase (G-Buffer, JFA/SDF, Radiance GI, PostFX, Física, Scripts, Draw Calls y memoria LuaJIT GC). | `src/engine/profiler.lua` con gráficas de marco (*frame graph*) superpuestas. |
| **7** | **Empaquetador de Release (`.exe`)** | Poder exportar un juego terminado de EVOL Engine a un ejecutable Windows x64 autónomo listo para distribuir (con icono propio y sin exponer carpetas de desarrollo). | `tools/build_release.py`: empaqueta `.love` limpio + fusiona `love.exe` + copia DLLs + incrusta icono EVOL. |
| **8** | **Localización (`i18n`) y Sistema de Diálogos** | Soporte multi-idioma (`es`, `en`, ...) mediante tablas clave-valor y diálogos ramificados con elecciones, retratos y eventos disparados en `TriggerZone`. | `src/engine/i18n.lua` + `src/engine/dialogue.lua`. |
| **9** | **Resource / Asset Manager** | Caché centralizada de imágenes, shaders y fuentes con precarga, conteo de referencias y liberación segura al cambiar de nivel. | `src/engine/resource_manager.lua`. |

### Prioridad P2 — Ecosistema y Escala

- **Editor Visual Unificado:** combinar en una sola interfaz de edición el árbol de escena, inspector de propiedades de `GameObject`/`MonoBehaviour`, gizmos de movimiento/rotación, el pincel de terreno (`F8`) y la edición visual de `TriggerZone`.
- **Animación Esquelética 2D (huesos / mallas deformables):** complemento a spritesheets para jefes y personajes complejos.
- **Networking / Multijugador (ENet UDP):** replicación de entidades y estado para cooperativo local/online.

---

## 3. Veredicto General

En **gráficos 2D, iluminación PBR, terreno, atmósfera, scripting C#→Lua y automatización con MCP**, EVOL Engine ya supera ampliamente a un motor indie tradicional y se sitúa a la altura de soluciones comerciales modernas. Completar los **5 módulos P0** (`SceneManager`, `SaveSystem`, `NavGrid A*`, `Audio con Buses/Crossfade` e `InputMap + Gamepad`) junto con el **Profiler (`F10`)** y el **Empaquetador `.exe`** cerrará la brecha para convertirlo en un motor comercial completo de principio a fin.
