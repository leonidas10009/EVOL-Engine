local Clouds = {}
Clouds.__index = Clouds

local STEP = 1 / 120
local PROFILE = { { -1.7, 0.5 }, { -0.9, 0.75 }, { 0, 1 }, { 0.95, 0.72 }, { 1.7, 0.48 } }

function Clouds.new(zones, options)
  options = options or {}
  local self = setmetatable({
    clouds = {}, accumulator = 0, stiffness = options.stiffness or 17,
    damping = options.damping or 6, push = options.push or 500,
    maxOffset = options.maxOffset or 22,
  }, Clouds)
  local seed = (options.seed or 7) % 2147483646 + 1
  for _, zone in ipairs(zones) do
    local cloud = { x = zone.x, y = zone.y, wind = zone.wind or 10, time = 0, puffs = {} }
    for _, spec in ipairs(PROFILE) do
      seed = seed * 16807 % 2147483647
      local r = zone.radius * spec[2] * (0.9 + 0.2 * seed / 2147483647)
      cloud.puffs[#cloud.puffs + 1] = {
        x = spec[1] * zone.radius, y = -r * 0.36, r = r, dx = 0, dy = 0, vx = 0, vy = 0,
      }
    end
    self.clouds[#self.clouds + 1] = cloud
  end
  return self
end

function Clouds:step(emitters)
  for _, cloud in ipairs(self.clouds) do
    cloud.time = cloud.time + STEP
    cloud.drift = math.sin(cloud.time * 0.35) * cloud.wind
    for _, puff in ipairs(cloud.puffs) do
      local ax = -self.stiffness * puff.dx - self.damping * puff.vx
      local ay = -self.stiffness * puff.dy - self.damping * puff.vy
      for _, body in ipairs(emitters) do
        local dx = cloud.x + cloud.drift + puff.x + puff.dx - body.x
        local dy = cloud.y + puff.y + puff.dy - body.y
        local distance = math.sqrt(dx * dx + dy * dy)
        local reach = puff.r + body.r
        if distance < reach then
          local weight = 1 - distance / reach
          if distance < 0.001 then dx, dy, distance = 0, -1, 1 end
          local vx = math.max(-360, math.min(360, body.vx or 0))
          local vy = math.max(-360, math.min(360, body.vy or 0))
          ax = ax + weight * (dx / distance * self.push + vx * 1.5)
          ay = ay + weight * (dy / distance * self.push + vy * 1.5)
        end
      end
      puff.vx, puff.vy = puff.vx + ax * STEP, puff.vy + ay * STEP
      puff.dx, puff.dy = puff.dx + puff.vx * STEP, puff.dy + puff.vy * STEP
      local offset = math.sqrt(puff.dx * puff.dx + puff.dy * puff.dy)
      if offset > self.maxOffset then
        local limit = self.maxOffset / offset
        puff.dx, puff.dy = puff.dx * limit, puff.dy * limit
        local outward = (puff.dx * puff.vx + puff.dy * puff.vy) / self.maxOffset^2
        if outward > 0 then
          puff.vx, puff.vy = puff.vx - outward * puff.dx, puff.vy - outward * puff.dy
        end
      end
    end
  end
end

function Clouds:update(dt, emitters)
  self.accumulator = self.accumulator + math.min(dt, 0.25)
  while self.accumulator + 1e-10 >= STEP do
    self:step(emitters or {})
    self.accumulator = math.max(0, self.accumulator - STEP)
  end
end

function Clouds:each(left, right, draw)
  for _, cloud in ipairs(self.clouds) do
    for _, puff in ipairs(cloud.puffs) do
      local x = cloud.x + (cloud.drift or 0) + puff.x + puff.dx
      if x + puff.r >= left and x - puff.r <= right then
        draw(x, cloud.y + puff.y + puff.dy, puff.r)
      end
    end
  end
end

return Clouds
