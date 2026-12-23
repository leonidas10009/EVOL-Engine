# Iluminación 2‑D diferida — EVOL Engine

Este documento describe el pipeline de iluminación diferida de EVOL Engine sobre LÖVE 11.5 (OpenGL y GLSL 3). La configuración base usa tres buffers de geometría (albedo, normales y emisión), un buffer de luz HDR y un canvas de escena lineal HDR, ambos con respaldo RGBA8, y una cadena de posproceso antes de presentar en pantalla. La revisión del prototipo externo y las decisiones de integración están en [`docs/Integracion_MotorGfx.md`](Integracion_MotorGfx.md).

## 1. Archivos implicados

| Archivo | Responsabilidad |
| --- | --- |
| `src/engine/deferred.lua` | Pipeline diferido: creación/redimensionado de *canvas*, G-buffer, acumulación de luces, composición de la escena lineal, bloom, distorsión y presentación final. |
| `src/engine/postfx.lua` | Posproceso HDR: pirámide de bloom multinivel, LUT procedural 1024 × 32, buffer de distorsión y pase final. |
| `shaders/deferred.lua` | Cargador de los shaders (`shaders/light.glsl`, `shaders/combine.glsl` y `shaders/scene_hdr.glsl`). No contiene la lógica del pipeline. |
| `shaders/light.glsl` | Shader de luz puntual 2‑D con normal map, atenuación y especular Blinn‑Phong. |
| `shaders/scene_hdr.glsl` | Composición de la escena en espacio lineal HDR: `diffuse * (ambiente + luz + radiancia) + emisión`. |
| `shaders/postfx_down.glsl`, `postfx_up.glsl`, `postfx_final.glsl` | Reducción y ampliación del bloom, y pase final (distorsión, aberración radial, exposición, ACES, LUT, viñeta y grano). |
| `shaders/combine.glsl` | Presentación clásica y vistas de depuración: tone mapping ACES, gamma, viñeta lineal y selección de buffers. |
| `src/engine/renderer.lua` | Culling por cámara, agrupación por capa y material, SpriteBatch, selección de luces visibles, orquestación del posproceso y estadísticas. |
| `src/engine/radiance_cascades.lua` | Radiancia indirecta con campo de distancias y reproyección del historial. |
| `src/engine/scene.lua` | Rejilla espacial de la escena para culling y consultas de colisión circular. |
| `src/engine/materials.lua` | Materiales (albedo, normal map, emisión) y *quads* reutilizables. |
| `src/engine/camera.lua` | Cámara ortográfica con zoom, límites, seguimiento y vibración. |
| `src/demo/world.lua` | Escena «EVOL Engine»: composición, luces, colisiones, animación y parámetros de iluminación y acabado. |
| `src/demo/textures.lua` y `src/demo/art/*.lua` | Generación procedural de todos los materiales de la demo. |
| `tests/run.lua` | Pruebas automatizadas (incluye pipeline, posproceso, renderer, mundo y radiancia). |

## 2. Las pasadas del frame

Cada frame se renderiza en este orden:

| # | Pasada | Destino | Formato | Mezcla / clear | Contenido |
| --- | --- | --- | --- | --- | --- |
| 1a | Geometría — albedo | `diffuse` | `rgba8` | `alpha`; clear `(0.015, 0.018, 0.028, 1)` | Suelo + sprites visibles (albedo). |
| 1b | Geometría — normales | `normal` | `rgba8` | `alpha`; clear `(0.5, 0.5, 1.0, 1)` | Suelo y sprites con cobertura del albedo. Las normales giran con el sprite. |
| 1c | Geometría — emisión | `emission` | `rgba8` | Alfa premultiplicada para sprites y aditiva para halos y VFX; clear `(0, 0, 0, 0)` | Emisión ordenada según la profundidad de la escena. |
| 2 | Luces | `light` | `rgba16f` (HDR) o `rgba8` (respaldo) | `add` premultiplicado; clear `(0, 0, 0, 0)` | Un quad por luz visible con `light.glsl`. |
| 3 | Escena lineal | `scene` | `rgba16f` (HDR) o `rgba8` (respaldo) | `replace`; un quad | `scene_hdr.glsl`: `diffuse * (ambiente + luz + radiancia) + emisión` en espacio lineal, sin tone mapping. |
| 4 | Posproceso | Pantalla | ventana | `replace`; un quad | `postfx.lua`: bloom multinivel, distorsión, aberración radial, exposición, ACES, LUT, viñeta `smoothstep` y grano. |

