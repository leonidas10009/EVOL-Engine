# EVOL Shader Graph — Editor Visual de Shaders 2D por Nodos

**EVOL Shader Graph** (`src/engine/shader_graph.lua` + `src/engine/shader_graph_editor.lua`) permite diseñar shaders GLSL 2D conectando nodos en un grafo DAG con detección de ciclos, conversión automática de tipos (`float`, `vec2`, `vec4`), propiedades *Blackboard* (`uniforms`), vista previa en tiempo real y exportación directa a `.glsl` o `.evol.shader.json`.

---

## 1. Biblioteca de 30+ Nodos 2D

| Categoría | Nodos disponibles |
| :--- | :--- |
| **Entradas y Blackboard** | `uv`, `tiempo`, `valor`, `color`, `uniform_f`, `uniform_v4`, `textura` |
| **UV y Coordenadas** | `desplazar`, `deformar`, `escala_uv`, `rotar_uv`, `polar_uv` |
| **Procedurales** | `ruido`, `fbm`, `voronoi`, `circulo`, `gradiente_v` |
| **Matemáticas** | `sumar`, `restar`, `multiplicar`, `dividir`, `potencia`, `seno`, `coseno`, `invertir`, `saturar`, `escalon`, `distancia` |
| **Sprite y FX 2D** | `mezclar`, `brillo_hdr`, `borde_alfa` (*Outline 2D*), `disolver` (*Dissolve con borde luminoso*), `salida` |

---

## 2. Ejemplo: Shader de *Dissolve* con *Blackboard* (`u_disolver`)

```lua
local evol = require("src.engine.evol")
local SG = evol.ShaderGraph

-- Compila el preset de Dissolve a un shader OpenGL listo para usar
local shader, err, glsl = SG.compilarShader(SG.ejemploDisolver())
assert(shader, err)

-- Actualizar parámetros Blackboard en tiempo real sin recompilar:
shader:send("tiempo", evol.Time.time)
shader:send("u_disolver", 0.45)

-- Guardar y recargar el grafo en JSON:
local jsonStr = SG.serializar(SG.ejemploDisolver())
local grafoCargado = SG.deserializar(jsonStr)
```

---

## 3. Editor Visual con Cables Bézier y Vista Previa en Vivo

```lua
local evol = require("src.engine.evol")
local editor = evol.ShaderGraphEditor.new({
  active = true,
  nodes = evol.ShaderGraph.ejemploPortal(),
})

function evol.update(dt) editor:update(dt) end
function evol.draw() editor:draw() end
function evol.mousepressed(x, y, btn) editor:mousepressed(x, y, btn) end
function evol.mousemoved(x, y) editor:mousemoved(x, y) end
function evol.mousereleased(x, y, btn) editor:mousereleased(x, y, btn) end
```
