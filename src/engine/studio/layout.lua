-- EVOL Studio — Gestor de Layout, Splitters Arrastrables, Docking Reposicionable y Maximizar Panel (Shift+Space)
local evol = require("src.engine.evol")
local JSON = require("src.util.json")
local Theme = require("src.engine.studio.theme")

local M = Theme.METRICS
local C = Theme.C

local Layout = {}
Layout.__index = Layout

local function clamp(v, lo, hi)
  if hi < lo then return lo end
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function Layout.new(opts)
  opts = opts or {}
  local self = setmetatable({
    leftW = opts.leftW or M.LEFT_W,
    rightW = opts.rightW or M.RIGHT_W,
    botH = opts.botH or M.BOT_H,
    minLeftW = opts.minLeftW or 160,
    maxLeftW = opts.maxLeftW or 440,
    minRightW = opts.minRightW or 220,
    maxRightW = opts.maxRightW or 460,
    minBotH = opts.minBotH or 110,
    maxBotH = opts.maxBotH or 420,
    minViewportW = opts.minViewportW or 320,
    minViewportH = opts.minViewportH or 180,
    splitterHit = opts.splitterHit or 5,
    -- Docking reposicionable estilo Unity: qué panel lógico vive en cada slot
    slots = {
      left = "hierarchy",
      right = "inspector",
      bottom = "dock",
    },
    maximizedPanel = nil, -- nil | "scene" | "hierarchy" | "inspector" | "dock"
    dragging = nil,       -- nil | "left" | "right" | "bottom" (splitter)
    hovered = nil,        -- nil | "left" | "right" | "bottom" (splitter)
    panelDrag = nil,      -- { panel, fromSlot, startX, startY, curX, curY, active, targetSlot }
    savePath = opts.savePath or "evol_studio_layout.json",
  }, Layout)
  return self
end

function Layout:reset()
  self.leftW = M.LEFT_W
  self.rightW = M.RIGHT_W
  self.botH = M.BOT_H
  self.slots = { left = "hierarchy", right = "inspector", bottom = "dock" }
  self.maximizedPanel = nil
  self.dragging = nil
  self.panelDrag = nil
end

function Layout:applyPreset(presetName)
  self.maximizedPanel = nil
  if presetName == "mirrored" then
    self.slots = { left = "inspector", right = "hierarchy", bottom = "dock" }
    self.leftW = 268
    self.rightW = 230
  elseif presetName == "tall" then
    self.slots = { left = "hierarchy", right = "inspector", bottom = "dock" }
    self.leftW = 210
    self.rightW = 300
    self.botH = 148
  else
    self.slots = { left = "hierarchy", right = "inspector", bottom = "dock" }
    self.leftW = M.LEFT_W
    self.rightW = M.RIGHT_W
    self.botH = M.BOT_H
  end
end

--- Mueve un panel a otro slot intercambiándolo con el que ocupaba ese slot (estilo Unity Docking).
function Layout:movePanelToSlot(panelName, targetSlot)
  if targetSlot ~= "left" and targetSlot ~= "right" then return false end
  local fromSlot = nil
  for slot, p in pairs(self.slots) do
    if p == panelName then fromSlot = slot; break end
  end
  if not fromSlot or fromSlot == targetSlot then return false end
  local displaced = self.slots[targetSlot]
  self.slots[targetSlot] = panelName
  self.slots[fromSlot] = displaced
  -- Intercambiar también los anchos preferidos para que Inspector conserve su ancho cómodo
  if (fromSlot == "left" and targetSlot == "right") or (fromSlot == "right" and targetSlot == "left") then
    self.leftW, self.rightW = self.rightW, self.leftW
  end
  self:save()
  return true
end

function Layout:beginPanelDrag(panelName, fromSlot, sx, sy)
  if fromSlot ~= "left" and fromSlot ~= "right" then return false end
  self.panelDrag = {
    panel = panelName,
    fromSlot = fromSlot,
    startX = sx, startY = sy,
    curX = sx, curY = sy,
    active = false,
    targetSlot = nil,
  }
  return true
