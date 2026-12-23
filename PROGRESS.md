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

## Sesión 23-12-2026 — Renderizado HD-2D PBR, EVOL UI Toolkit, VfxEffek, TerrainBlend y Demo Técnica RPG (`--ruins`)

- **Renderizado PBR estilo Unreal HD-2D:**
  - `src/engine/pbr_maps.lua`: generación automática cacheada de Normal Maps Sobel 3×3 para suelos, muros, props y tiles fusionados.
  - `shaders/light.glsl`: BRDF Cook-Torrance GGX + Fresnel de Schlick + Rim Lighting 2.5D + Subsurface Scattering (SSS) 2D + dispersión atmosférica en 2 capas + haces volumétricos (*in-scattering*).
  - `shaders/postfx_final.glsl`: Tone Mapping **AgX Filmic** con *Punchy Look* + **Tilt-Shift DoF** 2.5D.
  - `src/engine/sdf_jfa.lua` + `shaders/jfa_seed.glsl`, `jfa_step.glsl`, `sdf_ao.glsl`: **Jump Flood Algorithm (JFA)** en GPU para SDF y **DFAO** en tiempo real.
  - `shaders/water_puddle.glsl` y `shaders/portal_vortex.glsl`: charcos húmedos con ondas de lluvia y vórtice polar animado para el Portal Rúnico.
- **Nuevos subsistemas reutilizables del motor:**
  - `src/engine/terrain_blend.lua` + `shaders/terrain_splat.glsl`: *Height-Based Blending* por vecinos y *Terrain Splatting* GLSL pintable.
  - `src/engine/vfx_effek.lua` + `shaders/vfx_ring.glsl`: reproductor de spritesheets de Effekseer + *Ribbons* + anillos shaderizados.
  - `src/engine/ui_toolkit.lua`: GUI en *Retained Mode* estilo Unity UI Toolkit (Flexbox, USS `:hover/:active/:disabled`, 9-Slice, Data Binding, `LayeredBar`, `SkillSlot`).
  - `src/engine/audio.lua`: polifonía segura con `clone()`, pitch jitter y 12 efectos RPG sintetizados.
  - `src/engine/topdown_weather.lua`: transición orgánica de entrada/salida con curva `smoothstep`.
- **Demo técnica RPG `--ruins` (`src/demo/ruins/`):**
  - Nivel 1 de **3072 × 2048** en **6 zonas** con climas automáticos, banners, muros continuos de mazmorra, 7 arquetipos de enemigos con frames separados e IA FSM, 5 habilidades de Linterna Mágica (`1`–`5` con auto-aim), interacciones `[F]`, progresión RPG (XP/niveles) y HUD de fantasía con proporciones 1:1.
- **Pruebas:** suite ampliada a **85 pruebas** (`Ruins`, `TerrainBlend`, `VfxEffek`, `PbrMaps`, `SdfJfa`, `UIToolkit` en verde).
