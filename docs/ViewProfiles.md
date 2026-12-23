# Perfiles de vista 2D — EVOL Engine

> **Repositorio del proyecto:** [github.com/leonidas10009/EVOL-Engine](https://github.com/leonidas10009/EVOL-Engine)
> **Taxonomía de referencia:** «Python Games – Vistas 2D» ([Zaragoza Maker Space](https://zaragozamakerspace.com/leccion/python-games-vistas-2d/))

`src/engine/view_profiles.lua` implementa el catálogo de **perfiles de vista 2D** de EVOL Engine: 7 vistas, 7 esquemas de movimiento, 13 tipos de juego, 8 características y 13 sistemas del motor, con proyección, inversa, profundidad, compatibilidades e informes. El catálogo completo se imprime con `--profiles=md` o `--profiles=json`, y el laboratorio visual de las 7 vistas vive en `src/demo/view_lab.lua`.

| Recurso | Ruta |
| --- | --- |
| Catálogo y matemáticas | [`src/engine/view_profiles.lua`](../src/engine/view_profiles.lua) |
| Laboratorio visual (7 escenas) | [`src/demo/view_lab.lua`](../src/demo/view_lab.lua) |
| CLI (`--profile`, `--profile-movement`, `--profiles`) | [`src/util/cli.lua`](../src/util/cli.lua) |
| Pruebas (`View profiles:`, 11) | [`tests/run.lua`](../tests/run.lua) |
| Verificación reproducible | [`check.py`](../check.py) |
| Catálogo generado | [`ViewProfilesCatalog.md`](ViewProfilesCatalog.md) |

## 1. Taxonomía del artículo

El artículo clasifica las vistas 2D en dos familias:

- **Vistas planas:** `Top` (tablero plano, sin profundidad aparente), `Side-Scroller` (corte lateral con capas de parallax) y `Top-Down` (suelo elevado con profundidad aparente). La vista **Aérea** es un caso especial de Top-Down con una capa aérea y sombra proyectada.
- **Vistas axonométricas:** `Isométrica` (tres ejes iguales, simetrías reutilizables), `Dimétrica 45°` (dos ejes de suelo a 45° y vertical distinto) y `Oblicua` o caballera (cara frontal plana sin deformar curvas).

Reglas que el catálogo codifica:

1. **Top-Down** admite los movimientos de todas las vistas planas (incluido el `platformer` de Side-Scroller) y añade movimiento/orientación diagonal a 45°, el estilo beat 'em up y la capa aérea.
2. En **Top-Down y aéreas**, los espacios cerrados requieren recortar o volver translúcidos los muros delanteros (`wallCutaway`).
3. **Side-Scroller** consigue profundidad con capas de parallax (lejos se mueve menos que el plano de juego).
4. La **isométrica** reutiliza sprites por proporciones iguales; la **caballera** conserva sin deformación la cara frontal (curvas incluidas).
5. Se pueden **mezclar vistas** dentro de un mismo juego (p. ej. Top-Down con escenas aéreas).

## 2. Los 7 perfiles

| ID | Nombre | Familia | Ejes en pantalla (X / Y / Z) | Profundidad | Movimiento por defecto |
| --- | --- | --- | --- | --- | --- |
| `top` | Top | plana | `(1,0)` / `(0,1)` / — | sin orden (capas) | `4way` |
| `side` | Side-Scroller | plana | `(1,0)` / — / `(0,-1)` | capas (parallax) | `platformer` |
| `topdown` | Top-Down | plana | `(1,0)` / `(0,0.62)` / `(0,-1)` | Y del punto de apoyo | `4way` |
| `aerial` | Aérea | plana | `(1,0)` / `(0,0.62)` / `(0,-1)` | Y del punto de apoyo | `aerial` |
| `isometric` | Isométrica | axonométrica | `(cos30,0.5)` / `(-cos30,0.5)` / `(0,-1)` | X + Y + Z | `8way` |
| `dimetric45` | Dimétrica 45° | axonométrica | `(cos45,cos45)` / `(-cos45,cos45)` / `(0,-1.15)` | X + Y + Z | `8way` |
| `oblique` | Oblicua (caballera) | axonométrica | `(1,0)` / `(-0.65,0.45)` / `(0,-1)` | Y con desempate Z | `8way` |

Convenio de mundo: `X` derecha, `Y` profundidad (hacia el fondo), `Z` altura; pantalla `U` derecha y `V` abajo. La proyección es una matriz 2×3 por vista (`project`), y `unprojectGround` / `unprojectFront` invierten en el plano del suelo o en la cara frontal cuando existe.

## 3. Los 7 movimientos

| ID | Nombre | Plano | Salto | Altitud | Vistas que lo admiten |
| --- | --- | --- | --- | --- | --- |
| `4way` | 4 direcciones | suelo | no | no | top, topdown, aerial, isometric, dimetric45, oblique |
| `8way` | 8 direcciones | suelo | no | no | top, topdown, aerial, isometric, dimetric45, oblique |
| `diagonal45` | Diagonal 45° | suelo | no | no | top, topdown, aerial, isometric, dimetric45, oblique |
| `free` | Libre 360° | suelo | no | no | top, topdown, aerial, isometric, dimetric45, oblique |
| `platformer` | Lateral con salto | lateral | sí | no | side, topdown, aerial |
| `beatEmUp` | Lateral con profundidad | suelo | sí | no | topdown, aerial, isometric, dimetric45, oblique |
| `aerial` | Vuelo con altitud | suelo | no | sí | topdown, aerial |

## 4. Matriz de compatibilidad vista ↔ movimiento

| Movimiento | `top` | `side` | `topdown` | `aerial` | `isometric` | `dimetric45` | `oblique` |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| `4way` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `8way` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `diagonal45` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `free` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `platformer` | — | ✓ | ✓ | ✓ | — | — | — |
| `beatEmUp` | — | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `aerial` | — | — | ✓ | ✓ | — | — | — |

La fila completa (34 celdas activas) la genera `--profiles=md`; la versión viva está en [`ViewProfilesCatalog.md`](ViewProfilesCatalog.md).

## 5. Tipos de juego (13)

Cada tipo declara su vista principal, alternativas, movimientos admitidos y ejemplos:

| ID | Vista principal | Alternativas | Movimientos |
| --- | --- | --- | --- |
| `arcade` | `top` | — | 4way |
| `shmup` | `top` | aerial | 8way, free |
| `plataformas` | `side` | — | platformer |
| `rpg-cenital` | `topdown` | — | 4way, 8way, diagonal45 |
| `twin-stick` | `topdown` | top, aerial | 8way, free |
| `beat-em-up` | `topdown` | oblique, aerial | beatEmUp |
| `shooter-aereo` | `aerial` | topdown | aerial, free |
| `estrategia-isometrica` | `isometric` | dimetric45 | 4way, 8way |
| `puzzle-isometrico` | `isometric` | dimetric45, oblique | 4way, 8way |
| `granja-diorama` | `dimetric45` | isometric | 4way, 8way |
| `arcade-dimetrico` | `dimetric45` | isometric | 8way, free |
| `aventura-caballera` | `oblique` | — | 4way, 8way, free |
| `accion-caballera` | `oblique` | topdown | beatEmUp |

Cada perfil es vista principal de al menos un tipo de juego (lo verifica `ViewProfiles.validate()` y `check.py`).

## 6. Características por vista

| Vista | Profundidad | Orden Z | Altura | Parallax | Sombras aéreas | Recorte de muros | Frente 1:1 | Suelo 1:1 |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| `top` | no | no | no | no | no | no | no | sí |
| `side` | no | no | sí | sí | no | no | sí | no |
| `topdown` | sí | sí | sí | no | sí | sí | no | no |
| `aerial` | sí | sí | sí | no | sí | sí | no | no |
| `isometric` | sí | sí | sí | no | no | sí | no | no |
| `dimetric45` | sí | sí | sí | no | no | sí | no | no |
| `oblique` | sí | sí | sí | no | no | sí | sí | no |

## 7. Sistemas del motor compatibles

| Sistema | Vistas | Nota |
| --- | --- | --- |
| `renderer`, `animation`, `physics`, `vfx`, `audio` | las 7 | independientes de la proyección |
| `environment` | top, side, topdown, aerial | adaptador lateral o cenital |
| `weather` | side | lluvia/nieve/niebla sobre superficies laterales |
| `topdown_weather` | top, topdown, aerial | efectos en pantalla |
| `reactive_mist` | side, topdown, aerial | niebla deformable |
| `topdown_depth` | topdown, aerial | pivote de suelo (topdown.lua) |
| `sprite_collider` | top, side, topdown, aerial | colisión por alfa en pantalla |
| `deferred_lighting` | topdown, aerial | pipeline diferido verificado |
| `scene_editor` | side | editores de niveles laterales |

## 8. Reutilización de sprites entre vistas

`spriteCompatibility(desde, hacia)` devuelve `identical`, `front-plane` o `none`:

- **identical** (9 pares): mismo perfil, o misma proyección de ejes. Solo `topdown ↔ aerial` comparten ejes entre perfiles distintos, así que el arte de suelo se reutiliza tal cual.
- **front-plane** (2 pares): `side ↔ oblique`. La cara frontal X/Z es 1:1 en ambas, así que los sprites frontales se reutilizan sin deformar curvas; el arte de profundidad no.
- **none** (38 pares): las proporciones de los ejes cambian; hay que redibujar.

## 9. Laboratorio visual (`src/demo/view_lab.lua`)

`--profile=PERFIL` abre un laboratorio de 1280×720 con una escena procedural por perfil, HUD de direcciones, panel de características y gizmo de ejes. En modo captura (`--screenshot`) congela el tiempo (`--time`/`simTime`) para que la imagen sea reproducible.

| Entrada | Acción |
| --- | --- |
| `←` / `→`, `A` / `D`, `Tab` | Perfil anterior / siguiente (envuelve) |
| `1`–`7` | Saltar directamente al perfil n |
| `↑` / `↓`, `W` / `S`, `M` | Movimiento anterior / siguiente del perfil actual |
| `H` o `F1` | Mostrar u ocultar el HUD |
| `Espacio` o `P` | Pausar / reanudar la animación |
| `R` | Reiniciar el tiempo de simulación |
| `F12` | Captura PNG en modo interactivo |
| `Esc` | Salir |

Si el movimiento elegido no es compatible con el perfil, el laboratorio cae al `defaultMovement` del perfil.

## 10. Línea de comandos

```powershell
$lovec = ".\tools\love-11.5\love-11.5-win64\lovec.exe"

# Laboratorio de una vista (acepta alias en español: --profile=aerea, --profile=isometrica…)
& $lovec . --profile=topdown
& $lovec . --profile=dimetric45 --profile-movement=8way

# Captura reproducible de un perfil
& $lovec . --profile=isometric --screenshot=docs\capturas\perfil_isometric.png --frames=4

# Catálogo completo en Markdown o JSON
& $lovec . --profiles=md
& $lovec . --profiles=json
```

`--profile`, `--profile-movement` y `--profiles` son modos independientes: combinarse con `--test`, `--benchmark`, `--screenshot` u otros modos produce un error de argumentos (código de salida 2). `--profile-movement` requiere `--profile` y debe ser compatible con el perfil.

## 11. API Lua

```lua
local VP = require("src.engine.view_profiles")

VP.resolve("aérea")            -- → "aerial" (alias ES/EN normalizados)
VP.get("isometric").axes       -- ejes de proyección en pantalla
local u, v = VP.project("isometric", 2, 3, 1)   -- mundo → pantalla
local x, y = VP.unprojectGround("topdown", u, v) -- pantalla → suelo
VP.depthKey("isometric", 2, 2, 0)               -- clave de ordenación (painter)
VP.supportsMovement("top", "platformer")        -- → false
VP.movementsFor("topdown")                      -- lista de movimientos
VP.spriteCompatibility("side", "oblique").level -- → "front-plane"
VP.validate().ok                                 -- → true
io.write(VP.report("md"))                        -- catálogo Markdown
```

`list`, `movementsFor`, `viewsForMovement`, `systemsFor` y similares devuelven copias defensivas; consultar un perfil o movimiento inexistente lanza un error con mensaje `Unknown …`.

## 12. Capturas

Las 7 vistas del laboratorio, capturadas a 1280×720:

| Vista | Archivo |
| --- | --- |
| Top | [`perfil_top.png`](capturas/perfil_top.png) |
| Side-Scroller | [`perfil_side.png`](capturas/perfil_side.png) |
| Top-Down | [`perfil_topdown.png`](capturas/perfil_topdown.png) |
| Aérea | [`perfil_aerial.png`](capturas/perfil_aerial.png) |
| Isométrica | [`perfil_isometric.png`](capturas/perfil_isometric.png) |
| Dimétrica 45° | [`perfil_dimetric45.png`](capturas/perfil_dimetric45.png) |
| Oblicua (caballera) | [`perfil_oblique.png`](capturas/perfil_oblique.png) |

Hoja de contacto con las 7: [`perfiles_contacto.png`](capturas/perfiles_contacto.png).

## 13. Verificación

- **Pruebas:** la suite de LÖVE suma **79 pruebas**. De ellas, 11 llevan el prefijo `View profiles:` (catálogo, proyección, profundidad, movimiento, tipos de juego, características, sprites, informes, CLI, laboratorio y puente con topdown.lua); la suite incluye además el posproceso HDR y la reproyección de radiancia. Filtro: `lovec . --test --test-filter="View profiles"`.
- **check.py:** `python check.py` ejecuta la suite completa, el filtro `View profiles:`, los catálogos JSON/MD, la CLI, las capturas PNG (valida chunks, filtros y píxeles), la documentación, el catálogo MCP y el estado de Git. Devuelve PASS/FAIL y un informe en `check_artifacts/check_report.json`.
- **MCP:** la integración `view_profiles` está registrada en `tools/lumen_mcp/integration_catalog.py` con el filtro `View profiles:`; se valida con `validate_engine_integration`. Ver [MCP.md](MCP.md).