Con `debugMode > 0` se omiten las pasadas 3 y 4: `combine.glsl` dibuja directamente la vista de depuración solicitada.

Detalles importantes:

- **Emisión y cobertura.** Las superficies opacas cubren la emisión situada detrás de ellas. Los halos y partículas aditivos mantienen su transparencia. Un material como el brasero puede extender la llama fuera de la silueta de su base.
- **HDR con respaldo**: al crear los *canvas* de luz y de escena se intenta `rgba16f`. Si el controlador no lo admite, se usa `rgba8` y `deferred.hdr = false`. El HUD y los informes muestran `HDR rgba16f` o `LDR rgba8`. En respaldo LDR el buffer de distorsión también es de 8 bits, por lo que los desplazamientos quedan limitados a 1 píxel por canal.
- **Modo avanzado**. Añade identificación del sprite visible para las sombras, la pirámide de bloom de hasta 6 niveles sobre `scene` y el buffer de distorsión. [Guía de iluminación avanzada](AdvancedLighting.md) · [Integración de `motor_gfx`](Integracion_MotorGfx.md)
- **Resize**: `Deferred:resize(w, h)` recrea los cinco *canvas* y los recursos de `PostFX` al tamaño de la ventana, y libera los anteriores. Si el tamaño no cambia, no hace nada.
- **Estado gráfico**: cada pasada envuelve su trabajo en `love.graphics.push("all")` / `pop("all")` para no contaminar el estado del HUD.

### 2.1 Orden de dibujo dentro de la geometría

`Renderer:render(scene, camera, frame)`:

1. Calcula los límites visibles con `camera:getVisibleBounds(180)` (180 unidades de margen para que no desaparezcan sprites cuyo ancla está fuera de pantalla).
2. Obtiene las entidades visibles con `scene:collectVisible(bounds, self.visible)`.
3. En la escena cenital ordena por plano, pivote vertical e ID. Los sprites del mismo material pueden compartir lote cuando ello conserva el orden de los que se solapan. Las escenas que usan el modo por capas se agrupan por capa y material.
4. Dibuja el suelo (`frame.floor`) si existe y, después, cada grupo con su `SpriteBatch` en cada pasada del G-buffer.
5. Selecciona las luces cuyo círculo de influencia intersecta el rectángulo visible (sin margen) y las acumula en `light`.
6. Compone la escena lineal, ejecuta el bloom y la distorsión si procede y presenta en pantalla con los parámetros de `frame`.

El HUD se dibuja después, fuera del pipeline, con el estado gráfico restaurado.

## 3. Shader de luz (`shaders/light.glsl`)

Cada luz visible se dibuja como un rectángulo centrado en la luz de lado `2 * radius`, en coordenadas de mundo. El shader reconstruye la posición de mundo de cada píxel a partir de `pixcoord` (píxel del *canvas*):

```glsl
vec2 worldPos = pixcoord / u_zoom + u_camOrigin;
vec2 toLight  = u_lightPos - worldPos;
```

`u_camOrigin` es la posición de mundo que corresponde al píxel `(0, 0)` del *canvas* y la calcula `Deferred:renderLights` en cada frame:

```lua
u_camOrigin = {
  camera.x - (viewportWidth  * 0.5 + camera._shakeX) / zoom,
  camera.y - (viewportHeight * 0.5 + camera._shakeY) / zoom,
}
```

> **Trampa de LÖVE 11.5:** no se debe usar `localPosition` en el shader de luz. Con `love.graphics.rectangle("fill")` los vértices de la primitiva se transforman en CPU antes del shader, por lo que `localPosition` ya llega en coordenadas de pantalla y la iluminación queda mal alineada. `pixcoord` es fiable tanto en el *canvas* de normales como en el de luz.

