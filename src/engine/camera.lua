-- Cámara 2-D ortográfica con seguimiento suave, zoom anclado y límites de mundo.
local evol = require("src.engine.evol")
local Camera = {}
Camera.__index = Camera

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi else return v end
end

function Camera.new(opts)
  opts = opts or {}
  local self = setmetatable({
    x = opts.x or 0,
    y = opts.y or 0,
    zoom = opts.zoom or 1,
    minZoom = opts.minZoom or 0.5,
    maxZoom = opts.maxZoom or 2.0,
    viewportWidth = opts.width or evol.graphics.getWidth(),
    viewportHeight = opts.height or evol.graphics.getHeight(),
    bounds = nil, -- { x, y, w, h }
    followSpeed = opts.followSpeed or 0,
    deadZoneW = opts.deadZoneW or 0,
    deadZoneH = opts.deadZoneH or 0,
    lookAhead = opts.lookAhead or 0,
    lookAheadSpeed = opts.lookAheadSpeed or 5,
    _lookX = 0,
    _lookY = 0,
    _lastTargetX = nil,
    _lastTargetY = nil,
    virtualCameras = {},
    _blend = nil, -- { fromX, fromY, fromZoom, toX, toY, toZoom, timer, duration }
    _shakeTime = 0,
    _shakeDuration = 0,
    _shakeStrength = 0,
    _shakeX = 0,
    _shakeY = 0,
    _time = 0,
  }, Camera)
  if opts.bounds then self:setBounds(opts.bounds) end
  self.zoom = clamp(self.zoom, self.minZoom, self.maxZoom)
  self:clampToBounds()
  return self
end

function Camera:setViewport(w, h)
  self.viewportWidth = math.max(1, w)
  self.viewportHeight = math.max(1, h)
  self:clampToBounds()
end

function Camera:setBounds(bounds)
  assert(bounds == nil or (bounds.w and bounds.h), "bounds debe ser { x, y, w, h }")
  self.bounds = bounds
  self:clampToBounds()
end

function Camera:clampToBounds()
  local b = self.bounds
  if not b then return end
  local halfW = self.viewportWidth / (2 * self.zoom)
  local halfH = self.viewportHeight / (2 * self.zoom)
  if b.w <= halfW * 2 then
    self.x = b.x + b.w * 0.5
  else
    self.x = clamp(self.x, b.x + halfW, b.x + b.w - halfW)
  end
  if b.h <= halfH * 2 then
    self.y = b.y + b.h * 0.5
  else
    self.y = clamp(self.y, b.y + halfH, b.y + b.h - halfH)
  end
end

function Camera:attach()
  evol.graphics.push()
  evol.graphics.translate(self.viewportWidth * 0.5 + self._shakeX, self.viewportHeight * 0.5 + self._shakeY)
  evol.graphics.scale(self.zoom, self.zoom)
  evol.graphics.translate(-self.x, -self.y)
end

function Camera:detach()
  evol.graphics.pop()
end

-- Rectángulo del mundo visible, opcionalmente ampliado por `padding` (unidades del mundo).
function Camera:getVisibleBounds(padding)
  padding = padding or 0
  local halfW = self.viewportWidth / (2 * self.zoom) + padding
  local halfH = self.viewportHeight / (2 * self.zoom) + padding
  return {
    x = self.x - halfW,
    y = self.y - halfH,
    w = halfW * 2,
    h = halfH * 2,
  }
end

function Camera:toWorld(sx, sy)
  local wx = (sx - self.viewportWidth * 0.5 - self._shakeX) / self.zoom + self.x
  local wy = (sy - self.viewportHeight * 0.5 - self._shakeY) / self.zoom + self.y
  return wx, wy
end

function Camera:toScreen(wx, wy)
  local sx = (wx - self.x) * self.zoom + self.viewportWidth * 0.5 + self._shakeX
  local sy = (wy - self.y) * self.zoom + self.viewportHeight * 0.5 + self._shakeY
  return sx, sy
end

function Camera:setZoom(zoom, anchorScreenX, anchorScreenY)
  local newZoom = clamp(zoom, self.minZoom, self.maxZoom)
  if anchorScreenX and anchorScreenY then
    local beforeX, beforeY = self:toWorld(anchorScreenX, anchorScreenY)
    self.zoom = newZoom
    local afterX, afterY = self:toWorld(anchorScreenX, anchorScreenY)
    self.x = self.x + (beforeX - afterX)
    self.y = self.y + (beforeY - afterY)
  else
    self.zoom = newZoom
  end
  self:clampToBounds()
end

function Camera:moveTo(x, y)
  self.x = x
  self.y = y
  self:clampToBounds()
end

