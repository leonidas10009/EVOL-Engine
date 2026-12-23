-- EVOL Engine — Editor Visual de EVOL Shader Graph (Nodos, Cables Bézier y Vista Previa en Vivo)
-- Permite construir, conectar, previsualizar y exportar shaders GLSL interactivamente dentro del motor.

local evol = require("src.engine.evol")
local ShaderGraph = require("src.engine.shader_graph")

local Editor = {}
Editor.__index = Editor

local NODE_W = 148
local HEADER_H = 22
local PORT_H = 18

local TYPE_COLORS = {
  f  = { 0.30, 0.88, 1.00, 1 },
  v2 = { 0.32, 0.96, 0.56, 1 },
  v4 = { 1.00, 0.82, 0.30, 1 },
}

local CAT_COLORS = {
  Entrada    = { 0.20, 0.45, 0.72, 0.95 },
  UV         = { 0.18, 0.56, 0.42, 0.95 },
  Procedural = { 0.52, 0.28, 0.68, 0.95 },
  Mate       = { 0.36, 0.42, 0.52, 0.95 },
  FX         = { 0.76, 0.38, 0.16, 0.95 },
  Sprite     = { 0.26, 0.58, 0.64, 0.95 },
  Salida     = { 0.78, 0.20, 0.22, 0.95 },
}

function Editor.new(opts)
  opts = opts or {}
  local ed = setmetatable({
    nodes = opts.nodes or ShaderGraph.ejemploPortal(),
    active = opts.active == true,
    time = 0,
    shader = nil,
    glsl = "",
    errorMsg = nil,
    draggingId = nil,
    dragOffX = 0,
    dragOffY = 0,
    linkingFrom = nil, -- id de nodo origen arrastrando cable
    mouseX = 0,
    mouseY = 0,
    previewTex = nil,
    font = nil,
  }, Editor)
  ed:recompile()
  return ed
end

function Editor:toggle()
  self.active = not self.active
  return self.active
end

function Editor:recompile()
  local sh, err, glsl = ShaderGraph.compilarShader(self.nodes)
  if self.shader and self.shader ~= sh then
    pcall(self.shader.release, self.shader)
  end
  self.shader = sh
  self.errorMsg = err
  self.glsl = glsl or ""
  return sh ~= nil, err
end

function Editor:addNode(tipo, x, y, extra)
  assert(ShaderGraph.tipos[tipo], "Tipo de nodo desconocido: " .. tostring(tipo))
  local nextId = 1
  while self.nodes[nextId] do nextId = nextId + 1 end
  local node = { tipo = tipo, x = x or 120, y = y or 120, ent = {} }
  if extra then
    for k, v in pairs(extra) do node[k] = v end
  end
  self.nodes[nextId] = node
  self:recompile()
  return nextId
end

function Editor:connect(fromId, toId, inputPort)
  local dst = self.nodes[toId]
  if not dst or not self.nodes[fromId] then return false end
  dst.ent = dst.ent or {}
  local prev = dst.ent[inputPort]
  dst.ent[inputPort] = fromId
  local ok, err = self:recompile()
  if not ok then
    dst.ent[inputPort] = prev
    self:recompile()
    return false, err
  end
  return true
end

function Editor:disconnect(toId, inputPort)
  local dst = self.nodes[toId]
  if not dst or not dst.ent then return false end
  dst.ent[inputPort] = nil
  self:recompile()
  return true
end

function Editor:exportGLSL()
  return self.glsl
end

function Editor:exportJSON()
  return ShaderGraph.serializar(self.nodes)
end