Pasos del shader:

1. **Atenuación radial**: `t = clamp(1 - dist / radius, 0, 1)`; caída suave `smoothstep(t)` elevada a `1.25` (`t²(3 - 2t)`, luego `pow(..., 1.25)`). Fuera del radio el fragmento devuelve `vec4(0)`.
2. **Normal**: muestrea `u_normalTex` en `pixcoord / u_normalSize`, decodifica `xyz * 2 - 1` y normaliza forzando `n.z >= 0.05`.
3. **Vector hacia la luz**: `L = normalize(vec3(toLight, max(u_lightHeight, 0.05) * radius))`. La altura evita que superficies planas (`n = (0,0,1)`) queden negras vistas desde arriba.
4. **Difuso**: `ndl = min(max(dot(n, L), 0) / max(L.z, 0.001), 1.0)`.
5. **Especular Blinn‑Phong**: `H = normalize(L + V)` con `V = (0,0,1)`; `spec = pow(max(dot(n, H), 0), specPower) * specular * smoothstep(0, 0.25, ndl)`.
6. **Color**: `toLinear(color) * intensidad * (ndl + spec) * atenuacion`, con `toLinear(c) = c^2.2`.

Uniformes de `light.glsl`:

| Uniform | Tipo | Significado |
| --- | --- | --- |
| `u_normalTex` | `Image` | *canvas* de normales. |
| `u_normalSize` | `vec2` | Tamaño en píxeles del *canvas* de normales. |
| `u_lightPos` | `vec2` | Posición de la luz en coordenadas de mundo. |
| `u_lightColor` | `vec3` | Color RGB (0–1) de la luz. |
| `u_lightIntensity` | `float` | Intensidad (puede variar con el parpadeo). |
| `u_lightRadius` | `float` | Radio de influencia en unidades de mundo. |
| `u_lightSpec` | `vec2` | `x` = intensidad especular; `y` = exponente. |
| `u_lightHeight` | `float` | Altura de la luz como fracción del radio. |
| `u_camOrigin` | `vec2` | Mundo en el píxel `(0,0)` del *canvas*. |
| `u_zoom` | `float` | Zoom de la cámara. |

## 4. Composición y posproceso

La presentación final tiene dos etapas.

### 4.1 Escena lineal (`shaders/scene_hdr.glsl`)

Para cada píxel del *canvas* de escena (`uv = pixcoord / u_canvasSize`):

```glsl
vec3 lit = toLinear(diffuse) * (u_ambient + light + radiance * u_radianceStrength);
lit += toLinear(emission) * u_emissionIntensity;
return vec4(max(lit, 0.0), 1.0);
```

El resultado se guarda en `scene` (`rgba16f` o respaldo `rgba8`) sin tone mapping. Es la entrada común de la pirámide de bloom y del pase final.

### 4.2 Pase final (`shaders/postfx_final.glsl`)

`src/engine/postfx.lua` aplica, en orden: desplazamiento por el buffer de distorsión, aberración cromática radial, bloom HDR aditivo normalizado por el número de niveles, exposición, tone mapping ACES de Narkowicz (2015), gamma, LUT 3-D opcional, viñeta `smoothstep` y grano de película. El pase final escribe directamente en pantalla (o en `target`).

`shaders/combine.glsl` se conserva para las vistas de depuración (`u_debugMode > 0`) y como respaldo si no se pudo cargar el posproceso; en ese caso dibuja `diffuse * (ambiente + luz) + emisión` con viñeta lineal, ACES y gamma.

### Vistas de depuración

| `--view` / tecla F2 | `debugMode` | Qué muestra |
| --- | --- | --- |
| `final` / `0` | 0 | Composición final con posproceso (bloom, ACES, LUT y acabado). |
| `albedo` / `1` | 1 | Buffer de albedo (sin iluminar). |
| `normal` / `normales` / `2` | 2 | Buffer de normales tal cual. |
| `luz` / `light` / `3` | 3 | Buffer de luz acumulada, con tone mapping suave (`light * 0.85`). |
| `emision` / `emission` / `4` | 4 | Buffer de emisión. |

