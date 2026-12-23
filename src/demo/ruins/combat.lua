-- Sistema de combate con Linterna Mágica, proyectiles con luces diferidas,
-- partículas, números de daño e IA FSM completa para los 6 arquetipos de enemigos.
local TopDown = require("src.engine.topdown")
local Assets = require("src.demo.ruins.assets")

local Combat = {}

local ARCHETYPES = {
  slime = {
    hp = 55, xp = 35, speed = 78, detect = 260, range = 62, windup = 0.34, attackDur = 0.45, recover = 0.70,
    damage = 12, scale = 0.46, pivot = 24, radius = 16, fps = 7, style = "leap", hasTrueIdle = true,
    emission = { 0.16, 0.78, 0.64, 0.36 }, color = { 0.30, 0.95, 0.75 },
  },
  fungic = {
    hp = 85, xp = 55, speed = 72, detect = 285, range = 74, windup = 0.42, attackDur = 0.55, recover = 0.78,
    damage = 16, scale = 0.58, pivot = 40, radius = 18, fps = 8, style = "melee",
    emission = { 0.24, 0.90, 0.50, 0.40 }, color = { 0.35, 1.0, 0.55 },
  },
  centinel = {
    hp = 115, xp = 70, speed = 94, detect = 320, range = 80, windup = 0.38, attackDur = 0.52, recover = 0.68,
    damage = 20, scale = 0.62, pivot = 42, radius = 18, fps = 9, style = "melee",
    emission = { 0.24, 0.78, 1.0, 0.42 }, color = { 0.35, 0.85, 1.0 },
  },
  ["dark wizard"] = {
    hp = 95, xp = 75, speed = 82, detect = 360, range = 275, minRange = 155, windup = 0.50, attackDur = 0.55, recover = 0.95,
    damage = 16, scale = 0.36, pivot = 48, radius = 18, fps = 8, style = "ranged_orb",
    emission = { 0.62, 0.28, 1.0, 0.52 }, color = { 0.74, 0.38, 1.0 },
    aura = { color = { 0.65, 0.32, 1.0 }, radius = 180, intensity = 0.58 },
  },
  wildfire = {
    hp = 70, xp = 60, speed = 104, detect = 340, range = 250, minRange = 130, windup = 0.42, attackDur = 0.48, recover = 0.88,
    damage = 14, scale = 0.60, pivot = 42, radius = 16, fps = 9, style = "ranged_burst", hasTrueIdle = true,
    emission = { 0.28, 0.76, 1.0, 0.88 }, color = { 0.35, 0.82, 1.0 },
    aura = { color = { 0.30, 0.76, 1.0 }, radius = 195, intensity = 0.72 },
  },
  ["dark wolf"] = {
    hp = 95, xp = 75, speed = 132, detect = 360, range = 92, windup = 0.28, attackDur = 0.46, recover = 0.60,
    damage = 18, scale = 0.42, pivot = 32, radius = 18, fps = 11, style = "leap",
    emission = { 0.22, 0.82, 0.96, 0.42 }, color = { 0.28, 0.86, 1.0 },
  },
  golem = {
    hp = 380, xp = 200, speed = 68, detect = 430, range = 105, windup = 0.62, attackDur = 0.68, recover = 0.85,
    damage = 26, scale = 0.86, pivot = 54, radius = 26, fps = 7, style = "boss_slam",
    emission = { 0.22, 0.84, 1.0, 0.62 }, color = { 0.28, 0.92, 1.0 },
    aura = { color = { 0.24, 0.85, 1.0 }, radius = 240, intensity = 0.78 },
  },
}

function Combat.facingFromVector(dx, dy, fallback)
  if math.abs(dx) < 0.01 and math.abs(dy) < 0.01 then return fallback or "down" end
  if math.abs(dx) >= math.abs(dy) then return dx >= 0 and "right" or "left" end
  return dy >= 0 and "down" or "up"
end

local function tryMove(scene, x, y, radius)
  local hits = scene:queryCircle(x, y, radius)
  return #hits == 0
end

local function spawnParticles(world, x, y, color, count, speed, life)
  for i = 1, count do
    local a = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
    local sp = speed * (0.45 + math.random() * 0.75)
    world.particles[#world.particles + 1] = {
      x = x, y = y, vx = math.cos(a) * sp, vy = math.sin(a) * sp,
      life = life * (0.65 + math.random() * 0.55), maxLife = life,
      size = 2.5 + math.random() * 3.5, color = color,
    }
  end
end

local function addFloatingText(world, x, y, text, color)
  world.popups[#world.popups + 1] = {
    x = x + (math.random() - 0.5) * 14, y = y - 28, vy = -46,
    text = tostring(text), color = color or { 1, 0.92, 0.6 }, life = 0.75, maxLife = 0.75,
  }
end

