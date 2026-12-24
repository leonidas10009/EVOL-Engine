# EVOL Studio IDE

**EVOL Studio** es el entorno de desarrollo visual integrado dentro de **EVOL Engine** (`src/engine/studio_ui.lua`), diseñado con una distribución acoplada de 5 paneles y controles de edición en vivo.

```powershell
# Abrir EVOL Studio sobre la escena principal (arranca en Modo Edición detenido)
.\tools\love-11.5\love-11.5-win64\lovec.exe . --ruins --studio

# Abrir directamente el Sprite Editor o la Galería de Perfiles
.\tools\love-11.5\love-11.5-win64\lovec.exe . --ruins --sprite-editor
.\tools\love-11.5\love-11.5-win64\lovec.exe . --ruins --profiles-ui
```

---

## 1. Vista General del IDE (5 Paneles)

![EVOL Studio IDE — Vista principal con Gizmos y 5 paneles](capturas/evol_studio_ide.png)

- **Barra superior**: menú desplegable **`Archivo v`** (`Guardar Ctrl+S`, `Cargar`, `Perfiles de Vista 2D...`, `Layout`, `Salir F10`), toggles **`Pivot / Center`** y **`Local / Global`**, controles centrados **Play (`▶`) · Pausa (`⏸`) · Stop (`■`) · Paso (`⏭`)** y selector **`Layout: Default / Wide`**.
- **Panel izquierdo (`Hierarchy`)**: botón **`+ Crear`** (`Luz 2D`, `Sprite / Prop`, `Trigger Zone 2D`), lista con scroll de niveles, **`MainCamera`**, jugador, luces, enemigos y props.
- **Viewport central (`# Scene | Game | Shader Graph | Sprite Editor`)**:
  - **7 herramientas con iconos vectoriales y tooltips**: **Mano (`Q`)**, **Mover (`W`)**, **Rotar (`E`)**, **Escalar (`R`)**, **RectTool 2D (`T`)**, **Pintar Terreno (`F8`)** y **Shader Graph**.
  - **7 iconos de visibilidad en la cabecera**: **Luces 2D**, **Colliders 2D**, **Rejilla (`Grid`)**, **Triggers**, **G-Buffer (`F2`)**, **Iluminación GI (`F7`)** y **Terreno (`F8`)**.
  - **Iconos de Gizmos en escena**: Sol (Luz 2D), Cámara de cine (`MainCamera`), Altavoz (`AudioSource2D`), Estrella (`ParticleEmitter2D`) y Rombo (`TriggerZone2D`).
- **Panel derecho (`Inspector | Escenas | Asistente`)**:
  - **`Inspector`** (con scroll y *drag-scrubbing* sobre `X`/`Y`): `Tag`, `Layer`, `Transform`, componentes plegables y reordenables (`^ / v / x`), botón **`+ Add Component`** (`Collider2D`, `Light2D`, `AudioSource2D`, `ParticleEmitter2D`, `TriggerZone2D`, `Script`) y ajustes globales de PBR/Audio.
  - **`Escenas`**: orden de inicio de escenas (`#0, #1, #2…`), activar/desactivar y guardado en `evol.project.json`.
  - **`Asistente`**: accesos rápidos del ecosistema MCP (34 integraciones).
- **Dock inferior**: **`Project`** (miniaturas PNG reales con **Drag & Drop directo a `# Scene`**) | **`Console`** (filtros `Todo/Info/Warn/Error` y `Limpiar`) y **`Animator`** (grafo de estados en vivo + vista previa de clips) | **`Profiler`** (FPS, ms p95, VRAM).

---

## 2. EVOL Sprite Editor & Atlas (`sprites-estudio-atlas` v1)

![EVOL Sprite Editor — Corte por silueta, 8 tiradores y colliders 2D](capturas/evol_sprite_editor.png)

- **Auto-Slice por Silueta** (componentes conexos + `mergeGap` + `Fit to Content`) y **Slice por Cuadrícula** portados a LuaJIT en `src/engine/sprite_atlas.lua` y `src/engine/sprite_editor.lua`.
- **8 tiradores interactivos siempre activos** tanto en el **Recorte** (ámbar) como en el **Collider 2D** (verde, `Box` o `Círculo`) + **cruz de Pivote** (cian) + botón **`ZoomS`** para enfocar el sprite seleccionado.
- **Ajuste manual píxel a píxel** en el `Inspector` (`-4 / - / + / +4` para `X, Y, W, H, PX, PY, CX, CY, CW, CH`), preset **`Auto-Alfa`**, **`Clip -> Anim`** y exportación a **`.atlas.json`**.

---

## 3. Galería Visual de Perfiles de Vista 2D y Proyectos Plantilla

![Galería Visual de los 7 Perfiles de Visualización 2D](capturas/evol_profiles_gallery.png)

Incluye los **7 perfiles oficiales** (`Top`, `Side-Scroller`, `Top-Down`, `Aérea`, `Isométrica`, `Dimétrica 45°`, `Oblicua`) con capturas reales, apertura en vivo dentro de `# Scene`, generación de proyectos ejecutables en `projects/` (`evol.project.json`, `scenes/main.evol.json`, `scripts/PlayerController.lua`) y prueba en vivo de menús **`evol.Canvas`**.

---

## 4. Atajos de Teclado y Ratón

| Entrada | Acción en EVOL Studio |
| :--- | :--- |
| **`F10`** | Abrir / cerrar EVOL Studio (avisa si hay cambios sin guardar `*`) |
| **Botón Derecho / Central + Arrastrar** | Navegar libremente por la cámara en `# Scene` (Pan) |
| **Rueda del ratón** | Zoom en `# Scene` / `Sprite Editor`; scroll en `Hierarchy`, `Inspector` y `Project` |
| **`Q` / `W` / `E` / `R` / `T`** | Mano / Mover / Rotar / Escalar / RectTool 2D |
| **`F`** | Centrar cámara en el objeto seleccionado (*Frame Selected*) |
| **`Alt + Clic`** | Ciclar selección entre sprites superpuestos |
| **`Supr` (`Delete`)** | Eliminar sprite, prop o luz seleccionada |
| **`Ctrl + S` / `Ctrl + Z`** | Guardar rápido / Deshacer último movimiento |
| **Arrastrar PNG desde `Project`** | Drag & Drop directo al escenario `# Scene` |
