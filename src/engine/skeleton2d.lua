-- EVOL Engine — Animación Esquelética 2D (Skeleton2D: FK, 2-Bone IK y Keyframes) [P2.2]
-- Sistema de huesos jerárquicos en 2D para personajes articulados y jefes:
--   * Cinemática Directa (FK) padre -> hijo con posición, ángulo y escala
--   * Cinemática Inversa analítica de 2 huesos (2-Bone IK) para extremidades y apuntado
--   * Reproductor de clips por keyframes con interpolación suave y crossfade entre animaciones
--   * Renderizado de sprites adjuntos a huesos y vista de depuración (huesos + articulaciones)

local evol = require("src.engine.evol")

local Skeleton2D = {}
Skeleton2D.__index = Skeleton2D

local cos, sin, acos, atan2, sqrt, max, min = math.cos, math.sin, math.acos, math.atan2, math.sqrt, math.max, math.min

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi end
  return v
end

local function lerpAngle(a, b, t)
  local diff = (b - a + math.pi) % (math.pi * 2) - math.pi
  return a + diff * t
end

function Skeleton2D.new(bonesSpec, opts)
  opts = opts or {}
  local skel = setmetatable({
    x = opts.x or 0,
    y = opts.y or 0,
    scaleX = opts.scaleX or 1,
    scaleY = opts.scaleY or 1,
    bones = {},      -- lista en orden padre -> hijo
    byName = {},     -- name -> bone
    clips = {},      -- name -> { duration, loop, tracks = { boneName = { {t, angle, x, y}, ... } } }
    currentClip = nil,
    prevClip = nil,
    time = 0,
    fadeTimer = 0,
    fadeDuration = 0,
  }, Skeleton2D)

  for _, spec in ipairs(bonesSpec or {}) do
    skel:addBone(spec)
  end
  skel:updatePose()
  return skel
end

