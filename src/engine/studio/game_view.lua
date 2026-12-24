-- EVOL Studio — Game View (Relación de aspecto, Zoom, Maximize on Play, Mute Audio y Stats Overlay)
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local GameView = {}
GameView.__index = GameView

GameView.ASPECTS = {
  { id = "free",    label = "Free Aspect", ratio = nil },
  { id = "16_9",    label = "16:9 (720p)", ratio = 16 / 9 },
  { id = "16_9_hd", label = "16:9 (1080p)", ratio = 16 / 9 },
  { id = "4_3",     label = "4:3 Clásico", ratio = 4 / 3 },
  { id = "pixel2x", label = "Pixel 2x",    ratio = 16 / 9 },
}

function GameView.new()
  return setmetatable({
    aspectIdx = 1,
    maximizeOnPlay = false,
    muteAudio = false,
    showStats = false,
    _prevMasterVol = nil,
  }, GameView)
end

function GameView:getAspect()
  return GameView.ASPECTS[self.aspectIdx] or GameView.ASPECTS[1]
end

function GameView:cycleAspect()
  self.aspectIdx = (self.aspectIdx % #GameView.ASPECTS) + 1
  return self:getAspect()
end

function GameView:toggleMute(app)
  self.muteAudio = not self.muteAudio
  local audio = app and app.audio
  if audio and audio.setBusMute then
    pcall(audio.setBusMute, audio, "master", self.muteAudio)
  elseif audio and audio.setMasterVolume then
    if self.muteAudio then
      self._prevMasterVol = audio.masterVolume or 1
      pcall(audio.setMasterVolume, audio, 0)
    else
      pcall(audio.setMasterVolume, audio, self._prevMasterVol or 1)
    end
  end
  return self.muteAudio
end

--- Calcula el rectángulo efectivo con letterboxing dentro del área del viewport.
function GameView:computeFrame(x, y, w, h)
  local asp = self:getAspect()
  if not asp.ratio or w <= 0 or h <= 0 then
    return x, y, w, h
  end
  local curRatio = w / h
  if curRatio > asp.ratio then
    local fw = math.floor(h * asp.ratio)
    return x + math.floor((w - fw) * 0.5), y, fw, h
  else
    local fh = math.floor(w / asp.ratio)
    return x, y + math.floor((h - fh) * 0.5), w, fh
  end
end

function GameView:drawOverlay(g, fontSmall, vpX, vpY, vpW, vpH, stats, app, profiler)
  local areaY = vpY + 24
  local areaH = math.max(1, vpH - 24)
  local fx, fy, fw, fh = self:computeFrame(vpX, areaY, vpW, areaH)
  -- Letterboxing cuando hay relación de aspecto fija
  if fx > vpX then
    g.setColor(0.03, 0.035, 0.045, 0.92)
    g.rectangle("fill", vpX, areaY, fx - vpX, areaH)
    g.rectangle("fill", fx + fw, areaY, (vpX + vpW) - (fx + fw), areaH)
  end
  if fy > areaY then
    g.setColor(0.03, 0.035, 0.045, 0.92)
    g.rectangle("fill", vpX, areaY, vpW, fy - areaY)
    g.rectangle("fill", vpX, fy + fh, vpW, (areaY + areaH) - (fy + fh))
  end
  if fx > vpX or fy > areaY then
    g.setColor(C.border); g.setLineWidth(1)
    g.rectangle("line", fx, fy, fw, fh)
  end

  -- Overlay compacto de Estadísticas (estilo Unity Game View Stats)
  if self.showStats then
    local sw, sh = 218, 108
    local sx, sy = vpX + vpW - sw - 10, areaY + 8
    g.setColor(0.06, 0.07, 0.10, 0.92)
    g.rectangle("fill", sx, sy, sw, sh, 5, 5)
    g.setColor(C.cyan); g.setLineWidth(1)
    g.rectangle("line", sx, sy, sw, sh, 5, 5)
    if fontSmall then g.setFont(fontSmall) end
    local sum = profiler and profiler:getSummary() or { fps = 60, avgMs = 16.6, p95Ms = 16.6, textureMemMB = 0 }
    local w = app and app.world
    g.setColor(C.cyan); g.print("EVOL Game Stats", sx + 10, sy + 6)
    g.setColor(C.text)
    g.print(string.format("FPS: %.1f (%.2f ms · p95 %.1f)", sum.fps or 0, sum.avgMs or 0, sum.p95Ms or 0), sx + 10, sy + 24)
    g.print(string.format("Draw Calls: %d · VRAM: %.1f MB", (stats and stats.drawCalls) or 0, sum.textureMemMB or 0), sx + 10, sy + 40)
    g.print(string.format("Sprites: %d · Luces: %d", (stats and stats.visibleSprites) or 0, (w and w.lights and #w.lights) or 0), sx + 10, sy + 56)
    g.print(string.format("Aspecto: %s (%dx%d)", self:getAspect().label, fw, fh), sx + 10, sy + 72)
    g.setColor(self.muteAudio and C.red or C.green)
    g.print("Audio: " .. (self.muteAudio and "SILENCIADO" or "Activo"), sx + 10, sy + 88)
  end
end

return GameView
