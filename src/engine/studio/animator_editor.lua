-- EVOL Studio — Animator Editor & Animation Preview Profesional (estilo Unity + Aseprite)
-- Incluye:
--   * Panel lateral Parameters (moving, facing 4D, Trigger Cast, Trigger Dash, + Estado)
--   * Grafo de Estados interactivo con nodos arrastrables y barra de progreso en vivo (0..100%)
--   * Animation Preview sincronizado con el Timeline: fondo ajedrezado, Zoom (1x..4x),
--     Flip H (espejo), Guía de Pivote/Suelo, Onion Skinning (anterior rojo / siguiente azul)
--     y destello visual de Frame Events.

local Theme = require("src.engine.studio.theme")
local C = Theme.C

local AnimatorEditor = {}
AnimatorEditor.__index = AnimatorEditor

function AnimatorEditor.new()
  return setmetatable({
    -- Parámetros simulables en vivo estilo Unity Parameters
    params = {
      moving = false,
      facing = "down", -- "up" | "down" | "left" | "right"
      castTimer = 0,
      dashTimer = 0,
    },
    -- Opciones del visor Animation Preview
    previewZoom = 2,
    flipX = false,
    onionSkin = true,
    showPivot = true,
    selectedNodeId = "idle",
    draggingNode = nil, -- { node, offX, offY }
    -- Nodos del grafo (posiciones relativas al área del grafo)
    nodes = {
      { id = "entry",      label = "Entry",        x = 18,  y = 54,  w = 96,  kind = "entry" },
      { id = "idle",       label = "Idle",         x = 148, y = 54,  w = 114, kind = "state" },
      { id = "locomotion", label = "BlendTree 2D", x = 148, y = 136, w = 124, kind = "blend" },
      { id = "cast",       label = "Lantern Cast", x = 304, y = 40,  w = 120, kind = "state" },
      { id = "dash",       label = "Dash",         x = 304, y = 126, w = 120, kind = "state" },
    },
    transitions = {
      { from = "entry",      to = "idle" },
      { from = "idle",       to = "locomotion" },
      { from = "locomotion", to = "idle" },
      { from = "idle",       to = "cast" },
      { from = "locomotion", to = "dash" },
    },
    _graphOrigin = { x = 0, y = 0 },
  }, AnimatorEditor)
end

function AnimatorEditor:triggerState(kind)
  if kind == "cast" then
    self.params.castTimer = 0.7
    self.selectedNodeId = "cast"
  elseif kind == "dash" then
    self.params.dashTimer = 0.55
    self.selectedNodeId = "dash"
  end
end

