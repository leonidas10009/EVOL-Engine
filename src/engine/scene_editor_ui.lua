-- EVOL Engine — Editor Visual Unificado de Escenas (P2.1)
-- Combina en una sola interfaz reutilizable sobre cualquier World de EVOL Scripting API:
--   * Árbol de Escena (Hierarchy) con selección de GameObjects
--   * Inspector de propiedades en vivo (Transform, Tag, Layer, Active, campos MonoBehaviour)
--   * Gizmos 2D de transformación arrastrables (ejes X rojo / Y verde + arrastre libre)
--   * Historial Undo / Redo y exportación directa a `.evol.json` vía SceneManager

local evol = require("src.engine.evol")
local SceneManager = require("src.engine.scene_manager")

local SceneEditor = {}
SceneEditor.__index = SceneEditor

function SceneEditor.new(world, opts)
  opts = opts or {}
  return setmetatable({
    world = world,
    active = opts.active == true,
    selected = nil,
    dragAxis = nil, -- "x" | "y" | "xy" | nil
    dragStartObj = nil,
    dragStartMouse = nil,
    undoStack = {},
    redoStack = {},
    status = "Editor EVOL listo",
    font = nil,
  }, SceneEditor)
end

function SceneEditor:toggle()
  self.active = not self.active
  return self.active
end

function SceneEditor:select(go)
  self.selected = go
end

