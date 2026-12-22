local Animator = require("src.engine.animator")
local Layout = require("src.engine.sprite_layout")
local ONNX = require("lua.ai.onnx")

local Guards = {}
Guards.__index = Guards

local TYPES = {
  beetle = { frames = { 9, 10, 11, 12 }, speed = 67, health = 2,
    reach = 93, windup = 0.30, burst = 0.27, recovery = 0.55 },
  slime = { frames = { 17, 18, 19, 20 }, speed = 51, health = 1,
    reach = 69, windup = 0.40, burst = 0.24, recovery = 0.48 },
  wasp = { frames = { 28, 29, 30, 31 }, speed = 92, health = 1,
    reach = 103, windup = 0.36, burst = 0.27, recovery = 0.62 },
}

function Guards.new(entries)
  local self = setmetatable({ agents = {}, mode = "reglas", elapsed = 0, calls = 0 }, Guards)
  if #entries > 0 then
    local bytes = love.filesystem.read("assets/platformer/canopy_guard.onnx")
    local ok, model = pcall(ONNX.load_model_from_bytes, bytes)
    if ok and model then self.model, self.mode = model, "ONNX" end
  end
  local clips = {}
  for _, entry in ipairs(entries) do
    local config = { width = entry.w, height = entry.h }
    for key, value in pairs(TYPES[entry.kind]) do config[key] = value end
    local clipKey = ("%s:%d:%d"):format(entry.kind, config.width, config.height)
    if not clips[clipKey] then
      local clip = { loop = true }
      for _, frame in ipairs(config.frames) do
        local asset = Layout.load(("assets/examples/sprites/enemies/sprite_%03d.png"):format(frame))
        clip[#clip + 1] = {
          asset = asset, duration = 0.11, scale = math.min(config.width / asset.bounds.w, config.height / asset.bounds.h),
        }
      end
      clips[clipKey] = clip
    end
    self.agents[#self.agents + 1] = {
      entry = entry, config = config, timer = 0,
      animation = Animator.new({ initial = "walk", clips = { walk = clips[clipKey] } }),
    }
  end
  self:reset()
  return self
end

function Guards:reset()
  for index, enemy in ipairs(self.agents) do
    enemy.x, enemy.y = enemy.entry.x, enemy.entry.y
    enemy.direction, enemy.alert = 1, false
    enemy.dead, enemy.timer, enemy.phase = false, index * 0.026, index
    enemy.health, enemy.hitTime = enemy.config.health, 0
    enemy.state, enemy.actionTime = "patrol", 0
    enemy.visible, enemy.memory, enemy.lastX, enemy.diveY = false, 0, enemy.x, enemy.y
    enemy.animation:reset()
  end
end

function Guards:toggle()
  if self.model then self.mode = self.mode == "ONNX" and "reglas" or "ONNX" end
end

function Guards:choose(proximity, alignment, visible)
  if self.mode == "ONNX" then
    local start = love.timer.getTime()
    local ok, result = pcall(self.model.run, self.model, { observations = { data = { proximity, alignment, visible } } })
    if ok and result then
      self.elapsed = self.elapsed + love.timer.getTime() - start
      self.calls = self.calls + 1
      local scores = result.by_name.scores.data
      return scores[2] > scores[1]
    end
    self.mode = "reglas"
  end
  return proximity * 1.6 + alignment * 0.9 + visible * 1.2 > 2.05
end

local function perceive(guards, enemy, px, py, dx, dy, physics, player, dt)
  enemy.timer = enemy.timer - dt
  enemy.memory = math.max(0, enemy.memory - dt)
  if enemy.timer <= 0 then
    enemy.timer = 0.12
    enemy.visible = false
    if math.abs(dx) < 280 and math.abs(dy) < 124 then
      local hit = physics:raycast(enemy.x, enemy.y - enemy.config.height / 2, px, py, false, player)
      enemy.visible = not hit and guards:choose(1 - math.abs(dx) / 280, 1 - math.abs(dy) / 124, 1)
      if enemy.visible then enemy.lastX, enemy.memory = px, 0.65 end
    end
  end
  enemy.alert = enemy.memory > 0
end

local function chooseMotion(enemy, dx, dy, py, dt)
  local config, entry = enemy.config, enemy.entry
  if enemy.hitTime > 0 then
    enemy.state, enemy.actionTime = "recover", config.recovery
    return 0
  end
  enemy.actionTime = math.max(0, enemy.actionTime - dt)
  if enemy.state == "windup" then
    if enemy.actionTime > 0 then return 0 end
    enemy.state, enemy.actionTime = "attack", config.burst
  elseif enemy.state == "attack" and enemy.actionTime <= 0 then
    enemy.state, enemy.actionTime = "recover", config.recovery
  end
  if enemy.state == "attack" then return config.speed * 3.25 end
  if enemy.state == "recover" and enemy.actionTime > 0 then return 0 end
  if enemy.visible and math.abs(dx) < config.reach and math.abs(dy) < (entry.kind == "wasp" and 86 or 35) then
    enemy.state, enemy.actionTime = "windup", config.windup
    enemy.direction = dx < 0 and -1 or 1
    enemy.diveY = math.min(entry.y + 85, py + 11)
    return 0
  end
  if enemy.alert and math.abs(enemy.lastX - enemy.x) > 5 then
    enemy.state = "chase"
    enemy.direction = enemy.lastX < enemy.x and -1 or 1
    return config.speed * 1.65
  end
  enemy.state = "patrol"
  if enemy.x <= entry.minX then enemy.direction = 1
  elseif enemy.x >= entry.maxX then enemy.direction = -1 end
  return config.speed
end

function Guards:update(dt, physics, player)
  local px, py = player:getPosition()
  for _, enemy in ipairs(self.agents) do
    if not enemy.dead then
      enemy.hitTime = math.max(0, enemy.hitTime - dt)
      local entry, config = enemy.entry, enemy.config
      local dx, dy = px - enemy.x, py - (enemy.y - config.height / 2)
      perceive(self, enemy, px, py, dx, dy, physics, player, dt)
      local velocity = chooseMotion(enemy, dx, dy, py, dt)
      enemy.x = math.max(entry.minX, math.min(entry.maxX, enemy.x + enemy.direction * velocity * dt))
      if entry.kind == "wasp" then
        enemy.phase = enemy.phase + dt * 3.4
        local targetY = entry.y + math.sin(enemy.phase) * 13
        if enemy.state == "attack" then targetY = enemy.diveY
        elseif enemy.state == "chase" and enemy.visible then
          targetY = math.max(entry.y - 20, math.min(entry.y + 45, py + 12))
        end
        enemy.y = enemy.y + (targetY - enemy.y) * math.min(1, dt * 5)
      end
      enemy.animation:update(dt * (velocity > 0 and velocity / config.speed or 0.24))
    end
  end
end

function Guards:release()
  if self.model then self.model:release(); self.model = nil end
end

return Guards