end

function Layout:updatePanelDrag(sx, sy, W, H)
  local pd = self.panelDrag
  if not pd then return false end
  pd.curX, pd.curY = sx, sy
  if not pd.active and ((sx - pd.startX) ^ 2 + (sy - pd.startY) ^ 2) >= 196 then
    pd.active = true
  end
  if pd.active then
    if sx < W * 0.35 then
      pd.targetSlot = "left"
    elseif sx > W * 0.65 then
      pd.targetSlot = "right"
    else
      pd.targetSlot = nil
    end
  end
  return pd.active
end

function Layout:endPanelDrag()
  local pd = self.panelDrag
  self.panelDrag = nil
  if not (pd and pd.active and pd.targetSlot and pd.targetSlot ~= pd.fromSlot) then
    return false, nil, nil
  end
  local moved = self:movePanelToSlot(pd.panel, pd.targetSlot)
  return moved, pd.panel, pd.targetSlot
end

function Layout:drawDropZones(g, fontSmall, W, H)
  local pd = self.panelDrag
  if not (pd and pd.active) then return end
  local topY = M.TOP_H
  local availH = H - M.TOP_H - M.STAT_H
  local zones = {
    { slot = "left",  x = 6,       y = topY + 6, w = math.floor(W * 0.24), h = availH - 12, label = "Anclar a Izquierda" },
    { slot = "right", x = W - math.floor(W * 0.24) - 6, y = topY + 6, w = math.floor(W * 0.24), h = availH - 12, label = "Anclar a Derecha" },
  }
  for _, z in ipairs(zones) do
    local isTgt = (pd.targetSlot == z.slot and z.slot ~= pd.fromSlot)
    g.setColor(C.blue[1], C.blue[2], C.blue[3], isTgt and 0.28 or 0.08)
    g.rectangle("fill", z.x, z.y, z.w, z.h, 8, 8)
    g.setColor(isTgt and C.cyan or C.blue)
    g.setLineWidth(isTgt and 2.2 or 1)
    g.rectangle("line", z.x, z.y, z.w, z.h, 8, 8)
    if isTgt and fontSmall then
      g.setFont(fontSmall)
      g.setColor(1, 1, 1, 0.96)
      g.printf(z.label, z.x, z.y + math.floor(z.h * 0.5) - 8, z.w, "center")
    end
  end
  -- Etiqueta flotante bajo el cursor
  if fontSmall then
    g.setFont(fontSmall)
    local lbl = "Mover panel: " .. tostring(pd.panel)
    local lw = fontSmall:getWidth(lbl) + 20
    g.setColor(0.08, 0.10, 0.14, 0.95)
    g.rectangle("fill", pd.curX + 12, pd.curY - 12, lw, 22, 4, 4)
    g.setColor(C.cyan); g.setLineWidth(1)
    g.rectangle("line", pd.curX + 12, pd.curY - 12, lw, 22, 4, 4)
    g.setColor(C.text); g.print(lbl, pd.curX + 22, pd.curY - 8)
  end
end

