# PROGRESS — Perfiles y compatibilidades de vistas 2D

Registro de intentos, resultados y lecciones. Se relee al inicio de cada iteración junto con `PLAN.md`.

## Línea base (antes de cambios)

- `lovec.exe . --test`: **65 correctas, 0 fallidas** (2497.5 ms).
- No había repositorio Git en la carpeta del proyecto.
- `tests/run.lua` es UTF-8 sin BOM con CRLF; las herramientas de consola muestran algunos acentos como `�`, pero el archivo es UTF-8 válido.
- El artículo de referencia define: vistas planas (Side-Scroller, Top, Top-Down), vista aérea como caso especial de Top-Down,
  y axonométricas (Isométrica, Dimétrica 45°, Oblicua/Caballera). Top-Down admite movimientos de cualquiera de las vistas
  planas y añade movimiento/orientación diagonal a 45°. Los espacios cerrados en Top-Down requieren ocultar/recortar muros.
  Side-Scroller consigue profundidad con capas de parallax. La isométrica reutiliza sprites por proporciones iguales;
  la caballera conserva sin deformación la cara frontal (curvas incluidas). Se pueden mezclar vistas.

## Iteraciones

- **It. 1–3:** `src/engine/view_profiles.lua` (1134 líneas) con catálogo, alias ES/EN, proyección, inversa,
  profundidad, compatibilidad de sprites, validación e informes MD/JSON. Depurado con pruebas de ida y vuelta.
- **It. 4–5:** CLI (`--profile=PERFIL`, `--profile-movement`, `--profiles=md|json`), conflictos y códigos 0/1/2/3;
  integración en `main.lua` y `src/util/cli.lua`.
- **It. 6–7:** `src/demo/view_lab.lua` (803 líneas): 7 escenas procedurales, HUD, panel, captura determinista.
- **It. 8–9:** 11 pruebas `View profiles:` en `tests/run.lua` (suite 76/0); catálogo MCP `view_profiles` y `docs/MCP.md`.
- **It. 10–12:** capturas de los 7 perfiles (1280×720, `CAPTURA_OK`), hoja de contacto 2600×744 y capturas extra
  (HUD on/off, alias `aérea`). `check.py` (verificador reproducible, sólo stdlib) creado y ajustado.
- **It. 13–15:** documentación: `docs/ViewProfiles.md`, `docs/ViewProfilesCatalog.md` (sincronizado con `--profiles=md`),
  README, `project_documentation.md`, `development_plan.md`, `docs/Reusable2D.md`, `PLAN.md` y este `PROGRESS.md`.

## Cierre

- Suite de LÖVE: **76 correctas, 0 fallidas** (11 con prefijo `View profiles:`); filtro MCP en verde.
- `check.py` ejecuta la verificación completa (archivos, suite, filtro, catálogos JSON/MD, CLI, capturas PNG,
  documentación, catálogo MCP y Git) y termina con resultado **PASS**.
- Repositorio publicado en <https://github.com/leonidas10009/EVOL-Engine> (rama `main`), con runtimes pesados
  excluidos por `.gitignore`.
- Comandos clave: `.\tools\love-11.5\love-11.5-win64\lovec.exe . --test`,
  `.\tools\love-11.5\love-11.5-win64\lovec.exe . --test --test-filter="View profiles"`,
  `.\tools\love-11.5\love-11.5-win64\lovec.exe . --profiles=json` y `.\.venv-mcp\Scripts\python.exe check.py`.

## En curso — Posproceso estilo Unreal (Nivel 1)

- Revisión del pipeline de presentación y plan de mejora gráfica en 3 niveles documentados en
  `docs/PostProcessing.md`. El **Nivel 1** (auto-exposición, color grading, grano / aberración
  cromática / viñeta mejorada, presets e inspector F5) queda **diseñado pero aún no implementado**:
  los archivos `src/engine/postfx.lua` y `shaders/postfx_luma.glsl` / `postfx_grade.glsl` se crearán
  en la siguiente sesión, con su integración en `deferred.lua`, `renderer.lua`, `app.lua`, `cli.lua` y `hud.lua`.
- Sin cambios de código por ahora: la suite sigue en **76 pruebas** y `check.py` en **PASS**; al añadir
  pruebas habrá que actualizar `EXPECTED_TESTS` y los *needles* `"76"` de `check_docs` en `check.py`.
