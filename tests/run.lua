-- Pruebas automatizadas de Lumen 2D.
-- Ejecutar con:  lovec.exe . --test
-- También:       lovec.exe . --test --verbose
local CLI = require("src.util.cli")
local Camera = require("src.engine.camera")
local Scene = require("src.engine.scene")
local Materials = require("src.engine.materials")
local Deferred = require("src.engine.deferred")
local Renderer = require("src.engine.renderer")
local Report = require("src.util.report")

local T = {}
T.__index = T

local tests = {}
local function test(name, fn)
  tests[#tests + 1] = { name = name, fn = fn }
end

-- === Aserciones ===
local function fail(msg, level)
  error(msg, (level or 1) + 1)
end

local function expect(cond, msg)
  if not cond then fail(msg or "expectativa incumplida", 2) end
  return cond
end

local function eq(actual, expected, label)
  if actual ~= expected then
    fail(string.format("%s: se esperaba %s y se obtuvo %s",
      label or "igualdad", tostring(expected), tostring(actual)), 2)
  end
end

local function near(actual, expected, eps, label)
  eps = eps or 1e-4
  if type(actual) ~= "number" or math.abs(actual - expected) > eps then
    fail(string.format("%s: se esperaba %.5f (±%g) y se obtuvo %s",
      label or "aproximación", expected, eps, tostring(actual)), 2)
  end
end

local function listNear(actual, expected, eps, label)
  eps = eps or 1e-4
  expect(type(actual) == "table", (label or "lista") .. ": no es una tabla")
  eq(#actual, #expected, (label or "lista") .. ": longitud")
  for i = 1, #expected do
    near(actual[i], expected[i], eps, string.format("%s[%d]", label or "lista", i))
  end
end

local function expectError(fn, pattern, label)
  local ok, err = pcall(fn)
  if ok then fail((label or "expectError") .. ": se esperaba un error y no ocurrió", 2) end
  err = tostring(err)
  if pattern then
    if not err:lower():find(pattern:lower(), 1, true) then
      fail(string.format("%s: el error no contiene '%s' (fue: %s)", label or "expectError", pattern, err), 2)
    end
  end
  return err
end

-- CLI.parse no lanza errores: devuelve nil, mensaje.
local function expectParseError(args, pattern, label)
  local o, err = CLI.parse(args)
  if o ~= nil then fail((label or "parse") .. ": se esperaba un error de argumentos", 2) end
  err = tostring(err)
  if pattern and not err:lower():find(pattern:lower(), 1, true) then
    fail(string.format("%s: el mensaje no contiene '%s' (fue: %s)", label or "parse", pattern, err), 2)
  end
  return err
end

-- === 1. CLI ===
test("CLI: valores por defecto y ayuda", function()
  local o, err = CLI.parse({})
  expect(o, "parse({}) devolvió error: " .. tostring(err))
  eq(o.test, false, "test"); eq(o.benchmark, false, "benchmark")
  eq(o.seconds, 8, "seconds"); eq(o.frames, 6, "frames")
  eq(o.view, 0, "view"); eq(o.hud, nil, "hud")
  eq(o.size, nil, "size"); eq(o.vsync, nil, "vsync")
  eq(o.sweep, false, "sweep"); eq(#o.unknown, 0, "unknown")
  eq(o.audio, true, "audio activado por defecto")
  local u = CLI.usage()
  expect(u:find("--benchmark", 1, true), "usage menciona --benchmark")
  expect(u:find("--screenshot", 1, true), "usage menciona --screenshot")
  expect(u:find("--test", 1, true), "usage menciona --test")
  expect(u:find("--sweep", 1, true), "usage menciona --sweep")
end)

test("CLI: opciones de benchmark y captura", function()
  local o, err = CLI.parse({ "--benchmark", "--seconds=2.5", "--out=bench.md", "--size=1600x900", "--vsync=0", "--time=1.5", "--hud=0" })
  expect(o, err)
  eq(o.benchmark, true, "benchmark"); near(o.seconds, 2.5, 1e-9, "seconds")
  eq(o.out, "bench.md", "out"); listNear(o.size, { 1600, 900 }, 0, "size")
  eq(o.vsync, 0, "vsync"); near(o.simTime, 1.5, 1e-9, "time"); eq(o.hud, false, "hud")
  local c, cerr = CLI.parse({ "--screenshot=out/x.png", "--frames=12", "--view=normal", "--hud=0" })
  expect(c, cerr)
  eq(c.screenshot, "out/x.png", "screenshot"); eq(c.frames, 12, "frames")
  eq(c.view, 2, "view normal"); eq(c.hud, false, "hud")
  local h, herr = CLI.parse({ "--help" }); expect(h, herr); eq(h.help, true, "help")
  local d, derr = CLI.parse({ "--view=4", "--vsync=1" }); expect(d, derr)
  eq(d.view, 4, "view 4"); eq(d.vsync, 1, "vsync 1")
  local sw, swerr = CLI.parse({ "--sweep" }); expect(sw, swerr); eq(sw.sweep, true, "sweep")
  local sw0 = assert(CLI.parse({ "--sweep=0" })); eq(sw0.sweep, false, "sweep=0")
end)

test("CLI: alias de vistas", function()
  local cases = { final = 0, albedo = 1, normal = 2, normales = 2, light = 3, luz = 3, emission = 4, emision = 4, ["0"] = 0, ["3"] = 3 }
  for k, v in pairs(cases) do
    local o, err = CLI.parse({ "--view=" .. k })
    expect(o, "vista " .. k .. ": " .. tostring(err))
    eq(o.view, v, "vista " .. k)
  end
end)

test("CLI: argumentos inválidos", function()
  expectParseError({ "--seconds=0" }, "seconds", "seconds=0")
  expectParseError({ "--seconds=-2" }, "seconds", "seconds negativo")
  expectParseError({ "--seconds=abc" }, "seconds", "seconds no numérico")
  expectParseError({ "--seconds=601" }, "demasiado grande", "seconds > 600")
  expectParseError({ "--frames=0" }, "frames", "frames=0")
  expectParseError({ "--frames=1.5" }, "frames", "frames decimal")
  expectParseError({ "--view=foo" }, "vista desconocida", "vista foo")
  expectParseError({ "--size=100x100" }, "tamaño inválido", "size pequeño")
  expectParseError({ "--size=abc" }, "tamaño inválido", "size no válido")
  expectParseError({ "--vsync=quizas" }, "vsync", "vsync inválido")
  expectParseError({ "--time=-1" }, "time", "time negativo")
  expectParseError({ "--benchmark", "--screenshot=a.png" }, "no pueden combinarse", "conflicto bench/shot")
  expectParseError({ "--benchmark", "--test" }, "no pueden combinarse", "conflicto bench/test")
end)

test("CLI: collect reúne y deduplica", function()
  local argv = { "--x=1", "--x=1", "--y", "posición-suelta" }
  argv[0] = "--no-se-incluye"; argv[-1] = "--z"
  local got = CLI.collect(argv, false)
  eq(#got, 3, "collect longitud")
  eq(got[1], "--x=1", "collect[1]"); eq(got[2], "--y", "collect[2]"); eq(got[3], "--z", "collect[3]")
  -- Con la tabla global `arg` incluida tampoco debe haber duplicados.
  local all = CLI.collect({ "--test", "--verbose" }, true)
  local seen = {}
  for _, tok in ipairs(all) do
    expect(tok:sub(1, 2) == "--", "solo tokens --: " .. tostring(tok))
    expect(not seen[tok], "token duplicado: " .. tok)
    seen[tok] = true
  end
  expect(seen["--test"] and seen["--verbose"], "incluye los tokens propios")
end)

test("CLI: --audio=0|1", function()
  local on = assert(CLI.parse({ "--audio" }))
  eq(on.audio, true, "--audio activado")
  local off = assert(CLI.parse({ "--audio=0" }))
  eq(off.audio, false, "--audio=0 desactiva")
  expectParseError({ "--audio=quizas" }, "audio", "valor inválido de --audio")
end)

test("Audio: síntesis procedural y reproducción segura", function()
  local Audio = require("src.engine.audio")
  local silent = Audio.new({ audio = false })
  expect(silent.enabled == false, "el flag desactiva el sonido")
  eq(silent:playSfx("jump"), false, "en modo silencioso no se reproduce")
  eq(silent:toggleMusic(), false, "la música tampoco suena en modo silencioso")

  -- Los sonidos se generan en memoria y tienen duración positiva aunque no haya dispositivo.
  local data = Audio.preview("jump")
  expect(data and data:getDuration() > 0.1, "datos sintetizados con duración válida")
  local ambient = Audio.preview("ambient")
  expect(ambient and ambient:getDuration() > 0, "la música ambiental también se genera")

  -- La reproducción real nunca lanza errores: si falta el dispositivo devuelve false.
  local loud = Audio.new()
  local ok = pcall(function() loud:playSfx("select") end)
  expect(ok, "playSfx no lanza errores aunque el audio esté vacío")
  expect(loud.enabled == true, "la instancia por defecto queda activa")
end)

-- === 2. Camera ===
test("Camera: límites y conversión de coordenadas", function()
  local cam = Camera.new({ x = 0, y = 0, width = 1280, height = 720, zoom = 1, bounds = { x = 0, y = 0, w = 2400, h = 1500 } })
  near(cam.x, 640, 1e-6, "x mínima"); near(cam.y, 360, 1e-6, "y mínima")
  cam:moveTo(5000, 5000)
  near(cam.x, 1760, 1e-6, "x máxima"); near(cam.y, 1140, 1e-6, "y máxima")
  cam:moveTo(1000, 700)
  cam:setZoom(1.5)
  local wx, wy = cam:toWorld(300, 200)
  local sx, sy = cam:toScreen(wx, wy)
  near(sx, 300, 1e-6, "toScreen x"); near(sy, 200, 1e-6, "toScreen y")
  local cam2 = Camera.new({ x = 1200, y = 690, width = 1280, height = 720, zoom = 1, bounds = { x = 0, y = 0, w = 2400, h = 1500 } })
  local bx, by = cam2:toWorld(600, 340)
  cam2:setZoom(1.6, 600, 340)
  local ax, ay = cam2:toWorld(600, 340)
  near(ax, bx, 1e-6, "zoom anclado x"); near(ay, by, 1e-6, "zoom anclado y")
  cam2:setZoom(99); near(cam2.zoom, 2.0, 1e-9, "zoom máximo")
  cam2:setZoom(0.01); near(cam2.zoom, 0.5, 1e-9, "zoom mínimo")
end)

test("Camera: seguimiento suave, salto y vibración", function()
  local cam = Camera.new({ x = 0, y = 0, width = 800, height = 600, zoom = 1, followSpeed = 5 })
  cam:follow(200, 100, 1 / 60, 5)
  local a = 1 - math.exp(-5 / 60)
  near(cam.x, 200 * a, 1e-6, "seguimiento x"); near(cam.y, 100 * a, 1e-6, "seguimiento y")
  for _ = 1, 600 do cam:follow(200, 100, 1 / 60, 5) end
  near(cam.x, 200, 1e-3, "convergencia x"); near(cam.y, 100, 1e-3, "convergencia y")
  cam:follow(-50, 75, 0)
  near(cam.x, -50, 1e-9, "salto x"); near(cam.y, 75, 1e-9, "salto y")
  cam:shake(10, 0.5)
  cam:update(0.25)
  expect(cam._shakeX ~= 0 or cam._shakeY ~= 0, "la vibración debe desplazar la cámara")
  expect(math.abs(cam._shakeX) <= 10 and math.abs(cam._shakeY) <= 10, "vibración acotada")
  cam:update(1.0)
  eq(cam._shakeX, 0, "vibración termina en x"); eq(cam._shakeY, 0, "vibración termina en y")
  local small = Camera.new({ x = 999, y = 999, width = 1280, height = 720, bounds = { x = 10, y = 20, w = 500, h = 300 } })
  near(small.x, 260, 1e-6, "mundo más pequeño que vista: x centrada"); near(small.y, 170, 1e-6, "mundo más pequeño que vista: y centrada")
  local b = small:getVisibleBounds(50)
  near(b.x, 260 - 640 - 50, 1e-6, "bounds ampliados x"); near(b.w, 2 * (640 + 50), 1e-6, "bounds ampliados w")
end)

-- === 3. Scene ===
test("Scene: alta, culling y reutilización de la salida", function()
  local scene = Scene.new({ width = 1000, height = 800, cellSize = 200 })
  local m = { id = 1, width = 40, height = 40 }
  local e1 = scene:add({ material = m, x = 100, y = 100, solid = true })
  local e2 = scene:add({ material = m, x = 900, y = 700 })
  local e3 = scene:add({ material = m, x = 500, y = 500, dynamic = true, scale = 2 })
  eq(scene:getEntityCount(), 3, "número de entidades")
  near(e1.boundRadius, 0.5 * math.sqrt(40 * 40 + 40 * 40), 1e-6, "boundRadius")
  near(e3.boundRadius, 0.5 * math.sqrt(80 * 80 + 80 * 80), 1e-6, "boundRadius con escala")
  local out = { "sobra" }
  local vis = scene:collectVisible({ x = 0, y = 0, w = 100, h = 100 }, out)
  eq(vis, out, "collectVisible reutiliza la tabla")
  eq(#vis, 1, "solo una entidad visible"); eq(vis[1], e1, "entidad visible correcta")
  local all = scene:collectVisible({ x = -1000, y = -1000, w = 4000, h = 4000 })
  eq(#all, 3, "todas visibles")
  local seen = {}
  for _, e in ipairs(all) do
    expect(not seen[e.id], "entidad duplicada en collectVisible")
    seen[e.id] = true
  end
  local far = scene:collectVisible({ x = 600, y = 400, w = 100, h = 100 })
  expect(#far == 0, "nada visible lejos")

  -- Baja de entidades: dinámica (lista aparte) y estática (rejilla).
  expect(scene:remove(e3), "remove entidad dinámica")
  eq(scene:getEntityCount(), 2, "total tras quitar la dinámica")
  expect(not scene:remove(e3), "quitar dos veces devuelve false")
  expect(scene:remove(e1), "remove entidad estática")
  eq(scene:getEntityCount(), 1, "total tras quitar la estática")
  local visAfter = scene:collectVisible({ x = 0, y = 0, w = 100, h = 100 })
  eq(#visAfter, 0, "la entidad estática quitada ya no es visible")
  local allAfter = scene:collectVisible({ x = -1000, y = -1000, w = 4000, h = 4000 })
  eq(#allAfter, 1, "solo queda e2")
  eq(allAfter[1], e2, "la entidad restante es e2")
end)

test("Scene: colisiones circulares con compensación y deduplicación", function()
  local scene = Scene.new({ width = 2000, height = 2000, cellSize = 128 })
  local m = { id = 2, width = 32, height = 32 }
  local big = scene:add({
    material = m, x = 500, y = 500, solid = true, collisionRadius = 70,
    collisionOffsetY = 160, boundRadius = 40,
  })
  scene:add({ material = m, x = 520, y = 680, solid = false, collisionRadius = 90, collisionOffsetY = 20 })
  local hits = scene:queryCircle(500, 660, 5)
  eq(#hits, 1, "solo el sólido, una vez")
  eq(hits[1], big, "sólido correcto")
  eq(#scene:queryCircle(500, 500, 5), 0, "el centro del sprite no es el centro de colisión")
  local hits2 = scene:queryCircle(500, 660, 5, hits)
  eq(hits2, hits, "queryCircle reutiliza la tabla")
  eq(#scene:queryCircle(900, 900, 10), 0, "lejos no hay colisiones")
  expect(scene:getEntityCount() == 2, "entidades")
end)

-- === 4. Materials ===
test("Materials: identificadores, quads y mosaico", function()
  local data = love.image.newImageData(8, 8)
  local img = love.graphics.newImage(data)
  local data2 = love.image.newImageData(8, 8)
  local nrm = love.graphics.newImage(data2)
  local m1 = Materials.new({ name = "prueba", texture = img, normal = nrm, order = 7, width = 64, height = 32 })
  local m2 = Materials.new({ name = "otro", texture = img })
  expect(m1.id ~= m2.id, "los ids deben ser únicos")
  eq(m1.width, 64, "ancho lógico"); eq(m1.height, 32, "alto lógico"); eq(m1.order, 7, "order")
  eq(m2.order, 10, "order por defecto")
  expect(m1.quad ~= nil and m1.normalQuad ~= nil, "quads creados")
  eq(m1.emissionQuad, nil, "sin emisión no hay emissionQuad")
  local vx, vy, vw, vh = m1.quad:getViewport()
  eq(vw, 64, "quad ancho"); eq(vh, 32, "quad alto")
  local wrapMat = Materials.new({ name = "suelo", texture = img, wrap = "repeat" })
  eq(wrapMat.texture:getWrap(), "repeat", "wrap repeat aplicado")
  local tq = Materials.tiledQuad(wrapMat, 300, 200)
  local tx, ty, tw, th = tq:getViewport()
  eq(tw, 300, "quad mosaico ancho"); eq(th, 200, "quad mosaico alto")
  eq(tq:getTextureDimensions(), 8, "dimensión de textura del mosaico")
end)

-- === 5. Mundo de la demo ===
local mats, World, onnx
local worldInstance

test("Mundo: carga de texturas procedurales", function()
  local Textures = require("src.demo.textures")
  World = require("src.demo.world")
  onnx = require("lua.ai.onnx")
  mats = Textures.load()
  local names = { "ground", "tree", "bush", "rock", "tuft", "crate", "pillar", "runePillar", "crystal", "brazier", "player", "wisp", "glow" }
  local ids = {}
  for _, n in ipairs(names) do
    local m = mats[n]
    expect(m, "falta el material " .. n)
    expect(m.texture, "material sin textura: " .. n)
    expect(not ids[m.id], "id de material duplicado: " .. n)
    ids[m.id] = true
  end
  expect(mats.ground.normal ~= nil, "el suelo debe tener mapa de normales")
  expect(mats.crate.normal ~= nil and mats.crate.emission == nil, "caja con normales y sin emisión")
  local normals = love.graphics.newCanvas(128, 128)
  love.graphics.push("all")
  love.graphics.setCanvas(normals)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.draw(mats.crate.normal)
  love.graphics.pop()
  local pixels = normals:newImageData()
  local _, lidNormalY = pixels:getPixel(60, 36)
  local _, frontNormalY = pixels:getPixel(60, 86)
  expect(lidNormalY < 0.4 and frontNormalY > 0.8, "crate lid and front respond to light at different angles")
  expect(mats.player.emission ~= nil and mats.crystal.emission ~= nil, "jugador y cristal con emisión")
  eq(mats.ground.wrap, "repeat", "suelo con wrap repeat")
end)

test("Mundo: composición, aforo y luces", function()
  worldInstance = World.new(mats, { width = 1280, height = 720 })
  local world = worldInstance
  local counts = world.counts
  local total = world.scene:getEntityCount()
  expect(total >= 620, "se esperaban 620+ sprites y hay " .. total)
  eq(#world.lights, 10, "número de luces")
  print(string.format("  Mundo: %d sprites, %d luces · %d árboles, %d arbustos, %d rocas, %d matujos, %d cajas, %d pilares, %d rúnicos, %d cristales extra",
    total, #world.lights, counts.trees, counts.bushes, counts.rocks, counts.tufts, counts.crates, counts.pillars, counts.runePillars, counts.extraCrystals))
  expect(counts.trees >= 60, "árboles: " .. tostring(counts.trees))
  expect(counts.bushes >= 100, "arbustos: " .. tostring(counts.bushes))
  expect(counts.rocks >= 100, "rocas: " .. tostring(counts.rocks))
  expect(counts.tufts >= 200, "matujos: " .. tostring(counts.tufts))
  expect(counts.crates >= 16, "cajas: " .. tostring(counts.crates))
  expect(counts.pillars >= 6, "pilares: " .. tostring(counts.pillars))
  expect(counts.runePillars >= 12, "pilares rúnicos: " .. tostring(counts.runePillars))
  expect(counts.braziers == 4, "braseros: " .. tostring(counts.braziers))
  expect(counts.crystalClusters == 3, "racimos: " .. tostring(counts.crystalClusters))
  expect(counts.extraCrystals >= 20, "cristales sueltos: " .. tostring(counts.extraCrystals))

  local all = world.scene:collectVisible({ x = -10000, y = -10000, w = 20000, h = 20000 })
  eq(#all, total, "collectVisible global coincide con el total")
  local byMat = {}
  local solids = {}
  for _, e in ipairs(all) do
    local n = e.material.name
    byMat[n] = (byMat[n] or 0) + 1
    if e.solid then solids[#solids + 1] = e end
  end
  eq(byMat.tuft, counts.tufts, "conteo de matujos en escena")
  eq(byMat.crate, counts.crates, "conteo de cajas en escena")
  eq(byMat.tree, counts.trees, "conteo de árboles en escena")
  eq(byMat.runePillar, counts.runePillars, "conteo de pilares rúnicos en escena")
  eq(byMat.player, 1, "un jugador"); eq(byMat.wisp, 2, "dos orbes")
  expect(#solids > 150, "debe haber bastantes sólidos (" .. #solids .. ")")

  -- Todos los sólidos tienen su círculo de colisión dentro del mundo.
  for _, e in ipairs(solids) do
    local cx, cy = e.x, e.y + (e.collisionOffsetY or 0)
    expect(cx >= 0 and cx <= world.W, "sólido fuera del mundo en x: " .. tostring(cx) .. " (" .. e.material.name .. ")")
    expect(cy >= 0 and cy <= world.H, "sólido fuera del mundo en y: " .. tostring(cy) .. " (" .. e.material.name .. ")")
    expect(e.collisionRadius > 0, "sólido sin radio de colisión")
  end

  -- El punto de aparición está libre.
  local hits = world.scene:queryCircle(World.SPAWN_X, World.SPAWN_Y, World.PLAYER_RADIUS)
  eq(#hits, 0, "el spawn del jugador debe estar libre de sólidos")
  -- La cámara enfoca al jugador un poco por encima del centro (pies - alto - 22).
  local camY = World.SPAWN_Y - World.PLAYER_FOOT - 22
  near(world.camera.x, World.SPAWN_X, 1, "cámara inicial x"); near(world.camera.y, camY, 1, "cámara inicial y")
  expect(world.frame.floor and world.frame.floor.material == mats.ground, "suelo enmarcado")
  eq(world:getFrame().debugMode, 0, "modo de depuración inicial")
end)

test("Mundo: movimiento, colisiones, orbes y luces", function()
  local world = worldInstance
  world:reset()
  local startX, startY = world.feetX, world.feetY
  for _ = 1, 20 do world:update(1 / 60, { mx = 1, my = 0 }) end
  expect(world.feetX - startX > 40, "el jugador debe avanzar hacia la derecha (" .. (world.feetX - startX) .. ")")
  near(world.feetY, startY, 1e-6, "sin desplazamiento vertical")
  expect(math.abs(world.player.x - world.feetX) < 1e-9, "el sprite sigue al jugador en x")

  -- El farol acompaña al jugador.
  local lantern
  for _, l in ipairs(world.lights) do if l.kind == "lantern" then lantern = l end end
  expect(lantern, "debe existir la luz del farol")
  near(lantern.x, world.player.x + 21.5 * World.PLAYER_SCALE, 3, "farol junto al jugador")

  -- Los orbes orbitan y sus luces los siguen.
  local w1, light1 = world.wisps[1], world.wisps[1].light
  local px, py = w1.entity.x, w1.entity.y
  for _ = 1, 30 do world:update(1 / 60, nil) end
  expect(math.abs(w1.entity.x - px) + math.abs(w1.entity.y - py) > 2, "el orbe debe moverse")
  near(light1.x, w1.entity.x, 1e-6, "luz del orbe x"); near(light1.y, w1.entity.y, 1e-6, "luz del orbe y")

  -- Parpadeo: la intensidad varía respecto a la base.
  local brazier
  for _, l in ipairs(world.lights) do if l.kind == "brazier" then brazier = l; break end end
  expect(brazier, "debe existir un brasero")
  local dist = 0
  for _ = 1, 30 do
    world:update(1 / 60, nil)
    dist = math.max(dist, math.abs(brazier.intensity - brazier.baseIntensity))
  end
  expect(dist > 0.005 and dist < 0.2, "parpadeo del brasero dentro de rango (" .. dist .. ")")

  -- Colisión: _resolve saca al jugador de un sólido aislado.
  local all = world.scene:collectVisible({ x = -10000, y = -10000, w = 20000, h = 20000 })
  local solids = {}
  for _, e in ipairs(all) do if e.solid then solids[#solids + 1] = e end end
  local best, bestGap = nil, -1
  for i, e in ipairs(solids) do
    local ex, ey = e.x, e.y + (e.collisionOffsetY or 0)
    local gap = 1e9
    for j, o in ipairs(solids) do
      if i ~= j then
        local ox, oy = o.x, o.y + (o.collisionOffsetY or 0)
        local d = math.sqrt((ex - ox) ^ 2 + (ey - oy) ^ 2) - e.collisionRadius - o.collisionRadius
        if d < gap then gap = d end
      end
    end
    if gap > bestGap then best, bestGap = e, gap end
  end
  expect(best and bestGap > 30, "debe haber algún sólido aislado")
  local bx, by = best.x, best.y + (best.collisionOffsetY or 0)
  local rx, ry = world:_resolve(bx, by)
  local moved = math.sqrt((rx - bx) ^ 2 + (ry - by) ^ 2)
  near(moved, World.PLAYER_RADIUS + best.collisionRadius, 0.5, "distancia de expulsión del sólido")
  local after = world.scene:queryCircle(rx, ry, World.PLAYER_RADIUS - 0.01)
  eq(#after, 0, "tras resolver no debe quedar ningún sólido solapado (se permite contacto)")

  -- Límites del mundo.
  local cx, cy = world:_resolve(-500, 99999)
  eq(cx, 34, "límite izquierdo"); eq(cy, world.H - 34, "límite inferior")
end)

test("Mundo: zoom, vista de depuración y reinicio", function()
  local world = worldInstance
  world:reset()
  world:zoomAt(1.2, 640, 360)
  near(world.camera.zoom, 1.2, 1e-9, "zoom tras rueda")
  world:zoomAt(50, 640, 360)
  near(world.camera.zoom, 1.8, 1e-9, "zoom máximo")
  world:setDebugView(4)
  eq(world:getFrame().debugMode, 4, "modo de depuración aplicado al frame")
  world:setDebugView(0)
  for _ = 1, 25 do world:update(1 / 60, { mx = 0, my = 1 }) end
  expect(world.feetY > World.SPAWN_Y + 30, "el jugador avanza hacia abajo")
  world:reset()
  eq(world.feetX, World.SPAWN_X, "reset x"); eq(world.feetY, World.SPAWN_Y, "reset y")
  near(world.camera.zoom, 1.0, 1e-9, "reset zoom")
  world:update(1 / 60, nil)
  local camY = World.SPAWN_Y - World.PLAYER_FOOT - 22
  near(world.camera.x, World.SPAWN_X, 1, "cámara recentrada x"); near(world.camera.y, camY, 1, "cámara recentrada y")
end)

test("Mundo: luz de barrido recorre la vista e ilumina", function()
  local world = World.new(mats, { width = 1280, height = 720 })
  eq(#world.lights, 10, "sin barrido por defecto")
  local total0 = world.scene:getEntityCount()
  eq(world:setSweep(true), true, "setSweep(true)")
  eq(#world.lights, 11, "11 luces con barrido")
  eq(world.scene:getEntityCount(), total0 + 1, "halo del barrido añadido")
  local sweep
  for _, l in ipairs(world.lights) do if l.kind == "sweep" then sweep = l end end
  expect(sweep, "luz de barrido presente")
  local cam = world.camera
  local amp = 640 - 130 -- media anchura visible (1280 / 2) menos el margen
  local minDx, maxDx = math.huge, -math.huge
  local glow = world.sweep.glow
  for _ = 1, 400 do
    world:update(1 / 60, nil)
    local dx = sweep.x - cam.x
    if dx < minDx then minDx = dx end
    if dx > maxDx then maxDx = dx end
    near(glow.x, sweep.x, 1e-6, "halo sigue al barrido x")
    near(glow.y, sweep.y, 1e-6, "halo sigue al barrido y")
    local halfW, halfH = cam.viewportWidth / (2 * cam.zoom), cam.viewportHeight / (2 * cam.zoom)
    expect(math.abs(dx) <= halfW and math.abs(sweep.y - cam.y) <= halfH, "barrido dentro de la vista")
  end
  -- 400 fotogramas = 6,67 s > un periodo (2π ≈ 6,28 s): recorre ambos extremos.
  expect(minDx < -amp * 0.95, "alcanza el extremo izquierdo (" .. minDx .. ")")
  expect(maxDx > amp * 0.95, "alcanza el extremo derecho (" .. maxDx .. ")")
  near(sweep.intensity, 1.35, 1e-9, "intensidad del barrido")

  -- En render: la luz extra se contabiliza entre las visibles.
  local renderer = Renderer.new(1280, 720)
  world:setViewport(1280, 720)
  cam:moveTo(World.SPAWN_X, World.SPAWN_Y - World.PLAYER_FOOT - 22)
  world:update(1 / 60, nil)
  local stats = renderer:render(world.scene, cam, world:getFrame())
  eq(stats.totalLights, 11, "render con 11 luces")
  eq(stats.visibleLights, 11, "las 11 luces son visibles en el spawn")

  -- Desactivar: vuelve a 10 luces y retira el halo.
  eq(world:setSweep(false), false, "setSweep(false)")
  eq(#world.lights, 10, "10 luces tras desactivar")
  eq(world.scene:getEntityCount(), total0, "halo retirado")
  eq(world.sweep.glow, nil, "sin halo")
  eq(world:setSweep(), true, "alternar con setSweep()")
  eq(world:setSweep(), false, "alternar de nuevo")
end)

-- === 6. Pipeline diferido y renderer ===
test("Deferred: canvases HDR y modo de respaldo", function()
  local d = Deferred.new(320, 180)
  eq(type(d.hdr), "boolean", "hdr booleano")
  for _, k in ipairs({ "diffuse", "normal", "emission", "light", "scene" }) do
    local c = d:getCanvas(k)
    expect(c ~= nil, "canvas " .. k)
    local w, h = c:getDimensions()
    eq(w, 320, "ancho canvas " .. k); eq(h, 180, "alto canvas " .. k)
  end
  local fb = Deferred.new(320, 180, { allowHDR = false })
  eq(fb.hdr, false, "respaldo sin HDR")
  local c = fb:getCanvas("light")
  expect(c ~= nil, "canvas de luz en respaldo")
  fb:resize(640, 360)
  eq(fb.width, 640, "resize ancho"); eq(fb.height, 360, "resize alto")
  local w, h = fb:getCanvas("diffuse"):getDimensions()
  eq(w, 640, "canvas redimensionado")
  fb:resize(640, 360) -- sin cambios, no debe fallar
end)

test("PostFX: LUT procedural y bloom multinivel con umbral suave", function()
  local PostFX = require("src.engine.postfx")
  local lut = PostFX.makeLUT(function(r, g, b) return b, r, g end)
  local lw, lh = lut:getDimensions()
  eq(lw, 1024, "ancho LUT"); eq(lh, 32, "alto LUT")
  local carrier = love.graphics.newCanvas(1024, 32)
  love.graphics.push("all")
  love.graphics.setCanvas(carrier)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.setShader()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(lut)
  love.graphics.pop()
  local data = carrier:newImageData()
  local r, g, b = data:getPixel(32 * 10 + 15, 15)
  near(r, 10 / 31, 0.02, "LUT canal rojo = azul de entrada")
  near(g, 15 / 31, 0.02, "LUT canal verde = rojo de entrada")
  near(b, 15 / 31, 0.02, "LUT canal azul = verde de entrada")
  data:release(); carrier:release(); lut:release()

  local hdr = false
  local ok = pcall(love.graphics.newCanvas, 4, 4, { format = "rgba16f" })
  if ok then hdr = true end
  local postfx = PostFX.new()
  postfx:resize(64, 32, hdr)
  eq(postfx.levels, 6, "seis niveles de bloom")
  local scene = love.graphics.newCanvas(64, 32, { format = hdr and "rgba16f" or "rgba8" })
  local function fill(v)
    love.graphics.push("all")
    love.graphics.setCanvas(scene)
    love.graphics.clear(v, v, v, 1)
    love.graphics.pop()
  end
  local function mipValue(canvas)
    local probe = love.graphics.newCanvas(1, 1)
    love.graphics.push("all")
    love.graphics.setCanvas(probe)
    love.graphics.setShader()
    love.graphics.draw(canvas, 0, 0, 0, 1 / canvas:getWidth(), 1 / canvas:getHeight())
    love.graphics.pop()
    local img = probe:newImageData()
    local value = img:getPixel(0, 0)
    img:release(); probe:release()
    return value
  end
  -- Escena oscura: el umbral deja el bloom prácticamente a cero.
  fill(0.2)
  local bloom, calls, levels = postfx:renderBloom(scene, { levels = 6, threshold = 0.65, softness = 0.2 })
  eq(levels, 6, "niveles usados"); eq(calls, 11, "pases de la pirámide (6 abajo + 5 arriba)")
  eq(bloom:getWidth(), 32, "mip 1 a media resolución")
  local dim = mipValue(bloom)
  expect(dim < 0.05, "escena bajo el umbral no genera bloom (" .. tostring(dim) .. ")")
  -- Escena brillante: el mip acumulado supera holgadamente el umbral.
  fill(1.0)
  bloom = postfx:renderBloom(scene, { levels = 6, threshold = 0.65, softness = 0.2 })
  local bright = mipValue(bloom)
  expect(bright > 0.5, "escena brillante alimenta el bloom (" .. tostring(bright) .. ")")
  scene:release(); postfx:release()
end)

test("PostFX: composición con LUT, distorsión y vistas de depuración", function()
  local d = Deferred.new(64, 64, { allowHDR = false })
  local g = love.graphics
  local target = g.newCanvas(64, 64, { format = "rgba8" })
  local function read(canvas, x, y)
    local img = canvas:newImageData()
    local r, gg, b = img:getPixel(x, y)
    img:release()
    return r, gg, b
  end
  local function fillLayers(r, gg, b, a)
    g.push("all")
    g.setCanvas(d:getCanvas("diffuse")); g.clear(r, gg, b, a or 1)
    g.setCanvas(d:getCanvas("normal")); g.clear(0.5, 0.5, 1, 1)
    g.setCanvas(d:getCanvas("emission")); g.clear(0, 0, 0, 1)
    g.setCanvas(d:getCanvas("light")); g.clear(0, 0, 0, 1)
    g.pop()
  end

  -- 1) Composición neutra: diffuse blanco * ambiente blanco = escena HDR clara.
  fillLayers(1, 1, 1)
  d:composeScene({ ambient = { 1, 1, 1 }, emissionIntensity = 0 })
  d:present({ target = target, exposure = 1, vignette = 0, grain = 0, aberration = 0, time = 0 })
  local nr, ng, nb = read(target, 32, 32)
  expect(nr > 0.7 and ng > 0.7 and nb > 0.7, "composición neutra clara")
  -- 2) LUT roja: se aplica en el pase final.
  local redLut = Deferred.makeLUT(function() return 1, 0, 0 end)
  d:present({ target = target, exposure = 1, vignette = 0, grain = 0, aberration = 0,
    lut = redLut, lutMix = 1, time = 0 })
  local rr, rg = read(target, 32, 32)
  expect(rr > 0.8 and rg < 0.1, "la LUT tiñe la composición")
  -- 3) La vista de depuración (albedo) se salta el posprocesado.
  d:present({ target = target, debugMode = 1, lut = redLut, lutMix = 1, time = 0 })
  local dr, dg = read(target, 32, 32)
  expect(dr > 0.9 and dg > 0.9, "debugMode ignora LUT y posproceso")
  redLut:release()

  -- 4) Distorsión en pantalla: una columna blanca se desplaza un píxel.
  fillLayers(0, 0, 0)
  g.push("all")
  g.setCanvas(d:getCanvas("diffuse")); g.setColor(1, 1, 1, 1); g.rectangle("fill", 10, 0, 1, 64)
  g.pop()
  d:composeScene({ ambient = { 1, 1, 1 }, emissionIntensity = 0 })
  d:present({ target = target, exposure = 1, vignette = 0, grain = 0, aberration = 0, time = 0 })
  local x10 = read(target, 10, 32)
  expect(x10 > 0.5, "columna blanca en x=10 sin distorsión")
  local drawn = d:renderDistortion(nil, function()
    g.setColor(1, 0, 0, 1)
    g.rectangle("fill", 0, 0, 64, 64)
  end)
  expect(drawn, "buffer de distorsión disponible")
  d:present({ target = target, exposure = 1, vignette = 0, grain = 0, aberration = 0,
    distortion = true, time = 0 })
  local moved = read(target, 9, 32)
  local vacated = read(target, 10, 32)
  expect(moved > 0.5 and vacated < 0.2, "la distorsión desplaza la muestra un píxel")
  target:release()
end)

test("Renderer: estadísticas de culling, lotes y luces", function()
  local world = worldInstance
  local renderer = Renderer.new(640, 360)
  world:setViewport(640, 360)
  world:reset()
  world.camera:moveTo(World.SPAWN_X, World.SPAWN_Y - World.PLAYER_FOOT - 22)
  local stats = renderer:render(world.scene, world.camera, world:getFrame())
  local total = world.scene:getEntityCount()
  eq(stats.totalSprites, total, "total de sprites")
  eq(stats.totalLights, 10, "total de luces")
  -- Con la vista reducida a 640×360, los cristales lejanos quedan fuera de cuadro.
  expect(stats.visibleLights >= 8 and stats.visibleLights <= 10, "luces visibles en el spawn: " .. stats.visibleLights)
  expect(stats.visibleSprites > 80 and stats.visibleSprites < total, "culling activo en el spawn (" .. stats.visibleSprites .. "/" .. total .. ")")
  expect(stats.drawCalls >= 10, "draw calls (" .. stats.drawCalls .. ")")
  expect(stats.batches >= 5, "SpriteBatch usados (" .. stats.batches .. ")")
  expect(stats.groups >= 5, "grupos capa+material (" .. stats.groups .. ")")
  expect(stats.batches <= stats.groups * 3, "no hay más lotes que grupos × pasadas")
  eq(renderer.stats, stats, "las estadísticas se reutilizan")

  -- Esquina del mundo: se reduce el número de luces visibles y sigue habiendo culling.
  world.camera:moveTo(640, 360)
  local s2 = renderer:render(world.scene, world.camera, world:getFrame())
  expect(s2.visibleSprites > 0 and s2.visibleSprites < total - 100, "en la esquina también hay culling (" .. s2.visibleSprites .. "/" .. total .. ")")
  expect(s2.visibleLights < 10, "en la esquina hay menos luces visibles (" .. s2.visibleLights .. ")")
  expect(s2.visibleLights >= 1, "al menos una luz alcanza la esquina")

  -- Las cinco vistas se dibujan sin error.
  for v = 0, 4 do
    world:setDebugView(v)
    local sv = renderer:render(world.scene, world.camera, world:getFrame())
    expect(sv.drawCalls > 0, "vista " .. v .. " dibujada")
  end
  world:setDebugView(0)

  -- Redimensionado.
  renderer:resize(800, 450)
  world:setViewport(800, 450)
  eq(renderer.deferred.width, 800, "renderer redimensionado")
  local w, h = renderer.deferred:getCanvas("light"):getDimensions()
  eq(w, 800, "canvas de luz redimensionado"); eq(h, 450, "canvas de luz redimensionado (alto)")
  local s3 = renderer:render(world.scene, world.camera, world:getFrame())
  expect(s3.visibleSprites > 0, "render tras redimensionar")
end)

-- === 7. Aplicación (entrada, teclas, rueda) ===
test("App: creación, teclas F1/F2, rueda y actualización", function()
  local App = require("src.app")
  local app = App.new({ view = 1, hud = false, audio = false })
  eq(app.view, 1, "vista inicial"); eq(app.showHud, false, "HUD oculto")
  eq(app.world:getFrame().debugMode, 1, "vista aplicada al mundo")
  eq(app.interactive, true, "modo interactivo")
  app:keypressed("f2")
  eq(app.view, 2, "F2 cambia la vista"); eq(app.world:getFrame().debugMode, 2, "F2 aplica la vista")
  app:keypressed("f1"); eq(app.showHud, true, "F1 alterna el HUD")
  local z0 = app.world.camera.zoom
  app:wheelmoved(0, 3); expect(app.world.camera.zoom > z0, "la rueda acerca la cámara")
  app:wheelmoved(0, -3); near(app.world.camera.zoom, z0, 1e-6, "la rueda aleja la cámara")
  app.world:setDebugView(0)
  app:update(1 / 60)
  app:draw()
  expect(app.frameCount == 1 and app.drawCount == 1, "update/draw contabilizados")
  expect(app.renderer.deferred.width == 1280, "renderer a tamaño de ventana")
  app:keypressed("f4")
  expect(app.lightInspector and app.lighting, "F4 opens the lighting inspector")
  app.lighting.values = {}
  app:keypressed("f3")
  expect(app.depthPivots, "F3 enables the depth overlay")
  app:draw()
  expect(app.renderer.stats.shadowPairs > 0, "enhanced renderer receives occluders")
  app:keypressed("escape")
  expect(not app.lightInspector, "Escape closes the inspector")
  app.world.lightingWalls = { { 100, 100, 120, 160 } }
  local wallX = app.world:_resolve(95, 125)
  expect(wallX <= 87.01, "occluder wall blocks the player")
  -- La tecla L activa/desactiva la luz de barrido.
  local nLights = #app.world.lights
  app:keypressed("l")
  expect(app.world.sweep.enabled and #app.world.lights == nLights + 1, "L activa el barrido")
  app:keypressed("l")
  expect(not app.world.sweep.enabled and #app.world.lights == nLights, "L desactiva el barrido")
  -- La opción --sweep la activa al crear la aplicación.
  local app2 = App.new({ sweep = true, hud = false, audio = false })
  expect(app2.world.sweep.enabled, "opts.sweep activa el barrido")
  eq(#app2.world.lights, 11, "App con 11 luces")
end)

-- === 8. ONNX Runtime ===
test("ONNX: disponibilidad y metadatos del modelo", function()
  local ok, info = onnx.is_available()
  expect(ok, "ONNX Runtime no disponible: " .. tostring(info))
  expect(type(info) == "table", "info debe ser una tabla")
  expect(tostring(info.runtime):match("%d+%.%d+") ~= nil, "versión de runtime: " .. tostring(info.runtime))
  expect(type(info.api_version) == "number" and info.api_version >= 1, "versión de API")
  expect(tostring(info.library):lower():find("onnxruntime", 1, true) ~= nil, "biblioteca cargada: " .. tostring(info.library))
  local root = love.filesystem.getSource()
  local model = onnx.load_model(root .. "/tests/fixtures/tiny_add.onnx")
  eq(#model.inputs, 1, "una entrada"); eq(#model.outputs, 1, "una salida")
  eq(model.inputs[1].name, "x", "nombre de entrada"); eq(model.inputs[1].dtype, "float32", "tipo de entrada")
  listNear(model.inputs[1].shape, { 2, 2 }, 0, "forma de entrada")
  eq(model.outputs[1].name, "y", "nombre de salida"); eq(model.outputs[1].dtype, "float32", "tipo de salida")
  listNear(model.outputs[1].shape, { 2, 2 }, 0, "forma de salida")
  model:release()
end)

test("ONNX: inferencia por nombre, posicional y atajo", function()
  -- tiny_add.onnx calcula y = x + [[1, 2], [3, 4]] (sesgo constante).
  local root = love.filesystem.getSource()
  local f = assert(io.open(root .. "/tests/fixtures/tiny_add.onnx", "rb"))
  local bytes = f:read("*a"); f:close()
  local model = onnx.load_model_from_bytes(bytes)
  local r1 = model:run({ data = { 1, 2, 3, 4 }, shape = { 2, 2 } })
  listNear(r1.outputs[1].data, { 2, 4, 6, 8 }, 1e-6, "atajo")
  eq(r1.outputs[1].name, "y", "salida y"); eq(r1.outputs[1].dtype, "float32", "dtype de salida")
  listNear(r1.outputs[1].shape, { 2, 2 }, 0, "forma de salida")
  eq(r1.by_name.y, r1.outputs[1], "by_name"); eq(r1[1], r1.outputs[1], "índice 1")
  local r2 = model:run({ x = { data = { 10, -5, 0.5, 3 }, shape = { 2, 2 } } })
  listNear(r2.outputs[1].data, { 11, -3, 3.5, 7 }, 1e-6, "por nombre")
  local r3 = onnx.run(model, { { data = { 1, 1, 1, 1 }, shape = { 2, 2 } } })
  listNear(r3.outputs[1].data, { 2, 3, 4, 5 }, 1e-6, "posicional + onnx.run")
  -- Reutilización de la sesión.
  for i = 1, 3 do
    local r = model:run({ data = { i, 0, 0, i }, shape = { 2, 2 } })
    listNear(r.outputs[1].data, { i + 1, 2, 3, i + 4 }, 1e-6, "reuso " .. i)
  end
  model:release()
end)

test("ONNX: errores de entrada y liberación", function()
  local root = love.filesystem.getSource()
  local model = onnx.load_model(root .. "/tests/fixtures/tiny_add.onnx", { intra_threads = 1 })
  expectError(function() model:run({ data = { 1, 2, 3 }, shape = { 2, 2 } }) end, "4 elementos", "datos insuficientes")
  expectError(function() model:run({ data = { 1, 2, 3, 4 }, shape = { 2, 3 } }) end, "dimensión 2", "dimensión incorrecta")
  expectError(function() model:run({ data = { 1, 2, 3, 4 }, shape = { 2 } }) end, "espera 2 elementos", "rango incorrecto")
  expectError(function() model:run({}) end, "falta la entrada", "entrada ausente")
  expectError(function() model:run({ { data = { 1, 2, 3, 4 }, shape = { 2, 2 } }, { data = { 1, 2, 3, 4 }, shape = { 2, 2 } } }) end, "espera 1 entradas", "demasiadas entradas")
  expectError(function() model:run(42) end, "tabla de entradas", "entrada no tabla")
  expectError(function() model:run({ data = "nope", shape = { 2, 2 } }) end, "data", "datos no tabla")
  -- Tras un error la sesión sigue siendo utilizable.
  local r = model:run({ data = { 5, 6, 7, 8 }, shape = { 2, 2 } })
  listNear(r.outputs[1].data, { 6, 8, 10, 12 }, 1e-6, "reuso tras error")
  model:release()
  model:release() -- idempotente
  expectError(function() model:run({ data = { 1, 2, 3, 4 }, shape = { 2, 2 } }) end, "liberado", "modelo liberado")
  expectError(function() onnx.load_model(root .. "/tests/no_existe.onnx") end, "no se pudo abrir", "modelo inexistente")
  expectError(function() onnx.load_model_from_bytes("esto no es un modelo") end, "no se pudo cargar", "bytes inválidos")
end)

test("ONNX: apagado y reinicialización", function()
  onnx.shutdown()
  local ok, info = onnx.is_available()
  expect(ok, "no se pudo reinicializar ONNX Runtime: " .. tostring(info))
  local root = love.filesystem.getSource()
  local model = onnx.load_model(root .. "/tests/fixtures/tiny_add.onnx")
  local r = model:run({ data = { 2, 4, 6, 8 }, shape = { 2, 2 } })
  listNear(r.outputs[1].data, { 3, 6, 9, 12 }, 1e-6, "inferencia tras reinicio")
  model:release()
  onnx.shutdown()
end)

-- === 9. Sprite Collider from ImageData (option A) ===
test("SpriteCollider: generates boxes from alpha channel", function()
  local SpriteCollider = require("src.engine.sprite_collider")
  
  -- Create synthetic ImageData with some opaque pixels
  local imageData = love.image.newImageData(10, 10)
  for y = 0, 9 do
    for x = 0, 9 do
      local alpha = ((x + y) % 2 == 0) and 1.0 or 0.3 -- Checkerboard pattern
      imageData:setPixel(x, y, 1, 0, 0, alpha)
    end
  end
  
  local boxes = SpriteCollider.fromImageData(imageData, { threshold = 0.5 })
  expect(#boxes > 0 and #boxes < 200, "Should generate multiple boxes but not explode")
  
  -- Verify basic geometry validity (all boxes positive dimensions)
  for i, box in ipairs(boxes) do
    expect(box.w > 0 and box.h > 0, "Box must have positive dimensions")
  end
end)

test("SpriteCollider: convex mesh preserves concavity, holes, islands and atlas pivots", function()
  local Collider = require("src.engine.sprite_collider")
  local image = love.image.newImageData(32, 24)
  for y = 0, 23 do
    for x = 0, 31 do
      local shape = x < 8 and y < 8 and (x < 3 or y >= 5)
      local ring = x >= 10 and x < 20 and y < 10 and (x < 12 or x >= 18 or y < 2 or y >= 8)
      local island = x >= 24 and x < 28 and y >= 2 and y < 6
      if shape or ring or island then image:setPixel(x, y, 1, 1, 1, 1) end
    end
  end
  local world = love.physics.newWorld()
  local body = love.physics.newBody(world, 0, 0)
  local _, fixtures, mesh = Collider.attachConvexMesh(body, image)
  local function at(parts, x, y)
    for _, fixture in ipairs(parts) do
      if fixture:testPoint(x, y) then return true end
    end
    return false
  end
  eq(#mesh.contours, 4)
  expect(at(fixtures, 1, 1))
  expect(not at(fixtures, 6, 2), "L-shaped notch remains empty")
  expect(at(fixtures, 11, 5))
  expect(not at(fixtures, 15, 5), "ring retains its hole")
  expect(at(fixtures, 25, 4))
  expect(not at(fixtures, 22, 4), "gap between islands remains empty")

  local cropped = love.physics.newBody(world, 0, 0)
  local _, clipped, polygon = Collider.attachConvexMesh(cropped, image, {
    rect = { x = 0, y = 0, w = 8, h = 8 }, pivotX = 1, pivotY = 2, scale = 2, merge = false,
  })
  expect(not polygon.exactCover and #clipped == 4, "concave outline uses triangles")
  expect(at(clipped, 1, -1))
  expect(not at(clipped, 10, 0))
  local optimized = Collider.buildConvexMesh(image, { rect = { x = 0, y = 0, w = 8, h = 8 } })
  expect(#optimized.pieces < #clipped, "L-shaped pieces merge without filling the notch")
  local _, atlasParts = Collider.attachConvexMesh(cropped, image, {
    rect = { x = 24, y = 2, w = 4, h = 4 }, pivotX = 2, pivotY = 2, scale = 2,
  })
  expect(at(atlasParts, 0, 0))
  expect(not at(atlasParts, 5, 0))
  world:destroy()
end)

test("SpriteCollider: simplification reduces stair steps within the pixel tolerance", function()
  local Collider = require("src.engine.sprite_collider")
  local image = love.image.newImageData(16, 16)
  for y = 0, 15 do
    for x = 0, y do image:setPixel(x, y, 1, 1, 1, 1) end
  end
  local before = Collider.buildConvexMesh(image, { merge = false })
  local after = Collider.buildConvexMesh(image, { tolerance = 1 })
  expect(#after.pieces < #before.pieces)
  local world = love.physics.newWorld()
  local body = love.physics.newBody(world, 0, 0)
  local _, fixtures = Collider.attachConvexMesh(body, image, { tolerance = 1 })
  for y = 0, 15 do
    for x = 0, 15 do
      local covered = false
      for _, fixture in ipairs(fixtures) do
        covered = covered or fixture:testPoint(x + 0.5, y + 0.5)
      end
      if x > y then expect(not covered, "simplification must not fill transparent space") end
      if x > 0 and y < 15 and x < y - 1 then expect(covered, "interior remains solid") end
    end
  end
  print(("Collider diagonal: %d → %d piezas"):format(#before.pieces, #after.pieces))
  local crate = love.image.newImageData("assets/examples/sprites/tiles-and-props/sprite_059.png")
  local oldCrate = Collider.buildConvexMesh(crate, { threshold = 0.6, merge = false })
  local newCrate = Collider.buildConvexMesh(crate, { threshold = 0.6, tolerance = 0.5 })
  expect(#newCrate.pieces <= #oldCrate.pieces)
  print(("Collider caja: %d → %d piezas"):format(#oldCrate.pieces, #newCrate.pieces))
  world:destroy()
end)

test("SpriteCollider: catalogue probes verify tips and gaps", function()
  local Review = require("src.demo.collider_review")
  for _, sprite in ipairs(Review.samples) do
    local geometry = Review.measure(sprite, 1.5)
    for _, probe in ipairs(sprite.probes) do
      local x, y = probe[1], probe[2]
      eq(Review.hit(geometry.base, x, y), probe[4], sprite[2] .. ": " .. probe[3])
      local hit = Review.hit(geometry.optimized, x, y)
      eq(hit, probe[4], "Optimizada: " .. sprite[2] .. ": " .. probe[3])
    end
    geometry.world:destroy()
    geometry.image:release()
  end
  local viewer = Review.new({})
  local canvas = love.graphics.newCanvas(960, 540)
  love.graphics.setCanvas(canvas)
  viewer:draw()
  love.graphics.setCanvas()
  viewer:release()
  canvas:release()
end)

test("SpriteCollider: attaches fixtures to body with filter options", function()
  local SpriteCollider = require("src.engine.sprite_collider")
  local Physics = require("src.engine.physics")
  
  local p = Physics.new()
  local body = p:addBody({ x = 100, y = 50 })
  
  -- Create ImageData with some shape
  local imageData = love.image.newImageData(20, 20)
  for rowY = 0, 19 do
    for colX = 0, 19 do
      local alpha = (rowY < 5 or rowY > 14) and 1.0 or ((colX >= 8 and colX <= 11) and 1.0 or 0)
      imageData:setPixel(colX, rowY, 1, 0, 0, alpha)
    end
  end
  
  local firstFixture = SpriteCollider.attach(body, imageData, {
    density = 2,
    friction = 0.5,
    restitution = 0.3,
    categoryBits = 4,
    maskBits = 65534,
    data = "spriteBody"
  })
  
  expect(firstFixture ~= nil, "attach should return first fixture")
  eq(firstFixture:getUserData(), "spriteBody", "userData propagated to all fixtures")
  near(firstFixture:getDensity(), 2, 1e-6)
  near(firstFixture:getFriction(), 0.5, 1e-6)
  near(firstFixture:getRestitution(), 0.3, 1e-6)
  
  local fixture = p:queryBounds(90, 40, 110, 60)[1]
  expect(fixture ~= nil and fixture:getUserData() == "spriteBody", 
         "Query should find attached sprite fixtures")
end)

-- === 10. Informes ===
test("Physics: fixed stepping, solid contacts and sensor events", function()
  local Physics = require("src.engine.physics")
  local p = Physics.new({ gravityY = 500 })
  local floor = p:addBody({ x = 0, y = 140 })
  p:addCollider(floor, "box", { width = 300, height = 20, data = "floor" })
  p:addCollider(p:addBody({ y = 60 }), "box", { width = 80, height = 20, sensor = true, data = "gate" })
  local ball = p:addBody({ type = "dynamic", bullet = true })
  p:addCollider(ball, "circle", { radius = 10, data = "ball" })

  eq(p:update(1 / 240), 0)
  eq(p:update(1 / 240), 1)
  for _ = 1, 180 do p:update(1 / 120) end
  near(ball:getY(), 120, 1)
  local beginSensor, endSensor, solid = false, false, false
  for _, e in ipairs(p:drainEvents()) do
    if e.sensor then
      expect(e.a == "gate" or e.b == "gate")
      beginSensor = beginSensor or e.kind == "begin"
      endSensor = endSensor or e.kind == "end"
    elseif e.kind == "begin" then
      solid = e.a == "floor" or e.b == "floor"
    end
  end
  expect(beginSensor and endSensor and solid)
  eq(#p:drainEvents(), 0)
  p:destroy()
end)

test("Physics: query filters, shapes and joint constructors", function()
  local p = require("src.engine.physics").new()
  local a = p:addBody()
  local b = p:addBody({ x = 60, type = "dynamic" })
  p:addCollider(a, "box", { x = 20, width = 10, height = 10, sensor = true, data = "trigger" })
  local polygon = p:addCollider(b, "polygon", {
    points = { -10, -10, 10, -10, 0, 10 }, data = "body", categoryBits = 2, maskBits = 4,
  })
  local category, mask = polygon:getFilterData()
  eq(category, 2)
  eq(mask, 4)
  p:addCollider(a, "edge", { points = { 0, 30, 30, 30 } })
  p:addCollider(a, "chain", { points = { 0, 50, 20, 50, 30, 60 } })
  eq(p:raycast(-10, 0, 100, 0).data, "body")
  eq(p:raycast(-10, 0, 100, 0, true).data, "trigger")
  eq(#p:queryBounds(13, -9, 28, 9), 1)
  local specs = {
    { "hinge", "revolute", { x = 30, y = 0 } },
    { "distance", "distance", { ax = 0, ay = 0, bx = 60, by = 0 } },
    { "spring", "distance", { ax = 0, ay = 0, bx = 60, by = 0, frequency = 3, dampingRatio = 0.4 } },
    { "slider", "prismatic", { x = 60, y = 0, axisX = 1, axisY = 0 } },
    { "weld", "weld", { x = 30, y = 0 } },
    { "rope", "rope", { ax = 0, ay = 0, bx = 60, by = 0, maxLength = 100 } },
  }
  for _, spec in ipairs(specs) do
    local joint = p:addJoint(spec[1], a, b, spec[3])
    eq(joint:getType(), spec[2])
    if spec[1] == "spring" then
      near(joint:getFrequency(), 3)
      near(joint:getDampingRatio(), 0.4)
    end
    p:update(1 / 120)
    joint:destroy()
  end
  p:destroy()
end)

test("Physics: capsule collider geometry and filters", function()
  local p = require("src.engine.physics").new({ gravityY = 0 })
  local body = p:addBody({ type = "static" })
  local fx = p:addCollider(body, "capsule",
    { radius = 10, length = 20, data = "capsuleBody", categoryBits = 8 })
  -- Capsule spans x in [-20, +20] (centres at +/-10), y in [-10, +10].
  local hit = p:raycast(-40, 0, 40, 0)
  expect(hit and hit.data == "capsuleBody", "horizontal ray must hit the capsule")
  -- A ray above the capsule (y=-30) must miss it.
  local miss = p:raycast(-40, -30, 40, -30)
  expect(miss == nil or miss.data ~= "capsuleBody", "ray above capsule must miss")
  local category = fx:getFilterData()
  eq(category, 8)
  p:destroy()
end)

test("Physics: interactive lab draws, advances and resets", function()
  expect(assert(CLI.parse({ "--physics-lab" })).physicsLab)
  local lab = require("src.demo.physics_lab").new()
  for _ = 1, 100 do lab:update(1 / 60) end
  expect(lab.sensorEntries > 0)
  lab:draw()
  lab:keypressed("p")
  expect(lab.paused)
  local speed = lab.rail:getMotorSpeed()
  lab:keypressed("m")
  near(lab.rail:getMotorSpeed(), -speed)
  lab:keypressed("b")
  local _, springVelocity = lab.springWeight:getLinearVelocity()
  expect(springVelocity > 0)
  for _ = 1, 120 do lab:update(1 / 120) end
  expect(lab.springWeight:getY() < 325, "spring brings the weight back toward equilibrium")
  lab:keypressed("r")
  eq(lab.sensorEntries, 0)
  expect(not lab.paused)
  lab.physics:destroy()
end)

test("Controller: jump windows and kinematic platform endpoints", function()
  local p = require("src.engine.physics").new()
  local Controller = require("src.engine.platformer_controller")
  local MovingPlatform = require("src.engine.moving_platform")
  local floor = p:addBody({ x = 70, y = 100 })
  p:addCollider(floor, "box", { width = 30, height = 10 })
  local body = p:addBody({ x = 70, y = 85, type = "dynamic", fixedRotation = true })
  p:addCollider(body, "box", { width = 14, height = 20 })
  local controller = Controller.new(p, body, { halfWidth = 7, halfHeight = 10, jumpSpeed = 300 })
  controller:step(0.01, 0)
  expect(controller.grounded)
  body:setPosition(100, 85)
  controller:step(0.01, 0)
  controller:pressJump()
  controller:step(0.01, 0)
  local _, coyoteJump = body:getLinearVelocity()
  near(coyoteJump, -300)
  controller:releaseJump()
  controller:step(0.01, 0)
  local _, shortJump = body:getLinearVelocity()
  near(shortJump, -135)

  controller:reset()
  body:setLinearVelocity(0, 0)
  controller:pressJump()
  controller:step(0.01, 0)
  body:setPosition(70, 85)
  controller:step(0.01, 0)
  local _, bufferedJump = body:getLinearVelocity()
  near(bufferedJump, -300)

  local mover = p:addBody({ type = "kinematic" })
  local motion = MovingPlatform.new(mover, 0, 40, 20, 40, 60)
  for _ = 1, 40 do p:update(p.step, function(dt) motion:plan(dt); motion:apply() end) end
  near(mover:getX(), 20, 0.02)
  p:update(p.step, function(dt) motion:plan(dt); motion:apply() end)
  expect(mover:getX() < 20)
  near(mover:getY(), 40)
  p:destroy()
end)

test("Platformer links: each pressure plate opens its own gate and waits for clearance", function(opts)
  local scene = require("src.demo.platformer").new({
    platformerObjects = opts.platformerObjects or "tests/fixtures/two_gates.csv",
    audio = false, screenshot = true,
  })
  for _, plate in ipairs(scene.instances.plate) do
    scene:reset()
    scene.crate:setPosition(plate.x, plate.y)
    scene:updateInteractions()
    for id, gate in pairs(scene.gates) do
      eq(gate:isActive(), id ~= plate.target, "only the linked gate opens")
    end
    local gate = scene.gates[plate.target]
    scene.player:setPosition(gate:getPosition())
    scene.crate:setPosition(scene.objects.crate.x, scene.objects.crate.y)
    scene:updateInteractions()
    expect(not gate:isActive(), "occupied gate stays open")
    scene.player:setPosition(80, 448)
    scene:updateInteractions()
    expect(gate:isActive(), "clear gate closes")
  end
end)

test("Platformer: gravity, jumps, pressure plate, lift, goal and respawn", function(opts)
  expect(assert(CLI.parse({ "--platformer" })).platformer)
  expectParseError({ "--platformer", "--physics-lab" }, "no pueden combinarse")
  local scene = require("src.demo.platformer").new({ platformerObjects = opts.platformerObjects, audio = false })
  local objects = scene.objects
  local function advance(frames, move)
    for _ = 1, frames do scene:update(1 / 120, move or 0) end
  end
  local function jumpHeight(short)
    scene:reset()
    advance(30)
    expect(scene.controller.grounded)
    local startY = scene.player:getY()
    scene:keypressed("space")
    advance(4)
    eq(scene.animations.player.state, "jump")
    if short then scene:keyreleased("space") end
    local top = scene.player:getY()
    for _ = 1, 100 do
      advance(1)
      top = math.min(top, scene.player:getY())
    end
    expect(scene.controller.grounded)
    return startY - top
  end
  expect(jumpHeight(false) > jumpHeight(true) + 35)
  advance(90, -1)
  near(scene.player:getX(), 41, 1)

  scene:reset()
  expect(scene.gate:isActive())
  advance(28, 1)
  local crateX = scene.crate:getX()
  advance(50)
  expect(scene.crate:getX() - crateX < 32, "crate slows down after the push")
  for _ = 1, 160 do
    advance(1, 1)
    if scene.platePressed then break end
  end
  expect(scene.crate:getX() > objects.crate.x, "player pushes the crate")
  expect(not scene.gate:isActive(), "crate activates the pressure plate")
  eq(scene.animations.portal.state, "opening")
  local sparks, gateWaves = scene.vfx:count("foreground")
  expect(sparks > 0 and gateWaves > 0, "opening gate emits sparks and waves")
  scene.player:setPosition(objects.gate.x, objects.gate.y + 29)
  scene.player:setLinearVelocity(0, 0)
  scene.crate:setPosition(objects.crate.x, objects.crate.y)
  scene.crate:setLinearVelocity(0, 0)
  advance(6)
  expect(not scene.platePressed, "plate releases when the crate leaves")
  expect(not scene.gate:isActive(), "gate stays open while a player blocks it")
  scene.player:setPosition(80, 448)
  advance(10)
  expect(scene.gate:isActive(), "gate closes when the doorway is clear")
  eq(scene.animations.portal.state, "closing")
  scene:reset()
  scene.player:setPosition(objects.trampoline.x, objects.trampoline.y - 43)
  advance(25)
  local _, launchSpeed = scene.player:getLinearVelocity()
  expect(launchSpeed < -350, "trampoline launches the player")
  eq(scene.animations.spring.state, "recoil")
  local launchParticles, launchAnimations = scene.vfx:count("foreground")
  expect(launchParticles > 0 and launchAnimations == 2, "trampoline emits a flipbook and a wave")

  scene.player:setPosition(219, 445)
  scene.player:setLinearVelocity(0, 0)
  advance(15)
  scene:keypressed("space")
  local highest = math.huge
  for _ = 1, 70 do
    advance(1)
    highest = math.min(highest, scene.player:getY())
  end
  expect(highest >= 396 and highest <= 400, "ceiling blocks the jump")

  scene.player:setPosition(242, 447)
  scene.player:setLinearVelocity(0, 0)
  advance(15)
  scene:keypressed("space")
  advance(62, 1)
  advance(35)
  expect(scene.player:getX() > 320 and scene.controller.grounded, "jump crosses the first gap")

  scene:reset()
  scene.player:setPosition(scene.lift:getX(), scene.lift:getY() - 28.5)
  advance(60)
  near(scene.lift:getY() - scene.player:getY(), 28, 1)
  expect(scene.controller.grounded)
  scene.player:setPosition(objects.goal.x, objects.goal.y - 6)
  scene.player:setLinearVelocity(0, 0)
  advance(5)
  expect(scene.won)
  scene.player:setPosition(600, 610)
  advance(1)
  near(scene.player:getX(), 80)
  expect(not scene.won)
  scene:draw()
  scene:keypressed("f3")
  scene:keypressed("f4")
  expect(scene.showSeams)
  scene:draw()
  scene.physics:destroy()
end)

test("Canopy grid: solid layers merge adjacent cells and reject duplicate cells", function()
  local Map = require("src.demo.canopy_map")
  local source = table.concat({
    "grid,1,16", Map.header, "spawn,24,480,0,0,0,0",
    "portal,96,480,0,0,0,0", "tile,ground,2,30",
    "tile,ground,1,30", "tile,ledge,3,30",
    "tile,ground,1,31", "tile,ground,2,31",
  }, "\n")
  local map = Map.parse(source)
  eq(#map.terrain, 2)
  eq(map.terrain[1].x, 16)
  eq(map.terrain[1].w, 32)
  eq(map.terrain[1].h, 32)
  eq(map.terrain[2].kind, "ledge")
  local ok = pcall(Map.parse, source .. "\ntile,ledge,2,30")
  expect(not ok, "overlapping solid tiles must be rejected")
end)

test("Station editor: change gate link, undo and play the draft", function()
  local Station = require("src.demo.platformer")
  local Editor = require("src.demo.canopy_editor")
  local Objects = require("src.demo.platformer_objects")
  local scene = Station.new({ audio = false, screenshot = true })
  local editor = Editor.new(Objects.read("tests/fixtures/two_gates.csv"), scene.terrain)
  local objects = {}
  for _, object in ipairs(editor.objects) do objects[object.fields[1]] = object end
  expect(editor:link(objects.station_plate, objects.aux_gate))
  eq(editor.map.objectsById.station_plate.target, "aux_gate")
  editor:restore(editor.history, editor.future)
  eq(editor.map.objectsById.station_plate.target, "station_gate")
  editor:restore(editor.future, editor.history)
  local preview = Station.new({ audio = false, screenshot = true, stationDraft = editor:serialize() })
  preview.crate:setPosition(238, 464)
  preview:updateInteractions()
  expect(preview.gates.station_gate:isActive())
  expect(not preview.gates.aux_gate:isActive())
  preview:release()
  scene:release()
end)

test("Canopy editor: move, reject, undo, redo and reload", function()
  local Map = require("src.demo.canopy_map")
  local Editor = require("src.demo.canopy_editor")
  local editor = Editor.new(table.concat({
    Map.header, "spawn,24,480,0,0,0,0", "portal,96,480,0,0,0,0", "ground,0,480,128,60,0,0",
  }, "\n"))
  editor.selected = editor.objects[2]
  local id = editor.selected.fields[1]
  editor:move(-16, 0)
  editor:move(0, 1000)
  eq(Map.parse(editor:serialize()).objectsById[id].x, 80)
  eq(#editor.history, 1)
  editor:restore(editor.history, editor.future)
  eq(editor.map.portal.x, 96)
  editor:restore(editor.future, editor.history)
  eq(editor.map.portal.x, 80)
  expect(editor:setProperties({ [4] = 464 }))
  eq(editor.map.portal.y, 464)
  expect(editor:place("checkpoint", 48, 480))
  local checkpointId = editor.selected.fields[1]
  expect(editor.map.objectsById[checkpointId])
  expect(editor:remove())
  expect(not editor.map.objectsById[checkpointId])
  editor:restore(editor.history, editor.future)
  expect(editor.map.objectsById[checkpointId])
  local terrainCount = #editor.map.terrain
  expect(editor:paint("ledge", 160, 416))
  eq(#editor.map.terrain, terrainCount + 1)
  expect(editor:paint("ground", 160, 416))
  eq(#editor.map.terrain, terrainCount + 1)
  expect(editor:paint(nil, 160, 416))
  eq(#editor.map.terrain, terrainCount)
  local preview = require("src.demo.canopy_ruins").new({
    canopyDraft = editor:serialize(), audio = false, screenshot = true,
  })
  expect(preview.map.objectsById[checkpointId])
  eq(preview.map.portal.y, 464)
  preview:release()
  local canvas = love.graphics.newCanvas(960, 540)
  love.graphics.setCanvas(canvas)
  editor:draw()
  love.graphics.setCanvas()
  canvas:release()
end)

test("Canopy map: explicit IDs survive reload and duplicates are rejected", function()
  local Map = require("src.demo.canopy_map")
  local source = table.concat({
    Map.identifiedHeader, "start,spawn,24,480,0,0,0,0",
    "finish,portal,96,480,0,0,0,0", "floor,ground,0,480,128,60,0,0",
  }, "\n")
  local moved = source:gsub("finish,portal,96", "finish,portal,80")
  local map = Map.parse(moved)
  eq(map.objectsById.finish, map.portal)
  eq(map.portal.x, 80)
  eq(Map.parse(source).objectsById.finish.x, 96)
  expect(not pcall(Map.parse, moved .. "\nfinish,ground,128,480,128,60,0,0"))
end)

test("VFX: temporary lights decay and quality limits particles", function()
  local Quality = require("src.engine.quality")
  local engine = require("src.engine.vfx").new(require("src.engine.vfx_library"))
  engine:setQuality(Quality.profiles.baja)
  engine:play("shock_burst", 120, 80)
  eq(#engine.lights, 1)
  local intensity = engine.lights[1].intensity
  eq(engine.lights[1].x, 120)
  expect(engine:count("emission") < 72)
  engine:update(0.2)
  expect(engine.lights[1].intensity < intensity)
  engine:update(0.25)
  eq(#engine.lights, 0)
  engine:release()
  local renderer = require("src.engine.renderer").new(128, 96)
  renderer:setRadiance(true, Quality.profiles.baja.radiance)
  eq(renderer.radiance.w, 128)
  renderer:setRadiance(true, Quality.profiles.media.radiance)
  eq(renderer.radiance.w, 160)
  renderer:setRadiance(false)
  expect(not renderer.radiance)
end)

test("VFX: temporary light illuminates the deferred canvas through renderer", function()
  local VFX = require("src.engine.vfx")
  local camera = Camera.new({ x = 64, y = 48, width = 128, height = 96 })
  local renderer = Renderer.new(128, 96, { allowHDR = false })
  local scene = Scene.new({ width = 128, height = 96 })
  local fx = VFX.new({
    pulse = {
      light = { life = 0.5, radius = 64, intensity = 1.5, color = { 1, 0.6, 0.2 } },
      particles = { count = 1, life = { 0.5, 0.5 }, vx = { 0, 0 }, vy = { 0, 0 }, size = { 4, 4 } },
    },
  }, { seed = 11, maxParticles = 16 })
  fx:play("pulse", 64, 48)
  local frame = { lights = {}, vfx = fx }
  local stats = renderer:render(scene, camera, frame)
  eq(stats.totalLights, 1)
  eq(stats.visibleLights, 1)
  local lit = renderer.deferred:getCanvas("light"):newImageData():getPixel(64, 48)
  expect(lit > 0.1, "temporary VFX light must light the deferred buffer")
  fx:update(0.25)
  stats = renderer:render(scene, camera, frame)
  eq(stats.visibleLights, 1)
  local dim = renderer.deferred:getCanvas("light"):newImageData():getPixel(64, 48)
  expect(dim < lit and dim > 0.02, "temporary light decays over its lifetime")
  fx:update(0.3)
  stats = renderer:render(scene, camera, frame)
  eq(stats.totalLights, 0)
  eq(stats.visibleLights, 0)
  local dark = renderer.deferred:getCanvas("light"):newImageData():getPixel(64, 48)
  near(dark, 0, 0.01, "expired VFX light leaves the deferred buffer dark")
  fx:play("pulse", 300, 300)
  stats = renderer:render(scene, camera, frame)
  eq(stats.totalLights, 1)
  eq(stats.visibleLights, 0)
  fx:release()
end)

test("VFX graph: rejects invalid links and cycles and draws graph particles", function()
  local Graph = require("src.engine.shader_graph")
  local graph = Graph.ejemplo()
  expect(Graph.compilar(graph))
  graph[1].ent[1] = 9
  expect(not Graph.compilar(graph))
  graph[1].ent[1] = 1
  expect(not Graph.compilar(graph))
  graph[1].ent[1] = 60
  expect(not Graph.compilar(graph))

  local engine = require("src.engine.vfx").new(require("src.engine.vfx_library"), { maxParticles = 48 })
  expect(engine:setEmitter("torch", "flame_graph", 45, 70))
  engine:update(0.35)
  expect(engine:count("emission") > 0)
  local g = love.graphics
  local canvas = g.newCanvas(96, 96)
  g.push("all")
  g.setCanvas(canvas)
  g.clear()
  local draws = engine:draw("emission")
  g.pop()
  eq(draws, 1)
  local image = canvas:newImageData()
  local lit = 0
  for y = 0, 95 do
    for x = 0, 95 do if image:getPixel(x, y) > 0.01 then lit = lit + 1 end end
  end
  expect(lit > 10, "graph particles must contribute visible pixels")
  image:release()
  canvas:release()
  engine:release()
end)

test("Radiance cascades: obstacle distance, emitter and graphics state", function()
  local g = love.graphics
  local Radiance = require("src.engine.radiance_cascades")
  local field = Radiance.new(64, 64)
  local target = g.newCanvas(64, 64)
  g.push("all")
  g.setCanvas(target)
  field:render(function() g.clear(0.3, 0.3, 0.3, 1) end, function()
    g.rectangle("fill", 30, 20, 6, 24)
  end, function(power)
    power(3)
    g.circle("fill", 12, 32, 4)
  end)
  eq(g.getCanvas(), target)
  local distance = field.campo:newImageData()
  local blocked = distance:getPixel(32, 32)
  local free = distance:getPixel(48, 32)
  near(blocked, 0, 0.1)
  expect(free > 8)
  field:draw(0, 0, 64, 64)
  g.pop()
  local output = target:newImageData()
  expect(output:getPixel(12, 32) > output:getPixel(48, 32))
  distance:release()
  output:release()
  target:release()
  field:release()
end)

test("Radiance cascades: la reproyección conserva el historial al mover la cámara", function()
  local Renderer = require("src.engine.renderer")
  local Camera = require("src.engine.camera")
  local renderer = Renderer.new(320, 180)
  renderer:setRadiance(true, { 64, 64 })
  local camera = Camera.new({ x = 100, y = 100, width = 320, height = 180 })
  local lights = { { x = 100, y = 100, radius = 120, color = { 1, 1, 1 }, intensity = 1 } }
  local walls = { { 120, 90, 130, 120 } }
  local field = renderer.radiance
  renderer:renderRadiance(camera, lights, walls)
  eq(field.historyResets, 0, "sin reinicios en el primer fotograma")
  camera:moveTo(103, 100)
  renderer:renderRadiance(camera, lights, walls)
  eq(field.historyResets, 0, "mover la cámara unos píxeles no reinicia el historial")
  camera:moveTo(900, 100)
  renderer:renderRadiance(camera, lights, walls)
  eq(field.historyResets, 1, "un salto grande sí reinicia el historial")
  renderer:setRadiance(false)
end)

test("Top-down weather: draw every effect after resizing and moving the camera", function()
  local module = require("src.engine.topdown_weather")
  local accepted = assert(require("src.util.cli").parse({ "--topdown-weather=lluvia,noche" }))
  expect(accepted.topdownWeather.lluvia and accepted.topdownWeather.noche)
  expect(not require("src.util.cli").parse({ "--canopy", "--topdown-weather=lluvia" }))
  local canvas = love.graphics.newCanvas(800, 450)
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  for _, name in ipairs(module.nombres) do
    local effect = module.new(name, 960, 540)
    effect:update(1 / 60, 300, 240)
    effect:resize(800, 450)
    effect:update(1 / 60, 318, 270)
    effect:draw(400, 225)
    for _, particle in ipairs(effect.p or {}) do
      expect(particle.x >= 0 and particle.x < 800 and particle.y >= 0 and particle.y < 450)
    end
    effect:release()
  end
  love.graphics.setCanvas()
  love.graphics.pop()
  canvas:release()
end)

test("Environment director: smooth transitions, interruption, wind and day cycle", function()
  local Environment = require("src.engine.environment")
  local a, b = Environment.new({ daySeconds = 120 }), Environment.new({ daySeconds = 120 })
  a:setPreset("tormenta")
  b:setPreset("tormenta")
  for _ = 1, 142 do a:update(1 / 142) end
  for _ = 1, 30 do b:update(1 / 30) end
  near(a.weights.lluvia, 0.5, 1e-8)
  near(a.weights.lluvia, b.weights.lluvia, 1e-8)
  near(a.wind, b.wind, 1e-8)
  near(a.hour, 14.2, 1e-8)
  expect(a:ambient() < Environment.new({ hour = a.hour }):ambient())
  a:setPreset("nieve")
  near(a.weights.lluvia, 0.5, 1e-8)
  a:update(2)
  eq(a.weights.lluvia, 0)
  eq(a.weights.nieve, 1)
end)

test("Canopy weather: all effects draw and rain selects the first surface", function()
  local Weather = require("src.engine.weather")
  local weather = Weather.new({
    { x = 120, y = 400, w = 120 }, { x = 120, y = 395, w = 120 },
  }, { { x = 140, y = 360 } })
  for key = 1, 6 do expect(weather:toggle(tostring(key))) end
  local camera = { getVisibleBounds = function() return { x = 100, w = 960 } end }
  weather:update(1 / 120, camera)
  eq(weather.visibleSurfaces[1].x, 20)
  local rain = weather.effects.lluvia
  rain.p = { { x = 45, y = 394, z = 1 } }
  rain:update(1 / 60, 0)
  eq(rain.gotas[#rain.gotas].y < 400, true)
  weather.effects.rayo:golpe()
  local canvas = love.graphics.newCanvas(960, 540)
  love.graphics.setCanvas(canvas)
  weather:draw()
  love.graphics.setCanvas()
  canvas:release()
end)

test("Reactive clouds: fixed steps, capped deformation, settling and visibility", function()
  local Clouds = require("src.engine.reactive_clouds")
  local zone = { { x = 120, y = 90, radius = 30, wind = 0 } }
  local slow, fast = Clouds.new(zone), Clouds.new(zone)
  local emitters = { { x = 109, y = 85, r = 28, vx = 200 }, { x = 136, y = 91, r = 24, vy = -180 } }
  for _ = 1, 30 do slow:update(1 / 30, emitters) end
  for _ = 1, 144 do fast:update(1 / 144, emitters) end
  local puff = slow.clouds[1].puffs[3]
  local comparison = fast.clouds[1].puffs[3]
  near(puff.dx, comparison.dx, 1e-8)
  near(puff.dy, comparison.dy, 1e-8)
  expect(math.abs(puff.dx) + math.abs(puff.dy) > 1)
  expect(puff.dx^2 + puff.dy^2 <= slow.maxOffset^2 + 1e-8)
  for _ = 1, 180 do slow:update(1 / 60) end
  near(puff.dx, 0, 0.02)
  near(puff.dy, 0, 0.02)
  local count = 0
  slow:each(500, 700, function() count = count + 1 end)
  eq(count, 0)
  slow:each(0, 250, function() count = count + 1 end)
  eq(count, 5)
end)

test("Canopy: playable gaps, lift, checkpoints, guards and gated exit", function()
  local scene = require("src.demo.canopy_ruins").new({ audio = false })
  expect(assert(CLI.parse({ "--canopy" })).canopy)
  eq(scene.guards.mode, "ONNX")
  expect(scene.guards:choose(0.9, 0.9, 1), "visible nearby player is pursued")
  expect(not scene.guards:choose(0.08, 0.6, 1), "distant player leaves the guard on patrol")
  expect(scene.guards.calls == 2, "decisions came from the ONNX session")
  scene:keypressed("f2")
  eq(scene.guards.mode, "reglas")
  expect(scene.guards:choose(0.9, 0.9, 1))
  scene:keypressed("f2")

  local function advance(frames, axis)
    for _ = 1, frames do scene:update(1 / 120, axis or 0) end
  end
  local function place(x, feet)
    scene:keyreleased("space")
    scene:keyreleased("up")
    scene.player:setPosition(x, feet - 19)
    scene.player:setLinearVelocity(0, 0)
    scene.controller:reset()
    advance(12)
    expect(scene.controller.grounded, "grounded at x=" .. x)
  end
  local function jumpFrom(x, feet, frames, targetX, targetY)
    place(x, feet)
    scene:keypressed("space")
    advance(frames, 1)
    advance(110)
    local px, py = scene.player:getPosition()
    expect(px >= targetX, ("jump ends at %.1f, expected x >= %d"):format(px, targetX))
    near(py, targetY - 19, 2)
    expect(scene.controller.grounded)
  end

  jumpFrom(401, 466, 77, 530, 466)
  advance(17, 1)
  eq(scene.seals, 1)
  jumpFrom(875, 466, 74, 1000, 446)
  expect(scene.checkpoint == scene.map.checkpoints[1])
  scene.player:setPosition(1480, 650)
  advance(1)
  near(scene.player:getX(), 1035)
  eq(scene.deaths, 1)
  eq(scene.seals, 1)

  jumpFrom(1100, 446, 95, 1220, 372)
  eq(scene.seals, 2)
  jumpFrom(1410, 446, 83, 1550, 394)
  local lift = scene.map.lift
  scene.lift:setPosition(lift.x, lift.y)
  scene.liftMotion.target = 2
  place(1810, 466)
  scene:keypressed("space")
  advance(52, 1)
  advance(58)
  eq(scene.controller.support, scene.lift, "player rides the lift")
  scene:keyreleased("space")
  for _ = 1, 200 do
    if scene.lift:getY() < 380 then break end
    advance(1)
  end
  scene:keypressed("space")
  advance(126, 1)
  advance(24)
  expect(scene.player:getX() >= 2000, ("jump from lift ends at %.1f"):format(scene.player:getX()))
  near(scene.player:getY(), 362 - 19, 2)
  advance(70, 1)
  eq(scene.seals, 3)
  expect(scene.portalOpen)
  jumpFrom(2290, 362, 84, 2420, 426)
  expect(scene.checkpoint == scene.map.checkpoints[2])
  jumpFrom(2685, 426, 84, 2810, 448)
  place(scene.map.portal.x, scene.map.portal.y)
  expect(scene.won)
  scene:keypressed("f3")
  scene:keypressed("f4")
  scene:draw()
  scene:keypressed("r")
  eq(scene.seals, 0)
  expect(not scene.won and not scene.portalOpen)
  local enemy = scene.guards.agents[1]
  scene.player:setPosition(enemy.x, enemy.y - 20)
  advance(1)
  eq(scene.health, 2, "side contact costs one heart")
  advance(3)
  eq(scene.health, 2, "brief invulnerability prevents repeated damage")
  scene:keypressed("r")
  scene.player:setPosition(enemy.x, enemy.y - enemy.config.height - 19 - 3)
  scene.player:setLinearVelocity(0, 205)
  advance(4)
  expect(enemy.dead, "falling onto a guard defeats it")
  eq(scene.health, 3)
  scene:keypressed("r")
  scene.player:setPosition(enemy.x - 52, enemy.y - 20)
  scene.facing = -1
  scene:keypressed("x")
  eq(enemy.health, 2, "attack misses behind the player")
  place(555, 466)
  advance(39)
  scene.player:setPosition(enemy.x - 52, enemy.y - 20)
  scene.facing = 1
  scene:keypressed("x")
  eq(enemy.health, 1, "frontal attack damages an armoured guard")
  scene:keypressed("x")
  eq(enemy.health, 1, "cooldown blocks an immediate second attack")
  scene:draw()
  place(555, 466)
  advance(39)
  scene.player:setPosition(enemy.x - 52, enemy.y - 20)
  scene:keypressed("x")
  expect(enemy.dead, "a second frontal attack defeats the guard")
  place(scene.map.portal.x, scene.map.portal.y)
  expect(not scene.won, "portal requires all seals")
  scene:release()
end)

test("Canopy upgrades: arrow jump, breakable crates, powers and guard attack cycle", function()
  local scene = require("src.demo.canopy_ruins").new({ audio = false })
  local function advance(frames, axis)
    for _ = 1, frames do scene:update(1 / 120, axis or 0) end
  end
  local function place(x, feet)
    scene.player:setPosition(x, feet - 20)
    scene.player:setLinearVelocity(0, 0)
    scene.controller:reset()
    advance(12)
  end

  advance(15)
  scene:keypressed("up")
  advance(5)
  expect(select(2, scene.player:getLinearVelocity()) < -300, "up arrow jumps")
  scene:keyreleased("up")
  advance(8)
  expect(select(2, scene.player:getLinearVelocity()) > -220, "releasing up cuts the jump")
  advance(100, 1)
  local crate, wing = scene.map.crates[1], scene.map.crates[2]
  expect(scene.player:getX() < crate.x - 26, "intact crate blocks the player")
  scene:keypressed("x")
  expect(crate.broken and not crate.body:isActive(), "attack removes the solid collider")
  scene:draw()
  advance(43, 1)
  expect(crate.taken and scene.shield, "shield is collected after the break animation")
  local enemy = scene.guards.agents[1]
  place(enemy.x, enemy.y)
  expect(not scene.shield, "shield absorbs contact once")
  eq(scene.health, 3)

  place(wing.x - 55, wing.y)
  advance(15)
  scene:keypressed("x")
  expect(wing.broken, "the second crate releases the wing")
  advance(43, 1)
  expect(wing.taken and scene.wingTime > 0)
  place(1750, 466)
  scene:keypressed("up")
  advance(27)
  scene:keyreleased("up")
  advance(5)
  scene:keypressed("up")
  advance(1)
  expect(scene.airJumpUsed and select(2, scene.player:getLinearVelocity()) < -400, "wing adds a midair jump")
  scene:keyreleased("up")
  advance(9)
  scene:keypressed("up")
  advance(1)
  expect(select(2, scene.player:getLinearVelocity()) > -390, "wing adds one jump per airtime")
  scene:keyreleased("up")

  scene:restart()
  expect(not crate.broken and crate.body:isActive() and not scene.shield and scene.wingTime == 0)
  scene.player:setPosition(enemy.x - 72, enemy.y - 20)
  scene.guards:update(0.04, scene.physics, scene.player)
  eq(enemy.state, "windup")
  local before = enemy.x
  scene.guards:update(0.12, scene.physics, scene.player)
  near(enemy.x, before)
  scene.guards:update(0.21, scene.physics, scene.player)
  eq(enemy.state, "attack")
  expect(enemy.x < before)
  scene.guards:update(0.29, scene.physics, scene.player)
  eq(enemy.state, "recover")
  scene:release()
end)

test("Lighting: hard shadows, bounded occluders, spot and bloom", function()
  local camera = Camera.new({ x = 64, y = 48, width = 128, height = 96 })
  local deferred = Deferred.new(128, 96, { allowHDR = false })
  local function empty() end
  deferred:renderGeometry(camera, empty, empty, empty)
  local l = { x = 24, y = 48, radius = 100, color = { 1, 1, 1 }, intensity = 2 }
  deferred:renderLights(camera, { l })
  local data = deferred:getCanvas("light"):newImageData()
  local lit = data:getPixel(81, 48)
  expect(lit > 0.1, "receiver lit without obstacle")
  local walls = { { 46, 34, 52, 62 } }
  for i = 1, 14 do walls[#walls + 1] = { 55 + i, 36, 57 + i, 58 } end
  local count, omitted = deferred:renderLights(camera, { l }, walls)
  eq(count, 12)
  eq(omitted, 3)
  data = deferred:getCanvas("light"):newImageData()
  local front = data:getPixel(34, 48)
  local shadow = data:getPixel(81, 48)
  expect(front > 0.25, "front of the wall stays lit")
  near(shadow, 0, 0.01, "receiver behind wall is in shadow")

  l.direction, l.cone = 0, 0.8
  deferred:renderLights(camera, { l })
  data = deferred:getCanvas("light"):newImageData()
  expect((data:getPixel(50, 48)) > 0.1, "spot lights along its axis")
  near((data:getPixel(24, 21)), 0, 0.01, "pixel outside cone is dark")

  love.graphics.push("all")
  love.graphics.setCanvas(deferred:getCanvas("emission"))
  love.graphics.clear(1, 1, 1, 1)
  love.graphics.pop()
  -- El bloom multinivel se calcula sobre la escena lineal HDR ya compuesta.
  deferred:composeScene({ ambient = { 0, 0, 0 }, emissionIntensity = 1.8 })
  local bloom, calls, levels = deferred:renderBloom({ bloom = 0.7 })
  eq(levels, 6)
  eq(calls, levels * 2 - 1)
  eq(bloom:getWidth(), 64)
  expect((bloom:newImageData():getPixel(31, 25)) > 0.5)
  eq(deferred:renderBloom({ bloom = 0.7, debugMode = 3 }), nil)
end)

test("Lighting: sprite coverage, rotated normals and object shadows", function()
  local P = require("src.demo.art.procgen")
  local camera = Camera.new({ x = 64, y = 48, width = 128, height = 96 })
  local renderer = Renderer.new(128, 96, { allowHDR = false })
  local scene = Scene.new({ width = 128, height = 96 })
  local function image(color)
    local data = love.image.newImageData(20, 20)
    data:mapPixel(function() return unpack(color) end)
    return love.graphics.newImage(data)
  end
  local floor = Materials.new({
    texture = image({ 0.6, 0.6, 0.6, 1 }), normal = image({ 0.65, 0.5, 0.93, 1 }), wrap = "repeat",
  })
  local cutout = P.build(20, 20, function(x, y)
    return 0.8, 0.7, 0.5, (x >= 4 and x <= 15 and y >= 4 and y <= 15) and 1 or 0, 0.5
  end, { normal = true })
  local generated = cutout.normal
  local normalCarrier = love.graphics.newCanvas(20, 20)
  love.graphics.push("all")
  love.graphics.setCanvas(normalCarrier)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.draw(generated)
  love.graphics.pop()
  local generatedPixels = normalCarrier:newImageData()
  local _, _, _, corner = generatedPixels:getPixel(0, 0)
  near(corner, 0, 0.01, "generated normals preserve sprite coverage")
  scene:add({ material = cutout, x = 50, y = 22 })
  local tilted = Materials.new({
    texture = image({ 0.8, 0.5, 0.2, 1 }), normal = image({ 0.8, 0.5, 0.9, 1 }),
  })
  local crate = scene:add({ material = tilted, x = 53, y = 50, rotation = math.pi / 2,
    solid = true, collisionRadius = 11 })
  local light = { x = 21, y = 50, radius = 105, color = { 1, 1, 1 }, intensity = 1.6, height = 0.37 }
  local frame = {
    floor = { material = floor, quad = Materials.tiledQuad(floor, 128, 96) },
    lights = { light }, spriteShadows = true,
  }
  local stats = renderer:render(scene, camera, frame)
  eq(stats.shadowPairs, 1)
  local normals = renderer.deferred:getCanvas("normal"):newImageData()
  local groundR = normals:getPixel(41, 13)
  near(groundR, 0.65, 0.02, "sprite rectangle leaves ground detail intact")
  local rotatedR, rotatedG = normals:getPixel(53, 50)
  near(rotatedR, 0.5, 0.02)
  near(rotatedG, 0.8, 0.02)
  local shadow = renderer.deferred:getCanvas("light"):newImageData()
  expect(shadow:getPixel(53, 50) > 0.1, "caster sprite still receives light")
  near((shadow:getPixel(66, 50)), 0, 0.02, "crate casts a shadow onto the floor")
  expect(shadow:getPixel(95, 50) > 0.025, "a low crate does not shade the entire light radius")
  scene:remove(crate)
  renderer:render(scene, camera, frame)
  local after = renderer.deferred:getCanvas("light"):newImageData()
  expect(after:getPixel(66, 50) > 0.08, "shadow disappears when crate is removed")
end)

test("Depth: ground pivots align albedo, normals, owners and covered emission", function()
  local TopDown = require("src.engine.topdown")
  local elevated = TopDown.place({ id = 1 }, 64, 80, 20, 14)
  near(elevated.y, 46)
  near(TopDown.depthY(elevated), 80)
  expect(TopDown.behind({ id = 2, y = 70, depthOffsetY = 3 }, elevated))
  local camera = Camera.new({ x = 64, y = 48, width = 128, height = 96 })
  local renderer = Renderer.new(128, 96, { allowHDR = false })
  local scene = Scene.new({ width = 128, height = 96 })
  local function image(color)
    local data = love.image.newImageData(28, 28)
    data:mapPixel(function() return unpack(color) end)
    return love.graphics.newImage(data)
  end
  local pillar = Materials.new({
    texture = image({ 0.2, 0.4, 0.9, 1 }), normal = image({ 0.3, 0.5, 1, 1 }),
    emission = image({ 0, 0, 1, 1 }),
  })
  local actor = Materials.new({
    texture = image({ 0.8, 0.1, 0.15, 1 }), normal = image({ 0.7, 0.5, 1, 1 }),
  })
  local post = scene:add({ x = 64, y = 48, material = pillar, layer = 9, depthOffsetY = 10,
    emissionColor = { 1, 1, 1, 1 } })
  local player = scene:add({ x = 64, y = 53, material = actor, layer = 2, depthOffsetY = 12, dynamic = true })
  local flame = Materials.new({
    texture = image({ 0, 0, 0, 0 }), emission = image({ 1, 0.4, 0.05, 1 }), emissionOutsideAlbedo = true,
  })
  scene:add({ x = 105, y = 48, material = flame, emissionColor = { 1, 1, 1, 1 } })
  local frame = { depthSorted = true, spriteShadows = true }
  local function sample(name)
    return renderer.deferred:getCanvas(name):newImageData():getPixel(64, 48)
  end
  renderer:render(scene, camera, frame)
  near((sample("diffuse")), 0.8, 0.01, "feet below obstacle puts the actor in front")
  near((sample("normal")), 0.7, 0.02, "normal follows the visible sprite")
  near((sample("owner")), player.id / 255, 0.002, "owner follows the visible sprite")
  local _, _, hidden = sample("emission")
  near(hidden, 0, 0.01, "foreground cuts the hidden runes out of emission")
  local flameRed = renderer.deferred:getCanvas("emission"):newImageData():getPixel(105, 48)
  near(flameRed, 1, 0.01, "flame can emit outside the bowl silhouette")
  player.y = 42
  renderer:render(scene, camera, frame)
  near((sample("diffuse")), 0.2, 0.01, "feet above obstacle puts the actor behind")
  near((sample("normal")), 0.3, 0.02)
  near((sample("owner")), post.id / 255, 0.002)
  local _, _, visible = sample("emission")
  near(visible, 1, 0.01, "visible foreground runes still emit")
end)

test("Lighting: editor persistence and recovery from incomplete save", function()
  local Lighting = require("src.demo.lighting")
  local prefix = "lighting-test-" .. tostring(love.timer.getTime()):gsub("%.", "_")
  local ok, err = xpcall(function()
    local editor = Lighting.new(false, false, prefix)
    local base = { lights = { { name = "test_brazier", x = 10, y = 20, radius = 100,
      color = { 0.5, 0.5, 0.5 }, kind = "brazier", intensity = 1.2 } } }
    editor:prepare(base)
    editor:keypressed("right")
    expect(editor:save())
    editor:keypressed("right")
    expect(editor:save())
    local fresh = Lighting.new(false, true, prefix)
    fresh:updateVFX(base.lights, 0.25)
    local frame = fresh:prepare(base)
    near(frame.lights[1].radius, 140)
    eq(frame.vfx:count("emission"), 4)
    fresh.values.scene = { particles = 0 }
    fresh:updateVFX(base.lights, 0.1)
    eq(fresh.vfx:count("emission"), 0)
    near(base.lights[1].radius, 100)
    expect(love.filesystem.write(prefix .. "-0.txt", "LUMEN_LIGHTING 1 2\ntest_brazier radius 140\n"))
    local recovered = Lighting.new(false, true, prefix)
    near(recovered:prepare(base).lights[1].radius, 120)
    eq(Lighting.decode("LUMEN_LIGHTING 1 3\nscene bloom 90\nEND\n"), nil)
    eq(Lighting.decode("LUMEN_LIGHTING 1 3\nbad\nEND\n"), nil)
  end, debug.traceback)
  love.filesystem.remove(prefix .. "-0.txt")
  love.filesystem.remove(prefix .. "-1.txt")
  if not ok then error(err, 0) end
end)

test("Lighting: brazier flare feeds a decaying temporary light and quality budget", function()
  local Lighting = require("src.demo.lighting")
  local Quality = require("src.engine.quality")
  local editor = Lighting.new(false, false, "lighting-flare-test")
  eq(editor.vfx.maxParticles, Quality.profiles.alta.particles)
  editor.vfx:setQuality(Quality.profiles.baja)
  eq(editor.vfx.maxParticles, 96)
  editor.vfx:setQuality(Quality.profiles.media)
  eq(editor.vfx.maxParticles, 160)
  editor.vfx:setQuality(Quality.profiles.alta)
  eq(editor.vfx.maxParticles, 256)
  local base = { lights = {
    { name = "crystal_test", x = 60, y = 40, radius = 80, color = { 0.4, 0.8, 1 }, kind = "crystal", intensity = 1 },
    { name = "brazier_test", x = 30, y = 50, radius = 120, color = { 1, 0.6, 0.3 }, kind = "brazier", intensity = 1 },
  } }
  editor.selected = 2
  local frame = editor:prepare(base)
  editor:keypressed("space")
  eq(#editor.vfx.lights, 1)
  eq(frame.vfx, editor.vfx)
  local light = frame.vfx.lights[1]
  eq(light.x, 30)
  eq(light.y, 43)
  eq(light.radius, 420)
  local initial = light.intensity
  near(initial, 1.35)
  editor:updateVFX(base.lights, 0.2)
  expect(light.intensity < initial, "flare light decays over time")
  frame = editor:prepare(base)
  eq(#frame.vfx.lights, 1)
  editor:updateVFX(base.lights, 0.5)
  eq(#editor.vfx.lights, 0)
  editor:keypressed("space")
  eq(#editor.vfx.lights, 1)
  editor.values.scene = { particles = 0 }
  eq(editor:prepare(base).vfx, nil)
  editor:updateVFX(base.lights, 0.1)
  eq(#editor.vfx.lights, 0)
  editor:keypressed("space")
  eq(#editor.vfx.lights, 0)
  editor.vfx:release()
end)

test("Animation review flag", function(opts)
  local level = require("src.demo.canopy_ruins").new({ audio = false, screenshot = true })
  local changed, frames = require("src.util.animation_review").sample(level.art.flag, "idle", opts.screenshot, 2)
  level:release()
  eq(changed, frames - 1)
end)

test("Animation review goal", function(opts)
  local scene = require("src.demo.platformer").new({ audio = false, screenshot = true })
  scene.player:setPosition(scene.objects.goal.x, scene.objects.goal.y)
  for _ = 1, 8 do scene:update(1 / 120, 0) end
  expect(scene.won, "goal sensor must trigger")
  eq(scene.animations.goal.state, "opening")
  local changed, frames = require("src.util.animation_review").sample(scene.animations.goal, "opening", opts.screenshot, 1.5)
  eq(changed, frames - 1)
  scene.physics:destroy()
end)

test("Sprite atlas: shared texture, frame order, pivots, events and validation", function()
  local Atlas = require("src.engine.sprite_atlas")
  local Animator = require("src.engine.animator")
  local image = love.graphics.newImage(love.image.newImageData(32, 16))
  local clips = Atlas.parse(image, "atlas,1\nwalk,1,0,0,16,16,6,14,100,\nwalk,1,16,0,16,16,7,14,120,step")
  local animation = Animator.new({ clips = clips, initial = "walk" })
  expect(animation:getFrame().asset.image == image)
  animation:update(0.1)
  eq(animation:getFrame().asset.bounds.x, 16)
  eq(animation:getFrame().pivotX - animation:getFrame().asset.bounds.x, 7)
  eq(animation:drainEvents()[1].name, "step")
  expect(not pcall(Atlas.parse, image, "atlas,1\nwalk,1,24,0,16,16,,,100,"))
end)

test("Animator: frame events, interruption, completion and long updates", function()
  local Animator = require("src.engine.animator")
  local a = Animator.new({
    initial = "idle",
    clips = {
      idle = { { duration = 0.1 }, loop = true },
      walk = { { duration = 0.1, event = "left" }, { duration = 0.1, event = "right" }, loop = true },
      land = { { duration = 0.125 } },
    },
    transitions = {
      { from = "idle", to = "walk", when = function(p) return p.move end },
      { from = "walk", to = "land", when = function(p) return p.landed end },
      { from = "land", to = "idle", onFinish = true, when = function(_, anim) return anim.finished end },
    },
  })
  a:update(0.25, { move = true })
  eq(a.state, "walk")
  eq(a.frameIndex, 1)
  local events = a:drainEvents()
  eq(#events, 3)
  eq(events[2].name, "right")
  a:update(0.0625, { landed = true })
  eq(a.state, "land")
  a:update(0.0625)
  eq(a.state, "idle")
  a:update(1000000, { move = true })
  eq(#a:drainEvents(), 128)
  a:reset()
  eq(a.state, "idle")
end)

test("Animator: explicit pivot survives transparent margins and mirroring", function()
  local Animator = require("src.engine.animator")
  local Layout = require("src.engine.sprite_layout")
  local function frame(w, h, left, bottom)
    local data = love.image.newImageData(w, h)
    data:setPixel(left, bottom - 1, 1, 1, 1, 1)
    data:setPixel(left + 1, bottom - 1, 1, 1, 1, 1)
    return { asset = Layout.fromImageData(data), pivotX = left + 1, pivotY = bottom, duration = 0.125 }
  end
  local a = Animator.new({ initial = "walk", clips = { walk = {
    frame(8, 8, 1, 4), frame(11, 12, 6, 9), loop = true,
  } } })
  local g = love.graphics
  local canvas = g.newCanvas(12, 12)
  g.push("all")
  g.setCanvas(canvas)
  g.clear(0, 0, 0, 0)
  g.setColor(1, 1, 1, 1)
  a:draw(4, 4)
  a:update(0.125)
  a:draw(8, 8, 1, -1)
  g.pop()
  local pixels = canvas:newImageData()
  local function alpha(x, y)
    local _, _, _, opacity = pixels:getPixel(x, y)
    return opacity
  end
  eq(alpha(3, 3), 1)
  eq(alpha(4, 3), 1)
  eq(alpha(7, 7), 1)
  eq(alpha(8, 7), 1)
  eq(alpha(8, 8), 0)
end)

test("Sprite layout: alpha bounds, uniform scale, seamless strips and real gaps", function()
  local Layout = require("src.engine.sprite_layout")
  local data = love.image.newImageData(14, 12)
  data:mapPixel(function(x, y)
    if x < 2 or x > 11 or y < 2 or y > 9 then return 0, 0, 0, 0 end
    if (x == 2 or x == 11) and (y <= 3 or y >= 8) then return 0, 0, 0, 0 end
    return 0.65, 0.4, 0.2, 1
  end)
  local asset = Layout.fromImageData(data)
  eq(asset.bounds.x, 2)
  eq(asset.bounds.w, 10)
  eq(asset.repeatX.x, 3)
  eq(asset.repeatX.w, 8)
  local width, height = Layout.fit(asset, 18, 30)
  near(width / height, 10 / 8)
  local rects = Layout.mergeHorizontal({
    { x = 6, y = 0, w = 17, h = 8, style = "dirt" },
    { x = 0, y = 0, w = 6, h = 8, style = "dirt" },
    { x = 30, y = 0, w = 12, h = 8, style = "dirt" },
  })
  eq(#rects, 2)
  eq(rects[1].w, 23)
  eq(rects[2].x, 30)
  local first, second = Layout.strip(asset, 23, 8, "x"), Layout.strip(asset, 12, 8, "x")
  local tail = first.parts[#first.parts]
  near(tail.offset + tail.length, 23)
  local canvas = love.graphics.newCanvas(72, 16)
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.scale(1.5)
  Layout.drawStrip(first, 0, 0)
  Layout.drawStrip(second, 30, 0)
  love.graphics.pop()
  local pixels = canvas:newImageData()
  for x = 1, 33 do
    local _, _, _, a = pixels:getPixel(x, 5)
    near(a, 1, 0.01, "no gap in contiguous terrain")
  end
  local _, _, _, gap = pixels:getPixel(40, 5)
  near(gap, 0, 0.01, "intentional level gap remains visible")
  local vertical = Layout.strip(asset, 8, 40, "y")
  expect(#vertical.parts > 2)
  near(vertical.scale, 8 / asset.repeatY.w)
end)

test("Sprite strip: distinct caps, retained outlines and seam warnings", function()
  local Layout = require("src.engine.sprite_layout")
  local function art(color, chipped)
    local data = love.image.newImageData(18, 12)
    data:mapPixel(function(x, y)
      local alpha = chipped and x == 0 and y < 9 and 0 or 1
      return color[1], color[2], color[3], alpha
    end)
    return Layout.fromImageData(data, { analyzeSeams = true })
  end
  local green, red, chipped = art({ 0.1, 0.8, 0.2 }), art({ 0.95, 0.1, 0.05 }), art({ 0.1, 0.8, 0.2 }, true)
  local style = Layout.stripStyle(green, "x", { startAsset = red, endAsset = chipped })
  local strip = Layout.planStrip(style, 62, 12)
  eq(strip.parts[1].role, "start")
  eq(strip.parts[#strip.parts].role, "end")
  eq(strip.seams[1].status, "color")
  eq(strip.seams[2].status, "clean")
  eq(strip.seams[#strip.seams].status, "alpha")
  near(strip.parts[#strip.parts].offset + strip.parts[#strip.parts].length, 62)
  for _, piece in ipairs(strip.parts) do near(piece.scale, 1) end
  local short = Layout.planStrip(style, 13, 12)
  eq(#short.parts, 2)
  near(short.parts[2].offset + short.parts[2].length, 13)
  near(short.parts[1].scale, 1)
  near(short.parts[2].scale, 1)

  local ownCaps = Layout.stripStyle(chipped, "x", { startPixels = 5, endPixels = 5 })
  local retained = Layout.planStrip(ownCaps, 40, 12)
  local canvas = love.graphics.newCanvas(40, 12)
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  Layout.drawStrip(retained, 0, 0)
  love.graphics.pop()
  local pixels = canvas:newImageData()
  local _, _, _, contour = pixels:getPixel(0, 5)
  near(contour, 0, 0.01, "outer silhouette remains transparent")
  for x = 5, 34 do
    local _, _, _, alpha = pixels:getPixel(x, 5)
    near(alpha, 1, 0.01, "internal seams have an opaque backing")
  end
end)

test("VFX: seeded bursts, layers, rate emitters, limits and cleanup", function()
  local VFX = require("src.engine.vfx")
  local presets = require("src.demo.vfx_presets")
  local fx = VFX.new(presets.platformer, { seed = 42, maxParticles = 6, maxAnimations = 2 })
  eq(fx:play("trampoline", 50, 60), 8)
  local particles, animations = fx:count("foreground")
  eq(particles, 6)
  eq(animations, 2)
  eq(fx:count("ground"), 0)
  expect(fx.dropped > 0)
  eq(fx:draw("foreground"), 3)
  eq(fx:draw("ground"), 0)
  local vx = fx.particles[1].vx
  fx:clear()
  fx:play("trampoline", 50, 60)
  near(fx.particles[1].vx, vx)
  fx:update(1)
  local expiredParticles, expiredAnimations = fx:count()
  eq(expiredParticles, 0)
  eq(expiredAnimations, 0)

  local embers = VFX.new(presets.lighting)
  embers:setEmitter("first", "brazier_embers", 10, 20)
  embers:update(0.25)
  eq(embers:count("emission"), 4)
  embers:setEmitter("first", "brazier_embers", 30, 20)
  embers:update(0.25)
  eq(embers:count("emission"), 8)
  expect(embers.particles[8].x > 20, "emitter moves future particles")
  embers:setEmitter("first")
  embers:update(2)
  eq(embers:count(), 0)
  expectError(function() fx:play("unknown", 0, 0) end, "Unknown VFX")

  local wave = VFX.new({ ring = { wave = { life = 1, from = 40, to = 40 } } })
  wave:play("ring", 40, 30)
  local canvas = love.graphics.newCanvas(80, 60)
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  eq(wave:draw("foreground"), 1)
  love.graphics.pop()
  local pixels = canvas:newImageData()
  local _, _, _, centerAlpha = pixels:getPixel(40, 30)
  local _, _, _, ringAlpha = pixels:getPixel(55, 30)
  near(centerAlpha, 0, 0.01)
  expect(ringAlpha > 0.5, "wave shader draws a hollow ring")
end)

local function mockResult()
  return {
    date = "2026-01-02 03:04:05", width = 1280, height = 720, vsync = false, hdr = true,
    gpuName = "MockGPU", gpuVersion = "4.6", gpuVendor = "MockVendor", gpuDevice = "MockDevice",
    seconds = 5.0, frames = 300, totalFrames = 345, warmup = 45,
    fpsMean = 60.0, msMean = 16.6667, msP50 = 16.5, msP95 = 18.0, msP99 = 19.5, msMin = 15.0, msMax = 21.0,
    spritesTotal = 645, spritesVisibleMean = 300.5, spritesVisibleMax = 410,
    lightsTotal = 10, lightsVisibleMean = 6.5, lightsVisibleMax = 10,
    drawCallsMean = 31.2, drawCallsMax = 40, batchesMean = 20.1, groupsMean = 14.3,
    counts = { trees = 12, bushes = 5, crates = 0, braziers = 2 },
  }
end

test("Report: estadísticas descriptivas", function()
  local e = Report.summarize({})
  eq(e.n, 0, "vacío n"); eq(e.mean, 0, "vacío media"); eq(e.p95, 0, "vacío p95")
  local s = Report.summarize({ 5, 1, 4, 2, 3 })
  eq(s.n, 5, "n"); eq(s.sum, 15, "suma"); near(s.mean, 3, 1e-9, "media")
  eq(s.min, 1, "mín"); eq(s.max, 5, "máx"); eq(s.p50, 3, "p50"); eq(s.p95, 5, "p95"); eq(s.p99, 5, "p99")
  local s2 = Report.summarize({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
  eq(s2.p50, 5, "p50 de 10"); eq(s2.p95, 10, "p95 de 10")
end)

test("Report: informes Markdown y JSON", function()
  local r = mockResult()
  local md = Report.markdown(r)
  expect(md:find("# Benchmark — Lumen 2D", 1, true), "título Markdown")
  expect(md:find("1280×720", 1, true), "resolución")
  expect(md:find("HDR rgba16f", 1, true), "formato HDR")
  expect(md:find("| FPS medio | 60.0 |", 1, true), "fila de FPS")
  expect(md:find("MockGPU", 1, true), "GPU")
  expect(md:find("12 árboles", 1, true), "composición: árboles")
  expect(md:find("2 braseros", 1, true), "composición: braseros")
  expect(not md:find("0 cajas", 1, true), "no lista conteos nulos")
  local js = Report.json(r)
  expect(js:sub(1, 2) == "{\n" and js:sub(-2) == "}\n", "JSON delimitado")
  expect(js:find('"fpsMean": 60.0000', 1, true), "fpsMean JSON")
  expect(js:find('"spritesTotal": 645', 1, true), "spritesTotal JSON")
  expect(js:find('"hdr": true', 1, true), "hdr JSON")
  expect(js:find('"trees": 12', 1, true), "counts JSON")
  expect(js:find('"crates"', 1, true) == nil, "no incluye conteos nulos en JSON")
  -- Escritura a archivo temporal (evita rutas en la raíz de unidad que os.tmpname() devuelve en Windows).
  local tmpDir = os.getenv("TEMP") or os.getenv("TMP")
  local tmp = tmpDir and (tmpDir:gsub("[/\\]+$", "") .. "/evol_report_test_" .. tostring(math.floor(love.timer.getTime() * 1000000)) .. ".json") or os.tmpname()
  local f = assert(io.open(tmp, "wb")); f:write(js); f:close()
  local g = assert(io.open(tmp, "rb")); local back = g:read("*a"); g:close()
  os.remove(tmp)
  eq(back, js, "informe JSON escrito y releído")
end)

-- === Perfiles de vista 2D (view_profiles.lua, view_lab.lua) ===

test("View profiles: catálogo, alias y validación", function()
  local VP = require("src.engine.view_profiles")
  local s = VP.summary()
  eq(s.views, 7, "7 perfiles"); eq(s.families, 2, "2 familias"); eq(s.movements, 7, "7 movimientos")
  eq(s.gameTypes, 13, "13 tipos de juego"); eq(s.systems, 13, "13 sistemas")
  eq(#VP.order, 7, "orden de perfiles"); eq(#VP.list(), 7, "lista de perfiles")
  local expected = { "top", "side", "topdown", "aerial", "isometric", "dimetric45", "oblique" }
  for i, id in ipairs(expected) do
    eq(VP.order[i], id, "perfil " .. i); eq(VP.list()[i].id, id, "list " .. i)
    eq(VP.families[VP.profiles[id].family] ~= nil, true, "familia de " .. id)
  end
  for _, id in ipairs({ "top", "side", "topdown", "aerial" }) do eq(VP.profiles[id].family, "plana", id .. " plana") end
  for _, id in ipairs({ "isometric", "dimetric45", "oblique" }) do eq(VP.profiles[id].family, "axonometrica", id .. " axonométrica") end
  -- Alias ES/EN normalizados (mayúsculas, acentos, espacios y guiones).
  local aliases = {
    { "top", "top" }, { "Vista Superior", "top" }, { "Side-Scroller", "side" }, { "LATERAL", "side" },
    { "Top-Down", "topdown" }, { "3/4", "topdown" }, { "Aérea", "aerial" }, { "aerea", "aerial" },
    { "Isométrica", "isometric" }, { "ISO", "isometric" }, { "Dimétrica 45°", "dimetric45" }, { "45", "dimetric45" },
    { "Caballera", "oblique" }, { "perspectiva caballera", "oblique" },
  }
  for _, pair in ipairs(aliases) do eq(VP.resolve(pair[1]), pair[2], "alias " .. pair[1]) end
  eq(VP.resolve("desconocida"), nil, "perfil desconocido"); eq(VP.resolve(""), nil, "perfil vacío"); eq(VP.resolve(nil), nil, "nil")
  expectError(function() VP.get("no-existe") end, "Unknown view profile", "get desconocido")
  expectError(function() VP.getMovement("teletransporte") end, "Unknown movement scheme", "movimiento desconocido")
  local mAliases = {
    { "4-way", "4way" }, { "8 direcciones", "8way" }, { "diagonal 45", "diagonal45" }, { "Libre 360", "free" },
    { "plataformas", "platformer" }, { "Beat 'em up", "beatEmUp" }, { "vuelo", "aerial" }, { "ALTITUD", "aerial" },
  }
  for _, pair in ipairs(mAliases) do eq(VP.resolveMovement(pair[1]), pair[2], "movimiento " .. pair[1]) end
  eq(VP.resolveMovement("correr"), nil, "movimiento desconocido")
  eq(VP.get("isometric").name, "Isométrica", "nombre por get"); eq(VP.getMovement("beat-em-up").id, "beatEmUp", "getMovement")
  eq(VP.has("aerea"), true, "has alias"); eq(VP.has("nope"), false, "has falso")
  local ok, issues = VP.validate()
  expect(ok, "validate debe ser true: " .. table.concat(issues, "; ")); eq(#issues, 0, "sin incidencias")
  local ok2, issues2 = VP.validate(); expect(ok2); eq(#issues2, 0, "validate idempotente")
end)

test("View profiles: proyección e inversa por perfil", function()
  local VP = require("src.engine.view_profiles")
  local COS30, COS45 = math.sqrt(3) / 2, math.sqrt(2) / 2
  -- Ejes del convenio (X derecha, Y profundidad, Z altura) → (U derecha, V abajo).
  listNear({ VP.project("top", 3, 4, 5) }, { 3, 4 }, 1e-9, "top")
  listNear({ VP.project("side", 2, 7, 3) }, { 2, -3 }, 1e-9, "side")
  listNear({ VP.project("topdown", 2, 5, 1) }, { 2, 5 * 0.62 - 1 }, 1e-9, "topdown")
  for _, id in ipairs({ "x", "y", "z" }) do
    for k = 1, 2 do near(select(k, VP.project("topdown", 0, 0, 0)), 0, 1e-9, "origen") end
  end
  for _, id in ipairs({ "topdown", "aerial" }) do
    listNear({ VP.project(id, 1.7, -2.3, 0.8) }, { 1.7, -2.3 * 0.62 - 0.8 }, 1e-9, id .. " proyecto")
  end
  listNear({ VP.project("isometric", 1, 0, 0) }, { COS30, 0.5 }, 1e-9, "iso X")
  listNear({ VP.project("isometric", 0, 1, 0) }, { -COS30, 0.5 }, 1e-9, "iso Y")
  listNear({ VP.project("isometric", 0, 0, 1) }, { 0, -1 }, 1e-9, "iso Z")
  listNear({ VP.project("dimetric45", 1, 0, 0) }, { COS45, COS45 }, 1e-9, "dim X")
  listNear({ VP.project("dimetric45", 0, 1, 0) }, { -COS45, COS45 }, 1e-9, "dim Y")
  listNear({ VP.project("dimetric45", 0, 0, 1) }, { 0, -1.15 }, 1e-9, "dim Z")
  listNear({ VP.project("oblique", 1, 0, 0) }, { 1, 0 }, 1e-9, "obl X")
  listNear({ VP.project("oblique", 0, 1, 0) }, { -0.65, 0.45 }, 1e-9, "obl Y")
  listNear({ VP.project("oblique", 0, 0, 1) }, { 0, -1 }, 1e-9, "obl Z")
  -- Longitudes de ejes: isométrica uniforme (120°), dimétrica 45° con Z distinto.
  local iso = VP.axisLengths("isometric")
  near(iso.x, iso.y, 1e-9, "iso |X|=|Y|"); near(iso.x, iso.z, 1e-9, "iso |X|=|Z|")
  eq(VP.hasUniformAxes("isometric"), true, "iso uniforme")
  local dim = VP.axisLengths("dimetric45")
  near(dim.x, dim.y, 1e-9, "dim |X|=|Y|"); near(dim.x, 1, 1e-9, "dim |X|=1"); near(dim.z, 1.15, 1e-9, "dim |Z|=1,15")
  eq(VP.hasUniformAxes("dimetric45"), false, "dim no uniforme")
  local sideLen = VP.axisLengths("side"); near(sideLen.y, 0, 1e-9, "side sin eje Y en pantalla")
  eq(VP.hasUniformAxes("side"), true, "side X y Z unitarios")
  -- Inversa del plano del suelo (z = 0) en todas las vistas con suelo invertible.
  for _, id in ipairs({ "top", "topdown", "aerial", "isometric", "dimetric45", "oblique" }) do
    local u, v = VP.project(id, 2.5, -1.25, 0)
    local x, y = VP.unprojectGround(id, u, v)
    near(x, 2.5, 1e-6, id .. " unprojectGround X"); near(y, -1.25, 1e-6, id .. " unprojectGround Y")
    local u2, v2 = VP.project(id, 1.0, 0, 0)
    local u3, v3 = VP.project(id, 1.0, 0.5, 0)
    near(u3, u2 + VP.get(id).axes.y[1] * 0.5, 1e-9, id .. " linealidad U"); near(v3, v2 + VP.get(id).axes.y[2] * 0.5, 1e-9, id .. " linealidad V")
  end
  local sx, swhy = VP.unprojectGround("side", 10, 20)
  eq(sx, nil, "side sin inversa de suelo"); expect(type(swhy) == "string" and #swhy > 0, "motivo de side")
  -- Inversa de la cara frontal 1:1 (side y oblique), con plano de profundidad arbitrario.
  for _, id in ipairs({ "side", "oblique" }) do
    local u, v = VP.project(id, 2.5, 0.75, 3.0)
    local x, y, z = VP.unprojectFront(id, u, v, 0.75)
    near(x, 2.5, 1e-6, id .. " frente X"); near(y, 0.75, 1e-6, id .. " frente Y"); near(z, 3.0, 1e-6, id .. " frente Z")
    local x0, y0, z0 = VP.unprojectFront(id, u, v)
    near(y0, 0, 1e-9, id .. " frente Y por defecto"); near(x0, 2.5 + VP.get(id).axes.y[1] * 0.75, 1e-6, id .. " frente X en y=0")
    near(z0, 3.0 - VP.get(id).axes.y[2] * 0.75, 1e-6, id .. " frente Z en y=0")
  end
  for _, id in ipairs({ "top", "topdown", "aerial", "isometric", "dimetric45" }) do
    local fx, fy = VP.unprojectFront(id, 1, 2, 0)
    eq(fx, nil, id .. " no conserva frente 1:1"); expect(type(fy) == "string" and #fy > 0, id .. " motivo")
  end
end)

test("View profiles: profundidad (depthKey) y orden", function()
  local VP = require("src.engine.view_profiles")
  local TopDown = require("src.engine.topdown")
  near(VP.depthKey("top", 5, 9, 3), 0, 1e-9, "top plano")
  near(VP.depthKey("side", 5, 9, 3), 9, 1e-9, "side por capas Y")
  near(VP.depthKey("topdown", 5, 7.5, 2), 7.5, 1e-9, "topdown por Y de apoyo")
  near(VP.depthKey("topdown", -99, 7.5, 500), 7.5, 1e-9, "topdown ignora X y Z")
  near(VP.depthKey("aerial", 5, 7.5, 2), 7.5, 1e-9, "aérea comparte depthKey")
  near(VP.depthKey("isometric", 1, 2, 3), 6, 1e-9, "iso X+Y+Z")
  near(VP.depthKey("dimetric45", 1, 2, 3), 6, 1e-9, "dimétrica X+Y+Z")
  near(VP.depthKey("oblique", 3, 4, 5), 4.005, 1e-9, "oblicua por Y con desempate Z")
  expect(VP.depthKey("oblique", 0, 4, 2) < VP.depthKey("oblique", 0, 4, 8), "oblicua desempata por Z")
  expect(VP.depthKey("isometric", 0, 0, 0, 1) > VP.depthKey("isometric", 100, 100, 100, 0), "capa superior va después")
  near(VP.depthKey("top", 0, 0, 0, 2), 2 * VP.depthKey("top", 0, 0, 0, 1), 1e-9, "capas múltiplos")
  -- Orden entre cuerpos: X+Y+Z crece hacia delante en iso.
  expect(VP.depthKey("isometric", 2, 2, 0) > VP.depthKey("isometric", 3, 0, 0), "iso: fondo (0,0) antes que frente (2,2)")
  expect(VP.depthKey("isometric", 2, 2, 0) > VP.depthKey("isometric", 0, 0, 0), "iso: el origen es lo más lejano")
  -- Puente de compatibilidad con TopDown (pivote de suelo + elevación aparente).
  local elevated = TopDown.place({ id = 1 }, 64, 80, 20, 14)
  near(TopDown.depthY(elevated), 80, 1e-9, "TopDown.depthY conserva el pivote")
  near(VP.depthKey("topdown", elevated.x, TopDown.depthY(elevated), 0), TopDown.depthY(elevated), 1e-9, "depthKey topdown = depthY")
  near(VP.depthKey("aerial", elevated.x, TopDown.depthY(elevated), 0), TopDown.depthY(elevated), 1e-9, "depthKey aerial = depthY")
  near(VP.depthKey("topdown", elevated.x, TopDown.depthY(elevated), 0, TopDown.plane(elevated)),
    VP.depthKey("topdown", 999, 80, 999, TopDown.PLANE.objects), 1e-9, "capa lógica = plano TopDown")
  expect(VP.depthKey("topdown", 0, 50, 0, TopDown.PLANE.ground) < VP.depthKey("topdown", 0, 50, 0, TopDown.PLANE.objects), "ground antes que objects")
  expect(VP.depthKey("topdown", 0, 50, 0, TopDown.PLANE.objects) < VP.depthKey("topdown", 0, 50, 0, TopDown.PLANE.overhead), "objects antes que overhead")
  local a, b = TopDown.place({ id = "a" }, 10, 70, 0, 5), { id = "b", y = 75, depthOffsetY = 0 }
  expect(TopDown.behind(a, b), "behind(a,b)")
  expect(VP.depthKey("topdown", a.x, TopDown.depthY(a), 0) < VP.depthKey("topdown", b.x, TopDown.depthY(b), 0), "depthKey coincide con behind")
end)

test("View profiles: reglas de movimiento del artículo", function()
  local VP = require("src.engine.view_profiles")
  local function sameSet(list, set, label)
    eq(#list, #set, label .. ": longitud")
    local seen = {}
    for _, id in ipairs(list) do seen[id] = true end
    for _, id in ipairs(set) do eq(seen[id], true, label .. ": falta " .. id) end
  end
  sameSet(VP.movementsFor("top"), { "4way", "8way", "diagonal45", "free" }, "top")
  sameSet(VP.movementsFor("side"), { "platformer" }, "side")
  -- Top-Down admite los movimientos de todas las vistas planas y añade diagonales 45°, beat 'em up y vuelo.
  local topdown = VP.movementsFor("topdown")
  sameSet(topdown, { "4way", "8way", "diagonal45", "free", "platformer", "beatEmUp", "aerial" }, "topdown")
  for _, id in ipairs(VP.movementsFor("top")) do eq(VP.supportsMovement("topdown", id), true, "topdown hereda " .. id) end
  for _, id in ipairs(VP.movementsFor("side")) do eq(VP.supportsMovement("topdown", id), true, "topdown hereda " .. id) end
  sameSet(VP.movementsFor("aerial"), topdown, "aérea = topdown")
  for _, id in ipairs({ "topdown", "aerial" }) do
    for _, mid in ipairs({ "4way", "8way", "diagonal45", "free", "platformer", "beatEmUp", "aerial" }) do
      eq(VP.supportsMovement(id, mid), true, id .. " admite " .. mid)
    end
  end
  eq(VP.supportsMovement("side", "platformer"), true, "side plataformas")
  eq(VP.supportsMovement("side", "8way"), false, "side no 8way")
  eq(VP.supportsMovement("top", "platformer"), false, "top no plataformas")
  eq(VP.supportsMovement("top", "aerial"), false, "top no vuelo")
  eq(VP.supportsMovement("isometric", "platformer"), false, "iso no plataformas")
  eq(VP.supportsMovement("isometric", "beatEmUp"), true, "iso beat 'em up")
  eq(VP.profiles.topdown.defaultMovement, "4way", "topdown por defecto 4way")
  eq(VP.profiles.aerial.defaultMovement, "aerial", "aérea por defecto vuelo")
  sameSet(VP.viewsForMovement("platformer"), { "side", "topdown", "aerial" }, "vistas platformer")
  sameSet(VP.viewsForMovement("aerial"), { "topdown", "aerial" }, "vistas aerial")
  sameSet(VP.viewsForMovement("beatEmUp"), { "topdown", "aerial", "isometric", "dimetric45", "oblique" }, "vistas beatEmUp")
  sameSet(VP.viewsForMovement("4way"), { "top", "topdown", "aerial", "isometric", "dimetric45", "oblique" }, "vistas 4way")
  -- Matriz de compatibilidad coherente en las 49 celdas.
  local matrix = VP.compatibilityMatrix()
  eq(#matrix.views, 7, "matriz vistas"); eq(#matrix.movements, 7, "matriz movimientos")
  local count = 0
  for _, vid in ipairs(VP.order) do
    for _, mid in ipairs(VP.movementOrder) do
      eq(matrix.cells[vid][mid], VP.supportsMovement(vid, mid), vid .. " ↔ " .. mid)
      if matrix.cells[vid][mid] then count = count + 1 end
    end
  end
  eq(count, 4 + 1 + 7 + 7 + 5 + 5 + 5, "celdas compatibles")
  -- Metadatos del artículo.
  eq(VP.getMovement("diagonal45").diagonalOnly, true, "45° solo diagonales")
  eq(VP.getMovement("diagonal45").diagonal, true, "45° diagonal")
  eq(VP.getMovement("4way").diagonal, false, "4way sin diagonales")
  eq(VP.getMovement("platformer").plane, "side", "plataformas lateral"); eq(VP.getMovement("platformer").jump, true, "plataformas salta")
  eq(VP.getMovement("beatEmUp").jump, true, "beat 'em up salta"); eq(VP.getMovement("beatEmUp").plane, "ground", "beat 'em up sobre suelo")
  eq(VP.getMovement("aerial").altitude, true, "vuelo con altitud"); eq(VP.getMovement("free").analog, true, "libre analógico")
  -- Las consultas devuelven copias: mutar el resultado no altera el catálogo.
  local copy = VP.movementsFor("top"); copy[1] = "hack"; copy[#copy + 1] = "aerial"
  eq(VP.movementsFor("top")[1], "4way", "copia de movimientos"); eq(#VP.movementsFor("top"), 4, "longitud original")
  local vcopy = VP.viewsForMovement("platformer"); vcopy[1] = "top"
  eq(VP.viewsForMovement("platformer")[1], "side", "copia de vistas")
  expectError(function() VP.supportsMovement("topdown", "teletransporte") end, "Unknown movement scheme", "movimiento inválido")
  expectError(function() VP.supportsMovement("nave", "4way") end, "Unknown view profile", "vista inválida")
end)

test("View profiles: tipos de juego y compatibilidades", function()
  local VP = require("src.engine.view_profiles")
  eq(#VP.gameTypeOrder, 13, "13 tipos de juego")
  local primaryByView = {}
  for _, id in ipairs(VP.gameTypeOrder) do
    local game = VP.gameTypes[id]
    expect(game and type(game.name) == "string" and #game.name > 0, "nombre de " .. id)
    expect(type(game.examples) == "string" and #game.examples > 0, "ejemplos de " .. id)
    expect(type(game.summary) == "string" and #game.summary > 0, "resumen de " .. id)
    primaryByView[game.primary] = (primaryByView[game.primary] or 0) + 1
    local profiles = VP.profilesForGameType(id)
    eq(profiles[1], game.primary, id .. ": principal primero")
    eq(#profiles, 1 + #game.alternatives, id .. ": principal + alternativas")
    for _, pvid in ipairs(profiles) do
      for _, mid in ipairs(game.movements) do
        eq(VP.supportsMovement(pvid, mid), true, id .. ": " .. pvid .. " admite " .. mid)
      end
      eq(VP.supportsGameType(pvid, id), true, id .. ": supportsGameType " .. pvid)
    end
    for _, vid in ipairs(VP.order) do
      local isProfile = false
      for _, pvid in ipairs(profiles) do if pvid == vid then isProfile = true end end
      eq(VP.supportsGameType(vid, id), isProfile, id .. ": no recomendada " .. vid)
    end
    eq(#VP.gameTypesForView(game.primary) > 0, true, id .. ": aparece en su vista principal")
  end
  for _, vid in ipairs(VP.order) do expect(primaryByView[vid] and primaryByView[vid] > 0, "vista principal usada: " .. vid) end
  -- Alias y resolución por nombre o id.
  local names = {
    { "arcade", "arcade" }, { "Arcade clásico", "arcade" }, { "shmup", "shmup" }, { "matamarcianos", "shmup" },
    { "Plataformas (side-scroller)", "plataformas" }, { "rpg-cenital", "rpg-cenital" }, { "twin-stick", "twin-stick" },
    { "Beat 'em up", "beat-em-up" }, { "Shooter aéreo", "shooter-aereo" }, { "estrategia-isometrica", "estrategia-isometrica" },
    { "puzzle-isometrico", "puzzle-isometrico" }, { "Granja / diorama", "granja-diorama" }, { "arcade-dimetrico", "arcade-dimetrico" },
    { "Aventura caballera", "aventura-caballera" }, { "accion-caballera", "accion-caballera" },
  }
  for _, pair in ipairs(names) do eq(VP.resolveGameType(pair[1]), pair[2], "tipo " .. pair[1]) end
  eq(VP.resolveGameType("simulador de punto de cruz"), nil, "tipo desconocido"); eq(VP.resolveGameType(nil), nil, "nil")
  local game, gid = VP.getGameType("matamarcianos"); eq(gid, "shmup", "getGameType id"); eq(game.primary, "top", "shmup principal")
  expectError(function() VP.getGameType("inexistente") end, "Unknown game type", "getGameType desconocido")
  local function listEq(actual, expected, label)
    eq(#actual, #expected, label .. " longitud")
    for i = 1, #expected do eq(actual[i], expected[i], label .. "[" .. i .. "]") end
  end
  listEq(VP.profilesForGameType("shmup"), { "top", "aerial" }, "shmup")
  listEq(VP.profilesForGameType("plataformas"), { "side" }, "plataformas")
  listEq(VP.profilesForGameType("beat-em-up"), { "topdown", "oblique", "aerial" }, "beat-em-up")
  listEq(VP.profilesForGameType("shooter-aereo"), { "aerial", "topdown" }, "shooter aéreo")
  listEq(VP.gameTypesForView("top"), { "arcade", "shmup", "twin-stick" }, "tipos con vista top")
  local forAerial = VP.gameTypesForMovement("aerial"); expect(#forAerial >= 1, "tipos con vuelo")
  local seen = {}; for _, id in ipairs(forAerial) do seen[id] = true end
  expect(seen["shooter-aereo"], "vuelo: shooter aéreo"); expect(not seen["plataformas"], "vuelo: sin plataformas")
  local forPlat = VP.gameTypesForMovement("platformer"); eq(#forPlat, 1, "solo un tipo con plataformas"); eq(forPlat[1], "plataformas", "plataformas")
  expectError(function() VP.gameTypesForMovement("nope") end, "Unknown movement scheme", "movimiento desconocido")
  expectError(function() VP.gameTypesForView("nope") end, "Unknown view profile", "vista desconocida")
end)

test("View profiles: características y sistemas del motor", function()
  local VP = require("src.engine.view_profiles")
  eq(#VP.featureOrder, 8, "8 características"); eq(#VP.systemOrder, 13, "13 sistemas")
  local matrix = VP.featureMatrix()
  eq(#matrix.views, 7, "matriz de características: vistas"); eq(#matrix.features, 8, "matriz de características: columnas")
  for _, vid in ipairs(VP.order) do
    for _, fid in ipairs(VP.featureOrder) do
      local value = VP.hasFeature(vid, fid)
      eq(type(value), "boolean", vid .. "." .. fid .. " booleano")
      eq(matrix.cells[vid][fid], value, "matriz " .. vid .. "." .. fid)
    end
  end
  expectError(function() VP.hasFeature("top", "volar") end, "Unknown view feature", "característica desconocida")
  -- Top: tablero plano 1:1, sin altura ni profundidad.
  for _, fid in ipairs({ "pseudoDepth", "depthSort", "height", "parallax", "aerialShadows", "wallCutaway", "frontPlaneFlat" }) do
    eq(VP.hasFeature("top", fid), false, "top." .. fid)
  end
  eq(VP.hasFeature("top", "groundPlaneFlat"), true, "top: suelo 1:1")
  -- Side-Scroller: parallax por capas y cara frontal plana; sin orden por profundidad interior.
  eq(VP.hasFeature("side", "parallax"), true, "side: parallax"); eq(VP.hasFeature("side", "frontPlaneFlat"), true, "side: frente 1:1")
  eq(VP.hasFeature("side", "height"), true, "side: Z"); eq(VP.hasFeature("side", "depthSort"), false, "side: sin orden Z")
  eq(VP.hasFeature("side", "aerialShadows"), false, "side: sin sombras aéreas"); eq(VP.hasFeature("side", "wallCutaway"), false, "side: sin recorte")
  -- Top-Down y Aérea: profundidad aparente, altura, orden, recorte de muros y sombras aéreas.
  for _, vid in ipairs({ "topdown", "aerial" }) do
    for _, fid in ipairs({ "pseudoDepth", "depthSort", "height", "aerialShadows", "wallCutaway" }) do
      eq(VP.hasFeature(vid, fid), true, vid .. "." .. fid)
    end
    for _, fid in ipairs({ "parallax", "frontPlaneFlat", "groundPlaneFlat" }) do
      eq(VP.hasFeature(vid, fid), false, vid .. "." .. fid)
    end
  end
  -- Axonométricas: profundidad, orden por suma y recorte de muros; solo la caballera conserva el frente 1:1.
  for _, vid in ipairs({ "isometric", "dimetric45", "oblique" }) do
    for _, fid in ipairs({ "pseudoDepth", "depthSort", "height", "wallCutaway" }) do
      eq(VP.hasFeature(vid, fid), true, vid .. "." .. fid)
    end
    for _, fid in ipairs({ "parallax", "aerialShadows", "groundPlaneFlat" }) do
      eq(VP.hasFeature(vid, fid), false, vid .. "." .. fid)
    end
    eq(VP.hasFeature(vid, "frontPlaneFlat"), vid == "oblique", vid .. ": frente 1:1 solo caballera")
  end
  -- Sistemas del motor: 13 sistemas, cada uno con vistas válidas y notas.
  local allViews = { "renderer", "animation", "physics", "vfx", "audio" }
  for _, sid in ipairs(allViews) do
    local system = VP.getSystem(sid)
    expect(system and type(system.name) == "string" and #system.name > 0, "sistema " .. sid)
    expect(type(system.note) == "string" and #system.note > 0, "nota " .. sid)
    eq(#VP.viewsForSystem(sid), 7, sid .. ": todas las vistas")
    for _, vid in ipairs(VP.order) do eq(VP.supportsSystem(vid, sid), true, vid .. " soporta " .. sid) end
  end
  eq(VP.supportsSystem("side", "weather"), true, "clima lateral en side"); eq(VP.supportsSystem("top", "weather"), false, "sin clima lateral en top")
  eq(VP.supportsSystem("top", "topdown_weather"), true, "clima cenital en top"); eq(VP.supportsSystem("topdown", "topdown_weather"), true, "clima cenital en topdown")
  eq(VP.supportsSystem("aerial", "topdown_weather"), true, "clima cenital en aérea"); eq(VP.supportsSystem("isometric", "topdown_weather"), false, "sin clima cenital en iso")
  eq(VP.supportsSystem("side", "reactive_mist"), true, "niebla en side"); eq(VP.supportsSystem("top", "reactive_mist"), false, "sin niebla reactiva en top")
  eq(VP.supportsSystem("topdown", "topdown_depth"), true, "profundidad topdown"); eq(VP.supportsSystem("aerial", "topdown_depth"), true, "profundidad aérea")
  eq(VP.supportsSystem("isometric", "topdown_depth"), false, "sin depthY en iso")
  eq(VP.supportsSystem("side", "sprite_collider"), true, "colliders en side"); eq(VP.supportsSystem("oblique", "sprite_collider"), false, "sin colliders alfa en oblicua")
  eq(VP.supportsSystem("topdown", "deferred_lighting"), true, "iluminación diferida en topdown"); eq(VP.supportsSystem("aerial", "deferred_lighting"), true, "iluminación diferida en aérea")
  eq(VP.supportsSystem("top", "deferred_lighting"), false, "sin iluminación diferida en top")
  eq(VP.supportsSystem("side", "scene_editor"), true, "editor lateral"); eq(VP.supportsSystem("topdown", "scene_editor"), false, "editor solo lateral")
  eq(VP.supportsSystem("isometric", "environment"), false, "entorno requiere adaptador en iso"); eq(VP.supportsSystem("aerial", "environment"), true, "entorno en aérea")
  local sysIso = VP.systemsFor("isometric"); eq(#sysIso, 5, "iso: 5 sistemas base")
  for i, sid in ipairs(allViews) do eq(sysIso[i], sid, "sistemas base de iso: " .. sid) end
  local sysAerial = VP.systemsFor("aerial")
  local aerialSeen = {}; for _, sid in ipairs(sysAerial) do aerialSeen[sid] = true end
  expect(aerialSeen.deferred_lighting and aerialSeen.topdown_depth and aerialSeen.topdown_weather and aerialSeen.reactive_mist, "aérea: sistemas cenitales")
  expect(not aerialSeen.weather and not aerialSeen.scene_editor, "aérea: sin clima lateral ni editor")
  local wcopy = VP.viewsForSystem("weather"); wcopy[1] = "top"; eq(VP.viewsForSystem("weather")[1], "side", "copia de vistas de sistema")
  eq(VP.viewsForSystem("weather")[1], "side", "clima lateral solo side"); eq(#VP.viewsForSystem("weather"), 1, "clima lateral: 1 vista")
  expectError(function() VP.getSystem("magia") end, "Unknown engine system", "sistema desconocido")
  expectError(function() VP.supportsSystem("top", "magia") end, "Unknown engine system", "supportsSystem desconocido")
  expectError(function() VP.viewsForSystem("magia") end, "Unknown engine system", "viewsForSystem desconocido")
  expectError(function() VP.systemsFor("magia") end, "Unknown view profile", "systemsFor vista desconocida")
  for _, vid in ipairs(VP.order) do
    local list = VP.systemsFor(vid); expect(#list >= 5, vid .. ": al menos los 5 sistemas base")
    for _, sid in ipairs(list) do eq(VP.supportsSystem(vid, sid), true, vid .. " ↔ " .. sid) end
  end
end)

test("View profiles: reutilización de sprites entre vistas", function()
  local VP = require("src.engine.view_profiles")
  local function levels(from, to)
    local c = VP.spriteCompatibility(from, to)
    expect(type(c.note) == "string" and #c.note > 0, "nota " .. from .. "→" .. to)
    eq(c.full, c.level == "identical", "full " .. from .. "→" .. to)
    eq(c.frontPlane, c.level == "identical" or c.level == "front-plane", "frontPlane " .. from .. "→" .. to)
    return c
  end
  -- Mismos ejes: Top-Down ↔ Aérea (capa aérea) y el propio perfil.
  local ta = levels("topdown", "aerial")
  eq(ta.level, "identical", "topdown→aerial"); eq(ta.full, true, "topdown→aerial total"); eq(ta.frontPlane, true, "topdown→aerial frente")
  eq(levels("aerial", "topdown").level, "identical", "aerial→topdown")
  eq(VP.canReuseSprites("topdown", "aerial"), true, "canReuseSprites topdown→aerial")
  eq(VP.canReuseSprites("aerial", "topdown"), true, "canReuseSprites aerial→topdown")
  for _, id in ipairs(VP.order) do
    local same = levels(id, id)
    eq(same.level, "identical", id .. " consigo misma"); eq(same.full, true, "full " .. id)
    eq(VP.canReuseSprites(id, id), true, "canReuseSprites " .. id)
  end
  eq(VP.spriteCompatibility("topdown", "aerial").note:find("Misma proyección", 1, true) ~= nil, true, "nota de ejes idénticos")
  -- Cara frontal 1:1 compartida por Side-Scroller y Oblicua (caballera); el resto no se reutiliza.
  for _, pair in ipairs({ { "side", "oblique" }, { "oblique", "side" } }) do
    local c = levels(pair[1], pair[2])
    eq(c.level, "front-plane", pair[1] .. "→" .. pair[2]); eq(c.full, false, "no total"); eq(c.frontPlane, true, "frente reutilizable")
    eq(VP.canReuseSprites(pair[1], pair[2]), false, "canReuseSprites falso"); eq(VP.canReuseFrontPlane(pair[1], pair[2]), true, "canReuseFrontPlane verdadero")
    expect(c.note:find("cara frontal", 1, true) ~= nil, "nota de frente 1:1")
  end
  local function isFrontPair(a, b) return (a == "side" and b == "oblique") or (a == "oblique" and b == "side") end
  local function isIdenticalPair(a, b) return a == b or (a == "topdown" and b == "aerial") or (a == "aerial" and b == "topdown") end
  local counts = { identical = 0, ["front-plane"] = 0, none = 0 }
  for _, from in ipairs(VP.order) do
    for _, to in ipairs(VP.order) do
      local c = levels(from, to)
      local rev = levels(to, from)
      eq(c.level, rev.level, "simetría " .. from .. "↔" .. to)
      local expected = isIdenticalPair(from, to) and "identical" or (isFrontPair(from, to) and "front-plane" or "none")
      eq(c.level, expected, "nivel " .. from .. "→" .. to)
      counts[c.level] = counts[c.level] + 1
      if expected ~= "identical" then eq(VP.canReuseSprites(from, to), false, "sin reutilización total " .. from .. "→" .. to) end
      eq(VP.canReuseFrontPlane(from, to), expected ~= "none", "frente " .. from .. "→" .. to)
    end
  end
  eq(counts.identical, 9, "pares idénticos (7 mismos + 2 topdown/aerial)")
  eq(counts["front-plane"], 2, "pares de cara frontal")
  eq(counts.none, 49 - 11, "pares que exigen redibujar")
  local isoTodim = levels("isometric", "dimetric45")
  eq(isoTodim.level, "none", "iso→dimétrica"); eq(isoTodim.frontPlane, false, "iso→dimétrica sin frente")
  expect(isoTodim.note:find("proporciones", 1, true) ~= nil, "nota de redibujar")
  eq(levels("top", "topdown").level, "none", "top→topdown"); eq(levels("side", "topdown").level, "none", "side→topdown")
  eq(levels("isometric", "oblique").level, "none", "iso→oblicua")
  expectError(function() VP.spriteCompatibility("top", "nave") end, "Unknown view profile", "vista desconocida")
end)

test("View profiles: informes Markdown y JSON", function()
  local VP = require("src.engine.view_profiles")
  local md = VP.reportMarkdown()
  eq(md:sub(1, 22), "# Perfiles de vista 2D", "título Markdown")
  expect(md:find("**7 vistas**", 1, true) and md:find("**7 movimientos**", 1, true), "recuento vistas y movimientos")
  expect(md:find("**13 tipos de juego**", 1, true) and md:find("**13 sistemas**", 1, true), "recuento tipos y sistemas")
  expect(md:find("X derecha, Y profundidad, Z altura", 1, true) ~= nil, "convenio de ejes")
  for _, header in ipairs({ "## Perfiles de vista", "## Movimientos", "## Matriz de compatibilidad vista ↔ movimiento",
    "## Tipos de juego", "## Características por vista", "## Reutilización de sprites entre vistas", "## Sistemas del motor compatibles" }) do
    expect(md:find(header, 1, true) ~= nil, "sección: " .. header)
  end
  for _, row in ipairs({ "| `isometric` | Isométrica |", "| `top` | Top |", "| `dimetric45` | Dimétrica 45° |",
    "| `oblique` | Oblicua (caballera) |", "| `aerial` | Aérea |", "| `beatEmUp` |", "| `diagonal45` |" }) do
    expect(md:find(row, 1, true) ~= nil, "fila Markdown: " .. row)
  end
  expect(md:find("Regla del artículo", 1, true) ~= nil, "regla del artículo en Markdown")
  expect(md:find("`total` = mismos ejes", 1, true) ~= nil, "leyenda de reutilización")
  expect(md:find("Aérea", 1, true) ~= nil and md:find("Top-Down", 1, true) ~= nil, "menciona Top-Down y Aérea")
  eq(md:sub(-1), "\n", "Markdown termina en salto de línea")
  -- JSON: delimitado, con recuentos y sin valores no finitos.
  local js = VP.reportJSON()
  eq(js:sub(1, 2), "{\n", "JSON abre"); eq(js:sub(-2), "}\n", "JSON cierra")
  expect(js:find('"generatedBy": "src/engine/view_profiles.lua"', 1, true) ~= nil, "generatedBy")
  expect(js:find('"views": 7', 1, true) ~= nil, "conteo views"); expect(js:find('"movements": 7', 1, true) ~= nil, "conteo movements")
  expect(js:find('"gameTypes": 13', 1, true) ~= nil, "conteo gameTypes"); expect(js:find('"systems": 13', 1, true) ~= nil, "conteo systems")
  expect(js:find('"families": 2', 1, true) ~= nil, "conteo families")
  expect(js:find('"id": "dimetric45"', 1, true) ~= nil and js:find('"id": "oblique"', 1, true) ~= nil, "ids de vistas en JSON")
  expect(js:find('"id": "beatEmUp"', 1, true) ~= nil and js:find('"id": "shooter-aereo"', 1, true) ~= nil, "ids de movimientos y juegos en JSON")
  expect(js:find('"primary": "aerial"', 1, true) ~= nil, "vista principal en JSON")
  expect(js:find(": nan", 1, true) == nil and js:find(": inf", 1, true) == nil and js:find(": -inf", 1, true) == nil, "sin valores no finitos")
  -- Estructura de jsonData().
  local data = VP.jsonData()
  eq(data.counts.views, 7, "jsonData.counts.views"); eq(data.counts.gameTypes, 13, "jsonData.counts.gameTypes")
  eq(#data.views, 7, "jsonData.views"); eq(#data.movements, 7, "jsonData.movements"); eq(#data.gameTypes, 13, "jsonData.gameTypes"); eq(#data.systems, 13, "jsonData.systems")
  for i, id in ipairs(VP.order) do
    eq(data.views[i].id, id, "jsonData vista " .. i)
    local p = VP.profiles[id]
    eq(data.views[i].name, p.name, "jsonData nombre " .. id); eq(data.views[i].family, p.family, "jsonData familia " .. id)
    eq(#data.views[i].movements, #p.movements, "jsonData movimientos " .. id)
    eq(data.compatibility[id]["beatEmUp"], VP.supportsMovement(id, "beatEmUp"), "jsonData compatibilidad " .. id)
    for _, fid in ipairs(VP.featureOrder) do eq(data.features[id][fid], VP.hasFeature(id, fid), "jsonData feature " .. id .. "." .. fid) end
  end
  for i, mid in ipairs(VP.movementOrder) do
    eq(data.movements[i].id, mid, "jsonData movimiento " .. i)
    eq(data.movements[i].name, VP.movements[mid].name, "jsonData nombre de movimiento " .. mid)
    eq(data.movements[i].altitude, VP.movements[mid].altitude, "jsonData altitud " .. mid)
  end
  for i, id in ipairs(VP.gameTypeOrder) do
    local game = VP.gameTypes[id]
    eq(data.gameTypes[i].id, id, "jsonData juego " .. i); eq(data.gameTypes[i].primary, game.primary, "jsonData principal " .. id)
    eq(data.gameTypes[i].profiles[1], game.primary, "jsonData perfiles " .. id)
  end
  for i, sid in ipairs(VP.systemOrder) do
    eq(data.systems[i].id, sid, "jsonData sistema " .. i); eq(#data.systems[i].views, #VP.systems[sid].views, "jsonData vistas de sistema " .. sid)
  end
  -- Formatos de report().
  eq(VP.report("md"), md, "report md"); eq(VP.report("markdown"), md, "report markdown"); eq(VP.report(), md, "report por defecto")
  eq(VP.report("JSON"), js, "report JSON (mayúsculas)"); eq(VP.report("json"), VP.reportJSON(), "report json")
  expect(VP.report("md") == VP.report("md"), "Markdown determinista"); expect(VP.report("json") == VP.report("json"), "JSON determinista")
  expectError(function() VP.report("yaml") end, "Unknown view profile report format", "formato desconocido")
  eq(VP.reportJSON(), js, "reportJSON idempotente"); eq(VP.reportMarkdown(), md, "reportMarkdown idempotente")
end)

test("View profiles: CLI, opciones y conflictos", function()
  local VP = require("src.engine.view_profiles")
  local function parse(args) return CLI.parse(args) end
  local function bad(args, pattern, label)
    local opts, err = CLI.parse(args)
    eq(opts, nil, (label or "args") .. ": debe fallar")
    expect(type(err) == "string" and err:lower():find(pattern:lower(), 1, true) ~= nil, (label or "args") .. ": error esperado '" .. pattern .. "' (fue: " .. tostring(err) .. ")")
    return err
  end
  local o = assert(parse({ "--profile=isometric" })); eq(o.profile, "isometric", "--profile=isometric")
  eq(assert(parse({ "--profile=Isométrica" })).profile, "isometric", "--profile alias con acento")
  eq(assert(parse({ "--profile=caballera" })).profile, "oblique", "--profile alias español")
  eq(assert(parse({ "--profile=vista superior" })).profile, "top", "--profile alias con espacio")
  local om = assert(parse({ "--profile=topdown", "--profile-movement=beat-em-up" }))
  eq(om.profile, "topdown", "--profile topdown"); eq(om.profileMovement, "beatEmUp", "--profile-movement alias")
  local of = assert(parse({ "--profile=aerial", "--profile-movement=free" })); eq(of.profileMovement, "free", "aérea admite libre")
  local oc = assert(parse({ "--profile=top", "--screenshot=out.png", "--frames=4", "--hud=0", "--size=1600x900" }))
  eq(oc.screenshot, "out.png", "captura con perfil"); eq(oc.frames, 4, "frames"); eq(oc.hud, false, "hud=0"); eq(oc.size[1], 1600, "ancho"); eq(oc.size[2], 900, "alto")
  local oi = assert(parse({ "--profile=oblique", "--profile-movement=diagonal45" })); eq(oi.profileMovement, "diagonal45", "oblicua admite 45°")
  bad({ "--profile" }, "Perfil de vista desconocido", "--profile sin valor")
  bad({ "--profile=" }, "Perfil de vista desconocido", "--profile vacío")
  bad({ "--profile=desconocido" }, "Perfil de vista desconocido", "--profile desconocido")
  bad({ "--profile=isometrica-plana" }, "Perfil de vista desconocido", "--profile alias inválido")
  bad({ "--profile-movement=8way" }, "--profile-movement requiere --profile", "movimiento sin perfil")
  bad({ "--profile-movement=teletransporte" }, "Movimiento de perfil desconocido", "movimiento desconocido")
  bad({ "--profile=side", "--profile-movement=8way" }, "no admite el movimiento", "side no admite 8way")
  bad({ "--profile=top", "--profile-movement=aerial" }, "no admite el movimiento", "top no admite vuelo")
  bad({ "--profile=top", "--profile-movement=platformer" }, "no admite el movimiento", "top no admite plataformas")
  eq(assert(parse({ "--profiles" })).profiles, "md", "--profiles por defecto Markdown")
  eq(assert(parse({ "--profiles=md" })).profiles, "md", "--profiles=md")
  eq(assert(parse({ "--profiles=json" })).profiles, "json", "--profiles=json")
  eq(assert(parse({ "--profiles=JSON" })).profiles, "json", "--profiles=JSON")
  eq(assert(parse({ "--profiles=markdown" })).profiles, "md", "--profiles=markdown")
  bad({ "--profiles=yaml" }, "Formato de catálogo inválido", "--profiles=yaml")
  bad({ "--profiles=" }, "Formato de catálogo inválido", "--profiles vacío")
  -- Conflictos con otros modos.
  for _, args in ipairs({
    { "--profile=top", "--test" }, { "--profile=top", "--benchmark" }, { "--profile=top", "--platformer" },
    { "--profile=top", "--physics-lab" }, { "--profile=top", "--radiance-lab" }, { "--profile=top", "--vfx-review=fire" },
    { "--profile=top", "--environment=lluvia" }, { "--profile=top", "--canopy" }, { "--profile=top", "--lighting" },
    { "--profiles", "--test" }, { "--profiles=json", "--benchmark" }, { "--profiles=json", "--profile=top" },
    { "--profiles=json", "--screenshot=x.png" }, { "--profiles=md", "--platformer" },
  }) do
    local opts, err = CLI.parse(args)
    eq(opts, nil, table.concat(args, " ") .. " debe fallar")
    expect(type(err) == "string" and err:find("modo independiente", 1, true) ~= nil, "conflicto " .. table.concat(args, " ") .. " → " .. tostring(err))
  end
  bad({ "--profiles=json", "--profile-movement=8way" }, "--profile-movement requiere --profile", "movimiento sin perfil con --profiles")
  -- La ayuda documenta las tres opciones.
  local usage = CLI.usage()
  for _, needle in ipairs({ "--profile=PERFIL", "--profile-movement=MOV", "--profiles[=md|json]" }) do
    expect(usage:find(needle, 1, true) ~= nil, "ayuda menciona " .. needle)
  end
  -- El informe se genera con el formato que devuelve el parser.
  eq(VP.report(assert(parse({ "--profiles=md" })).profiles), VP.reportMarkdown(), "CLI md → informe Markdown")
  eq(VP.report(assert(parse({ "--profiles=json" })).profiles), VP.reportJSON(), "CLI json → informe JSON")
end)

test("View profiles: laboratorio visual (navegación, movimiento, HUD y 7 vistas)", function()
  local VP = require("src.engine.view_profiles")
  local Lab = require("src.demo.view_lab")
  local lab = Lab.new({})
  eq(lab:profile().id, "topdown", "perfil por defecto del laboratorio"); eq(lab.movement, "4way", "movimiento por defecto"); eq(lab.showHud, true, "HUD visible por defecto")
  eq(lab.scene:getWidth(), 820, "ancho del lienzo de escena"); eq(lab.scene:getHeight(), 600, "alto del lienzo de escena")
  for _, name in ipairs({ "title", "name", "section", "body", "small", "chip" }) do expect(lab.fonts[name] ~= nil, "fuente " .. name .. " creada") end
  -- Perfil siguiente conserva el movimiento si es compatible (4way existe en Aérea).
  lab:keypressed("right"); eq(lab:profile().id, "aerial", "→ Aérea"); eq(lab.movement, "4way", "Aérea conserva 4way")
  lab:keypressed("down"); eq(lab.movement, "8way", "↓ 8way"); lab:keypressed("m"); eq(lab.movement, "diagonal45", "m → 45°"); lab:keypressed("up"); eq(lab.movement, "8way", "↑ 8way")
  lab:keypressed("up"); eq(lab.movement, "4way", "↑ 4way"); lab:keypressed("up"); eq(lab.movement, "aerial", "↑ envuelve a vuelo"); lab:keypressed("down"); eq(lab.movement, "4way", "↓ envuelve a 4way")
  -- Teclas numéricas y salto de compatibilidad: Side sólo admite plataformas; Top-Down las hereda.
  lab:keypressed("2"); eq(lab:profile().id, "side", "2 → Side-Scroller"); eq(lab.movement, "platformer", "Side fuerza plataformas")
  lab:keypressed("down"); eq(lab.movement, "platformer", "Side sólo admite un movimiento"); lab:keypressed("up"); eq(lab.movement, "platformer", "Side: ciclo estable")
  lab:keypressed("3"); eq(lab:profile().id, "topdown", "3 → Top-Down"); eq(lab.movement, "platformer", "Top-Down conserva plataformas (compatibilidad)")
  lab:keypressed("1"); eq(lab:profile().id, "top", "1 → Top"); eq(lab.movement, "4way", "Top vuelve a 4way")
  lab:keypressed("left"); eq(lab:profile().id, "oblique", "← envuelve a Oblicua"); eq(lab.movement, "4way", "Oblicua conserva 4way (compatible)")
  lab:keypressed("right"); eq(lab:profile().id, "top", "→ vuelve a Top")
  lab:select(2); lab:select(7); eq(lab:profile().id, "oblique", "select(7) → Oblicua"); eq(lab.movement, "8way", "Oblicua cae a su movimiento por defecto")
  for i, id in ipairs(VP.order) do lab:keypressed(tostring(i)); eq(lab:profile().id, id, "tecla " .. i .. " → " .. id) end
  -- Pausa, reinicio y tiempo congelado.
  local t0 = lab.time; lab:keypressed("space"); eq(lab.paused, true, "espacio pausa"); lab:update(0.5); near(lab.time, t0, 1e-9, "pausa congela el tiempo")
  lab:keypressed("space"); eq(lab.paused, false, "espacio reanuda"); lab:update(0.25); near(lab.time, t0 + 0.05, 1e-9, "update acota dt a 0,05")
  lab:select(5); eq(lab:profile().id, "isometric", "select(5)"); eq(lab.movement, "8way", "Isométrica: movimiento por defecto"); eq(lab.time, lab.freeze, "cambiar de perfil reinicia el tiempo")
  lab.movement = "free"; lab:keypressed("space"); lab:keypressed("r")
  eq(lab.movement, "8way", "R restaura el movimiento por defecto"); eq(lab.paused, false, "R quita la pausa"); eq(lab.time, lab.freeze, "R reinicia el tiempo")
  lab.movement = "free"; local tBefore = lab.time; lab:keypressed("up"); eq(lab.movement, "diagonal45", "↑ antes de free es 45°"); eq(lab.time, tBefore, "ciclar movimiento no altera el tiempo salvo congelar")
  -- HUD: H y F1 lo alternan.
  lab:keypressed("h"); eq(lab.showHud, false, "H oculta HUD"); lab:keypressed("h"); eq(lab.showHud, true, "H muestra HUD")
  lab:keypressed("f1"); eq(lab.showHud, false, "F1 oculta HUD"); lab:keypressed("f1"); eq(lab.showHud, true, "F1 muestra HUD")
  -- Opciones de construcción: alias, movimiento compatible/incompatible, modo captura y HUD.
  local labAlias = Lab.new({ profile = "Aérea", profileMovement = "platformer" })
  eq(labAlias:profile().id, "aerial", "alias en opciones"); eq(labAlias.movement, "platformer", "Aérea admite plataformas"); labAlias:release(); labAlias:release()
  eq(labAlias._released, true, "release idempotente")
  local labFallback = Lab.new({ profile = "side", profileMovement = "8way" })
  eq(labFallback.movement, "platformer", "movimiento incompatible cae al de defecto"); labFallback:release()
  local shot = Lab.new({ profile = "isometric", screenshot = "check_artifacts/no_usado.png", frames = 4, hud = false, simTime = 2.5 })
  eq(shot.time, 2.5, "tiempo determinista de captura"); eq(shot.freeze, 2.5, "freeze de captura"); eq(shot.opts.frames, 4, "frames de captura"); eq(shot.frames, 0, "contador inicial")
  eq(shot.showHud, false, "HUD desactivado en captura"); shot:update(0.5); near(shot.time, 2.5, 1e-9, "captura no avanza el tiempo")
  -- Dibujo de las 7 vistas con todos sus movimientos compatibles, además de overlay y panel.
  local g = love.graphics
  local canvas = g.newCanvas(820, 600)
  g.push("all"); g.setCanvas(canvas)
  local visited = 0
  for _, pid in ipairs(VP.order) do
    local subject = Lab.new({ profile = pid })
    eq(subject:profile().id, pid, "laboratorio para " .. pid)
    for _, mid in ipairs(VP.movementsFor(pid)) do
      subject.movement = mid; subject.time = 1.1
      subject:drawScene(g); visited = visited + 1
    end
    subject.movement = VP.profiles[pid].defaultMovement
    subject:drawOverlay(g, subject:profile()); subject:drawPanel(g, subject:profile())
    subject:drawGuide(g, "aerial", 0, 0)
    subject:release()
  end
  g.setCanvas(); g.pop(); canvas:release()
  eq(visited, 34, "combinaciones vista ↔ movimiento dibujadas")
  -- Guía de direcciones para los 7 esquemas de movimiento.
  local guideCanvas = g.newCanvas(120, 120)
  g.push("all"); g.setCanvas(guideCanvas)
  for _, mid in ipairs(VP.movementOrder) do lab:drawGuide(g, mid, 8, 8) end
  g.setCanvas(); g.pop(); guideCanvas:release()
  lab:release(); lab:release()
end)

test("View profiles: normalización, copias y puente con TopDown", function()
  local VP = require("src.engine.view_profiles")
  local TopDown = require("src.engine.topdown")
  eq(VP.normalize("  Isométrica  "), "isometrica", "normalize: espacios y acentos")
  eq(VP.normalize("Vista__Superior"), "vista-superior", "normalize: guiones bajos")
  eq(VP.normalize("AÉREA"), "aerea", "normalize: mayúsculas acentuadas")
  eq(VP.normalize("  Beat   Em Up "), "beat-em-up", "normalize: espacios internos")
  eq(VP.normalize("Perspectiva Caballera"), "perspectiva-caballera", "normalize: alias compuesto")
  eq(VP.normalize(42), nil, "normalize: número"); eq(VP.normalize({}), nil, "normalize: tabla"); eq(VP.normalize(nil), nil, "normalize: nil")
  eq(VP.resolve("   "), nil, "resolve: espacios"); eq(VP.resolve("perspectiva caballera"), "oblique", "resolve: espacios internos")
  eq(VP.resolve("3/4"), "topdown", "resolve: 3/4"); eq(VP.resolve("TOPDOWN"), "topdown", "resolve: mayúsculas")
  eq(VP.resolveMovement("DIAGONAL 45"), "diagonal45", "resolveMovement: espacios"); eq(VP.resolveMovement("4 direcciones"), "4way", "resolveMovement: alias ES")
  eq(VP.resolveMovement("Beat Em Up"), "beatEmUp", "resolveMovement: sin apóstrofo")
  eq(VP.resolve("4way"), nil, "un movimiento no es una vista"); eq(VP.resolveMovement("isometric"), nil, "una vista no es un movimiento")
  -- Copias defensivas y errores de consulta.
  local s1 = VP.summary(); s1.views = 99; s1.extra = true; eq(VP.summary().views, 7, "summary devuelve copia"); eq(VP.summary().extra, nil, "summary sin campos mutados")
  eq(#VP.list(), 7, "list longitud"); eq(VP.list()[1].id, "top", "list orden")
  local sysCopy = VP.systemsFor("side"); sysCopy[1] = "hack"; eq(VP.systemsFor("side")[1], "renderer", "systemsFor devuelve copia")
  local wcopy = VP.viewsForSystem("topdown_weather"); wcopy[1] = "side"; eq(VP.viewsForSystem("topdown_weather")[1], "top", "viewsForSystem copia")
  expectError(function() VP.viewsForMovement("teletransporte") end, "Unknown movement scheme", "viewsForMovement desconocido")
  expectError(function() VP.getGameType("falso") end, "Unknown game type", "getGameType desconocido")
  expectError(function() VP.profilesForGameType("falso") end, "Unknown game type", "profilesForGameType desconocido")
  expectError(function() VP.movementsFor("falso") end, "Unknown view profile", "movementsFor desconocido")
  -- Puente cenital: la proyección de Top-Down y Aérea coincide con la elevación del pivote de TopDown.lua.
  for x = -2, 2 do
    for y = -2, 2 do
      local u1, v1 = VP.project("topdown", x, y, 0); local u2, v2 = VP.project("aerial", x, y, 0)
      near(u1, u2, 1e-9, "topdown/aerial U"); near(v1, v2, 1e-9, "topdown/aerial V")
      local placed = TopDown.place({ id = "e" }, x * 32, y * 32 + 100, 9, 14)
      -- La coordenada de profundidad logical es el pivote de suelo (depthY), no la Y dibujada.
      near(TopDown.depthY(placed), y * 32 + 100, 1e-9, "depthY es el pivote de suelo")
      near(VP.depthKey("topdown", placed.x, TopDown.depthY(placed), 0), y * 32 + 100, 1e-9, "depthKey usa el pivote")
      near(VP.depthKey("aerial", placed.x, TopDown.depthY(placed), 0), y * 32 + 100, 1e-9, "depthKey aérea usa el pivote")
    end
  end
  local low = TopDown.place({ id = "low" }, 0, 90, 0, 0)
  local high = TopDown.place({ id = "high" }, 0, 90, 0, 40) -- misma base, más altura aparente
  near(TopDown.depthY(low), TopDown.depthY(high), 1e-9, "la elevación no cambia el pivote")
  near(VP.depthKey("topdown", low.x, TopDown.depthY(low), 0), VP.depthKey("topdown", high.x, TopDown.depthY(high), 0), 1e-9, "misma clave de profundidad")
  local ground = { id = "g", y = 200, depthPlane = TopDown.PLANE.ground, depthOffsetY = 0 }
  local object = { id = "o", y = 100, depthPlane = TopDown.PLANE.objects, depthOffsetY = 0 }
  expect(TopDown.behind(ground, object), "plano suelo va antes que objetos aunque tenga Y mayor")
  expect(VP.depthKey("topdown", 0, TopDown.depthY(ground), 0, TopDown.plane(ground)) < VP.depthKey("topdown", 0, TopDown.depthY(object), 0, TopDown.plane(object)), "depthKey respeta planos de TopDown")
  -- Todos los perfiles tienen modo de profundidad y oclusión documentados.
  for _, vid in ipairs(VP.order) do
    local p = VP.profiles[vid]
    expect(type(VP.depthModes[p.depthMode]) == "string", "modo de profundidad descrito: " .. vid)
    expect(type(VP.occlusionNames[p.occlusion]) == "string", "oclusión descrita: " .. vid)
    expect(#p.notes >= 3, "notas suficientes: " .. vid)
    expect(type(p.summary) == "string" and #p.summary > 20, "resumen: " .. vid)
  end
end)

test("Ruins: movimiento del jugador, animaciones direccionales y enemigos", function()
  local RuinsWorld = require("src.demo.ruins_world")
  local w = RuinsWorld.new({ width = 1280, height = 720 })
  expect(w.player.dynamic == true, "jugador debe ser dinámico en la escena")
  local x0, y0 = w.feetX, w.feetY
  for _ = 1, 10 do w:update(0.05, { mx = 1, my = 0 }) end
  expect(w.feetX > x0 + 20, "jugador se mueve a la derecha")
  eq(w.facing, "right", "orientación derecha")
  for _ = 1, 10 do w:update(0.05, { mx = 0, my = -1 }) end
  expect(w.feetY < y0 - 20, "jugador se mueve hacia arriba")
  eq(w.facing, "up", "orientación arriba")
  expect(#w.enemies == 9, "9 enemigos espaciados en las 6 zonas del Nivel 1 expandido")
  for _, e in ipairs(w.enemies) do
    expect(e.entity.dynamic == true, "enemigo dinámico: " .. e.kind)
    expect(#e.clips.attack >= 6, "frames de ataque separados: " .. e.kind)
    expect(#e.clips.death >= 6, "frames de muerte separados: " .. e.kind)
  end
  -- Probar auto-aim del Rayo Purificador (tecla 3) sobre el Slime cercano
  local slime = w.enemies[1]
  local hpBefore = slime.hp
  expect(w:keypressed("3"), "Tecla 3 lanza Rayo Purificador con auto-aim")
  expect(#w.beams >= 1, "Rayo Purificador crea haz")
  expect(slime.hp < hpBefore, "Rayo Purificador apunta y daña automáticamente al enemigo")
  expect(w:keypressed("1"), "Tecla 1 lanza Orbe Solar")
  expect(#w.projectiles >= 1, "Orbe Solar crea proyectil con luz")
  expect(w:keypressed("2"), "Tecla 2 lanza Nova de Linterna")
  expect(#w.waves >= 1, "Nova crea onda expansiva")
  expect(w:keypressed("4"), "Tecla 4 activa Paso de Luz (Dash)")
  expect(w.dashTimer > 0, "Dash activo tras tecla 4")
  -- Probar interacción con [F] en el cofre del Atrio Sur
  local chest = w.chests[1]
  w.feetX, w.feetY = chest.x, chest.y + 32
  expect(w:keypressed("f"), "Tecla F interactúa con el cofre cercano")
  expect(chest.opened == true, "el cofre queda abierto tras pulsar F")
  w:update(0.05, { mx = 0, my = 0 })
  w:reset()
  eq(w.hp, w.maxHp, "reset restaura salud")
  eq(w.level, 1, "reset restaura nivel RPG")
  eq(chest.opened, false, "reset cierra los cofres")
  w:release()
end)

test("TerrainBlend: height-blending por vecinos y shader GLSL splatmap", function()
  local TerrainBlend = require("src.engine.terrain_blend")
  local d1 = love.image.newImageData(32, 32)
  local d2 = love.image.newImageData(32, 32)
  d1:mapPixel(function() return 0.35, 0.36, 0.40, 1 end)
  d2:mapPixel(function() return 0.20, 0.65, 0.22, 1 end)
  local blended = TerrainBlend.blendImageData(d1, d2, { w = true })
  local r0, g0 = blended:getPixel(0, 16)
  local r1, g1 = blended:getPixel(31, 16)
  expect(g0 > g1 + 0.1, "el borde oeste mezcla el césped del vecino")
  expect(math.abs(r1 - 0.35) < 0.05, "el borde opuesto conserva la piedra base")
  blended:release()
  -- Opción 2: Shader GLSL de Terrain Splatting + Normal Blending + Splines + Pincel F8
  local TerrainPainter = require("src.engine.terrain_painter")
  local t1, t2 = love.graphics.newImage(d1), love.graphics.newImage(d2)
  local splat = TerrainBlend.newSplatRenderer({
    textures = { t1, t2, t1, t2 },
    worldWidth = 1024, worldHeight = 1024,
    splatWidth = 32, splatHeight = 32,
  })
  splat:paint(0.5, 0.5, 0.35, 2, 0.9)
  splat:paintRect(0, 0, 256, 256, 3, 0.9, 64)
  splat:paintSpline({ { 100, 512 }, { 512, 480 }, { 900, 540 } }, 96, 4, 0.95)
  local _, gp, _, ap = splat.splatData:getPixel(16, 16)
  expect(gp > 0.2 or ap > 0.2, "splatmap registra peso pintado en canales G/A")
  local painter = TerrainPainter.new(splat)
  expect(painter:keypressed("f8") == true and painter.active == true, "F8 activa el pincel de terreno")
  expect(painter:keypressed("3") == true and painter.channel == 3, "tecla 3 selecciona capa 3")
  expect(painter:keypressed("tab") == true, "Tab cambia la textura de la capa desde TerrainLibrary (28)")
  expect(painter:keypressed("p") == true and painter.splineMode == true, "tecla P activa modo Spline")
  local TerrainLibrary = require("src.engine.terrain_library")
  eq(#TerrainLibrary.list(), 44, "TerrainLibrary expone 44 materiales PBR de terreno y líquidos")
  local canvas = love.graphics.newCanvas(64, 64)
  love.graphics.setCanvas(canvas)
  splat:setLayerType(4, "lava")
  splat:drawAlbedo(0, 0, 64, 64)
  splat:drawNormal(0, 0, 64, 64)
  splat:drawEmission(0, 0, 64, 64)
  love.graphics.setCanvas()
  local idx, ftype = splat:sampleLayerAt(512, 512)
  expect(idx >= 1 and idx <= 6 and type(ftype) == "string", "sampleLayerAt devuelve capa y tipo jugable")
  canvas:release(); splat:release(); t1:release(); t2:release(); d1:release(); d2:release()
end)

test("VfxEffek: spritesheets Effekseer, ribbons y anillos GLSL", function()
  local VfxEffek = require("src.engine.vfx_effek")
  local d = love.image.newImageData(64, 64)
  d:mapPixel(function() return 1, 0.8, 0.3, 1 end)
  local img = love.graphics.newImage(d)
  local sheet = VfxEffek.loadSheet(img, { cols = 2, rows = 2, fps = 20 })
  eq(sheet.count, 4, "loadSheet crea 4 quads para grid 2x2")
  local fx = VfxEffek.new()
  fx:playSheet(sheet, 32, 32, { scale = 0.5 })
  local r = fx:newRibbon({ width = 10, life = 0.25 })
  r:push(10, 10); r:push(30, 10); r:push(50, 20)
  fx:spawnRing(32, 32, { radius = 40, duration = 0.3 })
  eq(#fx.instances, 1, "spritesheet activo")
  eq(#fx.ribbons, 1, "ribbon activo")
  eq(#fx.rings, 1, "anillo GLSL activo")
  local canvas = love.graphics.newCanvas(64, 64)
  love.graphics.setCanvas(canvas)
  fx:draw()
  love.graphics.setCanvas()
  for _ = 1, 12 do fx:update(0.05) end
  r:finish()
  for _ = 1, 10 do fx:update(0.05) end
  eq(#fx.instances, 0, "spritesheet termina y se limpia")
  eq(#fx.rings, 0, "anillo termina y se limpia")
  eq(#fx.ribbons, 0, "ribbon termina y se limpia")
  canvas:release(); img:release(); d:release()
end)

test("PbrMaps: generación Sobel de Normal Map normalizado", function()
  local PbrMaps = require("src.engine.pbr_maps")
  local d = love.image.newImageData(16, 16)
  d:mapPixel(function(x) return x / 15, x / 15, x / 15, 1 end)
  local nd = PbrMaps.normalDataFromImageData(d, 2.0)
  local r, g, b = nd:getPixel(8, 8)
  local nx, ny, nz = r * 2 - 1, g * 2 - 1, b * 2 - 1
  expect(nx < -0.1, "gradiente creciente en X inclina la normal hacia -X")
  expect(math.abs(ny) < 0.05, "sin gradiente en Y la componente ny es ~0")
  expect(nz > 0.5, "la normal apunta hacia +Z")
  near(math.sqrt(nx * nx + ny * ny + nz * nz), 1.0, 0.04, "normal unitaria")
  nd:release(); d:release()
end)

test("SdfJfa: JFA en GPU genera SDF y DFAO", function()
  local SdfJfa = require("src.engine.sdf_jfa")
  local Camera = require("src.engine.camera")
  local cam = Camera.new({ x = 100, y = 100, width = 256, height = 256, zoom = 1 })
  local jfa = SdfJfa.new(256, 256)
  local res = jfa:compute(cam, { { 80, 80, 120, 120 } })
  expect(res ~= nil, "JFA devuelve canvas SDF")
  local canvas = love.graphics.newCanvas(256, 256)
  love.graphics.setCanvas(canvas)
  love.graphics.clear(1, 1, 1, 1)
  jfa:drawAO(256, 256, 0.05, 0.4)
  love.graphics.setCanvas()
  canvas:release(); jfa:release()
end)

test("UIToolkit: Flexbox layout, USS :hover, data binding y 9-slice", function()
  local UI = require("src.engine.ui_toolkit")
  local clicked, hp = false, 0.75
  local d = love.image.newImageData(32, 32)
  d:mapPixel(function() return 0.6, 0.5, 0.3, 1 end)
  local img = love.graphics.newImage(d)
  local btn = UI.Element({
    type = "button", classes = { "btn" }, text = "Play",
    nineSlice = { image = img, left = 6, right = 6, top = 6, bottom = 6 },
    onClick = function() clicked = true end,
  })
  local bar = UI.Element({
    type = "bar", style = { width = 200, height = 30 },
    frameImage = img, fillImage = img,
    bind = { value = function() return hp end },
  })
  local doc = UI.Document({
    width = 800, height = 600,
    stylesheet = {
      [".row"] = { position = "absolute", left = 20, top = 20, width = 400, height = 60, direction = "row", gap = 10 },
      [".btn"] = { width = 100, height = 40 },
      [".btn:hover"] = { borderColor = { 1, 1, 0, 1 } },
    },
    root = UI.Element({
      type = "box", style = { width = "100%", height = "100%" },
      children = { UI.Element({ type = "box", classes = { "row" }, children = { btn, bar } }) },
    }),
  })
  doc:layout(800, 600)
  eq(btn.rect.x, 20, "Flexbox coloca primer hijo en left=20")
  eq(bar.rect.x, 130, "Flexbox coloca segundo hijo tras width+gap")
  doc:update(0.1, 40, 35, false)
  expect(btn.hovered == true, "pseudo-estado :hover activo bajo cursor")
  near(bar.value, 0.75, 1e-6, "data binding actualiza valor de barra")
  expect(doc:mousepressed(40, 35, 1), "clic en botón consumido")
  expect(clicked == true, "callback onClick ejecutado")
  local canvas = love.graphics.newCanvas(800, 600)
  love.graphics.setCanvas(canvas)
  doc:draw()
  love.graphics.setCanvas()
  canvas:release(); img:release(); d:release()
end)

test("SceneAudit: sin solapamientos ni deformaciones UI en Ruinas", function()
  local SceneAudit = require("src.util.scene_audit")
  local UI = require("src.engine.ui_toolkit")
  -- Verifica auto-detección de canal transparente en lantern_frame.png
  local lData = love.image.newImageData("assets/ruins/ui/lantern_frame.png")
  local rect = UI.detectFillRect(lData, { sampleX = 0.55, bleed = 0.014 })
  lData:release()
  expect(rect ~= nil, "UI.detectFillRect detecta canal transparente de lantern_frame")
  expect(rect.y > 0.35 and rect.y < 0.48, "canal vertical detectado en banda correcta")
  expect(rect.w > 0.55 and rect.h > 0.18, "canal con dimensiones válidas")

  -- Audita la escena completa de Ruinas (HUD + props estáticos)
  local report = SceneAudit.runRuins({ width = 1280, height = 720 })
  expect(report.ui.checked >= 10, "UI auditada (" .. report.ui.checked .. " elementos)")
  expect(report.props.checked >= 20, "props auditados (" .. report.props.checked .. " sólidos)")
  if not report.ok then
    local lines = {}
    for _, it in ipairs(report.issues) do
      lines[#lines + 1] = it.kind .. " [" .. it.element .. "] " .. it.detail
    end
    error("SceneAudit detectó incidencias:\n  " .. table.concat(lines, "\n  "))
  end
end)

test("Atmosphere: niebla volumétrica GPU, god rays, curl noise, viento y humedad", function()
  local Atmosphere = require("src.engine.atmosphere")
  local Camera = require("src.engine.camera")
  local atm = Atmosphere.new({ biome = "camp", worldW = 1024, worldH = 1024, moteCount = 16 })
  local tree = { x = 300, y = 400, rotation = 0, scale = 1 }
  atm:registerWindNode(tree, 0.05, 2.0)
  atm:registerEmberSource(320, 420)
  atm:setBiome("wolves") -- lluvia alta -> humedad y viento elevados
  local mockSplat = { wetness = 0, time = 0 }
  local mockFrame = { ambient = { 0.1, 0.1, 0.1 } }
  local mx0, my0 = atm.motes[1].x, atm.motes[1].y
  for _ = 1, 20 do
    atm:update(0.05, 310, 410, mockSplat, mockFrame)
  end
  expect(mockSplat.wetness > 0.5, "humedad dinámica aumenta al entrar en bioma lluvioso (" .. mockSplat.wetness .. ")")
  expect(math.abs(tree.rotation) > 1e-4, "viento orgánico oscila la rotación de la vegetación")
  expect(atm.motes[1].x ~= mx0 or atm.motes[1].y ~= my0, "partículas Curl Noise se desplazan orgánicamente")
  local cam = Camera.new({ x = 310, y = 410, width = 320, height = 180, zoom = 1 })
  local canvas = love.graphics.newCanvas(320, 180)
  love.graphics.setCanvas(canvas)
  atm:draw(cam, 310, 410, { { x = 320, y = 420, radius = 200, intensity = 1, color = { 1, 0.6, 0.2 } } }, 220)
  love.graphics.setCanvas()
  canvas:release(); atm:release()
end)

test("Ruins: sello de 3 cristales y teletransporte a la Sala del Jefe", function()
  local RuinsWorld = require("src.demo.ruins_world")
  local w = RuinsWorld.new({ width = 1280, height = 720 })
  expect(w.portal.active == false, "el portal comienza sellado")
  expect(w.inBossArena == false, "el jugador comienza fuera de la sala del jefe")
  expect(w.boss and w.boss.y > 2200, "el Gólem Jefe espera dentro de su Cámara sellada")

  -- Sintoniza los 3 cristales rúnicos con [F]
  for _, s in ipairs(w.shrines) do
    w.feetX, w.feetY = s.x, s.y + 40
    expect(w:interact() == true, "cristal sintonizado: " .. s.name)
  end
  expect(w.shrinesActivated == 3 and w.portal.active == true, "los 3 cristales abren el Portal del Santuario")

  -- Cruza el Portal del Santuario hacia la Cámara del Gólem
  w.feetX, w.feetY = w.portal.x, w.portal.y + 50
  expect(w:interact() == true, "interacción con el portal activo")
  expect(w.inBossArena == true and w.feetY > 2400, "teletransportado dentro de la Cámara del Gólem Rúnico")
  -- Puzle de Linterna: encender un brasero apagado suma luz y XP
  expect(#w.puzzleBraziers == 3, "3 braseros de puzle de Linterna presentes")
  expect(w:igniteBrazier(w.puzzleBraziers[1]) == true and w.puzzleBraziers[1].lit == true, "brasero encendido por Linterna")

  -- Cambio entre los 4 niveles diferenciados (Templo, Bosque Niebla, Cumbres Nieve, Pantano Lluvia)
  for _, lvl in ipairs({ "forest", "snow", "swamp", "temple" }) do
    w:loadLevel(lvl)
    eq(w.levelId, lvl, "nivel cargado: " .. lvl)
    expect(#w.shrines == 3 and w.portal ~= nil and w.boss ~= nil, "nivel " .. lvl .. " tiene 3 objetivos, portal y jefe")
  end
  w:release()
end)

test("Water: shader dedicado, caústicas, reflejos y ondas interactivas", function()
  local Water = require("src.engine.water")
  local Camera = require("src.engine.camera")
  local d = love.image.newImageData(64, 64)
  d:mapPixel(function(x, y)
    local dist = math.sqrt((x - 31.5) ^ 2 + (y - 31.5) ^ 2) / 28
    return 0.35, 0.55, 0.72, dist < 1 and 1 or 0
  end)
  local sprite = love.graphics.newImage(d)
  local water = Water.new()
  water:addBody({ x = 200, y = 200, sprite = sprite, scale = 1.5, caustics = 0.5 })
  water:update(0.05, 200, 200) -- pisada dentro del charco -> genera onda interactiva
  expect(#water.ripples >= 1, "pisar un cuerpo de agua genera onda interactiva")
  local cam = Camera.new({ x = 200, y = 200, width = 320, height = 180, zoom = 1 })
  local canvas = love.graphics.newCanvas(320, 180)
  love.graphics.setCanvas(canvas)
  water:draw(cam, { { x = 210, y = 190, radius = 180, intensity = 1, color = { 1, 0.65, 0.25 } } }, 0.6)
  water:drawSurfaceEffects(cam, 200, 200)
  love.graphics.setCanvas()

  -- Puentes transitables, profundidad y bloqueo de agua profunda
  local mockSplat = {
    sampleLayerAt = function(_, wx, wy)
      if wx > 400 then return 4, "water", 0.90 end
      return 1, "static", 1.0
    end
  }
  expect(water:isDeepBlocked(500, 200, mockSplat) == true, "agua profunda bloquea el paso sin puente")
  water:addBridge({ x = 500, y = 200, w = 120, h = 80 })
  expect(water:isOnBridge(500, 200) == true, "actor detectado sobre puente")
  expect(water:isDeepBlocked(500, 200, mockSplat) == false, "puente permite cruzar agua profunda")
  expect(#water.splashes > 0, "caminar en agua genera micro-salpicaduras")

  canvas:release(); water:release(); sprite:release(); d:release()
end)

test("TriggerZone: onEnter, onStay, onExit, histéresis y prioridad", function()
  local TriggerZone = require("src.engine.trigger_zone")
  local tz = TriggerZone.new()
  local log = {}
  tz:add({
    id = "forest", tag = "biome", x1 = 0, y1 = 0, x2 = 100, y2 = 100, priority = 1, hysteresis = 10,
    onEnter = function() log[#log + 1] = "enter:forest" end,
    onExit = function() log[#log + 1] = "exit:forest" end,
  })
  tz:add({
    id = "shrine", tag = "biome", shape = "circle", x = 50, y = 50, radius = 20, priority = 5,
    onEnter = function() log[#log + 1] = "enter:shrine" end,
    onExit = function() log[#log + 1] = "exit:shrine" end,
  })
  tz:update(50, 50, 0.016)
  eq(tz:getActiveByTag("biome").id, "shrine", "prioridad más alta prevalece en zonas anidadas")
  -- Salir a x=105 sigue dentro de forest gracias a histéresis=10, pero sale de shrine
  tz:update(105, 50, 0.016)
  eq(tz:getActiveByTag("biome").id, "forest", "histéresis evita parpadeo en borde")
  -- Salir más allá de la histéresis dispara onExit
  tz:update(120, 50, 0.016)
  eq(tz:getActiveByTag("biome"), nil, "salir completamente desactiva el trigger")
  expect(log[#log] == "exit:forest", "onExit disparado al abandonar la zona")

  -- Multi-actor, filtrado por etiquetas (LayerMask), volumen Unbound + BlendRadius y Cooldown
  local tz2 = TriggerZone.new()
  local enters = 0
  tz2:add({ id = "global_night", tag = "vol", unbound = true, priority = 0 })
  tz2:add({
    id = "player_only", tag = "vol", shape = "circle", x = 200, y = 200, radius = 40,
    priority = 5, blendRadius = 40, cooldown = 1.0, acceptTags = { "player" },
    onEnter = function() enters = enters + 1 end,
  })
  local playerA = { id = "p1", tag = "player" }
  local enemyB  = { id = "e1", tag = "enemy" }
  tz2:update(200, 200, 0.016, enemyB)
  eq(enters, 0, "acceptTags bloquea actores que no coinciden")
  tz2:update(200, 200, 0.016, playerA)
  eq(enters, 1, "acceptTags permite entrar al jugador")
  -- Cooldown impide reactivación inmediata al salir y volver a entrar
  tz2:update(500, 500, 0.016, playerA)
  tz2:update(200, 200, 0.016, playerA)
  eq(enters, 1, "cooldown evita reactivación inmediata")
  -- VolumeStack (Unbound + BlendRadius suave a mitad de borde: distancia 20 de blendRadius 40 -> peso 0.5)
  local stack = tz2:evaluateVolumeStack(260, 200, "vol")
  eq(#stack, 2, "stack incluye volumen global unbound y volumen local en transición")
  eq(stack[1].zone.id, "global_night")
  eq(stack[2].zone.id, "player_only")
  near(stack[2].weight, 0.5, 0.02, "blendRadius calcula peso smoothstep continuo en el borde")

  -- EventBus, acciones declarativas con delay y EventGate (AND de 2 placas -> abre puerta)
  local tz3 = TriggerZone.new()
  local evLog = {}
  tz3:on("reja_cerrada", function() evLog[#evLog + 1] = "reja_cerrada" end)
  tz3:on("oleada", function(p) evLog[#evLog + 1] = "oleada:" .. p.count end)
  tz3:on("puerta_abierta", function() evLog[#evLog + 1] = "puerta_abierta" end)

  tz3:add({
    id = "emboscada", shape = "circle", x = 100, y = 100, radius = 30, once = true,
    onEnterActions = {
      { event = "reja_cerrada", delay = 0 },
      { event = "oleada", delay = 0.25, payload = { count = 3 } },
    },
  })
  tz3:add({ id = "placa1", shape = "circle", x = 300, y = 100, radius = 20, once = true, emitOnEnter = "p1_ok" })
  tz3:add({ id = "placa2", shape = "circle", x = 400, y = 100, radius = 20, once = true, emitOnEnter = "p2_ok" })
  tz3:addGate({ id = "doble_placa", listen = { "p1_ok", "p2_ok" }, mode = "all", emit = "puerta_abierta" })

  tz3:update(100, 100, 0.05)
  eq(table.concat(evLog, ","), "reja_cerrada", "acción inmediata disparada al entrar")
  tz3:update(100, 100, 0.30)
  eq(table.concat(evLog, ","), "reja_cerrada,oleada:3", "acción con delay disparada tras 0.25s")
  tz3:update(300, 100, 0.05)
  expect(not table.concat(evLog, ","):find("puerta_abierta", 1, true), "compuerta AND espera la segunda placa")
  tz3:update(400, 100, 0.05)
  expect(table.concat(evLog, ","):find("puerta_abierta", 1, true) ~= nil, "compuerta AND abre la puerta al activar ambas placas")
end)

test("UnityAPI.Mathf: Lerp, LerpAngle, MoveTowards, SmoothDamp, PingPong y Repeat", function()
  local Evol = require("src.engine.unity_api")
  local Mathf = Evol.Mathf
  eq(Mathf.Clamp(15, 0, 10), 10)
  eq(Mathf.Clamp01(-0.5), 0)
  near(Mathf.Lerp(10, 20, 0.5), 15, 1e-4)
  near(Mathf.Lerp(10, 20, 2.0), 20, 1e-4)
  near(Mathf.LerpUnclamped(10, 20, 2.0), 30, 1e-4)
  near(Mathf.InverseLerp(10, 20, 15), 0.5, 1e-4)
  near(Mathf.LerpAngle(350, 10, 0.5), 360, 1e-3)
  near(Mathf.DeltaAngle(350, 10), 20, 1e-3)
  near(Mathf.MoveTowards(0, 10, 3), 3, 1e-4)
  near(Mathf.MoveTowards(9, 10, 3), 10, 1e-4)
  near(Mathf.SmoothStep(0, 10, 0.5), 5, 1e-4)
  near(Mathf.Repeat(3.5, 2.0), 1.5, 1e-4)
  near(Mathf.PingPong(3.0, 2.0), 1.0, 1e-4)
  expect(Mathf.Approximately(0.1 + 0.2, 0.3), "Approximately tolera error flotante")

  -- SmoothDamp converge hacia target tanto con retorno múltiple como con tabla ref
  local velRef = { value = 0 }
  local val = 0
  for _ = 1, 120 do
    val = Mathf.SmoothDamp(val, 100, velRef, 0.15, Mathf.Infinity, 1 / 60)
  end
  near(val, 100, 0.5, "SmoothDamp converge al objetivo")
  local noise = Mathf.PerlinNoise(1.23, 4.56)
  expect(noise >= 0 and noise <= 1, "PerlinNoise en [0, 1]")
end)

test("UnityAPI.Vector2: direcciones, operadores, Reflect, MoveTowards y SmoothDamp", function()
  local Evol = require("src.engine.unity_api")
  local Vector2 = Evol.Vector2
  local a = Vector2(3, 4)
  near(a.magnitude, 5, 1e-4)
  eq(a.sqrMagnitude, 25)
  near(a.normalized.magnitude, 1, 1e-4)

  -- Las constantes devuelven instancias frescas (mutar una no corrompe Vector2.up)
  local u = Vector2.up
  eq(u.x, 0); eq(u.y, -1)
  u.x = 99
  eq(Vector2.up.x, 0, "constantes de Vector2 son inmutables")

  expect((Vector2(1, 2) + Vector2(3, 4)) == Vector2(4, 6))
  expect((Vector2(2, 3) * 2) == Vector2(4, 6))
  near(Vector2.Distance(Vector2.zero, a), 5, 1e-4)
  near(Vector2.Dot(Vector2.right, Vector2.down), 0, 1e-4)
  near(Vector2.Angle(Vector2.right, Vector2.down), 90, 1e-3)
  near(Vector2.SignedAngle(Vector2.right, Vector2.down), 90, 1e-3)
  near(Vector2.SignedAngle(Vector2.right, Vector2.up), -90, 1e-3)
  expect(Vector2.Perpendicular(Vector2.right) == Vector2.down)
  expect(Vector2.Reflect(Vector2(1, 1), Vector2.up) == Vector2(1, -1))
  near(Vector2.ClampMagnitude(Vector2(10, 0), 4).magnitude, 4, 1e-4)
  expect(Vector2.MoveTowards(Vector2.zero, Vector2(10, 0), 3) == Vector2(3, 0))

  local cur, vel = Vector2.zero, Vector2.zero
  for _ = 1, 120 do
    cur, vel = Vector2.SmoothDamp(cur, Vector2(50, -30), vel, 0.15, math.huge, 1 / 60)
  end
  near(cur.x, 50, 0.5)
  near(cur.y, -30, 0.5)
end)

test("UnityAPI.Transform, Color, Random y Time: jerarquía y utilidades", function()
  local Evol = require("src.engine.unity_api")
  local world = Evol.World.new()
  local parent = Evol.GameObject.new("Parent", { world = world, x = 100, y = 50 })
  local child = Evol.GameObject.new("Child", { world = world, x = 10, y = 0 })
  child.transform:SetParent(parent.transform, false)
  near(child.transform.position.x, 110, 1e-3)
  parent.transform:Rotate(90)
  near(child.transform.position.x, 100, 1e-2)
  near(child.transform.position.y, 60, 1e-2)

  local c = Evol.Color.FromHex("#FF8000")
  near(c.r, 1, 1e-2); near(c.g, 128 / 255, 1e-2); near(c.b, 0, 1e-2)

  Evol.Random.InitState(42)
  local p = Evol.Random.insideUnitCircle()
  expect(p.magnitude <= 1.0001, "insideUnitCircle dentro del radio 1")

  Evol.Time.reset()
  Evol.Time.timeScale = 0.5
  Evol.Time.step(0.02)
  near(Evol.Time.deltaTime, 0.01, 1e-5)
  near(Evol.Time.unscaledDeltaTime, 0.02, 1e-5)
  Evol.Time.reset()
end)

test("UnityAPI.MonoBehaviour: ciclo de vida, Coroutines, TriggerZone y Physics2D", function()
  local Evol = require("src.engine.unity_api")
  local TriggerZone = require("src.engine.trigger_zone")
  Evol.Time.reset()
  local world = Evol.World.new()
  local trace = {}

  local Hero = Evol.MonoBehaviour.define("Hero", { speed = 100 })
  function Hero:Awake()       trace[#trace + 1] = "Awake" end
  function Hero:OnEnable()    trace[#trace + 1] = "OnEnable" end
  function Hero:Start()
    trace[#trace + 1] = "Start"
    self:StartCoroutine(function()
      trace[#trace + 1] = "CoStart"
      coroutine.yield(Evol.WaitForSeconds(0.05))
      trace[#trace + 1] = "CoDone"
    end)
  end
  function Hero:FixedUpdate() trace[#trace + 1] = "FixedUpdate" end
  function Hero:Update()      trace[#trace + 1] = "Update" end
  function Hero:LateUpdate()  trace[#trace + 1] = "LateUpdate" end
  function Hero:OnTriggerEnter2D(zone) trace[#trace + 1] = "TriggerEnter:" .. zone.id end
  function Hero:OnTriggerExit2D(zone)  trace[#trace + 1] = "TriggerExit:" .. zone.id end
  function Hero:OnDisable()   trace[#trace + 1] = "OnDisable" end
  function Hero:OnDestroy()   trace[#trace + 1] = "OnDestroy" end

  local player = Evol.GameObject.new("Lumen", { world = world, tag = "Player", x = 50, y = 50 })
  player.colliderRadius = 16
  local comp = player:AddComponent(Hero)
  eq(Evol.GameObject.FindWithTag("Player", world), player)
  eq(player:GetComponent("Hero"), comp)

  -- Puente TriggerZone -> OnTriggerEnter2D / OnTriggerExit2D
  local tz = TriggerZone.new()
  tz:add({ id = "altar", shape = "circle", x = 50, y = 50, radius = 30 })
  world:bindTriggerZone(tz, player)

  -- Frame 1: Awake/OnEnable ya ocurrieron en AddComponent; Start -> FixedUpdate -> TriggerEnter -> Update -> LateUpdate
  world:step(0.02)
  eq(trace[1], "Awake")
  eq(trace[2], "OnEnable")
  eq(trace[3], "Start")
  eq(trace[4], "CoStart")
  expect(table.concat(trace, ","):find("TriggerEnter:altar", 1, true) ~= nil, "OnTriggerEnter2D disparado")

  -- Avanzar tiempo para completar WaitForSeconds(0.05) y salir del trigger
  player.transform.position = Evol.Vector2(200, 200)
  world:step(0.03)
  world:step(0.03)
  local joined = table.concat(trace, ",")
  expect(joined:find("CoDone", 1, true) ~= nil, "Coroutine completada tras WaitForSeconds")
  expect(joined:find("TriggerExit:altar", 1, true) ~= nil, "OnTriggerExit2D disparado al salir")

  -- Physics2D.OverlapCircle y Raycast
  local hit = Evol.Physics2D.OverlapCircle(Evol.Vector2(205, 200), 10, nil, world)
  eq(hit, player)
  local ray = Evol.Physics2D.Raycast(Evol.Vector2(100, 200), Evol.Vector2.right, 200, { world = world })
  expect(ray and ray.gameObject == player, "Raycast golpea al jugador")

  -- Destrucción diferida dispara OnDisable -> OnDestroy
  Evol.GameObject.Destroy(player, 0, world)
  world:step(0.016)
  local finalJoined = table.concat(trace, ",")
  expect(finalJoined:find("OnDisable,OnDestroy", 1, true) ~= nil, "Destroy ejecuta OnDisable y OnDestroy")
  eq(Evol.GameObject.FindWithTag("Player", world), nil)
  Evol.Time.reset()
end)

test("UnityAPI.cs2lua: ShadowStalker.cs transpilado patrulla, persigue y se aturde", function()
  local Evol = require("src.engine.unity_api")
  local TriggerZone = require("src.engine.trigger_zone")
  local ShadowStalker = require("scripts_gen.ShadowStalker")
  Evol.Time.reset()
  local world = Evol.World.new()

  -- Jugador lejos (fuera de aggroRadius=260) -> el enemigo debe patrullar sus waypoints
  local player = Evol.GameObject.new("Lumen", { world = world, tag = "Player", x = 800, y = 0 })
  local enemy = Evol.GameObject.new("Stalker", { world = world, tag = "Enemy", x = 0, y = 0 })
  local ai = enemy:AddComponent(ShadowStalker)

  local tz = TriggerZone.new()
  tz:add({ id = "burst", tag = "LanternBurst", shape = "circle", x = 300, y = 0, radius = 40 })
  world:bindTriggerZone(tz, enemy)

  -- Frame 1: en waypoint 0 (0,0) -> cambia a waypoint 1 (100,0)
  world:step(0.05)
  eq(ai.isChasing, false)
  eq(ai.currentWaypoint, 1, "patrulla avanza al siguiente waypoint")

  -- Frame 2: avanza hacia (100,0)
  world:step(0.05)
  expect(enemy.transform.position.x > 0, "enemigo se desplaza patrullando")

  -- Acercamos al jugador dentro de aggroRadius -> entra en modo persecución
  player.transform.position = Evol.Vector2(150, 0)
  world:step(0.05)
  eq(ai.isChasing, true, "entra en persecución cuando el jugador está en rango")

  -- Metemos al enemigo en el trigger LanternBurst -> dispara StartCoroutine(StunRoutine(0.1f))
  enemy.transform.position = Evol.Vector2(300, 0)
  world:step(0.02)
  eq(ai.isStunned, true, "OnTriggerEnter2D activa la corrutina de aturdimiento")
  local posWhileStunned = enemy.transform.position.x
  world:step(0.04)
  eq(enemy.transform.position.x, posWhileStunned, "no se mueve mientras está aturdido")

  -- Al pasar > 0.1s de WaitForSeconds se recupera del aturdimiento
  world:step(0.05)
  world:step(0.05)
  eq(ai.isStunned, false, "recupera el control al finalizar WaitForSeconds")
  Evol.Time.reset()
end)

test("EVOL Facade: evol expone backend, UnityAPI y puente de callbacks", function()
  local evolMod = require("src.engine.evol")
  eq(evolMod, _G.evol, "evol está registrado globalmente")
  eq(evolMod.name, "EVOL Engine")
  eq(evolMod.graphics, love.graphics, "evol.graphics apunta al backend nativo")
  eq(evolMod.physics, love.physics, "evol.physics apunta al backend nativo")
  eq(evolMod.audio, love.audio, "evol.audio apunta al backend nativo")
  eq(evolMod.Vector2.up.y, -1, "evol expone Vector2 directamente")
  near(evolMod.Mathf.Lerp(0, 10, 0.5), 5, 1e-4, "evol expone Mathf directamente")
  expect(type(evolMod.MonoBehaviour.define) == "function", "evol expone MonoBehaviour")
end)

test("UnityAPI.HotReload: actualiza métodos y campos nuevos conservando estado", function()
  local Evol = require("src.engine.unity_api")
  Evol.Time.reset()
  local world = Evol.World.new()
  local hr = Evol.HotReload.new(world)

  local BotV1 = Evol.MonoBehaviour.define("HotBot", { stepSize = 10, score = 0 })
  function BotV1:Update()
    self.score = self.score + self.stepSize
  end

  local go = Evol.GameObject.new("Bot", { world = world })
  local comp = go:AddComponent(BotV1)
  world:step(0.016)
  eq(comp.score, 10)

  -- Simulamos recarga en caliente con nueva versión de la clase
  local reloadedCalled = false
  local BotV2 = Evol.MonoBehaviour.define("HotBot", { stepSize = 10, score = 0, bonus = 5 })
  function BotV2:Update()
    self.score = self.score + self.stepSize + self.bonus
  end
  function BotV2:OnHotReload()
    reloadedCalled = true
  end

  local ok, count = hr:reload("virtual.HotBot", BotV2)
  expect(ok and count == 1, "HotReload actualiza 1 instancia viva")
  expect(reloadedCalled, "OnHotReload invocado en la instancia")
  eq(comp.score, 10, "conserva estado previo tras la recarga")
  eq(comp.bonus, 5, "inyecta nuevos campos por defecto")

  world:step(0.016)
  eq(comp.score, 25, "usa el nuevo método Update() tras HotReload")
  package.loaded["virtual.HotBot"] = nil
  Evol.Time.reset()
end)

test("UnityAPI.TagsAndLayerMask: CompareTag, multi-tag, IgnoreRaycast, ignore y RaycastAll", function()
  local Evol = require("src.engine.unity_api")
  local LM = Evol.LayerMask
  local world = Evol.World.new()

  local player = Evol.GameObject.new("Hero", { world = world, tag = "Player", layer = "Player", x = 0, y = 0 })
  player.colliderRadius = 14

  local ghostProp = Evol.GameObject.new("Bush", { world = world, tag = "Prop", layer = "IgnoreRaycast", x = 60, y = 0 })
  ghostProp.colliderRadius = 18

  local flagProp = Evol.GameObject.new("Mist", { world = world, tag = "Prop", layer = "Default", ignoreRaycast = true, x = 90, y = 0 })
  flagProp.colliderRadius = 18

  local enemy1 = Evol.GameObject.new("Slime", { world = world, tag = "Enemy", tags = { "Flammable" }, layer = "Enemy", x = 140, y = 0 })
  enemy1.colliderRadius = 16

  local chest = Evol.GameObject.new("Chest", { world = world, tag = "Interactable", layer = "Interactable", x = 220, y = 0 })
  chest.colliderRadius = 16

  -- CompareTag y multi-tag
  expect(enemy1:CompareTag("Enemy") and enemy1:HasTag("Flammable"), "soporta tag principal y multi-tag")
  eq(Evol.GameObject.FindWithTag("Flammable", world), enemy1, "FindWithTag encuentra multi-tags")

  -- Raycast desde el jugador hacia la derecha: ignora al propio jugador (ignore), la capa IgnoreRaycast y ignoreRaycast=true
  local hit = Evol.Physics2D.Raycast(Evol.Vector2(0, 0), Evol.Vector2.right, 300, { world = world, ignore = player })
  eq(hit and hit.gameObject, enemy1, "Raycast ignora jugador, capa IgnoreRaycast y flag ignoreRaycast")

  -- RaycastAll devuelve todos los impactos válidos ordenados por distancia (enemy1 -> chest)
  local allHits = Evol.Physics2D.RaycastAll(Evol.Vector2(0, 0), Evol.Vector2.right, 300, { world = world, ignore = player })
  eq(#allHits, 2, "RaycastAll omite IgnoreRaycast y devuelve los 2 objetivos válidos")
  eq(allHits[1].gameObject, enemy1)
  eq(allHits[2].gameObject, chest)

  -- Filtrado directo por LayerMask (solo Interactable)
  local maskInteract = LM.GetMask("Interactable")
  local hitChest = Evol.Physics2D.Raycast(Evol.Vector2(0, 0), Evol.Vector2.right, 300, { world = world, layerMask = maskInteract })
  eq(hitChest and hitChest.gameObject, chest, "LayerMask filtra solo objetos Interactable")

  -- Opt-in explícito para incluir objetos IgnoreRaycast cuando se necesite
  local hitAll = Evol.Physics2D.Raycast(Evol.Vector2(0, 0), Evol.Vector2.right, 300, { world = world, ignore = player, includeIgnoreRaycast = true })
  eq(hitAll and hitAll.gameObject, ghostProp, "includeIgnoreRaycast=true permite detectar capa IgnoreRaycast")

  -- OverlapCircle filtrado por tag
  local found = Evol.Physics2D.OverlapCircle(Evol.Vector2(145, 0), 30, { world = world, tag = "Flammable" })
  eq(found, enemy1, "OverlapCircle filtra por tag")
end)

test("P0.1 SceneManager: transiciones fade, pila push/pop y serialización .evol.json", function()
  local SceneManager = require("src.engine.scene_manager")
  local Evol = require("src.engine.unity_api")
  local log = {}
  local sm = SceneManager.new()
  sm:register("menu", function()
    return {
      onEnter = function() log[#log + 1] = "enter:menu" end,
      onPause = function() log[#log + 1] = "pause:menu" end,
      onResume = function() log[#log + 1] = "resume:menu" end,
      onExit = function() log[#log + 1] = "exit:menu" end,
    }
  end)
  sm:register("game", function(p)
    return { level = p and p.level or 1, onEnter = function() log[#log + 1] = "enter:game" end }
  end)
  sm:register("pause", function()
    return { onEnter = function() log[#log + 1] = "enter:pause" end, onExit = function() log[#log + 1] = "exit:pause" end }
  end)

  sm:loadScene("menu")
  sm:pushScene("pause")
  eq(sm:depth(), 2)
  sm:popScene()
  eq(sm:depth(), 1)
  eq(table.concat(log, ","), "enter:menu,pause:menu,enter:pause,exit:pause,resume:menu")

  sm:transitionTo("game", { duration = 0.2, params = { level = 3 } })
  expect(sm:isTransitioning(), "transición fade iniciada")
  sm:update(0.12)
  eq(sm:current().level, 3, "escena destino cargada en mitad del fade")
  sm:update(0.12)
  expect(not sm:isTransitioning(), "transición completada")

  -- Serialización y deserialización completa de World + MonoBehaviour + Vector2
  local world = Evol.World.new()
  local Bot = Evol.MonoBehaviour.define("Bot", { speed = 90, home = Evol.Vector2(10, 20) })
  local go = Evol.GameObject.new("Guardian", { world = world, tag = "Enemy", tags = { "Boss" }, layer = "Enemy", x = 150, y = 260 })
  go.colliderRadius = 22
  go:AddComponent(Bot, { speed = 175 })
  local jsonStr = SceneManager.serializeWorld(world, { level = "temple" })
  local restored, meta = SceneManager.deserializeWorld(jsonStr, { Bot = Bot })
  eq(meta.level, "temple")
  local rGo = Evol.GameObject.FindWithTag("Boss", restored)
  expect(rGo ~= nil and rGo.name == "Guardian", "GameObject y multi-tag restaurados desde JSON")
  near(rGo.transform.position.x, 150, 1e-3)
  eq(rGo:GetComponent("Bot").speed, 175, "propiedades de MonoBehaviour restauradas")
  near(rGo:GetComponent("Bot").home.y, 20, 1e-3, "Vector2 anidado restaurado")
end)

test("P0.2 SaveSystem: slots, checksum anti-corrupción y migraciones de esquema", function()
  local SaveSystem = require("src.engine.save_system")
  local ss = SaveSystem.new({ memory = true, schemaVersion = 1 })
  local ok = ss:save("slot_1", { hp = 85, level = "forest", keys = 2 }, { title = "Bosque" })
  expect(ok == true, "guardado en memoria correcto")
  expect(ss:exists("slot_1"), "ranura existe")
  local data, err, meta = ss:load("slot_1")
  eq(err, nil)
  eq(data.hp, 85); eq(data.keys, 2); eq(meta.title, "Bosque")

  -- Detectar corrupción / manipulación de payload
  ss.memoryStore["slot_1"] = ss.memoryStore["slot_1"]:gsub('"hp":85', '"hp":999')
  local bad, badErr = ss:load("slot_1")
  eq(bad, nil)
  expect(badErr and badErr:find("checksum", 1, true) ~= nil, "checksum detecta datos alterados")

  -- Migración automática de versión 1 -> 2
  ss:save("slot_2", { hp = 50 })
  ss.schemaVersion = 2
  ss:registerMigration(1, function(p) p.maxHp = 100; return p end)
  local migrated, mErr = ss:load("slot_2")
  eq(mErr, nil)
  eq(migrated.hp, 50); eq(migrated.maxHp, 100, "migración v1 -> v2 aplicada")
  eq(#ss:listSlots(), 2)
  ss:deleteSlot("slot_1")
  eq(#ss:listSlots(), 1)
end)

test("P0.3 NavGrid A*: rodea muros, cruza puentes y suaviza trayectorias", function()
  local NavGrid = require("src.engine.pathfinding")
  local nav = NavGrid.new(640, 320, 32)
  -- Muro vertical en el centro (x=320) con un único paso abierto arriba (y=32)
  nav:setWorldBlockedRect(300, 80, 340, 319, true)
  local path = nav:findPath(64, 240, 560, 240, { smooth = true })
  expect(path and #path >= 2, "A* encuentra ruta rodeando el muro")
  eq(path[#path].x, 560); eq(path[#path].y, 240)
  -- Verificar que ningún waypoint cae dentro del muro
  for _, pt in ipairs(path) do
    local cx, cy = nav:worldToCell(pt.x, pt.y)
    expect(not nav:isBlocked(cx, cy), "waypoint fuera de zona bloqueada")
  end
  -- Objetivo bloqueado devuelve nil
  eq(nav:findPath(64, 240, 320, 200), nil, "objetivo dentro de muro devuelve nil")
end)

test("P0.4 Audio: buses Master/Music/SFX, mute, crossfade y espacialización 2D", function()
  local Audio = require("src.engine.audio")
  local a = Audio.new({ audio = true, masterVolume = 0.8, sfxVolume = 0.5, musicVolume = 0.5 })
  near(a:effectiveVolume("sfx", 1), 0.4, 1e-4, "effectiveVolume combina master * bus")
  a:setBusMuted("sfx", true)
  eq(a:effectiveVolume("sfx", 1), 0, "mute en bus silencia a 0")
  a:setBusMuted("sfx", false)

  -- Espacialización 2D: cerca atenúa poco, fuera de maxDist devuelve 0
  local _, attNear, panRight = a:playSpatial2D("jump", 100, 0, 0, 0, 500, 1)
  local _, attFar = a:playSpatial2D("jump", 600, 0, 0, 0, 500, 1)
  expect(attNear > 0.6 and panRight > 0, "sonido a la derecha atenúa suavemente y panea positivo")
  eq(attFar, 0, "sonido fuera de maxDist tiene atenuación 0")

  -- Crossfade con fuentes simuladas
  local vols = { a = 1, b = 0, stoppedA = false }
  local srcA = { setVolume = function(_, v) vols.a = v end, stop = function() vols.stoppedA = true end }
  local srcB = { setVolume = function(_, v) vols.b = v end, play = function() end, setLooping = function() end }
  a.activeMusic = srcA
  a:playMusicCrossfade(srcB, 1.0)
  a:update(0.5)
  expect(vols.a > 0 and vols.b > 0, "a mitad del crossfade suenan ambas pistas")
  a:update(0.6)
  expect(vols.stoppedA and a.crossfade == nil, "al terminar crossfade detiene pista anterior")
end)

test("P0.5 InputMap: acciones, gamepad con deadzone, remapeo y serialización", function()
  local InputMap = require("src.engine.input_map")
  local imap = InputMap.new()
  imap:setMockState({ keys = { f = true }, gamepadAxes = { leftx = 0.8 } })
  imap:update()
  expect(imap:isActionDown("Interact") and imap:isActionPressed("Interact"), "Interact pulsado en frame 1")
  expect(imap:getAxis("MoveLeft", "MoveRight") > 0.5, "eje analógico de mando supera deadzone")

  -- Frame 2 manteniendo la tecla -> ya no es Pressed
  imap:update()
  expect(imap:isActionDown("Interact") and not imap:isActionPressed("Interact"), "Pressed solo true en el primer frame")

  -- Soltar tecla -> Released
  imap:setMockState({ keys = {}, gamepadAxes = { leftx = 0.1 } })
  imap:update()
  expect(imap:isActionReleased("Interact"), "Released true al soltar")
  eq(imap:getAxis("MoveLeft", "MoveRight"), 0, "valor bajo deadzone devuelve 0")

  -- Remapeo + serialización ida y vuelta
  imap:rebind("Interact", { { type = "key", code = "e" } })
  local saved = imap:serialize()
  local imap2 = InputMap.new()
  imap2:deserialize(saved)
  imap2:setMockState({ keys = { e = true } })
  imap2:update()
  expect(imap2:isActionDown("Interact"), "remapeo restaurado desde serialize/deserialize")
end)

test("P1.1 Profiler: scopes por pase, historial p95 y renderizado overlay", function()
  local Profiler = require("src.engine.profiler")
  local p = Profiler.new({ visible = true, historySize = 30 })
  for _ = 1, 5 do
    p:beginFrame()
    p:beginScope("G-Buffer")
    local s = 0
    for i = 1, 200 do s = s + i end
    p:endScope("G-Buffer")
    p:endFrame()
  end
  local sum = p:getSummary()
  expect(sum.avgMs >= 0 and sum.p95Ms >= 0 and sum.luaMemKB > 0, "métricas del profiler calculadas")
  expect(sum.scopes["G-Buffer"] ~= nil, "scope G-Buffer registrado")
  local canvas = love.graphics.newCanvas(360, 220)
  love.graphics.setCanvas(canvas)
  p:drawOverlay(10, 10)
  love.graphics.setCanvas()
  canvas:release()
end)

test("P1.2 I18n y Dialogue: localización con fallback, elecciones condicionales y eventos", function()
  local I18n = require("src.engine.i18n")
  local Dialogue = require("src.engine.dialogue")
  local TriggerZone = require("src.engine.trigger_zone")

  local loc = I18n.new({ locale = "es", fallbackLocale = "es" })
  loc:loadLocale("es", { greeting = "Hola, {hero}.", opt_key = "Usar llave", opt_bye = "Salir" })
  loc:loadLocale("en", { greeting = "Hello, {hero}." })
  eq(loc:t("greeting", { hero = "Lumen" }), "Hola, Lumen.")
  loc:setLocale("en")
  eq(loc:t("greeting", { hero = "Lumen" }), "Hello, Lumen.")
  eq(loc:t("opt_bye"), "Salir", "fallback al idioma base cuando falta clave")

  local bus = TriggerZone.new()
  local opened = false
  bus:on("abrir_cofre", function() opened = true end)

  local dlg = Dialogue.new({ i18n = loc, eventBus = bus })
  local graph = {
    start = {
      speaker = "Custodio",
      text = "greeting",
      choices = {
        { label = "opt_key", condition = function(c) return c.hasKey end, emit = "abrir_cofre", next = "done" },
        { label = "opt_bye", next = nil },
      },
    },
    done = { speaker = "Custodio", text = "Cofre abierto." },
  }

  -- Sin llave solo aparece 1 opción ("Salir")
  local cur1 = dlg:start(graph, "start", { hero = "Lumen", hasKey = false })
  eq(#cur1.choices, 1, "opción condicional oculta sin llave")
  -- Con llave aparecen 2 opciones y elegir la primera emite evento
  local cur2 = dlg:start(graph, "start", { hero = "Lumen", hasKey = true })
  eq(#cur2.choices, 2, "opción condicional visible con llave")
  local nxt = dlg:choose(1)
  expect(opened == true, "elección emite evento al EventBus")
  eq(nxt.id, "done")
  dlg:advance()
  expect(not dlg:isActive(), "diálogo termina al avanzar nodo final")
end)

test("P1.3 ResourceManager: caché, hits/misses y liberación por conteo de referencias", function()
  local RM = require("src.engine.resource_manager")
  local rm = RM.new()
  local loads, released = 0, 0
  local loader = function()
    loads = loads + 1
    return { id = loads, release = function() released = released + 1 end }
  end
  local r1 = rm:acquire("tex:hero", loader, "image")
  local r2 = rm:acquire("tex:hero", loader, "image")
  eq(r1, r2, "devuelve misma instancia cacheada")
  eq(loads, 1); eq(rm:stats().hits, 1); eq(rm:stats().misses, 1)

  rm:release("tex:hero")
  eq(rm:clearUnused(), 0, "no libera mientras queden referencias activas")
  rm:release("tex:hero")
  eq(rm:clearUnused(), 1, "libera recurso cuando refs llega a 0")
  eq(released, 1, "invoca método release() del recurso")
end)

test("P2.1 SceneEditor: selección, movimiento, Undo/Redo, exportación JSON y dibujo", function()
  local SceneEditor = require("src.engine.scene_editor_ui")
  local Evol = require("src.engine.unity_api")
  local world = Evol.World.new()
  local go = Evol.GameObject.new("Altar", { world = world, tag = "Interactable", x = 100, y = 200 })

  local ed = SceneEditor.new(world, { active = true })
  ed:select(go)
  expect(ed:moveSelected(240, 310), "mueve objeto seleccionado")
  near(go.transform.position.x, 240, 1e-3)
  expect(ed:undo(), "Undo restaura posición anterior")
  near(go.transform.position.x, 100, 1e-3)
  expect(ed:redo(), "Redo reaplica movimiento")
  near(go.transform.position.x, 240, 1e-3)

  local jsonOut = ed:exportJSON()
  expect(jsonOut and jsonOut:find('"name":"Altar"', 1, true) ~= nil, "exportJSON serializa la escena")

  local cam = Camera.new({ x = 240, y = 310, width = 640, height = 360, zoom = 1 })
  local canvas = love.graphics.newCanvas(640, 360)
  love.graphics.setCanvas(canvas)
  ed:draw(cam)
  love.graphics.setCanvas()
  canvas:release()
end)

test("P2.2 Skeleton2D: cinemática directa (FK), 2-Bone IK y clips con crossfade", function()
  local Skeleton2D = require("src.engine.skeleton2d")
  local skel = Skeleton2D.new({
    { name = "root",  x = 0,  y = 0, length = 10, angle = 0 },
    { name = "upper", parent = "root",  x = 0,  y = 0, length = 50, angle = 0 },
    { name = "lower", parent = "upper", x = 50, y = 0, length = 50, angle = 0 },
  }, { x = 100, y = 100 })

  -- FK: punta de lower debe estar en (200, 100)
  near(skel:getBone("lower").tipX, 200, 1e-2, "FK coloca punta de brazo extendido en x=200")
  near(skel:getBone("lower").tipY, 100, 1e-2)

  -- 2-Bone IK: resolver objetivo alcanzable (160, 140)
  expect(skel:solveTwoBoneIK("upper", "lower", 160, 140, false), "2-Bone IK resuelto")
  local tip = skel:getBone("lower")
  near(tip.tipX, 160, 1.0, "IK alcanza coordenada X objetivo")
  near(tip.tipY, 140, 1.0, "IK alcanza coordenada Y objetivo")

  -- Clips por keyframes + crossfade
  skel:addClip("wave", {
    duration = 1.0,
    tracks = { upper = { { t = 0, angle = 0 }, { t = 1.0, angle = math.pi * 0.5 } } },
  })
  skel:play("wave")
  skel:update(0.5)
  near(skel:getBone("upper").angle, math.pi * 0.25, 0.05, "keyframe interpola ángulo a la mitad")
end)

test("P2.3 NetSync: Host/Client loopback, delta snapshots, interpolación y RPC", function()
  local NetSync = require("src.engine.net_sync")
  local host = NetSync.new({ role = "host", transport = "memory", tickRate = 20 })
  local client = NetSync.new({ role = "client", transport = "memory", interpSpeed = 20 })
  expect(host:startHost() and client:connectClient(host), "conexión loopback Host-Client")

  local hHero = host:registerEntity("hero_1", { x = 10, y = 20, hp = 100 })
  local rpcLog = nil
  client:registerRPC("cast_spell", function(p) rpcLog = p.spell end)

  -- Frame 1: Host envía snapshot inicial, Client lo recibe
  host:update(0.06)
  client:update(0.05)
  local cHero = client:getEntity("hero_1")
  expect(cHero ~= nil and cHero.x == 10, "entidad replicada en cliente")

  -- Sin cambios -> delta compression no reenvía paquete redundante
  local sentBefore = host.packetsSent
  host:update(0.06)
  eq(host.packetsSent, sentBefore, "delta compression omite snapshot sin cambios")

  -- Mover en host -> cliente recibe targetX=110 e interpola suavemente hacia él
  hHero.x = 110
  host:update(0.06)
  client:update(0.025)
  expect(cHero.x > 10 and cHero.x <= 110, "cliente interpola posición remota suavemente")

  -- RPC confiable Host -> Client
  host:sendRPC("cast_spell", { spell = "nova" })
  client:update(0.016)
  eq(rpcLog, "nova", "RPC entregado correctamente al cliente")
end)

test("Animator Controller: SetFloat/SetTrigger, condiciones declarativas, exitTime y BlendTree 2D", function()
  local Animator = require("src.engine.animator")
  local dummy = { duration = 0.2 }
  local anim = Animator.new({
    initial = "idle",
    clips = {
      idle       = { loop = true,  { duration = 0.2, id = "idle1" } },
      walk_up    = { loop = true,  { duration = 0.2, id = "up1" }, { duration = 0.2, id = "up2" } },
      walk_down  = { loop = true,  { duration = 0.2, id = "dn1" }, { duration = 0.2, id = "dn2" } },
      walk_left  = { loop = true,  { duration = 0.2, id = "lt1" }, { duration = 0.2, id = "lt2" } },
      walk_right = { loop = true,  { duration = 0.2, id = "rt1" }, { duration = 0.2, id = "rt2" } },
      attack     = { loop = false, { duration = 0.15, id = "atk1" }, { duration = 0.15, id = "atk2" } },
    },
    blendTrees = {
      locomotion = {
        paramX = "moveX", paramY = "moveY",
        children = {
          { clip = "walk_up",    x = 0,  y = -1 },
          { clip = "walk_down",  x = 0,  y = 1 },
          { clip = "walk_left",  x = -1, y = 0 },
          { clip = "walk_right", x = 1,  y = 0 },
        },
      },
    },
    transitions = {
      { from = "idle", to = "locomotion", conditions = { { param = "speed", op = ">", value = 0.1 } } },
      { from = "locomotion", to = "idle", conditions = { { param = "speed", op = "<=", value = 0.1 } } },
      { from = "*", to = "attack", conditions = { { param = "attack", op = "trigger" } } },
      { from = "attack", to = "idle", onFinish = true, when = function() return true end },
    },
  })

  -- Parámetro float activa transición declarativa a BlendTree 2D
  anim:SetFloat("speed", 1.0)
  anim:SetFloat("moveX", 1.0)
  anim:SetFloat("moveY", 0.0)
  anim:update(0.05)
  eq(anim.state, "locomotion", "transición declarativa a locomotion")
  eq(anim.activeClip, "walk_right", "BlendTree 2D selecciona walk_right para (1, 0)")

  -- Cambiar dirección sin perder estado locomotion
  anim:SetFloat("moveX", 0.0)
  anim:SetFloat("moveY", -1.0)
  anim:update(0.05)
  eq(anim.activeClip, "walk_up", "BlendTree 2D cambia a walk_up para (0, -1)")

  -- Trigger desde Any State ("*") se dispara y se auto-consume
  anim:SetTrigger("attack")
  anim:update(0.05)
  eq(anim.state, "attack", "SetTrigger dispara ataque desde Any State")
  eq(anim.triggers.attack, nil, "trigger consumido automáticamente")

  -- Al completar el clip de ataque vuelve a idle (onFinish)
  anim:update(0.30)
  eq(anim.state, "idle", "onFinish devuelve a idle al terminar attack")
end)

test("ShaderGraph: 30 nodos 2D, Blackboard uniforms, presets, JSON y Editor visual", function()
  local SG = require("src.engine.shader_graph")
  local SGE = require("src.engine.shader_graph_editor")

  -- Contar nodos disponibles (>= 30)
  local nTipos = 0
  for _ in pairs(SG.tipos) do nTipos = nTipos + 1 end
  expect(nTipos >= 30, "biblioteca tiene al menos 30 tipos de nodos (" .. nTipos .. ")")

  -- Preset Portal (polar_uv + voronoi + brillo_hdr) compila a Shader OpenGL real
  local shPortal, errP = SG.compilarShader(SG.ejemploPortal())
  expect(shPortal ~= nil and errP == nil, "preset Portal compila en OpenGL: " .. tostring(errP))
  shPortal:release()

  -- Preset Dissolve con Blackboard uniform `u_disolver`
  local shDis, errD, glslD = SG.compilarShader(SG.ejemploDisolver())
  expect(shDis ~= nil and errD == nil, "preset Disolver compila en OpenGL: " .. tostring(errD))
  expect(glslD:find("extern float u_disolver;", 1, true) ~= nil, "Blackboard declara uniform extern float u_disolver")
  shDis:send("u_disolver", 0.35)
  shDis:release()

  -- Serialización y deserialización JSON de grafos
  local jsonStr = SG.serializar(SG.ejemploPortal())
  local restored = SG.deserializar(jsonStr)
  local shRestored, errR = SG.compilarShader(restored)
  expect(shRestored ~= nil and errR == nil, "grafo deserializado desde JSON compila sin errores")
  shRestored:release()

  -- Editor visual con cables Bézier y vista previa en vivo
  local ed = SGE.new({ active = true, nodes = SG.ejemploPortal() })
  expect(ed.shader ~= nil and ed.errorMsg == nil, "Editor compila shader en vivo")
  ed:update(0.1)
  local canvas = love.graphics.newCanvas(960, 540)
  love.graphics.setCanvas(canvas)
  ed:draw()
  love.graphics.setCanvas()
  if ed.shader then ed.shader:release() end
  if ed.previewTex then ed.previewTex:release() end
  canvas:release()
end)

test("VFX avanzado: Shape, Color/Size Gradients, Noise, Collision/Bounce y Sub-Emitters", function()
  local VFX = require("src.engine.vfx")
  local fx = VFX.new({
    sparks = {
      layer = "emission",
      particles = {
        count = 4, life = { 0.3, 0.3 }, size = { 6, 8 },
        shape = { kind = "ring", radius = 12, radialSpeed = { 30, 50 } },
        colorOverLifetime = {
          { 0.0, { 1, 1, 1, 1 } },
          { 0.5, { 1, 0.6, 0.1, 0.9 } },
          { 1.0, { 0.2, 0.1, 0.1, 0 } },
        },
        sizeOverLifetime = { { 0, 0.4 }, { 0.3, 1.2 }, { 1.0, 0.0 } },
      },
    },
    rocket = {
      layer = "foreground",
      particles = {
        count = 1, life = { 0.5, 0.5 }, vx = { 0, 0 }, vy = { 200, 200 },
        gravity = 300, size = { 10, 10 },
        shape = { kind = "cone", angle = math.pi * 0.5, arc = 0.01, speed = { 200, 200 } },
        noise = { strength = 25, frequency = 2.0 },
        angularVelocity = { 2, 2 },
        collision = { floorY = 120, bounce = 0.6, dampen = 0.1 },
        subEmitters = { onCollision = "sparks", onDeath = "sparks" },
      },
    },
  }, { seed = 7, maxParticles = 64 })

  fx:play("rocket", 100, 100)
  eq(fx:count("foreground"), 1)
  -- Tras 0.15s debe chocar contra floorY=120, rebotar (vy < 0) y disparar sub-emisor "sparks" en emission
  fx:update(0.15)
  local p = fx.particles[1]
  expect(p and p.bounces >= 1 and p.vy < 0, "partícula rebota contra floorY con bounce")
  expect(fx:count("emission") >= 4, "onCollision dispara sub-emisor sparks")

  -- Dibuja con gradientes y curvas multipunto sin errores
  local canvas = love.graphics.newCanvas(256, 256)
  love.graphics.setCanvas(canvas)
  fx:draw("foreground")
  fx:draw("emission")
  love.graphics.setCanvas()
  canvas:release()
  fx:release()
end)

test("EVOL Studio UI: barra superior, Outliner, Inspector, Play/Pausa, SaveSystem y dibujo", function()
  local StudioUI = require("src.engine.studio_ui")
  local Audio = require("src.engine.audio")
  local mockApp = {
    quality = "alta", fpsSmooth = 60, msSmooth = 16.6, view = 0,
    audio = Audio.new({ audio = false }),
    world = {
      levelId = "temple", feetX = 500, feetY = 600, hp = 95, lanternEnergy = 80, xp = 40, level = 2,
      frame = { exposure = 1.25 },
      lights = { { name = "Linterna", x = 500, y = 600, radius = 300, intensity = 1.1 } },
      loadLevel = function(w, id) w.levelId = id end,
    },
    setToast = function() end,
  }
  local st = StudioUI.new(mockApp, { open = true })
  st.saveSystem.memoryMode = true
  expect(st.open == true and st.playState == "edit" and st:shouldUpdateWorld() == false, "Studio arranca en Modo Edición detenido")
  st:play()
  expect(st:shouldUpdateWorld() == true, "Play reanuda el mundo")
  st:pause()
  expect(st:shouldUpdateWorld() == false, "en pausa detiene el mundo")
  st:stepFrame()
  expect(st:shouldUpdateWorld() == true and st:shouldUpdateWorld() == false, "Paso avanza exactamente 1 frame")

  expect(st:quickSave() == true, "guardado rápido SaveSystem")
  mockApp.world.hp = 10
  expect(st:quickLoad() == true and mockApp.world.hp == 95, "carga rápida restaura HP")

  local canvas = love.graphics.newCanvas(1280, 720)
  love.graphics.setCanvas(canvas)
  st:draw({ drawCalls = 42 })
  love.graphics.setCanvas()
  expect(#st.buttons >= 12, "renderiza botones interactivos de barra, Outliner e Inspector")
  canvas:release()
end)

test("SpriteAtlas & SpriteEditor: silueta, mergeGap, cuadrícula, pivotes, colliders y formato Sprites Estudio v1", function()
  local SpriteAtlas = require("src.engine.sprite_atlas")
  local SpriteEditor = require("src.engine.sprite_editor")

  -- 1. Fusión transitiva de cajas cercanas (portado de Sprites Estudio)
  local merged = SpriteAtlas.mergeNearbyRects({
    { x = 0, y = 0, w = 10, h = 10 },
    { x = 13, y = 0, w = 10, h = 10 },
    { x = 26, y = 0, w = 10, h = 10 },
    { x = 80, y = 0, w = 12, h = 12 },
  }, 4)
  eq(#merged, 2, "mergeNearbyRects une transitivamente 3 cajas cercanas y deja aparte la lejana")
  eq(merged[1].w, 36)

  -- 2. Imagen sintética con 2 sprites separados para sliceBySilhouette + fitRectToContent
  local synthetic = {
    width = 64, height = 32,
    getAlpha = function(x, y)
      if x >= 4 and x <= 19 and y >= 4 and y <= 23 then return 1 end
      if x >= 36 and x <= 55 and y >= 6 and y <= 25 then return 1 end
      return 0
    end,
  }
  local sil = SpriteAtlas.sliceBySilhouette(synthetic, { mergeGap = 2, minSize = 4, sampleStep = 1, prefix = "hero" })
  eq(#sil, 2, "sliceBySilhouette detecta exactamente 2 siluetas")
  eq(sil[1].x, 4); eq(sil[1].w, 16); eq(sil[1].h, 20)
  eq(sil[2].x, 36); eq(sil[2].w, 20); eq(sil[2].h, 20)

  local grid = SpriteAtlas.sliceByGrid(synthetic, { cols = 2, rows = 1, skipEmpty = true, trimToContent = true, prefix = "tile" })
  eq(#grid, 2, "sliceByGrid con trimToContent detecta 2 celdas con contenido")

  -- 3. Manifiesto sprites-estudio-atlas v1 + Collider 2D en mundo
  local atlas = SpriteAtlas.fromManifest({
    format = "sprites-estudio-atlas",
    version = 1,
    image = "sheet.png",
    width = 64, height = 32,
    sprites = sil,
  })
  local manifest = atlas:toManifest()
  eq(manifest.format, "sprites-estudio-atlas")
  eq(manifest.version, 1)
  eq(#manifest.sprites, 2)
  local worldCol = atlas:getColliderWorld("hero_001", 100, 200, 2, 2)
  expect(worldCol ~= nil and worldCol.w > 0 and worldCol.h > 0, "getColliderWorld calcula AABB escalado respecto al pivote")

  -- 4. SpriteEditor carga spritesheet real y dibuja sin errores
  local se = SpriteEditor.new({ imagePath = "assets/ruins/dungeon_props/sheet.png" })
  expect(#se.sprites >= 1, "SpriteEditor detecta sprites en sheet.png real")
  local canvas = love.graphics.newCanvas(800, 480)
  love.graphics.setCanvas(canvas)
  se:draw(800, 480)
  love.graphics.setCanvas()
  expect(#se.buttons >= 8, "SpriteEditor renderiza barra de herramientas interactiva")
  canvas:release()
end)

test("EVOL Studio Verificación Completa: todos los paneles, pestañas, Sprite Editor, Animator Clips y colocación en Scene", function()
  local StudioUI = require("src.engine.studio_ui")
  local Audio = require("src.engine.audio")
  local audio = Audio.new({ audio = false })
  local lastKey = nil
  local mockApp = {
    quality = "alta", view = 0, fpsSmooth = 60, msSmooth = 16.6,
    renderer = { radiance = {} }, audio = audio,
    keypressed = function(_, k) lastKey = k end,
    setToast = function() end,
    world = {
      levelId = "temple", feetX = 500, feetY = 600, hp = 100, maxHp = 100, lanternEnergy = 100,
      moving = false, facing = "down",
      frame = { exposure = 1.2 },
      lights = { { name = "Farol", x = 500, y = 600, radius = 250, intensity = 1.1 } },
      enemies = { { kind = "slime", x = 620, y = 610 } },
      camera = {
        x = 500, y = 600, zoom = 1, minZoom = 0.25, maxZoom = 3.5,
        toWorld = function(self, sx, sy) return sx + self.x - 400, sy + self.y - 400 end,
        toScreen = function(self, wx, wy) return wx - self.x + 400, wy - self.y + 400 end,
        getVisibleBounds = function(self) return { x = self.x - 640, y = self.y - 360, w = 1280, h = 720 } end,
        moveTo = function(self, nx, ny) self.x, self.y = nx, ny end,
        setZoom = function(self, z) self.zoom = z end,
      },
      scene = (function()
        local Scene = require("src.engine.scene")
        local sc = Scene.new({ width = 2000, height = 2000 })
        sc:add({ x = 660, y = 520, layer = 1, solid = true, collisionRadius = 24, material = { width = 48, height = 48 } })
        return sc
      end)(),
      loadLevel = function(self, id) self.levelId = id end,
    },
  }

  local st = StudioUI.new(mockApp, { open = true })
  local canvas = love.graphics.newCanvas(1280, 720)
  local function redraw()
    love.graphics.setCanvas(canvas)
    st:draw({ drawCalls = 48 })
    love.graphics.setCanvas()
  end
  local function clickBtn(id)
    redraw()
    for _, b in ipairs(st.buttons) do
      if b.id == id then
        expect(st:mousepressed(b.x + b.w * 0.5, b.y + b.h * 0.5, 1), "clic atendido en botón " .. id)
        return true
      end
    end
    error("No se encontró el botón UI: " .. tostring(id))
  end

  -- 1. Modo Edición por defecto + Barra superior: Play, Pause, Step, Stop (reset), Save, Load
  eq(st.playState, "edit", "EVOL Studio arranca en Modo Edición detenido por defecto")
  expect(st:shouldUpdateWorld() == false, "en Modo Edición el juego no avanza")
  clickBtn("btn_play");  expect(st.playState == "playing" and st:shouldUpdateWorld() == true, "Play inicia ejecución")
  clickBtn("btn_pause"); expect(st.playState == "paused" and st.paused == true, "Pause congela")
  clickBtn("btn_step");  expect(st:shouldUpdateWorld() == true, "Step avanza 1 frame")
  clickBtn("btn_stop");  eq(st.playState, "edit", "Stop vuelve a Modo Edición")
  clickBtn("top_menu");  clickBtn("top_save")
  clickBtn("top_menu");  clickBtn("top_load")

  -- 1B. Manipulación directa en # Scene: seleccionar luz, mover con ratón, toggles Luces/Colliders y herramientas W/E/R
  clickBtn("vp_lgt"); clickBtn("vp_lgt")
  clickBtn("vp_col"); clickBtn("vp_col")
  clickBtn("vtool_rotate"); eq(st.activeTool, "rotate")
  clickBtn("vtool_scale");  eq(st.activeTool, "scale")
  clickBtn("vtool_move");   eq(st.activeTool, "move")
  -- Arrastrar sobre luz 2D en el viewport # Scene (400, 400 -> mundo 500, 600)
  local oldLightX = mockApp.world.lights[1].x
  st:mousepressed(400, 400, 1)
  st:mousemoved(440, 410)
  st:mousereleased(440, 410, 1)
  eq(st.selectedKind, "light", "clic sobre icono de luz selecciona la Luz 2D")
  expect(mockApp.world.lights[1].x ~= oldLightX, "arrastrar en # Scene mueve la luz seleccionada")

  -- Seleccionar y mover un sprite estático de w.scene + jerarquía Padre->Hijo
  st:mousepressed(560, 320, 1)
  eq(st.selectedKind, "entity", "clic en sprite de w.scene selecciona la entidad")
  local ent = st.selectedEntity
  local child = mockApp.world.scene:add({ x = ent.x + 10, y = ent.y + 10, layer = 1, material = { width = 16, height = 16 } })
  mockApp.world.scene:setParent(child, ent)
  local oldEntX, oldChildX = ent.x, child.x
  st:mousemoved(590, 330)
  st:mousereleased(590, 330, 1)
  expect(ent.x ~= oldEntX, "arrastrar mueve el sprite estático en w.scene")
  expect(child.x == oldChildX + (ent.x - oldEntX), "mover padre propaga desplazamiento exacto al hijo")

  -- Probar "+ Add Component" (Light2D, AudioSource2D, ParticleEmitter2D, TriggerZone2D, Script)
  local lightsBefore = #mockApp.world.lights
  clickBtn("insp_add_comp")
  clickBtn("addc_Light2D")
  expect(#mockApp.world.lights == lightsBefore + 1 and ent.components.Light2D ~= nil, "AddComponent Light2D acopla luz hija al sprite")
  clickBtn("insp_add_comp"); clickBtn("addc_AudioSource2D")
  clickBtn("insp_add_comp"); clickBtn("addc_ParticleEmitter2D")
  clickBtn("insp_add_comp"); clickBtn("addc_TriggerZone2D")
  clickBtn("insp_add_comp"); clickBtn("addc_Script")
  expect(ent.components.AudioSource2D and ent.components.ParticleEmitter2D and ent.components.TriggerZone2D and ent.components.Script, "todos los componentes acoplados correctamente")
  redraw()
  clickBtn("c_l_x")
  expect(#mockApp.world.lights == lightsBefore, "quitar Light2D limpia la luz de la escena")

  -- Pan libre de cámara con Botón Derecho (RMB) + Zoom con rueda + Frame Selected (F)
  local oldCamX = mockApp.world.camera.x
  st:mousepressed(500, 300, 2)
  st:mousemoved(450, 280)
  st:mousereleased(450, 280, 2)
  expect(mockApp.world.camera.x ~= oldCamX, "RMB arrastrando hace pan libre de cámara")
  st:wheelmoved(0, 1)
  expect(mockApp.world.camera.zoom > 1, "rueda hace zoom en # Scene")
  expect(st:keypressed("f") == true, "tecla F centra cámara en selección")
  mockApp.world.camera:moveTo(500, 600); mockApp.world.camera:setZoom(1)

  -- 2. Hierarchy: Niveles, Luces, Enemigos, Jugador
  clickBtn("hlvl_forest"); eq(mockApp.world.levelId, "forest")
  clickBtn("hlvl_temple"); eq(mockApp.world.levelId, "temple")
  clickBtn("hlight_1"); eq(st.selectedKind, "light")
  clickBtn("lr_p"); clickBtn("li_p")
  clickBtn("fold_enemies"); clickBtn("henemy_1"); eq(st.selectedKind, "enemy")
  clickBtn("h_player"); eq(st.selectedKind, "player")

  -- 3. Viewport # Scene + herramientas + Game + Shader Graph
  clickBtn("vp_grid"); expect(st.showGrid == true)
  clickBtn("vp_trig"); expect(st.showTriggers == true)
  clickBtn("vp_f2"); eq(lastKey, "f2")
  clickBtn("ctab_game"); eq(st.centerTab, "game"); redraw()
  clickBtn("ctab_shader"); eq(st.centerTab, "shader"); st:update(0.016); redraw()

  -- 4. Sprite Editor: al seleccionar un asset PNG en Project Browser, abrir Sprite Editor lo carga automáticamente (sin hoja antigua)
  st.selectedAsset = "assets/biomes/forest/props/bush.png"
  clickBtn("ctab_sprite"); eq(st.centerTab, "sprite"); redraw()
  local se = st:_ensureSpriteEditor()
  expect(#se.sprites >= 1, "Sprite Editor carga y recorta el asset PNG seleccionado")
  local sp0 = se:getSelected()
  local oldCx = sp0.collider.x
  clickBtn("sp_kcir"); eq(sp0.collider.kind, "circle", "cambia collider a Círculo")
  clickBtn("sp_kbox"); eq(sp0.collider.kind, "box", "cambia collider a Box")
  clickBtn("sc_x_p4"); expect(sp0.collider.x ~= oldCx, "botón +4 ajusta CX manualmente")
  clickBtn("sp_ca")
  clickBtn("sp_ce"); eq(se.editLayer, "collider", "Editar Collider enfoca el sprite y activa capa collider")
  st:keypressed("right")
  clickBtn("sp_pc"); clickBtn("sp_pf"); clickBtn("sp_cf"); clickBtn("sp_cb")
  clickBtn("sp_gp"); clickBtn("sp_gm")
  expect(st:wheelmoved(0, 1) == true, "rueda hace zoom en Sprite Editor")
  clickBtn("sp_clip")
  eq(#st.animatorClips, 1, "Crear Clip añade clip al Animator")
  eq(st.bottomRightTab, "animator")
  st:update(0.25); redraw()
  clickBtn("sp_sav")
  expect(se.lastExportPath ~= nil, "Exportar Atlas guarda archivo .atlas.json")

  -- 5. Project Browser: carpetas, miniaturas PNG, Drag & Drop directo a # Scene + Hierarchy/Inspector de Prop
  clickBtn("pf_src/engine"); redraw()
  clickBtn("pf_assets/biomes/forest/props"); redraw()
  clickBtn("asset_1")
  expect(st.selectedAsset ~= nil, "clic en tarjeta PNG selecciona asset")
  -- Simular Drag & Drop desde tarjeta PNG al centro de # Scene (560, 260)
  st:mousemoved(560, 260); redraw()
  expect(st.assetDrag and st.assetDrag.dragging == true, "arrastrar tarjeta PNG activa modo Drag & Drop")
  expect(st:mousereleased(560, 260, 1) == true, "soltar en # Scene coloca el sprite directamente")
  eq(#st.placedProps, 1, "prop instanciado mediante Drag & Drop")
  eq(st.selectedKind, "prop")
  redraw()
  clickBtn("pr_sp")
  clickBtn("pr_rm")
  eq(#st.placedProps, 0, "Del elimina prop colocado")

  -- 6. Panel Derecho (Escenas / Build Settings + Asistente MCP) + Dock Inferior (Console, Profiler, Animator) + F10
  clickBtn("tab_scn"); eq(st.rightTab, "scenes"); redraw()
  local beforeFirst = st.sceneManager:getStartScene().name
  clickBtn("sc_dn_1"); eq(st.sceneManager.buildScenes[2].name, beforeFirst, "bajar escena #0 cambia el orden de inicio")
  clickBtn("sc_up_2"); eq(st.sceneManager.buildScenes[1].name, beforeFirst, "subir restaura el orden original")
  clickBtn("sc_add"); eq(#st.sceneManager.buildScenes, 5, "Nueva Escena añade escena a la lista")
  clickBtn("sc_en_1"); expect(st.sceneManager.buildScenes[1].enabled == false, "deshabilitar #0 salta a la siguiente escena habilitada")
  eq(st.sceneManager:getStartScene().name, "forest")
  clickBtn("sc_en_1"); eq(st.sceneManager:getStartScene().name, "temple")
  clickBtn("sc_run0"); eq(mockApp.world.levelId, "temple")
  clickBtn("tab_asst"); eq(st.rightTab, "assistant"); redraw()
  clickBtn("mcp_prof"); eq(st.bottomRightTab, "profiler"); redraw()
  clickBtn("mcp_clr");  eq(st.bottomLeftTab, "console"); redraw()
  clickBtn("tab_insp"); eq(st.rightTab, "inspector")
  clickBtn("btab_proj"); eq(st.bottomLeftTab, "project")
  clickBtn("ctab_anim"); eq(st.centerTab, "animator"); redraw()
  clickBtn("ctab_scene")
  -- 7. Ventana Modal de Perfiles de Visualización 2D y Vista Previa de Menú UI (evol.Canvas)
  clickBtn("top_menu"); clickBtn("top_prof"); expect(st.showProfilesModal == true, "Perfiles abre la ventana modal")
  clickBtn("pm_prof_isometric"); eq(st.selectedProfileId, "isometric")
  clickBtn("pm_prof_side"); eq(st.selectedProfileId, "side")
  clickBtn("pm_menu"); expect(st.showMenuPreview == true and st.menuCanvas ~= nil, "Probar Menú UI abre evol.Canvas")
  redraw()
  expect(st:keypressed("escape") == true and st.showMenuPreview == false, "Escape cierra vista previa del menú")

  -- 8. Aviso de cambios sin guardar al intentar cerrar Studio (F10) + borrado con Supr
  expect(st.dirty == true, "editar escena marca dirty = true")
  st:keypressed("f10")
  expect(st.open == true and st.unsavedModal ~= nil, "F10 con cambios sin guardar muestra aviso modal")
  redraw()
  clickBtn("uns_disc")
  expect(st.open == false and st.dirty == false, "Descartar cierra Studio y limpia dirty")
  redraw()
  expect(st:keypressed("f10") == true and st.open == true, "F10 reabre EVOL Studio")
  canvas:release()
end)

test("evol.Canvas: CanvasScaler, RectTransform, EventSystem, navegación teclado/mando y widgets interactivos", function()
  local Canvas = require("src.engine.ui_canvas")
  local clicked, toggled, slVal, ddIdx, txtVal = false, nil, nil, nil, nil
  local c = Canvas.new({ referenceResolution = { 1280, 720 }, matchWidthOrHeight = 0.5 })
  local p = c:addPanel({ anchor = "Center", w = 360, h = 360, layout = "Vertical", padding = 16, spacing = 10 })
  local btn = p:addButton({ text = "Jugar", h = 32, onClick = function() clicked = true end })
  local tog = p:addToggle({ text = "Sonido", value = false, h = 26, onChanged = function(v) toggled = v end })
  local sl  = p:addSlider({ label = "Volumen", min = 0, max = 1, value = 0.5, step = 0.1, h = 32, onChanged = function(v) slVal = v end })
  local dd  = p:addDropdown({ label = "Calidad", options = { "Baja", "Media", "Alta" }, index = 1, h = 28, onChanged = function(i) ddIdx = i end })
  local inp = p:addInputField({ placeholder = "Nombre", value = "Lu", h = 28, onChanged = function(v) txtVal = v end })
  local sv  = p:addScrollView({ h = 70 })
  for i = 1, 6 do sv:addButton({ text = "Item " .. i, h = 24 }) end

  c:layout(1920, 1080)
  near(c.scale, 1.5, 0.01, "CanvasScaler escala 1.5x de 720p a 1080p")
  expect(c:isPointerOverUI((p.rect.x + 10) * c.scale, (p.rect.y + 10) * c.scale), "isPointerOverUI detecta panel")

  -- Navegación por teclado + mando
  c:keypressed("tab"); eq(c.focusNode, btn)
  c:gamepadpressed("a"); expect(clicked == true, "Botón A activa botón enfocado")
  c:gamepadpressed("dpdown"); eq(c.focusNode, tog)
  c:keypressed("space"); eq(toggled, true, "Space activa Toggle")
  c:keypressed("down"); eq(c.focusNode, sl)
  c:keypressed("right"); near(slVal, 0.6, 0.01, "Flecha derecha ajusta Slider")
  c:keypressed("down"); eq(c.focusNode, dd)
  c:keypressed("right"); eq(ddIdx, 2, "Flecha derecha avanza Dropdown")
  c:keypressed("down"); eq(c.focusNode, inp)
  c:textinput("men"); eq(txtVal, "Lumen", "textinput escribe en InputField")
  c:keypressed("backspace"); eq(inp.value, "Lume", "backspace borra último carácter")

  -- ScrollView con rueda
  c:wheelmoved(0, -1, (sv.rect.x + 10) * c.scale, (sv.rect.y + 10) * c.scale)
  expect(sv.scrollY > 0, "ScrollView desplaza con rueda")

  -- Dibujo completo sin errores
  local rt = love.graphics.newCanvas(1280, 720)
  love.graphics.setCanvas(rt)
  c:layout(1280, 720)
  c:draw()
  love.graphics.setCanvas()
  rt:release()
end)

test("ProjectTemplates & 7 Perfiles de Vista: generación de proyectos, carga SceneManager, PlayerController y vista en vivo", function()
  local ProjectTemplates = require("src.engine.project_templates")
  local ViewProfiles = require("src.engine.view_profiles")
  local SceneManager = require("src.engine.scene_manager")
  local StudioUI = require("src.engine.studio_ui")

  local ok, created = ProjectTemplates.generateAll("projects")
  expect(ok == true and #created == 7, "genera los 7 proyectos plantilla en projects/")

  local sm = SceneManager.new()
  local st = StudioUI.new({ quality = "alta", view = 0, fpsSmooth = 60, msSmooth = 16, renderer = {}, world = { levelId = "temple", lights = {}, enemies = {} } }, { open = true })
  local canvas = love.graphics.newCanvas(1280, 720)

  for _, item in ipairs(created) do
    -- 1. Carga real del evol.project.json
    local okProj = sm:loadBuildSettings(item.path .. "/evol.project.json")
    expect(okProj == true and #sm.buildScenes == 2, "evol.project.json válido para " .. item.id)

    -- 2. Carga real de scenes/main.evol.json
    local f = assert(io.open(item.path .. "/scenes/main.evol.json", "rb"))
    local rawScene = f:read("*a"); f:close()
    local world, meta = SceneManager.deserializeWorld(rawScene)
    expect(world ~= nil and meta.viewProfile == item.id and #world.objects >= 3, "main.evol.json válido para " .. item.id)

    -- 3. Ejecución real de scripts/PlayerController.lua
    local chunk = assert(loadfile(item.path .. "/scripts/PlayerController.lua"))
    local ctrl = chunk()
    eq(ctrl.profileId, item.id)
    local u, v = ctrl.projectToScreen(10, 5, 2, 100, 100, 1)
    expect(type(u) == "number" and type(v) == "number", "projectToScreen válido en " .. item.id)
    local state = ctrl.step({ x = 0, y = 0, z = 0, vz = 0, t = 0 }, 1, 0, true, 1 / 60)
    expect(state.x > 0, "step mueve el jugador en " .. item.id)

    -- 4. Vista en vivo dentro de EVOL Studio
    st:openProfilePreview(item.id)
    st:update(1 / 60)
    love.graphics.setCanvas(canvas)
    st:draw({ drawCalls = 12 })
    love.graphics.setCanvas()
  end

  st:closeProfilePreview()
  canvas:release()
  eq(#ViewProfiles.order, 7)
end)

test("Camera Cinemachine 2D: Dead Zone, Look-Ahead y Cámaras Virtuales con Blend", function()
  local Camera = require("src.engine.camera")
  local cam = Camera.new({ x = 100, y = 100, width = 1280, height = 720, followSpeed = 0, deadZoneW = 80, deadZoneH = 60, lookAhead = 0 })

  -- 1. Dentro de la Dead Zone (100 +/- 40, 100 +/- 30) la cámara NO se mueve
  cam:follow(120, 110, 1 / 60)
  eq(cam.x, 100, "Dead Zone mantiene X fija dentro del rango")
  eq(cam.y, 100, "Dead Zone mantiene Y fija dentro del rango")

  -- 2. Al salir de la Dead Zone (160 > 140), sigue exactamente por el borde (160 - 40 = 120)
  cam:follow(160, 100, 1 / 60)
  eq(cam.x, 120, "al salir de Dead Zone la cámara sigue desde el borde")

  -- 3. Look-Ahead anticipa la dirección del movimiento
  cam.deadZoneW, cam.deadZoneH = 0, 0
  cam.lookAhead = 50
  cam:follow(160, 100, 1 / 60)
  cam:follow(200, 100, 1 / 60)
  expect(cam.x > 200, "Look-Ahead desplaza la cámara por delante del objetivo")

  -- 4. Cámaras virtuales por prioridad + Blend suave
  cam:addVirtualCamera("explore", { x = 200, y = 100, zoom = 1.0, priority = 10 })
  cam:addVirtualCamera("boss",    { x = 800, y = 400, zoom = 0.75, priority = 20, blendDuration = 0.4 })
  eq(cam:getActiveVirtualCamera().id, "boss", "prioridad más alta selecciona cámara 'boss'")
  cam:activateVirtualCamera("boss", 0.4)
  for _ = 1, 30 do cam:update(1 / 60) end
  near(cam.x, 800, 1, "blend llega a X destino")
  near(cam.y, 400, 1, "blend llega a Y destino")
  near(cam.zoom, 0.75, 0.02, "blend interpola zoom destino")
end)

test("EVOL Studio Oleada 1: Splitters, Shift+Space, NumberField, Undo/Redo, Ctrl+D, ContextMenu y Play Snapshot", function()
  local StudioUI = require("src.engine.studio_ui")
  local Widgets = require("src.engine.studio.widgets")

  -- 1. Evaluador aritmético seguro de NumberField
  near(Widgets.evalExpr("128+32"), 160, 0.001, "suma en NumberField")
  near(Widgets.evalExpr("512/2"), 256, 0.001, "división en NumberField")
  near(Widgets.evalExpr("(10+5)*2-4"), 26, 0.001, "expresión con paréntesis")
  eq(Widgets.evalExpr("10/0"), nil, "división por cero rechazada")
  eq(Widgets.evalExpr("os.exit()"), nil, "código arbitrario rechazado")

  -- 2. Instancia StudioUI con mundo simulado
  local mockApp = {
    fpsSmooth = 60, msSmooth = 16.6,
    world = {
      levelId = "temple",
      feetX = 320, feetY = 240,
      lights = { { name = "Sol", x = 300, y = 200, radius = 220, intensity = 1.0, color = { 1, 0.9, 0.7 } } },
      enemies = {},
      camera = { x = 320, y = 240, zoom = 1, moveTo = function(c, x, y) c.x, c.y = x, y end },
    },
  }
  local st = StudioUI.new(mockApp, { open = true })

  -- 3. Splitters arrastrables + Shift+Space maximizar/restaurar
  local origLeft = st.layout.leftW
  expect(st.layout:mousepressed(origLeft, 200, 1, 1280, 720, "default"), "splitter izquierdo responde al clic")
  st.layout:mousemoved(310, 200, 1280, 720, "default")
  st.layout:mousereleased()
  eq(st.layout.leftW, 310, "splitter actualiza ancho de Hierarchy")

  local maxP = st.layout:toggleMaximizeAt(600, 300, 1280, 720, "default")
  eq(maxP, "scene", "Shift+Space maximiza el panel bajo el cursor")
  local rectMax = st.layout:compute(1280, 720, "default")
  eq(rectMax.vpW, 1280, "panel scene maximizado ocupa todo el ancho")
  eq(st.layout:toggleMaximizeAt(600, 300, 1280, 720, "default"), nil, "segundo Shift+Space restaura layout")

  -- 4. Crear Luz, Duplicar (Ctrl+D), Deshacer (Ctrl+Z) y Rehacer (Ctrl+Y)
  expect(st:createSceneObject("light", 400, 300), "crear luz 2D")
  eq(#mockApp.world.lights, 2, "luz añadida")
  expect(st:duplicateSelectedObject(), "duplicar luz seleccionada")
  eq(#mockApp.world.lights, 3, "luz duplicada")
  expect(st:undo(), "deshacer duplicado")
  eq(#mockApp.world.lights, 2, "undo revierte el duplicado")
  expect(st:redo(), "rehacer duplicado")
  eq(#mockApp.world.lights, 3, "redo restaura el duplicado")

  -- 5. NumberField por teclado + expresión aritmética + Undo/Redo
  st:draw({ drawCalls = 12 })
  local committed = nil
  st.textFocus:open("tr_num_x", "100", { numeric = true, onCommit = function(v) committed = v end })
  st:textinput("+50")
  st:keypressed("return")
  near(committed, 150, 0.001, "TextFocus evalúa y aplica expresión 100+50")

  -- 6. Menú contextual flotante (Scene View)
  st:openSceneContextMenu(500, 300)
  expect(st.contextMenu.open, "menú contextual abierto")
  st:draw({ drawCalls = 12 })
  st:keypressed("escape")
  eq(st.contextMenu.open, false, "Escape cierra menú contextual")

  -- 7. Play Mode Snapshot y Restore automático al pulsar Stop
  local beforeCount = #mockApp.world.lights
  st:play()
  expect(st.playState == "playing", "Play Mode activo")
  st:draw({ drawCalls = 12 }) -- dibuja tinte Play Mode sin errores
  mockApp.world.feetX = 999
  mockApp.world.lights[#mockApp.world.lights + 1] = { name = "Temporal", x = 10, y = 10, radius = 80, intensity = 1, color = { 1, 1, 1 } }
  st:stop()
  eq(st.playState, "edit", "Stop vuelve a modo edición")
  eq(mockApp.world.feetX, 320, "Stop restaura posición del jugador del snapshot")
  eq(#mockApp.world.lights, beforeCount, "Stop descarta luces temporales creadas en Play Mode")
end)

test("EVOL Studio Oleada 2: Hierarchy Search/Ojo/Candado, F2, Marquee, Snap, Lock Inspector, ColorPicker y Copy/Paste Component", function()
  local StudioUI = require("src.engine.studio_ui")
  local Selection = require("src.engine.studio.selection")
  local ColorPicker = require("src.engine.studio.color_picker")

  -- 1. Filtro de búsqueda en Hierarchy (nombre y t:tipo)
  expect(Selection.matchesSearch("sol", "Sol Principal", "light"), "búsqueda por nombre")
  expect(Selection.matchesSearch("t:light", "Antorcha", "light"), "búsqueda por tipo t:light")
  expect(not Selection.matchesSearch("t:light", "Guardia", "enemy"), "t:light excluye enemigos")
  expect(Selection.matchesSearch("t:enemigo", "Guardia", "enemy"), "alias español t:enemigo")

  -- 2. ColorPicker Hex <-> RGB
  eq(ColorPicker.toHex({ 1, 0.5, 0 }), "#FF8000", "toHex convierte correctamente")
  local parsed = ColorPicker.fromHex("#3366FF")
  near(parsed[1], 0.2, 0.01, "fromHex R")
  near(parsed[2], 0.4, 0.01, "fromHex G")
  near(parsed[3], 1.0, 0.01, "fromHex B")

  -- 3. Instancia StudioUI con luces y cámara con proyección 1:1
  local mockApp = {
    fpsSmooth = 60, msSmooth = 16.6,
    world = {
      levelId = "temple",
      feetX = 100, feetY = 100,
      lights = {
        { name = "Luz_A", x = 310, y = 215, radius = 200, intensity = 1.0, color = { 1, 0.8, 0.4 } },
        { name = "Luz_B", x = 350, y = 245, radius = 180, intensity = 0.9, color = { 0.4, 0.8, 1 } },
      },
      enemies = {},
      camera = {
        x = 320, y = 240, zoom = 1,
        toScreen = function(_, wx, wy) return wx, wy end,
        toWorld = function(_, sx, sy) return sx, sy end,
        moveTo = function(c, x, y) c.x, c.y = x, y end,
      },
    },
  }
  local st = StudioUI.new(mockApp, { open = true })

  -- 4. Ojo / Candado bloquean picking y Marquee Select selecciona múltiples
  st.selection:toggleLocked("light", 1)
  expect(not st.selection:isPickable("light", 1), "luz bloqueada no es seleccionable")
  st.selection:toggleLocked("light", 1) -- desbloquear
  local nSel = st:selectInMarquee({ x = 300, y = 200, w = 80, h = 80, additive = false })
  eq(nSel, 2, "Marquee selecciona ambas luces dentro de la caja")

  -- 5. Snapping a rejilla (32px) y alinear selección múltiple con Undo/Redo
  local sx, sy = st.selection:snapPos(310, 215, true)
  eq(sx, 320, "snap X a múltiplo de 32")
  eq(sy, 224, "snap Y a múltiplo de 32")
  expect(st:alignSelectionToGrid(), "alinear selección múltiple a rejilla")
  eq(mockApp.world.lights[1].x, 320, "Luz_A alineada a 320")
  eq(mockApp.world.lights[2].x, 352, "Luz_B alineada a 352")
  expect(st:undo(), "deshacer alineación grupal")
  eq(mockApp.world.lights[1].x, 310, "Undo restaura Luz_A")
  eq(mockApp.world.lights[2].x, 350, "Undo restaura Luz_B")

  -- 6. Renombrado F2 con Undo/Redo
  st:selectObject("light", 1, nil, false)
  expect(st:renameSelectedObject(), "F2 abre renombrado en luz")
  st.textFocus.active.text = "Antorcha_Altar"
  st:keypressed("return")
  eq(mockApp.world.lights[1].name, "Antorcha_Altar", "F2 renombra objeto")
  expect(st:undo(), "Undo revierte renombrado")
  eq(mockApp.world.lights[1].name, "Luz_A", "nombre original restaurado")

  -- 7. Lock Inspector mantiene el objetivo aunque cambie la selección
  st.inspectorLock = { kind = "light", idx = 1, entity = nil }
  st:selectObject("light", 2, nil, false)
  local lockedObj = st:_getInspectedTarget()
  eq(lockedObj, mockApp.world.lights[1], "Inspector bloqueado sigue inspeccionando Luz_A")
  st.inspectorLock = nil

  -- 8. ColorPicker y menú de componente (⋮) + dibujo completo sin errores
  st.colorPicker:show(200, 200, mockApp.world.lights[1].color, {
    onChange = function(r, g, b) mockApp.world.lights[1].color = { r, g, b } end,
  }, 1280, 720)
  st:draw({ drawCalls = 10 })
  st:keypressed("escape")
  eq(st.colorPicker.open, false, "Escape cierra ColorPicker")

  st:_attachComponent(mockApp.world.lights[1], "AudioSource2D")
  st:openComponentMenu(mockApp.world.lights[1], "AudioSource2D", 400, 300)
  expect(st.contextMenu.open, "menú contextual de componente abierto")
  st:draw({ drawCalls = 10 })
  st.contextMenu:close()
end)

test("EVOL Studio Oleada 3: QuickSearch (Ctrl+K), GameView (Aspecto/MaxPlay/Mute/Stats), Console (Collapse/ErrorPause), Project Browser y F1", function()
  local StudioUI = require("src.engine.studio_ui")

  local mutedState = false
  local mockApp = {
    fpsSmooth = 60, msSmooth = 16.6,
    audio = { setBusMute = function(_, _, m) mutedState = m end },
    world = {
      levelId = "temple",
      feetX = 200, feetY = 200,
      lights = { { name = "Faro_Norte", x = 300, y = 200, radius = 200, intensity = 1.0, color = { 1, 0.9, 0.6 } } },
      enemies = {},
      camera = { x = 200, y = 200, zoom = 1, moveTo = function(c, x, y) c.x, c.y = x, y end },
    },
  }
  local st = StudioUI.new(mockApp, { open = true })

  -- 1. Quick Search (Ctrl+K) busca objetos de escena y ejecuta selección
  st:openQuickSearch()
  expect(st.quickSearch.open, "Quick Search abierto")
  st:textinput("Faro_Norte")
  expect(#st.quickSearch.results >= 1, "Quick Search encuentra 'Faro_Norte'")
  st:keypressed("return")
  eq(st.quickSearch.open, false, "Enter cierra Quick Search")
  eq(st.selectedKind, "light", "Quick Search seleccionó la luz Faro_Norte")

  -- 2. Game View: relación de aspecto, letterboxing, Mute, Stats y Maximize on Play
  local asp = st.gameView:cycleAspect()
  expect(asp.ratio ~= nil, "aspecto 16:9 tiene relación fija")
  local fx, fy, fw, fh = st.gameView:computeFrame(0, 0, 800, 800)
  expect(fh < 800 and fw == 800, "letterboxing 16:9 en viewport cuadrado")
  expect(st.gameView:toggleMute(mockApp) == true and mutedState == true, "Mute silencia bus master")
  st.gameView.showStats = true
  st.gameView.maximizeOnPlay = true
  st.centerTab = "game"
  st:play()
  eq(st.layout.maximizedPanel, "scene", "Maximize on Play expande Game View al pulsar Play")
  st:draw({ drawCalls = 15, visibleSprites = 40 })

  -- 3. Console: Error Pause, Collapse y Clear on Play
  st.consolePanel.errorPause = true
  st:log("ERROR", "Fallo simulado de prueba", "src/test.lua:42")
  eq(st.playState, "paused", "Error Pause pausa la simulación al llegar un ERROR")
  st:stop()
  eq(st.layout.maximizedPanel, nil, "Stop restaura el layout tras Maximize on Play")

  st.logs = {}
  st:log("WARN", "Aviso repetido")
  st:log("WARN", "Aviso repetido")
  st:log("WARN", "Aviso repetido")
  st.consolePanel.collapse = true
  local entries, counts = st.consolePanel:getEntries(st.logs, "ALL")
  eq(#entries, 1, "Collapse agrupa mensajes repetidos en 1 fila")
  eq(entries[1].count, 3, "Collapse cuenta 3 repeticiones")
  eq(counts.WARN, 3, "conteo total WARN correcto")
  st.bottomLeftTab = "console"
  st.consolePanel.selectedIdx = 1
  st:draw({ drawCalls = 10 })

  st.consolePanel.clearOnPlay = true
  st:play()
  -- play() añade 1 log de "Simulación: PLAY" tras limpiar
  eq(#st.logs, 1, "Clear on Play limpia logs previos al iniciar Play")
  st:stop()

  -- 4. Project Browser modos de vista + Hoja de Atajos F1
  st.bottomLeftTab = "project"
  for _, vm in ipairs({ "list", "grid", "large" }) do
    st.projViewMode = vm
    st:draw({ drawCalls = 10 })
  end
  st:keypressed("f1")
  eq(st.showShortcutsModal, true, "F1 abre hoja de atajos")
  st:draw({ drawCalls = 10 })
  st:keypressed("escape")
  eq(st.showShortcutsModal, false, "Escape cierra hoja de atajos")
end)

test("EVOL Studio Oleada 4: Prefabs con Overrides (Revert/Apply All), Paleta de Terreno PBR y Animation Timeline", function()
  local StudioUI = require("src.engine.studio_ui")

  local mockPainter = { active = true, layer = 1, brushRadius = 48, splineMode = false }
  local mockApp = {
    fpsSmooth = 60, msSmooth = 16.6,
    world = {
      levelId = "temple",
      feetX = 200, feetY = 200,
      terrainPainter = mockPainter,
      lights = { { name = "Antorcha_Base", x = 300, y = 200, radius = 200, intensity = 1.0, color = { 1, 0.8, 0.4 } } },
      enemies = {},
      camera = { x = 200, y = 200, zoom = 1, moveTo = function(c, x, y) c.x, c.y = x, y end },
    },
  }
  local st = StudioUI.new(mockApp, { open = true })

  -- 1. Prefabs: crear, instanciar, detectar Overrides, Revert y Apply All
  st:selectObject("light", 1)
  local pf = st:saveSelectedAsPrefab()
  expect(pf ~= nil and pf.id == "Antorcha_Base", "prefab creado desde luz")
  local inst2 = st:instantiatePrefab("Antorcha_Base", 500, 300)
  expect(inst2 ~= nil and #mockApp.world.lights == 2, "segunda instancia de prefab creada")
  eq(inst2.radius, 200, "instancia hereda radio del prefab")

  -- Modificar instancia 2 -> aparece 1 override -> Revert lo restaura
  inst2.radius = 360
  local ov = st.prefabs:getOverrides(inst2)
  eq(#ov, 1, "detecta 1 override (radius)")
  st.prefabs:revertInstance(inst2)
  eq(inst2.radius, 200, "Revert restaura el radio original del prefab")

  -- Modificar instancia 2 -> Apply All propaga el nuevo radio a instancia 1
  inst2.radius = 420
  local okApp, updCount = st.prefabs:applyOverrides(inst2, mockApp.world.lights)
  expect(okApp and updCount == 1, "Apply All sincroniza 1 instancia hermana")
  eq(mockApp.world.lights[1].radius, 420, "instancia 1 actualizada al nuevo radio del prefab")

  -- 2. Paleta visual de Terreno sincroniza con terrainPainter y se dibuja en Scene View
  st.activeTool = "terrain"
  st.terrainPalette:setLayer(4, mockPainter)
  st.terrainPalette:adjustRadius(16, mockPainter)
  eq(mockPainter.layer, 4, "Paleta de terreno actualiza capa en painter")
  eq(mockPainter.brushRadius, 64, "Paleta de terreno actualiza radio en painter")
  st.centerTab = "scene"
  st:draw({ drawCalls = 10 })

  -- 3. Animation Timeline (Dopesheet): reproducción, Frame Events y dibujo en Animator
  st.centerTab = "animator"
  st.animTimeline.playing = true
  st:update(0.3)
  expect(st.animTimeline.time > 0, "Timeline avanza el tiempo en Play")
  expect(st.animTimeline:toggleEvent(3, "spark") == true, "añadir Frame Event en F3")
  eq(st.animTimeline.events[3], "spark", "evento registrado en F3")
  st:draw({ drawCalls = 10 })
end)

test("InputMap (ApolloInput Nova): deadzone radial, gatillos, perfiles/prompts, neutralize y rumble", function()
  local InputMap = require("src.engine.input_map")

  -- 1. Deadzone radial con center-snap y preservación de diagonales
  local x0, y0 = InputMap.sanitizeStick(0.10, 0.10, 0.20)
  eq(x0, 0, "drift dentro de deadzone radial -> X=0")
  eq(y0, 0, "drift dentro de deadzone radial -> Y=0")
  -- Diagonal (0.20, 0.20) tiene magnitud ~0.283 > 0.25 (axial habría dado 0,0; radial responde suavemente)
  local dx, dy = InputMap.sanitizeStick(0.20, 0.20, 0.25)
  expect(dx > 0 and dy > 0, "deadzone radial responde en diagonal suave sin cruz muerta")
  near(dx, dy, 1e-4, "diagonal conserva simetría X==Y")

  -- 2. Deadzone independiente de gatillos
  eq(InputMap.sanitizeTrigger(0.03, 0.05), 0, "ruido en gatillo < 5% filtrado")
  near(InputMap.sanitizeTrigger(1.0, 0.05), 1.0, 1e-4, "gatillo a fondo llega a 1.0")

  -- 3. Detección de perfiles y prompts dinámicos para HUD
  eq(InputMap.detectProfile("DualSense Wireless Controller"), "dualsense", "detecta DualSense")
  eq(InputMap.detectProfile("Nintendo Switch Pro Controller"), "switch_pro", "detecta Switch Pro")
  eq(InputMap.detectProfile("Steam Deck"), "steam_deck", "detecta Steam Deck")
  eq(InputMap.detectProfile("ds4"), "dualshock4", "alias ds4 -> dualshock4")

  local im = InputMap.new(nil, { deadzone = 0.25, triggerDeadzone = 0.05 })
  im:bind("Aim", { type = "gamepadTrigger", side = "left" })
  im:setMockState({
    profile = "dualsense",
    gamepadButtons = { a = true },
    gamepadAxes = { leftx = 0.20, lefty = 0.20, triggerleft = 0.55 },
  })
  eq(im:getActiveProfile(), "dualsense", "perfil activo desde mock")
  eq(im:getPrompt("Interact", true), "[✕]", "prompt PlayStation para botón A")
  eq(im:getPrompt("Aim", true), "[L2]", "prompt PlayStation para gatillo izquierdo")
  eq(im:getPrompt("Interact", false), "[F]", "prompt teclado")

  im.profileOverride = "switch_pro"
  eq(im:getPrompt("Interact", true), "[B]", "prompt Nintendo para botón A")
  eq(im:getPrompt("Aim", true), "[ZL]", "prompt Nintendo para gatillo izquierdo")
  im.profileOverride = nil

  -- 4. Neutralize tras pausa evita falsos isActionPressed mientras el botón sigue mantenido
  im:neutralize()
  im:update()
  expect(im:isActionDown("Interact"), "acción sigue abajo")
  expect(not im:isActionPressed("Interact"), "neutralize suprime falso isActionPressed tras pausa")
  expect(im:getTrigger("left") > 0.5, "getTrigger devuelve valor filtrado > 0.5")

  -- 5. Rumble / stopRumble
  expect(im:rumble(0.8, 0.4, 0.25), "rumble devuelve true con mock")
  near(im.lastRumble.left, 0.8, 1e-4, "rumble motor izquierdo")
  near(im.lastRumble.right, 0.4, 1e-4, "rumble motor derecho")
  im:stopRumble()
  eq(im.lastRumble.left, 0, "stopRumble pone vibración a 0")
end)

test("Collider2D (Estilo Unity): Box, Circle, Capsule, isTrigger, Composite, resolveCircle y Edit Collider", function()
  local Scene = require("src.engine.scene")
  local ColliderEditor = require("src.engine.studio.collider_editor")

  local sc = Scene.new({ width = 1000, height = 1000 })
  local mat = { width = 64, height = 64 }

  -- 1. BoxCollider2D continuo (muro rectangular 120x30) + resolución MTV suave
  local wall = sc:add({
    material = mat, x = 200, y = 200, solid = true,
    collider2D = { kind = "box", w = 120, h = 30, offsetX = 0, offsetY = 0 },
  })
  eq(#sc:queryCircle(255, 200, 10), 1, "BoxCollider2D detecta extremo del muro donde un círculo central fallaría")
  local rx, ry, hit = sc:resolveCircle(200, 220, 12)
  expect(hit and ry >= 227, "resolveCircle empuja fuera de la cara inferior del muro Box")

  -- 2. CapsuleCollider2D (vertical 24x60)
  sc:add({
    material = mat, x = 400, y = 200, solid = true,
    collider2D = { kind = "capsule", w = 24, h = 60, direction = "vertical", offsetX = 0, offsetY = 0 },
  })
  eq(#sc:queryCircle(400, 175, 8), 1, "CapsuleCollider2D detecta extremo superior redondeado")
  eq(#sc:queryCircle(425, 200, 8), 0, "CapsuleCollider2D no solapa fuera de su ancho")

  -- 3. isTrigger: no bloquea queryCircle sólido, sí aparece en queryTriggers
  sc:add({
    material = mat, x = 600, y = 200, solid = true,
    collider2D = { kind = "box", w = 60, h = 60, isTrigger = true },
  })
  eq(#sc:queryCircle(600, 200, 10), 0, "isTrigger no bloquea colisión sólida")
  eq(#sc:queryTriggers(600, 200, 10), 1, "queryTriggers detecta entidad con isTrigger=true")

  -- 4. CompositeCollider2D: fusiona 3 bloques de muro horizontal en 1 solo rectángulo continuo
  local b1 = { x = 100, y = 500, solid = true, collider2D = { kind = "box", w = 64, h = 30 } }
  local b2 = { x = 160, y = 500, solid = true, collider2D = { kind = "box", w = 64, h = 30 } }
  local b3 = { x = 220, y = 500, solid = true, collider2D = { kind = "box", w = 64, h = 30 } }
  local comp = Scene.buildCompositeBoxes({ b1, b2, b3 })
  eq(#comp, 1, "CompositeCollider2D fusiona 3 muros contiguos en 1 caja continua")
  eq(comp[1].count, 3, "caja compuesta agrupa los 3 segmentos")
  near(comp[1].w, 184, 1, "ancho compuesto exacto (68..252 = 184)")

  -- 5. Edit Collider interactivo (arrastre de tirador + Auto-Fit + Undo/Redo)
  local ce = ColliderEditor.new()
  ce.active = true
  local cam = { zoom = 1, toScreen = function(_, x, y) return x, y end, toWorld = function(_, x, y) return x, y end }
  -- Tirador derecho de wall está en x = 200 + 60 = 260, y = 200
  expect(ce:mousepressed(260, 200, 1, cam, wall), "Edit Collider captura tirador derecho del Box")
  expect(ce:mousemoved(280, 200, cam, wall, 32, false, false), "arrastrar tirador derecho redimensiona Box")
  local cmd = ce:mousereleased()
  expect(cmd ~= nil and wall.collider2D.w == 140, "Box creció de 120 a 140 px")
  cmd.undo()
  eq(wall.collider2D.w, 120, "Undo restaura ancho original del collider")
  cmd.redo()
  eq(wall.collider2D.w, 140, "Redo reaplica el nuevo ancho")

  ColliderEditor.autoFit(wall)
  expect(wall.collider2D.w > 0 and wall.collider2D.h > 0, "Auto-Fit ajusta Box a dimensiones del sprite")
end)

test("Animator Editor & Animation Preview: Parameters, Grafo arrastrable, Onion Skin, Ping-Pong y Frame Events", function()
  local StudioUI = require("src.engine.studio_ui")

  local dummyImg = love.graphics.newImage(love.image.newImageData(16, 16))
  local dummyMats = {
    { texture = dummyImg, width = 16, height = 16 },
    { texture = dummyImg, width = 16, height = 16 },
    { texture = dummyImg, width = 16, height = 16 },
    { texture = dummyImg, width = 16, height = 16 },
  }
  local mockApp = {
    fpsSmooth = 60, msSmooth = 16.6,
    world = {
      levelId = "temple", feetX = 100, feetY = 100,
      lights = {}, enemies = {},
      playerClips = { idle = dummyMats, walk_down = dummyMats, walk_up = dummyMats, walk_left = dummyMats, walk_right = dummyMats, cast = dummyMats, dash = dummyMats },
      camera = { x = 100, y = 100, zoom = 1 },
    },
  }
  local st = StudioUI.new(mockApp, { open = true, centerTab = "animator" })
  local ae = st.animatorEditor
  local tl = st.animTimeline

  -- 1. Resolución automática del clip de Lumen + cambio por Parameters y Triggers
  local clIdle = ae:resolveActiveClip(st)
  expect(clIdle and clIdle.name == "Lumen_Idle", "resuelve automáticamente Lumen_Idle para vista previa")
  ae.params.moving = true
  ae.params.facing = "up"
  local clWalk = ae:resolveActiveClip(st)
  eq(clWalk.name, "Lumen_Walk_up", "Parameters moving+facing cambian el clip previsualizado")
  ae:triggerState("cast")
  eq(ae:getActiveState(mockApp.world), "cast", "Trigger Cast cambia el estado activo")
  eq(ae:resolveActiveClip(st).name, "Lumen_Cast", "vista previa muestra Lumen_Cast")

  -- 2. Timeline: transporte step/jump, Ping-Pong y disparo de Frame Events
  tl.playing = false
  tl:jumpStart(clWalk)
  eq(tl.selectedFrame, 1, "jumpStart va al frame 1")
  tl:step(1, clWalk)
  eq(tl.selectedFrame, 2, "step(+1) avanza al frame 2")
  expect(tl.lastFiredEvent and tl.lastFiredEvent.name == "step", "entrar en F2 dispara el Frame Event 'step'")
  tl:jumpEnd(clWalk)
  eq(tl.selectedFrame, 4, "jumpEnd va al último frame")
  eq(tl:cyclePlayMode(), "once", "cicla modo loop -> once")
  eq(tl:cyclePlayMode(), "pingpong", "cicla modo once -> pingpong")

  -- 3. Grafo: añadir estado nuevo + BlendTree 2D interactivo (pesos, punto rojo y dibujo)
  local prevNodes = #ae.nodes
  ae:addCustomState("Victory")
  eq(#ae.nodes, prevNodes + 1, "addCustomState añade nodo al grafo")
  ae.onionSkin = true
  ae.flipX = true
  st:draw({ drawCalls = 10 })

  ae.viewMode = "blendtree"
  ae:setBlendPoint(-1, 0)
  local weights, bestIdx = ae:computeBlendWeights()
  eq(ae.blendTree.motions[bestIdx].clip, "walk_left", "BlendTree 2D selecciona walk_left en (-1, 0)")
  expect(weights[bestIdx] > 0.7, "peso dominante > 70% en (-1, 0)")
  eq(ae:resolveActiveClip(st).name, "BT: Walk_Left", "vista previa sincronizada con BlendTree 2D")
  expect(ae:cycleBlendType() == "2D Freeform Directional", "cicla Blend Type")
  st:draw({ drawCalls = 10 })
end)

test("EVOL Hub integración: CLI --project=<ruta> y carga de evol.project.json en StudioUI", function()
  local CLI = require("src.util.cli")
  local StudioUI = require("src.engine.studio_ui")

  local opts, err = CLI.parse({ "--ruins", "--studio", "--project=projects/topdown_rpg" })
  expect(opts ~= nil and err == nil, "CLI.parse acepta --project=<ruta>")
  eq(opts.project, "projects/topdown_rpg", "ruta de proyecto parseada correctamente")

  local badOpts = CLI.parse({ "--project=" })
  eq(badOpts, nil, "--project vacío es rechazado")

  local mockApp = { opts = opts, fpsSmooth = 60, msSmooth = 16.6, world = { levelId = "temple", feetX = 100, feetY = 100, lights = {}, enemies = {}, camera = { x = 100, y = 100, zoom = 1 } } }
  local st = StudioUI.new(mockApp, { open = true })
  expect(st.activeProject ~= nil, "StudioUI carga activeProject desde app.opts.project")
  eq(st.activeProject.profile, "topdown", "lee el perfil desde evol.project.json")
  st:draw({ drawCalls = 8 })
end)

test("EVOL Studio Docking & Sprite Editor Unity: paneles movibles, presets y lienzo limpio", function()
  local StudioUI = require("src.engine.studio_ui")
  local SpriteEditor = require("src.engine.sprite_editor")

  -- 1. Sprite Editor arranca limpio (sin precargar hojas antiguas), permite crear lienzo y limpiar
  local se = SpriteEditor.new()
  eq(se.image, nil, "SpriteEditor arranca sin imagen antigua cargada")
  eq(#se.sprites, 0, "SpriteEditor arranca sin cajas antiguas")
  expect(se:createBlank(128, 128, "heroe_nuevo") == true, "createBlank crea lienzo limpio")
  expect(se.image ~= nil and #se.sprites == 1, "lienzo nuevo genera 1 sprite inicial")
  se:clear()
  eq(se.image, nil, "clear vacía el lienzo actual")

  -- 2. Docking reposicionable en EVOL Studio (arrastrar pestañas y presets Default/Mirrored/Tall)
  local mockApp = {
    fpsSmooth = 60, msSmooth = 16.6,
    world = { levelId = "temple", feetX = 100, feetY = 100, lights = {}, enemies = {}, camera = { x = 100, y = 100, zoom = 1 } },
  }
  local st = StudioUI.new(mockApp, { open = true })
  local L0 = st.layout:compute(1280, 720, "default")
  eq(L0.panels.hierarchy.slot, "left", "Hierarchy inicia en slot izquierdo")
  eq(L0.panels.inspector.slot, "right", "Inspector inicia en slot derecho")

  -- Arrastrar pestaña Hierarchy al borde derecho -> intercambia slots con Inspector
  st.layout:beginPanelDrag("hierarchy", "left", 80, 80)
  st.layout:updatePanelDrag(1180, 300, 1280, 720)
  local moved, pnl, slot = st.layout:endPanelDrag()
  expect(moved == true and pnl == "hierarchy" and slot == "right", "arrastrar Hierarchy a derecha lo ancla allí")
  local L1 = st.layout:compute(1280, 720, "default")
  eq(L1.panels.hierarchy.slot, "right", "Hierarchy quedó en slot derecho")
  eq(L1.panels.inspector.slot, "left", "Inspector quedó en slot izquierdo")
  st:draw({ drawCalls = 10 })

  -- Preset Default restaura la distribución original
  st.layout:applyPreset("default")
  local L2 = st.layout:compute(1280, 720, "default")
  eq(L2.panels.hierarchy.slot, "left", "preset Default restaura Hierarchy a la izquierda")
  eq(L2.panels.inspector.slot, "right", "preset Default restaura Inspector a la derecha")

  -- Abrir Sprite Editor desde Studio sin asset seleccionado mantiene el lienzo limpio
  st.selectedAsset = nil
  st.centerTab = "sprite"
  local seStudio = st:_ensureSpriteEditor()
  eq(seStudio.image, nil, "Studio Sprite Editor abre limpio si no hay PNG seleccionado")
  st:draw({ drawCalls = 10 })

  -- Al seleccionar un PNG en Project Browser, Sprite Editor lo abre automáticamente
  st.selectedAsset = "assets/biomes/forest/props/bush.png"
  seStudio = st:_ensureSpriteEditor()
  eq(seStudio.imagePath, "assets/biomes/forest/props/bush.png", "Studio Sprite Editor abre el PNG seleccionado")
  expect(#seStudio.sprites >= 1, "asset seleccionado se recorta automáticamente")
end)

test("Demo Mecánicas 2D (Sandbox): señales AND/OR, láser+espejos, portales, superficies, combate, IA A* y diálogo", function()
  local CLI = require("src.util.cli")
  local Sandbox = require("src.demo.mechanics_sandbox")
  local Systems = require("src.demo.sandbox.systems")

  local opts, err = CLI.parse({ "--mechanics", "--audio=0" })
  expect(opts ~= nil and err == nil and opts.mechanics == true, "CLI reconoce --mechanics")

  local sb = Sandbox.new(opts)
  expect(#sb.level.zones == 6, "Sandbox carga las 6 salas interactivas")

  -- 1. Superficies físicas (hielo, barro, cinta, viento)
  local ice = Systems.sampleSurface(sb.level.surfaces, 950, 150)
  eq(ice.kind, "ice", "detecta zona de hielo")
  expect(ice.friction < 2.0, "hielo reduce fricción")
  local mud = Systems.sampleSurface(sb.level.surfaces, 1300, 150)
  eq(mud.kind, "mud", "detecta zona de barro")
  expect(mud.speedMult < 0.6, "barro reduce velocidad")
  local conv = Systems.sampleSurface(sb.level.surfaces, 950, 350)
  eq(conv.kind, "conveyor", "detecta cinta transportadora")
  expect(conv.pushX > 100, "cinta empuja hacia la derecha")

  -- 2. Red de señales: 2 cajas en placas A y B -> compuerta AND abre Puerta Lógica
  local c1, c2 = sb.level.crates[1], sb.level.crates[2]
  local dLogic = sb.level.doors[1]
  eq(dLogic.open, false, "Puerta AND inicia cerrada")
  c1.x, c1.y = sb.level.plates[1].x, sb.level.plates[1].y
  c2.x, c2.y = sb.level.plates[2].x, sb.level.plates[2].y
  sb:update(0.016, { mx = 0, my = 0 })
  eq(dLogic.open, true, "2 placas activas abren la Puerta AND")

  -- 3. Óptica: rotar Espejo 1 (45°) y Espejo 3 (135°) -> láser activa Receptor y abre Puerta Óptica
  local dOptic = sb.level.doors[3]
  eq(dOptic.open, false, "Puerta Óptica inicia cerrada")
  sb.level.mirrors[1].angle = math.pi * 0.25
  sb.level.mirrors[2].angle = math.pi * 0.25
  sb.level.mirrors[3].angle = math.pi * 0.75
  sb:update(0.016, { mx = 0, my = 0 })
  eq(sb.level.laserReceivers[1].hit, true, "rayo láser reflejado por 3 espejos golpea el receptor")
  eq(dOptic.open, true, "Receptor óptico abre la Puerta Óptica")

  -- 4. Portales bidireccionales teletransportan al jugador
  sb.player.x, sb.player.y = sb.level.portals[1].a.x, sb.level.portals[1].a.y
  sb:update(0.016, { mx = 0, my = 0 })
  expect(Systems.dist(sb.player.x, sb.player.y, sb.level.portals[1].b.x, sb.level.portals[1].b.y) < 45, "Portal A teletransporta al Portal B")
  expect(sb.stats.portalUses >= 1, "registra uso de portal")

  -- 5. Combate: Dash, Espada rompe cajas y enciende antorchas, Orbe con rebote, Enemigo A*
  sb:teleportToZone(5)
  expect(sb:triggerDash() == true, "Dash se ejecuta correctamente")
  sb.player.x, sb.player.y = 890, 940
  sb.player.facingX, sb.player.facingY = 1, 0
  sb:triggerSword()
  sb:triggerShoot()
  expect(#sb.projectiles >= 1, "Orbe de energía se dispara")
  for _ = 1, 10 do sb:update(0.016, { mx = 0, my = 0 }) end

  -- 6. Diálogo NPC (Ing. Vega) entrega Llave Dorada y alterna modo Noche
  sb:teleportToZone(1)
  sb.player.x, sb.player.y = sb.level.npcs[1].x - 28, sb.level.npcs[1].y
  expect(sb:interact() == true and sb.dialogue:isActive(), "interactuar con NPC abre Dialogue")
  sb.dialogue:choose(2) -- Pedir Llave Dorada
  expect(sb.player.keys >= 1, "elección de diálogo entrega Llave Dorada")
  sb.dialogue:close()

  -- 7. Dibujo completo en modo Día, Noche y Debug sin errores
  sb:draw()
  sb.nightMode = true
  sb.debugDraw = true
  sb:draw()
end)

test("evol.Mechanics2D: módulos reutilizables (SignalNetwork, LaserOptics, SurfacePhysics, PortalSystem, Combat2D)", function()
  local evol = require("src.engine.evol")
  expect(evol.Mechanics2D ~= nil, "evol.Mechanics2D expuesto en fachada evol")
  expect(evol.SignalNetwork ~= nil and evol.LaserOptics ~= nil and evol.SurfacePhysics ~= nil
    and evol.PortalSystem ~= nil and evol.Combat2D ~= nil and evol.Geometry2D ~= nil,
    "todos los módulos individuales expuestos en evol.*")

  local mech = evol.Mechanics2D.new()

  -- 1. SignalNetwork: placas + switch temporizado + compuertas AND / XOR / NOT + callback onChange
  local notified = 0
  mech.signals:addPlate({ id = "p1", x = 100, y = 100, r = 20 })
  mech.signals:addSwitch({ id = "sw1", kind = "timed", duration = 0.5 })
  mech.signals:addGate({ op = "AND", inputs = { "p1", "sw1" }, output = "door_sig" })
  mech.signals:addGate({ op = "XOR", inputs = { "p1", "sw1" }, output = "xor_sig" })
  mech.signals:addGate({ op = "NOT", inputs = { "door_sig" }, output = "inv_sig" })
  mech.signals:onChange("door_sig", function(val) if val then notified = notified + 1 end end)

  local door = { x = 300, y = 100, w = 24, h = 80, open = false, signal = "door_sig" }
  local player = { x = 100, y = 100, vx = 0, vy = 0, r = 14 }
  mech.signals:triggerSwitch("sw1")
  mech:update(0.016, { player = player, doors = { door } })
  eq(mech.signals:get("door_sig"), true, "AND se activa con placa + switch")
  eq(mech.signals:get("xor_sig"), false, "XOR es false cuando ambas entradas son true")
  eq(mech.signals:get("inv_sig"), false, "NOT invierte door_sig")
  eq(door.open, true, "Mechanics2D abre automáticamente puertas vinculadas por señal")
  eq(notified, 1, "onChange notifica cambio de señal")

  -- Al expirar el botón temporizado, la señal cae y la puerta cierra
  mech:update(0.6, { player = player, doors = { door } })
  eq(door.open, false, "al expirar switch temporizado se cierra la puerta")

  -- 2. LaserOptics integrado con SignalNetwork
  mech.lasers:addEmitter({ x = 20, y = 200, angle = 0 })
  local mir = mech.lasers:addMirror({ x = 120, y = 200, angle = math.pi * 0.25, len = 40 })
  mech.lasers:addReceiver({ x = 120, y = 300, r = 18, signal = "optic_sig" })
  mech:update(0.016, { player = player })
  eq(mech.signals:get("optic_sig"), true, "LaserOptics refleja el haz y activa señal optic_sig")
  mech.lasers:rotateMirror(mir)
  mech:update(0.016, { player = player })
  eq(mech.signals:get("optic_sig"), false, "rotar espejo desconecta el receptor")

  -- 3. SurfacePhysics: hielo, bumper y plataforma móvil
  mech.surfaces:addSurface({ kind = "ice", x = 400, y = 400, w = 200, h = 100 })
  mech.surfaces:addBumper({ x = 500, y = 450, r = 20, power = 400 })
  mech.surfaces:addPlatform({ ax = 600, ay = 400, bx = 700, by = 400, w = 80, h = 60, speed = 100 })
  local body = { x = 420, y = 420, vx = 0, vy = 0, r = 14 }
  local surf = mech.surfaces:applyToBody(body, 0.016, 1, 0, 200)
  eq(surf.kind, "ice", "applyToBody aplica física de hielo")
  body.x, body.y = 505, 450
  expect(mech.surfaces:applyBumpers(body, 0.016) ~= nil and math.abs(body.vx) > 200, "bumper impulsa al cuerpo")

  -- 4. PortalSystem + Combat2D (proyectil rebotante + parry/deflect)
  mech.portals:addPair({ x = 800, y = 200, r = 20 }, { x = 950, y = 200, r = 20, exitDx = 1, exitDy = 0 })
  local pr = mech.combat:spawnProjectile({ x = 800, y = 200, vx = 100, vy = 0, owner = "enemy", bouncesLeft = 1 })
  mech:update(0.016, { player = player })
  expect(pr.x > 940, "proyectil cruza portal bidireccional")
  local deflected = mech.combat:deflectInRadius(pr.x, pr.y, 40, math.pi, 350)
  eq(deflected, 1, "deflectInRadius refleja proyectil enemigo")
  eq(pr.owner, "player", "proyectil reflejado pasa a ser del jugador")

  -- 5. Dibujo unificado sin errores
  mech:draw(evol.graphics, 1.0)
end)

-- === Ejecución ===
function T.run(opts)
  opts = opts or {}
  local verbose = opts.verbose or false
  local passed, failed = 0, 0
  local failedNames = {}
  local t0 = evol and evol.timer and evol.timer.getTime() or love.timer.getTime()
  print("== EVOL Engine · pruebas automatizadas ==")
  local selected = {}
  for _, t in ipairs(tests) do
    if not opts.testFilter or t.name:lower():find(opts.testFilter:lower(), 1, true) then
      selected[#selected + 1] = t
    end
  end
  if #selected == 0 then
    print("No se encontraron pruebas para: " .. opts.testFilter)
    return 1
  end
  for _, t in ipairs(selected) do
    local start = love.timer.getTime()
    local ok, err = xpcall(t.fn, debug.traceback, opts)
    local dt = (love.timer.getTime() - start) * 1000
    if ok then
      passed = passed + 1
      if verbose then
        print(string.format("  [OK]    %-52s %6.1f ms", t.name, dt))
      else
        print(string.format("  [OK]    %s", t.name))
      end
    else
      failed = failed + 1
      failedNames[#failedNames + 1] = t.name
      print(string.format("  [FALLO] %s", t.name))
      print("          " .. tostring(err):gsub("\n", "\n          "))
    end
    pcall(io.stdout.flush, io.stdout)
  end
  local total = (love.timer.getTime() - t0) * 1000
  print(string.format("== Resultado: %d correctas, %d fallidas, %.1f ms ==", passed, failed, total))
  if failed > 0 then
    print("Fallaron: " .. table.concat(failedNames, "; "))
  end
  return failed
end

return T
