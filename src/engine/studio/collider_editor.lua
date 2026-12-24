-- EVOL Studio — Editor Visual de Colliders 2D estilo Unity (Edit Collider en Scene View)
-- Soporta BoxCollider2D, CircleCollider2D, CapsuleCollider2D (Vertical/Horizontal), Is Trigger y Auto-Fit.
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local ColliderEditor = {}
ColliderEditor.__index = ColliderEditor

function ColliderEditor.new()
  return setmetatable({
    active = false,
    dragging = nil, -- { entity, handle, startWX, startWY, orig }
    hoverHandle = nil,
  }, ColliderEditor)
end

local function cloneC2(c2)
  return {
    kind = c2.kind or "circle",
    offsetX = c2.offsetX or 0,
    offsetY = c2.offsetY or 0,
    w = c2.w or 36,
    h = c2.h or 36,
    radius = c2.radius or 18,
    direction = c2.direction or "vertical",
    isTrigger = c2.isTrigger == true,
  }
end

function ColliderEditor.ensureCollider(e)
  if not e then return nil end
  if not e.collider2D then
    local r = e.collisionRadius or 18
    e.collider2D = {
      kind = "circle",
      offsetX = 0,
      offsetY = e.collisionOffsetY or 0,
      radius = r,
      w = math.max(16, math.floor(r * 2)),
      h = math.max(16, math.floor(r * 2)),
      direction = "vertical",
      isTrigger = false,
    }
  end
  return e.collider2D
end

--- Auto-ajusta el collider a las dimensiones visibles del sprite (material o image).
function ColliderEditor.autoFit(e)
  if not e then return nil end
  local c2 = ColliderEditor.ensureCollider(e)
  local sc = e.scale or 1
  local sw, sh = 48, 48
  if e.material and e.material.width and e.material.height then
    sw, sh = e.material.width * sc, e.material.height * sc
  elseif e.image and e.image.getDimensions then
    local iw, ih = e.image:getDimensions()
    sw, sh = iw * sc, ih * sc
  end
  c2.offsetX = 0
  if c2.kind == "box" then
    c2.w = math.max(12, math.floor(sw * 0.72 + 0.5))
    c2.h = math.max(12, math.floor(sh * 0.42 + 0.5))
    c2.offsetY = math.floor(sh * 0.12)
  elseif c2.kind == "capsule" then
    c2.w = math.max(12, math.floor(sw * 0.52 + 0.5))
    c2.h = math.max(16, math.floor(sh * 0.72 + 0.5))
    c2.offsetY = 0
  else
    c2.radius = math.max(8, math.floor(math.min(sw, sh) * 0.30 + 0.5))
    c2.offsetY = math.floor(sh * 0.08)
  end
  e.collisionOffsetY = c2.offsetY
  e.collisionRadius = (c2.kind == "circle") and c2.radius or (math.max(c2.w, c2.h) * 0.5)
  e.solid = true
  return c2
end

--- Dibuja la forma del collider 2D (Box, Circle o Capsule) en Scene View.
function ColliderEditor.drawColliderShape(g, cam, e, isSelectedEdit)
  local zoom = (cam and cam.zoom) or 1
  local c2 = e.collider2D
  local ox = (c2 and c2.offsetX) or 0
  local oy = (c2 and c2.offsetY) or (e.collisionOffsetY or 0)
  local cx, cy = cam:toScreen((e.x or 0) + ox, (e.y or 0) + oy)
  local isTrig = c2 and c2.isTrigger == true
  local col = isTrig and C.cyan or C.green
  local fillA = isSelectedEdit and 0.22 or 0.13
  local lineA = isSelectedEdit and 1.00 or 0.84
  g.setLineWidth(isSelectedEdit and 1.8 or 1.2)

  if c2 and c2.kind == "box" then
    local bw = (c2.w or 32) * zoom
    local bh = (c2.h or 32) * zoom
    g.setColor(col[1], col[2], col[3], fillA)
    g.rectangle("fill", cx - bw * 0.5, cy - bh * 0.5, bw, bh)
    g.setColor(col[1], col[2], col[3], lineA)
    g.rectangle("line", cx - bw * 0.5, cy - bh * 0.5, bw, bh)
  elseif c2 and c2.kind == "capsule" then
    local bw = (c2.w or 28) * zoom
    local bh = (c2.h or 44) * zoom
    local r = math.min(bw, bh) * 0.5
    g.setColor(col[1], col[2], col[3], fillA)
    g.rectangle("fill", cx - bw * 0.5, cy - bh * 0.5, bw, bh, r, r)
    g.setColor(col[1], col[2], col[3], lineA)
    g.rectangle("line", cx - bw * 0.5, cy - bh * 0.5, bw, bh, r, r)
  else
    local r = ((c2 and c2.radius) or e.collisionRadius or 16) * zoom
    g.setColor(col[1], col[2], col[3], fillA)
    g.circle("fill", cx, cy, r)
    g.setColor(col[1], col[2], col[3], lineA)
    g.circle("line", cx, cy, r)
  end
