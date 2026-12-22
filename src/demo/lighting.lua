local Lighting = {}
Lighting.__index = Lighting
local Objects = require("src.demo.art.objects")
local VFX = require("src.engine.vfx")
local TopDown = require("src.engine.topdown")
local Quality = require("src.engine.quality")
local Presets = require("src.demo.vfx_presets")

local DEFAULTS = { bloom = 0.55, shadows = 1, particles = 1 }
local FIELDS = {
  { "radius", "Radio", 24, 1200, 20 },
  { "gain", "Intensidad ×", 0, 6, 0.1 },
  { "red", "Rojo", 0, 1, 0.05 },
  { "green", "Verde", 0, 1, 0.05 },
  { "blue", "Azul", 0, 1, 0.05 },
  { "angle", "Apertura ° (0 = puntual)", 0, 180, 15 },
  { "direction", "Dirección °", 0, 360, 15 },
  { "bloom", "Bloom", 0, 2, 0.05 },
  { "shadows", "Sombras", 0, 1, 1 },
  { "particles", "Partículas", 0, 1, 1 },
}
local LIMITS = {}
for _, field in ipairs(FIELDS) do LIMITS[field[1]] = field end

local WALLS = {
  { 1330, 776, 1360, 920 },
  { 1050, 695, 1180, 719 },
  { 1550, 625, 1575, 740 },
}

local function settingPath(prefix, slot)
  return prefix .. "-" .. slot .. ".txt"
end

function Lighting.decode(contents)
  if type(contents) ~= "string" then return nil end
  local lines = contents:gmatch("[^\n]+")
  local header = lines() or ""
  local revision = tonumber(header:match("^LUMEN_LIGHTING 1 (%d+)$"))
  if not revision or revision > 1e9 then return nil end
  local values, complete = {}, false
  for line in lines do
    if complete then return nil end
    if line == "END" then
      complete = true
    else
      local name, key, value = line:match("^([%w_]+) ([%w_]+) ([%d.]+)$")
      local field = LIMITS[key]
      local global = DEFAULTS[key] ~= nil
      value = tonumber(value)
      if not field or not value or value < field[3] or value > field[4]
        or global ~= (name == "scene") or (global and key ~= "bloom" and value % 1 ~= 0) then
        return nil
      end
      values[name] = values[name] or {}
      if values[name][key] ~= nil then return nil end
      values[name][key] = value
    end
  end
  if complete then return values, revision end
end

