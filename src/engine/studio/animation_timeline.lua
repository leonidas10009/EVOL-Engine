-- EVOL Studio — Animation Timeline (Dopesheet de fotogramas y Frame Events)
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local AnimationTimeline = {}
AnimationTimeline.__index = AnimationTimeline

function AnimationTimeline.new()
  return setmetatable({
    playing = false,
    time = 0,
    fps = 8,
    selectedFrame = 1,
    events = { [2] = "step", [4] = "attack_hit" }, -- frameIdx -> eventName
  }, AnimationTimeline)
end

function AnimationTimeline:getFrameCount(clip)
  if clip and clip.frames and #clip.frames > 0 then
    return #clip.frames
  end
  return 6
end

function AnimationTimeline:update(dt, clip)
  if not self.playing then return end
  local count = self:getFrameCount(clip)
  local dur = count / math.max(1, self.fps)
  self.time = (self.time + (dt or 0)) % math.max(0.01, dur)
  self.selectedFrame = math.min(count, math.floor(self.time * self.fps) + 1)
end

function AnimationTimeline:toggleEvent(frameIdx, eventName)
  frameIdx = frameIdx or self.selectedFrame
  if self.events[frameIdx] then
    self.events[frameIdx] = nil
    return false
  else
    self.events[frameIdx] = eventName or ("ev_f" .. tostring(frameIdx))
    return true
  end
end

function AnimationTimeline:draw(studio, g, drawChip, x, y, w, h, clip)
  if h < 80 then return end
  g.setColor(0.09, 0.10, 0.13, 0.98)
  g.rectangle("fill", x, y, w, h)
  g.setColor(C.divider); g.setLineWidth(2); g.line(x, y, x + w, y)

  -- Cabecera de la Timeline
  g.setColor(C.bar); g.rectangle("fill", x, y + 1, w, 24)
  g.setFont(studio.fontSmall)
  local clipName = (clip and clip.name) or "Clip_Idle_Demo"
  local count = self:getFrameCount(clip)
  g.setColor(C.amber); g.print("Animation Timeline · " .. clipName, x + 10, y + 6)

  drawChip(studio, g, "tl_play", x + 210, y + 3, 56, 19, self.playing and "Pausa" or "Play", self.playing, function()
    self.playing = not self.playing
  end, C.green)
  drawChip(studio, g, "tl_fpsm", x + 272, y + 3, 24, 19, "-", false, function()
    self.fps = math.max(1, self.fps - 1)
  end)
  g.setColor(C.text); g.print(self.fps .. " fps", x + 300, y + 6)
  drawChip(studio, g, "tl_fpsp", x + 340, y + 3, 24, 19, "+", false, function()
    self.fps = math.min(60, self.fps + 1)
  end)
  drawChip(studio, g, "tl_ev", x + 372, y + 3, 92, 19, self.events[self.selectedFrame] and "- Quitar Evento" or "+ Frame Event", self.events[self.selectedFrame] ~= nil, function()
    local added = self:toggleEvent(self.selectedFrame)
    studio.toast:show(added and ("Evento añadido en F" .. self.selectedFrame) or ("Evento eliminado de F" .. self.selectedFrame), C.cyan, 1.5)
  end, C.cyan)

  -- Regla de fotogramas (Dopesheet)
  local trackX, trackY = x + 14, y + 34
  local trackW = math.max(120, w - 28)
  local cellW = math.max(32, math.min(68, math.floor(trackW / math.max(1, count))))

  g.setColor(C.inputBg); g.rectangle("fill", trackX, trackY, cellW * count, 48, 3, 3)
  for f = 1, count do
    local fx = trackX + (f - 1) * cellW
    local isSel = (f == self.selectedFrame)
    studio:_addBtn("tl_f_" .. f, fx, trackY, cellW, 48, function()
      self.selectedFrame = f
      self.time = (f - 1) / math.max(1, self.fps)
    end)
    if isSel then
      g.setColor(C.rowSel); g.rectangle("fill", fx + 1, trackY + 1, cellW - 2, 46, 2, 2)
    end
    g.setColor(C.border); g.setLineWidth(1); g.line(fx, trackY, fx, trackY + 48)
    g.setColor(isSel and { 1, 1, 1, 1 } or C.muted)
    g.print("F" .. f, fx + 6, trackY + 4)

    -- Diamante de Keyframe
    local dcx, dcy = fx + math.floor(cellW * 0.5), trackY + 26
    g.setColor(isSel and C.amber or C.blue)
    g.polygon("fill", dcx, dcy - 5, dcx + 5, dcy, dcx, dcy + 5, dcx - 5, dcy)

    -- Indicador de Frame Event
    if self.events[f] then
      g.setColor(C.cyan)
      g.polygon("fill", dcx, trackY + 36, dcx + 4, trackY + 41, dcx, trackY + 46, dcx - 4, trackY + 41)
      g.print(self.events[f]:sub(1, 6), fx + 3, trackY + 36)
    end
  end
  g.setFont(studio.fontBody)
end

return AnimationTimeline
