-- Capa visual de combate y HUD jugable para el Nivel 1 de Ruinas:
-- círculo rúnico reactivo, telegrafías, proyectiles/rayos/ondas, barras de vida,
-- brújula de cristales, barra de Jefe y barra de habilidades de la Linterna Mágica.
local Level1 = require("src.demo.ruins.level1")
local Assets = require("src.demo.ruins.assets")
local HudUI = require("src.demo.ruins.hud_ui")

local Overlay = {}

local fontTitle, fontBody, fontSmall, lanternVfx, pickupSprites, portalShader, whitePixel

local function ensureFonts()
  if not fontTitle then
    fontTitle = love.graphics.newFont(22)
    fontBody = love.graphics.newFont(14)
    fontSmall = love.graphics.newFont(12)
  end
  if not lanternVfx then
    lanternVfx = Assets.loadLanternVfx()
  end
  if not pickupSprites then
    pickupSprites = Assets.loadPickups()
  end
  if not portalShader then
    portalShader = love.graphics.newShader("shaders/portal_vortex.glsl")
    local d = love.image.newImageData(1, 1)
    d:setPixel(0, 0, 1, 1, 1, 1)
    whitePixel = love.graphics.newImage(d)
    d:release()
  end
end

local function drawWetPuddles(world, cam)
  if world.water then
    local wet = world.atmosphere and world.atmosphere.wetness or 0
    world.water:draw(cam, world.lights, wet)
    world.water:drawSurfaceEffects(cam, world.feetX, world.feetY)
  end
end

