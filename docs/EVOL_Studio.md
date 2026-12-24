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

## 1. Vista General del IDE (5 Paneles Redimensionables)

![EVOL Studio IDE — Vista principal con Gizmos y 5 paneles](capturas/evol_studio_ide.png)

- **Barra superior (2 filas):**
  - **Menús desplegables:** **`Archivo v`** (`Guardar Ctrl+S`, `Cargar`, `Perfiles de Vista 2D...`, `Layout`, `Salir F10`), **`Editar v`** (`Deshacer Ctrl+Z`, `Rehacer Ctrl+Y`, `Duplicar Ctrl+D`, `Eliminar Supr`, `Restaurar Layout`), **`GameObject v`** (`Luz 2D`, `Sprite/Prop`, `Trigger Zone`, `Enfocar`, `Alinear a rejilla`), **`Ventana v`**, **`Ayuda v`** (`Atajos F1`) y **`Buscar (Ctrl+K)`** (*Quick Search* sobre comandos, paneles, objetos y assets).
  - **Barra de herramientas:** toggles **`Pivot / Center`**, **`Local / Global`**, **`Snap:32`** + **`Grid+`** (`8/16/32/64 px`), controles centrados **Play (`▶`) · Pausa (`⏸`) · Stop (`■`) · Paso (`⏭`)** con **tinte visual de Play Mode + snapshot/restore automático** al pulsar Stop, y selector **`Layout: Def / Wide`**.
  - **Layout flexible:** divisores (**splitters**) arrastrables entre todos los paneles con persistencia JSON y maximizado instantáneo de cualquier panel con **`Shift + Space`**.
- **Panel izquierdo (`Hierarchy`):** buscador en tiempo real (por nombre o tipo `t:light`, `t:enemy`, `t:prop`), botón **`+ Crear`**, controles por fila de **Ojo** (`O`/`-` visibilidad) y **Candado** (`L`/`.` bloqueo de selección), multiselección (`Ctrl+Clic`), renombrado inline (`F2`), menú contextual (clic derecho), sangría padre-hijo (`└`) e instancias de **Prefab (`[P]`)**.
- **Viewport central (`# Scene | Game | Animator | Shader Graph | Sprite Editor`):**
  - **`# Scene`:** 7 herramientas vectoriales (`Q/W/E/R/T/F8/Nodos`), selección por caja (**Marquee / Box Select**), **Snapping** a rejilla y `15°` (`Ctrl`), menú contextual (clic derecho rápido), píldora de coordenadas del cursor + grid y **Paleta Visual de Terreno PBR (6 capas)** al activar `F8`.
  - **`Game`:** selector de relación de aspecto (`Free Aspect`, `16:9 720p`, `16:9 1080p`, `4:3`, `Pixel 2x`) con *letterboxing*, **`MaxPlay`**, **`Mute`** de audio y overlay **`Stats`** (FPS, ms p95, Draw Calls, Sprites, Luces y VRAM).
  - **`Animator`:** grafo de estados en vivo + **Animation Timeline (Dopesheet)** integrada en la parte inferior con reproducción, control de FPS, keyframes y edición de *Frame Events*.
- **Panel derecho (`Inspector | Escenas | Asistente`):**
  - **`Inspector`:** botón **`Lock`** para fijar el objetivo inspeccionado, cabecera de **multi-edición** (`Alinear a rejilla`), barra de **Prefabs (`.prefab.json`)** con detección de *Overrides* (`Revert` / `Apply All` / `+ Instanciar`), campos numéricos **`NumberField`** en `Transform` con escritura por teclado + expresiones aritméticas (`128+32`, `512/2`) + `Tab` y *drag-scrubbing* (`Shift` rápido / `Alt` fino), **Color Picker** RGB/Hex en luces 2D, menú de componente (`:`) con `Reset`, `Copiar` y `Pegar valores`, y **`+ Add Component`**.
  - **`Escenas`** y **`Asistente`**: gestión de orden de inicio (`evol.project.json`) y accesos MCP (34 integraciones).
