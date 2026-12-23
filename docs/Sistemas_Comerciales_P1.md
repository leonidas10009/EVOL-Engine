# Sistemas Comerciales P1 de EVOL Engine

Herramientas de diagnóstico, localización, narrativa, gestión de memoria y distribución standalone incluidas en **EVOL Engine**:

---

## 1. `Profiler` Visual en Vivo (`src/engine/profiler.lua`)

Mide milisegundos por pase, historial de fotogramas, percentil p95, Draw Calls, VRAM y memoria LuaJIT GC:

```lua
local evol = require("src.engine.evol")
local prof = evol.Profiler.new({ visible = true })

function evol.update(dt)
  prof:beginFrame()
  prof:beginScope("Física")
  -- update física
  prof:endScope("Física")
end

function evol.draw()
  prof:beginScope("Render PBR")
  -- render escena
  prof:endScope("Render PBR")
  prof:endFrame()
  prof:drawOverlay(14, 14)
end
```

---

## 2. `I18n` y `Dialogue` Ramificado (`src/engine/i18n.lua` + `src/engine/dialogue.lua`)

```lua
local evol = require("src.engine.evol")
local i18n = evol.I18n.new({ locale = "es" })
i18n:loadLocale("es", { sal = "Bienvenido, {hero}.", abrir = "Abrir sello" })

local dlg = evol.Dialogue.new({ i18n = i18n, eventBus = triggerZone })
dlg:start({
  start = {
    speaker = "Custodio",
    text = "sal",
    choices = {
      { label = "abrir", condition = function(c) return c.keys >= 3 end, emit = "portal_abrir", next = nil },
    },
  },
}, "start", { hero = "Lumen", keys = 3 })
```

---

## 3. `ResourceManager` (`src/engine/resource_manager.lua`)

Caché centralizada con conteo de referencias para evitar duplicados en VRAM:

```lua
local evol = require("src.engine.evol")
local rm = evol.ResourceManager.new()

local img = rm:loadImage("assets/branding/evol-engine-icon.png")
local shd = rm:loadShader("shaders/water_surface.glsl")
-- Al descargar un nivel:
rm:release("img:assets/branding/evol-engine-icon.png")
rm:clearUnused()
```

---

## 4. Empaquetador de Release Windows `.exe` (`tools/build_release.py`)

Genera un ejecutable independiente `.exe` listo para distribuir en Steam o itch.io (excluye `.git`, `tests`, `docs`, `tools`, `.venv-mcp`, `sdk`, `scripts_cs`):

```powershell
# Simular sin escribir
python tools\build_release.py --name TheLastLantern --dry-run

# Generar dist/TheLastLantern/TheLastLantern.exe + DLLs
python tools\build_release.py --name TheLastLantern --out dist
```
