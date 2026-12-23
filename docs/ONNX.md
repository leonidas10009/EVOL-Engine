# IA local con ONNX Runtime — EVOL Engine

EVOL Engine integra **ONNX Runtime** mediante LuaJIT FFI en `lua/ai/onnx.lua`. La capa se valida con `tests/fixtures/tiny_add.onnx`. En **Ruinas del Dosel** (`--canopy`), los guardianes evalúan proximidad horizontal, alineación vertical y línea de visión para elegir entre patrullar y perseguir. El modelo lineal tiene coeficientes escritos a mano. **F2** alterna con la evaluación equivalente en Lua y **F3** muestra el número de inferencias ONNX y su latencia media. La partida usa Lua si falla la carga o una inferencia. [Controlador de los guardianes](../src/demo/canopy_guards.lua) · [Generador del modelo](../scripts/build_canopy_policy.py)

Este documento sustituye las indicaciones iniciales del plan, que citaban ONNX Runtime 1.15.1 y una distribución «estática»: la versión y el empaquetado reales se detallan a continuación.

## 1. Runtime incluido

| Componente | Valor |
| --- | --- |
| Versión de ONNX Runtime | **1.32.0** (archivo: `1.32.0.20261112.3.fab30a4`) |
| Plataforma | Windows x64 (`win-x64`) |
| API de ORT usada | `OrtApi` hasta `ORT_API_VERSION = 32`; se solicita la mayor compatible entre 1 y 32. |
| Proveedor de ejecución | CPU (por defecto de ONNX Runtime). |
| Cabecera de referencia | `runtime/onnx/include/onnxruntime_c_api.h` |
| Licencias | `runtime/onnx/LICENSE-ONNXRuntime.txt`, `runtime/onnx/ThirdPartyNotices.txt` |

Archivos en `runtime/onnx/`:

- `onnxruntime.dll` (~20,6 MB): biblioteca principal.
- `onnxruntime_providers_shared.dll` (~21 KB): biblioteca auxiliar a la que `onnxruntime.dll` hace referencia; debe distribuirse junto a ella.
- `include/onnxruntime_c_api.h`: cabecera oficial de la API C.
- `LICENSE-ONNXRuntime.txt` y `ThirdPartyNotices.txt`.

> La distribución oficial de ONNX Runtime para Windows es **dinámica** (DLL + biblioteca de importación). No existe en este proyecto un enlace estático de ORT: la DLL se carga en tiempo de ejecución con `ffi.load`.

## 2. Carga de la biblioteca

`onnx.init(opts)` / `onnx.is_available(opts)` / `onnx.load_model(...)` resuelven la DLL en este orden (se usa la primera ruta existente):

1. `opts.library_path` (ruta explícita a la DLL).
2. `opts.search_paths` (lista de rutas).
3. Variable de entorno `ORT_DLL`.
4. `<carpeta del juego>/runtime/onnx/onnxruntime.dll`.
5. `<carpeta del juego>/onnxruntime.dll`.
6. Rutas relativas al directorio de trabajo: `./onnxruntime.dll`, `runtime/onnx/onnxruntime.dll`, `runtime/onnxruntime.dll`.

En Windows la ruta se convierte de UTF‑8 a UTF‑16 con `MultiByteToWideChar` antes de pasarla a ONNX Runtime. En LÖVE 11.5 x64 la convención de llamada por defecto de FFI es la correcta; **no** se debe añadir `__stdcall` (en el LuaJIT de LÖVE 11.5 provocaba un fallo).

El runtime es un singleton de módulo: la primera llamada a `init` crea el entorno (`OrtEnv`), la información de memoria CPU y el allocador; las siguientes reutilizan esa inicialización. Si `onnx.shutdown()` se ejecuta, se limpia el estado y una llamada posterior vuelve a inicializar.

### 2.1 Diagnóstico

Con `MOTOR2D_ONNX_DEBUG=1` el módulo imprime trazas `[onnx]` por consola: ruta resuelta, `ffi.load`, versión de API, etc.

## 3. API pública

```lua
local onnx = require("lua.ai.onnx")
```

### 3.1 `onnx.is_available([opts])` → `ok, info | error`

Inicializa el runtime si hace falta y devuelve `true, info` o `false, mensaje`.

`info` es una tabla:

```lua
{
  runtime = "1.32.0",                    -- versión de ONNX Runtime
  api_version = 32,                      -- versión de OrtApi obtenida
  library = "runtime/onnx/onnxruntime.dll",
}
```

`onnx.init(opts)` tiene el mismo comportamiento y devuelve los mismos valores. `onnx.runtime_version()` devuelve la cadena de versión si el runtime ya está inicializado, o `nil` si no lo está.

