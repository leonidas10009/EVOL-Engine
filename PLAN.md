# PLAN — Perfiles y compatibilidades de vistas 2D

## Objetivo

Implementar en EVOL Engine un sistema de perfiles de vista 2D basado en la taxonomía del artículo
«Python Games – Vistas 2D» (Zaragoza Maker Space) y en las necesidades de todo tipo de juegos 2D:

- Vistas planas: `top`, `side` (side-scroller), `topdown`, `aerial` (caso especial de top-down).
- Vistas axonométricas: `isometric`, `dimetric45` (dimétrica 45°), `oblique` (caballera).
- Esquemas de movimiento: `4way`, `8way`, `diagonal45`, `free`, `platformer`, `beatEmUp`, `aerial`.
- Tipos de juego recomendados y matriz de compatibilidad vista ↔ movimiento ↔ tipo de juego ↔ sistemas del motor.
- Proyección, inversa, clave de profundidad y reutilización de sprites entre vistas.
- Laboratorio interactivo/capturable (`--profile=...`) y catálogo imprimible (`--profiles[=md|json]`).

## Criterios de éxito medibles

1. `src/engine/view_profiles.lua` carga en LÖVE sin errores y `ViewProfiles.validate()` devuelve `ok = true`.
2. Catálogo con 7 perfiles, 7 movimientos y 13 tipos de juego; todos los tipos validan que su perfil primario y
   alternativas soportan sus movimientos; cada perfil es primario de al menos un tipo de juego.
3. La matriz de compatibilidad codifica las reglas del artículo: Top-Down admite los movimientos de todas las
   vistas planas (incluido `platformer` de Side-Scroller) más `diagonal45`, `beatEmUp` y la capa aérea.
4. Proyección e inversa coherentes: ida y vuelta en el plano del suelo para las 6 vistas con suelo; cara frontal
   para `side` y `oblique`; `isometric` con tres ejes iguales y `dimetric45` con dos ejes iguales y el vertical distinto.
5. La suite de LÖVE pasa de 65 a 76 pruebas (11 nuevas), todas en verde, incluidas las pruebas nuevas con prefijo
   `View profiles:` y el filtro MCP `View profiles:` devuelve > 0 pruebas correctas.
6. `--profile=PERFIL` (y alias en español) abre el laboratorio de vistas; `--profile-movement=MOV` selecciona el
   movimiento inicial; `--profiles[=md|json]` imprime el catálogo y sale con código 0.
7. El laboratorio dibuja las 7 vistas con HUD activado y desactivado sin errores; los 7 perfiles se capturan en
   `docs/capturas/perfil_*.png` (1280×720) y se revisan visualmente.
8. Documentación actualizada: `docs/ViewProfiles.md`, README, `project_documentation.md`, `development_plan.md`,
   `docs/Reusable2D.md`, `tools/lumen_mcp/integration_catalog.py` y recuentos de pruebas.
9. `check.py` devuelve PASS con: suite completa, filtro `View profiles:`, CLI/catálogo JSON válido, capturas de los
   7 perfiles con PNG válido y no trivial, coherencia de documentación y catálogo MCP.
10. Pasada extra: casos límite de CLI, ciclo de movimientos incompatibles, vuelo/aterrizaje, salto en plataformas,
    limpieza de temporales y nueva ejecución final de `check.py`.

## Supuestos

- El proyecto no era un repositorio Git; se inicializa uno local y se hace una confirmación base antes de tocar código.
- No se modifican los runtimes empaquetados (`tools/love-11.5`, `runtime/onnx`, `love-main`).
- Los identificadores de vista existentes (`side`, `topdown`) se conservan para alinear el catálogo MCP y los módulos actuales.
- El laboratorio usa arte procedural vectorial (sin assets externos), coherente con el resto del motor.
- `--profile` es el perfil de vista 2D; el perfil de calidad sigue siendo `--quality`.

## Pasos

- [ ] 0. Inicializar Git, `.gitignore`, confirmación base y crear `PLAN.md`, `PROGRESS.md`, `check.py`.
- [ ] 1. Implementar `src/engine/view_profiles.lua` (catálogo, proyección, profundidad, compatibilidad, informe).
- [ ] 2. Integrar CLI (`--profile`, `--profile-movement`, `--profiles`, conflictos, ayuda) y `main.lua`.
- [ ] 3. Implementar `src/demo/view_lab.lua` (7 vistas, movimientos, HUD, captura).
- [ ] 4. Añadir 11 pruebas nuevas en `tests/run.lua` y actualizar el catálogo MCP.
- [ ] 5. Generar capturas de los 7 perfiles y revisarlas visualmente; iterar arte/legibilidad.
- [ ] 6. Documentar (`docs/ViewProfiles.md`) y actualizar README, documentación técnica, plan y recuentos.
- [ ] 7. Ejecutar `check.py`, corregir fallos y hacer pasada extra de casos límite y limpieza.
- [ ] 8. Confirmar cambios en Git y entregar informe final con salida final de `check.py`.