function Layout:compute(W, H, layoutMode)
  local topH = M.TOP_H
  local statH = M.STAT_H
  local availH = math.max(120, H - topH - statH)

  local maxRight = math.min(self.maxRightW, W - self.minLeftW - self.minViewportW)
  local rightW = math.floor(clamp(self.rightW, self.minRightW, math.max(self.minRightW, maxRight)))

  local maxLeft = math.min(self.maxLeftW, W - rightW - self.minViewportW)
  local leftW = math.floor(clamp(self.leftW, self.minLeftW, math.max(self.minLeftW, maxLeft)))

  local curBotH = 0
  if layoutMode ~= "wide" then
    local maxBot = math.min(self.maxBotH, availH - self.minViewportH)
    curBotH = math.floor(clamp(self.botH, self.minBotH, math.max(self.minBotH, maxBot)))
  end

  local midH = math.max(100, availH - curBotH)
  local vpX = leftW
  local vpY = topH
  local vpW = math.max(120, W - leftW - rightW)
  local vpH = midH
  local rx = W - rightW
  local by = H - curBotH - statH
  local dockW = rx

  local leftPanel = self.slots.left or "hierarchy"
  local rightPanel = self.slots.right or "inspector"

  -- Rectángulos lógicos por panel (independientes del slot donde esté anclado)
  local panels = {
    [leftPanel]  = { x = 0,  y = topH, w = leftW,  h = midH,   slot = "left" },
    [rightPanel] = { x = rx, y = topH, w = rightW, h = availH, slot = "right" },
    dock         = { x = 0,  y = by,   w = dockW,  h = curBotH, slot = "bottom" },
    scene        = { x = vpX, y = vpY, w = vpW,    h = vpH,    slot = "center" },
  }

  local maxP = self.maximizedPanel
  if maxP == "scene" then
    leftW, rightW, curBotH = 0, 0, 0
    vpX, vpY, vpW, vpH = 0, topH, W, availH
    rx, by, dockW = W, H - statH, 0
    panels.hierarchy = { x = 0, y = topH, w = 0, h = 0, slot = panels.hierarchy.slot }
    panels.inspector = { x = W, y = topH, w = 0, h = 0, slot = panels.inspector.slot }
    panels.dock      = { x = 0, y = by,   w = 0, h = 0, slot = "bottom" }
    panels.scene     = { x = 0, y = topH, w = W, h = availH, slot = "center" }
  elseif maxP == "hierarchy" then
    leftW, rightW, curBotH = W, 0, 0
    midH = availH; vpX, vpY, vpW, vpH = W, topH, 0, 0; rx, by, dockW = W, H - statH, 0
    panels.hierarchy = { x = 0, y = topH, w = W, h = availH, slot = panels.hierarchy.slot }
    panels.inspector = { x = W, y = topH, w = 0, h = 0, slot = panels.inspector.slot }
    panels.dock      = { x = 0, y = by,   w = 0, h = 0, slot = "bottom" }
    panels.scene     = { x = W, y = topH, w = 0, h = 0, slot = "center" }
  elseif maxP == "inspector" then
    leftW, rightW, curBotH = 0, W, 0
    midH = availH; vpX, vpY, vpW, vpH = 0, topH, 0, 0; rx, by, dockW = 0, H - statH, 0
    panels.inspector = { x = 0, y = topH, w = W, h = availH, slot = panels.inspector.slot }
    panels.hierarchy = { x = 0, y = topH, w = 0, h = 0, slot = panels.hierarchy.slot }
    panels.dock      = { x = 0, y = by,   w = 0, h = 0, slot = "bottom" }
    panels.scene     = { x = 0, y = topH, w = 0, h = 0, slot = "center" }
  elseif maxP == "dock" then
    leftW, rightW = 0, 0; curBotH = availH; midH = 0
    vpX, vpY, vpW, vpH = 0, topH, 0, 0; rx, by, dockW = W, topH, W
    panels.dock      = { x = 0, y = topH, w = W, h = availH, slot = "bottom" }
    panels.hierarchy = { x = 0, y = topH, w = 0, h = 0, slot = panels.hierarchy.slot }
    panels.inspector = { x = W, y = topH, w = 0, h = 0, slot = panels.inspector.slot }
    panels.scene     = { x = 0, y = topH, w = 0, h = 0, slot = "center" }
  end

  return {
    W = W, H = H,
    topH = topH, statH = statH, tabH = M.TAB_H,
    leftW = leftW, rightW = rightW, botH = curBotH,
    midH = midH,
    vpX = vpX, vpY = vpY, vpW = vpW, vpH = vpH,
    rx = rx, by = by, dockW = dockW,
    leftPanel = leftPanel, rightPanel = rightPanel,
    panels = panels,
    maximizedPanel = maxP,
  }
end

function Layout:panelAt(x, y, rect)
  if y < rect.topH or y > rect.H - rect.statH then return nil end
  for _, name in ipairs({ "hierarchy", "inspector", "dock", "scene" }) do
    local p = rect.panels[name]
    if p and p.w > 0 and p.h > 0 and x >= p.x and x <= p.x + p.w and y >= p.y and y <= p.y + p.h then
      return name
    end
  end
  return nil
