# Fachada Oficial del Runtime: `evol` (`src/engine/evol.lua`)

**EVOL Engine** utiliza LÖVE 11.5 (LuaJIT + OpenGL 3.3) como backend nativo de bajo nivel, pero todo el código del motor (`main.lua`, `src/engine/*`) y los juegos escritos en Lua o C# trabajan contra la fachada oficial **`evol`**.

---

## 1. Por qué existe esta capa

1. **Identidad unificada del motor:** El código de juego y los subsistemas usan `evol.*` (`evol.graphics`, `evol.physics`, `evol.Vector2`, `evol.load`, etc.) en lugar de acoplarse al nombre del backend.
2. **100 % compatible sin recompilar C++:** El único punto de contacto con la tabla global `love` del binario ejecutable se encapsula en **`src/engine/evol.lua`** (más `conf.lua` para la configuración de ventana de arranque).
3. **Independencia de backend a futuro:** Si en el futuro EVOL Engine sustituye el backend gráfico/físico, los juegos que consumen `evol.*` no necesitan reescribirse.
4. **Cero sobrecarga en LuaJIT:** Las propiedades de módulo resuelven directamente las tablas nativas sin copias ni wrappers intermedios en cada llamada de dibujo.

---

## 2. Módulos disponibles en `evol`

`main.lua` registra `evol` de forma global (`_G.evol`), aunque en módulos reutilizables se recomienda importarlo explícitamente:

```lua
local evol = require("src.engine.evol")
```

### 2.1 Subsistemas de Runtime (Backend)

| Módulo `evol` | Responsabilidad |
| :--- | :--- |
| `evol.graphics` | Renderizado OpenGL, `Canvas`, `Shader`, `SpriteBatch`, `Mesh`, `Image`, fuentes. |
| `evol.physics` | Motor de física 2D Box2D (`newWorld`, `newBody`, `newFixture`, colisiones y joints). |
| `evol.audio` | Reproducción de sonido, fuentes espaciales y síntesis procedural. |
| `evol.keyboard` / `evol.mouse` | Estado de teclado y ratón en tiempo real. |
| `evol.window` | Dimensiones, título, VSync, modo ventana/pantalla completa. |
| `evol.timer` | Reloj de alta precisión (`getTime`, `getFPS`, `getDelta`). |
| `evol.filesystem` | Lectura/escritura de archivos empaquetados y directorio de guardado. |
| `evol.math` | Generadores aleatorios, ruido Perlin/Simplex (`noise`), triangulación y splines. |
| `evol.image` / `evol.data` | `ImageData` por píxel, carga de texturas y buffers binarios. |
| `evol.event` / `evol.system` | Cierre limpio (`evol.event.quit`), portapapeles e información del SO. |

### 2.2 Callbacks de Ciclo de Vida

Asignar cualquiera de estos callbacks sobre `evol` los enlaza automáticamente con el bucle principal del ejecutable:

- `evol.load(argv)`
- `evol.update(dt)`
- `evol.draw()`
- `evol.resize(w, h)`
- `evol.keypressed(key, scancode, isrepeat)` / `evol.keyreleased(key, scancode)`
- `evol.mousepressed(x, y, button)` / `evol.mousereleased(x, y, button)` / `evol.mousemoved(x, y, dx, dy)`
- `evol.wheelmoved(dx, dy)`
- `evol.textinput(text)` / `evol.focus(focused)` / `evol.quit()`

### 2.3 API de Gameplay Estilo Unity (Acceso Directo)

La fachada `evol` expone de forma perezosa (*lazy-load*) toda la API de gameplay de [`src/engine/unity_api/`](Scripting_UnityAPI_Investigacion.md):

- **Matemáticas y tipos:** `evol.Mathf`, `evol.Vector2`, `evol.Time`, `evol.Color`, `evol.Random`.
- **Entidades y scripts:** `evol.Transform`, `evol.GameObject`, `evol.MonoBehaviour`, `evol.World`.
- **Corrutinas:** `evol.WaitForSeconds`, `evol.WaitForSecondsRealtime`, `evol.WaitUntil`, `evol.WaitWhile`.
- **Puentes:** `evol.Input`, `evol.Physics2D`, `evol.Debug`.

---

## 3. Ejemplo de uso

```lua
local evol = require("src.engine.evol")

function evol.load()
  evol.window.setTitle("Mi Juego — EVOL Engine")
end

function evol.update(dt)
  local dir = evol.Vector2(evol.Input.GetAxis("Horizontal"), evol.Input.GetAxis("Vertical"))
  -- ...
end

function evol.draw()
  evol.graphics.clear(0.06, 0.08, 0.11, 1)
end
```

---

## 4. Nota sobre `conf.lua`

El archivo `conf.lua` se ejecuta antes de `main.lua` desde el arranque C++ del runtime para crear la ventana y activar los módulos nativos, por lo que **debe mantener `function love.conf(t)`**. En todo el resto del motor (`main.lua`, `src/engine/*`, `scripts_gen/*` y futuros juegos), la convención estándar es usar **`evol.*`**.