function Skeleton2D:addBone(spec)
  assert(spec and spec.name, "Skeleton2D:addBone requiere 'name'")
  local bone = {
    name = spec.name,
    parent = spec.parent, -- nombre del hueso padre o nil
    x = spec.x or 0,
    y = spec.y or 0,
    length = spec.length or 24,
    angle = spec.angle or 0, -- radianes locales
    baseX = spec.x or 0,
    baseY = spec.y or 0,
    baseAngle = spec.angle or 0,
    sprite = spec.sprite,
    ox = spec.ox or 0,
    oy = spec.oy or 0,
    -- Transformación mundial calculada en updatePose()
    wx = 0, wy = 0, wAngle = 0, tipX = 0, tipY = 0,
  }
  self.bones[#self.bones + 1] = bone
  self.byName[bone.name] = bone
  return bone
end

function Skeleton2D:getBone(name)
  return self.byName[name]
end

-- Cinemática Directa (FK): propaga transformaciones padre -> hijo
function Skeleton2D:updatePose()
  for _, b in ipairs(self.bones) do
    local p = b.parent and self.byName[b.parent] or nil
    if not p then
      b.wx = self.x + b.x * self.scaleX
      b.wy = self.y + b.y * self.scaleY
      b.wAngle = b.angle
    else
      local c, s = cos(p.wAngle), sin(p.wAngle)
      local lx, ly = b.x * self.scaleX, b.y * self.scaleY
      b.wx = p.wx + lx * c - ly * s
      b.wy = p.wy + lx * s + ly * c
      b.wAngle = p.wAngle + b.angle
    end
    b.tipX = b.wx + cos(b.wAngle) * b.length * self.scaleX
    b.tipY = b.wy + sin(b.wAngle) * b.length * self.scaleY
  end
end

-- Cinemática Inversa Analítica de 2 Huesos (Ley de Cosenos):
-- Ajusta los ángulos locales de upperName y lowerName para que la punta de lowerName alcance (targetX, targetY).
function Skeleton2D:solveTwoBoneIK(upperName, lowerName, targetX, targetY, flipBend)
  self:updatePose()
  local upper = self.byName[upperName]
  local lower = self.byName[lowerName]
  if not upper or not lower then return false end

  local L1 = max(0.001, upper.length * math.abs(self.scaleX))
  local L2 = max(0.001, lower.length * math.abs(self.scaleX))
  local dx = targetX - upper.wx
  local dy = targetY - upper.wy
  local dist = sqrt(dx * dx + dy * dy)
  local minD = math.abs(L1 - L2) + 0.001
  local maxD = (L1 + L2) - 0.001
  dist = clamp(dist, minD, maxD)

  local cosKnee = clamp((L1 * L1 + L2 * L2 - dist * dist) / (2 * L1 * L2), -1, 1)
  local cosHip = clamp((L1 * L1 + dist * dist - L2 * L2) / (2 * L1 * dist), -1, 1)

  local bendSign = flipBend and -1 or 1
  local kneeAngle = bendSign * (math.pi - acos(cosKnee))
  local targetAngle = atan2(dy, dx)
  local upperWorld = targetAngle - bendSign * acos(cosHip)

  local parentWorld = (upper.parent and self.byName[upper.parent]) and self.byName[upper.parent].wAngle or 0
  upper.angle = upperWorld - parentWorld
  lower.angle = kneeAngle
  self:updatePose()
  return true
end

-- === Clips de animación por keyframes + Crossfade ===

function Skeleton2D:addClip(name, clip)
  assert(type(name) == "string" and type(clip) == "table", "addClip requiere (name, clip)")
  clip.duration = max(0.001, clip.duration or 1.0)
  clip.loop = (clip.loop ~= false)
  self.clips[name] = clip
end

function Skeleton2D:play(name, fadeDuration)
  local clip = self.clips[name]
  if not clip then return false end
  if self.currentClip and fadeDuration and fadeDuration > 0 then
    self.prevClip = { clip = self.currentClip, time = self.time }
    self.fadeDuration = fadeDuration
    self.fadeTimer = 0
  else
    self.prevClip = nil
    self.fadeDuration = 0
  end
  self.currentClip = clip
  self.time = 0
  return true
end

local function sampleTrack(keys, t)
  if not keys or #keys == 0 then return nil end
  if #keys == 1 or t <= keys[1].t then return keys[1] end
  if t >= keys[#keys].t then return keys[#keys] end
  for i = 1, #keys - 1 do
    local k0, k1 = keys[i], keys[i + 1]
    if t >= k0.t and t <= k1.t then
      local span = max(0.0001, k1.t - k0.t)
      local f = (t - k0.t) / span
      return {
        angle = (k0.angle and k1.angle) and lerpAngle(k0.angle, k1.angle, f) or k0.angle,
        x = (k0.x and k1.x) and (k0.x + (k1.x - k0.x) * f) or k0.x,
        y = (k0.y and k1.y) and (k0.y + (k1.y - k0.y) * f) or k0.y,
      }
    end
  end
  return keys[#keys]
end

function Skeleton2D:update(dt)
  dt = dt or 0
  if self.currentClip then
    self.time = self.time + dt
    if self.currentClip.loop then
      self.time = self.time % self.currentClip.duration
    else
      self.time = min(self.time, self.currentClip.duration)
    end

    local blend = 1.0
    if self.prevClip and self.fadeDuration > 0 then
      self.fadeTimer = self.fadeTimer + dt
      blend = clamp(self.fadeTimer / self.fadeDuration, 0, 1)
      if blend >= 1 then self.prevClip = nil end
    end

    for name, keys in pairs(self.currentClip.tracks or {}) do
      local b = self.byName[name]
      if b then
        local cur = sampleTrack(keys, self.time)
        if cur then
          local ang = cur.angle or b.baseAngle
          if self.prevClip and self.prevClip.clip.tracks[name] then
            local prev = sampleTrack(self.prevClip.clip.tracks[name], self.prevClip.time)
            if prev and prev.angle then
              ang = lerpAngle(prev.angle, ang, blend)
            end
          end
          b.angle = ang
          if cur.x then b.x = cur.x end
          if cur.y then b.y = cur.y end
        end
      end
    end
  end
  self:updatePose()
end

function Skeleton2D:draw(camera)
  if not (evol and evol.graphics) then return end
  local g = evol.graphics
  local z = (camera and camera.zoom) or 1
  for _, b in ipairs(self.bones) do
    if b.sprite then
      local sx, sy = camera and camera:toScreen(b.wx, b.wy) or b.wx, b.wy
      g.draw(b.sprite, sx, sy, b.wAngle, self.scaleX * z, self.scaleY * z, b.ox, b.oy)
    end
  end
end

function Skeleton2D:drawDebug(camera)
  if not (evol and evol.graphics) then return end
  local g = evol.graphics
  g.push("all")
  g.setLineWidth(2)
  for _, b in ipairs(self.bones) do
    local x1, y1 = camera and camera:toScreen(b.wx, b.wy) or b.wx, b.wy
    local x2, y2 = camera and camera:toScreen(b.tipX, b.tipY) or b.tipX, b.tipY
    g.setColor(0.32, 0.90, 1.0, 0.92)
    g.line(x1, y1, x2, y2)
    g.setColor(1.0, 0.82, 0.30, 1.0)
    g.circle("fill", x1, y1, 3.5)
  end
  g.pop()
end

return Skeleton2D