local function nodeHeight(n)
  local def = ShaderGraph.tipos[n.tipo]
  local rows = math.max(1, #(def and def.ent or {}))
  return HEADER_H + rows * PORT_H + 10
end

local function outPinPos(n)
  return n.x + NODE_W, n.y + HEADER_H + 12
end

local function inPinPos(n, portIdx)
  return n.x, n.y + HEADER_H + (portIdx - 1) * PORT_H + 12
end

local function drawBezierWire(g, x1, y1, x2, y2, col)
  local dx = math.max(40, math.abs(x2 - x1) * 0.5)
  local curve = evol.math.newBezierCurve(x1, y1, x1 + dx, y1, x2 - dx, y2, x2, y2)
  g.setColor(col[1], col[2], col[3], 0.92)
  g.setLineWidth(2.2)
  g.line(curve:render(4))
end

function Editor:update(dt)
  self.time = self.time + (dt or 0)
end

function Editor:mousepressed(x, y, button)
  if not self.active then return false end
  self.mouseX, self.mouseY = x, y
  for id, n in pairs(self.nodes) do
    local def = ShaderGraph.tipos[n.tipo]
    -- Pin de salida (iniciar cable)
    if button == 1 and def.sal then
      local ox, oy = outPinPos(n)
      if (x - ox) ^ 2 + (y - oy) ^ 2 <= 100 then
        self.linkingFrom = id
        return true
      end
    end
    -- Pin de entrada (clic derecho desconecta)
    if button == 2 then
      for i = 1, #def.ent do
        local ix, iy = inPinPos(n, i)
        if (x - ix) ^ 2 + (y - iy) ^ 2 <= 100 then
          self:disconnect(id, i)
          return true
        end
      end
    end
    -- Cabecera (arrastrar nodo)
    if button == 1 and x >= n.x and x <= n.x + NODE_W and y >= n.y and y <= n.y + HEADER_H then
      self.draggingId = id
      self.dragOffX = x - n.x
      self.dragOffY = y - n.y
      return true
    end
  end
  return false
end

function Editor:mousemoved(x, y)
  if not self.active then return false end
  self.mouseX, self.mouseY = x, y
  if self.draggingId and self.nodes[self.draggingId] then
    self.nodes[self.draggingId].x = x - self.dragOffX
    self.nodes[self.draggingId].y = y - self.dragOffY
    return true
  end
  return false
end

function Editor:mousereleased(x, y, button)
  if not self.active or button ~= 1 then return false end
  if self.linkingFrom then
    for id, n in pairs(self.nodes) do
      local def = ShaderGraph.tipos[n.tipo]
      for i = 1, #def.ent do
        local ix, iy = inPinPos(n, i)
        if (x - ix) ^ 2 + (y - iy) ^ 2 <= 144 then
          self:connect(self.linkingFrom, id, i)
          self.linkingFrom = nil
          return true
        end
      end
    end
    self.linkingFrom = nil
    return true
  end
  self.draggingId = nil
  return false
end

function Editor:draw()
  if not self.active or not (evol and evol.graphics) then return end
  local g = evol.graphics
  if not self.font then self.font = g.newFont(11) end
  if not self.previewTex then
    local d = evol.image.newImageData(64, 64)
    d:mapPixel(function() return 1, 1, 1, 1 end)
    self.previewTex = g.newImage(d)
    d:release()
  end

  local W, H = g.getDimensions()
  g.push("all")
  g.setFont(self.font)

  -- Fondo del lienzo con rejilla sutil
  g.setColor(0.06, 0.07, 0.10, 0.94)
  g.rectangle("fill", 0, 0, W, H)
  g.setColor(0.14, 0.16, 0.22, 0.55)
  for gx = 0, W, 32 do g.line(gx, 0, gx, H) end
  for gy = 0, H, 32 do g.line(0, gy, W, gy) end

  -- 1. Cables Bézier existentes
  for _, n in pairs(self.nodes) do
    for port, srcId in pairs(n.ent or {}) do
      local src = self.nodes[srcId]
      if src then
        local x1, y1 = outPinPos(src)
        local x2, y2 = inPinPos(n, port)
        local col = TYPE_COLORS[ShaderGraph.tipos[src.tipo].sal] or TYPE_COLORS.f
        drawBezierWire(g, x1, y1, x2, y2, col)
      end
    end
  end

  -- Cable en arrastre
  if self.linkingFrom and self.nodes[self.linkingFrom] then
    local x1, y1 = outPinPos(self.nodes[self.linkingFrom])
    drawBezierWire(g, x1, y1, self.mouseX, self.mouseY, { 1, 0.9, 0.4 })
  end

  -- 2. Tarjetas de nodos
  for id, n in pairs(self.nodes) do
    local def = ShaderGraph.tipos[n.tipo]
    local nh = nodeHeight(n)
    g.setColor(0.10, 0.12, 0.17, 0.96)
    g.rectangle("fill", n.x, n.y, NODE_W, nh, 6, 6)
    local hc = CAT_COLORS[def.cat or "Mate"] or CAT_COLORS.Mate
    g.setColor(hc[1], hc[2], hc[3], hc[4])
    g.rectangle("fill", n.x, n.y, NODE_W, HEADER_H, 6, 6)
    g.setColor(1, 1, 1, 0.95)
    g.print(string.format("#%d %s", id, n.tipo), n.x + 8, n.y + 4)

    for i, e in ipairs(def.ent) do
      local ix, iy = inPinPos(n, i)
      local pc = TYPE_COLORS[e[2]] or TYPE_COLORS.f
      g.setColor(pc)
      g.circle("fill", ix, iy, 4.5)
      g.setColor(0.84, 0.88, 0.94, 0.95)
      g.print(e[1], ix + 8, iy - 6)
    end
    if def.sal then
      local ox, oy = outPinPos(n)
      local pc = TYPE_COLORS[def.sal] or TYPE_COLORS.f
      g.setColor(pc)
      g.circle("fill", ox, oy, 4.5)
    end
  end

  -- 3. Panel de Vista Previa en Vivo (esquina superior derecha)
  local px, py, pw = W - 216, 16, 200
  g.setColor(0.08, 0.09, 0.13, 0.95)
  g.rectangle("fill", px - 8, py - 8, pw + 16, pw + 44, 8, 8)
  g.setColor(0.95, 0.55, 0.22, 0.85)
  g.rectangle("line", px - 8, py - 8, pw + 16, pw + 44, 8, 8)
  g.setColor(1, 0.88, 0.52, 1)
  g.print("EVOL Shader Graph · Preview", px, py - 2)
  if self.shader then
    pcall(self.shader.send, self.shader, "tiempo", self.time)
    g.setShader(self.shader)
    g.setColor(1, 1, 1, 1)
    g.draw(self.previewTex, px, py + 18, 0, pw / 64, pw / 64)
    g.setShader()
  else
    g.setColor(1, 0.35, 0.30, 1)
    g.printf("Error: " .. tostring(self.errorMsg), px, py + 24, pw)
  end

  g.pop()
end

return Editor