function Lighting.new(stress, loadSaved, savePrefix)
  local self = setmetatable({
    values = {}, revision = 0, selected = 1, row = 1, lights = {}, stressLights = {},
    walls = {}, wallSprites = {}, frame = {}, effective = {},
    vfx = VFX.new(Presets.lighting, { seed = 126, maxParticles = Quality.profiles.alta.particles }),
    activeBraziers = {},
    savePrefix = savePrefix or "lighting-scene",
  }, Lighting)
  for i, wall in ipairs(WALLS) do self.walls[i] = wall end
  if stress then
    for i = 1, 32 do
      local x = 660 + (i % 8) * 145
      local y = 410 + math.floor((i - 1) / 8) * 194
      self.stressLights[i] = {
        name = "stress_" .. i, x = x, y = y, radius = 265, intensity = 0.8,
        color = { 0.65 + (i % 3) * 0.16, 0.52, 0.83 - (i % 3) * 0.16 },
        direction = i * 0.71, cone = i % 2 == 0 and math.cos(math.rad(55)) or nil,
      }
      self.walls[#self.walls + 1] = { x + 36, y + 38, x + 55, y + 103 }
    end
  end
  local wallMaterial = Objects.lowWall()
  for i, wall in ipairs(self.walls) do
    local width, depth = wall[3] - wall[1], wall[4] - wall[2]
    local rise = 13
    local id = 0xffffff - i
    wall.owner = id
    self.wallSprites[i] = TopDown.place({
      id = id, material = wallMaterial, layer = 3, rotation = 0, depthPlane = TopDown.PLANE.objects,
      boundRadius = math.sqrt(width * width + (depth + rise)^2) / 2,
      scaleX = width / wallMaterial.width, scaleY = (depth + rise) / wallMaterial.height,
    }, (wall[1] + wall[3]) / 2, wall[4], depth / 2, rise / 2)
  end
  if loadSaved then
    for slot = 0, 1 do
      local values, revision = Lighting.decode(love.filesystem.read(settingPath(self.savePrefix, slot)))
      if values and revision >= self.revision then self.values, self.revision = values, revision end
    end
  end
  return self
end

function Lighting:save()
  local nextRevision = self.revision + 1
  local rows = {}
  for name, fields in pairs(self.values) do
    for key, value in pairs(fields) do rows[#rows + 1] = ("%s %s %.6f"):format(name, key, value) end
  end
  table.sort(rows)
  table.insert(rows, 1, "LUMEN_LIGHTING 1 " .. nextRevision)
  rows[#rows + 1] = "END"
  local contents = table.concat(rows, "\n") .. "\n"
  if not Lighting.decode(contents) then return nil, "Ajustes inválidos" end
  local path = settingPath(self.savePrefix, nextRevision % 2)
  local ok, err = love.filesystem.write(path, contents)
  if not ok then return nil, err end
  self.revision = nextRevision
  return true
end

function Lighting:getValue(key, light)
  if DEFAULTS[key] ~= nil then return (self.values.scene or {})[key] or DEFAULTS[key] end
  if not light then return 0 end
  local setting = (self.values[light.name] or {})[key]
  if setting ~= nil then return setting end
  if key == "radius" then return light.radius end
  if key == "gain" then return 1 end
  if key == "red" then return light.color[1] end
  if key == "green" then return light.color[2] end
  if key == "blue" then return light.color[3] end
  if key == "angle" then return light.cone and math.deg(math.acos(light.cone)) * 2 or 0 end
  return math.deg(light.direction or 0) % 360
end

function Lighting:playFlare()
  if self:getValue("particles") == 0 then return false end
  local light = self.lights[self.selected]
  if not light or light.kind ~= "brazier" then
    light = nil
    for _, candidate in ipairs(self.lights) do
      if candidate.kind == "brazier" then light = candidate; break end
    end
  end
  if not light then return false end
  self.vfx:play("brazier_flare", light.x, light.y - 7)
  return true
end

function Lighting:keypressed(key)
  if key == "tab" then
    self.selected = self.selected % math.max(1, #self.lights) + 1
  elseif key == "space" then
    self:playFlare()
  elseif key == "up" or key == "down" then
    self.row = (self.row - 1 + (key == "down" and 1 or -1)) % #FIELDS + 1
  elseif key == "left" or key == "right" then
    local field = FIELDS[self.row]
    local id = field[1]
    local light = self.lights[self.selected]
    local name = DEFAULTS[id] ~= nil and "scene" or (light and light.name)
    if not name then return end
    local value = self:getValue(id, light) + field[5] * (key == "right" and 1 or -1)
    self.values[name] = self.values[name] or {}
    self.values[name][id] = math.max(field[3], math.min(field[4], value))
  elseif key == "backspace" then
    local light = self.lights[self.selected]
    local id = FIELDS[self.row][1]
    local name = DEFAULTS[id] ~= nil and "scene" or (light and light.name)
    if name and self.values[name] then self.values[name][id] = nil end
  end
end

function Lighting:updateVFX(lights, dt)
  if self:getValue("particles") == 0 then
    if next(self.activeBraziers) then
      self.vfx:clear()
      self.activeBraziers = {}
    end
    return
  end
  local nextBraziers = {}
  for _, light in ipairs(lights) do
    if light.kind == "brazier" then
      self.vfx:setEmitter(light.name, "brazier_embers", light.x, light.y - 7)
      nextBraziers[light.name] = true
    end
  end
  for id in pairs(self.activeBraziers) do
    if not nextBraziers[id] then self.vfx:setEmitter(id) end
  end
  self.activeBraziers = nextBraziers
  self.vfx:update(dt)
end

function Lighting:prepare(base)
  local frame = self.frame
  for k, v in pairs(base) do frame[k] = v end
  self.lights = base.lights
  self.selected = math.min(self.selected, math.max(1, #self.lights))
  local out = self.effective
  local function add(light, index)
    local l = out[index] or { color = {} }
    out[index] = l
    l.x, l.y, l.owner = light.x, light.y, light.owner
    l.specular, l.specPower, l.height = light.specular, light.specPower, light.height
    l.radius = self:getValue("radius", light)
    l.intensity = (light.intensity or 1) * self:getValue("gain", light)
    l.color[1], l.color[2], l.color[3] = self:getValue("red", light), self:getValue("green", light), self:getValue("blue", light)
    local angle = self:getValue("angle", light)
    l.cone = angle > 0 and math.cos(math.rad(angle * 0.5)) or nil
    l.direction = math.rad(self:getValue("direction", light))
  end
  for i, light in ipairs(base.lights) do add(light, i) end
  for i, light in ipairs(self.stressLights) do add(light, #base.lights + i) end
  for i = #base.lights + #self.stressLights + 1, #out do out[i] = nil end
  frame.lights = out
  frame.walls = self.walls
  frame.wallSprites = self.wallSprites
  frame.occluders = self:getValue("shadows") == 1 and self.walls or nil
  frame.spriteShadows = frame.occluders ~= nil
  frame.bloom = self:getValue("bloom")
  frame.vfx = self:getValue("particles") == 1 and self.vfx or nil
  return frame
end

function Lighting:draw(camera, stats)
  local g = love.graphics
  local light = self.lights[self.selected]
  g.push("all")
  if light then
    local x, y = camera:toScreen(light.x, light.y)
    g.setColor(1, 0.84, 0.42, 0.7)
    g.circle("line", x, y, self:getValue("radius", light) * camera.zoom)
    g.circle("line", x, y, 7)
  end
  local scale = math.min(1, (g.getHeight() - 24) / 400, (g.getWidth() - 24) / 390)
  g.scale(scale)
  local width = 390
  local x, y = (g.getWidth() - 12) / scale - width, 12 / scale
  g.setColor(0.028, 0.045, 0.07, 0.96)
  g.rectangle("fill", x, y, width, 220 + #FIELDS * 18, 8, 8)
  g.setColor(0.94, 0.96, 1)
  g.print("Inspector de iluminación", x + 14, y + 11)
  g.print("Luz: " .. (light and light.name or "ninguna"), x + 14, y + 37)
  for i, field in ipairs(FIELDS) do
    local yy = y + 63 + (i - 1) * 18
    if i == self.row then
      g.setColor(0.19, 0.32, 0.47)
      g.rectangle("fill", x + 8, yy - 1, width - 16, 18)
    end
    g.setColor(0.94, 0.96, 1)
    g.print(field[2], x + 14, yy)
    g.printf(("%.2f"):format(self:getValue(field[1], light)), x + 14, yy, width - 29, "right")
  end
  local bottom = y + 70 + #FIELDS * 18
  g.printf("Tab luz · ↑↓ parámetro · ←→ ajustar\nEspacio destello · S guardar · Retroceso restaurar\nF4 cerrar", x + 14, bottom, width - 28)
  local t = stats.cpuMs
  if t then
    g.printf(("CPU ms   Escena %.2f   Geometría %.2f\nLuces %.2f   Bloom %.2f   Composición %.2f\nSombras %d pares · %d omitidos\nPartículas %d · Texturas y canvases %.1f MiB")
      :format(t.scene, t.geometry, t.lights, t.bloom, t.compose, stats.shadowPairs, stats.omittedShadowPairs,
        stats.particles, g.getStats().texturememory / 1048576), x + 14, bottom + 59, width - 28)
  end
  g.pop()
end

return Lighting
