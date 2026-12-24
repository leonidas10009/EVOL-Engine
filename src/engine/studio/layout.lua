-- EVOL Studio — Gestor de Layout, Splitters Arrastrables y Maximizar Panel (Shift+Space)
local evol = require("src.engine.evol")
local JSON = require("src.util.json")
local Theme = require("src.engine.studio.theme")

local M = Theme.METRICS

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
    maxLeftW = opts.maxLeftW or 420,
    minRightW = opts.minRightW or 220,
    maxRightW = opts.maxRightW or 460,
    minBotH = opts.minBotH or 110,
    maxBotH = opts.maxBotH or 420,
    minViewportW = opts.minViewportW or 320,
    minViewportH = opts.minViewportH or 180,
    splitterHit = opts.splitterHit or 5,
    maximizedPanel = nil, -- nil | "scene" | "hierarchy" | "inspector" | "dock"
    dragging = nil,       -- nil | "left" | "right" | "bottom"
    hovered = nil,        -- nil | "left" | "right" | "bottom"
    savePath = opts.savePath or "evol_studio_layout.json",
  }, Layout)
  return self
end

function Layout:reset()
  self.leftW = M.LEFT_W
  self.rightW = M.RIGHT_W
  self.botH = M.BOT_H
  self.maximizedPanel = nil
  self.dragging = nil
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

  -- Si hay un panel maximizado con Shift+Space, expandimos su rectángulo al 100 % del área útil
  local maxP = self.maximizedPanel
  if maxP == "scene" then
    leftW, rightW, curBotH = 0, 0, 0
    vpX, vpY, vpW, vpH = 0, topH, W, availH
    rx, by, dockW = W, H - statH, 0
  elseif maxP == "hierarchy" then
    leftW, rightW, curBotH = W, 0, 0
    midH = availH
    vpX, vpY, vpW, vpH = W, topH, 0, 0
    rx, by, dockW = W, H - statH, 0
  elseif maxP == "inspector" then
    leftW, rightW, curBotH = 0, W, 0
    midH = availH
    vpX, vpY, vpW, vpH = 0, topH, 0, 0
    rx, by, dockW = 0, H - statH, 0
  elseif maxP == "dock" then
    leftW, rightW = 0, 0
    curBotH = availH
    midH = 0
    vpX, vpY, vpW, vpH = 0, topH, 0, 0
    rx, by, dockW = W, topH, W
  end

  return {
    W = W, H = H,
    topH = topH, statH = statH, tabH = M.TAB_H,
    leftW = leftW, rightW = rightW, botH = curBotH,
    midH = midH,
    vpX = vpX, vpY = vpY, vpW = vpW, vpH = vpH,
    rx = rx, by = by, dockW = dockW,
    maximizedPanel = maxP,
  }
end

function Layout:panelAt(x, y, rect)
  if y < rect.topH or y > rect.H - rect.statH then return nil end
  if rect.leftW > 0 and x <= rect.leftW and y <= rect.by then return "hierarchy" end
  if rect.rightW > 0 and x >= rect.rx then return "inspector" end
  if rect.botH > 0 and y >= rect.by and x < rect.rx then return "dock" end
  if rect.vpW > 0 and x >= rect.vpX and x <= rect.vpX + rect.vpW and y >= rect.vpY and y <= rect.vpY + rect.vpH then
    return "scene"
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
  -- Divisor vertical izquierdo (entre Hierarchy y Viewport)
  if rect.leftW > 0 and math.abs(x - rect.leftW) <= hit and y >= rect.topH and y <= rect.by then
    return "left"
  end
  -- Divisor vertical derecho (entre Viewport/Dock e Inspector)
  if rect.rightW > 0 and math.abs(x - rect.rx) <= hit and y >= rect.topH and y <= rect.H - rect.statH then
    return "right"
  end
  -- Divisor horizontal inferior (entre Hierarchy/Viewport y Dock)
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
    return true
  end
  return false
end

return Layout
