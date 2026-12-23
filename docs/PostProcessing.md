# Posproceso estilo Unreal adaptado a 2-D

Este documento describe la revisión del pipeline de presentación del motor y el
plan de mejora gráfica en tres niveles.

> **Estado (22-dic-2026):** revisión completada y plan documentado. El
> **Nivel 1** está *diseñado* abajo pero **aún no implementado**: los archivos
> `src/engine/postfx.lua`, `shaders/postfx_luma.glsl` y `shaders/postfx_grade.glsl`
> todavía no existen. La sección «Nivel 1» describe la arquitectura acordada para
> implementarlo en la siguiente sesión.

## Revisión del pipeline actual

`Renderer:render()` orquesta: culling → agrupación por capa/material → G-buffer
(difusa, normales, emisión) → luces acumulativas HDR con sombras PCSS-lite →
bloom opcional (`frame.bloom`) → `Deferred:present()`.

`present()` compone en un solo pase a pantalla (`shaders/combine.glsl`):
`albedo × (ambiente + luz + radiancia) + emisión × intensidad + bloom`, viñeta
lineal (`1 − dot(q,q)·u_vignette`), exposición **fija** (`frame.exposure`, 1,15 en
la demo), tone mapping ACES (Narkowicz) y gamma 2,2. Ramas de depuración (F2):
final/albedo/normales/luz/emisión.

Limitaciones detectadas frente a un pipeline estilo Unreal:

| Falta | Impacto |
| --- | --- |
| Auto-exposición (adaptación de pupila) | Escenas oscuras/iluminadas no se equivalan; exposición manual por frame |
| Color grading (contraste, saturación, temperatura) | Imagen plana, sin "look" por preset |
| Grano de film, aberración cromática, viñeta con curva | Falta acabado cinematográfico |
| Bloom multi-escala, god rays | Halo de un solo nivel, 5 taps |
| TAA, SSAO, supersampling | Bordes dentados y sin oclusión de contacto |

Restricciones de LÖVE 11.5: sin compute shaders, sin MRT, sin texturas 3-D
(LUT 2-D o grading procedural), sin MSAA en canvases (AA solo por supersampling).

## Plan de mejora (3 niveles)

### Nivel 1 — Posproceso base (diseñado, pendiente de implementar)
Cadena de pases a pantalla completa tras la composición:

1. **Auto-exposición**: pase de luminancia a canvas pequeño (64×36) con
   codificación log (rango −10…+6 stops), lectura CPU con `canvas:newImageData()`
   y adaptación temporal (velocidades distintas subiendo/bajando, sesgo EV,
   límites min/max). En modo captura/benchmark el `dt` se fija a 1/60 para que
   las capturas sean deterministas.
2. **Color grading** procedural (espacio pseudo-lineal): contraste, saturación,
   temperatura (cálido/frío), tinte (magenta/verde) y gamma.
3. **Acabado**: viñeta mejorada (curva suave con `smoothstep` + potencia, en
   vez del falloff lineal anterior), aberración cromática radial (desplazamiento
   R/B proporcional a la distancia al centro) y grano de film animado por
   `u_time`.

Arquitectura:

- `src/engine/postfx.lua`: parámetros (DEFAULTS/FIELDS), presets, persistencia,
  estado de adaptación y método `measure(deferred, opts)` que devuelve la
  exposición adaptada; además el inspector (dibujo + teclas) siguiendo el patrón
  de `src/demo/lighting.lua`.
- `shaders/postfx_luma.glsl`: luminancia log de `albedo×(ambiente+luz)+emisión`.
- `shaders/postfx_grade.glsl`: pase final a pantalla (CA + grading + viñeta + grano).
- `Deferred:present()` pasa a ser cadena: combine → canvas interno → grading →
  pantalla. Con `debugMode > 0` se salta el posproceso (las vistas de depuración
  se dibujan como antes).

Presets (ciclan con `[` / `]` o `--postfx=NOMBRE`):

| Preset | Descripción |
| --- | --- |
| `neutral` | Valores por defecto: exposición automática suave, grano/CA sutiles |
| `cine` | Contraste y saturación altas, viñeta marcada, CA sutil, grano medio |
| `noche` | Exposición más alta, temperatura fría, viñeta fuerte, grano alto |
| `retro` | Saturación baja, tinte cálido, viñeta fuerte, grano muy alto, CA media |

Ajustes e inspector (demo base y demo de iluminación, tecla **F5**):

| Entrada | Acción |
| --- | --- |
| F5 | Abre/cierra el inspector de posproceso |
| ↑ / ↓ | Selecciona un parámetro |
| ← / → | Ajusta el valor (con límites) |
| Retroceso | Restaura el valor seleccionado |
| `[` / `]` | Preset anterior / siguiente |
| S | Guarda los ajustes (solo con el inspector abierto) |

Persistencia con doble buffer por revisión, como la de iluminación:
`LUMEN_POSTFX 1 <rev>` + filas `scene <clave> <valor>` + `END`, en
`postfx-scene-0.txt` / `postfx-scene-1.txt` (directorio de guardado de LÖVE,
identidad `lumen2d`).

CLI: `--postfx=NOMBRE` aplica un preset al iniciar (útil para capturas
reproducibles de verificación).

### Nivel 2 — Bloom multi-escala + god rays
- Cadena de downsample/upsample en 3–4 resolución (umbbral blando tipo
  carrot/soft-knee en vez del 0,65 hardcodeado de `shaders/bloom.glsl`).
- God rays por radial blur desde la posición de la luz más brillante.
- Parámetros de posproceso: `bloomThreshold`, `bloomSoftness`, `godRays`.

### Nivel 3 — TAA, SSAO y supersampling
- TAA con jitter de cámara y history canvas (requiere canvas rgba16f y
  reproyección por profundidad 2-D aproximada).
- SSAO barato desde el canvas de normales + profundidad de sprite.
- Supersampling 1,5×/2× como opción de calidad (sin MSAA en LÖVE).

## Verificación (pendiente con la implementación del Nivel 1)

Al implementar el Nivel 1, la verificación será:

```powershell
.\tools\love-11.5\love-11.5-win64\lovec.exe . --test          # suite completa
.\tools\love-11.5\love-11.5-win64\lovec.exe . --postfx=cine --screenshot=cine.png --hud=0
python check.py                                                 # flujo completo
```

Se añadirán pruebas en `tests/run.lua` para presets/límites, decode/guardado,
adaptación de exposición (escena clara vs. oscura) y que el render con posproceso
mantiene las estadísticas; al subir el número de pruebas hay que actualizar
`EXPECTED_TESTS` y los *needles* `"76"` de `check_docs` en `check.py`. Las
capturas de `check.py` usan `--profile` (view_lab), que no pasa por el Renderer,
y permanecen intactas.

## Notas de diseño confirmadas (para retomar)

- Solo `src/app.lua` usa `Renderer`; la demo base y la de iluminación comparten
  `present()`. Los demos `--profile`/view_lab, plataformas y radiance tienen rutas
  propias y no se ven afectados.
- `Canvas:newImageData()` existe en LÖVE 11.5 (verificado con probe), necesario
  para la lectura CPU de la luminancia.
- F5 está libre en la demo base (en main.lua solo se usa para el editor del
  plataformas). `[`, `]`, `g`, `w` también libres.
- La exposición actual es fija (`frame.exposure = 1.15` en `world.lua`); el bloom
  solo se activa con `frame.bloom > 0` (la demo base no lo define).
- El posproceso debe respetar `debugMode` (F2): con `debugMode > 0` se salta la
  cadena y se dibuja como ahora.