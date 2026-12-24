-- EVOL Engine — Combate 2D, Proyectiles con Rebote, Trampas y Cajas (`evol.Combat2D`)
-- Módulo reutilizable para juegos 2D:
--   * Proyectiles con rebote elástico en muros, cruce de portales y desvío (Parry/Deflect)
--   * Pinchos cíclicos, Sierras sobre raíles y Torretas centinela con Raycast
--   * Cajas empujables / destructibles con drop de loot

local Geometry = require("src.engine.mechanics.geometry")

local Combat2D = {}
Combat2D.__index = Combat2D

local cos, sin, sqrt, atan2, min, max = math.cos, math.sin, math.sqrt, math.atan2, math.min, math.max

function Combat2D.new()
  return setmetatable({
    projectiles = {},
    spikes = {},
    saws = {},
    turrets = {},
  }, Combat2D)
end

function Combat2D:spawnProjectile(spec)
  local pr = {
    x = spec.x or 0,
    y = spec.y or 0,
    vx = spec.vx or 0,
    vy = spec.vy or 0,
    r = spec.r or 6,
    owner = spec.owner or "player",
    damage = spec.damage or 1,
    bouncesLeft = spec.bouncesLeft or 0,
    life = spec.life or 2.5,
    portalCooldown = 0,
    color = spec.color or { 0.38, 0.88, 1.0 },
  }
  self.projectiles[#self.projectiles + 1] = pr
  return pr
end

-- Refleja (Parry) proyectiles enemigos dentro de un radio alrededor de (hx, hy)
function Combat2D:deflectInRadius(hx, hy, radius, angle, speed)
  local count = 0
  speed = speed or 420
  for _, pr in ipairs(self.projectiles) do
    if pr.owner == "enemy" and Geometry.dist(hx, hy, pr.x, pr.y) <= radius + pr.r then
      pr.owner = "player"
      pr.vx = cos(angle) * speed
      pr.vy = sin(angle) * speed
      pr.bouncesLeft = max(pr.bouncesLeft or 0, 2)
      pr.color = { 0.35, 1.0, 0.85 }
      count = count + 1
    end
  end
  return count
end

function Combat2D:updateProjectiles(dt, opts)
  opts = opts or {}
  local walls = opts.walls or {}
  local doors = opts.doors or {}
  local portals = opts.portals -- PortalSystem opcional
  local onHitWall = opts.onHitWall
  local onHitTarget = opts.onHitTarget

  for i = #self.projectiles, 1, -1 do
    local pr = self.projectiles[i]
    pr.life = pr.life - dt
    local alive = pr.life > 0
    if alive then
      pr.x = pr.x + pr.vx * dt
      pr.y = pr.y + pr.vy * dt

      if portals and portals.updateEntity then
        portals:updateEntity(pr, dt)
      end

      local hitWall, hnx, hny = false, 0, 0
      for _, w in ipairs(walls) do
        local nx, ny, hit, rnx, rny = Geometry.resolveCircleRect(pr.x, pr.y, pr.r, w)
        if hit then pr.x, pr.y, hitWall, hnx, hny = nx, ny, true, rnx, rny; break end
      end
      if not hitWall then
        for _, d in ipairs(doors) do
          if not d.open then
            local nx, ny, hit, rnx, rny = Geometry.resolveCircleRect(pr.x, pr.y, pr.r, d)
            if hit then pr.x, pr.y, hitWall, hnx, hny = nx, ny, true, rnx, rny; break end
          end
        end
      end

      if hitWall then
        if (pr.bouncesLeft or 0) > 0 then
          pr.bouncesLeft = pr.bouncesLeft - 1
          local dot = pr.vx * hnx + pr.vy * hny
          pr.vx = pr.vx - 2 * dot * hnx
          pr.vy = pr.vy - 2 * dot * hny
          if onHitWall then onHitWall(pr, true) end
        else
          if onHitWall then onHitWall(pr, false) end
          alive = false
        end
      end

      if alive and onHitTarget then
        if onHitTarget(pr) == true then
          alive = false
        end
      end
    end
    if not alive then
      table.remove(self.projectiles, i)
    end
  end
end

function Combat2D:addSpikes(sp)
  sp.period = sp.period or 3.0
  sp.activeTime = sp.activeTime or 1.1
  sp.timer = sp.timer or 0
  sp.extended = false
  self.spikes[#self.spikes + 1] = sp
  return sp
end

function Combat2D:addSaw(sw)
  sw.r = sw.r or 22
  sw.speed = sw.speed or 160
  sw.dir = sw.dir or 1
  sw.rot = sw.rot or 0
  sw.x = sw.x or sw.ax
  sw.y = sw.y or sw.ay
  self.saws[#self.saws + 1] = sw
  return sw
end

function Combat2D:addTurret(tur)
  tur.r = tur.r or 20
  tur.range = tur.range or 420
  tur.angle = tur.angle or 0
  tur.fireInterval = tur.fireInterval or 2.0
  tur.cooldown = tur.cooldown or tur.fireInterval
  self.turrets[#self.turrets + 1] = tur
  return tur
end

function Combat2D:updateTraps(dt, player, opts)
  opts = opts or {}
  local walls = opts.walls or {}
  local doors = opts.doors or {}
  local onDamage = opts.onDamage

  for _, sp in ipairs(self.spikes) do
    sp.timer = (sp.timer + dt) % sp.period
    sp.extended = sp.timer < sp.activeTime
    if player and sp.extended and Geometry.pointInRect(player.x, player.y, sp) then
      if onDamage then onDamage(sp.damage or 1.5, 0, -140, sp) end
    end
  end

  for _, sw in ipairs(self.saws) do
    sw.rot = sw.rot + dt * 8.5
    local dx, dy = sw.bx - sw.ax, sw.by - sw.ay
    local len = max(1, sqrt(dx * dx + dy * dy))
    sw.x = sw.x + (dx / len) * sw.speed * sw.dir * dt
    sw.y = sw.y + (dy / len) * sw.speed * sw.dir * dt
    if sw.dir > 0 and sw.x >= sw.bx then sw.dir = -1
    elseif sw.dir < 0 and sw.x <= sw.ax then sw.dir = 1 end
    if player and Geometry.dist(player.x, player.y, sw.x, sw.y) < (player.r or 14) + sw.r then
      local ang = atan2(player.y - sw.y, player.x - sw.x)
      if onDamage then onDamage(sw.damage or 2, cos(ang) * 260, sin(ang) * 260, sw) end
    end
  end

  for _, tur in ipairs(self.turrets) do
    if player then
      local d = Geometry.dist(tur.x, tur.y, player.x, player.y)
      tur.hasSight = (d <= tur.range) and Geometry.hasLineOfSight(tur.x, tur.y, player.x, player.y, walls, doors)
      if tur.hasSight then
        tur.angle = atan2(player.y - tur.y, player.x - tur.x)
        tur.cooldown = tur.cooldown - dt
        if tur.cooldown <= 0 then
          tur.cooldown = tur.fireInterval
          self:spawnProjectile({
            x = tur.x + cos(tur.angle) * 24,
            y = tur.y + sin(tur.angle) * 24,
            vx = cos(tur.angle) * (tur.projSpeed or 290),
            vy = sin(tur.angle) * (tur.projSpeed or 290),
            owner = "enemy",
            damage = tur.damage or 1.5,
            color = { 1.0, 0.32, 0.36 },
          })
        end
      else
        tur.cooldown = min(tur.fireInterval, tur.cooldown + dt * 0.5)
      end
    end
  end
end

function Combat2D:drawProjectiles(g)
  for _, pr in ipairs(self.projectiles) do
    g.setColor(pr.color[1], pr.color[2], pr.color[3], 1)
    g.circle("fill", pr.x, pr.y, pr.r)
  end
end

return Combat2D
