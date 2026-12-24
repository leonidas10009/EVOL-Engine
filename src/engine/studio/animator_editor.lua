-- EVOL Studio — Animator Editor, BlendTree 2D Visual & Animation Preview Profesional (estilo Unity + Aseprite)
-- Incluye:
--   * Panel lateral Parameters (moving, moveX, moveY, facing 4D, Trigger Cast, Trigger Dash, + Estado)
--   * Grafo de Estados interactivo con nodos arrastrables y barra de progreso en vivo (0..100%)
--   * Editor visual de BlendTree 2D estilo Unity: plano cartesiano interactivo (moveX, moveY),
--     punto rojo arrastrable, círculos de peso/influencia en vivo, selector de Blend Type y lista de Motions
--   * Animation Preview sincronizado con el Timeline: fondo ajedrezado, Zoom (1x..4x),
--     Flip H (espejo), Guía de Pivote/Suelo, Onion Skinning (anterior rojo / siguiente azul)
--     y destello visual de Frame Events.

local Theme = require("src.engine.studio.theme")
local C = Theme.C

local AnimatorEditor = {}
AnimatorEditor.__index = AnimatorEditor

AnimatorEditor.BLEND_TYPES = {
  "2D Simple Directional",
  "2D Freeform Directional",
  "2D Freeform Cartesian",
}