function SceneEditor:_pushCommand(cmd)
  self.undoStack[#self.undoStack + 1] = cmd
  self.redoStack = {}
  if #self.undoStack > 64 then table.remove(self.undoStack, 1) end
end

function SceneEditor:moveSelected(newX, newY)
  local go = self.selected
  if not go or go._destroyed then return false end
  local prev = go.transform.position
  local ox, oy = prev.x, prev.y
  if math.abs(ox - newX) < 1e-4 and math.abs(oy - newY) < 1e-4 then return false end
  go.transform.position = evol.Vector2(newX, newY)
  self:_pushCommand({
    kind = "move",
    go = go,
    ox = ox, oy = oy,
    nx = newX, ny = newY,
  })
  return true
end

function SceneEditor:setProperty(target, key, newValue)
  if not target then return false end
  local oldValue = target[key]
  if oldValue == newValue then return false end
  target[key] = newValue
  self:_pushCommand({
    kind = "prop",
    target = target,
    key = key,
    oldValue = oldValue,
    newValue = newValue,
  })
  return true
end

function SceneEditor:undo()
  local cmd = table.remove(self.undoStack)
  if not cmd then return false end
  if cmd.kind == "move" and not cmd.go._destroyed then
    cmd.go.transform.position = evol.Vector2(cmd.ox, cmd.oy)
  elseif cmd.kind == "prop" then
    cmd.target[cmd.key] = cmd.oldValue
  end
  self.redoStack[#self.redoStack + 1] = cmd
  self.status = "Deshacer aplicado"
  return true
end

function SceneEditor:redo()
  local cmd = table.remove(self.redoStack)
  if not cmd then return false end
  if cmd.kind == "move" and not cmd.go._destroyed then
    cmd.go.transform.position = evol.Vector2(cmd.nx, cmd.ny)
  elseif cmd.kind == "prop" then
    cmd.target[cmd.key] = cmd.newValue
  end
  self.undoStack[#self.undoStack + 1] = cmd
  self.status = "Rehacer aplicado"
  return true
end

function SceneEditor:exportJSON(meta)
  if not self.world then return nil end
  local jsonStr = SceneManager.serializeWorld(self.world, meta or { exportedBy = "EVOL SceneEditor" })
  self.status = "Escena exportada (" .. #jsonStr .. " bytes)"
  return jsonStr
end

function SceneEditor:pickObjectAt(wx, wy, radius)
  if not self.world then return nil end
  local best, bestD2 = nil, (radius or 28) ^ 2
  for _, go in ipairs(self.world.objects) do
    if not go._destroyed then
      local p = go.transform.position
      local dx, dy = p.x - wx, p.y - wy
      local d2 = dx * dx + dy * dy
      if d2 <= bestD2 then
        best, bestD2 = go, d2
      end
    end
  end
  return best
end

function SceneEditor:mousepressed(sx, sy, button, camera)
  if not self.active or button ~= 1 then return false end
  local W = (evol and evol.graphics) and evol.graphics.getWidth() or 1280
  -- Panel izquierdo: Hierarchy (x: 10..220)
  if sx >= 10 and sx <= 220 and sy >= 44 and self.world then
    local idx = math.floor((sy - 44) / 22) + 1
    local visible = {}
    for _, go in ipairs(self.world.objects) do
      if not go._destroyed then visible[#visible + 1] = go end
    end
    if visible[idx] then
      self.selected = visible[idx]
      self.status = "Seleccionado: " .. self.selected.name
      return true
    end
  end
  -- Panel derecho: Inspector (x: W-240..W-10)
  if sx >= W - 240 and sx <= W - 10 then
    return true
  end

  if camera and camera.screenToWorld then
    local wx, wy = camera:screenToWorld(sx, sy)
    -- Comprobar gizmos X/Y del objeto seleccionado
    if self.selected and not self.selected._destroyed then
      local p = self.selected.transform.position
      if math.abs(wy - p.y) < 14 and wx >= p.x + 8 and wx <= p.x + 68 then
        self.dragAxis = "x"
        self.dragStartObj = { x = p.x, y = p.y }
        self.dragStartMouse = { x = wx, y = wy }
        return true
      elseif math.abs(wx - p.x) < 14 and wy >= p.y - 68 and wy <= p.y - 8 then
        self.dragAxis = "y"
        self.dragStartObj = { x = p.x, y = p.y }
        self.dragStartMouse = { x = wx, y = wy }
        return true
      end
    end
    local picked = self:pickObjectAt(wx, wy, 32)
    self.selected = picked
    if picked then
      local p = picked.transform.position
      self.dragAxis = "xy"
      self.dragStartObj = { x = p.x, y = p.y }
      self.dragStartMouse = { x = wx, y = wy }
      self.status = "Seleccionado: " .. picked.name
      return true
    end
  end
  return false
end

function SceneEditor:mousemoved(sx, sy, camera)
  if not self.active or not self.dragAxis or not self.selected or not camera or not camera.screenToWorld then
    return false
  end
  local wx, wy = camera:screenToWorld(sx, sy)
  local dx = wx - self.dragStartMouse.x
  local dy = wy - self.dragStartMouse.y
  local nx = (self.dragAxis == "y") and self.dragStartObj.x or (self.dragStartObj.x + dx)
  local ny = (self.dragAxis == "x") and self.dragStartObj.y or (self.dragStartObj.y + dy)
  self.selected.transform.position = evol.Vector2(nx, ny)
  return true
end

function SceneEditor:mousereleased(button)
  if button ~= 1 or not self.dragAxis or not self.selected then return false end
  local cur = self.selected.transform.position
  local ox, oy = self.dragStartObj.x, self.dragStartObj.y
  if math.abs(cur.x - ox) > 1e-3 or math.abs(cur.y - oy) > 1e-3 then
    self:_pushCommand({ kind = "move", go = self.selected, ox = ox, oy = oy, nx = cur.x, ny = cur.y })
  end
  self.dragAxis = nil
  return true
end

function SceneEditor:draw(camera)
  if not self.active or not (evol and evol.graphics) then return end
  local g = evol.graphics
  if not self.font then self.font = g.newFont(12) end
  local W, H = g.getDimensions()
  g.push("all")
  g.setFont(self.font)

  -- 1. Gizmos 2D sobre el objeto seleccionado
  if self.selected and not self.selected._destroyed and camera and camera.toScreen then
    local p = self.selected.transform.position
    local sx, sy = camera:toScreen(p.x, p.y)
    local z = camera.zoom or 1
    local len = 56 * z
    g.setLineWidth(2.5)
    -- Eje X (rojo)
    g.setColor(1.0, 0.28, 0.24, 0.95)
    g.line(sx, sy, sx + len, sy)
    g.circle("fill", sx + len, sy, 4.5)
    -- Eje Y (verde)
    g.setColor(0.28, 0.95, 0.45, 0.95)
    g.line(sx, sy, sx, sy - len)
    g.circle("fill", sx, sy - len, 4.5)
    -- Aro central
    g.setColor(1.0, 0.85, 0.30, 0.90)
    g.circle("line", sx, sy, 14 * z)
  end

  -- 2. Panel izquierdo: Jerarquía de Escena
  local lh = math.min(H - 28, 360)
  g.setColor(0.05, 0.06, 0.10, 0.88)
  g.rectangle("fill", 10, 14, 210, lh, 8, 8)
  g.setColor(0.95, 0.55, 0.22, 0.85)
  g.rectangle("line", 10, 14, 210, lh, 8, 8)
  g.setColor(1, 0.88, 0.52, 1)
  g.print("EVOL Hierarchy", 20, 22)

  local y = 44
  for _, go in ipairs(self.world and self.world.objects or {}) do
    if not go._destroyed and y < lh - 12 then
      if go == self.selected then
        g.setColor(0.95, 0.55, 0.22, 0.30)
        g.rectangle("fill", 14, y - 2, 202, 20, 4, 4)
      end
      g.setColor(go.activeSelf and 0.92 or 0.55, 0.94, 0.98, 1)
      g.print(string.format("%s [%s]", go.name, go.tag), 20, y)
      y = y + 22
    end
  end

  -- 3. Panel derecho: Inspector de Propiedades
  local rx = W - 240
  g.setColor(0.05, 0.06, 0.10, 0.88)
  g.rectangle("fill", rx, 14, 230, 260, 8, 8)
  g.setColor(0.95, 0.55, 0.22, 0.85)
  g.rectangle("line", rx, 14, 230, 260, 8, 8)
  g.setColor(1, 0.88, 0.52, 1)
  g.print("Inspector", rx + 12, 22)
  if self.selected and not self.selected._destroyed then
    local p = self.selected.transform.position
    g.setColor(0.88, 0.92, 0.98, 1)
    g.print("Nombre: " .. self.selected.name, rx + 12, 46)
    g.print("Tag: " .. tostring(self.selected.tag) .. " · Capa: " .. tostring(self.selected.layer), rx + 12, 66)
    g.print(string.format("Pos: (%.1f, %.1f)", p.x, p.y), rx + 12, 86)
    g.print(string.format("Rot: %.1f° · Comp: %d", self.selected.transform.eulerAngles, #self.selected.components), rx + 12, 106)
  else
    g.setColor(0.65, 0.70, 0.78, 0.9)
    g.print("Selecciona un GameObject", rx + 12, 48)
  end

  g.pop()
end

return SceneEditor