- **Dock inferior (`Project | Console | Profiler`):**
  - **`Project`:** navegación dinámica por subcarpetas con **breadcrumbs clicables**, buscador, filtros por tipo (`Todo`, `PNG`, `Lua`, `C#`, `GLSL`), vistas `Lista / Grid / Grd`, refresco (`Ctrl+R`), **Drag & Drop directo a `# Scene`** e importación de archivos arrastrados desde Windows (`evol.filedropped`).
  - **`Console`:** **`Collapse`** (agrupa mensajes repetidos con insignia `xN`), **`ClearOnPlay`**, **`ErrorPause`**, contadores por nivel, buscador y panel inferior de detalle/stack trace al seleccionar una fila.
  - **`Profiler`:** gráfica de tiempos por fotograma, p95, Draw Calls y VRAM.

### Arquitectura Modular (`src/engine/studio/`)

| Módulo | Responsabilidad |
| :--- | :--- |
| `theme.lua` | Paleta Dark Pro, tinte Play Mode y cursores del sistema |
| `widgets.lua` | Evaluador aritmético (`evalExpr`), `TextFocus`, `ContextMenu` y `Toast` |
| `history.lua` | Pila unificada de `Undo / Redo` (`Ctrl+Z` / `Ctrl+Y`) |
| `layout.lua` | Splitters arrastrables, `Shift+Space` y persistencia JSON |
| `selection.lua` | Multiselección, Ojo/Candado, Marquee Select, Snap y filtro `t:tipo` |
| `color_picker.lua` | Selector visual RGB/Hex y presets de color |
| `quick_search.lua` | Paleta global `Quick Search (Ctrl+K)` |
| `game_view.lua` | Aspectos, *letterboxing*, `MaxPlay`, `Mute` y overlay `Stats` |
| `console_panel.lua` | `Collapse`, `ClearOnPlay`, `ErrorPause`, buscador y Stack Trace |
| `prefabs.lua` | Prefabs `.prefab.json`, *Overrides*, `Revert` y `Apply All` |
| `terrain_palette.lua` | Paleta visual de 6 capas PBR para Terreno (`F8`) |
| `animation_timeline.lua` | Dopesheet de fotogramas, FPS y *Frame Events* |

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
| **`F1`** | Abrir / cerrar Hoja de Atajos de Teclado |
| **`F10`** | Abrir / cerrar EVOL Studio (avisa si hay cambios sin guardar `*`) |
| **`Ctrl + K`** | Abrir **Quick Search** (objetos, comandos, paneles y assets) |
| **`Ctrl + Z` / `Ctrl + Y`** | Deshacer / Rehacer (`Command Stack` global; también `Ctrl+Shift+Z`) |
| **`Ctrl + D` / `Supr`** | Duplicar / Eliminar objeto seleccionado |
| **`Ctrl + P` / `Ctrl + S`** | Alternar Play–Stop / Guardar rápido |
| **`Ctrl + R`** | Refrescar archivos en `Project Browser` |
| **`Shift + Space`** | Maximizar / restaurar el panel bajo el cursor |
| **`Q` / `W` / `E` / `R` / `T`** | Mano / Mover / Rotar / Escalar / RectTool 2D |
| **`F` / `F2`** | Enfocar selección (*Frame Selected*) / Renombrar inline |
| **`Ctrl + Arrastrar`** | Snapping temporal a rejilla y ángulo (`15°`) en `# Scene` |
| **`Ctrl + Clic`** | Multiselección en `Hierarchy` y `# Scene` |
| **Arrastrar en vacío (`# Scene`)** | Selección por caja (*Marquee / Box Select*) |
| **Clic Derecho (rápido / arrastrar)** | Menú contextual en `Hierarchy` y `# Scene` / Pan de cámara al arrastrar |
| **Rueda del ratón** | Zoom al cursor en `# Scene` / `Sprite Editor`; scroll en paneles |
| **`Alt + Clic`** | Ciclar selección entre sprites superpuestos |
| **Arrastrar PNG desde `Project` o Windows** | Colocar directo en `# Scene` / importar archivo (`filedropped`) |
