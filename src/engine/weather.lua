local evol = require("src.engine.evol")
local Effects = require("src.engine.ambient_effects")
local Profile = require("src.engine.weather_profile")
local Environment = require("src.engine.environment")
local Weather = {}
Weather.__index = Weather

local ORDER = Profile.order
local KEYS = { "niebla", "hojas", "nieve", "lluvia", "rayo", "noche", "luciernagas" }
local STEP = 1 / 120

function Weather.new(surfaces, lights, profile)
  profile = profile or {}
  local self = setmetatable({
    effects = {}, active = { luciernagas = not profile.clear }, surfaces = surfaces, lights = lights,
    visibleSurfaces = {}, visibleLights = {}, accumulator = 0, wind = profile.wind or 42,
  }, Weather)
  local settings = {
    hojas = { cantidad = 24 }, niebla = { cantidad = 9, altura = 410, color = { 0.39, 0.53, 0.57 } },
    nieve = { cantidad = 110, sinSuelo = true }, lluvia = { cantidad = 155 },
    noche = { oscuridad = 0.32 }, luciernagas = { cantidad = 15, arriba = 235, abajo = 495 },
    rayo = { minimo = 9, maximo = 18, destello = 0.055 },
  }
  for _, name in ipairs(ORDER) do
    local options = settings[name]
    if profile[name] ~= nil then
      options[Profile.parameters[name][1]] = profile[name]
      self.active[name] = profile[name] > 0
    end
    options.suelo = 560
    options.plataformas = self.visibleSurfaces
    options.luces = self.visibleLights
    self.effects[name] = Effects[name](options)
  end
  self.surfacePool, self.lightPool = {}, {}
  for i = 1, #surfaces do self.surfacePool[i] = {} end
  for i = 1, #lights do self.lightPool[i] = {} end
  return self
end

function Weather:toggle(key)
  local name = KEYS[tonumber(key) or 0]
  if not name then return end
  self.active[name] = not self.active[name]
  return name, self.active[name]
end

function Weather:update(dt, camera, environment)
  local visible = camera:getVisibleBounds()
  for i = #self.visibleSurfaces, 1, -1 do self.visibleSurfaces[i] = nil end
  for _, source in ipairs(self.surfaces) do
    if source.x + source.w >= visible.x and source.x <= visible.x + visible.w then
      local index = #self.visibleSurfaces + 1
      local surface = self.surfacePool[index]
      surface.x, surface.y, surface.w = source.x - visible.x, source.y, source.w
      self.visibleSurfaces[index] = surface
    end
  end
  for i = #self.visibleLights, 1, -1 do self.visibleLights[i] = nil end
  for _, source in ipairs(self.lights) do
    if source.x >= visible.x and source.x <= visible.x + visible.w then
      local index = #self.visibleLights + 1
      local light = self.lightPool[index]
      light.x, light.y = source.x - visible.x, source.y
      self.visibleLights[index] = light
    end
  end
  self.accumulator = self.accumulator + math.min(dt, 0.2)
  while self.accumulator + 1e-10 >= STEP do
    for _, name in ipairs(ORDER) do
      local weight = environment and environment.weights[name]
      if (weight and weight > 0) or (weight == nil and self.active[name]) then
        self.effects[name]:update(STEP, environment and environment.wind or self.wind)
      end
    end
    self.accumulator = math.max(0, self.accumulator - STEP)
  end
end

function Weather:draw(environment, layer)
  local g = evol.graphics
  g.push("all")
  for _, name in ipairs(ORDER) do
    local weight = environment and environment.weights[name]
    if weight == nil then weight = self.active[name] and 1 or 0 end
    if weight > 0 then
      if layer then Environment.composite(layer, weight, function() self.effects[name]:draw(g) end)
      else self.effects[name]:draw(g) end
    end
  end
  g.pop()
end

return Weather
