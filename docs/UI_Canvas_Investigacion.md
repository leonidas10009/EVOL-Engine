# Investigación: Sistema de UI, Canvas, Menús e Interacción para EVOL Engine

Este documento analiza la arquitectura estándar de sistemas de interfaz de usuario de motores comerciales (modelo **Canvas + RectTransform + EventSystem** de Unity UGUI y el modelo **Retained Mode / Flexbox** de UI Toolkit / Godot Control) y define el diseño concreto para implementarlo de forma nativa en **EVOL Engine** (`evol.UI` / `evol.Canvas`), aprovechando la base existente en `src/engine/ui_toolkit.lua`.

---

## 1. Arquitectura de 6 Capas (Modelo Canvas Comercial)

Un sistema de menús y HUD profesional separa responsabilidades en 6 piezas claras:

| Capa | Equivalente en Unity UGUI / Godot | Responsabilidad en EVOL Engine |
| :--- | :--- | :--- |
| **1. Canvas** | `Canvas` / `CanvasLayer` | Contenedor raíz de la UI. Define el modo de renderizado (`ScreenSpaceOverlay`, `ScreenSpaceCamera`, `WorldSpace`) y el orden de profundidad (`sortingOrder`). |
| **2. CanvasScaler** | `CanvasScaler` / Stretch Mode | Adapta la UI a cualquier resolución (720p, 1080p, 1440p, Ultrawide) usando una resolución de referencia (`1280×720` o `1920×1080`) y un factor `matchWidthOrHeight` (`0..1`). |
| **3. RectTransform** | `RectTransform` / Anchors | Reemplaza `(x, y)` absolutos por **Anclajes** (`anchorMin`, `anchorMax`), **Pivote** (`pivotX`, `pivotY`), **Posición anclada** y **Tamaño** (`width`, `height`), con presets rápidos (`TopLeft`, `Center`, `Stretch`, `BottomCenter`, etc.). |
| **4. EventSystem + Raycaster** | `EventSystem` + `GraphicRaycaster` | Gestor único de entrada UI: detecta qué elemento está bajo el puntero (`hover`, `press`, `drag`, `scroll`), gestiona el **foco de teclado y mando (Gamepad)** y bloquea el paso de clics al mundo del juego (`IsPointerOverUI()`). |
| **5. Selectable & Navigation** | `Selectable` / Focus Neighbors | Clase base de todo control interactivo. Maneja estados (`Normal`, `Highlighted`, `Pressed`, `Selected`, `Disabled`), transiciones visuales (`ColorTint`, `SpriteSwap`, `ScalePulse`) y navegación automática o explícita (`Up/Down/Left/Right`, `Tab`, `Submit`, `Cancel`). |
| **6. Layout Groups** | `Horizontal/Vertical/GridLayoutGroup` | Organizan automáticamente los hijos en filas, columnas o cuadrículas con `padding`, `spacing` y `alignment`, sin calcular píxeles a mano (complementando el Flexbox de `ui_toolkit.lua`). |

---

## 2. Catálogo Completo de Elementos Interactivos y Visuales

### A. Elementos de Presentación y Contenedores
- **`Panel` / `Image`**: fondo sólido, degradado o **9-Slice (9-Patch)** para marcos ornamentales sin deformar esquinas (ya soportado en `ui_toolkit.lua`).
- **`Text` / `RichText`**: alineación, ajuste de línea (`wrap`), sombra/borde y soporte para claves de localización `evol.I18n`.
- **`ProgressBar` / `RadialFill`**: barras de vida, maná, experiencia, carga de escena y enfriamiento radial de habilidades.
- **`Mask` / `RectMask2D`**: recorte de hijos mediante `evol.graphics.setScissor` para barras, avatares y listas desplazables.

