-- Fase 2: Jump Flood Algorithm (JFA) en GPU -> Signed Distance Field (SDF) + DFAO.
-- Genera un campo de distancia exacto en O(log N) pasadas ping-pong para calcular
-- Distance Field Ambient Occlusion (DFAO) y sombras suaves sin límite de oclusores.
local evol = require("src.engine.evol")
local SdfJfa = {}
SdfJfa.__index = SdfJfa

function SdfJfa.new(width, height)
  local w = math.max(64, math.floor((width or 1280) * 0.25))
  local h = math.max(36, math.floor((height or 720) * 0.25))
  local fmt = evol.graphics.getCanvasFormats().rg16f and "rgba16f" or "rgba8"
  local self = setmetatable({
    w = w, h = h,
    mask = evol.graphics.newCanvas(w, h),
    ping = evol.graphics.newCanvas(w, h, { format = fmt }),
    pong = evol.graphics.newCanvas(w, h, { format = fmt }),
    seedShader = evol.graphics.newShader("shaders/jfa_seed.glsl"),
    stepShader = evol.graphics.newShader("shaders/jfa_step.glsl"),
    aoShader = evol.graphics.newShader("shaders/sdf_ao.glsl"),
    result = nil,
  }, SdfJfa)
  self.ping:setFilter("linear", "linear")
  self.pong:setFilter("linear", "linear")
  self.result = self.ping
  return self
end

function SdfJfa:resize(width, height)
  local w = math.max(64, math.floor(width * 0.25))
  local h = math.max(36, math.floor(height * 0.25))
  if w == self.w and h == self.h then return end
  self.mask:release(); self.ping:release(); self.pong:release()
  local fmt = evol.graphics.getCanvasFormats().rg16f and "rgba16f" or "rgba8"
  self.w, self.h = w, h
  self.mask = evol.graphics.newCanvas(w, h)
  self.ping = evol.graphics.newCanvas(w, h, { format = fmt })
  self.pong = evol.graphics.newCanvas(w, h, { format = fmt })
  self.ping:setFilter("linear", "linear")
  self.pong:setFilter("linear", "linear")
  self.result = self.ping
end

--- Construye el SDF en GPU dibujando los oclusores (`drawOccluders(sx, sy)`) en la máscara.
function SdfJfa:compute(camera, occluders)
  local g = evol.graphics
  local vw = camera and camera.viewportWidth or (self.w * 4)
  local vh = camera and camera.viewportHeight or (self.h * 4)
  local sx, sy = self.w / vw, self.h / vh

  g.push("all")
  -- 1. Máscara binaria de oclusores
  g.setCanvas(self.mask)
  g.clear(0, 0, 0, 1)
  g.setColor(1, 1, 1, 1)
  for _, box in ipairs(occluders or {}) do
    local x1, y1 = camera:toScreen(box[1], box[2])
    local x2, y2 = camera:toScreen(box[3], box[4])
    g.rectangle("fill", x1 * sx, y1 * sy, math.max(1, (x2 - x1) * sx), math.max(1, (y2 - y1) * sy))
  end

  -- 2. Seed Pass
  g.setCanvas(self.ping)
  g.clear(0, 0, 0, 1)
  g.setShader(self.seedShader)
  g.draw(self.mask, 0, 0)

  -- 3. JFA Ping-Pong Steps (O(log N))
  local maxDim = math.max(self.w, self.h)
  local step = 1
  while step * 2 < maxDim do step = step * 2 end
  g.setShader(self.stepShader)
  self.stepShader:send("u_texelSize", { 1 / self.w, 1 / self.h })

  local src, dst = self.ping, self.pong
  while step >= 1 do
    g.setCanvas(dst)
    self.stepShader:send("u_step", step)
    g.draw(src, 0, 0)
    src, dst = dst, src
    step = math.floor(step * 0.5)
  end
  self.result = src
  g.pop()
  return self.result
end

--- Dibuja Distance Field Ambient Occlusion (DFAO) multiplicado sobre el viewport actual.
function SdfJfa:drawAO(screenW, screenH, radius, strength)
  if not self.result then return end
  local g = evol.graphics
  g.push("all")
  g.setBlendMode("multiply", "premultiplied")
  g.setShader(self.aoShader)
  self.aoShader:send("u_aoRadius", radius or 0.042)
  self.aoShader:send("u_aoStrength", strength or 0.36)
  g.setColor(1, 1, 1, 1)
  g.draw(self.result, 0, 0, 0, screenW / self.w, screenH / self.h)
  g.pop()
end

function SdfJfa:release()
  if self.mask then self.mask:release(); self.mask = nil end
  if self.ping then self.ping:release(); self.ping = nil end
  if self.pong then self.pong:release(); self.pong = nil end
  if self.seedShader then self.seedShader:release(); self.seedShader = nil end
  if self.stepShader then self.stepShader:release(); self.stepShader = nil end
  if self.aoShader then self.aoShader:release(); self.aoShader = nil end
end

return SdfJfa
