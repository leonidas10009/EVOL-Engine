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
  eq(o.view, 0, "view"); eq(o.hud, true, "hud")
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
  for _, k in ipairs({ "diffuse", "normal", "emission", "light" }) do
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
  local bloom, calls = deferred:renderBloom({ bloom = 0.7 })
  eq(calls, 3)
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
  -- Escritura a archivo temporal.
  local tmp = os.tmpname()
  local f = assert(io.open(tmp, "wb")); f:write(js); f:close()
  local g = assert(io.open(tmp, "rb")); local back = g:read("*a"); g:close()
  os.remove(tmp)
  eq(back, js, "informe JSON escrito y releído")
end)

-- === Ejecución ===
function T.run(opts)
  opts = opts or {}
  local verbose = opts.verbose or false
  local passed, failed = 0, 0
  local failedNames = {}
  local t0 = love.timer.getTime()
  print("== Lumen 2D · pruebas automatizadas ==")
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