end

function Layout:toggleMaximizeAt(x, y, W, H, layoutMode)
  if self.maximizedPanel then
    self.maximizedPanel = nil
    return nil
  end
  local rect = self:compute(W, H, layoutMode)
  local panel = self:panelAt(x, y, rect)
  if panel then
    self.maximizedPanel = panel
  end
  return self.maximizedPanel
end

function Layout:hitSplitter(x, y, rect)
  if self.maximizedPanel then return nil end
  local hit = self.splitterHit
  if rect.leftW > 0 and math.abs(x - rect.leftW) <= hit and y >= rect.topH and y <= rect.by then
    return "left"
  end
  if rect.rightW > 0 and math.abs(x - rect.rx) <= hit and y >= rect.topH and y <= rect.H - rect.statH then
    return "right"
  end
  if rect.botH > 0 and math.abs(y - rect.by) <= hit and x >= 0 and x <= rect.rx then
    return "bottom"
  end
  return nil
end

function Layout:mousepressed(x, y, button, W, H, layoutMode)
  if button ~= 1 then return false end
  local rect = self:compute(W, H, layoutMode)
  local sp = self:hitSplitter(x, y, rect)
  if sp then
    self.dragging = sp
    self.hovered = sp
    return true
  end
  return false
end

function Layout:mousemoved(x, y, W, H, layoutMode)
  if self.panelDrag then
    return self:updatePanelDrag(x, y, W, H)
  end
  local rect = self:compute(W, H, layoutMode)
  if self.dragging then
    if self.dragging == "left" then
      local maxL = math.min(self.maxLeftW, W - rect.rightW - self.minViewportW)
      self.leftW = math.floor(clamp(x, self.minLeftW, math.max(self.minLeftW, maxL)))
    elseif self.dragging == "right" then
      local maxR = math.min(self.maxRightW, W - rect.leftW - self.minViewportW)
      self.rightW = math.floor(clamp(W - x, self.minRightW, math.max(self.minRightW, maxR)))
    elseif self.dragging == "bottom" then
      local availH = H - M.TOP_H - M.STAT_H
      local maxB = math.min(self.maxBotH, availH - self.minViewportH)
      self.botH = math.floor(clamp((H - M.STAT_H) - y, self.minBotH, math.max(self.minBotH, maxB)))
    end
    return true
  end
  self.hovered = self:hitSplitter(x, y, rect)
  return false
end

function Layout:mousereleased()
  if self.dragging then
    self.dragging = nil
    self:save()
    return true
  end
  return false
end

function Layout:desiredCursor()
  if self.panelDrag and self.panelDrag.active then return "sizeall" end
  local sp = self.dragging or self.hovered
  if sp == "left" or sp == "right" then return "sizewe" end
  if sp == "bottom" then return "sizens" end
  return nil
end

function Layout:save()
  local payload = JSON.encode({
    leftW = self.leftW,
    rightW = self.rightW,
    botH = self.botH,
    slots = self.slots,
  })
  if evol and evol.filesystem and evol.filesystem.write then
    pcall(evol.filesystem.write, self.savePath, payload)
  end
end

function Layout:load()
  if not (evol and evol.filesystem and evol.filesystem.getInfo and evol.filesystem.read) then return false end
  if not evol.filesystem.getInfo(self.savePath) then return false end
  local raw = evol.filesystem.read(self.savePath)
  if not raw then return false end
  local ok, data = pcall(JSON.decode, raw)
  if ok and type(data) == "table" then
    if tonumber(data.leftW) then self.leftW = tonumber(data.leftW) end
    if tonumber(data.rightW) then self.rightW = tonumber(data.rightW) end
    if tonumber(data.botH) then self.botH = tonumber(data.botH) end
    if type(data.slots) == "table" and data.slots.left and data.slots.right then
      self.slots = { left = data.slots.left, right = data.slots.right, bottom = data.slots.bottom or "dock" }
    end
    return true
  end
  return false
end

return Layout