end

function ColliderEditor:_getHandles(cam, e)
  local c2 = ColliderEditor.ensureCollider(e)
  local zoom = (cam and cam.zoom) or 1
  local cx, cy = cam:toScreen((e.x or 0) + (c2.offsetX or 0), (e.y or 0) + (c2.offsetY or 0))
  if c2.kind == "box" or c2.kind == "capsule" then
    local hw = (c2.w or 32) * 0.5 * zoom
    local hh = (c2.h or 32) * 0.5 * zoom
    return {
      { id = "left",   x = cx - hw, y = cy },
      { id = "right",  x = cx + hw, y = cy },
      { id = "top",    x = cx,      y = cy - hh },
      { id = "bottom", x = cx,      y = cy + hh },
      { id = "center", x = cx,      y = cy },
    }
  else
    local r = (c2.radius or e.collisionRadius or 16) * zoom
    return {
      { id = "right",  x = cx + r, y = cy },
      { id = "left",   x = cx - r, y = cy },
      { id = "top",    x = cx,     y = cy - r },
      { id = "bottom", x = cx,     y = cy + r },
      { id = "center", x = cx,     y = cy },
    }
  end
end

function ColliderEditor:drawHandles(g, cam, e)
  if not (self.active and e and cam and cam.toScreen) then return end
  ColliderEditor.drawColliderShape(g, cam, e, true)
  local handles = self:_getHandles(cam, e)
  for _, h in ipairs(handles) do
    local isHov = (self.hoverHandle == h.id) or (self.dragging and self.dragging.handle == h.id)
    local sz = (h.id == "center") and 5 or (isHov and 6 or 4.5)
    g.setColor(h.id == "center" and C.amber or (isHov and { 1, 1, 1, 1 } or C.green))
    g.rectangle("fill", h.x - sz, h.y - sz, sz * 2, sz * 2, 1, 1)
    g.setColor(0.05, 0.08, 0.06, 1)
    g.setLineWidth(1)
    g.rectangle("line", h.x - sz, h.y - sz, sz * 2, sz * 2, 1, 1)
  end
end

function ColliderEditor:mousepressed(sx, sy, button, cam, e)
  if not (self.active and button == 1 and e and cam and cam.toScreen) then return false end
  local handles = self:_getHandles(cam, e)
  for _, h in ipairs(handles) do
    if math.abs(sx - h.x) <= 9 and math.abs(sy - h.y) <= 9 then
      local c2 = ColliderEditor.ensureCollider(e)
      local wx, wy = cam:toWorld(sx, sy)
      self.dragging = {
        entity = e,
        handle = h.id,
        startWX = wx,
        startWY = wy,
        orig = cloneC2(c2),
      }
      return true
    end
  end
  return false
end