En la demo, `F2` recorre las cinco vistas en orden y `--view` permite fijar una para capturas.

## 5. Parámetros de iluminación de la demo

Definidos en `src/demo/world.lua` (`self.frame`):

| Parámetro | Valor | Efecto |
| --- | --- | --- |
| `ambient` | `{0.055, 0.075, 0.14}` | Luz ambiental azulada nocturna (espacio lineal). |
| `exposure` | `1.15` | Exposición antes del tone mapping. |
| `emissionIntensity` | `2.2` | Multiplicador de la emisión (cristales, runas, braseros, jugador…). |
| `vignette` | `0.30` | Viñeta con curva `smoothstep` (equivale a la viñeta lineal 0.58 anterior). |
| `grain` | `0.018` | Amplitud del grano de película; usa `time` como semilla. |
| `aberration` | `0.5` | Intensidad de la aberración cromática radial. |
| `bloomThreshold` / `bloomSoftness` | `0.65` / `0.2` | Umbral y rodilla suave de la extracción de bloom. |
| `bloom` | `0` (`0.55` en `--lighting`) | Intensidad del bloom aditivo multinivel; `0` lo desactiva. |
| `lut` / `lutMix` | `nil` / `1` | LUT opcional (por ejemplo de `Deferred.makeLUT`) y su mezcla. |
| `distortion` | `nil` | Función que dibuja desplazamientos en píxeles sobre el buffer de distorsión. |
| `debugMode` | `0` | Vista final por defecto. |

Los parámetros de posproceso (`PostFX`) se detallan en [`docs/Integracion_MotorGfx.md`](Integracion_MotorGfx.md).

### Luces de la escena (10 en total)

| Nombre | Tipo | Posición base (x, y) | Radio | Color | Intensidad base | Notas |
| --- | --- | --- | ---: | --- | ---: | --- |
| `brasa_1` | brasero | (700, 456) | 470 | cálido `(1.0, 0.62, 0.32)` | 0.92 | parpadeo 7 %, altura 0.62, especular 0.5 / 26. |
| `brasa_2` | brasero | (1620, 396) | 470 | cálido | 0.92 | ídem. |
| `brasa_3` | brasero | (1890, 999) | 470 | cálido | 0.92 | ídem. |
| `brasa_4` | brasero | (820, 1061) | 470 | cálido | 0.92 | ídem. |
| `cristal_cian` | cristal | (1230, 367) | 360 | cian `(0.36, 0.82, 1.0)` | 0.95 | parpadeo 4.5 %, altura 0.5, especular 0.95 / 42. |
| `cristal_violeta` | cristal | (2060, 712) | 350 | violeta `(0.72, 0.50, 1.0)` | 0.90 | ídem. |
| `cristal_esmeralda` | cristal | (480, 952) | 350 | esmeralda `(0.42, 1.0, 0.68)` | 0.86 | ídem. |
| `farol` | farol del jugador | sigue al jugador (+21.5 × escala en x) | 340 | `(1.0, 0.78, 0.46)` | 0.86 | parpadeo 5.5 %, altura 0.4, especular 0.38 / 22. |
| `orbe_1` | orbe | órbita al jugador | 230 | `(1.0, 0.80, 0.42)` | 0.50 | luz del orbe 1; sigue su posición; intensidad con oscilación 6 %. |
| `orbe_2` | orbe | órbita al jugador | 230 | `(0.48, 0.84, 1.0)` | 0.50 | luz del orbe 2. |

Las posiciones de braseros y cristales son la posición de la **luz** (no la base del sprite). En `World:update` se aplican:

- **Braseros**: oscilación pequeña de posición + parpadeo de intensidad compuesto por tres senos.
- **Cristales**: oscilación suave de posición + parpadeo de intensidad.
- **Farol**: acompaña al jugador con un ligero balanceo; su luz es la que ilumina el entorno inmediato.
- **Orbes**: orbitan al jugador con elipses y bobbing; su luz y su emisión pulsan suavemente.

