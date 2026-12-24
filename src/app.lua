-- Aplicación de la demo: orquesta mundo, renderizador, HUD, capturas y benchmark.
local CLI = require("src.util.cli")
local Screenshot = require("src.util.screenshot")
local Report = require("src.util.report")
local Textures = require("src.demo.textures")
local World = require("src.demo.world")
local RuinsWorld = require("src.demo.ruins_world")
local Renderer = require("src.engine.renderer")
local Hud = require("src.ui.hud")
local Audio = require("src.engine.audio")
local Lighting = require("src.demo.lighting")
local TopdownWeather = require("src.engine.topdown_weather")
local Environment = require("src.engine.environment")
local Quality = require("src.engine.quality")
local StudioUI = require("src.engine.studio_ui")
local WEATHER_ORDER = { "sombras", "hojas", "lluvia", "nieve", "arena", "niebla", "noche" }

local App = {}
App.__index = App

local VIEW_COUNT = 5

function App.new(opts)
  opts = opts or {}
  local self = setmetatable({ opts = opts }, App)

  if opts.size then
    local flags = {
      resizable = true, minwidth = 640, minheight = 360,
      highdpi = false, centered = true,
    }
    if opts.vsync ~= nil then flags.vsync = opts.vsync end
    love.window.setMode(opts.size[1], opts.size[2], flags)
    if evol and evol.applyWindowIcon then evol.applyWindowIcon() end
  end
  if opts.vsync ~= nil then
    love.window.setVSync(opts.vsync)
  elseif opts.benchmark then
    love.window.setVSync(0)
  end

  self.width, self.height = love.graphics.getDimensions()
  self.view = opts.view or 0
  self.interactive = not (opts.screenshot or opts.benchmark)
  if self.interactive then love.window.setTitle(opts.ruins and "EVOL Engine — Ruinas cenitales" or "EVOL Engine — Demo cenital") end
  self.showHud = opts.ruins and opts.hud == true or (not opts.ruins and opts.hud ~= false)
  self.toast = nil
  self.frameCount = 0
  self.drawCount = 0
  self.fpsSmooth, self.msSmooth = nil, nil
  self.shotDir = opts.shotDir
  self.shotSeq = 0
  self.gpuName = select(1, love.graphics.getRendererInfo())

  if opts.ruins then
    self.world = RuinsWorld.new({ width = self.width, height = self.height, level = opts.ruinsLevel })
  else
    self.materials = Textures.load()
    self.world = World.new(self.materials, { width = self.width, height = self.height })
  end
  if opts.sweep then self.world:setSweep(true) end
  self.world:setDebugView(self.view)
  self.renderer = Renderer.new(self.width, self.height)
  self.quality = opts.quality or "alta"
  if opts.radiance or opts.ruins then self:setRadiance(true) end
  self.hud = Hud.new()
  self.audio = Audio.new(opts)
  if self.world then self.world.audio = self.audio end
  self.weather = {}
  if opts.environment then
    self.environment = Environment.new({ hour = opts.environmentHour })
    self.environment:setPreset(opts.environment)
    if opts.screenshot then self.environment:update(2) end
    self.weatherLayer = love.graphics.newCanvas(self.width, self.height)
  end
  for _, name in ipairs(WEATHER_ORDER) do
    if (opts.topdownWeather and opts.topdownWeather[name])
      or (self.environment and self.environment.weights[name] ~= nil) then
      self.weather[name] = TopdownWeather.new(name, self.width, self.height)
    end
  end
  if opts.lighting or opts.lightingStress then
    self.lighting = Lighting.new(opts.lightingStress, self.interactive)
    self.world.lightingWalls = self.lighting.walls
    self.lighting.vfx:setQuality(Quality.profiles[self.quality])
  end
  love.graphics.setBackgroundColor(0.008, 0.010, 0.018)

  -- Simulación previa opcional (capturas reproducibles con --time=N).
  if opts.simTime and opts.simTime > 0 then
    local steps = math.floor(opts.simTime * 60 + 0.5)
    for _ = 1, steps do
      self.world:update(1 / 60, nil)
      if self.lighting then self.lighting:updateVFX(self.world.lights, 1 / 60) end
    end
    local cam, p = self.world.camera, self.world.player
    cam:moveTo(p.x, p.y - 22)
    self.world:update(0, nil)
  end

  if opts.benchmark then
    self.world.cameraFollow = false
    self.bench = {
      enabled = true, done = false, finishPending = false,
      seconds = opts.seconds or 8, warmup = 45,
      totalFrames = 0, samples = {}, statSamples = {},
      elapsed = 0, simTime = 0,
    }
  end
  if opts.screenshot then
    self.shot = { path = opts.screenshot, frames = opts.frames or 6, requested = false }
  end
  self.studio = StudioUI.new(self, { open = opts.studio == true, centerTab = opts.studioTab, showProfiles = opts.showProfiles == true })
  return self