-- Sigue un objetivo con suavizado exponencial, Dead Zone (zona muerta) y Look-Ahead opcionales.
function Camera:follow(tx, ty, dt, speed)
  speed = speed or self.followSpeed
  dt = dt or 0

  -- Look-Ahead según la dirección de desplazamiento del objetivo
  if (self.lookAhead or 0) > 0 and dt > 0 and self._lastTargetX then
    local vx = (tx - self._lastTargetX) / dt
    local vy = (ty - self._lastTargetY) / dt
    local mag = math.sqrt(vx * vx + vy * vy)
    local goalLX, goalLY = 0, 0
    if mag > 5 then
      goalLX = (vx / mag) * self.lookAhead
      goalLY = (vy / mag) * self.lookAhead
    end
    local la = 1 - math.exp(-(self.lookAheadSpeed or 5) * dt)
    self._lookX = self._lookX + (goalLX - self._lookX) * la
    self._lookY = self._lookY + (goalLY - self._lookY) * la
  else
    self._lookX, self._lookY = 0, 0
  end
  self._lastTargetX, self._lastTargetY = tx, ty

  local targetX = tx + self._lookX
  local targetY = ty + self._lookY

  -- Zona muerta (Dead Zone): la cámara solo se desplaza si el objetivo sale de la caja central
  local halfDW = (self.deadZoneW or 0) * 0.5
  local halfDH = (self.deadZoneH or 0) * 0.5
  local desiredX, desiredY = self.x, self.y
  if halfDW <= 0 then
    desiredX = targetX
  elseif targetX > self.x + halfDW then
    desiredX = targetX - halfDW
  elseif targetX < self.x - halfDW then
    desiredX = targetX + halfDW
  end
  if halfDH <= 0 then
    desiredY = targetY
  elseif targetY > self.y + halfDH then
    desiredY = targetY - halfDH
  elseif targetY < self.y - halfDH then
    desiredY = targetY + halfDH
  end

  if speed <= 0 or dt <= 0 then
    self.x = desiredX
    self.y = desiredY
  else
    local alpha = 1 - math.exp(-speed * dt)
    self.x = self.x + (desiredX - self.x) * alpha
    self.y = self.y + (desiredY - self.y) * alpha
  end
  self:clampToBounds()
end

-- === Cámaras Virtuales con Prioridad y Blend suave (estilo Cinemachine 2D) ===

function Camera:addVirtualCamera(id, cfg)
  assert(type(id) == "string", "addVirtualCamera requiere id string")
  cfg = cfg or {}
  local vcam = {
    id = id,
    x = cfg.x,
    y = cfg.y,
    zoom = cfg.zoom or 1,
    priority = cfg.priority or 10,
    active = cfg.active ~= false,
    blendDuration = cfg.blendDuration or 0.6,
  }
  self.virtualCameras[id] = vcam
  return vcam
end

function Camera:getActiveVirtualCamera()
  local best = nil
  for _, vcam in pairs(self.virtualCameras) do
    if vcam.active and (not best or vcam.priority > best.priority) then
      best = vcam
    end
  end
  return best
end

function Camera:blendTo(target, duration)
  target = target or {}
  self._blend = {
    fromX = self.x,
    fromY = self.y,
    fromZoom = self.zoom,
    toX = target.x or self.x,
    toY = target.y or self.y,
    toZoom = clamp(target.zoom or self.zoom, self.minZoom, self.maxZoom),
    timer = 0,
    duration = math.max(0.02, duration or target.blendDuration or 0.6),
  }
end

function Camera:activateVirtualCamera(id, duration)
  local vcam = self.virtualCameras[id]
  if not vcam then return false end
  vcam.active = true
  self:blendTo(vcam, duration or vcam.blendDuration)
  return true
end

function Camera:shake(strength, duration)
  self._shakeStrength = math.max(self._shakeStrength, strength)
  self._shakeDuration = duration
  self._shakeTime = duration
end

function Camera:update(dt)
  self._time = self._time + dt
  if self._blend then
    local b = self._blend
    b.timer = b.timer + dt
    local t = clamp(b.timer / b.duration, 0, 1)
    -- Smoothstep cúbico para transiciones cinematográficas suaves
    local s = t * t * (3 - 2 * t)
    self.x = b.fromX + (b.toX - b.fromX) * s
    self.y = b.fromY + (b.toY - b.fromY) * s
    self.zoom = clamp(b.fromZoom + (b.toZoom - b.fromZoom) * s, self.minZoom, self.maxZoom)
    self:clampToBounds()
    if t >= 1 then self._blend = nil end
  end
  if self._shakeTime > 0 and self._shakeDuration > 0 then
    self._shakeTime = math.max(0, self._shakeTime - dt)
    local k = self._shakeTime / self._shakeDuration
    local angle = self._time * 91.7
    self._shakeX = math.cos(angle) * self._shakeStrength * k
    self._shakeY = math.sin(angle * 1.31) * self._shakeStrength * k
    if self._shakeTime <= 0 then
      self._shakeStrength = 0
      self._shakeX, self._shakeY = 0, 0
    end
  end
end

return Camera