local function addFlashLight(world, x, y, color, radius, intensity, life)
  local light = {
    name = "Destello", kind = "vfx", x = x, y = y,
    radius = radius, color = color, intensity = intensity,
    height = 0.45, specular = 0.65, specPower = 24, flicker = 0, fSpeed = 1, phase = 0,
  }
  world.lights[#world.lights + 1] = light
  world.tempLights[#world.tempLights + 1] = {
    light = light, life = life, maxLife = life, baseIntensity = intensity, baseRadius = radius,
  }
end

local function removeLight(lights, target)
  if not target then return end
  for i = #lights, 1, -1 do
    if lights[i] == target then table.remove(lights, i); return end
  end
end

function Combat.spawnEnemies(world, spawns)
  world.enemies = {}
  world.boss = nil
  for idx, sp in ipairs(spawns) do
    local arch = assert(ARCHETYPES[sp.kind], "Arquetipo desconocido: " .. tostring(sp.kind))
    local clips = Assets.loadEnemyClips(sp.kind)
    local entity = world.scene:add(TopDown.place({
      material = clips.idle[1], layer = 4, depthPlane = TopDown.PLANE.objects,
      scale = arch.scale, solid = false, dynamic = true,
      collisionRadius = arch.radius, collisionOffsetY = 0,
      collisionHalfWidth = arch.radius * 1.1, collisionHalfHeight = arch.radius * 0.7,
      shadowHeight = arch.pivot + 10, contactShadow = true,
      emissionColor = arch.emission,
    }, sp.x, sp.y, arch.pivot))

    local auraLight = nil
    if arch.aura then
      auraLight = {
        name = "Aura " .. sp.kind .. " " .. idx, kind = "crystal",
        x = sp.x, y = sp.y - 24,
        radius = arch.aura.radius, color = arch.aura.color, intensity = arch.aura.intensity,
        height = 0.44, specular = 0.55, specPower = 24, flicker = 0.05, fSpeed = 6, phase = idx,
      }
      world.lights[#world.lights + 1] = auraLight
    end

    local enemy = {
      id = idx, kind = sp.kind, boss = sp.boss == true, arch = arch,
      clips = clips, entity = entity, light = auraLight,
      x = sp.x, y = sp.y, startX = sp.x, startY = sp.y,
      vx = 0, vy = 0, hp = arch.hp, maxHp = arch.hp,
      waypoints = sp.patrol, wpIndex = 1,
      state = sp.boss and "dormant" or "patrol",
      facing = "down", animTime = idx * 0.31,
      stateTimer = 0, waitTimer = 0.8 + (idx % 3) * 0.4, stuckTimer = 0,
      attackHitDone = false, hitFlash = 0,
      dead = false, deathDone = false, fade = 1,
    }
    world.enemies[#world.enemies + 1] = enemy
    if enemy.boss then world.boss = enemy end
  end
end

function Combat.gainXp(world, amount)
  world.xp = world.xp + amount
  while world.xp >= world.xpToNext do
    world.xp = world.xp - world.xpToNext
    world.level = world.level + 1
    world.xpToNext = math.floor(world.xpToNext * 1.45)
    world.maxHp = world.maxHp + 15
    world.hp = math.min(world.maxHp, world.hp + 30)
    world.maxEnergy = world.maxEnergy + 10
    world.lanternEnergy = world.maxEnergy
    world.damageScale = 1 + (world.level - 1) * 0.18
    addFlashLight(world, world.feetX, world.feetY - 16, { 1.0, 0.90, 0.42 }, 360, 2.0, 0.55)
    if world.effek then world.effek:spawnRing(world.feetX, world.feetY - 8, { radius = 165, duration = 0.65, color = { 1.0, 0.88, 0.40 } }) end
    spawnParticles(world, world.feetX, world.feetY - 14, { 1.0, 0.90, 0.45 }, 24, 180, 0.55)
    addFloatingText(world, world.feetX, world.feetY - 40, "¡NIVEL " .. world.level .. "!", { 1.0, 0.92, 0.42 })
    if world.audio then world.audio:playSfx("levelup", nil, 0.02) end
  end
end

local function spawnPickup(world, x, y, kind)
  local isHeal = (kind == "heal")
  world.pickups[#world.pickups + 1] = {
    x = x, y = y, kind = kind, life = 18,
    color = isHeal and { 0.32, 0.96, 0.48 } or { 1.0, 0.86, 0.34 },
  }
end

local function damageBreakable(world, b, amount)
  if b.broken then return end
  b.hp = b.hp - amount
  b.hitFlash = 0.12
  spawnParticles(world, b.x, b.y - 10, { 0.78, 0.52, 0.28 }, 8, 100, 0.30)
  if b.hp <= 0 then
    b.broken = true
    b.entity.solid = false
    world.scene:remove(b.entity)
    spawnParticles(world, b.x, b.y - 10, { 0.88, 0.62, 0.32 }, 18, 145, 0.45)
    spawnPickup(world, b.x, b.y, (world.hp < world.maxHp * 0.75) and "heal" or "light")
    Combat.gainXp(world, 10)
    if world.audio then world.audio:playSfx("crate") end
  end
end

local function damageEnemy(world, enemy, amount, kx, ky)
  if enemy.dead then return end
  if enemy.state == "dormant" then
    -- Golpear al Gólem lo despierta inmediatamente para combatir
    enemy.state = "chase"
    world.camera:shake(8, 0.30)
    addFlashLight(world, enemy.x, enemy.y - 20, { 0.26, 0.90, 1.0 }, 360, 1.8, 0.45)
    addFloatingText(world, enemy.x, enemy.y - 40, "¡EL GÓLEM DESPIERTA!", { 0.35, 0.94, 1.0 })
  end
  local armorMul = (enemy.boss and not world.sanctuaryActive) and 0.55 or 1.0
  local scaled = math.max(1, math.floor(amount * (world.damageScale or 1) * armorMul))
  enemy.hp = math.max(0, enemy.hp - scaled)
  enemy.hitFlash = 0.14
  enemy.vx = enemy.vx + (kx or 0) * (enemy.boss and 0.25 or 1.0)
  enemy.vy = enemy.vy + (ky or 0) * (enemy.boss and 0.25 or 1.0)
  local label = (enemy.boss and not world.sanctuaryActive) and ("-" .. scaled .. " (Armadura)") or ("-" .. scaled)
  addFloatingText(world, enemy.x, enemy.y - 16, label, { 1.0, 0.86, 0.42 })
  spawnParticles(world, enemy.x, enemy.y - 18, enemy.arch.color, 10, 120, 0.38)
  if world.audio then world.audio:playSfx("hit") end

  if enemy.hp <= 0 then
    enemy.dead = true
    enemy.state = "dead"
    enemy.stateTimer = 0
    enemy.entity.contactShadow = false
    world.kills = world.kills + 1
    spawnParticles(world, enemy.x, enemy.y - 18, enemy.arch.color, 22, 160, 0.55)
    addFlashLight(world, enemy.x, enemy.y - 16, enemy.arch.color, 210, 1.15, 0.35)
    spawnPickup(world, enemy.x, enemy.y, (world.hp < world.maxHp * 0.7) and "heal" or "light")
    Combat.gainXp(world, enemy.arch.xp or 40)
    world.lanternEnergy = math.min(world.maxEnergy, world.lanternEnergy + 18)
    if enemy.boss then
      world.victory = true
      world.camera:shake(14, 0.55)
      if world.audio then world.audio:playSfx("goal") end
    end
  end
end

local function damagePlayer(world, amount, kx, ky)
  if world.gameOver or world.victory or world.invulnTimer > 0 then return end
  world.hp = math.max(0, world.hp - amount)
  world.invulnTimer = 0.65
  world.playerHitFlash = 0.20
  world.knockVx = world.knockVx + (kx or 0)
  world.knockVy = world.knockVy + (ky or 0)
  world.camera:shake(8, 0.24)
  addFloatingText(world, world.feetX, world.feetY - 26, "-" .. amount, { 1.0, 0.36, 0.32 })
  spawnParticles(world, world.feetX, world.feetY - 18, { 1.0, 0.42, 0.30 }, 12, 120, 0.35)
  if world.audio then world.audio:playSfx("hurt") end
  if world.hp <= 0 then
    world.gameOver = true
  end
end

function Combat.findTarget(world, maxRange)
  maxRange = maxRange or 520
  local best, bestScore = nil, maxRange
  local faceMap = { right = { 1, 0 }, left = { -1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
  local fv = faceMap[world.facing] or { 0, -1 }
  for _, e in ipairs(world.enemies or {}) do
    if not e.dead and e.state ~= "dormant" then
      local dx, dy = e.x - world.feetX, (e.y - 16) - (world.feetY - 18)
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= maxRange and d > 1 then
        local dot = (dx / d) * fv[1] + (dy / d) * fv[2]
        local score = d * (1 - dot * 0.22)
        if score < bestScore then
          best, bestScore = e, score
        end
      end
    end
  end
  return best
end

function Combat.smartAim(world, screenX, screenY, preferTarget)
  if preferTarget then
    local t = Combat.findTarget(world, 520)
    if t then
      local dx, dy = t.x - world.feetX, (t.y - 16) - (world.feetY - 18)
      local len = math.max(1, math.sqrt(dx * dx + dy * dy))
      return dx / len, dy / len, t
    end
  end
  if screenX and screenY then
    local wx, wy = world.camera:toWorld(screenX, screenY)
    -- Asistencia suave de puntería si el cursor está cerca de un enemigo
    for _, e in ipairs(world.enemies or {}) do
      if not e.dead and e.state ~= "dormant" then
        local ex, ey = e.x - wx, (e.y - 16) - wy
        if ex * ex + ey * ey <= 72 * 72 then
          local dx, dy = e.x - world.feetX, (e.y - 16) - (world.feetY - 18)
          local len = math.max(1, math.sqrt(dx * dx + dy * dy))
          return dx / len, dy / len, e
        end
      end
    end
    local dx, dy = wx - world.feetX, wy - (world.feetY - 18)
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 1 then return dx / len, dy / len, nil end
  end
  local map = { right = { 1, 0 }, left = { -1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
  local v = map[world.facing] or { 0, 1 }
  return v[1], v[2], nil
end

function Combat.aimDirection(world, screenX, screenY)
  local dx, dy = Combat.smartAim(world, screenX, screenY, false)
  return dx, dy
end

-- Ataque 1: Orbe Solar (rápido, proyectil con luz diferida)
function Combat.castOrb(world, dx, dy)
  if world.gameOver or world.victory or world.cdOrb > 0 or world.lanternEnergy < 8 then return false end
  world.cdOrb = 0.25
  world.lanternEnergy = world.lanternEnergy - 8
  world.castTimer = 0.26
  world.facing = Combat.facingFromVector(dx, dy, world.facing)
  local sx = world.feetX + dx * 20
  local sy = world.feetY - 20 + dy * 20
  local light = {
    name = "Orbe solar", kind = "vfx", x = sx, y = sy,
    radius = 185, color = { 1.0, 0.80, 0.32 }, intensity = 1.15,
    height = 0.45, specular = 0.70, specPower = 26, flicker = 0, fSpeed = 1, phase = 0,
  }
  world.lights[#world.lights + 1] = light
  local ribbon = world.effek and world.effek:newRibbon({ width = 13, life = 0.24, color = { 1.0, 0.82, 0.34 } }) or nil
  if ribbon then ribbon:push(sx, sy) end
  world.projectiles[#world.projectiles + 1] = {
    fromPlayer = true, x = sx, y = sy, vx = dx * 520, vy = dy * 520,
    radius = 12, damage = 26, life = 1.15, color = { 1.0, 0.86, 0.36 }, light = light, ribbon = ribbon,
  }
  spawnParticles(world, sx, sy, { 1.0, 0.86, 0.42 }, 6, 90, 0.22)
  if world.audio then world.audio:playSfx("orb") end
  return true
end

-- Ataque 2: Nova de Linterna (AoE radial 360° + empuje + destello HDR)
function Combat.castNova(world)
  if world.gameOver or world.victory or world.cdNova > 0 or world.lanternEnergy < 26 then return false end
  world.cdNova = 2.4
  world.lanternEnergy = world.lanternEnergy - 26
  world.castTimer = 0.42
  local radius = 185
  world.waves[#world.waves + 1] = {
    x = world.feetX, y = world.feetY - 12, radius = 16, maxRadius = radius,
    life = 0.38, maxLife = 0.38, color = { 1.0, 0.82, 0.34 },
  }
  addFlashLight(world, world.feetX, world.feetY - 16, { 1.0, 0.84, 0.40 }, 440, 2.2, 0.42)
  spawnParticles(world, world.feetX, world.feetY - 12, { 1.0, 0.88, 0.44 }, 26, 230, 0.45)
  world.camera:shake(7, 0.22)
  if world.audio then world.audio:playSfx("nova", nil, 0.04) end

  for _, e in ipairs(world.enemies) do
    if not e.dead then
      local dx, dy = e.x - world.feetX, e.y - world.feetY
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= radius + e.arch.radius then
        local nx, ny = d > 1 and dx / d or 1, d > 1 and dy / d or 0
        damageEnemy(world, e, 36, nx * 280, ny * 280)
        if not e.dead and not e.boss and e.state == "windup" then
          e.state = "recover"; e.stateTimer = 0.55
        end
      end
    end
  end
  for _, b in ipairs(world.breakables) do
    if not b.broken then
      local dx, dy = b.x - world.feetX, b.y - world.feetY
      if dx * dx + dy * dy <= (radius + 26) * (radius + 26) then
        damageBreakable(world, b, 30)
      end
    end
  end
  for _, pb in ipairs(world.puzzleBraziers or {}) do
    if not pb.lit then
      local dx, dy = pb.x - world.feetX, pb.y - world.feetY
      if dx * dx + dy * dy <= (radius + 32) * (radius + 32) then
        world:igniteBrazier(pb)
      end
    end
  end
  return true
end

-- Ataque 3: Rayo Purificador (haz perforante de alto daño)
function Combat.castBeam(world, dx, dy)
  if world.gameOver or world.victory or world.cdBeam > 0 or world.lanternEnergy < 34 then return false end
  world.cdBeam = 3.6
  world.lanternEnergy = world.lanternEnergy - 34
  world.castTimer = 0.46
  world.facing = Combat.facingFromVector(dx, dy, world.facing)
  local sx, sy = world.feetX + dx * 16, world.feetY - 20 + dy * 16
  local maxLen = 430
  local ex, ey = sx + dx * maxLen, sy + dy * maxLen
  -- Recorta el rayo contra el primer obstáculo sólido si choca
  for step = 28, maxLen, 20 do
    local px, py = sx + dx * step, sy + dy * step
    if not tryMove(world.scene, px, py, 8) then
      ex, ey = px, py
      maxLen = step
      break
    end
  end
  world.beams[#world.beams + 1] = {
    x1 = sx, y1 = sy, x2 = ex, y2 = ey, life = 0.34, maxLife = 0.34, color = { 1.0, 0.94, 0.62 },
  }
  addFlashLight(world, sx + dx * (maxLen * 0.45), sy + dy * (maxLen * 0.45), { 1.0, 0.90, 0.55 }, 360, 1.9, 0.35)
  world.camera:shake(9, 0.25)
  if world.audio then world.audio:playSfx("beam", nil, 0.04) end

  for _, e in ipairs(world.enemies) do
    if not e.dead then
      local px, py = e.x - sx, (e.y - 16) - sy
      local proj = px * dx + py * dy
      if proj >= 0 and proj <= maxLen + e.arch.radius then
        local perp = math.abs(px * (-dy) + py * dx)
        if perp <= e.arch.radius + 22 then
          damageEnemy(world, e, 54, dx * 220, dy * 220)
        end
      end
    end
  end
  for _, b in ipairs(world.breakables) do
    if not b.broken then
      local px, py = b.x - sx, (b.y - 10) - sy
      local proj = px * dx + py * dy
      if proj >= 0 and proj <= maxLen + 26 and math.abs(px * (-dy) + py * dx) <= 34 then
        damageBreakable(world, b, 54)
      end
    end
  end
  for _, pb in ipairs(world.puzzleBraziers or {}) do
    if not pb.lit then
      local px, py = pb.x - sx, (pb.y - 10) - sy
      local proj = px * dx + py * dy
      if proj >= 0 and proj <= maxLen + 34 and math.abs(px * (-dy) + py * dx) <= 42 then
        world:igniteBrazier(pb)
      end
    end
  end
  return true
end

-- Esquiva: Paso de Luz (Dash con i-frames)
function Combat.triggerDash(world, mx, my)
  if world.gameOver or world.victory or world.cdDash > 0 or world.lanternEnergy < 14 then return false end
  local dx, dy = mx, my
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 0.05 then
    dx, dy = Combat.aimDirection(world)
  else
    dx, dy = dx / len, dy / len
  end
  world.cdDash = 0.85
  world.lanternEnergy = world.lanternEnergy - 14
  world.dashTimer = 0.20
  world.invulnTimer = math.max(world.invulnTimer, 0.26)
  world.dashDx, world.dashDy = dx, dy
  world.facing = Combat.facingFromVector(dx, dy, world.facing)
  if world.effek then
    world.dashRibbon = world.effek:newRibbon({ width = 18, life = 0.28, color = { 0.45, 0.88, 1.0 } })
    world.dashRibbon:push(world.feetX, world.feetY - 14)
  end
  spawnParticles(world, world.feetX, world.feetY - 12, { 1.0, 0.86, 0.46 }, 12, 110, 0.30)
  if world.audio then world.audio:playSfx("dash") end
  return true
end

-- Habilidad 5: Escudo Radiante (barrera protectora + curación menor)
function Combat.castShield(world)
  if world.gameOver or world.victory or (world.cdShield or 0) > 0 or world.lanternEnergy < 24 then return false end
  world.cdShield = 6.0
  world.lanternEnergy = world.lanternEnergy - 24
  world.invulnTimer = math.max(world.invulnTimer, 2.2)
  world.hp = math.min(world.maxHp, world.hp + 15)
  addFlashLight(world, world.feetX, world.feetY - 22, { 1.0, 0.88, 0.44 }, 260, 1.4, 0.45)
  if world.effek then
    world.effek:spawnRing(world.feetX, world.feetY - 10, { radius = 115, duration = 0.45, color = { 1.0, 0.90, 0.46 } })
  end
  addFloatingText(world, world.feetX, world.feetY - 34, "ESCUDO RADIANTE +15 HP", { 1.0, 0.92, 0.50 })
  if world.audio then world.audio:playSfx("shrine", nil, 0.03) end
  return true
end

local function spawnEnemyProjectile(world, x, y, dx, dy, speed, damage, color)
  local light = {
    name = "Proyectil enemigo", kind = "vfx", x = x, y = y,
    radius = 140, color = color, intensity = 0.85,
    height = 0.40, specular = 0.6, specPower = 20, flicker = 0, fSpeed = 1, phase = 0,
  }
  world.lights[#world.lights + 1] = light
  local ribbon = world.effek and world.effek:newRibbon({ width = 10, life = 0.22, color = color }) or nil
  if ribbon then ribbon:push(x, y) end
  world.projectiles[#world.projectiles + 1] = {
    fromPlayer = false, x = x, y = y, vx = dx * speed, vy = dy * speed,
    radius = 10, damage = damage, life = 2.0, color = color, light = light, ribbon = ribbon,
  }
end

function Combat.update(world, dt)
  -- Cooldowns y regeneración de la linterna
  world.cdOrb = math.max(0, world.cdOrb - dt)
  world.cdNova = math.max(0, world.cdNova - dt)
  world.cdBeam = math.max(0, world.cdBeam - dt)
  world.cdDash = math.max(0, world.cdDash - dt)
  world.cdShield = math.max(0, (world.cdShield or 0) - dt)
  world.invulnTimer = math.max(0, world.invulnTimer - dt)
  world.castTimer = math.max(0, world.castTimer - dt)
  world.playerHitFlash = math.max(0, world.playerHitFlash - dt)

  -- Curación y recarga rápida junto a hogueras seguras
  local nearCampfire = false
  for _, cf in ipairs(world.safeCampfires) do
    local dx, dy = world.feetX - cf.x, world.feetY - cf.y
    if dx * dx + dy * dy <= cf.radius * cf.radius then nearCampfire = true; break end
  end
  local regen = (nearCampfire and 34 or 16) * (world.buffTimer > 0 and 1.9 or 1.0)
  world.lanternEnergy = math.min(world.maxEnergy, world.lanternEnergy + regen * dt)
  world.lockedTarget = Combat.findTarget(world, 520)
  if nearCampfire and not world.gameOver and world.hp < world.maxHp then
    world.hp = math.min(world.maxHp, world.hp + 10 * dt)
  end

  -- Despertar del Jefe Gólem al activar los 3 cristales O si el jugador entra en su radio de guardia
  if world.boss and world.boss.state == "dormant" and not world.boss.dead then
    local bdx, bdy = world.feetX - world.boss.x, world.feetY - world.boss.y
    local nearBoss = (bdx * bdx + bdy * bdy) <= 215 * 215
    if world.sanctuaryActive or nearBoss then
      world.boss.state = "chase"
      world.camera:shake(11, 0.45)
      addFlashLight(world, world.boss.x, world.boss.y - 20, { 0.26, 0.90, 1.0 }, 420, 2.0, 0.55)
      addFloatingText(world, world.boss.x, world.boss.y - 40, "¡EL GÓLEM DESPIERTA!", { 0.35, 0.94, 1.0 })
      if world.audio then world.audio:playSfx("boss_slam", nil, 0.03) end
    end
  end

  -- Actualización de proyectiles
  for i = #world.projectiles, 1, -1 do
    local p = world.projectiles[i]
    p.life = p.life - dt
    p.x = p.x + p.vx * dt
    p.y = p.y + p.vy * dt
    if p.light then p.light.x, p.light.y = p.x, p.y end
    if p.ribbon then p.ribbon:push(p.x, p.y) end

    local hit = p.life <= 0
    if not hit and p.fromPlayer then
      for _, b in ipairs(world.breakables) do
        if not b.broken then
          local dx, dy = b.x - p.x, (b.y - 10) - p.y
          if dx * dx + dy * dy <= 34 * 34 then
            damageBreakable(world, b, p.damage)
            hit = true
            break
          end
        end
      end
    end
    if not hit and not tryMove(world.scene, p.x, p.y, 6) then hit = true end
    if not hit and p.fromPlayer then
      for _, e in ipairs(world.enemies) do
        if not e.dead then
          local dx, dy = e.x - p.x, (e.y - 16) - p.y
          local r = e.arch.radius + p.radius
          if dx * dx + dy * dy <= r * r then
            local len = math.max(1, math.sqrt(p.vx * p.vx + p.vy * p.vy))
            damageEnemy(world, e, p.damage, (p.vx / len) * 140, (p.vy / len) * 140)
            hit = true
            break
          end
        end
      end
    elseif not hit and not p.fromPlayer then
      local dx, dy = world.feetX - p.x, (world.feetY - 14) - p.y
      local r = 16 + p.radius
      if dx * dx + dy * dy <= r * r then
        local len = math.max(1, math.sqrt(p.vx * p.vx + p.vy * p.vy))
        damagePlayer(world, p.damage, (p.vx / len) * 150, (p.vy / len) * 150)
        hit = true
      end
    end

    if hit then
      if p.ribbon then p.ribbon:finish() end
      if world.effek then
        local vfx = Assets.loadLanternVfx()
        world.effek:playSheet({ vfx.orb[5], vfx.orb[6] }, p.x, p.y, { fps = 14, scale = 0.24, color = p.color })
      end
      spawnParticles(world, p.x, p.y, p.color, 7, 100, 0.25)
      addFlashLight(world, p.x, p.y, p.color, 130, 0.9, 0.16)
      removeLight(world.lights, p.light)
      table.remove(world.projectiles, i)
    end
  end

  -- Actualización de ondas expansivas, rayos, partículas, popups y luces temporales
  for i = #world.waves, 1, -1 do
    local wv = world.waves[i]
    wv.life = wv.life - dt
    wv.radius = wv.maxRadius * (1 - math.max(0, wv.life / wv.maxLife))
    if wv.life <= 0 then table.remove(world.waves, i) end
  end
  for i = #world.beams, 1, -1 do
    world.beams[i].life = world.beams[i].life - dt
    if world.beams[i].life <= 0 then table.remove(world.beams, i) end
  end
  for i = #world.particles, 1, -1 do
    local pt = world.particles[i]
    pt.life = pt.life - dt
    pt.x, pt.y = pt.x + pt.vx * dt, pt.y + pt.vy * dt
    pt.vx, pt.vy = pt.vx * 0.92, pt.vy * 0.92
    if pt.life <= 0 then table.remove(world.particles, i) end
  end
  for i = #world.popups, 1, -1 do
    local pop = world.popups[i]
    pop.life = pop.life - dt
    pop.y = pop.y + pop.vy * dt
    if pop.life <= 0 then table.remove(world.popups, i) end
  end
  for i = #world.tempLights, 1, -1 do
    local tl = world.tempLights[i]
    tl.life = tl.life - dt
    if tl.life <= 0 then
      removeLight(world.lights, tl.light)
      table.remove(world.tempLights, i)
    else
      local ratio = tl.life / tl.maxLife
      tl.light.intensity = tl.baseIntensity * ratio
      tl.light.radius = tl.baseRadius * (0.6 + 0.4 * ratio)
    end
  end

  -- Recogida de orbes de botín (salud / energía + XP)
  for i = #world.pickups, 1, -1 do
    local pk = world.pickups[i]
    pk.life = pk.life - dt
    local dx, dy = world.feetX - pk.x, world.feetY - pk.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 95 and d > 1 then
      pk.x = pk.x + (dx / d) * 210 * dt
      pk.y = pk.y + (dy / d) * 210 * dt
    end
    if d < 26 then
      if pk.kind == "heal" then
        world.hp = math.min(world.maxHp, world.hp + 22)
        addFloatingText(world, world.feetX, world.feetY - 24, "+22 HP", { 0.35, 1.0, 0.52 })
      else
        world.lanternEnergy = math.min(world.maxEnergy, world.lanternEnergy + 30)
        Combat.gainXp(world, 15)
        addFloatingText(world, world.feetX, world.feetY - 24, "+LUZ / +15 XP", { 1.0, 0.88, 0.38 })
      end
      if world.audio then world.audio:playSfx("pickup") end
      table.remove(world.pickups, i)
    elseif pk.life <= 0 then
      table.remove(world.pickups, i)
    end
  end

  -- Actualización de enemigos (IA FSM completa, sin caminar en bucle en el sitio)
  for _, e in ipairs(world.enemies) do
    e.animTime = e.animTime + dt
    e.hitFlash = math.max(0, e.hitFlash - dt)
    local arch = e.arch

    -- Retroceso (knockback) con colisión segura
    if math.abs(e.vx) > 2 or math.abs(e.vy) > 2 then
      local nx, ny = e.x + e.vx * dt, e.y + e.vy * dt
      if tryMove(world.scene, nx, e.y, arch.radius) then e.x = nx end
      if tryMove(world.scene, e.x, ny, arch.radius) then e.y = ny end
      e.vx, e.vy = e.vx * 0.82, e.vy * 0.82
    end

    if e.dead then
      e.stateTimer = e.stateTimer + dt
      local deathClip = e.clips.death
      local idx = math.min(#deathClip, 1 + math.floor(e.stateTimer * 8))
      e.entity.material = deathClip[idx]
      if e.stateTimer > (#deathClip / 8) + 0.5 then
        e.fade = math.max(0, e.fade - dt * 1.4)
        e.entity.color = { 1, 1, 1, e.fade }
        if e.light then
          removeLight(world.lights, e.light)
          e.light = nil
        end
      end
      TopDown.place(e.entity, e.x, e.y, arch.pivot)
    elseif e.state == "dormant" then
      e.entity.material = e.clips.idle[1]
      e.entity.color = { 0.65, 0.82, 1.0, 0.9 }
      TopDown.place(e.entity, e.x, e.y, arch.pivot)
    else
      local pdx, pdy = world.feetX - e.x, world.feetY - e.y
      local pDist = math.sqrt(pdx * pdx + pdy * pdy)
      local phase2 = e.boss and (e.hp < e.maxHp * 0.5)
      local speedMul = phase2 and 1.28 or 1.0

      if e.state == "windup" then
        e.stateTimer = e.stateTimer - dt
        e.facing = Combat.facingFromVector(pdx, pdy, e.facing)
        e.entity.material = e.clips.attack[1]
        if e.stateTimer <= 0 then
          e.state = "attack"
          e.stateTimer = arch.attackDur
          e.attackHitDone = false
        end
      elseif e.state == "attack" then
        e.stateTimer = e.stateTimer - dt
        local atk = e.clips.attack
        local progress = 1 - math.max(0, e.stateTimer / arch.attackDur)
        local idx = math.min(#atk, 1 + math.floor(progress * #atk))
        e.entity.material = atk[idx]

        if not e.attackHitDone and progress >= 0.45 then
          e.attackHitDone = true
          local dirX, dirY = pDist > 1 and pdx / pDist or 0, pDist > 1 and pdy / pDist or 1
          if arch.style == "ranged_orb" then
            spawnEnemyProjectile(world, e.x, e.y - 20, dirX, dirY, 275, arch.damage, { 0.76, 0.34, 1.0 })
          elseif arch.style == "ranged_burst" then
            for _, off in ipairs({ -0.22, 0.22 }) do
              local c, s = math.cos(off), math.sin(off)
              spawnEnemyProjectile(world, e.x, e.y - 20, dirX * c - dirY * s, dirX * s + dirY * c, 300, arch.damage, { 0.30, 0.84, 1.0 })
            end
          elseif arch.style == "boss_slam" then
            local slamR = phase2 and 175 or 145
            if world.effek then
              world.effek:spawnRing(e.x, e.y, { radius = slamR, duration = 0.45, color = { 0.28, 0.90, 1.0 }, thickness = 0.24 })
            end
            world.waves[#world.waves + 1] = {
              x = e.x, y = e.y, radius = 14, maxRadius = slamR, life = 0.40, maxLife = 0.40, color = { 0.28, 0.90, 1.0 },
            }
            addFlashLight(world, e.x, e.y - 10, { 0.26, 0.88, 1.0 }, 340, 1.8, 0.35)
            world.camera:shake(10, 0.28)
            if world.audio then world.audio:playSfx("boss_slam", nil, 0.04) end
            if pDist <= slamR then damagePlayer(world, arch.damage, dirX * 260, dirY * 260) end
          else
            if arch.style == "leap" then
              e.vx, e.vy = dirX * 210, dirY * 210
            end
            if pDist <= arch.range + 22 then
              damagePlayer(world, arch.damage, dirX * 180, dirY * 180)
            end
          end
        end

        if e.stateTimer <= 0 then
          e.state = "recover"
          e.stateTimer = arch.recover * (phase2 and 0.72 or 1.0)
        end
      elseif e.state == "recover" then
        e.stateTimer = e.stateTimer - dt
        e.entity.material = arch.hasTrueIdle and e.clips.idle[1 + math.floor(e.animTime * 5) % #e.clips.idle] or e.clips.idle[1]
        if e.stateTimer <= 0 then e.state = "chase" end
      else
        -- Patrulla con pausas naturales vs Persecución / Kiting
        local aggro = pDist <= arch.detect or e.boss
        local moveX, moveY = 0, 0
        if aggro and not world.gameOver then
          e.state = "chase"
          e.waitTimer = 0
          if pDist <= arch.range then
            if arch.minRange and pDist < arch.minRange then
              moveX, moveY = -pdx / math.max(1, pDist), -pdy / math.max(1, pDist)
            else
              e.state = "windup"
              e.stateTimer = arch.windup * (phase2 and 0.78 or 1.0)
            end
          else
            moveX, moveY = pdx / math.max(1, pDist), pdy / math.max(1, pDist)
          end
        else
          e.state = "patrol"
          if e.waitTimer > 0 then
            e.waitTimer = e.waitTimer - dt
          else
            local wp = e.waypoints[e.wpIndex]
            local dx, dy = wp[1] - e.x, wp[2] - e.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 12 then
              e.wpIndex = (e.wpIndex % #e.waypoints) + 1
              e.waitTimer = 1.4 + (e.id % 3) * 0.45
            else
              moveX, moveY = dx / d, dy / d
            end
          end
        end

        local prevX, prevY = e.x, e.y
        if math.abs(moveX) > 0.01 or math.abs(moveY) > 0.01 then
          local sp = arch.speed * speedMul * (e.state == "patrol" and 0.56 or 1.0)
          local nx, ny = e.x + moveX * sp * dt, e.y + moveY * sp * dt
          if tryMove(world.scene, nx, e.y, arch.radius) then e.x = nx end
          if tryMove(world.scene, e.x, ny, arch.radius) then e.y = ny end
          e.facing = Combat.facingFromVector(moveX, moveY, e.facing)
        end

        local moved = math.sqrt((e.x - prevX) ^ 2 + (e.y - prevY) ^ 2)
        if moved > 0.35 then
          e.stuckTimer = 0
          local clip = (e.kind == "slime" and e.state == "chase" and e.clips.jump)
            or e.clips["walk_" .. e.facing] or e.clips.idle
          e.entity.material = clip[1 + math.floor(e.animTime * arch.fps) % #clip]
        else
          -- Quieto de verdad: nunca animar pasos en bucle si no se desplaza
          if e.state == "patrol" and e.waitTimer <= 0 then
            e.stuckTimer = e.stuckTimer + dt
            if e.stuckTimer > 0.35 then
              e.wpIndex = (e.wpIndex % #e.waypoints) + 1
              e.stuckTimer = 0
              e.waitTimer = 0.8
            end
          end
          if arch.hasTrueIdle then
            e.entity.material = e.clips.idle[1 + math.floor(e.animTime * 5) % #e.clips.idle]
          else
            local standClip = e.clips["walk_" .. e.facing] or e.clips.idle
            e.entity.material = standClip[1]
          end
        end
      end

      -- Hit flash blanco al recibir daño
      if e.hitFlash > 0 then
        e.entity.color = { 1.8, 1.8, 1.8, 1 }
      elseif e.state == "windup" then
        e.entity.color = { 1.35, 0.90, 0.90, 1 }
      else
        e.entity.color = nil
      end

      local bob = e.kind == "wildfire" and math.sin(world.time * 4.5 + e.id) * 5 or 0
      TopDown.place(e.entity, e.x, e.y, arch.pivot + bob)
      if e.light then e.light.x, e.light.y = e.x, e.y - 24 end
    end
  end
end

return Combat
