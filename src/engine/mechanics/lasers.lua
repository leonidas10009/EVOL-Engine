-- EVOL Engine — Sistema Óptico y Raycasting Láser 2D (`evol.LaserOptics`)
-- Emisores continuos, espejos rotables con reflexión especular, oclusión por muros/puertas/cajas
-- y receptores fotoeléctricos integrables directamente con `evol.SignalNetwork`.

local Geometry = require("src.engine.mechanics.geometry")

local LaserOptics = {}
LaserOptics.__index = LaserOptics

local cos, sin, sqrt, pi = math.cos, math.sin, math.sqrt, math.pi

function LaserOptics.new(opts)
  opts = opts or {}
  return setmetatable({
    emitters = {},
    mirrors = {},
    receivers = {},
    beams = {},
    maxBounces = opts.maxBounces or 8,
    maxDist = opts.maxDist or 1400,
    signals = opts.signals, -- SignalNetwork opcional
  }, LaserOptics)
end

function LaserOptics:addEmitter(em)
  em.angle = em.angle or 0
  em.color = em.color or { 1.0, 0.25, 0.38 }
  if em.enabled == nil then em.enabled = true end
  self.emitters[#self.emitters + 1] = em
  return em
end

function LaserOptics:addMirror(mir)
  mir.angle = mir.angle or 0
  mir.len = mir.len or 46
  self.mirrors[#self.mirrors + 1] = mir
  return mir
end

function LaserOptics:addReceiver(rec)
  rec.r = rec.r or 20
  rec.hit = false
  self.receivers[#self.receivers + 1] = rec
  return rec
end

function LaserOptics:rotateMirror(mir, stepRad)
  if not mir then return end
  mir.angle = (mir.angle + (stepRad or (pi * 0.25))) % pi
  return mir.angle
end

-- Función estática reutilizable (útil si el juego gestiona sus propias tablas)
function LaserOptics.compute(emitters, mirrors, receivers, walls, doors, crates, maxBounces, maxDist)
  for _, rec in ipairs(receivers or {}) do rec.hit = false end
  local beams = {}
  maxBounces = maxBounces or 8
  maxDist = maxDist or 1400

  for _, em in ipairs(emitters or {}) do
    if em.enabled ~= false then
      local ox, oy = em.x, em.y
      local dx, dy = cos(em.angle), sin(em.angle)
      local color = em.color or { 1.0, 0.25, 0.35 }

      for _ = 1, maxBounces do
        local bestT = maxDist
        local hitKind, hitObj = nil, nil
        local hitNx, hitNy = 0, 0

        for _, w in ipairs(walls or {}) do
          local t, nx, ny = Geometry.raycastRect(ox, oy, dx, dy, w, bestT)
          if t and t < bestT then bestT, hitKind, hitObj, hitNx, hitNy = t, "wall", w, nx, ny end
        end
        for _, d in ipairs(doors or {}) do
          if not d.open then
            local t, nx, ny = Geometry.raycastRect(ox, oy, dx, dy, d, bestT)
            if t and t < bestT then bestT, hitKind, hitObj, hitNx, hitNy = t, "door", d, nx, ny end
          end
        end
        for _, c in ipairs(crates or {}) do
          if not c.broken then
            local r = { x = c.x - c.w * 0.5, y = c.y - c.h * 0.5, w = c.w, h = c.h }
            local t, nx, ny = Geometry.raycastRect(ox, oy, dx, dy, r, bestT)
            if t and t < bestT then bestT, hitKind, hitObj, hitNx, hitNy = t, "crate", c, nx, ny end
          end
        end
        for _, rec in ipairs(receivers or {}) do
          local r = { x = rec.x - rec.r, y = rec.y - rec.r, w = rec.r * 2, h = rec.r * 2 }
          local t, nx, ny = Geometry.raycastRect(ox, oy, dx, dy, r, bestT)
          if t and t < bestT then bestT, hitKind, hitObj, hitNx, hitNy = t, "receiver", rec, nx, ny end
        end
        for _, mir in ipairs(mirrors or {}) do
          local half = (mir.len or 36) * 0.5
          local mx, my = cos(mir.angle) * half, sin(mir.angle) * half
          local t, _, _, nx, ny = Geometry.raycastSegment(ox, oy, dx, dy, mir.x - mx, mir.y - my, mir.x + mx, mir.y + my, bestT)
          if t and t < bestT then bestT, hitKind, hitObj, hitNx, hitNy = t, "mirror", mir, nx, ny end
        end

        local ex, ey = ox + dx * bestT, oy + dy * bestT
        beams[#beams + 1] = { x1 = ox, y1 = oy, x2 = ex, y2 = ey, color = color, hitKind = hitKind }

        if hitKind == "receiver" and hitObj then
          hitObj.hit = true
          break
        elseif hitKind == "mirror" then
          local dot = dx * hitNx + dy * hitNy
          dx = dx - 2 * dot * hitNx
          dy = dy - 2 * dot * hitNy
          local l = sqrt(dx * dx + dy * dy)
          if l > 1e-6 then dx, dy = dx / l, dy / l end
          ox, oy = ex + dx * 1.5, ey + dy * 1.5
        else
          break
        end
      end
    end
  end

  return beams
end

function LaserOptics:solve(walls, doors, crates)
  self.beams = LaserOptics.compute(self.emitters, self.mirrors, self.receivers, walls, doors, crates, self.maxBounces, self.maxDist)
  if self.signals then
    for _, rec in ipairs(self.receivers) do
      if rec.signal then self.signals:set(rec.signal, rec.hit) end
    end
  end
  return self.beams
end

function LaserOptics:draw(g)
  for _, b in ipairs(self.beams) do
    g.setColor(b.color[1], b.color[2], b.color[3], 0.28)
    g.setLineWidth(8)
    g.line(b.x1, b.y1, b.x2, b.y2)
    g.setColor(1, 0.85, 0.90, 0.95)
    g.setLineWidth(2.2)
    g.line(b.x1, b.y1, b.x2, b.y2)
  end
  g.setLineWidth(1.5)
  for _, em in ipairs(self.emitters) do
    g.setColor(em.color[1], em.color[2], em.color[3], 1)
    g.circle("fill", em.x, em.y, 14)
    g.setColor(1, 1, 1, 0.9)
    g.circle("line", em.x, em.y, 14)
  end
  for _, mir in ipairs(self.mirrors) do
    local half = (mir.len or 46) * 0.5
    local mx, my = cos(mir.angle) * half, sin(mir.angle) * half
    g.setColor(0.24, 0.28, 0.36, 0.9)
    g.circle("fill", mir.x, mir.y, 12)
    g.setColor(0.68, 0.92, 1.0, 1)
    g.setLineWidth(5)
    g.line(mir.x - mx, mir.y - my, mir.x + mx, mir.y + my)
    g.setLineWidth(1.5)
  end
  for _, rec in ipairs(self.receivers) do
    g.setColor(rec.hit and { 0.35, 1.0, 0.62 } or { 0.48, 0.26, 0.56 })
    g.circle("fill", rec.x, rec.y, rec.r)
    g.setColor(1, 1, 1, 0.9)
    g.circle("line", rec.x, rec.y, rec.r)
  end
  g.setLineWidth(1)
end

return LaserOptics
