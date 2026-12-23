# Integración de las mejoras de `motor_gfx` en EVOL Engine

Revisión del prototipo externo `motor_gfx` y de su encaje en el pipeline de
EVOL Engine (Lumen 2D, LÖVE 11.5), con las decisiones tomadas y el detalle de lo
integrado. El objetivo es incorporar las mejoras de imagen que aportan valor sin
romper la arquitectura diferida 2-D, las estadísticas del `Renderer`, las vistas
de depuración ni el soporte de respaldo sin HDR.

## 1. Qué aporta el prototipo

`motor_gfx` es un renderizador 2-D diferido autocontenido con:

| Área | Implementación del prototipo |
| --- | --- |
| G-buffer | MRT de 4 canvas (albedo, normales, emisivo y oclusor) con `love_Canvases` en GLSL 3. |
| Luces y sombras | Mapa 1-D de 720 × 1 por luz, con 192 pasos de rayo por luz para oclusión y sombra proyectada. |
| Escena HDR | Acumulación en `rgba16f` con composición propia. |
| Iluminación global | Radiance cascades con *jump flooding*, reproyección del historial, rebote y recogida consciente de normales desde el G-buffer. |
| Bloom | Pirámide de 6 niveles: reducción de 13 tomas y ampliación con tienda 3 × 3. |
| Posproceso | Buffer de distorsión en pantalla, aberración cromática radial, exposición, ACES, LUT 3-D procedural en tira 1024 × 32, viñeta `smoothstep` y grano de película. |
| API | `gfx.newMaterial`, `gfx.newLight`, `gfx.beginScene/draw/endScene`, ajustes globales en `gfx.settings`. |

## 2. Qué ya tenía EVOL Engine

| Área | Estado previo en EVOL Engine | Archivos |
| --- | --- | --- |
| G-buffer | Tres pasadas separadas (albedo, normales, emisión) con `SpriteBatch` reutilizados, orden por profundidad y emisión aditiva; pase opcional de dueños de sprites. | `src/engine/deferred.lua`, `src/engine/renderer.lua` |
| Luces y sombras | Acumulación aditiva HDR (`rgba16f`, respaldo `rgba8`), sombras analíticas de segmento contra cajas, hasta 12 oclusores cercanos por luz, altura de sprites, PCSS-lite y exclusión del oclusor propio. | `src/engine/deferred.lua`, `shaders/light.glsl` |
| Radiancia indirecta | `radiance_cascades.lua` con campo de distancias por *jump flooding*, emisores explícitos, rebote y canvas HDR; reinicio del historial al mover la cámara. | `src/engine/radiance_cascades.lua`, `src/engine/renderer.lua` |
| Bloom | Un solo nivel a media resolución: extracción con umbral fijo 0,65, dos pasadas de desenfoque separable y suma antes del tone mapping. | `src/engine/deferred.lua`, `shaders/bloom.glsl` |
| Presentación | Un único pase `combine.glsl`: albedo × (ambiente + luz + radiancia) + emisión, viñeta lineal, ACES y gamma; vistas de depuración integradas. | `shaders/combine.glsl` |
| HDR | Canvas `light` en `rgba16f` con detección por `pcall` y respaldo RGBA8 (`allowHDR = false`). | `src/engine/deferred.lua` |
| Depuración | `debugMode` 0–4 salta el postproceso y muestra albedo, normales, luz acumulada o emisión. | `shaders/combine.glsl` |

## 3. Matriz de decisión

| Mejora del prototipo | Decisión | Motivo |
| --- | --- | --- |
| Bloom multinivel con umbral de rodilla suave | **Adoptado y adaptado** | Es una mejora directa sobre el bloom de un nivel y conserva el significado de `frame.bloom` (suma normalizada por el número de niveles). |
| LUT 3-D procedural en tira 1024 × 32 | **Adoptado** | Permite *color grading* reproducible sin texturas 3-D; `Deferred.makeLUT(fn)` genera la tira y el pase final interpola entre cortes de azul. |
| Distorsión en espacio de pantalla | **Adoptado** | Útil para ondas de choque y calor; se integra como `frame.distortion` y buffer `renderDistortion(camera, draw)` con desplazamientos en píxeles (r, g). |
| Aberración cromática radial, viñeta `smoothstep` y grano de película | **Adoptado y parametrizado** | Son uniforms del pase final (`aberration`, `vignette`, `grain`); la viñeta pasa a curva suave y el grano usa `frame.time` para ser reproducible. |
| Escena lineal HDR separada de la presentación | **Adoptado** | El nuevo canvas `scene` (`scene_hdr.glsl`) es la entrada del bloom y del pase final; mantiene la fórmula de iluminación existente y permite depuración sin cambios. |
| Reproyección del historial de radiancia | **Adoptado** | Se aplica en `renderRadiance` y en el shader de preparación de `radiance_cascades`: corrige desplazamiento, zoom y vibración de cámara, y solo reinicia el historial ante saltos grandes (> 4× zoom o fuera de pantalla). |
| Reescribir el renderizador con MRT de 4 canvas | **Rechazado** | Obligaría a rehacer la agrupación por lotes, el orden por profundidad, la emisión aditiva, el pase de dueños y las sombras de sprites. LÖVE 11.5 sí admite MRT con `love_Canvases` en GLSL 3 (`multicanvas >= 4`), pero el coste de integración no compensa: el G-buffer actual cubre las mismas necesidades y conserva las vistas de depuración y las pruebas. |
| Mapas de sombras 1-D de 720 × 192 pasos por luz | **Rechazado** | Las sombras analíticas actuales cubren oclusores fuera de pantalla, alturas parciales, focos y oclusión por dueño con mucho menos coste por luz que 192 pasos por píxel de mapa. |
| Iluminación global automática desde emisión/oclusor del G-buffer | **Rechazado por ahora** | El buffer de emisión incluye halos y VFX aditivos que no representan superficies radiantes físicas, y no existe máscara de oclusores en el G-buffer. La base de radiancia actual usa emisores y muros explícitos, más controlables. Queda como ampliación futura acoplar emisores del G-buffer y una recogida consciente de normales. |
| API `gfx.*` y sustitución del pipeline | **No adoptada** | EVOL Engine mantiene su API (`Deferred`, `Renderer`, `frame.*`) y sus pruebas; las mejoras se han incorporado como módulos y opciones compatibles. |

