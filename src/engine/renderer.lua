-- Renderizador del mundo: culling -> agrupación por capa/material -> SpriteBatch
-- en las tres pasadas del G-buffer -> luces visibles -> escena lineal HDR ->
-- posproceso (bloom, distorsión y pase final) -> presentación.
local evol = require("src.engine.evol")
local Deferred = require("src.engine.deferred")
local TopDown = require("src.engine.topdown")
local Radiance = require("src.engine.radiance_cascades")

local Renderer = {}
Renderer.__index = Renderer

local VIEW_PADDING = 180
local RADIANCE_STRENGTH = 0.22

function Renderer.new(width, height, opts)
  return setmetatable({
    deferred = Deferred.new(width, height, opts),
    normalShader = evol.graphics.newShader("shaders/sprite_normal.glsl"),
    emissionShader = evol.graphics.newShader("shaders/sprite_emission.glsl"),
    batches = {},
    visible = {},
    groups = {},
    visibleLights = {},
    shadowHits = {},
    shadowCandidates = {},
    stats = {
      visibleSprites = 0,
      totalSprites = 0,
      visibleLights = 0,
      totalLights = 0,
      drawCalls = 0,
      batches = 0,
      groups = 0,
    },
  }, Renderer)
end

function Renderer:resize(width, height)
  self.deferred:resize(width, height)
  if self.radiance then self.radiance:resetHistory() end
end

function Renderer:setRadiance(enabled, resolution)
  resolution = resolution or { 192, 128 }
  if enabled and (not self.radiance or self.radiance.w ~= resolution[1] or self.radiance.h ~= resolution[2]) then
    local field = Radiance.new(resolution[1], resolution[2])
    field.rebote = 0.48
    if self.radiance then self.radiance:release() end
    self.radiance = field
    self.radianceCamera = nil
  elseif not enabled and self.radiance then
    self.radiance:release()
    self.radiance = nil
    self.radianceCamera = nil
  end
end

function Renderer:release()
  self:setRadiance(false)
  self.deferred:release()
  if self.normalShader then self.normalShader:release(); self.normalShader = nil end
  if self.emissionShader then self.emissionShader:release(); self.emissionShader = nil end
end

function Renderer:renderRadiance(camera, lights, walls)
  local field = self.radiance
  local g = evol.graphics
  local vw = camera.viewportWidth or self.deferred.width
  local vh = camera.viewportHeight or self.deferred.height
  local sx, sy = field.w / vw, field.h / vh
  local previous = self.radianceCamera
  -- Reproyección del historial de rebote: el fotograma anterior se muestrea en
  -- la posición que ocupaba en pantalla, de modo que la cámara puede moverse
  -- sin reiniciar el rebote (aportado de motor_gfx).
  local curShakeX, curShakeY = camera._shakeX or 0, camera._shakeY or 0
  local reproject = { 1, 0, 0 }
  if previous then
    local zoomRatio = camera.zoom / previous.zoom
    local k = previous.zoom / camera.zoom
    local offX = (camera.x - previous.x) * previous.zoom * sx + field.w * 0.5 * (1 - k)
      + ((previous.shakeX or 0) - k * curShakeX) * sx
    local offY = (camera.y - previous.y) * previous.zoom * sy + field.h * 0.5 * (1 - k)
      + ((previous.shakeY or 0) - k * curShakeY) * sy
    if zoomRatio > 4 or zoomRatio < 0.25
      or math.abs(offX) > field.w * 1.25 or math.abs(offY) > field.h * 1.25 then
      field:resetHistory()
    else
      reproject = { k, offX, offY }
    end
  end
  self.radianceCamera = { x = camera.x, y = camera.y, zoom = camera.zoom, shakeX = curShakeX, shakeY = curShakeY }
  field:render(function() end, function()
    g.setColor(0.48, 0.45, 0.42)
    for _, wall in ipairs(walls or {}) do
      local x1, y1 = camera:toScreen(wall[1], wall[2])
      local x2, y2 = camera:toScreen(wall[3], wall[4])
      g.rectangle("fill", x1 * sx, y1 * sy, math.max(1, (x2 - x1) * sx), math.max(1, (y2 - y1) * sy))
    end
  end, function(power)
    for _, light in ipairs(lights) do
      local x, y = camera:toScreen(light.x, light.y)
      x, y = x * sx, y * sy
      local radius = math.max(1, math.min(5, light.radius * camera.zoom * math.min(sx, sy) * 0.07))
      if x + radius >= 0 and x - radius < field.w and y + radius >= 0 and y - radius < field.h then
        power(math.min(2, light.intensity or 1))
        local color = light.color or { 1, 1, 1 }
        g.setColor(color[1], color[2], color[3])
        g.circle("fill", x, y, radius)
      end
    end
  end, reproject)
  return field.luz