end

function App:resize(w, h)
  self.width, self.height = w, h
  self.renderer:resize(w, h)
  self.world:setViewport(w, h)
  for _, effect in pairs(self.weather) do effect:resize(w, h) end
  if self.weatherLayer then
    self.weatherLayer:release()
    self.weatherLayer = love.graphics.newCanvas(w, h)
  end
end

function App:setRadiance(enabled)
  local ok, err = pcall(self.renderer.setRadiance, self.renderer, enabled, Quality.profiles[self.quality].radiance)
  if not ok then
    print("RADIANCE_ERROR " .. tostring(err))
    if self.interactive then self:setToast("La luz indirecta no está disponible en este equipo") end
    return false
  end
  if self.interactive then self:setToast(enabled and "Luz indirecta activada" or "Luz indirecta desactivada") end
  return true
end

function App:release()
  self.renderer:release()
  for _, effect in pairs(self.weather) do effect:release() end
  if self.weatherLayer then self.weatherLayer:release() end
  if self.lighting then self.lighting.vfx:release() end
end

function App:setToast(text, time)
  self.toast = { text = text, time = time or 2.4 }
end

function App:update(dt)
  local evol = require("src.engine.evol")
  local rawDt = dt or 0
  dt = (evol.Time and evol.Time.step) and evol.Time.step(rawDt) or math.min(math.max(0, rawDt), 0.05)
  local input = nil
  if self.interactive and not self.lightInspector then
    local mx, my = 0, 0
    if love.keyboard.isDown("a", "left") then mx = mx - 1 end
    if love.keyboard.isDown("d", "right") then mx = mx + 1 end
    if love.keyboard.isDown("w", "up") then my = my - 1 end
    if love.keyboard.isDown("s", "down") then my = my + 1 end
    input = { mx = mx, my = my, sprint = love.keyboard.isDown("lshift", "rshift") }
  end

  local updateStart = love.timer.getTime()
  if self.studio then
    self.studio.profiler:beginFrame()
    self.studio.profiler:beginScope("Update")
    self.studio:update(dt)
  end
  if self.audio and self.audio.update then self.audio:update(dt) end
  if not self.studio or self.studio:shouldUpdateWorld() then
    self.world:update(dt, input)
  end
  if self.studio then self.studio.profiler:endScope("Update") end
  local camera = self.world.camera
  local originX, originY = camera:toScreen(0, 0)
  local weatherDt = self.opts.screenshot and 1 / 60 or math.min(dt, 0.1)
  if self.environment then self.environment:update(weatherDt) end
  -- Clima automático por zona en --ruins controlado por TriggerZone (con limpieza inmediata al cambiar de nivel/portal)
  if self.opts.ruins and not self.environment and not self.opts.topdownWeather then
    if self.world.weatherFlush then
      self.world.weatherFlush = false
      for _, name in ipairs(WEATHER_ORDER) do
        if self.weather[name] then
          self.weather[name]:release()
          self.weather[name] = nil
        end
      end
      self._autoWeather = nil
    end
    local desired = self.world.desiredWeather
    if desired ~= self._autoWeather then
      if self._autoWeather and self.weather[self._autoWeather] and self.weather[self._autoWeather].setEnabled then
        self.weather[self._autoWeather]:setEnabled(false)
      end
      if desired then
        if self.weather[desired] and self.weather[desired].setEnabled then
          self.weather[desired]:setEnabled(true)
        else
          self.weather[desired] = TopdownWeather.new(desired, self.width, self.height)
        end
      end
      self._autoWeather = desired
    end
  end

  for _, name in ipairs(WEATHER_ORDER) do
    local effect = self.weather[name]
    if effect then
      effect:update(weatherDt, -originX, -originY, self.environment and self.environment.wind)
      if effect.isGone and effect:isGone() then
        effect:release()
        self.weather[name] = nil
      end
    end
  end
  if self.lighting then self.lighting:updateVFX(self.world.lights, dt) end
  self.updateMs = (love.timer.getTime() - updateStart) * 1000

  local b = self.bench
  if b then
    b.simTime = b.simTime + dt
    -- Órbita de cámara para recorrer el mundo y variar la carga visible.
    local w = self.world
    local ang = b.simTime * 0.22
    w.camera:moveTo(
      w.W * 0.5 + math.cos(ang) * (w.W * 0.26),
      w.H * 0.5 + math.sin(ang * 1.3) * (w.H * 0.2)
    )
    b.totalFrames = b.totalFrames + 1
    if not b.done and b.totalFrames > b.warmup then
      local ms = dt * 1000
      if ms > 0 and ms < 2000 then
        b.samples[#b.samples + 1] = ms
        b.elapsed = b.elapsed + dt
        if b.elapsed >= b.seconds then b.finishPending = true end
      end
    end
  end

  if dt > 0 then
    -- Se suaviza el tiempo de fotograma y los FPS se derivan de él para que
    -- ambos valores del HUD sean siempre coherentes entre sí.
    local ms = dt * 1000
    self.msSmooth = self.msSmooth and (self.msSmooth * 0.92 + ms * 0.08) or ms
    self.fpsSmooth = 1000 / self.msSmooth
  end
  self.frameCount = self.frameCount + 1
  if self.toast then
    self.toast.time = self.toast.time - dt
    if self.toast.time <= 0 then self.toast = nil end
  end
end

function App:draw()
  local frame = self.world:getFrame()
  local prep = love.timer.getTime()
  if self.lighting then frame = self.lighting:prepare(frame) end
  if self.environment then
    local factor = self.environment:ambient()
    local ambient = frame.ambient or { 0.05, 0.065, 0.12 }
    local adjusted = setmetatable({ ambient = {
      ambient[1] * factor, ambient[2] * factor, ambient[3] * factor,
    } }, { __index = frame })
    frame = adjusted
  end
  local prepMs = (love.timer.getTime() - prep) * 1000
  local stats = self.renderer:render(self.world.scene, self.world.camera, frame)
  if self.view == 0 and not self.lightInspector and next(self.weather) then
    local g = love.graphics
    local player = self.world.player
    local x, y = self.world.camera:toScreen(player.x, player.y)
    g.push("all")
    for _, name in ipairs(WEATHER_ORDER) do
      local effect = self.weather[name]
      if effect then
        local opacity = self.environment and self.environment.weights[name]
        if opacity == nil then effect:draw(x, y)
        else Environment.composite(self.weatherLayer, opacity, function() effect:draw(x, y) end) end
      end
    end
    g.pop()
  end
  if self.depthPivots then self.renderer:drawDepthPivots(self.world.camera, self.world.player) end
  if self.world.drawOverlay and self.view == 0 and not self.lightInspector then
    local hideHud = self.studio and self.studio.open and self.studio.centerTab ~= "game"
    self.world:drawOverlay({ hideHud = hideHud })
  end
  if self.studio then
    self.studio.profiler:endFrame()
    if self.interactive or self.opts.studio then
      self.studio:draw(stats)
    end
  end
  self.drawCount = self.drawCount + 1

  if self.lightInspector then
    self.lighting:draw(self.world.camera, stats)
    if self.toast then
      love.graphics.setColor(0.95, 0.92, 0.67)
      love.graphics.print(self.toast.text, 16, self.height - 30)
      love.graphics.setColor(1, 1, 1, 1)
    end
  elseif self.showHud then
    local cam = self.world.camera
    self.hud:draw({
      fps = self.fpsSmooth or 0, ms = self.msSmooth or 0, stats = stats,
      view = self.view, zoom = cam.zoom, camX = cam.x, camY = cam.y,
      hdr = self.renderer.deferred.hdr, gpu = self.gpuName or "OpenGL",
      toast = self.toast, title = self.opts.ruins and "Ruinas" or nil,
      subtitle = self.opts.ruins and "Exploración cenital · assets/ruins" or nil,
    })
  elseif self.toast then
    local font = self.hud.fontToast
    local W = self.width
    love.graphics.setFont(font)
    local tw = font:getWidth(self.toast.text) + 44
    local tx, ty = (W - tw) * 0.5, 24
    local alpha = math.min(1, self.toast.time / 0.35)
    love.graphics.setColor(0.03, 0.045, 0.09, 0.82 * alpha)
    love.graphics.rectangle("fill", tx, ty, tw, 36, 10, 10)
    love.graphics.setColor(1.0, 0.84, 0.55, alpha)
    love.graphics.printf(self.toast.text, tx, ty + 9, tw, "center")
    love.graphics.setColor(1, 1, 1, 1)
  end

  local b = self.bench
  if b then
    if #b.samples > #b.statSamples then
      local s = b.statSamples
      s[#s + 1] = {
        visibleSprites = stats.visibleSprites, visibleLights = stats.visibleLights,
        drawCalls = stats.drawCalls, batches = stats.batches, groups = stats.groups,
        totalSprites = stats.totalSprites, totalLights = stats.totalLights,
        cpu = {
          update = self.updateMs or 0, prepare = prepMs, scene = stats.cpuMs.scene,
          geometry = stats.cpuMs.geometry, lights = stats.cpuMs.lights,
          bloom = stats.cpuMs.bloom, compose = stats.cpuMs.compose, radiance = stats.cpuMs.radiance,
        },
        shadowPairs = stats.shadowPairs, omittedShadowPairs = stats.omittedShadowPairs,
      }
    end
    if b.finishPending and not b.done then
      b.done = true
      self:finishBenchmark()
    end
  end

  if self.shot and not self.shot.requested and self.drawCount >= self.shot.frames then
    self.shot.requested = true
    self:requestScreenshot(self.shot.path, function(ok)
      love.event.quit(ok and 0 or 1)
    end)
  end
end

function App:requestScreenshot(path, onDone)
  Screenshot.capture(path, onDone)
end

function App:saveInteractiveShot()
  local dir = self.shotDir or (love.filesystem.getSaveDirectory() .. "/capturas")
  if not self.shotDir then love.filesystem.createDirectory("capturas") end
  self.shotSeq = self.shotSeq + 1
  local name = string.format("lumen_%s_%02d.png", os.date("%Y%m%d_%H%M%S"), self.shotSeq)
  local path = dir .. "/" .. name
  self:requestScreenshot(path, function(ok)
    self:setToast(ok and ("Captura guardada: " .. path) or ("No se pudo guardar la captura: " .. path), 3.2)
  end)
end

function App:keypressed(key)
  if not self.interactive then return end
  if self.studio and self.studio:keypressed(key) then return end
  if not self.lightInspector and self.world.keypressed and self.world:keypressed(key) then
    return
  end
  local preset = self.environment and Environment.shortcuts[tonumber(key) or 0]
  if preset and not self.lightInspector then
    self.environment:setPreset(preset)
    self:setToast("Clima: " .. preset)
    return
  end
  if key == "escape" then
    if self.lightInspector then self.lightInspector = false else love.event.quit(0) end
  elseif not self.opts.ruins and CLI.TOPDOWN_WEATHER[tonumber(key) or 0] and not self.lightInspector then
    local name = CLI.TOPDOWN_WEATHER[tonumber(key)]
    if self.environment and self.environment.weights[name] ~= nil then return end
    if self.weather[name] and self.weather[name].targetAlpha ~= 0 then
      if self.weather[name].setEnabled then
        self.weather[name]:setEnabled(false)
      else
        self.weather[name]:release()
        self.weather[name] = nil
      end
      self:setToast(name .. ": desvaneciendo")
    else
      if self.weather[name] and self.weather[name].setEnabled then
        self.weather[name]:setEnabled(true)
      else
        self.weather[name] = TopdownWeather.new(name, self.width, self.height)
      end
      self:setToast(name .. ": activado")
    end
  elseif key == "f7" and not self.lightInspector then
    self:setRadiance(not self.renderer.radiance)
  elseif key == "q" and not self.lightInspector then
    local previous = self.quality
    self.quality = Quality.next(self.quality)
    if self.renderer.radiance and not self:setRadiance(true) then self.quality = previous end
    if self.lighting then self.lighting.vfx:setQuality(Quality.profiles[self.quality]) end
    self:setToast("Calidad: " .. self.quality)
  elseif key == "f4" then
    self.lighting = self.lighting or Lighting.new(false, true)
    self.lighting.vfx:setQuality(Quality.profiles[self.quality])
    self.world.lightingWalls = self.lighting.walls
    self.lightInspector = not self.lightInspector
  elseif key == "f3" then
    self.depthPivots = not self.depthPivots
  elseif key == "m" then
    local on = self.audio:toggleMusic()
    self:setToast(on and "Música ambiental activada (M para desactivar)" or "Música ambiental desactivada")
  elseif self.lightInspector and key == "s" then
    local ok, err = self.lighting:save()
    self:setToast(ok and "Ajustes de iluminación guardados" or ("Error al guardar: " .. tostring(err)))
  elseif self.lightInspector and key ~= "f2" and key ~= "f12" then
    self.lighting:keypressed(key)
  elseif key == "f1" then
    self.showHud = not self.showHud
  elseif key == "f2" then
    self.view = (self.view + 1) % VIEW_COUNT
    self.world:setDebugView(self.view)
    self:setToast("Vista: " .. CLI.VIEW_NAMES[self.view + 1] .. "  (F2 para cambiar)")
    self.audio:playSfx("select")
  elseif key == "r" then
    self.world:reset()
    self:setToast("Cámara y posición reajustadas")
  elseif key == "l" then
    local on = self.world:setSweep()
    self:setToast(on and "Luz de barrido: activada (L para alternar)" or "Luz de barrido: desactivada")
  elseif key == "f12" then
    self:saveInteractiveShot()
  end
end

function App:wheelmoved(dx, dy)
  if not self.interactive or dy == 0 then return end
  if self.studio and self.studio.wheelmoved and self.studio:wheelmoved(dx, dy) then return end
  if self.world.wheelmoved and self.world:wheelmoved(dx, dy) then return end
  local mx, my = love.mouse.getPosition()
  self.world:zoomAt(1.12 ^ dy, mx, my)
end

function App:mousepressed(x, y, button)
  if not self.interactive or self.lightInspector then return end
  if self.studio and self.studio:mousepressed(x, y, button) then return end
  if self.world.mousepressed then self.world:mousepressed(x, y, button) end
end

function App:mousemoved(x, y, dx, dy)
  if not self.interactive or self.lightInspector then return end
  if self.studio then self.studio:mousemoved(x, y) end
end

function App:mousereleased(x, y, button)
  if not self.interactive or self.lightInspector then return end
  if self.studio then self.studio:mousereleased(x, y, button) end
end

function App:textinput(text)
  if not self.interactive or self.lightInspector then return end
  if self.studio and self.studio.textinput then self.studio:textinput(text) end
end

function App:filedropped(file)
  if not self.interactive or self.lightInspector then return end
  if self.studio and self.studio.filedropped then self.studio:filedropped(file) end
end

function App:finishBenchmark()
  local b = self.bench
  local o = self.opts
  local ms = Report.summarize(b.samples)
  local s = b.statSamples
  local nS = math.max(1, #s)
  local sumV, maxV, sumL, maxL, sumD, maxD, sumB, sumG = 0, 0, 0, 0, 0, 0, 0, 0
  for i = 1, #s do
    local e = s[i]
    sumV = sumV + e.visibleSprites; if e.visibleSprites > maxV then maxV = e.visibleSprites end
    sumL = sumL + e.visibleLights; if e.visibleLights > maxL then maxL = e.visibleLights end
    sumD = sumD + e.drawCalls; if e.drawCalls > maxD then maxD = e.drawCalls end
    sumB = sumB + e.batches
    sumG = sumG + e.groups
  end
  local rname, rversion, rvendor, rdevice = love.graphics.getRendererInfo()
  local vsync = o.vsync
  if vsync == nil then vsync = 0 end
  local cpu, pairsMax, omittedMax = Report.cpuSummary(s)

  local res = {
    date = os.date("%Y-%m-%d %H:%M:%S"),
    quality = self.quality,
    radianceWidth = self.renderer.radiance and self.renderer.radiance.w,
    radianceHeight = self.renderer.radiance and self.renderer.radiance.h,
    width = self.width, height = self.height,
    vsync = vsync == 1,
    hdr = self.renderer.deferred.hdr,
    gpuName = rname, gpuVersion = rversion, gpuVendor = rvendor, gpuDevice = rdevice,
    seconds = b.elapsed, frames = ms.n, totalFrames = b.totalFrames, warmup = b.warmup,
    fpsMean = ms.mean > 0 and (1000 / ms.mean) or 0,
    msMean = ms.mean, msP50 = ms.p50, msP95 = ms.p95, msP99 = ms.p99,
    msMin = ms.min, msMax = ms.max,
    spritesTotal = (s[1] and s[1].totalSprites) or 0,
    spritesVisibleMean = sumV / nS, spritesVisibleMax = maxV,
    lightsTotal = (s[1] and s[1].totalLights) or 0,
    lightsVisibleMean = sumL / nS, lightsVisibleMax = maxL,
    drawCallsMean = sumD / nS, drawCallsMax = maxD,
    batchesMean = sumB / nS, groupsMean = sumG / nS,
    counts = self.world.counts,
    cpu = cpu, shadowPairsMax = pairsMax, omittedShadowPairsMax = omittedMax,
    scenario = o.lightingStress and "lighting-stress" or (o.lighting and "lighting" or "base"),
    textureMiB = love.graphics.getStats().texturememory / 1048576,
  }
  local md = Report.markdown(res)
  print(md)
  local exitCode = 0
  if o.out and o.out ~= "" then
    local text = md
    if o.out:lower():match("%.json$") then text = Report.json(res) end
    local f, err = io.open(o.out, "wb")
    if f then
      local written, writeError = f:write(text)
      local closed, closeError = f:close()
      if written and closed then
        print("[benchmark] Informe escrito en " .. o.out)
      else
        exitCode = 1
        print("[benchmark] No se pudo escribir " .. o.out .. ": " .. tostring(writeError or closeError))
      end
    else
      exitCode = 1
      print("[benchmark] No se pudo escribir " .. tostring(o.out) .. ": " .. tostring(err))
    end
  end
  love.event.quit(exitCode)
end

return App