### B. Elementos Interactivos (`Selectable`)
1. **`Button`**: clic izquierdo / `Submit` (`Enter`/`Space`/Botón A), estados visuales, icono opcional y sonido de *hover/click* conectado al bus `sfx` de `evol.Audio`.
2. **`Toggle` (Checkbox / Switch)**: estado booleano `isOn`, callback `onValueChanged(bool)` y soporte de `ToggleGroup` (radio buttons mutuamente excluyentes, ej. dificultad o modo de ventana).
3. **`Slider`**: valor continuo `min..max`, paso discreto opcional (`wholeNumbers`), arrastre suave con ratón o flechas/D-Pad (ideal para Volumen Master/Música/SFX, Brillo HDR, Sensibilidad).
4. **`Dropdown` (Desplegable)**: lista emergente en capa superior para seleccionar resolución, calidad gráfica (`baja/media/alta`), idioma (`es/en`) o dispositivo de audio.
5. **`InputField` (Campo de Texto)**: edición con `evol.textinput`, cursor parpadeante, selección, `placeholder`, límite de caracteres y validación (numérico, alfanumérico, contraseña).
6. **`ScrollView` + `Scrollbar`**: contenedor con máscara `setScissor`, desplazamiento con rueda del ratón, arrastre de barra e inercia suave para inventarios, misiones, listas de partidas guardadas y créditos.
7. **`TabView` / `ModalDialog`**: pestañas de opciones (`Gráficos | Audio | Controles`) y ventanas modales que bloquean el fondo (`Confirmar Salir`, `Sobrescribir Partida`).

---

## 3. Qué Tiene Ya EVOL Engine vs. Qué Falta

| Capacidad | Estado actual en EVOL Engine | Archivo |
| :--- | :--- | :--- |
| Flexbox (`row`/`column`, `gap`, `padding`, `%`) | ✅ Implementado | `src/engine/ui_toolkit.lua` |
| 9-Slice (9-Patch) y Data Binding reactivo | ✅ Implementado | `src/engine/ui_toolkit.lua` |
| Barras multicapa y Slots de habilidad | ✅ Implementado | `src/engine/ui_toolkit.lua` |
| `Canvas` + `CanvasScaler` (Overlay / WorldSpace) | ⏳ Pendiente (Fase 1) | `src/engine/ui_canvas.lua` |
| `RectTransform` con `Anchors` + `Pivot` | ⏳ Pendiente (Fase 1) | `src/engine/ui_canvas.lua` |
| `EventSystem` + Navegación Teclado/Mando | ⏳ Pendiente (Fase 1) | `src/engine/ui_canvas.lua` |
| `Toggle`, `Slider`, `Dropdown`, `InputField`, `ScrollView` | ⏳ Pendiente (Fase 2) | `src/engine/ui_widgets.lua` |
| Editor visual de Canvas/Menús en **EVOL Studio** | ⏳ Pendiente (Fase 3) | `src/engine/studio_ui.lua` |

---

## 4. Diseño Propuesto de API (`evol.Canvas`)

```lua
local evol = require("src.engine.evol")

local canvas = evol.Canvas.new({
  renderMode = "ScreenSpaceOverlay",
  referenceResolution = { 1280, 720 },
  matchWidthOrHeight = 0.5,
})

local menu = canvas:addPanel({
  anchor = "Center",
  size = { 360, 320 },
  layout = "Vertical",
  spacing = 12,
  padding = 20,
})

menu:addLabel({ text = "THE LAST LANTERN", fontSize = 24, align = "center" })
menu:addButton({ text = "Jugar", onClick = function() scenes:startFirstScene() end })
menu:addSlider({ label = "Volumen", min = 0, max = 1, value = 0.8, onChanged = function(v) audio:setBusVolume("master", v) end })
menu:addToggle({ label = "Pantalla completa", value = false, onChanged = function(on) evol.window.setFullscreen(on) end })
menu:addDropdown({ label = "Calidad", options = { "Baja", "Media", "Alta" }, index = 3 })
menu:addButton({ text = "Salir", onClick = function() evol.event.quit(0) end })
```

---

## 5. Hoja de Ruta Recomendada (3 Fases)

1. **Fase 1 — Núcleo `Canvas` + `RectTransform` + `EventSystem`** (`src/engine/ui_canvas.lua`):
   - `CanvasScaler` (`ScaleWithScreenSize`), `Anchors`/`Pivot`, `GraphicRaycaster` con `isPointerOverUI()`, y navegación completa por **ratón + teclado (`Tab`/Flechas/`Enter`/`Esc`) + mando (D-Pad/A/B)**.
2. **Fase 2 — Librería de Controles Interactivos** (`Button`, `Toggle`, `Slider`, `Dropdown`, `InputField`, `ScrollView`, `Modal`) + plantilla lista de **Menú Principal y Menú de Pausa** conectada a `SceneManager` (`startFirstScene`), `Audio` y `SaveSystem`.
3. **Fase 3 — Editor Visual de UI en EVOL Studio**:
   - Arrastrar controles desde una paleta al `Canvas`, ajustar `Anchors` visualmente y guardar el menú como `.ui.json`.