function ColliderEditor:mousemoved(sx, sy, cam, e, snapSize, altDown, ctrlDown)
  if not (self.active and e and cam and cam.toScreen) then return false end
  if self.dragging then
    local d = self.dragging
    local c2 = ColliderEditor.ensureCollider(d.entity)
    local wx, wy = cam:toWorld(sx, sy)
    local dx = wx - d.startWX
    local dy = wy - d.startWY
    if ctrlDown and snapSize and snapSize > 0 then
      local step = math.max(2, math.floor(snapSize * 0.25))
      dx = math.floor(dx / step + 0.5) * step
      dy = math.floor(dy / step + 0.5) * step
    end
    local o = d.orig
    if d.handle == "center" then
      c2.offsetX = math.floor(o.offsetX + dx + 0.5)
      c2.offsetY = math.floor(o.offsetY + dy + 0.5)
    elseif c2.kind == "box" or c2.kind == "capsule" then
      if d.handle == "right" then
        if altDown then
          c2.w = math.max(8, math.floor(o.w + dx * 2 + 0.5))
          c2.offsetX = o.offsetX
        else
          c2.w = math.max(8, math.floor(o.w + dx + 0.5))
          c2.offsetX = math.floor(o.offsetX + (c2.w - o.w) * 0.5 + 0.5)
        end
      elseif d.handle == "left" then
        if altDown then
          c2.w = math.max(8, math.floor(o.w - dx * 2 + 0.5))
          c2.offsetX = o.offsetX
        else
          c2.w = math.max(8, math.floor(o.w - dx + 0.5))
          c2.offsetX = math.floor(o.offsetX - (c2.w - o.w) * 0.5 + 0.5)
        end
      elseif d.handle == "bottom" then
        if altDown then
          c2.h = math.max(8, math.floor(o.h + dy * 2 + 0.5))
          c2.offsetY = o.offsetY
        else
          c2.h = math.max(8, math.floor(o.h + dy + 0.5))
          c2.offsetY = math.floor(o.offsetY + (c2.h - o.h) * 0.5 + 0.5)
        end
      elseif d.handle == "top" then
        if altDown then
          c2.h = math.max(8, math.floor(o.h - dy * 2 + 0.5))
          c2.offsetY = o.offsetY
        else
          c2.h = math.max(8, math.floor(o.h - dy + 0.5))
          c2.offsetY = math.floor(o.offsetY - (c2.h - o.h) * 0.5 + 0.5)
        end
      end
    else
      -- Circle: ajustar radio desde el centro del collider
      local cx = (d.entity.x or 0) + o.offsetX
      local cy = (d.entity.y or 0) + o.offsetY
      local dist = math.sqrt((wx - cx) ^ 2 + (wy - cy) ^ 2)
      if ctrlDown and snapSize and snapSize > 0 then
        local step = math.max(2, math.floor(snapSize * 0.25))
        dist = math.floor(dist / step + 0.5) * step
      end
      c2.radius = math.max(4, math.min(256, math.floor(dist + 0.5)))
    end
    d.entity.collisionOffsetY = c2.offsetY
    d.entity.collisionRadius = (c2.kind == "circle") and c2.radius or (math.max(c2.w, c2.h) * 0.5)
    return true
  end

  self.hoverHandle = nil
  local handles = self:_getHandles(cam, e)
  for _, h in ipairs(handles) do
    if math.abs(sx - h.x) <= 9 and math.abs(sy - h.y) <= 9 then
      self.hoverHandle = h.id
      break
    end
  end
  return false
end

function ColliderEditor:mousereleased()
  if not self.dragging then return nil end
  local d = self.dragging
  self.dragging = nil
  local ent = d.entity
  local before = d.orig
  local after = cloneC2(ColliderEditor.ensureCollider(ent))
  return {
    label = "Editar Collider2D",
    undo = function()
      ent.collider2D = cloneC2(before)
      ent.collisionOffsetY = before.offsetY
      ent.collisionRadius = (before.kind == "circle") and before.radius or (math.max(before.w, before.h) * 0.5)
    end,
    redo = function()
      ent.collider2D = cloneC2(after)
      ent.collisionOffsetY = after.offsetY
      ent.collisionRadius = (after.kind == "circle") and after.radius or (math.max(after.w, after.h) * 0.5)
    end,
  }
end

return ColliderEditor
