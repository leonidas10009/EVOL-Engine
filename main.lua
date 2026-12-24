-- Punto de entrada de EVOL Engine (motor 2D con iluminación diferida sobre backend LÖVE 11.5).
local evol = require("src.engine.evol")
local CLI = require("src.util.cli")

local app, editorLevel = nil, nil

function evol.load(argv)
  evol.applyWindowIcon()
  local tokens = CLI.collect(argv)
  if #tokens == 0 and evol.filesystem and evol.filesystem.getInfo and evol.filesystem.getInfo("evol_boot_defaults.lua") then
    local okDef, defArgs = pcall(require, "evol_boot_defaults")
    if okDef and type(defArgs) == "table" then tokens = defArgs end
  end
  local opts, err = CLI.parse(tokens)
  if not opts then
    print("Error de argumentos: " .. tostring(err))
    print(CLI.usage())
    evol.event.quit(2)
    return
  end

  if opts.help then
    print(CLI.usage())
    evol.event.quit(0)
    return
  end

  if opts.profiles then
    local ok, text = xpcall(function()
      return require("src.engine.view_profiles").report(opts.profiles)
    end, debug.traceback)
    if not ok then
      print("ERROR_CATALOGO " .. tostring(text))
      evol.event.quit(3)
      return
    end
    io.write(text)
    io.stdout:flush()
    evol.event.quit(0)
    return
  end

  if opts.test then
    local ok, runner = pcall(require, "tests.run")
    if not ok then
      print("No se pudieron cargar las pruebas: " .. tostring(runner))
      evol.event.quit(2)
      return
    end
    local failures = runner.run(opts)
    evol.event.quit(failures == 0 and 0 or 1)
    return
  end

  if opts.auditColliders then
    local ok, failure = xpcall(function()
      require("src.demo.collider_review").audit(type(opts.auditColliders) == "number" and opts.auditColliders or nil)
    end, debug.traceback)
    if not ok then print(failure) end
    evol.event.quit(ok and 0 or 1)
    return
  end

  if opts.auditScene then
    local ok, res = xpcall(function()
      return require("src.util.scene_audit").auditCLI(opts.auditScene)
    end, debug.traceback)
    if not ok then print(res) end
    evol.event.quit((ok and res) and 0 or 1)
    return
  end

  if opts.benchmarkColliders then
    local ok, failure = xpcall(function()
      require("src.util.collider_benchmark").run(opts.benchmarkColliders)
    end, debug.traceback)
    if not ok then print(failure) end
    evol.event.quit(ok and 0 or 1)
    return
  end

  if #opts.unknown > 0 then
    print("[aviso] Opciones desconocidas ignoradas: " .. table.concat(opts.unknown, ", "))
  end

  -- El benchmark y las capturas se ejecutan sin sonido: los datos de audio no
  -- aportan nada a medidas ni imágenes y así se evita ruido durante su ejecución.
  if opts.screenshot or opts.benchmark then
    opts.audio = false
  end

  local ok, result = xpcall(function()
    local entry = opts.physicsLab and "src.demo.physics_lab" or "src.app"
    if opts.platformer then entry = "src.demo.platformer" end
    if opts.canopy then entry = "src.demo.canopy_ruins" end
    if opts.reviewColliders then entry = "src.demo.collider_review" end
    if opts.radianceLab then entry = "src.demo.radiance_lab" end
    if opts.vfxReview then entry = "src.demo.vfx_review" end
    if opts.profile then entry = "src.demo.view_lab" end
    if opts.mechanics then entry = "src.demo.mechanics_sandbox" end
    if opts.ruins then entry = "src.app" end
    return require(entry).new(opts)
  end, debug.traceback)
  if not ok then
    print("ERROR_INICIO " .. tostring(result))
    evol.event.quit(3)
    return
  end
  app = result
end

function evol.update(dt)
  if app then app:update(dt) end
end

function evol.draw()
  if app then app:draw() end
end

function evol.resize(w, h)
  if app then app:resize(w, h) end
end

function evol.keypressed(key)
  if editorLevel and (key == "f5" or key == "f6") then
    app:release()
    app, editorLevel = editorLevel, nil
    app:resize(evol.graphics.getDimensions())
    return
  end
  if app and app.editor and key == "f5" then
    local opts = {
      platformer = true, canopy = app.opts.canopy, audio = app.opts.audio, quality = app.quality,
    }
    local entry
    if opts.canopy then
      entry, opts.canopyDraft = "src.demo.canopy_ruins", app.editor:serialize()
    else
      entry, opts.stationDraft = "src.demo.platformer", app.editor:serialize()
    end
    local ok, preview = pcall(require(entry).new, opts)
    if ok then editorLevel, app = app, preview
    else app.editor.status = tostring(preview) end
    return
  end
  if app and not editorLevel and not app.editor and key == "return" and app.won
    and app.opts.platformer and not app.opts.canopy and not app.opts.screenshot then
    local opts = { platformer = true, canopy = true, audio = app.opts.audio, hud = app.opts.hud, quality = app.quality }
    local nextLevel = require("src.demo.canopy_ruins").new(opts)
    app:release()
    app = nextLevel
    return
  end
  if app then app:keypressed(key) end
end

function evol.keyreleased(key)
  if app and app.keyreleased then app:keyreleased(key) end
end

function evol.textinput(text)
  if app and app.textinput then app:textinput(text) end
end

function evol.filedropped(file)
  if app and app.filedropped then app:filedropped(file) end
end

function evol.wheelmoved(dx, dy)
  if app and app.wheelmoved then app:wheelmoved(dx, dy) end
end

function evol.mousepressed(x, y, button)
  if app and app.mousepressed then app:mousepressed(x, y, button) end
end

function evol.mousemoved(x, y, dx, dy)
  if app and app.mousemoved then app:mousemoved(x, y, dx, dy) end
end

function evol.mousereleased(x, y, button)
  if app and app.mousereleased then app:mousereleased(x, y, button) end
end

function evol.quit()
  if app and app.release then app:release() end
  if editorLevel then editorLevel:release() end
end
