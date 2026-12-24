-- EVOL Studio — Animation Timeline (Dopesheet con transporte, Loop/Once/Ping-Pong, miniaturas y Frame Events)
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local AnimationTimeline = {}
AnimationTimeline.__index = AnimationTimeline

AnimationTimeline.PLAY_MODES = { "loop", "once", "pingpong" }
AnimationTimeline.SPEEDS = { 0.25, 0.5, 1.0, 1.5, 2.0 }

function AnimationTimeline.new()
  return setmetatable({
    playing = true,
    time = 0,
    fps = 8,
    speed = 1.0,
    playMode = "loop", -- "loop" | "once" | "pingpong"
    _dir = 1,
    selectedFrame = 1,
    _lastFrame = 1,
    events = { [2] = "step", [4] = "attack_hit" }, -- frameIdx -> eventName
    lastFiredEvent = nil, -- { frame, name }
    eventFlash = 0,
  }, AnimationTimeline)
end

function AnimationTimeline:getFrameCount(clip)
  if clip then
    if clip.frames and #clip.frames > 0 then return #clip.frames end
    if clip.materials and #clip.materials > 0 then return #clip.materials end
    if #clip > 0 then return #clip end
  end
  return 6
end

function AnimationTimeline:getNormalizedProgress(clip)
  local count = self:getFrameCount(clip)
  if count <= 1 then return 0 end
  return (self.selectedFrame - 1) / (count - 1)
end