### Luz de barrido

Se alterna con `L` en la demo o se activa al arrancar con `--sweep`. Está desactivada por defecto. La luz de barrido recorre la vista junto con su halo. Al activarla, la escena pasa de 644 a 645 sprites y de 10 a 11 luces.

## 6. Culling, agrupación y SpriteBatch

### 6.1 Rejilla espacial (`src/engine/scene.lua`)

- El mundo mide `2400 × 1500` y usa celdas de `200 × 200`.
- Las entidades estáticas se insertan en todas las celdas que cubre su `boundRadius` (y su círculo de colisión desplazado). Las dinámicas (jugador y orbes) se guardan aparte en `dynamics`.
- `collectVisible(bounds, out)` reutiliza una tabla y marca cada entidad con un sello (`_stamp`) para no duplicar entidades que ocupan varias celdas.
- `queryCircle(x, y, r, out)` devuelve los sólidos cuyo círculo de colisión (con `collisionOffsetY`) intersecta la consulta; también deduplica.

### 6.2 Lotes y draw calls

- En profundidad cenital los grupos son tramos de materiales compatibles con el orden de los sprites.
- Clave de lote: `d:<layer>:<material.id>` para albedo, `n:...` para normales y `e:...` para emisión. Los `SpriteBatch` se cachean entre frames y se reutilizan; se redimensionan dinámicamente si hace falta.
- Estadísticas por frame (`renderer.stats`):

| Campo | Significado |
| --- | --- |
| `totalSprites`, `visibleSprites` | Entidades en escena y entidades tras el culling. |
| `totalLights`, `visibleLights` | Luces totales y luces cuyo radio toca la vista. |
| `groups` | Grupos de renderizado después de ordenar los sprites. |
| `batches` | `SpriteBatch` dibujados en el G-buffer y, si está activa, en la pasada de identificación de sprites. |
| `drawCalls` | Suelo (1–2) + lotes del G-buffer + luces visibles + composición final. |

Ejemplo histórico con la vista en el *spawn* a 1280×720, antes de introducir el orden por profundidad: **369 / 644 sprites visibles**, **28 SpriteBatch**, **41 draw calls**, **10 / 10 luces**.

### 6.3 Selección de luces

Una luz es visible si su círculo (`l.x, l.y, l.radius`) intersecta el rectángulo visible de la cámara sin margen. Esto descarta luces fuera de pantalla cuyo radio no alcanza la vista y evita dibujar quads innecesarios.

## 7. Materiales, capas y arte procedural

`Materials.new(opts)` crea un material con:

- `texture` (obligatoria): albedo.
- `normal` (opcional): normal map; se dibuja en la pasada de normales.
- `emission` (opcional): mapa de emisión; se dibuja en la pasada de emisión si la entidad tiene `emissionColor`.
- `width`, `height`: tamaño lógico del quad (por defecto, el de la textura).
- `order`: desempate dentro de la misma capa.
- `wrap`: `"repeat"` para el suelo.
- Quads precalculados: `quad`, `normalQuad`, `emissionQuad`; `Materials.tiledQuad(material, w, h)` para el suelo.

Materiales de la demo (13): `ground`, `tree`, `bush`, `rock`, `tuft`, `crate`, `pillar`, `runePillar`, `crystal`, `brazier`, `player`, `wisp`, `glow`.

Todos se generan por código en `src/demo/art/`:

- `procgen.lua`: ruido, generación de píxeles y utilidades de normal maps.
- `terrain.lua`: suelo de piedra, árbol, arbusto, roca y matujo.
- `objects.lua`: caja, pilar y pilar rúnico.
- `magic.lua`: cristal, brasero, jugador, orbe y halo (`glow`).

El suelo es un mosaico (`tiledQuad`) de `4448 × 3548` unidades que cubre el mundo con margen. No hay archivos de imagen externos para el arte de la demo.

Capas usadas en la demo:

| Capa | Contenido |
| ---: | --- |
| 1 | Halos `glow` (braseros, racimos y resplandor central). |
| 2 | Árboles, arbustos y rocas. |
| 3 | Cajas, pilares, pilares rúnicos, cristales, braseros, jugador y orbes. |
| 4 | Matujos de hierba en primer plano. |