end

function Renderer:_getBatch(key, texture, count)
  local b = self.batches[key]
  if not b then
    b = evol.graphics.newSpriteBatch(texture, math.max(count, 16), "dynamic")
    self.batches[key] = b
  else
    b:clear()
  end
  b:setColor(1, 1, 1, 1)
  return b
end

local function addColor(batch, c, defaultAlpha)
  if c then
    batch:setColor(c[1], c[2], c[3], c[4] or defaultAlpha or 1)
  end
end

local function drawDiffuseGroups(self, groups, stats)
  for gi = 1, #groups do
    local g = groups[gi]
    local m = g.material
    local batch = self:_getBatch("d:" .. g.layer .. ":" .. m.id, m.texture, #g.entities)
    local hw, hh = m.width * 0.5, m.height * 0.5
    local entities = g.entities
    for i = 1, #entities do
      local e = entities[i]
      if e.color then
        addColor(batch, e.color, 1)
        batch:add(m.quad, e.x, e.y, e.rotation, e.scaleX or e.scale, e.scaleY or e.scale, hw, hh)
        batch:setColor(1, 1, 1, 1)
      else
        batch:add(m.quad, e.x, e.y, e.rotation, e.scaleX or e.scale, e.scaleY or e.scale, hw, hh)
      end
    end
    evol.graphics.draw(batch)
    stats.drawCalls = stats.drawCalls + 1
    stats.batches = stats.batches + 1
  end
end

local function drawContactShadows(self, visible)
  local batch = self.contactShadows
  if batch then batch:clear() end
  for _, e in ipairs(visible) do
    if e.contactShadow then
      if not batch then
        local data = evol.image.newImageData(32, 32)
        data:mapPixel(function(x, y)
          local d = math.sqrt((x - 15.5)^2 + (y - 15.5)^2) / 15.5
          return 0, 0, 0, math.min(1, math.max(0, (1 - d) * 2.8)) * 0.53
        end)
        batch = evol.graphics.newSpriteBatch(evol.graphics.newImage(data), 24, "stream")
        self.contactShadows = batch
      end
      batch:add(e.x, e.y + e.collisionOffsetY + 3, 0,
        (e.collisionHalfWidth + 7) / 16, (e.collisionHalfHeight + 5) / 16, 16, 16)
    end
  end
  if not batch or batch:getCount() == 0 then return 0 end
  evol.graphics.draw(batch)
  return 1
end

local function drawNormalGroups(self, groups, stats)
  local shader = self.normalShader
  evol.graphics.setShader(shader)
  for gi = 1, #groups do
    local g = groups[gi]
    local m = g.material
    local texture = m.normal or m.texture
    local batch = self:_getBatch("n:" .. g.layer .. ":" .. m.id, texture, #g.entities)
    local hw, hh = m.width * 0.5, m.height * 0.5
    local nq = m.normalQuad or m.quad
    shader:send("u_albedo", m.texture)
    shader:send("u_mapped", m.normal and 1 or 0)
    shader:send("u_uvScale", { texture:getWidth() / m.texture:getWidth(), texture:getHeight() / m.texture:getHeight() })
    for _, e in ipairs(g.entities) do
      batch:setColor((128 + 127 * math.cos(e.rotation)) / 255, (128 + 127 * math.sin(e.rotation)) / 255,
        0, e.color and (e.color[4] or 1) or 1)
      batch:add(nq, e.x, e.y, e.rotation, e.scaleX or e.scale, e.scaleY or e.scale, hw, hh)
    end
    evol.graphics.draw(batch)
    stats.drawCalls = stats.drawCalls + 1
    stats.batches = stats.batches + 1
  end
  evol.graphics.setShader()
end

local function drawOwnerGroups(self, groups, stats)
  for _, group in ipairs(groups) do
    local m = group.material
    local batch = self:_getBatch("o:" .. group.layer .. ":" .. m.id, m.texture, #group.entities)
    local hw, hh = m.width * 0.5, m.height * 0.5
    for _, e in ipairs(group.entities) do
      local id = e.id
      batch:setColor(id % 256 / 255, math.floor(id / 256) % 256 / 255, math.floor(id / 65536) % 256 / 255,
        e.color and (e.color[4] or 1) or 1)
      batch:add(m.quad, e.x, e.y, e.rotation, e.scaleX or e.scale, e.scaleY or e.scale, hw, hh)
    end
    evol.graphics.draw(batch)
    stats.drawCalls = stats.drawCalls + 1
    stats.batches = stats.batches + 1
  end
end

local function drawSortedEmission(self, groups, stats)
  local graphics, shader = evol.graphics, self.emissionShader
  for _, group in ipairs(groups) do
    local m = group.material
    if group.additive then
      graphics.setShader()
      graphics.setBlendMode("add")
    else
      graphics.setShader(shader)
      graphics.setBlendMode("alpha", "premultiplied")
    end
    local texture = m.emission or m.texture
    local quad = m.emissionQuad or m.quad
    if not group.additive then
      shader:send("u_albedo", m.texture)
      shader:send("u_emissive", m.emission and 1 or 0)
      shader:send("u_outsideAlbedo", m.emissionOutsideAlbedo and 1 or 0)
      shader:send("u_uvScale", { texture:getWidth() / m.texture:getWidth(), texture:getHeight() / m.texture:getHeight() })
    end
    local batch = self:_getBatch("e:" .. group.layer .. ":" .. m.id, texture, #group.entities)
    for _, e in ipairs(group.entities) do
      local tint = e.emissionColor
      if group.additive then
        if tint then addColor(batch, tint) end
      else
        local strength = tint and (tint[4] or 1) or 0
        local opacity = e.color and (e.color[4] or 1) or 1
        batch:setColor(tint and tint[1] * strength or 0, tint and tint[2] * strength or 0,
          tint and tint[3] * strength or 0, opacity)
      end
      if not group.additive or tint then
        batch:add(quad, e.x, e.y, e.rotation, e.scaleX or e.scale, e.scaleY or e.scale, m.width * 0.5, m.height * 0.5)
      end
    end
    if batch:getCount() > 0 then
      graphics.draw(batch)
      stats.drawCalls = stats.drawCalls + 1
      stats.batches = stats.batches + 1
    end
  end
  graphics.setShader()
  graphics.setBlendMode("add")
end

local function overlap(a, b)
  return math.abs(a.x - b.x) < a._drawHalfX + b._drawHalfX
     and math.abs(a.y - b.y) < a._drawHalfY + b._drawHalfY
end

local function groupDepthSorted(visible, groups)
  table.sort(visible, TopDown.behind)
  for _, e in ipairs(visible) do
    local w, h = e.material.width * (e.scaleX or e.scale) * 0.5, e.material.height * (e.scaleY or e.scale) * 0.5
    local c, s = math.abs(math.cos(e.rotation)), math.abs(math.sin(e.rotation))
    e._drawHalfX, e._drawHalfY = c * w + s * h, s * w + c * h
    local plane, additive = TopDown.plane(e), e.additiveEmission == true
    local target
    -- Reorder at most twelve adjacent groups, only across disjoint sprites.
    for j = #groups, math.max(1, #groups - 11), -1 do
      local candidate = groups[j]
      if candidate.layer ~= plane or candidate.additive ~= additive then break end
      if candidate.material == e.material then
        target = candidate
        break
      end
      local overlaps = false
      for _, other in ipairs(candidate.entities) do
        if overlap(e, other) then overlaps = true; break end
      end
      if overlaps then break end
    end
    if not target then
      target = { layer = plane, material = e.material, additive = additive, entities = {} }
      groups[#groups + 1] = target
    end
    target.entities[#target.entities + 1] = e
  end
end

local function groupByMaterial(visible, groups)
  local groupMap = {}
  for _, e in ipairs(visible) do
    local key = e.layer .. ":" .. e.material.id
    local group = groupMap[key]
    if not group then
      group = { layer = e.layer, material = e.material, entities = {} }
      groupMap[key] = group
      groups[#groups + 1] = group
    end
    group.entities[#group.entities + 1] = e
  end
  table.sort(groups, function(a, b)
    if a.layer ~= b.layer then return a.layer < b.layer end
    if a.material.order ~= b.material.order then return a.material.order < b.material.order end
    return a.material.id < b.material.id
  end)
end

local function addShadow(out, e, radius, height, x, y)
  if radius <= 0 then return end
  local hw, hh = e.collisionHalfWidth or radius * 0.88, e.collisionHalfHeight or radius * 0.56
  out[#out + 1] = { x - hw, y - hh, x + hw, y + hh, owner = e.id, height = height }
end

local function drawEmissionGroups(self, groups, stats)
  for gi = 1, #groups do
    local g = groups[gi]
    local m = g.material
    if m.emission then
      local entities = g.entities
      local count = 0
      for i = 1, #entities do
        if entities[i].emissionColor then count = count + 1 end
      end
      if count > 0 then
        local batch = self:_getBatch("e:" .. g.layer .. ":" .. m.id, m.emission, count)
        local hw, hh = m.width * 0.5, m.height * 0.5
        local eq = m.emissionQuad or m.quad
        for i = 1, #entities do
          local e = entities[i]
          local ec = e.emissionColor
          if ec then
            batch:setColor(ec[1], ec[2], ec[3], ec[4] or 1)
            batch:add(eq, e.x, e.y, e.rotation, e.scale, e.scale, hw, hh)
          end
        end
        batch:setColor(1, 1, 1, 1)
        evol.graphics.draw(batch)
        stats.drawCalls = stats.drawCalls + 1
        stats.batches = stats.batches + 1
      end
    end
  end
end

local function fillVisibleLights(frameLights, bounds, out)
  local n = 0
  if frameLights then
    for i = 1, #frameLights do
      local l = frameLights[i]
      local nx = math.max(bounds.x, math.min(l.x, bounds.x + bounds.w))
      local ny = math.max(bounds.y, math.min(l.y, bounds.y + bounds.h))
      local dx, dy = l.x - nx, l.y - ny
      if dx * dx + dy * dy <= l.radius * l.radius then
        n = n + 1
        out[n] = l
      end
    end
  end
  for i = n + 1, #out do out[i] = nil end
  return n
end

--- Renderiza un frame completo.
-- frame = {
--   ambient = {r,g,b}, exposure, emissionIntensity, vignette, grain, aberration,
--   bloom, bloomLevels, bloomThreshold, bloomSoftness, lut, lutMix, distortion,
--   time, debugMode, floor = { material, quad, x, y, color }, lights = { ... }
-- }
function Renderer:render(scene, camera, frame)
  frame = frame or {}
  local stats = self.stats
  stats.drawCalls = 0
  stats.batches = 0
  local cpu = stats.cpuMs or {}
  stats.cpuMs = cpu
  local now = evol.timer.getTime
  local started = now()

  local bounds = camera:getVisibleBounds(VIEW_PADDING)
  local visible = scene:collectVisible(bounds, self.visible)
  stats.visibleSprites = #visible
  stats.totalSprites = scene:getEntityCount()

  -- Agrupar por capa y material.
  local groups = self.groups
  for i = #groups, 1, -1 do groups[i] = nil end
  if frame.depthSorted then
    for _, wall in ipairs(frame.wallSprites or {}) do
      if wall.x + wall.boundRadius >= bounds.x and wall.x - wall.boundRadius <= bounds.x + bounds.w
        and wall.y + wall.boundRadius >= bounds.y and wall.y - wall.boundRadius <= bounds.y + bounds.h then
        visible[#visible + 1] = wall
      end
    end
    groupDepthSorted(visible, groups)
  else
    groupByMaterial(visible, groups)
  end
  stats.groups = #groups
  cpu.scene = (now() - started) * 1000

  local floor = frame.floor
  local selfRef = self

  local function drawDiffuse()
    if frame.terrainSplat then
      frame.terrainSplat:drawAlbedo()
      stats.drawCalls = stats.drawCalls + 1
    end
    if floor then
      local col = floor.color or { 1, 1, 1, 1 }
      evol.graphics.setColor(col[1], col[2], col[3], col[4] or 1)
      evol.graphics.draw(floor.material.texture, floor.quad, floor.x or 0, floor.y or 0)
      evol.graphics.setColor(1, 1, 1, 1)
      stats.drawCalls = stats.drawCalls + 1
    end
    if frame.vfx then stats.drawCalls = stats.drawCalls + frame.vfx:draw("ground") end
    stats.drawCalls = stats.drawCalls + drawContactShadows(selfRef, visible)
    drawDiffuseGroups(selfRef, groups, stats)
    if frame.walls and not frame.wallSprites then
      evol.graphics.setColor(0.26, 0.30, 0.38, 1)
      for _, wall in ipairs(frame.walls) do
        evol.graphics.rectangle("fill", wall[1], wall[2], wall[3] - wall[1], wall[4] - wall[2])
      end
      stats.drawCalls = stats.drawCalls + #frame.walls
      evol.graphics.setColor(1, 1, 1, 1)
    end
  end

  local function drawNormal()
    if frame.terrainSplat then
      frame.terrainSplat:drawNormal()
      stats.drawCalls = stats.drawCalls + 1
    end
    if floor and floor.material.normal then
      evol.graphics.setColor(1, 1, 1, 1)
      evol.graphics.draw(floor.material.normal, floor.quad, floor.x or 0, floor.y or 0)
      stats.drawCalls = stats.drawCalls + 1
    end
    drawNormalGroups(selfRef, groups, stats)
    if frame.walls and not frame.wallSprites then
      evol.graphics.setColor(0.5, 0.5, 1, 1)
      for _, wall in ipairs(frame.walls) do
        evol.graphics.rectangle("fill", wall[1], wall[2], wall[3] - wall[1], wall[4] - wall[2])
      end
      stats.drawCalls = stats.drawCalls + #frame.walls
      evol.graphics.setColor(1, 1, 1, 1)
    end
  end

  local function drawEmission()
    if frame.terrainSplat and frame.terrainSplat.drawEmission then
      frame.terrainSplat:drawEmission()
      stats.drawCalls = stats.drawCalls + 1
    end
    if frame.depthSorted then
      drawSortedEmission(selfRef, groups, stats)
    else
      drawEmissionGroups(selfRef, groups, stats)
    end
    if frame.vfx then
      stats.drawCalls = stats.drawCalls + frame.vfx:draw("emission")
    end
  end

  stats.particles, stats.vfxAnimations = 0, 0
  if frame.vfx then stats.particles, stats.vfxAnimations = frame.vfx:count() end
  started = now()
  self.deferred:renderGeometry(camera, drawDiffuse, drawNormal, drawEmission)
  local occludersForLight
  if frame.spriteShadows and self.deferred:renderOwners(camera, function()
    drawOwnerGroups(self, groups, stats)
    if frame.walls and not frame.wallSprites then
      evol.graphics.setShader()
      evol.graphics.setColor(0, 0, 0, 1)
      for _, wall in ipairs(frame.walls) do
        evol.graphics.rectangle("fill", wall[1], wall[2], wall[3] - wall[1], wall[4] - wall[2])
      end
      stats.drawCalls = stats.drawCalls + #frame.walls
    end
  end) then
    occludersForLight = function(light)
      local candidates = self.shadowCandidates
      for i = #candidates, 1, -1 do candidates[i] = nil end
      for _, wall in ipairs(frame.occluders or {}) do candidates[#candidates + 1] = wall end
      for _, e in ipairs(scene:queryCircle(light.x, light.y, light.radius, self.shadowHits)) do
        addShadow(candidates, e, e.collisionRadius, e.shadowHeight or e.material.height * e.scale * 0.64,
          e.x, e.y + (e.collisionOffsetY or 0))
      end
      local actor = frame.shadowActor
      if actor then addShadow(candidates, actor, actor.radius, actor.height, actor.x, actor.y) end
      return candidates
    end
  end
  cpu.geometry = (now() - started) * 1000

  -- Luces visibles (frustum culling por círculo de influencia).
  started = now()
  local cameraBounds = camera:getVisibleBounds(0)
  local visibleLights = self.visibleLights
  local lightCount = fillVisibleLights(frame.lights, cameraBounds, visibleLights)
  if frame.vfx then
    for _, light in ipairs(frame.vfx.lights) do
      local r = light.radius
      if light.x + r >= cameraBounds.x and light.x - r <= cameraBounds.x + cameraBounds.w
        and light.y + r >= cameraBounds.y and light.y - r <= cameraBounds.y + cameraBounds.h then
        lightCount = lightCount + 1
        visibleLights[lightCount] = light
      end
    end
  end
  stats.visibleLights = lightCount
  stats.totalLights = (frame.lights and #frame.lights or 0) + (frame.vfx and #frame.vfx.lights or 0)

  stats.shadowPairs, stats.omittedShadowPairs = self.deferred:renderLights(camera, visibleLights, frame.occluders, occludersForLight)
  stats.drawCalls = stats.drawCalls + lightCount
  cpu.lights = (now() - started) * 1000

  local radiance
  started = now()
  if self.radiance and (frame.debugMode or 0) == 0 then
    radiance = self:renderRadiance(camera, visibleLights, frame.occluders)
  end
  cpu.radiance = (now() - started) * 1000

  local debugMode = frame.debugMode or 0
  local composeMs = 0
  if debugMode == 0 then
    started = now()
    self.deferred:composeScene({
      ambient = frame.ambient,
      emissionIntensity = frame.emissionIntensity,
      radianceTexture = radiance,
      radianceStrength = RADIANCE_STRENGTH,
    })
    stats.drawCalls = stats.drawCalls + 1
    composeMs = (now() - started) * 1000
  end

  started = now()
  local bloom, calls = self.deferred:renderBloom(frame)
  stats.drawCalls = stats.drawCalls + (calls or 0)
  cpu.bloom = (now() - started) * 1000

  started = now()
  local distortion = debugMode == 0 and type(frame.distortion) == "function"
  if distortion then
    if self.deferred:renderDistortion(camera, frame.distortion) then
      stats.drawCalls = stats.drawCalls + 1
    else
      distortion = false
    end
  end
  self.deferred:present({
    ambient = frame.ambient,
    exposure = frame.exposure,
    emissionIntensity = frame.emissionIntensity,
    vignette = frame.vignette,
    debugMode = debugMode,
    bloom = frame.bloom,
    bloomTexture = bloom,
    radianceTexture = radiance,
    radianceStrength = RADIANCE_STRENGTH,
    distortion = distortion,
    lut = frame.lut,
    lutMix = frame.lutMix,
    grain = frame.grain,
    aberration = frame.aberration,
    dof = frame.dof,
    time = frame.time,
  })
  stats.drawCalls = stats.drawCalls + 1
  cpu.compose = composeMs + (now() - started) * 1000
  if frame.vfx then
    camera:attach()
    stats.drawCalls = stats.drawCalls + frame.vfx:draw("foreground")
    camera:detach()
    cpu.compose = composeMs + (now() - started) * 1000
  end

  return stats
end

function Renderer:drawDepthPivots(camera, player)
  local g = evol.graphics
  local py = TopDown.depthY(player)
  g.push("all")
  for _, e in ipairs(self.visible) do
    local y = TopDown.depthY(e)
    if (e == player or e.solid or e.scaleX) and math.abs(e.x - player.x) < 225 and math.abs(y - py) < 180 then
      local sx, sy = camera:toScreen(e.x, y)
      if e == player then
        g.setColor(1, 0.78, 0.3)
      elseif y > py then
        g.setColor(0.42, 0.86, 0.93)
      else
        g.setColor(0.69, 0.76, 0.85)
      end
      g.circle("fill", sx, sy, e == player and 5 or 3)
      if e == player then g.line(sx - 34, sy, sx + 34, sy) end
      if e.collisionHalfWidth and e.collisionHalfHeight then
        local w, h = e.collisionHalfWidth * camera.zoom, e.collisionHalfHeight * camera.zoom
        g.rectangle("line", sx - w, sy - h, w * 2, h * 2)
      end
    end
  end
  g.setColor(0.03, 0.05, 0.08, 0.88)
  g.rectangle("fill", 16, 110, 340, 26, 4)
  g.setColor(1, 1, 1)
  g.print("Pivotes · amarillo: jugador · cian: delante", 24, 115)
  g.pop()
end

return Renderer
