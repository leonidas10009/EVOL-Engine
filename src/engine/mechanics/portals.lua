-- EVOL Engine — Sistema de Portales Bidireccionales 2D (`evol.PortalSystem`)
-- Teletransporta jugadores, proyectiles o cajas entre pares de portales con cooldown anti-bucle.

local Geometry = require("src.engine.mechanics.geometry")

local PortalSystem = {}
PortalSystem.__index = PortalSystem

local max, sin = math.max, math.sin

function PortalSystem.new()
  return setmetatable({
    pairs = {},
  }, PortalSystem)
end

function PortalSystem:addPair(a, b, id)
  a.r = a.r or 24
  b.r = b.r or 24
  a.color = a.color or { 0.22, 0.72, 1.0 }
  b.color = b.color or { 1.0, 0.55, 0.16 }
  local pair = { id = id or ("portal_" .. tostring(#self.pairs + 1)), a = a, b = b }
  self.pairs[#self.pairs + 1] = pair
  return pair
end

function PortalSystem.tryTeleportList(pairsList, ent, dt)
  ent.portalCooldown = max(0, (ent.portalCooldown or 0) - (dt or 0))
  if ent.portalCooldown > 0 then return false end

  for _, pair in ipairs(pairsList or {}) do
    local a, b = pair.a, pair.b
    if Geometry.dist(ent.x, ent.y, a.x, a.y) <= (a.r or 22) then
      ent.x = b.x + (b.exitDx or 0) * 30
      ent.y = b.y + (b.exitDy or 0) * 30
      ent.portalCooldown = 0.55
      return true, a, b
    elseif Geometry.dist(ent.x, ent.y, b.x, b.y) <= (b.r or 22) then
      ent.x = a.x + (a.exitDx or 0) * 30
      ent.y = a.y + (a.exitDy or 0) * 30
      ent.portalCooldown = 0.55
      return true, b, a
    end
  end
  return false
end

function PortalSystem:updateEntity(ent, dt, onTeleport)
  local ok, src, dst = PortalSystem.tryTeleportList(self.pairs, ent, dt)
  if ok and onTeleport then onTeleport(ent, src, dst) end
  return ok, src, dst
end

function PortalSystem:draw(g, time)
  time = time or 0
  for _, pair in ipairs(self.pairs) do
    for _, pt in ipairs({ pair.a, pair.b }) do
      local pulse = 2 * sin(time * 5)
      g.setColor(pt.color[1], pt.color[2], pt.color[3], 0.25)
      g.circle("fill", pt.x, pt.y, pt.r + 7 + pulse)
      g.setColor(pt.color[1], pt.color[2], pt.color[3], 0.92)
      g.setLineWidth(3)
      g.circle("line", pt.x, pt.y, pt.r + pulse * 0.5)
    end
  end
  g.setLineWidth(1)
end

return PortalSystem