### 3.2 `onnx.load_model(path, [opts])` → `Model`

Carga un modelo `.onnx` desde una ruta del sistema de archivos. Es obligatorio usar esta forma cuando el modelo tiene **pesos externos**.

- `path`: ruta al archivo `.onnx`.
- `opts`: opciones de sesión (ver [3.6](#36-opciones-de-sesión)).

Errores típicos: `No se pudo abrir el modelo ONNX: ...` si el archivo no existe o no se puede abrir; `No se pudo cargar el modelo ONNX: ...` si ORT rechaza el contenido.

### 3.3 `onnx.load_model_from_bytes(bytes, [opts])` → `Model`

Carga un modelo desde una cadena Lua con los bytes completos del `.onnx` (por ejemplo, leídos con `io.open(path, "rb")`). No requiere archivo en disco, pero no sirve para modelos con pesos externos.

### 3.4 Modelo cargado

Un `Model` expone:

| Campo | Descripción |
| --- | --- |
| `model.inputs` | Lista de entradas: `{ name, dtype, type_id, shape }`. |
| `model.outputs` | Lista de salidas: `{ name, dtype, type_id, shape }`. |
| `model.input_by_name` | Mapa `nombre → metadatos` de entrada. |
| `model.output_by_name` | Mapa `nombre → metadatos` de salida. |
| `model:run(inputs, [opts])` | Ejecuta la inferencia (ver [3.5](#35-ejecución)). `opts` se acepta por compatibilidad, pero aún no se usa. |
| `model:release()` | Libera la sesión de ORT. Es idempotente. El recolector de basura también intenta liberarla (`__gc`). |

Ejemplo de metadatos del fixture `tiny_add.onnx`:

```lua
model.inputs[1]  --> { name = "x", dtype = "float32", type_id = 1, shape = { 2, 2 } }
model.outputs[1] --> { name = "y", dtype = "float32", type_id = 1, shape = { 2, 2 } }
```

### 3.5 Ejecución

`model:run(inputs)` y el atajo funcional `onnx.run(model, inputs)` son equivalentes.

Formas de `inputs`:

1. **Por nombre** (varias entradas): mapa `{ [nombre] = spec, ... }`.
   ```lua
   model:run({
     imagen = { data = pixeles, shape = { 1, 1, 28, 28 } },
     estado = { data = { 0.1, 0.2 }, shape = { 2 } },
   })
   ```
2. **Posicional** (varias entradas): lista de `spec` en el mismo orden que `model.inputs`.
   ```lua
   model:run({
     { data = pixeles, shape = { 1, 1, 28, 28 } },
     { data = { 0.1, 0.2 }, shape = { 2 } },
   })
   ```
3. **Atajo de una sola entrada**: si el modelo tiene exactamente una entrada, se acepta directamente el `spec`.
   ```lua
   model:run({ data = { 1, 2, 3, 4 }, shape = { 2, 2 } })
   ```

Un `spec` es:

| Campo | Obligatorio | Descripción |
| --- | --- | --- |
| `data` | Sí | Tabla plana de valores en orden row-major (estilo C). Para `bool` se usa verdadero/falso; para el resto, números. |
| `shape` | No siempre | Lista de dimensiones enteras no negativas. Si se omite se usan las dimensiones declaradas por el modelo; si el modelo tiene dimensiones dinámicas/simbólicas (`<= 0`), es obligatorio indicarlo. |
| `dtype` | No | Sobrescribe el tipo deducido del modelo (nombre de la tabla de tipos). Normalmente no se necesita. |

Validaciones que hace el envoltorio antes de llamar a ORT:

- Cada dimensión fija (`> 0`) de `spec.shape` debe coincidir con la del modelo: `La dimensión %d de '%s' debe ser %d (recibido %d).`
- El número de elementos debe ser exactamente el producto de `shape`: `La entrada '%s' espera %d elementos según shape, pero data tiene %d.`
- En entradas posicionales, el número de `spec` debe coincidir con el de entradas del modelo: `El modelo espera %d entradas posicionales y se recibieron %d.`
- En entradas por nombre, si falta una: `Falta la entrada '%s'.`

Resultado de la inferencia:

```lua
{
  outputs = {                    -- lista en el orden de salida del modelo
    { name = "y", dtype = "float32", type_id = 1, shape = { 2, 2 }, data = { 2, 4, 6, 8 } },
  },
  by_name = { y = <misma tabla que outputs[1]> },
  [1] = <misma tabla que outputs[1]>,
}
```

Cada salida se copia a una tabla Lua nueva; los `OrtValue` temporales se liberan siempre (también si ORT devuelve error). Los enteros de 64 bits (`int64`/`uint64`) se convierten con `tonumber`, por lo que valores mayores de 2^53 pueden perder precisión.

### 3.6 Opciones de sesión

Se pasan en el segundo argumento de `load_model` / `load_model_from_bytes` (y en `opts` de `init` para la localización de la DLL):

| Opción | Valor por defecto | Descripción |
| --- | --- | --- |
| `library_path` | `nil` | Ruta explícita a la DLL de ONNX Runtime. Solo tiene efecto en la primera inicialización. |
| `search_paths` | `nil` | Lista de rutas adicionales donde buscar la DLL. |
| `intra_threads` | `1` | Hilos intra-operador. `<= 0` no llama a `SetIntraOpNumThreads`. |
| `inter_threads` | `1` | Hilos inter-operador. `<= 0` no llama a `SetInterOpNumThreads`. |
| `optimization_level` | `99` (`ORT_ENABLE_ALL`) | Nivel de optimización de grafo de ORT. |
| `execution_mode` | `"sequential"` | `"parallel"` activa `ORT_PARALLEL`; cualquier otro valor deja el modo secuencial. |

### 3.7 `onnx.shutdown()`

Libera las referencias del módulo (API, entorno, allocador, versión). **Hay que liberar todos los modelos (`model:release()`) antes de llamar a `shutdown()`**; una sesión viva después de `shutdown` no se libera correctamente en la siguiente inicialización. El módulo se puede volver a inicializar después con `is_available` / `init`.

## 4. Tipos de tensor admitidos

| `type_id` | `dtype` | Tipo C en FFI |
| ---: | --- | --- |
| 1 | `float32` | `float` |
| 2 | `uint8` | `uint8_t` |
| 3 | `int8` | `int8_t` |
| 4 | `uint16` | `uint16_t` |
| 5 | `int16` | `int16_t` |
| 6 | `int32` | `int32_t` |
| 7 | `int64` | `int64_t` |
| 9 | `bool` | `uint8_t` (0/1) |
| 11 | `float64` | `double` |
| 12 | `uint32` | `uint32_t` |
| 13 | `uint64` | `uint64_t` |

No están soportados en este primer hito: `float16`, `bfloat16`, cadenas, tipos complejos, secuencias ni mapas. Si el modelo declara una entrada o salida de un tipo no admitido, se lanza un error (`Tipo de tensor no soportado ...` / `Tipo de salida ONNX no soportado ...`). Tampoco se admiten entradas/salidas que no sean tensores.

## 5. Modelo de prueba `tiny_add.onnx`

`tests/fixtures/tiny_add.onnx` es un modelo ONNX real muy pequeño:

- Entrada `x`: tensor `float32` de forma `[2, 2]`.
- Salida `y`: tensor `float32` de forma `[2, 2]`.
- Operación: suma de un sesgo constante `y = x + [[1, 2], [3, 4]]` (en orden row-major).

Ejemplo verificable:

| `x.data` | `y.data` |
| --- | --- |
| `{ 1, 2, 3, 4 }` | `{ 2, 4, 6, 8 }` |
| `{ 10, -5, 0.5, 3 }` | `{ 11, -3, 3.5, 7 }` |
| `{ 1, 1, 1, 1 }` | `{ 2, 3, 4, 5 }` |

Uso mínimo desde LÖVE (con la carpeta del proyecto como directorio de trabajo):

```lua
local onnx = require("lua.ai.onnx")

local ok, info = onnx.is_available()
assert(ok, "ONNX Runtime no disponible: " .. tostring(info))
print(("ONNX Runtime %s (API %d): %s"):format(info.runtime, info.api_version, info.library))

local model = onnx.load_model("tests/fixtures/tiny_add.onnx")
local r = model:run({ data = { 1, 2, 3, 4 }, shape = { 2, 2 } })
print(table.concat(r.outputs[1].data, ", "))   --> 2, 4, 6, 8

model:release()
onnx.shutdown()
```

## 6. Errores frecuentes

| Síntoma / mensaje | Causa y solución |
| --- | --- |
| `No se encontró onnxruntime.dll...` | La DLL no está en `runtime/onnx/` ni en las rutas buscadas. Copia `onnxruntime.dll` y `onnxruntime_providers_shared.dll`, o indica `library_path`. |
| `No se pudo cargar ONNX Runtime (...)` | La DLL existe pero no se pudo cargar (arquitectura incorrecta, falta `onnxruntime_providers_shared.dll` o una dependencia del sistema). |
| `No se pudo abrir el modelo ONNX: ...` | Ruta incorrecta o sin permisos. |
| `No se pudo cargar el modelo ONNX: ...` | El archivo no es un ONNX válido o usa operadores no disponibles. |
| `No se pudo inspeccionar el modelo ONNX: ...` | Fallo leyendo metadatos de entradas/salidas (por ejemplo, E/S que no son tensores). |
| `La dimensión N de 'x' debe ser M (recibido K).` | `shape` no coincide con una dimensión fija del modelo. |
| `La entrada 'x' espera N elementos según shape, pero data tiene M.` | `data` no tiene exactamente el producto de `shape`. |
| `Falta la entrada 'x'.` | En formato por nombre no se pasó esa entrada; o se pasó una tabla vacía a un modelo de una entrada. |
| `El modelo espera N entradas posicionales y se recibieron M.` | Lista posicional con longitud incorrecta. |
| `El modelo ONNX ya fue liberado.` | Se llamó a `run` después de `release()`. |
| `ONNX Runtime requiere LuaJIT con FFI...` | El módulo se cargó en un intérprete sin `ffi` (no ocurre en LÖVE 11.x estándar). |

## 7. Pruebas automatizadas

En `tests/run.lua` hay cuatro pruebas ONNX (todas se ejecutan con `--test` y no necesitan descargar nada):

1. **ONNX: disponibilidad y metadatos del modelo** — comprueba `is_available`, versión con formato `x.y`, `api_version >= 1`, ruta de biblioteca con `onnxruntime`, y los metadatos de `tiny_add.onnx` (`x`/`y`, `float32`, forma `{2,2}`).
2. **ONNX: inferencia por nombre, posicional y atajo** — carga desde bytes, prueba el atajo, el formato por nombre, `onnx.run` posicional, la reutilización de la sesión y la estructura `outputs` / `by_name` / `[1]`.
3. **ONNX: errores de entrada y liberación** — datos insuficientes, dimensión incorrecta, rango incorrecto, entrada ausente, demasiadas entradas, entrada no tabla, `data` no tabla, reutilización tras un error, `release()` idempotente, error al usar un modelo liberado, modelo inexistente y bytes inválidos.
4. **ONNX: apagado y reinicialización** — `shutdown()`, nueva inicialización, inferencia y limpieza final.

En total la suite suma 79 pruebas (las otras 75 cubren CLI, audio, cámara, escena, materiales, mundo, pipeline diferido, posproceso, renderer, app, física, colliders de sprites, plataformas, editores de niveles, VFX, radiancia, clima, iluminación avanzada, animación, sprites e informes). Las cuatro pruebas ONNX pueden ejecutarse solas con `--test --test-filter=ONNX`.

## 8. Integración y distribución

- **Distribución**: junto a `love.exe` y las DLL de LÖVE, copia `onnxruntime.dll` **y** `onnxruntime_providers_shared.dll` (por ejemplo, en `runtime/onnx/`). No se necesitan las DLL de proveedores GPU (CUDA, DirectML, etc.) para el proveedor CPU.
- **Modelos**: coloca tus `.onnx` en una carpeta del proyecto (por ejemplo, `models/`) y cárgalos con `load_model("models/mi_modelo.onnx")` o incrusta sus bytes con `load_model_from_bytes`.
- **Hilos**: la inferencia es síncrona y se ejecuta en el hilo principal de LÖVE. Para modelos pequeños (MLP/CNN de juego) con `intra_threads = 1` suele ser suficiente; si un modelo bloquea el frame, la solución prevista es mover la inferencia a un hilo de LÖVE o a C++ (ver el plan de desarrollo).

## 9. Diferencias con la documentación original

- La documentación inicial hablaba de ONNX Runtime **1.15.1** en versión «estática» y de copiar solo `onnxruntime.dll` en la raíz. Se usa **1.32.0** (dinámica, con `onnxruntime_providers_shared.dll`) en `runtime/onnx/`.
- El código de referencia «incluido en el repositorio» no existía; `lua/ai/onnx.lua` se implementó desde cero y amplía la API mínima `load_model`/`run` con `is_available`, `init`, `load_model_from_bytes`, `runtime_version`, `release` y `shutdown`.
- La prueba con MNIST del plan sigue pendiente; el fixture `tiny_add.onnx` valida el FFI, la carga, la inferencia y los errores sin depender de descargas externas.

## 10. Próximos pasos

1. Reproducir el mismo escenario de guardianes con ONNX y Lua mediante entradas grabadas. Registrar decisiones, detecciones y percentiles de latencia.
2. Medir el impacto de varios guardianes activos en el tiempo de fotograma y usar los resultados para decidir si hace falta inferencia en segundo plano.
3. Ampliar tipos si algún modelo lo requiere (`float16`, cadenas) y estudiar *IO Binding* para evitar copias.
4. Añadir pruebas con un segundo modelo de entrada múltiple y con dimensiones dinámicas.
5. Incluir la carpeta `runtime/onnx/` en el futuro empaquetado de Windows.
