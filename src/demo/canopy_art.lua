local Layout = require("src.engine.sprite_layout")
local Animator = require("src.engine.animator")

local Art = {}
Art.__index = Art

local ROOT = "assets/examples/sprites/"
local PROPS = { tree = { 71, 108, 139 }, rock = { 68, 43, 26 }, flower = { 65, 20, 24 } }
local WHITE = { 0.94, 0.97, 0.95 }
local MINT = { 0.48, 0.96, 0.73 }
local GOLD = { 1, 0.77, 0.32 }

local function asset(group, index, options)
  return Layout.load((ROOT .. "%s/sprite_%03d.png"):format(group, index), options)
end

local function sequence(indices, duration, width, height)
  local clip = { loop = true }
  local maxWidth, maxHeight = 0, 0
  for _, index in ipairs(indices) do
    local sprite = asset("animated-objects", index)
    local bounds = sprite.bounds
    maxWidth, maxHeight = math.max(maxWidth, bounds.w), math.max(maxHeight, bounds.h)
    clip[#clip + 1] = {
      asset = sprite, duration = duration, pivotX = bounds.x + 4,
    }
  end
  local scale = math.min(width / maxWidth, height / maxHeight)
  for _, frame in ipairs(clip) do frame.scale = scale end
  return Animator.new({ initial = "idle", clips = { idle = clip } })
end