function AnimationTimeline:cyclePlayMode()
  for i, m in ipairs(AnimationTimeline.PLAY_MODES) do
    if m == self.playMode then
      self.playMode = AnimationTimeline.PLAY_MODES[(i % #AnimationTimeline.PLAY_MODES) + 1]
      return self.playMode
    end
  end
  self.playMode = "loop"
  return self.playMode
end

function AnimationTimeline:cycleSpeed()
  for i, s in ipairs(AnimationTimeline.SPEEDS) do
    if math.abs(s - self.speed) < 0.01 then
      self.speed = AnimationTimeline.SPEEDS[(i % #AnimationTimeline.SPEEDS) + 1]
      return self.speed
    end
  end
  self.speed = 1.0
  return self.speed
end

function AnimationTimeline:_setFrame(f, clip)
  local count = self:getFrameCount(clip)
  f = math.max(1, math.min(count, f))
  if f ~= self._lastFrame then
    self._lastFrame = f
    if self.events[f] then
      self.lastFiredEvent = { frame = f, name = self.events[f] }
      self.eventFlash = 0.75
    end
  end
  self.selectedFrame = f
end

function AnimationTimeline:step(delta, clip)
  self.playing = false
  local count = self:getFrameCount(clip)
  local nxt = ((self.selectedFrame - 1 + delta) % count) + 1
  self:_setFrame(nxt, clip)
  self.time = (nxt - 1) / math.max(1, self.fps)
end

function AnimationTimeline:jumpStart(clip)
  self.playing = false
  self._dir = 1
  self.time = 0
  self:_setFrame(1, clip)
end

function AnimationTimeline:jumpEnd(clip)
  self.playing = false
  local count = self:getFrameCount(clip)
  self.time = (count - 1) / math.max(1, self.fps)
  self:_setFrame(count, clip)
end

function AnimationTimeline:update(dt, clip)
  if self.eventFlash > 0 then
    self.eventFlash = math.max(0, self.eventFlash - (dt or 0))
  end
  if not self.playing then return end
  local count = self:getFrameCount(clip)
  if count <= 1 then
    self.selectedFrame = 1
    return
  end
  local effFps = math.max(1, self.fps)
  local dur = count / effFps
  local stepDt = (dt or 0) * (self.speed or 1.0)

  if self.playMode == "once" then
    self.time = self.time + stepDt
    if self.time >= dur - 0.001 then
      self.time = dur - 0.001
      self.playing = false
      self:_setFrame(count, clip)
      return
    end
    self:_setFrame(math.min(count, math.floor(self.time * effFps) + 1), clip)
  elseif self.playMode == "pingpong" then
    self.time = self.time + stepDt * self._dir
    local maxT = (count - 1) / effFps
    if self.time >= maxT then
      self.time = maxT
      self._dir = -1
    elseif self.time <= 0 then
      self.time = 0
      self._dir = 1
    end
    self:_setFrame(math.floor(self.time * effFps + 0.5) + 1, clip)
  else
    self.time = (self.time + stepDt) % math.max(0.01, dur)
    self:_setFrame(math.min(count, math.floor(self.time * effFps) + 1), clip)
  end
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

function AnimationTimeline:draw(studio, g, drawChip, x, y, w, h, clip, drawMiniFrame)
  if h < 86 then return end
  g.setColor(0.085, 0.092, 0.12, 0.98)
  g.rectangle("fill", x, y, w, h)
  g.setColor(C.canvasBg); g.setLineWidth(3); g.line(x, y, x + w, y)
  g.setLineWidth(1)

  -- Cabecera con controles de transporte completos (|< < ▶ > >| Mode Speed FPS +Event)
  g.setColor(C.bar); g.rectangle("fill", x, y + 2, w, 24)
  g.setFont(studio.fontSmall)
  local clipName = (clip and clip.name) or "Clip_Demo"
  local count = self:getFrameCount(clip)
  if self.selectedFrame > count then self.selectedFrame = 1 end

  local tx = x + 8
  drawChip(studio, g, "tl_beg",  tx,       y + 4, 24, 19, "|<", false, function() self:jumpStart(clip) end)
  drawChip(studio, g, "tl_prv",  tx + 26,  y + 4, 22, 19, "<",  false, function() self:step(-1, clip) end)
  drawChip(studio, g, "tl_play", tx + 50,  y + 4, 48, 19, self.playing and "Pausa" or "Play", self.playing, function()
    if self.playMode == "once" and self.selectedFrame >= count and not self.playing then
      self.time = 0; self.selectedFrame = 1
    end
    self.playing = not self.playing
  end, C.green)
  drawChip(studio, g, "tl_nxt",  tx + 100, y + 4, 22, 19, ">",  false, function() self:step(1, clip) end)
  drawChip(studio, g, "tl_end",  tx + 124, y + 4, 24, 19, ">|", false, function() self:jumpEnd(clip) end)

  local modeLbl = self.playMode == "pingpong" and "PingPong" or (self.playMode == "once" and "Once" or "Loop")
  drawChip(studio, g, "tl_mode", tx + 154, y + 4, 62, 19, modeLbl, self.playMode ~= "loop", function() self:cyclePlayMode() end, C.blue)
  drawChip(studio, g, "tl_spd",  tx + 220, y + 4, 46, 19, string.format("%.2gx", self.speed), self.speed ~= 1.0, function() self:cycleSpeed() end, C.cyan)
  drawChip(studio, g, "tl_fpsm", tx + 270, y + 4, 20, 19, "-", false, function() self.fps = math.max(1, self.fps - 1) end)
  g.setColor(C.text); g.print(self.fps .. "fps", tx + 293, y + 7)
  drawChip(studio, g, "tl_fpsp", tx + 328, y + 4, 20, 19, "+", false, function() self.fps = math.min(60, self.fps + 1) end)
  drawChip(studio, g, "tl_ev",   tx + 354, y + 4, 88, 19, self.events[self.selectedFrame] and "- Quitar Ev." or "+ Frame Event", self.events[self.selectedFrame] ~= nil, function()
    local added = self:toggleEvent(self.selectedFrame)
    studio.toast:show(added and ("Evento añadido en F" .. self.selectedFrame) or ("Evento eliminado de F" .. self.selectedFrame), C.cyan, 1.5)
  end, C.cyan)

  g.setColor(C.amber)
  g.printf(string.format("%s · F%d/%d", clipName:sub(1, 20), self.selectedFrame, count), x + 450, y + 7, math.max(60, w - 458), "right")

  -- Pista de fotogramas (Dopesheet con miniaturas y Playhead rojo)
  local trackX, trackY = x + 12, y + 32
  local trackW = math.max(120, w - 24)
  local cellW = math.max(36, math.min(72, math.floor(trackW / math.max(1, count))))
  local cellH = math.min(64, math.max(46, h - 40))

  g.setColor(C.inputBg); g.rectangle("fill", trackX, trackY, cellW * count, cellH, 4, 4)
  for f = 1, count do
    local fx = trackX + (f - 1) * cellW
    local isSel = (f == self.selectedFrame)
    studio:_addBtn("tl_f_" .. f, fx, trackY, cellW, cellH, function()
      self.playing = false
      self:_setFrame(f, clip)
      self.time = (f - 1) / math.max(1, self.fps)
    end)
    if isSel then
      g.setColor(C.rowSel); g.rectangle("fill", fx + 1, trackY + 1, cellW - 2, cellH - 2, 3, 3)
    end
    g.setColor(C.border); g.setLineWidth(1); g.line(fx, trackY, fx, trackY + cellH)

    -- Miniatura del fotograma en la pista
    if drawMiniFrame then
      drawMiniFrame(g, clip, f, fx + 4, trackY + 14, cellW - 8, cellH - 26)
    else
      local dcx, dcy = fx + math.floor(cellW * 0.5), trackY + math.floor(cellH * 0.52)
      g.setColor(isSel and C.amber or C.blue)
      g.polygon("fill", dcx, dcy - 5, dcx + 5, dcy, dcx, dcy + 5, dcx - 5, dcy)
    end

    g.setColor(isSel and { 1, 1, 1, 1 } or C.muted)
    g.print("F" .. f, fx + 4, trackY + 2)

    if self.events[f] then
      local dcx = fx + cellW - 9
      g.setColor(C.cyan)
      g.polygon("fill", dcx, trackY + 3, dcx + 4, trackY + 7, dcx, trackY + 11, dcx - 4, trackY + 7)
      g.print(self.events[f]:sub(1, 7), fx + 3, trackY + cellH - 13)
    end
  end

  -- Playhead rojo estilo Unity Animation Window
  local phX = trackX + (self.selectedFrame - 0.5) * cellW
  g.setColor(C.red); g.setLineWidth(1.5)
  g.line(phX, trackY - 3, phX, trackY + cellH + 2)
  g.polygon("fill", phX - 4, trackY - 3, phX + 4, trackY - 3, phX, trackY + 2)
  g.setLineWidth(1)
  g.setFont(studio.fontBody)
end

return AnimationTimeline
