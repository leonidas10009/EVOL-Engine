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

-- Sigue un objetivo con suavizado exponencial (independiente de los FPS).
function Camera:follow(tx, ty, dt, speed)
  speed = speed or self.followSpeed
  if speed <= 0 or dt <= 0 then
    self.x = tx
    self.y = ty
  else
    local alpha = 1 - math.exp(-speed * dt)
    self.x = self.x + (tx - self.x) * alpha
    self.y = self.y + (ty - self.y) * alpha
  end
  self:clampToBounds()
end

function Camera:shake(strength, duration)
  self._shakeStrength = math.max(self._shakeStrength, strength)
  self._shakeDuration = duration
  self._shakeTime = duration
end

function Camera:update(dt)
  self._time = self._time + dt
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