local function drawPortalVortex(world, cam)
  if not portalShader or not whitePixel then return end
  local g = love.graphics
  local z = cam.zoom
  local W, H = g.getDimensions()
  g.push("all")
  g.setBlendMode("add")
  g.setShader(portalShader)
  portalShader:send("u_time", world.time)
  for _, p in ipairs({ world.portal, world.returnPortal }) do
    if p then
      local sx, sy = cam:toScreen(p.x, p.y + 4)
      local pw, ph = 84 * z, 96 * z
      if sx + pw > 0 and sx - pw < W and sy + ph > 0 and sy - ph < H then
        local power = p.active and 1.0 or (0.35 + (world.shrinesActivated / math.max(1, #world.shrines)) * 0.30)
        portalShader:send("u_power", power)
        g.setColor(1, 1, 1, 1)
        g.draw(whitePixel, sx - pw * 0.5, sy - ph * 0.5, 0, pw, ph)
      end
    end
  end
  g.pop()
end

-- Auras suaves en el suelo para Llamas activadas, Portales de Bioma y Zonas Seguras con farolas
-- (sin líneas rectas rígidas atravesando muros)
local function drawLightConduits(world, cam)
  local g = love.graphics
  local z = cam.zoom
  g.push("all")
  g.setBlendMode("add")
  -- 1. Halo cálido en Zonas Seguras iluminadas por farolas
  for _, sz in ipairs(world.safeZones or {}) do
    local sx, sy = cam:toScreen(sz.x, sz.y)
    local pulse = 0.82 + 0.18 * math.sin(world.time * 2.4 + sz.x * 0.01)
    g.setColor(1.0, 0.80, 0.36, 0.08 * pulse)
    g.ellipse("fill", sx, sy, sz.radius * 0.72 * z, sz.radius * 0.56 * z)
    g.setLineWidth(math.max(1, 1.5 * z))
    g.setColor(1.0, 0.84, 0.42, 0.22 * pulse)
    g.ellipse("line", sx, sy, sz.radius * 0.68 * z, sz.radius * 0.52 * z)
  end
  -- 2. Aura sutil alrededor de cada Llama/Cristal activado
  for _, s in ipairs(world.shrines or {}) do
    if s.active then
      local sx, sy = cam:toScreen(s.x, s.y)
      local pulse = 0.65 + 0.35 * math.sin(world.time * 3.2 + s.x * 0.01)
      g.setColor(s.color[1], s.color[2], s.color[3], 0.16 * pulse)
      g.ellipse("fill", sx, sy, 48 * z, 36 * z)
      g.setLineWidth(math.max(1, 1.8 * z))
      g.setColor(s.color[1], s.color[2], s.color[3], 0.45 * pulse)
      g.ellipse("line", sx, sy, 36 * z, 26 * z)
    end
  end
  -- 3. Anillos rúnicos de los Portales de Bioma (viaje entre zonas)
  for _, zp in ipairs(world.zonePortals or {}) do
    local sx, sy = cam:toScreen(zp.x, zp.y + 8)
    local c = zp.color or { 0.32, 0.90, 1.0 }
    local pulse = 0.72 + 0.28 * math.sin(world.time * 3.6 + zp.x * 0.02)
    g.setColor(c[1], c[2], c[3], 0.18 * pulse)
    g.ellipse("fill", sx, sy, 44 * z, 32 * z)
    g.setLineWidth(math.max(1.5, 2.2 * z))
    g.setColor(c[1], c[2], c[3], 0.75 * pulse)
    g.ellipse("line", sx, sy, 36 * z, 26 * z)
    g.setLineWidth(math.max(1, 1.4 * z))
    g.setColor(1.0, 0.96, 0.82, 0.55 * pulse)
    g.ellipse("line", sx, sy, 22 * z, 16 * z)
  end
  g.pop()
end

local function drawRunicCircle(world, cam)
  local g = love.graphics
  local cx = world.centerX or Level1.CENTER_X
  local cy = world.centerY or Level1.CENTER_Y
  local sx, sy = cam:toScreen(cx, cy)
  local z = cam.zoom
  local prog = world.shrinesActivated / math.max(1, #world.shrines)
  local pulse = 0.78 + math.sin(world.time * 3.0) * 0.22
  local alpha = (0.28 + prog * 0.45) * pulse
  local col = world.victory and { 1.0, 0.86, 0.42 } or (world.sanctuaryActive and { 0.28, 0.94, 1.0 } or { 0.24, 0.78, 0.98 })

  g.push("all")
  g.setBlendMode("add")
  -- Halo interior
  g.setColor(col[1], col[2], col[3], alpha * 0.22)
  g.ellipse("fill", sx, sy, 155 * z, 124 * z)

  -- Anillos concéntricos
  g.setLineWidth(math.max(1.5, 2.5 * z))
  g.setColor(col[1], col[2], col[3], alpha * 0.9)
  g.ellipse("line", sx, sy, 148 * z, 118 * z)
  g.setLineWidth(math.max(1, 1.8 * z))
  g.setColor(col[1], col[2], col[3], alpha * 0.75)
  g.ellipse("line", sx, sy, 108 * z, 86 * z)
  g.ellipse("line", sx, sy, 58 * z, 46 * z)

  -- Marcas rúnicas rotatorias alrededor del anillo exterior
  local count = 12
  local rot = world.time * (world.sanctuaryActive and 0.45 or 0.16)
  for i = 0, count - 1 do
    local a = rot + (i / count) * math.pi * 2
    local rx = sx + math.cos(a) * 128 * z
    local ry = sy + math.sin(a) * 102 * z
    g.setColor(col[1], col[2], col[3], alpha * 0.95)
    g.circle("fill", rx, ry, 3.2 * z)
    local x1, y1 = sx + math.cos(a) * 60 * z, sy + math.sin(a) * 48 * z
    local x2, y2 = sx + math.cos(a) * 106 * z, sy + math.sin(a) * 84 * z
    g.setColor(col[1], col[2], col[3], alpha * 0.40)
    g.line(x1, y1, x2, y2)
  end
  g.pop()
end

local function drawAmbientSpores(world, cam)
  local g = love.graphics
  local z = cam.zoom
  local W, H = g.getDimensions()
  g.push("all")
  g.setBlendMode("add")
  -- 38 motas ambientales (luciérnagas doradas, esporas cian en el oeste, arcanas en el este)
  -- con difusión orgánica suave: sin(pi * life)^2 para aparecer y desaparecer sin cortes.
  for i = 1, 38 do
    local period = 4.6 + (i % 5) * 0.9
    local phase = ((world.time + i * 1.37) % period) / period
    local fade = math.sin(math.pi * phase)
    fade = fade * fade
    if fade > 0.02 then
      local baseX = 160 + ((i * 293) % (Level1.W - 320))
      local baseY = 160 + ((i * 197) % (Level1.H - 320))
      local wx = baseX + math.sin(world.time * 0.65 + i * 2.1) * 34
      local wy = baseY + math.cos(world.time * 0.52 + i * 1.7) * 26 - phase * 18
      local sx, sy = cam:toScreen(wx, wy)
      if sx > -30 and sx < W + 30 and sy > -30 and sy < H + 30 then
        local col
        if wx < 670 then col = { 0.30, 0.92, 0.78 }
        elseif wx > 1630 then col = { 0.72, 0.42, 1.0 }
        else col = { 1.0, 0.86, 0.44 } end
        local r = (2.2 + (i % 3) * 0.9) * z
        g.setColor(col[1], col[2], col[3], fade * 0.14)
        g.circle("fill", sx, sy, r * 4.5)
        g.setColor(col[1], col[2], col[3], fade * 0.34)
        g.circle("fill", sx, sy, r * 2.1)
        g.setColor(1, 1, 1, fade * 0.78)
        g.circle("fill", sx, sy, r * 0.65)
      end
    end
  end
  g.pop()
end

local function drawWorldEffects(world, cam)
  local g = love.graphics
  local z = cam.zoom

  -- Retículo de objetivo fijado (muestra a qué enemigo apuntan [1] Orbe y [3] Rayo Puro)
  if world.lockedTarget and not world.lockedTarget.dead then
    local t = world.lockedTarget
    local sx, sy = cam:toScreen(t.x, t.y + 4)
    local r = (t.arch.radius + 10 + math.sin(world.time * 6) * 2.5) * z
    g.push("all")
    g.setBlendMode("add")
    g.setLineWidth(math.max(1.5, 2 * z))
    g.setColor(1.0, 0.88, 0.42, 0.72)
    g.ellipse("line", sx, sy, r, r * 0.62)
    g.pop()
  end

  -- Telegrafías de ataque enemigo
  g.push("all")
  g.setBlendMode("add")
  for _, e in ipairs(world.enemies) do
    if not e.dead and e.state == "windup" then
      local sx, sy = cam:toScreen(e.x, e.y)
      local r = (e.arch.style == "boss_slam" and 148 or (e.arch.range * 0.75)) * z
      local a = 0.25 + math.sin(world.time * 24) * 0.12
      local c = e.boss and { 0.30, 0.90, 1.0 } or { 1.0, 0.32, 0.28 }
      g.setColor(c[1], c[2], c[3], a)
      g.ellipse("fill", sx, sy, r, r * 0.78)
      g.setLineWidth(2)
      g.setColor(c[1], c[2], c[3], 0.85)
      g.ellipse("line", sx, sy, r, r * 0.78)
    end
  end

  -- Escudo / Barrera Radiante ajustada al cuerpo completo del jugador (pies a capucha)
  if world.dashTimer > 0 or (world.buffTimer or 0) > 0 then
    local px, py = cam:toScreen(world.feetX, world.feetY - 32)
    local frames = lanternVfx.barrier
    local idx = world.dashTimer > 0 and 3 or (2 + math.floor(world.time * 5) % 3)
    local img = frames[idx]
    local a = world.dashTimer > 0 and 0.88 or 0.42
    local sc = 0.46 * z
    g.setColor(1.0, 0.92, 0.65, a)
    g.draw(img, px, py, 0, sc, sc, img:getWidth() * 0.5, img:getHeight() * 0.54)
  end

  -- Ondas expansivas (Nova Luz usa VFX real Lumen Flash; golpes enemigos usan onda cian)
  for _, wv in ipairs(world.waves) do
    local sx, sy = cam:toScreen(wv.x, wv.y)
    local t = math.max(0, wv.life / wv.maxLife)
    local isGolden = wv.color[1] > 0.85 and wv.color[2] > 0.65
    if isGolden and lanternVfx.flash then
      local prog = 1 - t
      local idx = math.min(6, 2 + math.floor(prog * 5))
      local img = lanternVfx.flash[idx]
      local sc = ((wv.maxRadius * 2.1) / math.max(1, img:getWidth())) * z
      g.setColor(1, 1, 1, math.min(1, t * 1.4))
      g.draw(img, sx, sy, 0, sc, sc, img:getWidth() * 0.5, img:getHeight() * 0.5)
    else
      g.setColor(wv.color[1], wv.color[2], wv.color[3], t * 0.22)
      g.ellipse("fill", sx, sy, wv.radius * z, wv.radius * 0.80 * z)
      g.setLineWidth(math.max(2, 5 * t * z))
      g.setColor(wv.color[1], wv.color[2], wv.color[3], t * 0.95)
      g.ellipse("line", sx, sy, wv.radius * z, wv.radius * 0.80 * z)
    end
  end

  -- Rayos Purificadores (VFX direccional real rotado exactamente hacia el enemigo/objetivo)
  for _, bm in ipairs(world.beams) do
    local x1, y1 = cam:toScreen(bm.x1, bm.y1)
    local x2, y2 = cam:toScreen(bm.x2, bm.y2)
    local dx, dy = x2 - x1, y2 - y1
    local dist = math.max(1, math.sqrt(dx * dx + dy * dy))
    local ang = math.atan2(dy, dx)
    local t = math.max(0, bm.life / bm.maxLife)
    local prog = 1 - t
    local idx = math.min(5, 2 + math.floor(prog * 4))
    local img = lanternVfx.beam[idx]
    local sx = dist / math.max(1, img:getWidth())
    local sy = (0.38 + 0.14 * t) * z
    g.setColor(bm.color[1], bm.color[2], bm.color[3], math.min(1, t * 1.5))
    g.draw(img, x1, y1, ang, sx, sy, 4, img:getHeight() * 0.5)
  end

  -- Proyectiles (Orbe Solar usa VFX direccional rotado hacia su velocidad; enemigos usan halo)
  for _, p in ipairs(world.projectiles) do
    local sx, sy = cam:toScreen(p.x, p.y)
    if p.fromPlayer and lanternVfx.orb then
      local ang = math.atan2(p.vy, p.vx)
      local idx = 2 + math.floor(world.time * 14) % 3
      local img = lanternVfx.orb[idx]
      local sc = 0.24 * z
      g.setColor(1, 1, 1, 0.96)
      g.draw(img, sx, sy, ang, sc, sc, img:getWidth() * 0.72, img:getHeight() * 0.5)
    else
      local r = p.radius * z
      g.setColor(p.color[1], p.color[2], p.color[3], 0.35)
      g.circle("fill", sx, sy, r * 1.9)
      g.setColor(p.color[1], p.color[2], p.color[3], 0.95)
      g.circle("fill", sx, sy, r)
      g.setColor(1, 1, 1, 0.92)
      g.circle("fill", sx, sy, r * 0.45)
    end
  end

  -- Botín pintado a mano (pociones de salud / orbes y cristales de XP y Luz)
  for _, pk in ipairs(world.pickups or {}) do
    local bob = math.sin(world.time * 5 + pk.x) * 3.5
    local sx, sy = cam:toScreen(pk.x, pk.y - 12 + bob)
    g.setColor(pk.color[1], pk.color[2], pk.color[3], 0.28)
    g.circle("fill", sx, sy, 15 * z)
    local img = pickupSprites and (pk.kind == "heal" and pickupSprites.heal or (pk.kind == "xp" and pickupSprites.xp or pickupSprites.energy))
    if img then
      g.setBlendMode("alpha")
      local iw, ih = img:getDimensions()
      local sc = (28 / math.max(iw, ih)) * z
      g.setColor(1, 1, 1, 0.98)
      g.draw(img, sx, sy, 0, sc, sc, iw * 0.5, ih * 0.5)
      g.setBlendMode("add")
    else
      g.setColor(pk.color[1], pk.color[2], pk.color[3], 0.95)
      g.circle("fill", sx, sy, 6.5 * z)
    end
  end

  -- Partículas
  for _, pt in ipairs(world.particles) do
    local sx, sy = cam:toScreen(pt.x, pt.y)
    local t = math.max(0, pt.life / pt.maxLife)
    g.setColor(pt.color[1], pt.color[2], pt.color[3], t)
    g.circle("fill", sx, sy, pt.size * t * z)
  end
  g.pop()

  -- Barras de vida de enemigos normales heridos
  for _, e in ipairs(world.enemies) do
    if not e.dead and not e.boss and e.hp < e.maxHp then
      local sx, sy = cam:toScreen(e.x, e.y - e.arch.pivot - 24)
      local bw, bh = 44 * z, 5 * z
      g.setColor(0.05, 0.06, 0.09, 0.82)
      g.rectangle("fill", sx - bw * 0.5, sy, bw, bh, 2, 2)
      g.setColor(0.95, 0.32, 0.28, 0.95)
      g.rectangle("fill", sx - bw * 0.5 + 1, sy + 1, (bw - 2) * (e.hp / e.maxHp), math.max(1, bh - 2), 1, 1)
    end
  end

  -- Prompt diegético flotante sobre el interactuable más cercano ([F] ...)
  if world.nearestPrompt and not world.dialogue and not world.gameOver and not world.victory then
    local np = world.nearestPrompt
    local sx, sy = cam:toScreen(np.x, np.y - 54)
    g.setFont(fontSmall)
    local tw = fontSmall:getWidth(np.prompt) + 22
    g.setColor(0.03, 0.045, 0.09, 0.86)
    g.rectangle("fill", sx - tw * 0.5, sy - 14, tw, 24, 6, 6)
    g.setColor(1.0, 0.86, 0.42, 0.88)
    g.setLineWidth(1.2)
    g.rectangle("line", sx - tw * 0.5, sy - 14, tw, 24, 6, 6)
    g.printf(np.prompt, sx - tw * 0.5, sy - 9, tw, "center")
  end

  -- Números de daño flotantes
  g.setFont(fontBody)
  for _, pop in ipairs(world.popups) do
    local sx, sy = cam:toScreen(pop.x, pop.y)
    local a = math.min(1, pop.life / 0.25)
    g.setColor(0, 0, 0, 0.7 * a)
    g.print(pop.text, sx - 12 + 1, sy + 1)
    g.setColor(pop.color[1], pop.color[2], pop.color[3], a)
    g.print(pop.text, sx - 12, sy)
  end
  g.setColor(1, 1, 1, 1)
end

local function drawShrineCompass(world, W, H)
  local g = love.graphics
  local cx, cy = W * 0.5, H * 0.5
  for _, s in ipairs(world.shrines) do
    if not s.active then
      local sx, sy = world.camera:toScreen(s.x, s.y)
      if sx < 24 or sx > W - 24 or sy < 24 or sy > H - 24 then
        local ang = math.atan2(sy - cy, sx - cx)
        local rx = math.max(36, math.min(W - 36, cx + math.cos(ang) * (W * 0.44)))
        local ry = math.max(64, math.min(H - 88, cy + math.sin(ang) * (H * 0.42)))
        g.setColor(s.color[1], s.color[2], s.color[3], 0.85)
        g.circle("fill", rx, ry, 6)
        g.setColor(1, 1, 1, 0.9)
        g.circle("line", rx, ry, 9)
      end
    end
  end
end

local function drawGameHud(world, W, H)
  local g = love.graphics
  ensureFonts()

  -- HUD principal declarativo construido con EVOL UI Toolkit
  if not world.uiDoc then world.uiDoc = HudUI.new(world) end
  world.uiDoc:update(0)
  world.uiDoc:draw()

  -- Banner elegante de entrada de zona (con fade-in / fade-out suave)
  if world.zoneBanner and not (world.boss and world.boss.state ~= "dormant" and not world.boss.dead) then
    local zb = world.zoneBanner
    local t = zb.timer / math.max(0.01, zb.maxTimer)
    local a = math.min(1, math.min((1 - t) * 5, t * 3))
    local bw = 380
    local bx = (W - bw) * 0.5
    g.setColor(0.02, 0.035, 0.07, 0.72 * a)
    g.rectangle("fill", bx, 74, bw, 52, 10, 10)
    g.setColor(0.42, 0.80, 1.0, 0.55 * a)
    g.setLineWidth(1.2)
    g.rectangle("line", bx, 74, bw, 52, 10, 10)
    g.setFont(fontBody)
    g.setColor(1.0, 0.90, 0.56, a)
    g.printf(zb.name, bx, 81, bw, "center")
    g.setFont(fontSmall)
    g.setColor(0.76, 0.86, 0.96, 0.92 * a)
    g.printf(zb.subtitle or "", bx, 101, bw, "center")
  end

  -- Barra de Jefe (cuando el Gólem está despierto y vivo)
  if world.boss and world.boss.state ~= "dormant" and not world.boss.dead then
    local bw = 420
    local bx = (W - bw) * 0.5
    g.setColor(0.03, 0.045, 0.09, 0.84)
    g.rectangle("fill", bx - 12, 16, bw + 24, 48, 10, 10)
    g.setFont(fontBody)
    g.setColor(0.45, 0.92, 1.0)
    g.printf("GÓLEM RÚNICO DEL SANTUARIO", bx, 21, bw, "center")
    g.setColor(0.10, 0.14, 0.20, 0.95)
    g.rectangle("fill", bx, 42, bw, 13, 4, 4)
    g.setColor(0.24, 0.84, 1.0, 0.95)
    g.rectangle("fill", bx + 1, 43, (bw - 2) * (world.boss.hp / world.boss.maxHp), 11, 3, 3)
  end

  -- Pantalla de Victoria o Derrota
  if world.victory or world.gameOver then
    g.setColor(0.02, 0.03, 0.06, 0.68)
    g.rectangle("fill", 0, 0, W, H)
    local bw, bh = 460, 160
    local bx, by = (W - bw) * 0.5, (H - bh) * 0.5
    g.setColor(0.04, 0.06, 0.12, 0.94)
    g.rectangle("fill", bx, by, bw, bh, 14, 14)
    local accent = world.victory and { 1.0, 0.84, 0.36 } or { 1.0, 0.34, 0.32 }
    g.setColor(accent[1], accent[2], accent[3], 0.9)
    g.setLineWidth(2)
    g.rectangle("line", bx, by, bw, bh, 14, 14)
    g.setFont(fontTitle)
    g.printf(world.victory and "SANTUARIO PURIFICADO" or "LA LINTERNA SE HA APAGADO", bx, by + 26, bw, "center")
    g.setFont(fontBody)
    g.setColor(0.88, 0.92, 0.98)
    local msg = world.victory
      and string.format("Nivel 1 completado · %d enemigos purificados", world.kills)
      or "Pulsa R para reintentar el Nivel 1"
    g.printf(msg, bx, by + 74, bw, "center")
    g.setColor(accent[1], accent[2], accent[3], 0.95)
    g.printf("Pulsa R para volver a jugar", bx, by + 112, bw, "center")
  end
  g.setColor(1, 1, 1, 1)
end

-- Capa de mundo (se dibuja ANTES de la niebla volumétrica para que agua, runas y efectos queden inmersos)
function Overlay.drawWorldLayer(world)
  local W, H = love.graphics.getDimensions()
  ensureFonts()
  if world.sdfJfa then world.sdfJfa:drawAO(W, H, 0.038, 0.28) end
  drawWetPuddles(world, world.camera)
  drawLightConduits(world, world.camera)
  drawRunicCircle(world, world.camera)
  drawPortalVortex(world, world.camera)
  if world.effek then world.effek:draw(world.camera) end
  drawAmbientSpores(world, world.camera)
  drawWorldEffects(world, world.camera)
end

-- Capa de interfaz (se dibuja SIEMPRE encima de la niebla y la atmósfera)
function Overlay.drawHudLayer(world)
  local W, H = love.graphics.getDimensions()
  ensureFonts()
  drawShrineCompass(world, W, H)
  drawGameHud(world, W, H)
end

function Overlay.draw(world)
  Overlay.drawWorldLayer(world)
  Overlay.drawHudLayer(world)
end

return Overlay