function AnimatorEditor:addCustomState(name)
  local idx = #self.nodes + 1
  local id = "state_" .. idx
  local node = {
    id = id,
    label = name or ("Estado " .. idx),
    x = 160 + ((idx % 3) * 110),
    y = 205,
    w = 112,
    kind = "state",
  }
  self.nodes[#self.nodes + 1] = node
  self.transitions[#self.transitions + 1] = { from = "idle", to = id }
  self.selectedNodeId = id
  return node
end

function AnimatorEditor:getActiveState(world)
  if self.params.dashTimer > 0 then return "dash" end
  if self.params.castTimer > 0 then return "cast" end
  if self.params.moving then return "locomotion" end
  if world then
    if (world.dashTimer or 0) > 0 then return "dash" end
    if (world.castTimer or 0) > 0 then return "cast" end
    if world.moving then return "locomotion" end
  end
  if self.selectedNodeId and self.selectedNodeId ~= "entry" then
    return self.selectedNodeId
  end
  return "idle"
end

function AnimatorEditor:update(dt)
  if self.params.castTimer > 0 then
    self.params.castTimer = math.max(0, self.params.castTimer - (dt or 0))
  end
  if self.params.dashTimer > 0 then
    self.params.dashTimer = math.max(0, self.params.dashTimer - (dt or 0))
  end
end

--- Resuelve el clip activo para previsualizar (prioriza clip de Sprite Editor si existe y está seleccionado, o los clips reales de Lumen).
function AnimatorEditor:resolveActiveClip(studio)
  local custom = studio.animatorClips and studio.animatorClips[studio.activeClipIdx]
  if custom and custom.image and custom.quads and #custom.quads > 0 then
    return custom
  end
  local w = studio.app and studio.app.world
  local pclips = w and w.playerClips
  if not pclips then return nil end

  local st = self:getActiveState(w)
  local mats, cname
  if st == "dash" and pclips.dash then
    mats, cname = pclips.dash, "Lumen_Dash"
  elseif st == "cast" and pclips.cast then
    mats, cname = pclips.cast, "Lumen_Cast"
  elseif st == "locomotion" then
    local dir = self.params.facing or (w and w.facing) or "down"
    mats = pclips["walk_" .. dir] or pclips.idle
    cname = "Lumen_Walk_" .. dir
  else
    mats, cname = pclips.idle, "Lumen_Idle"
  end
  if mats and #mats > 0 then
    return { name = cname, materials = mats }
  end
  return nil
end

--- Dibuja un fotograma específico `fIdx` de un clip (soporta tanto clips de Sprite Editor como `playerClips` de Materiales).
function AnimatorEditor.drawClipFrame(g, clip, fIdx, cx, cy, maxW, maxH, zoomMult, flipX, tint)
  if not clip then return false end
  local img, quad, fw, fh
  if clip.image and clip.quads and #clip.quads > 0 then
    local idx = ((fIdx - 1) % #clip.quads) + 1
    img = clip.image
    quad = clip.quads[idx]
    local fr = clip.frames and clip.frames[idx]
    fw = (fr and fr.w) or 32
    fh = (fr and fr.h) or 32
  elseif clip.materials and #clip.materials > 0 then
    local idx = ((fIdx - 1) % #clip.materials) + 1
    local mat = clip.materials[idx]
    if not (mat and mat.image) then return false end
    img = mat.image
    quad = mat.quad
    fw = mat.width or img:getWidth()
    fh = mat.height or img:getHeight()
  else
    return false
  end

  local baseSc = math.min(maxW / math.max(1, fw), maxH / math.max(1, fh))
  local sc = baseSc * (zoomMult or 1)
  local sx = flipX and -sc or sc
  local r, gr, b, a = 1, 1, 1, 1
  if tint then r, gr, b, a = tint[1], tint[2], tint[3], tint[4] or 1 end
  g.setColor(r, gr, b, a)
  if quad then
    g.draw(img, quad, cx, cy, 0, sx, sc, fw * 0.5, fh * 0.5)
  else
    g.draw(img, cx, cy, 0, sx, sc, fw * 0.5, fh * 0.5)
  end
  return true
end

function AnimatorEditor:_findNodeById(id)
  for _, n in ipairs(self.nodes) do
    if n.id == id then return n end
  end
  return nil
end

function AnimatorEditor:mousepressed(x, y, button)
  if button ~= 1 then return false end
  local ox, oy = self._graphOrigin.x, self._graphOrigin.y
  for i = #self.nodes, 1, -1 do
    local nd = self.nodes[i]
    local nx, ny = ox + nd.x, oy + nd.y
    if x >= nx and x <= nx + nd.w and y >= ny and y <= ny + 32 then
      self.selectedNodeId = nd.id
      if nd.id == "locomotion" then self.params.moving = true
      elseif nd.id == "idle" then self.params.moving = false
      elseif nd.id == "cast" then self:triggerState("cast")
      elseif nd.id == "dash" then self:triggerState("dash")
      end
      self.draggingNode = { node = nd, offX = x - nx, offY = y - ny }
      return true
    end
  end
  return false
end

function AnimatorEditor:mousemoved(x, y)
  if not self.draggingNode then return false end
  local d = self.draggingNode
  d.node.x = math.max(6, math.floor(x - self._graphOrigin.x - d.offX))
  d.node.y = math.max(6, math.floor(y - self._graphOrigin.y - d.offY))
  return true
end

function AnimatorEditor:mousereleased()
  if self.draggingNode then
    self.draggingNode = nil
    return true
  end
  return false
end

function AnimatorEditor:draw(studio, g, drawChip, ax, ay, aw, ah)
  local timelineH = 104
  local topH = math.max(120, ah - timelineH)
  local paramW = math.min(168, math.floor(aw * 0.24))
  local prevW  = math.min(228, math.floor(aw * 0.31))
  local graphX = ax + paramW
  local graphW = math.max(140, aw - paramW - prevW)
  local prevX  = graphX + graphW
  self._graphOrigin.x = graphX
  self._graphOrigin.y = ay

  local w = studio.app and studio.app.world
  local curState = self:getActiveState(w)
  local clip = self:resolveActiveClip(studio)
  local tl = studio.animTimeline
  local fCount = tl:getFrameCount(clip)
  local curFrame = math.max(1, math.min(fCount, tl.selectedFrame))

  -- === 1. PANEL IZQUIERDO: PARAMETERS (estilo Unity Animator) ===
  g.setColor(C.panel)
  g.rectangle("fill", ax, ay, paramW, topH)
  g.setColor(C.bar); g.rectangle("fill", ax, ay, paramW, 22)
  g.setFont(studio.fontBold); g.setColor(C.amber)
  g.print("Parameters", ax + 10, ay + 4)
  g.setFont(studio.fontSmall)

  local py = ay + 28
  drawChip(studio, g, "an_pmov", ax + 8, py, paramW - 16, 20, "moving: " .. (self.params.moving and "TRUE" or "false"), self.params.moving, function()
    self.params.moving = not self.params.moving
    self.selectedNodeId = self.params.moving and "locomotion" or "idle"
  end, C.green)
  py = py + 25
  g.setColor(C.muted); g.print("facing (BlendTree 2D):", ax + 10, py)
  py = py + 15
  local dirs = { { "up", "U" }, { "down", "D" }, { "left", "L" }, { "right", "R" } }
  local dw = math.floor((paramW - 22) / 4)
  for i, d in ipairs(dirs) do
    drawChip(studio, g, "an_dir_" .. d[1], ax + 8 + (i - 1) * (dw + 2), py, dw, 19, d[2], self.params.facing == d[1], function()
      self.params.facing = d[1]
      self.params.moving = true
      self.selectedNodeId = "locomotion"
    end, C.blue)
  end
  py = py + 26
  drawChip(studio, g, "an_tcast", ax + 8, py, paramW - 16, 20, "Trigger: Cast", self.params.castTimer > 0, function()
    self:triggerState("cast")
  end, C.blue)
  py = py + 24
  drawChip(studio, g, "an_tdash", ax + 8, py, paramW - 16, 20, "Trigger: Dash", self.params.dashTimer > 0, function()
    self:triggerState("dash")
  end, C.cyan)
  py = py + 28
  drawChip(studio, g, "an_addst", ax + 8, py, paramW - 16, 20, "+ Nuevo Estado", false, function()
    local nd = self:addCustomState()
    studio.toast:show("Estado creado: " .. nd.label, C.amber, 1.5)
  end, C.amber)

  -- === 2. PANEL CENTRAL: GRAFO DE ESTADOS INTERACTIVO ===
  g.setColor(C.panelDark)
  g.rectangle("fill", graphX, ay, graphW, topH)
  g.setColor(1, 1, 1, 0.04)
  for gx = graphX, graphX + graphW, 24 do g.line(gx, ay, gx, ay + topH) end
  for gy = ay, ay + topH, 24 do g.line(graphX, gy, graphX + graphW, gy) end

  -- Transiciones con línea y punta de flecha
  for _, tr in ipairs(self.transitions) do
    local a = self:_findNodeById(tr.from)
    local b = self:_findNodeById(tr.to)
    if a and b then
      local x1, y1 = graphX + a.x + a.w * 0.5, ay + a.y + 16
      local x2, y2 = graphX + b.x + b.w * 0.5, ay + b.y + 16
      local activeTr = (tr.to == curState)
      g.setColor(activeTr and C.amber or C.muted)
      g.setLineWidth(activeTr and 2.0 or 1.4)
      g.line(x1, y1, x2, y2)
      local mx, my = (x1 + x2) * 0.5, (y1 + y2) * 0.5
      local ang = math.atan2(y2 - y1, x2 - x1)
      g.polygon("fill",
        mx + math.cos(ang) * 5, my + math.sin(ang) * 5,
        mx + math.cos(ang + 2.4) * 5, my + math.sin(ang + 2.4) * 5,
        mx + math.cos(ang - 2.4) * 5, my + math.sin(ang - 2.4) * 5)
    end
  end

  -- Nodos de estado con barra de progreso en vivo
  local prog = tl:getNormalizedProgress(clip)
  g.setFont(studio.fontSmall)
  for _, nd in ipairs(self.nodes) do
    local nx, ny = graphX + nd.x, ay + nd.y
    local isCur = (nd.id == curState)
    local isSel = (nd.id == self.selectedNodeId)
    local bg = nd.kind == "entry" and { 0.14, 0.48, 0.28, 0.96 }
      or (isCur and { 0.78, 0.38, 0.14, 0.96 } or C.header)
    g.setColor(bg)
    g.rectangle("fill", nx, ny, nd.w, 32, 5, 5)
    if isCur and nd.kind ~= "entry" then
      -- Barra de progreso en vivo estilo Unity Animator
      g.setColor(C.blue)
      g.rectangle("fill", nx + 3, ny + 26, math.max(4, (nd.w - 6) * prog), 3, 1.5, 1.5)
    end
    g.setColor(isSel and C.cyan or (isCur and C.amber or C.border))
    g.setLineWidth((isSel or isCur) and 1.8 or 1)
    g.rectangle("line", nx, ny, nd.w, 32, 5, 5)
    g.setColor(1, 1, 1, 0.96)
    g.printf(nd.label, nx + 4, ny + 8, nd.w - 8, "center")
  end

  -- === 3. PANEL DERECHO: VISOR ANIMATION PREVIEW (Sincronizado con Timeline) ===
  g.setColor(C.panel)
  g.rectangle("fill", prevX, ay, prevW, topH)
  g.setColor(C.bar); g.rectangle("fill", prevX, ay, prevW, 22)
  g.setFont(studio.fontBold); g.setColor(C.cyan)
  g.print("Animation Preview", prevX + 8, ay + 4)
  g.setFont(studio.fontSmall)

  -- Controles del visor: Onion, Flip, Pivote y Zoom
  local cY = ay + 25
  drawChip(studio, g, "ap_oni",  prevX + 6,   cY, 50, 18, "Onion", self.onionSkin, function() self.onionSkin = not self.onionSkin end, C.cyan)
  drawChip(studio, g, "ap_flp",  prevX + 60,  cY, 44, 18, "Flip",  self.flipX,     function() self.flipX = not self.flipX end, C.blue)
  drawChip(studio, g, "ap_piv",  prevX + 108, cY, 44, 18, "Piv",   self.showPivot, function() self.showPivot = not self.showPivot end, C.amber)
  drawChip(studio, g, "ap_zoom", prevX + 156, cY, 64, 18, string.format("Zoom %dx", self.previewZoom), false, function()
    self.previewZoom = (self.previewZoom % 4) + 1
  end)

  -- Área ajedrezada (checkerboard) de previsualización
  local bx, by = prevX + 8, ay + 48
  local bw, bh = prevW - 16, math.max(64, topH - 56)
  g.setScissor(bx, by, bw, bh)
  local tile = 10
  for gy = by, by + bh, tile do
    for gx = bx, bx + bw, tile do
      local odd = ((math.floor((gx - bx) / tile) + math.floor((gy - by) / tile)) % 2) == 1
      g.setColor(odd and 0.14 or 0.10, odd and 0.15 or 0.11, odd and 0.18 or 0.14, 1)
      g.rectangle("fill", gx, gy, tile, tile)
    end
  end

  local pcx, pcy = bx + math.floor(bw * 0.5), by + math.floor(bh * 0.52)
  if self.showPivot then
    g.setColor(0.22, 0.92, 0.96, 0.35); g.setLineWidth(1)
    g.line(bx, pcy + 22, bx + bw, pcy + 22) -- Línea de suelo
    g.line(pcx - 6, pcy, pcx + 6, pcy)
    g.line(pcx, pcy - 6, pcx, pcy + 6)
  end

  local zoomMult = 0.55 + self.previewZoom * 0.22
  if clip then
    -- Onion Skinning (anterior en rojo translúcido, siguiente en azul translúcido)
    if self.onionSkin and fCount > 1 then
      local prevF = ((curFrame - 2) % fCount) + 1
      local nextF = (curFrame % fCount) + 1
      AnimatorEditor.drawClipFrame(g, clip, prevF, pcx - 4, pcy, bw - 18, bh - 22, zoomMult, self.flipX, { 1.0, 0.35, 0.35, 0.30 })
      AnimatorEditor.drawClipFrame(g, clip, nextF, pcx + 4, pcy, bw - 18, bh - 22, zoomMult, self.flipX, { 0.35, 0.72, 1.0, 0.30 })
    end
    -- Fotograma actual exacto (sincronizado con Timeline)
    AnimatorEditor.drawClipFrame(g, clip, curFrame, pcx, pcy, bw - 18, bh - 22, zoomMult, self.flipX, { 1, 1, 1, 1 })
  else
    g.setColor(C.muted)
    g.printf("Abre una hoja en Sprite Editor\no carga una escena con personaje", bx + 8, pcy - 14, bw - 16, "center")
  end

  -- Destello visual de Frame Event disparado
  if tl.eventFlash > 0 and tl.lastFiredEvent then
    g.setColor(C.cyan[1], C.cyan[2], C.cyan[3], math.min(1, tl.eventFlash * 1.5))
    g.rectangle("fill", bx + 6, by + 6, bw - 12, 18, 3, 3)
    g.setColor(0.05, 0.06, 0.08, 1)
    g.printf("EVENTO: " .. tostring(tl.lastFiredEvent.name), bx + 6, by + 8, bw - 12, "center")
  end
  g.setScissor(ax, ay, aw, ah)
  g.setColor(C.border); g.rectangle("line", bx, by, bw, bh, 4, 4)

  -- Divisores verticales internos
  g.setColor(C.canvasBg); g.setLineWidth(3)
  g.line(graphX, ay, graphX, ay + topH)
  g.line(prevX, ay, prevX, ay + topH)
  g.setLineWidth(1)

  -- === 4. DOCK INFERIOR DEL ANIMATOR: TIMELINE DOPESHEET CON MINIATURAS ===
  tl:draw(studio, g, drawChip, ax, ay + topH, aw, timelineH, clip, function(gr, cl, f, fx, fy, fw, fh)
    AnimatorEditor.drawClipFrame(gr, cl, f, fx + fw * 0.5, fy + fh * 0.5, fw, fh, 0.9, self.flipX, { 1, 1, 1, 1 })
  end)
  g.setFont(studio.fontBody)
end

return AnimatorEditor