function AnimatorEditor.new()
  return setmetatable({
    viewMode = "graph", -- "graph" (Base Layer) | "blendtree" (Editor BlendTree 2D)
    params = {
      moving = false,
      facing = "down", -- "up" | "down" | "left" | "right"
      moveX = 0.0,
      moveY = 0.0,
      castTimer = 0,
      dashTimer = 0,
    },
    -- Configuración del BlendTree 2D (estilo Unity)
    blendTree = {
      name = "BlendTree 2D",
      blendTypeIdx = 1,
      paramX = "moveX",
      paramY = "moveY",
      selectedMotionIdx = 1,
      motions = {
        { clip = "idle",       label = "Idle",       x =  0.0, y =  0.0, speed = 1.0 },
        { clip = "walk_up",    label = "Walk_Up",    x =  0.0, y = -1.0, speed = 1.0 },
        { clip = "walk_down",  label = "Walk_Down",  x =  0.0, y =  1.0, speed = 1.0 },
        { clip = "walk_left",  label = "Walk_Left",  x = -1.0, y =  0.0, speed = 1.0 },
        { clip = "walk_right", label = "Walk_Right", x =  1.0, y =  0.0, speed = 1.0 },
      },
    },
    -- Opciones del visor Animation Preview
    previewZoom = 2,
    flipX = false,
    onionSkin = true,
    showPivot = true,
    selectedNodeId = "idle",
    draggingNode = nil,
    draggingBlendPoint = false,
    _blendPlaneRect = nil, -- { x, y, w, h }
    -- Nodos del grafo (ajustados para que quepan todos con holgura en 1280px)
    nodes = {
      { id = "entry",      label = "Entry",        x = 12,  y = 48,  w = 78,  kind = "entry" },
      { id = "idle",       label = "Idle",         x = 114, y = 48,  w = 98,  kind = "state" },
      { id = "locomotion", label = "BlendTree 2D", x = 114, y = 132, w = 110, kind = "blend" },
      { id = "cast",       label = "Lantern Cast", x = 242, y = 36,  w = 104, kind = "state" },
      { id = "dash",       label = "Dash",         x = 242, y = 126, w = 104, kind = "state" },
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
    x = 114 + ((idx % 2) * 124),
    y = 196,
    w = 104,
    kind = "state",
  }
  self.nodes[#self.nodes + 1] = node
  self.transitions[#self.transitions + 1] = { from = "idle", to = id }
  self.selectedNodeId = id
  return node
end

function AnimatorEditor:cycleBlendType()
  local bt = self.blendTree
  bt.blendTypeIdx = (bt.blendTypeIdx % #AnimatorEditor.BLEND_TYPES) + 1
  return AnimatorEditor.BLEND_TYPES[bt.blendTypeIdx]
end

function AnimatorEditor:addBlendMotion(clipKey, x, y)
  local bt = self.blendTree
  local idx = #bt.motions + 1
  local m = {
    clip = clipKey or "walk_down",
    label = (clipKey or "Motion") .. "_" .. idx,
    x = x or 0.5,
    y = y or 0.5,
    speed = 1.0,
  }
  bt.motions[idx] = m
  bt.selectedMotionIdx = idx
  return m
end

function AnimatorEditor:removeBlendMotion(idx)
  local bt = self.blendTree
  if #bt.motions <= 1 or not bt.motions[idx] then return false end
  table.remove(bt.motions, idx)
  bt.selectedMotionIdx = math.max(1, math.min(#bt.motions, bt.selectedMotionIdx))
  return true
end

--- Calcula los pesos normalizados (0..1) de cada Motion del BlendTree 2D según (moveX, moveY) y devuelve el dominante.
function AnimatorEditor:computeBlendWeights()
  local px = self.params.moveX or 0
  local py = self.params.moveY or 0
  local motions = self.blendTree.motions
  local weights = {}
  local sum = 0
  local bestIdx, bestW = 1, -1

  for i, m in ipairs(motions) do
    local dx = px - (m.x or 0)
    local dy = py - (m.y or 0)
    local d = math.sqrt(dx * dx + dy * dy)
    local w = 1 / (d * d + 0.04)
    weights[i] = w
    sum = sum + w
  end
  for i = 1, #motions do
    weights[i] = (sum > 0) and (weights[i] / sum) or (1 / math.max(1, #motions))
    if weights[i] > bestW then
      bestW = weights[i]
      bestIdx = i
    end
  end
  return weights, bestIdx
end

function AnimatorEditor:setBlendPoint(mx, my)
  self.params.moveX = math.max(-1, math.min(1, mx))
  self.params.moveY = math.max(-1, math.min(1, my))
  local mag = math.sqrt(self.params.moveX ^ 2 + self.params.moveY ^ 2)
  self.params.moving = mag > 0.18
  if math.abs(self.params.moveX) > math.abs(self.params.moveY) then
    self.params.facing = (self.params.moveX < 0) and "left" or "right"
  elseif mag > 0.18 then
    self.params.facing = (self.params.moveY < 0) and "up" or "down"
  end
end

function AnimatorEditor:getActiveState(world)
  if self.params.dashTimer > 0 then return "dash" end
  if self.params.castTimer > 0 then return "cast" end
  if self.viewMode == "blendtree" then return "locomotion" end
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

--- Resuelve el clip activo para previsualizar (prioriza clip de Sprite Editor si existe, o los clips reales de Lumen).
function AnimatorEditor:resolveActiveClip(studio)
  local custom = studio.animatorClips and studio.animatorClips[studio.activeClipIdx]
  if custom and custom.image and custom.quads and #custom.quads > 0 then
    return custom
  end
  local w = studio.app and studio.app.world
  local pclips = w and w.playerClips
  if not pclips then return nil end

  if self.viewMode == "blendtree" then
    local _, bestIdx = self:computeBlendWeights()
    local m = self.blendTree.motions[bestIdx]
    local key = m and m.clip or "idle"
    local mats = pclips[key] or pclips.idle
    if mats and #mats > 0 then
      return { name = "BT: " .. (m and m.label or key), materials = mats }
    end
  end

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

--- Dibuja un fotograma específico `fIdx` de un clip (soporta `mat.texture` de Materials.new, `mat.image` y quads de Sprite Editor).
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
    img = mat and (mat.texture or mat.image or mat.albedo)
    if not img then return false end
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

function AnimatorEditor:_updateBlendFromScreen(sx, sy)
  local r = self._blendPlaneRect
  if not r then return end
  local nx = ((sx - r.x) / math.max(1, r.w)) * 2 - 1
  local ny = ((sy - r.y) / math.max(1, r.h)) * 2 - 1
  self:setBlendPoint(nx, ny)
end

function AnimatorEditor:mousepressed(x, y, button)
  if button ~= 1 then return false end
  if self.viewMode == "blendtree" and self._blendPlaneRect then
    local r = self._blendPlaneRect
    if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
      self.draggingBlendPoint = true
      self:_updateBlendFromScreen(x, y)
      return true
    end
    return false
  end
  local ox, oy = self._graphOrigin.x, self._graphOrigin.y
  for i = #self.nodes, 1, -1 do
    local nd = self.nodes[i]
    local nx, ny = ox + nd.x, oy + nd.y
    if x >= nx and x <= nx + nd.w and y >= ny and y <= ny + 32 then
      if nd.id == "locomotion" and self.selectedNodeId == "locomotion" then
        -- Segundo clic en BlendTree 2D abre el Editor visual de Blend Tree (como doble clic en Unity)
        self.viewMode = "blendtree"
        return true
      end
      self.selectedNodeId = nd.id
      if nd.id == "locomotion" then
        self.params.moving = true
        if self.params.moveX == 0 and self.params.moveY == 0 then
          self:setBlendPoint(0, 1)
        end
      elseif nd.id == "idle" then
        self.params.moving = false
        self.params.moveX, self.params.moveY = 0, 0
      elseif nd.id == "cast" then
        self:triggerState("cast")
      elseif nd.id == "dash" then
        self:triggerState("dash")
      end
      self.draggingNode = { node = nd, offX = x - nx, offY = y - ny }
      return true
    end
  end
  return false
end

function AnimatorEditor:mousemoved(x, y)
  if self.draggingBlendPoint then
    self:_updateBlendFromScreen(x, y)
    return true
  end
  if not self.draggingNode then return false end
  local d = self.draggingNode
  d.node.x = math.max(6, math.floor(x - self._graphOrigin.x - d.offX))
  d.node.y = math.max(28, math.floor(y - self._graphOrigin.y - d.offY))
  return true
end

function AnimatorEditor:mousereleased()
  if self.draggingBlendPoint then
    self.draggingBlendPoint = false
    return true
  end
  if self.draggingNode then
    self.draggingNode = nil
    return true
  end
  return false
end

function AnimatorEditor:draw(studio, g, drawChip, ax, ay, aw, ah)
  local timelineH = 104
  local topH = math.max(140, ah - timelineH)
  local paramW = math.min(162, math.floor(aw * 0.22))
  local prevW  = math.min(224, math.floor(aw * 0.30))
  local graphX = ax + paramW
  local graphW = math.max(160, aw - paramW - prevW)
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
  drawChip(studio, g, "an_pmov", ax + 8, py, paramW - 16, 19, "moving: " .. (self.params.moving and "TRUE" or "false"), self.params.moving, function()
    self.params.moving = not self.params.moving
    if self.params.moving then
      self:setBlendPoint(0, 1)
      self.selectedNodeId = "locomotion"
    else
      self:setBlendPoint(0, 0)
      self.selectedNodeId = "idle"
    end
  end, C.green)
  py = py + 23
  g.setColor(C.muted)
  g.print(string.format("moveX: %+.2f · moveY: %+.2f", self.params.moveX or 0, self.params.moveY or 0), ax + 8, py)
  py = py + 15
  local dirs = { { "up", "U", 0, -1 }, { "down", "D", 0, 1 }, { "left", "L", -1, 0 }, { "right", "R", 1, 0 } }
  local dw = math.floor((paramW - 22) / 4)
  for i, d in ipairs(dirs) do
    drawChip(studio, g, "an_dir_" .. d[1], ax + 8 + (i - 1) * (dw + 2), py, dw, 19, d[2], self.params.facing == d[1] and self.params.moving, function()
      self:setBlendPoint(d[3], d[4])
      self.selectedNodeId = "locomotion"
    end, C.blue)
  end
  py = py + 24
  drawChip(studio, g, "an_tcast", ax + 8, py, paramW - 16, 19, "Trigger: Cast", self.params.castTimer > 0, function()
    self.viewMode = "graph"
    self:triggerState("cast")
  end, C.blue)
  py = py + 23
  drawChip(studio, g, "an_tdash", ax + 8, py, paramW - 16, 19, "Trigger: Dash", self.params.dashTimer > 0, function()
    self.viewMode = "graph"
    self:triggerState("dash")
  end, C.cyan)
  py = py + 25
  drawChip(studio, g, "an_btbtn", ax + 8, py, paramW - 16, 20, self.viewMode == "blendtree" and "< Volver a Grafo" or "Editar BlendTree 2D", self.viewMode == "blendtree", function()
    self.viewMode = (self.viewMode == "blendtree") and "graph" or "blendtree"
  end, C.accent)
  py = py + 24
  drawChip(studio, g, "an_addst", ax + 8, py, paramW - 16, 19, "+ Nuevo Estado", false, function()
    self.viewMode = "graph"
    local nd = self:addCustomState()
    studio.toast:show("Estado creado: " .. nd.label, C.amber, 1.5)
  end, C.amber)

  -- === 2. PANEL CENTRAL: GRAFO BASE LAYER O EDITOR VISUAL BLENDTREE 2D ===
  g.setColor(C.panelDark)
  g.rectangle("fill", graphX, ay, graphW, topH)
  g.setColor(C.bar); g.rectangle("fill", graphX, ay, graphW, 22)
  drawChip(studio, g, "an_bc_base", graphX + 6, ay + 2, 78, 18, "Base Layer", self.viewMode == "graph", function()
    self.viewMode = "graph"
  end, C.blue)
  drawChip(studio, g, "an_bc_bt", graphX + 88, ay + 2, 92, 18, "BlendTree 2D", self.viewMode == "blendtree", function()
    self.viewMode = "blendtree"
  end, C.accent)

  if self.viewMode == "blendtree" then
    -- === EDITOR VISUAL DE BLENDTREE 2D (estilo Unity) ===
    local bt = self.blendTree
    local weights, bestIdx = self:computeBlendWeights()
    local btType = AnimatorEditor.BLEND_TYPES[bt.blendTypeIdx] or AnimatorEditor.BLEND_TYPES[1]
    drawChip(studio, g, "bt_type", graphX + 186, ay + 2, math.max(120, graphW - 194), 18, btType, false, function()
      local nt = self:cycleBlendType()
      studio.toast:show("Blend Type: " .. nt, C.cyan, 1.5)
    end, C.cyan)

    -- Plano cartesiano 2D interactivo a la izquierda
    local planeSize = math.min(topH - 42, math.floor(graphW * 0.48), 186)
    local plX = graphX + 14
    local plY = ay + 30
    self._blendPlaneRect = { x = plX, y = plY, w = planeSize, h = planeSize }

    g.setColor(C.inputBg); g.rectangle("fill", plX, plY, planeSize, planeSize, 5, 5)
    -- Rejilla y ejes X/Y
    g.setColor(1, 1, 1, 0.06); g.setLineWidth(1)
    for k = 1, 3 do
      local gx = plX + planeSize * (k / 4)
      local gy = plY + planeSize * (k / 4)
      g.line(gx, plY, gx, plY + planeSize)
      g.line(plX, gy, plX + planeSize, gy)
    end
    g.setColor(C.muted[1], C.muted[2], C.muted[3], 0.45)
    g.line(plX + planeSize * 0.5, plY, plX + planeSize * 0.5, plY + planeSize)
    g.line(plX, plY + planeSize * 0.5, plX + planeSize, plY + planeSize * 0.5)
    g.setColor(C.border); g.rectangle("line", plX, plY, planeSize, planeSize, 5, 5)

    -- Dibujar Motion Children y sus círculos de influencia (pesos)
    for i, m in ipairs(bt.motions) do
      local mx = plX + ((m.x + 1) * 0.5) * planeSize
      local my = plY + ((m.y + 1) * 0.5) * planeSize
      local wt = weights[i] or 0
      local rad = 8 + wt * 26
      g.setColor(C.blue[1], C.blue[2], C.blue[3], 0.14 + wt * 0.32)
      g.circle("fill", mx, my, rad)
      g.setColor(i == bestIdx and C.cyan or C.blue)
      g.circle("line", mx, my, rad)
      g.setColor(i == bestIdx and C.amber or C.blue)
      g.polygon("fill", mx, my - 5, mx + 5, my, mx, my + 5, mx - 5, my)
      g.setColor(C.text)
      g.print(m.label:sub(1, 7), mx + 6, my - 6)
    end

    -- Punto Rojo Arrastrable (moveX, moveY) estilo Unity BlendTree
    local rx = plX + (((self.params.moveX or 0) + 1) * 0.5) * planeSize
    local ry = plY + (((self.params.moveY or 0) + 1) * 0.5) * planeSize
    g.setColor(C.red)
    g.circle("fill", rx, ry, 5.5)
    g.setColor(1, 1, 1, 0.95)
    g.circle("line", rx, ry, 5.5)

    g.setColor(C.muted)
    g.print(string.format("Arrastra el punto rojo · (%.2f, %.2f)", self.params.moveX or 0, self.params.moveY or 0), plX, plY + planeSize + 4)

    -- Tabla de Motions a la derecha del plano 2D
    local listX = plX + planeSize + 12
    local listW = math.max(120, (graphX + graphW) - listX - 8)
    local ly = ay + 30
    g.setColor(C.amber); g.print("Motions (Clip · X,Y · Peso)", listX, ly)
    drawChip(studio, g, "bt_addm", listX + listW - 56, ly - 2, 56, 17, "+ Motion", false, function()
      self:addBlendMotion("walk_down", 0.5, 0.5)
    end, C.green)
    ly = ly + 22
    for i, m in ipairs(bt.motions) do
      if ly + 20 <= ay + topH - 4 then
        local isBest = (i == bestIdx)
        local isSel = (i == bt.selectedMotionIdx)
        studio:_addBtn("bt_m_" .. i, listX, ly, listW - 22, 19, function()
          bt.selectedMotionIdx = i
          self:setBlendPoint(m.x, m.y)
        end)
        g.setColor(isSel and C.rowSel or (isBest and { 0.16, 0.28, 0.42, 0.85 } or C.panel))
        g.rectangle("fill", listX, ly, listW - 22, 19, 3, 3)
        g.setColor(isBest and C.amber or C.text)
        g.print(string.format("%s (%.1f,%.1f) %d%%", m.label:sub(1, 10), m.x, m.y, math.floor((weights[i] or 0) * 100 + 0.5)), listX + 5, ly + 3)
        drawChip(studio, g, "bt_dm_" .. i, listX + listW - 19, ly, 19, 19, "x", false, function()
          self:removeBlendMotion(i)
        end, C.red)
        ly = ly + 22
      end
    end
  else
    self._blendPlaneRect = nil
    g.setColor(1, 1, 1, 0.04)
    for gx = graphX, graphX + graphW, 24 do g.line(gx, ay + 22, gx, ay + topH) end
    for gy = ay + 22, ay + topH, 24 do g.line(graphX, gy, graphX + graphW, gy) end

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
        g.setColor(C.blue)
        g.rectangle("fill", nx + 3, ny + 26, math.max(4, (nd.w - 6) * prog), 3, 1.5, 1.5)
      end
      g.setColor(isSel and C.cyan or (isCur and C.amber or C.border))
      g.setLineWidth((isSel or isCur) and 1.8 or 1)
      g.rectangle("line", nx, ny, nd.w, 32, 5, 5)
      g.setColor(1, 1, 1, 0.96)
      g.printf(nd.label, nx + 4, ny + 8, nd.w - 8, "center")
    end
  end

  -- === 3. PANEL DERECHO: VISOR ANIMATION PREVIEW (Sincronizado con Timeline) ===
  g.setColor(C.panel)
  g.rectangle("fill", prevX, ay, prevW, topH)
  g.setColor(C.bar); g.rectangle("fill", prevX, ay, prevW, 22)
  g.setFont(studio.fontBold); g.setColor(C.cyan)
  g.print("Animation Preview", prevX + 8, ay + 4)
  g.setFont(studio.fontSmall)

  local cY = ay + 25
  drawChip(studio, g, "ap_oni",  prevX + 6,   cY, 48, 18, "Onion", self.onionSkin, function() self.onionSkin = not self.onionSkin end, C.cyan)
  drawChip(studio, g, "ap_flp",  prevX + 58,  cY, 42, 18, "Flip",  self.flipX,     function() self.flipX = not self.flipX end, C.blue)
  drawChip(studio, g, "ap_piv",  prevX + 104, cY, 40, 18, "Piv",   self.showPivot, function() self.showPivot = not self.showPivot end, C.amber)
  drawChip(studio, g, "ap_zoom", prevX + 148, cY, 68, 18, string.format("Zoom %dx", self.previewZoom), false, function()
    self.previewZoom = (self.previewZoom % 4) + 1
  end)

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
    g.line(bx, pcy + 26, bx + bw, pcy + 26)
    g.line(pcx - 6, pcy, pcx + 6, pcy)
    g.line(pcx, pcy - 6, pcx, pcy + 6)
  end

  local zoomMult = 0.55 + self.previewZoom * 0.22
  if clip then
    if self.onionSkin and fCount > 1 then
      local prevF = ((curFrame - 2) % fCount) + 1
      local nextF = (curFrame % fCount) + 1
      AnimatorEditor.drawClipFrame(g, clip, prevF, pcx - 4, pcy, bw - 18, bh - 22, zoomMult, self.flipX, { 1.0, 0.35, 0.35, 0.30 })
      AnimatorEditor.drawClipFrame(g, clip, nextF, pcx + 4, pcy, bw - 18, bh - 22, zoomMult, self.flipX, { 0.35, 0.72, 1.0, 0.30 })
    end
    AnimatorEditor.drawClipFrame(g, clip, curFrame, pcx, pcy, bw - 18, bh - 22, zoomMult, self.flipX, { 1, 1, 1, 1 })
  else
    g.setColor(C.muted)
    g.printf("Abre una hoja en Sprite Editor\no carga una escena con personaje", bx + 8, pcy - 14, bw - 16, "center")
  end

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