## 8. Escena de la demo

- Tamaño del mundo: `2400 × 1500`. Punto de aparición: `(1230, 820)`.
- Composición (**644 sprites**): 70 árboles, 128 arbustos, 116 rocas, 236 matujos, 22 cajas, 7 pilares, 12 pilares rúnicos (6 del anillo central + 6 dispersos), 4 braseros, 38 cristales (3 racimos de 4 + 26 sueltos), 8 halos, 1 jugador y 2 orbes.
- Anillo central de 6 pilares rúnicos alrededor de `(1230, 800)` con radio 250 y una zona de exclusión de radio 320 para el resto de *props*.
- Colisiones propias: círculos sólidos con desplazamiento `collisionOffsetY`; el jugador tiene radio 13 y se resuelve con dos iteraciones de empuje. El [laboratorio de física](Physics.md) usa Box2D y se ejecuta por separado de esta escena.
- Cámara: sigue al jugador con suavizado (`followSpeed = 4.8`), zoom `0.6–1.8` con anclaje al cursor, límites del mundo y vibración opcional.

## 9. Cómo extender el pipeline

### Añadir una luz

```lua
table.insert(world.lights, {
  name = "mi_luz", kind = "custom",        -- "lantern", "brazier", "crystal" o "wisp" para animaciones
  x = 500, y = 400,                         -- posición en mundo
  radius = 300, color = { 0.6, 0.8, 1.0 },
  intensity = 0.8, height = 0.5,
  specular = 0.4, specPower = 24,
  flicker = 0.05, fSpeed = 6.0, phase = 0.0,
  baseIntensity = 0.8, baseX = 500, baseY = 400, -- los usa World:update
})
```

### Añadir una entidad

```lua
scene:add({
  material = mats.miMaterial, x = 800, y = 600,
  layer = 3, scale = 1, rotation = 0,
  emissionColor = { 1.0, 0.6, 0.3, 1.0 },  -- opcional: activa la pasada de emisión
  solid = true, collisionRadius = 18, collisionOffsetY = 30,
  boundRadius = 64,                         -- opcional; por defecto media diagonal
})
```

### Añadir un material

```lua
local mat = Materials.new({
  name = "antorcha",
  texture = imagenAlbedo,       -- love.Image
  normal = imagenNormal,        -- opcional, mismo tamaño
  emission = imagenEmision,     -- opcional, mismo tamaño
  wrap = "clamp", order = 10,
})
```

## 10. Rendimiento medido