function Art.new(map)
  local self = setmetatable({ strips = {}, props = {}, time = 0 }, Art)
  local analyze = { analyzeSeams = true }
  local grass = asset("tiles-and-props", 1, analyze)
  local dirt = asset("tiles-and-props", 10, analyze)
  local stones = asset("tiles-and-props", 24, analyze)
  local caps = { startPixels = 12, endPixels = 12 }
  local grassStyle = Layout.stripStyle(grass, "x", caps)
  local dirtStyle = Layout.stripStyle(dirt, "x")
  local stoneStyle = Layout.stripStyle(stones, "x", caps)
  local ground = {}
  for _, block in ipairs(map.terrain) do
    ground[#ground + 1] = { x = block.x, y = block.y, w = block.w, h = block.h, style = block.kind }
  end
  for _, block in ipairs(Layout.mergeHorizontal(ground)) do
    local strips = {}
    if block.style == "ground" then
      local thickness = math.min(41, block.h)
      for dy = thickness - 5, block.h - 1, 39 do
        strips[#strips + 1] = { dy = dy, strip = Layout.planStrip(dirtStyle, block.w, math.min(39, block.h - dy)) }
      end
      strips[#strips + 1] = { dy = 0, strip = Layout.planStrip(grassStyle, block.w, thickness) }
    else
      strips[1] = { dy = 0, strip = Layout.planStrip(stoneStyle, block.w, block.h) }
    end
    self.strips[#self.strips + 1] = { x = block.x, y = block.y, w = block.w, strips = strips }
  end
  self.background = love.graphics.newImage(ROOT .. "backgrounds/sprite_003.png")
  self.background:setFilter("linear", "linear")
  self.cloud = asset("environment", 3)
  self.lift = asset("tiles-and-props", 33)
  self.crate = asset("tiles-and-props", 59)
  self.crateBreak = {}
  for _, frame in ipairs({ 2, 3, 4, 6 }) do
    self.crateBreak[#self.crateBreak + 1] = asset("animated-objects", frame)
  end
  self.seal = asset("animated-objects", 75)
  self.flag = sequence({ 28, 29, 30, 31, 32, 33 }, 0.12, 31, 47)
  self.fonts = { label = love.graphics.newFont(12), body = love.graphics.newFont(15),
    title = love.graphics.newFont(26), finish = love.graphics.newFont(36) }
  for kind, spec in pairs(PROPS) do self.props[kind] = asset("tiles-and-props", spec[1]) end
  return self
end

function Art:update(dt)
  self.time = self.time + dt
  self.flag:update(dt)
end

local function sprite(assetData, x, feet, w, h)
  Layout.drawFit(assetData, x - w / 2, feet - h, w, h)
end

function Art:drawBackground(camera, w, h)
  local g = love.graphics
  local scale = h / self.background:getHeight()
  g.setColor(0.86, 0.96, 0.99)
  local scroll = math.min(self.background:getWidth() * scale - w, (camera.x - w / 2) * 0.31)
  g.draw(self.background, -scroll, 0, 0, scale, scale)
  g.setColor(0.9, 0.99, 1, 0.57)
  for i = 0, 3 do
    local drift = (i * 324 - camera.x * 0.18 + self.time * 6) % (w + 290)
    sprite(self.cloud, drift - 115, 145 + (i % 3) * 44, 237, 74)
  end
  g.setColor(0.055, 0.19, 0.23, 0.14)
  g.rectangle("fill", 0, 0, w, h)
end

local function glow(x, y, radius, color)
  local g = love.graphics
  for i = 4, 1, -1 do
    g.setColor(color[1], color[2], color[3], 0.05 + (4 - i) * 0.033)
    g.circle("fill", x, y, radius * i / 4)
  end
end

function Art:drawWorld(level, halfW, halfH)
  local g, map = love.graphics, level.map
  local visible = level.camera:getVisibleBounds(100)
  local right = visible.x + visible.w
  for _, prop in ipairs(map.props) do
    if prop.x >= visible.x and prop.x <= right then
      local spec = PROPS[prop.kind]
      if spec then
        local tint = prop.kind == "tree" and 0.78 or 0.94
        g.setColor(tint, tint, tint)
        sprite(self.props[prop.kind], prop.x, prop.y + 2, spec[2], spec[3])
      else
        glow(prop.x, prop.y - 22, 38, GOLD)
        g.setColor(1, 1, 1)
        level.animations.torch:draw(prop.x, prop.y)
      end
    end
  end
  for _, block in ipairs(self.strips) do
    if block.x + block.w >= visible.x and block.x <= right then
      for _, row in ipairs(block.strips) do Layout.drawStrip(row.strip, block.x, block.y + row.dy) end
      if level.showSeams then
        local top = block.strips[#block.strips]
        Layout.drawSeams(top.strip, block.x, block.y + top.dy)
      end
    end
  end
  level.vfx:draw("ground")
  if level.lift then
    local lx, ly = level.lift:getPosition()
    g.setColor(0.16, 0.26, 0.26, 0.75)
    g.setLineWidth(2)
    g.line(lx, map.lift.minX - 28, lx, map.lift.y + 22)
    g.setColor(1, 1, 1)
    sprite(self.lift, lx, ly + map.lift.h / 2, map.lift.w, map.lift.h + 8)
  end

  for _, checkpoint in ipairs(map.checkpoints) do
    local active = level.checkpoint and level.checkpoint.x >= checkpoint.x
    if active then glow(checkpoint.x, checkpoint.y - 32, 43, MINT) end
    g.setColor(active and 1 or 0.77, active and 1 or 0.78, active and 1 or 0.83)
    self.flag:draw(checkpoint.x, checkpoint.y)
  end
  for index, seal in ipairs(map.seals) do
    if not seal.taken then
      local y = seal.y + math.sin(self.time * 4 + index) * 5
      glow(seal.x, y, 35, GOLD)
      g.setColor(1, 1, 1)
      sprite(self.seal, seal.x, y + 15, 30, 30)
    end
  end

  for _, crate in ipairs(map.crates) do
    local shield = crate.preset.reward == "shield"
    local powerColor = shield and MINT or { 0.53, 0.78, 1 }
    if not crate.broken then
      g.setColor(1, 1, 1)
      sprite(self.crate, crate.x, crate.y, crate.w, crate.h)
      g.setColor(unpack(powerColor))
      g.circle("fill", crate.x, crate.y - crate.h / 2, 4)
    elseif crate.breakTime < 0.3 then
      local frame = math.min(#self.crateBreak, 1 + math.floor(crate.breakTime * 14))
      g.setColor(1, 1, 1)
      sprite(self.crateBreak[frame], crate.x, crate.y, crate.w + 14, crate.h + 8)
    end
    if crate.broken and crate.breakTime >= 0.12 and not crate.taken then
      local y = crate.y - 22 + math.sin(self.time * 4) * 3
      glow(crate.x, y, 27, powerColor)
      g.setColor(unpack(powerColor))
      if shield then
        g.polygon("fill", crate.x - 7, y - 7, crate.x + 7, y - 7, crate.x + 5, y + 3, crate.x, y + 8, crate.x - 5, y + 3)
      else
        g.polygon("fill", crate.x, y - 9, crate.x + 8, y + 1, crate.x, y + 7, crate.x - 8, y + 1)
      end
    end
  end

  local portal = map.portal
  if level.portalOpen then glow(portal.x, portal.y - 35, 57, GOLD) end
  g.setColor(1, 1, 1)
  level.animations.portal:draw(portal.x, portal.y + 3, 1.65)
  for _, enemy in ipairs(level.guards.agents) do
    if not enemy.dead then
      if enemy.hitTime > 0 then g.setColor(1, 0.59, 0.43) else g.setColor(1, 1, 1) end
      enemy.animation:draw(enemy.x, enemy.y, 1, enemy.direction)
      if enemy.hitTime > 0 and enemy.config.health > 1 then
        g.setColor(0.10, 0.15, 0.16, 0.9)
        g.rectangle("fill", enemy.x - 12, enemy.y - enemy.config.height - 8, 24, 4)
        g.setColor(unpack(GOLD))
        g.rectangle("fill", enemy.x - 12, enemy.y - enemy.config.height - 8,
          24 * enemy.health / enemy.config.health, 4)
      end
      if enemy.state == "windup" then
        glow(enemy.x, enemy.y - enemy.config.height, 28, GOLD)
        g.setColor(unpack(GOLD))
        g.setFont(self.fonts.body)
        g.printf("!", enemy.x - 12, enemy.y - enemy.config.height - 22, 24, "center")
      end
      if level.debug then
        g.setColor(1, 0.47, 0.32)
        g.rectangle("line", enemy.x - enemy.config.width * 0.39, enemy.y - enemy.config.height,
          enemy.config.width * 0.78, enemy.config.height)
      end
    end
  end
  local x, y = level.player:getPosition()
  if level.shield then
    g.setColor(0.48, 0.96, 0.73, 0.23)
    g.ellipse("fill", x, y, 21, 28)
    g.setColor(0.48, 0.96, 0.73, 0.85)
    g.ellipse("line", x, y, 21, 28)
  end
  if level.invulnerable <= 0 or math.floor(self.time * 16) % 2 == 0 then
    g.setColor(1, 1, 1)
    level.animations.player:draw(x, y + halfH, 0.39, level.facing)
  end
  if level.attackFlash > 0 then
    local angle = level.attackFacing == 1 and 0 or math.pi
    local opacity = math.min(1, level.attackFlash * 8)
    g.setLineWidth(4)
    g.setColor(GOLD[1], GOLD[2], GOLD[3], opacity)
    g.arc("line", "open", x, y, 52, angle - 0.58, angle + 0.58)
    g.setLineWidth(1)
    g.setColor(1, 1, 1, opacity)
    g.arc("line", "open", x, y, 48, angle - 0.52, angle + 0.52)
  end
  if level.debug then
    g.setColor(unpack(MINT))
    g.rectangle("line", x - halfW, y - halfH, halfW * 2, halfH * 2)
  end
  level.vfx:draw("foreground")
  level.vfx:draw("emission")
  g.push("all")
  g.setBlendMode("add")
  for _, light in ipairs(level.vfx.lights) do
    if light.intensity > 0.01 then
      for i = 4, 1, -1 do
        love.graphics.setColor(light.color[1], light.color[2], light.color[3], 0.09 * light.intensity)
        love.graphics.circle("fill", light.x, light.y, light.radius * i / 4)
      end
    end
  end
  g.pop()
end

function Art:drawHUD(level, w, h, worldW)
  local g, fonts = love.graphics, self.fonts
  g.setColor(0.055, 0.14, 0.17, 0.94)
  g.rectangle("fill", 24, 22, 308, 83, 13, 13)
  g.rectangle("fill", w - 225, 22, 201, 60, 13, 13)
  g.setColor(unpack(MINT))
  g.setFont(fonts.label)
  g.print("EXPEDICIÓN  /  EVOL Engine", 41, 32)
  g.setColor(unpack(WHITE))
  g.setFont(fonts.title)
  g.print("Ruinas del Dosel", 39, 49)
  g.setFont(fonts.label)
  local px = level.player:getX()
  local section = px < 496 and "Mirador" or px < 975 and "Sendero de los guardianes"
    or px < 2000 and "Ascenso" or px < 2395 and "Santuario" or "Puerta del dosel"
  if level.opts.canopyDraft then section = "Partida de prueba · F5/F6: volver al editor"
  elseif level.opts.canopyMap then section = "Nivel personalizado" end
  g.print(section, 42, 82)
  for i = 1, 3 do
    if i <= level.health then g.setColor(unpack(MINT)) else g.setColor(0.27, 0.37, 0.39) end
    g.circle("fill", w - 207 + 17 * (i - 1), 44, 5)
  end
  g.setFont(fonts.body)
  g.setColor(unpack(GOLD))
  g.printf(("Sellos  %d / %d"):format(level.seals, #level.map.seals), w - 158, 34, 119, "right")
  g.setFont(fonts.label)
  g.setColor(unpack(WHITE))
  g.printf(level.portalOpen and "Portal abierto" or "Reúne todos los sellos",
    w - 218, 59, 179, "right")
  g.setColor(0.055, 0.14, 0.17, 0.93)
  g.rectangle("fill", 24, h - 55, w - 48, 36, 10, 10)
  g.setColor(unpack(WHITE))
  g.print("← / → mover    ↑ / Espacio saltar    X atacar    R reiniciar", 39, h - 44)
  if not level.opts.canopyDraft then g.print("F6: editor", w - 105, h - 44) end
  local start, length = 335, 330
  g.setColor(0.27, 0.39, 0.42)
  g.rectangle("fill", start, h - 37, length, 2)
  g.setColor(unpack(MINT))
  for _, point in ipairs(level.map.checkpoints) do
    g.circle(level.checkpoint and level.checkpoint.x >= point.x and "fill" or "line",
      start + length * point.x / worldW, h - 36, 4)
  end
  g.circle("fill", start + length * math.max(0, math.min(1, px / worldW)), h - 36, 5)
  g.setColor(unpack(WHITE))
  g.printf("F2  IA: " .. level.guards.mode, w - 180, h - 44, 139, "right")
  local powers = {}
  if level.shield then powers[#powers + 1] = "Escudo" end
  if level.wingTime > 0 then powers[#powers + 1] = "Doble salto " .. math.ceil(level.wingTime) .. " s" end
  if #powers > 0 then
    g.setColor(0.055, 0.14, 0.17, 0.94)
    g.rectangle("fill", w - 225, 88, 201, 26, 7, 7)
    g.setColor(unpack(MINT))
    g.printf(table.concat(powers, "  ·  "), w - 221, 94, 193, "center")
  end
  if level.debug then
    local ai = level.guards
    g.setColor(0.055, 0.14, 0.17, 0.93)
    g.rectangle("fill", 24, 114, 308, 27, 7, 7)
    g.setColor(unpack(MINT))
    g.print(("IA: %d inferencias  /  %.03f ms de media"):format(ai.calls, ai.elapsed * 1000 / math.max(ai.calls, 1)), 40, 121)
  end
  if level.won then
    g.setColor(0.028, 0.075, 0.09, 0.72)
    g.rectangle("fill", 0, 0, w, h)
    g.setColor(0.05, 0.15, 0.17, 0.98)
    g.rectangle("fill", w / 2 - 235, h / 2 - 98, 470, 196, 16, 16)
    g.setColor(unpack(MINT))
    g.printf("EXPEDICIÓN COMPLETADA", 0, h / 2 - 68, w, "center")
    g.setFont(fonts.finish)
    g.setColor(unpack(WHITE))
    g.printf("Portal restaurado", 0, h / 2 - 45, w, "center")
    g.setFont(fonts.body)
    g.printf(("%d sellos   ·   %d reapariciones   ·   %.1f s"):format(level.seals, level.deaths, level.elapsed),
      0, h / 2 + 11, w, "center")
    g.setFont(fonts.label)
    g.printf("R  volver a jugar     Esc  salir", 0, h / 2 + 53, w, "center")
  end
end

function Art:draw(level, w, h, worldW, halfW, halfH)
  local g = love.graphics
  local scale = math.min(level.width / w, level.height / h)
  g.clear(0.028, 0.07, 0.085)
  g.push("all")
  g.origin()
  g.translate((level.width - w * scale) / 2, (level.height - h * scale) / 2)
  g.scale(scale)
  g.intersectScissor((level.width - w * scale) / 2, (level.height - h * scale) / 2, w * scale, h * scale)
  self:drawBackground(level.camera, w, h)
  level.camera:attach()
  self:drawWorld(level, halfW, halfH)
  local visible = level.camera:getVisibleBounds()
  level.mist:each(visible.x, visible.x + visible.w, function(x, y, radius)
    g.setColor(0.52, 0.76, 0.76, 0.075)
    g.circle("fill", x, y, radius)
    g.setColor(0.78, 0.90, 0.86, 0.095)
    g.circle("fill", x, y - radius * 0.13, radius * 0.75)
  end)
  level.camera:detach()
  if level.environment then
    g.setColor(0.08, 0.12, 0.24, (1 - level.environment:ambient()) * 0.48)
    g.rectangle("fill", 0, 0, w, h)
  end
  level.weather:draw(level.environment, level.weatherLayer)
  if level.opts.hud ~= false then self:drawHUD(level, w, h, worldW) end
  g.pop()
end

return Art
