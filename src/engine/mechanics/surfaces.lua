-- EVOL Engine — Física de Superficies, Bumpers y Plataformas Móviles 2D (`evol.SurfacePhysics`)
-- Gestiona hielo (baja fricción), barro (alta fricción), cintas transportadoras, viento,
-- bumpers/trampolines elásticos y plataformas móviles en vaivén.

local Geometry = require("src.engine.mechanics.geometry")

local SurfacePhysics = {}
SurfacePhysics.__index = SurfacePhysics

local min, max, sqrt = math.min, math.max, math.sqrt

function SurfacePhysics.new()
  return setmetatable({
    surfaces = {},
    bumpers = {},
    platforms = {},
  }, SurfacePhysics)
end

function SurfacePhysics:addSurface(s)
  self.surfaces[#self.surfaces + 1] = s
  return s
end

function SurfacePhysics:addBumper(b)
  b.r = b.r or 22
  b.power = b.power or 500
  b.pulse = 0
  self.bumpers[#self.bumpers + 1] = b
  return b
end

function SurfacePhysics:addPlatform(pl)
  pl.t = pl.t or 0
  pl.dir = pl.dir or 1
  pl.speed = pl.speed or 110
  pl.vx, pl.vy = 0, 0
  pl.x = pl.x or pl.ax
  pl.y = pl.y or pl.ay
  self.platforms[#self.platforms + 1] = pl
  return pl
end

function SurfacePhysics.sampleList(surfaces, x, y)
  local friction = 10.5
  local speedMult = 1.0
  local pushX, pushY = 0, 0
  local kind = "normal"

  for _, s in ipairs(surfaces or {}) do
    if Geometry.pointInRect(x, y, s) then
      if s.kind == "ice" then
        friction = min(friction, s.friction or 1.35)
        speedMult = max(speedMult, s.speedMult or 1.18)
        kind = "ice"
      elseif s.kind == "mud" then
        friction = max(friction, s.friction or 16.0)
        speedMult = min(speedMult, s.speedMult or 0.48)
        kind = "mud"
      elseif s.kind == "conveyor" then
        pushX = pushX + (s.vx or 0)
        pushY = pushY + (s.vy or 0)
        kind = "conveyor"
      elseif s.kind == "wind" and s.enabled ~= false then
        pushX = pushX + (s.vx or 0)
        pushY = pushY + (s.vy or 0)
        kind = "wind"
      end
    end
  end

  return { kind = kind, friction = friction, speedMult = speedMult, pushX = pushX, pushY = pushY }
end

function SurfacePhysics:sample(x, y)
  return SurfacePhysics.sampleList(self.surfaces, x, y)
end

-- Aplica velocidad deseada + fricción de superficie + empuje a cualquier entidad {x, y, vx, vy}.
function SurfacePhysics:applyToBody(body, dt, inputX, inputY, baseSpeed)
  local surf = self:sample(body.x, body.y)
  local spd = (baseSpeed or 230) * surf.speedMult
  local tvx = (inputX or 0) * spd + surf.pushX
  local tvy = (inputY or 0) * spd + surf.pushY
  local blend = min(1, surf.friction * dt)
  body.vx = (body.vx or 0) + (tvx - (body.vx or 0)) * blend
  body.vy = (body.vy or 0) + (tvy - (body.vy or 0)) * blend
  body.surfaceKind = surf.kind
  return surf
end

function SurfacePhysics:updatePlatforms(dt)
  for _, pl in ipairs(self.platforms) do
    local ox, oy = pl.x, pl.y
    local dx, dy = pl.bx - pl.ax, pl.by - pl.ay
    local len = max(1, sqrt(dx * dx + dy * dy))
    pl.t = pl.t + (pl.speed / len) * pl.dir * dt
    if pl.t >= 1 then pl.t = 1; pl.dir = -1
    elseif pl.t <= 0 then pl.t = 0; pl.dir = 1 end
    pl.x = pl.ax + dx * pl.t
    pl.y = pl.ay + dy * pl.t
    pl.vx = (dt > 0) and ((pl.x - ox) / dt) or 0
    pl.vy = (dt > 0) and ((pl.y - oy) / dt) or 0
  end
end

-- Si la entidad está sobre una plataforma móvil, la arrastra suavemente y devuelve la plataforma.
function SurfacePhysics:carryEntity(ent, dt)
  for _, pl in ipairs(self.platforms) do
    local r = { x = pl.x - pl.w * 0.5, y = pl.y - pl.h * 0.5, w = pl.w, h = pl.h }
    if Geometry.pointInRect(ent.x, ent.y, r) then
      ent.x = ent.x + pl.vx * dt
      ent.y = ent.y + pl.vy * dt
      return pl
    end
  end
  return nil
end

-- Aplica impulso elástico de bumpers sobre una entidad {x, y, vx, vy, r}. Devuelve bumper golpeado o nil.
function SurfacePhysics:applyBumpers(ent, dt, onBounce)
  local hitBumper = nil
  local rEnt = ent.r or 14
  for _, b in ipairs(self.bumpers) do
    b.pulse = max(0, (b.pulse or 0) - (dt or 0) * 4)
    local d = Geometry.dist(ent.x, ent.y, b.x, b.y)
    if d < rEnt + b.r then
      local nx = (d > 1e-4) and ((ent.x - b.x) / d) or 1
      local ny = (d > 1e-4) and ((ent.y - b.y) / d) or 0
      ent.x = b.x + nx * (rEnt + b.r + 2)
      ent.y = b.y + ny * (rEnt + b.r + 2)
      ent.vx = nx * b.power
      ent.vy = ny * b.power
      b.pulse = 1.0
      hitBumper = b
      if onBounce then onBounce(b, ent) end
    end
  end
  return hitBumper
end

return SurfacePhysics