Las mediciones de esta sección son históricas. Usan la escena base con el barrido desactivado y el renderer previo al orden por profundidad. La [guía avanzada](AdvancedLighting.md#benchmark-reproducible) describe los escenarios posteriores y cómo medir la versión actual.

Hardware de las mediciones: **NVIDIA GeForce RTX 3060**, OpenGL 3.3.0 (controlador NVIDIA 621.47), LÖVE 11.5, buffer de luz `HDR rgba16f`, VSync desactivado. Duración: 8 s tras 45 fotogramas de calentamiento, cámara orbitando la escena, ventana del benchmark en primer plano.

| Resolución | FPS medio | ms/fotograma medio | p95 (ms) | p99 (ms) | Sprites visibles (medio / máx) | Luces visibles (medio / máx) | Draw calls (medio / máx) |
| --- | ---: | ---: | ---: | ---: | --- | --- | --- |
| 1280×720 | 322.8 | 3.098 | 4.016 | 4.470 | 304.9 / 339 | 9.4 / 10 | 40.4 / 41 |
| 1280×720 (2.ª ejecución) | 307.4 | 3.253 | 4.103 | 5.028 | 304.8 / 341 | 9.3 / 10 | 40.4 / 41 |
| 1920×1080 | 285.4 | 3.504 | 4.537 | 5.043 | 532.8 / 576 | 10.0 / 10 | 41.0 / 41 |

Los informes completos están en [`docs/benchmark.md`](benchmark.md), [`docs/benchmark.json`](benchmark.json) y [`docs/benchmark_1080p.md`](benchmark_1080p.md). El objetivo del plan (500+ sprites y 10 luces) se cumple con 644 sprites y 10 luces; las cifras concretas dependen de la GPU y del controlador. **Nota:** si la ventana del benchmark queda tapada por otra ventana, DWM (el compositor de Windows) limita algunas presentaciones a ~16 ms y los FPS medios caen de forma artificial (se midieron ~135 FPS con la ventana oculta); las cifras de la tabla se tomaron con la ventana en primer plano.

## 11. Limitaciones y notas

- **Sombras y focos.** El modo base usa luces puntuales sin oclusores. El [modo avanzado](AdvancedLighting.md) añade focos y oclusión rectangular por luz.
- **Sin HDR real en respaldo LDR**: si `rgba16f` no está disponible se pierde el rango dinámico y las luces pueden saturar.
- **Uniformes eliminados**: LÖVE elimina los uniforms no usados por el shader compilado; enviar uno eliminado con `shader:send` lanza error. Mantener los uniforms declarados y usados.
- **`localPosition` en primitivas**: ver la trampa de la sección 3; usar siempre `pixcoord` + cámara.
- **Física**: la demo cenital usa colisiones circulares propias con rejilla espacial. Box2D está disponible en `src/engine/physics.lua` y lo usan el laboratorio de física y Estación de salto.
- **Escena**. La demo cenital se usa para comprobar iluminación y profundidad. F4 abre el inspector. Estación de salto tiene su propia meta y controles. El audio procedural y la música ambiental están integrados en `src/engine/audio.lua` (tecla `M`, `--audio=0|1`).
- **Culling**: el margen de 180 unidades para sprites puede dibujar algunos fuera de pantalla; es intencional para evitar pop de sprites altos (árboles, pilares).
- **Normal maps**: los materiales sin `normal` (p. ej. `wisp`, `glow`) no escriben en el *canvas* de normales y conservan el fondo plano `(0.5, 0.5, 1)`.
- **Emisión**: un sprite solo emite si su material tiene `emission` **y** la entidad define `emissionColor`.

## 12. Pruebas relacionadas

`tests/run.lua` cubre, entre otras:

- `Camera`: límites, `toWorld`/`toScreen`, zoom anclado, seguimiento y vibración.
- `Scene`: alta, culling reutilizando la tabla de salida, deduplicación y colisiones con `collisionOffsetY`.
- `Materials`: ids únicos, quads, `wrap = "repeat"` y `tiledQuad`.
- `Deferred`: creación de los cinco *canvas* (`diffuse`, `normal`, `emission`, `light` y `scene`), `hdr` booleano, modo de respaldo con `allowHDR = false` y `resize`.
- `PostFX`: LUT procedural, pirámide de bloom multinivel con umbral suave, composición con LUT, distorsión y vistas de depuración.
- `Renderer`: totales y visibles, culling de luces y sprites, cinco vistas de depuración y redimensionado.
- `Mundo`: composición (644 sprites, 10 luces), texturas, colisiones, orbes, parpadeo, zoom, vista de depuración, reinicio y luz de barrido.
- `VFX`: ráfagas con semilla, capas, emisores, ondas, límites, grafos y luces temporales. La integración comprueba que una luz VFX ilumina el canvas diferido del renderer, se atenúa, expira y no se cuenta como visible fuera de cámara.
- `Lighting`: sombras por píxel y de objetos, oclusores acotados, focos, bloom multinivel, profundidad, persistencia del inspector y destello de brasero con luz temporal y presupuesto de calidad.
- `Radiance cascades`: radiancia indirecta y reproyección del historial al mover la cámara; `Environment`, `Weather`, `Top-down weather` y `Reactive clouds`: director ambiental, clima lateral y cenital y niebla reactiva.
- Resto de la suite (79 pruebas en total): CLI, audio, app, Física, colliders, controlador y niveles de plataformas, Ruinas del Dosel, editores, animación, sprites e informes. Se ejecutan con `scripts/probar.ps1 --verbose`.
