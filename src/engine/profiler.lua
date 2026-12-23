-- EVOL Engine — Profiler Visual en Vivo (F10) [P1.1]
-- Mide tiempos en milisegundos por pase (G-Buffer, SDF/JFA, GI, PostFX, Física, Scripts, UI),
-- historial de fotogramas, percentil p95, Draw Calls, VRAM y memoria LuaJIT GC.

local evol = require("src.engine.evol")

local Profiler = {}
Profiler.__index = Profiler

local function now()
  if evol and evol.timer and evol.timer.getTime then
    return evol.timer.getTime()
  end
  return os.clock()
end

function Profiler.new(opts)
  opts = opts or {}
  return setmetatable({
    visible = opts.visible == true,
    historySize = opts.historySize or 120,
    history = {},        -- { totalMs, ... }
    scopes = {},         -- name -> { start, lastMs, avgMs, maxMs }
    scopeOrder = {},     -- orden de aparición
    frameStart = nil,
    lastFrameMs = 0,
    font = nil,
  }, Profiler)
end

function Profiler:toggle()
  self.visible = not self.visible
  return self.visible
end

function Profiler:beginFrame()
  self.frameStart = now()
end

function Profiler:endFrame()
  if not self.frameStart then return 0 end
  local ms = (now() - self.frameStart) * 1000
  self.lastFrameMs = ms
  self.history[#self.history + 1] = ms
  if #self.history > self.historySize then
    table.remove(self.history, 1)
  end
  self.frameStart = nil
  return ms
end

function Profiler:beginScope(name)
  local s = self.scopes[name]
  if not s then
    s = { lastMs = 0, avgMs = 0, maxMs = 0 }
    self.scopes[name] = s
    self.scopeOrder[#self.scopeOrder + 1] = name
  end
  s.start = now()
end

function Profiler:endScope(name)
  local s = self.scopes[name]
  if not s or not s.start then return 0 end
  local ms = (now() - s.start) * 1000
  s.start = nil
  s.lastMs = ms
  s.avgMs = (s.avgMs == 0) and ms or (s.avgMs * 0.90 + ms * 0.10)
  if ms > s.maxMs then s.maxMs = ms end
  return ms
end

function Profiler:getSummary()
  local sum, maxMs = 0, 0
  local sorted = {}
  for i, v in ipairs(self.history) do
    sum = sum + v
    if v > maxMs then maxMs = v end
    sorted[i] = v
  end
  table.sort(sorted)
  local avgMs = (#sorted > 0) and (sum / #sorted) or 0
  local p95 = (#sorted > 0) and sorted[math.max(1, math.ceil(#sorted * 0.95))] or 0
  local stats = (evol and evol.graphics and evol.graphics.getStats) and evol.graphics.getStats() or {}
  return {
    avgMs = avgMs,
    p95Ms = p95,
    maxMs = maxMs,
    fps = (avgMs > 0.001) and (1000 / avgMs) or 0,
    luaMemKB = collectgarbage("count"),
    drawCalls = stats.drawcalls or 0,
    canvases = stats.canvases or 0,
    textureMemMB = (stats.texturememory or 0) / (1024 * 1024),
    scopes = self.scopes,
  }
end

function Profiler:drawOverlay(x, y)
  if not self.visible or not (evol and evol.graphics) then return end
  local g = evol.graphics
  if not self.font then self.font = g.newFont(12) end
  x, y = x or 14, y or 14
  local w = 310
  local h = 112 + #self.scopeOrder * 18
  local sum = self:getSummary()

  g.push("all")
  g.setFont(self.font)
  g.setColor(0.04, 0.05, 0.09, 0.86)
  g.rectangle("fill", x, y, w, h, 8, 8)
  g.setColor(0.95, 0.55, 0.22, 0.85)
  g.setLineWidth(1.5)
  g.rectangle("line", x, y, w, h, 8, 8)

  g.setColor(1, 0.88, 0.52, 1)
  g.print(string.format("EVOL Profiler (F10) · %.1f FPS · %.2f ms (p95 %.2f)", sum.fps, sum.avgMs, sum.p95Ms), x + 10, y + 8)
  g.setColor(0.82, 0.88, 0.96, 0.95)
  g.print(string.format("DrawCalls: %d · VRAM: %.1f MB · LuaGC: %.0f KB", sum.drawCalls, sum.textureMemMB, sum.luaMemKB), x + 10, y + 26)

  -- Gráfica de barras del historial (línea guía en 16.6 ms = 60 FPS)
  local gx, gy, gw, gh = x + 10, y + 48, w - 20, 46
  g.setColor(0.09, 0.11, 0.17, 1)
  g.rectangle("fill", gx, gy, gw, gh)
  local guideY = gy + gh - math.min(1, 16.67 / 33.33) * gh
  g.setColor(0.35, 0.85, 0.45, 0.45)
  g.line(gx, guideY, gx + gw, guideY)

  local n = #self.history
  if n > 0 then
    local bw = gw / self.historySize
    for i = 1, n do
      local ms = self.history[i]
      local bh = math.min(1, ms / 33.33) * gh
      if ms > 20 then g.setColor(1.0, 0.35, 0.28, 0.95)
      elseif ms > 16.67 then g.setColor(1.0, 0.78, 0.26, 0.95)
      else g.setColor(0.32, 0.88, 0.58, 0.95) end
      g.rectangle("fill", gx + (i - 1) * bw, gy + gh - bh, math.max(1, bw - 0.5), bh)
    end
  end

  -- Desglose por pase
  local sy = gy + gh + 10
  for _, name in ipairs(self.scopeOrder) do
    local sc = self.scopes[name]
    g.setColor(0.88, 0.92, 0.98, 0.95)
    g.print(string.format("%-16s %6.2f ms (avg %.2f)", name, sc.lastMs, sc.avgMs), x + 10, sy)
    sy = sy + 18
  end
  g.pop()
end

return Profiler