## 4. Arquitectura integrada

```text
G-buffer (diffuse, normal, emission)
        │
        ▼
renderLights ──► light (rgba16f/ rgba8)
        │
        ├──► renderRadiance (radiance cascades, 192×128) ──► luz indirecta
        ▼
composeScene (scene_hdr.glsl) ──► scene (rgba16f / rgba8, lineal HDR)
        │
        ├──► renderDistortion(opcional) ──► distort (desplazamientos en píxeles)
        ▼
renderBloom (postfx_down.glsl / postfx_up.glsl) ──► pirámide de 6 mips
        │
        ▼
present (postfx_final.glsl)
  distorsión → aberración radial → bloom aditivo normalizado → exposición
  → ACES → gamma → LUT 3-D → viñeta smoothstep → grano
```

Con `frame.debugMode > 0` no se ejecuta `composeScene`, `renderBloom` devuelve
`nil`, no se prepara distorsión y `present` usa la ruta clásica de
`combine.glsl`, de modo que las cinco vistas de diagnóstico siguen intactas.

### Archivos nuevos

| Archivo | Función |
| --- | --- |
| `src/engine/postfx.lua` | Módulo de posproceso: pirámide de bloom, LUT procedural, buffer de distorsión y pase final. |
| `shaders/scene_hdr.glsl` | Composición de la escena en espacio lineal HDR sobre el canvas `scene`. |
| `shaders/postfx_down.glsl` | Reducción de 13 tomas con umbral y rodilla suave en la primera pasada. |
| `shaders/postfx_up.glsl` | Ampliación con filtro tienda 3 × 3, acumulada con mezcla aditiva. |
| `shaders/postfx_final.glsl` | Pase final: distorsión, aberración, bloom, exposición, ACES, LUT, viñeta y grano. |

### Archivos modificados

| Archivo | Cambio |
| --- | --- |
| `shaders/deferred.lua` | Carga también `scene_hdr.glsl`. |
| `src/engine/deferred.lua` | Canvas `scene`, `composeScene`, `renderBloom` sobre la pirámide, `renderDistortion`, `present` con `PostFX`, `setLUT`, `makeLUT`, `release`; libera los canvas anteriores al redimensionar y propaga el respaldo LDR. |
| `src/engine/renderer.lua` | Compone la escena antes del bloom, admite `frame.distortion`, contabiliza el pase de composición y reproyecta el historial de radiancia con posición, zoom y vibración. |
| `src/engine/radiance_cascades.lua` | Uniforme `reproyectar` y muestreo del historial en la posición anterior; contador `historyResets` para las pruebas. |
| `src/demo/world.lua` | Valores de acabado (`vignette = 0.30` con curva suave, `grain = 0.018`, `aberration = 0.5`, `bloomThreshold = 0.65`, `bloomSoftness = 0.2`) y `frame.time` sincronizado para grano reproducible. |
| `tests/run.lua` | Tres pruebas nuevas: LUT y bloom multinivel; composición con LUT, distorsión y vistas de depuración; reproyección del historial de radiancia. |
| `shaders/bloom.glsl` | Se conserva como referencia histórica; el pipeline ya no lo carga. |

## 5. Uso

El renderizador de la demo ya aplica el acabado con los valores de `world.lua`.
Para controlarlo desde una escena o una integración propia, se pasan campos en
`frame`:

| Campo | Efecto | Valor por defecto |
| --- | --- | --- |
| `bloom` | Intensidad del bloom aditivo (0 lo desactiva). | `0` en la demo base; `0.55` en `--lighting` |
| `bloomLevels` | Niveles de la pirámide (1–6). | `6` |
| `bloomThreshold` / `bloomSoftness` | Umbral y rodilla suave de la extracción. | `0.65` / `0.2` |
| `lut`, `lutMix` | Imagen LUT y mezcla [0, 1]. | `nil` / `1` |
| `grain` | Amplitud del grano de película. | `0.018` en la demo |
| `aberration` | Intensidad de la aberración radial. | `0.5` en la demo |
| `vignette` | Intensidad de la viñeta `smoothstep`. | `0.30` en la demo |
| `distortion` | Función que dibuja desplazamientos en píxeles (r = x, g = y) con mezcla aditiva. | `nil` |
| `time` | Semilla temporal del grano (se reduce módulo 64). | `love.timer.getTime()` |
| `exposure` | Exposición antes de ACES. | `1.15` en la demo |

Ejemplo de LUT propia:

```lua
local Deferred = require("src.engine.deferred")
local lut = Deferred.makeLUT(function(r, g, b)
  -- r, g, b en [0, 1]; devuelve el color graduado.
  return r * 1.04, g * 1.02, b * 0.96
end)
world:getFrame().lut = lut
world:getFrame().lutMix = 0.8
```

La LUT pertenece a quien la crea: `PostFX` no la libera. También se puede fijar
una LUT global con `app.renderer.deferred:setLUT(lut, mezcla)`.

Ejemplo de distorsión (el callback se dibuja con la transformación de cámara
activa; `r` y `g` son desplazamientos en píxeles):

```lua
world:getFrame().distortion = function()
  love.graphics.setColor(8, 0, 0, 1) -- 8 píxeles hacia la derecha
  love.graphics.rectangle("fill", player.x - 40, player.y - 40, 80, 80)
end
```

En el prototipo, la distorsión se dibujaba con texturas `rgba16f`; en EVOL
Engine los desplazamientos grandes (> 1 px) requieren el pipeline HDR
(`deferred.hdr == true`). Con el respaldo RGBA8 el buffer de distorsión se
satura a 1 px por canal, igual que cualquier canvas de 8 bits.

### Compatibilidad y respaldo

- `Deferred.new(w, h, { allowHDR = false })` mantiene el respaldo RGBA8 en la
  luz, la escena, los mips de bloom y la distorsión. Si no se puede crear el
  canvas `scene` HDR, se degrada a RGBA8 y `deferred.hdr` pasa a `false`.
- Si fallan los shaders del posproceso, `Deferred` conserva la ruta clásica de
  `combine.glsl`.
- Si falla la creación de la pirámide, `renderBloom` devuelve `nil, 0, 0` y el
  resto de la composición sigue funcionando.
- `debugMode > 0` ignora por completo el posproceso.
- Al redimensionar se liberan los canvas anteriores y se reconstruyen los de
  `PostFX`; `Deferred:release()` libera canvas, shaders y recursos gráficos.
- `frame.bloom` conserva su semántica aditiva: el bloom acumulado de la
  pirámide se divide por el número de niveles antes de multiplicarse por la
  intensidad, de modo que `0.55` sigue siendo una suma moderada como antes.

## 6. Relación con `docs/PostProcessing.md`

El documento de trabajo previo `docs/PostProcessing.md` describe un plan en tres
niveles (auto-exposición, presets e inspector F5, dios-haces, TAA/SSAO) y se ha
dejado intacto. Esta integración cubre la base del posproceso que faltaba
(escena HDR, bloom multinivel, LUT, aberración, viñeta suave, grano y distorsión)
y la reproyección de radiancia del prototipo; siguen pendientes de ese plan:

- auto-exposición con adaptación temporal y lectura de luminancia;
- presets, inspector F5, persistencia y `--postfx=NOMBRE`;
- *god rays*, TAA y SSAO.

Dos afirmaciones de `docs/PostProcessing.md` quedan corregidas por esta
documentación: LÖVE 11.5 sí admite MRT con `love_Canvases` en GLSL 3, y
`src/engine/postfx.lua` ya existe (con una arquitectura distinta de la descrita
allí). La explicación de por qué no se adopta el MRT está en la matriz de
decisión.

## 7. Verificación

```powershell
# Pruebas nuevas de posproceso y reproyección de radiancia
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test --test-filter="PostFX"
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test --test-filter="Radiance cascades"

# Suite completa (79 pruebas en un árbol limpio)
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test

# Capturas de la demo base y de iluminación avanzada
.\tools\love-11.5\love-11.5-win64\lovec.exe . --screenshot=base.png --hud=0 --frames=20
.\tools\love-11.5\love-11.5-win64\lovec.exe . --lighting --screenshot=lighting.png --hud=0 --frames=25
```

Pruebas añadidas:

1. **PostFX: LUT procedural y bloom multinivel con umbral suave** — comprueba el
   tamaño y los canales de la LUT 1024 × 32, los 6 niveles (11 pases) de la
   pirámide, que una escena bajo el umbral no genera bloom y que una escena
   brillante sí lo hace.
2. **PostFX: composición con LUT, distorsión y vistas de depuración** — comprueba
   la composición neutra, el teñido por LUT, que `debugMode = 1` ignora la LUT y
   que la distorsión desplaza un píxel.
3. **Radiance cascades: la reproyección conserva el historial al mover la
   cámara** — comprueba que mover la cámara unos píxeles no reinicia el
   historial y que un salto grande sí lo hace.
