-- EVOL Engine — Pathfinding 2D (NavGrid + A* con heap binario + suavizado Line-of-Sight) [P0.3]
-- Características:
--   * Rejilla 2D rápida construible manualmente o automática desde Scene (sólidos) + Water (agua profunda/puentes)
--   * A* en 8 direcciones con prevención de corte de esquinas y costes ponderados por terreno (barro/agua lenta)
--   * Suavizado de ruta por línea de visión (Bresenham) para trayectorias orgánicas sin escalones

local NavGrid = {}
NavGrid.__index = NavGrid

local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min

function NavGrid.new(worldW, worldH, cellSize)
  cellSize = max(8, cellSize or 32)
  local cols = max(1, math.ceil(worldW / cellSize))
  local rows = max(1, math.ceil(worldH / cellSize))
  return setmetatable({
    worldW = worldW,
    worldH = worldH,
    cellSize = cellSize,
    cols = cols,
    rows = rows,
    blocked = {}, -- idx -> true
    costs = {},   -- idx -> multiplicador de coste (>= 1)
  }, NavGrid)
end

function NavGrid:index(cx, cy)
  return (cy - 1) * self.cols + cx
end

function NavGrid:inBounds(cx, cy)
  return cx >= 1 and cx <= self.cols and cy >= 1 and cy <= self.rows
end

function NavGrid:worldToCell(wx, wy)
  local cx = floor(wx / self.cellSize) + 1
  local cy = floor(wy / self.cellSize) + 1
  return max(1, min(self.cols, cx)), max(1, min(self.rows, cy))
end

function NavGrid:cellToWorld(cx, cy)
  return (cx - 0.5) * self.cellSize, (cy - 0.5) * self.cellSize
end

function NavGrid:setBlocked(cx, cy, isBlocked)
  if not self:inBounds(cx, cy) then return end
  self.blocked[self:index(cx, cy)] = isBlocked and true or nil
end

function NavGrid:isBlocked(cx, cy)
  if not self:inBounds(cx, cy) then return true end
  return self.blocked[self:index(cx, cy)] == true
end

function NavGrid:setCost(cx, cy, cost)
  if not self:inBounds(cx, cy) then return end
  self.costs[self:index(cx, cy)] = (cost and cost > 1) and cost or nil
end

function NavGrid:getCost(cx, cy)
  return self.costs[self:index(cx, cy)] or 1.0
end

function NavGrid:setWorldBlockedRect(x1, y1, x2, y2, isBlocked)
  local c1, r1 = self:worldToCell(min(x1, x2), min(y1, y2))
  local c2, r2 = self:worldToCell(max(x1, x2), max(y1, y2))
  for cy = r1, r2 do
    for cx = c1, c2 do
      self:setBlocked(cx, cy, isBlocked ~= false)
    end
  end
end

-- Construye la rejilla automáticamente desde entidades sólidas de Scene y agua profunda de Water/TerrainSplat
function NavGrid:bakeFromWorld(scene, water, terrainSplat, padding)
  padding = padding or 10
  self.blocked = {}
  self.costs = {}

  if scene and scene.entities then
    for _, e in ipairs(scene.entities) do
      if e.solid then
        local hw = (e.collisionHalfWidth or e.collisionRadius or 18) + padding
        local hh = (e.collisionHalfHeight or e.collisionRadius or 18) + padding
        local oy = e.collisionOffsetY or 0
        self:setWorldBlockedRect(e.x - hw, e.y + oy - hh, e.x + hw, e.y + oy + hh, true)
      end
    end
  end

  if water or terrainSplat then
    for cy = 1, self.rows do
      for cx = 1, self.cols do
        if not self:isBlocked(cx, cy) then
          local wx, wy = self:cellToWorld(cx, cy)
          if water and water:isDeepBlocked(wx, wy, terrainSplat) then
            self:setBlocked(cx, cy, true)
          elseif water and water.sampleDepth then
            local d = water:sampleDepth(wx, wy, terrainSplat)
            if d > 0.25 then
              self:setCost(cx, cy, 2.2) -- prefiere puentes y tierra firme
            end
          end
        end
      end
    end
  end
end

-- Comprueba línea de visión libre entre dos celdas (Bresenham) para suavizado de ruta
function NavGrid:hasLineOfSight(c1, r1, c2, r2)
  local dx = abs(c2 - c1)
  local dy = abs(r2 - r1)
  local sx = (c1 < c2) and 1 or -1
  local sy = (r1 < r2) and 1 or -1
  local err = dx - dy
  local x, y = c1, r1
  while true do
    if self:isBlocked(x, y) then return false end
    if x == c2 and y == r2 then return true end
    local e2 = 2 * err
    if e2 > -dy then err = err - dy; x = x + sx end
    if e2 < dx then err = err + dx; y = y + sy end
  end
end

-- Heap binario mínimo ligero para A*
local function heapPush(heap, node, prio)
  local n = #heap + 1
  heap[n] = { node = node, prio = prio }
  while n > 1 do
    local p = floor(n / 2)
    if heap[p].prio <= heap[n].prio then break end
    heap[p], heap[n] = heap[n], heap[p]
    n = p
  end
end

local function heapPop(heap)
  local n = #heap
  if n == 0 then return nil end
  local top = heap[1].node
  heap[1] = heap[n]
  heap[n] = nil
  n = n - 1
  local i = 1
  while true do
    local l, r = i * 2, i * 2 + 1
    local smallest = i
    if l <= n and heap[l].prio < heap[smallest].prio then smallest = l end
    if r <= n and heap[r].prio < heap[smallest].prio then smallest = r end
    if smallest == i then break end
    heap[i], heap[smallest] = heap[smallest], heap[i]
    i = smallest
  end
  return top
end

local DIRS = {
  { 1, 0, 1.0 }, { -1, 0, 1.0 }, { 0, 1, 1.0 }, { 0, -1, 1.0 },
  { 1, 1, 1.41421356 }, { -1, 1, 1.41421356 }, { 1, -1, 1.41421356 }, { -1, -1, 1.41421356 },
}

-- Busca el camino óptimo A* entre (startX, startY) y (goalX, goalY).
-- opts = { smooth = true, maxExpansions = 4000, allowDiagonal = true }
function NavGrid:findPath(startX, startY, goalX, goalY, opts)
  opts = opts or {}
  local sc, sr = self:worldToCell(startX, startY)
  local gc, gr = self:worldToCell(goalX, goalY)
  if self:isBlocked(gc, gr) then return nil end

  local startIdx = self:index(sc, sr)
  local goalIdx = self:index(gc, gr)
  if startIdx == goalIdx then
    return { { x = goalX, y = goalY } }
  end

  local open = {}
  local cameFrom = {}
  local gScore = { [startIdx] = 0 }
  local closed = {}
  local maxExp = opts.maxExpansions or 4000
  local dirCount = (opts.allowDiagonal == false) and 4 or 8

  local function h(cx, cy)
    local dx, dy = abs(gc - cx), abs(gr - cy)
    return (dx + dy) + (1.41421356 - 2) * min(dx, dy) -- distancia octile
  end

  heapPush(open, startIdx, h(sc, sr))
  local expanded = 0

  while #open > 0 and expanded < maxExp do
    local cur = heapPop(open)
    if cur == goalIdx then
      -- Reconstruir celdas
      local cells = {}
      local k = cur
      while k do
        local cy = floor((k - 1) / self.cols) + 1
        local cx = ((k - 1) % self.cols) + 1
        cells[#cells + 1] = { cx = cx, cy = cy }
        k = cameFrom[k]
      end
      -- Invertir
      local rev = {}
      for i = #cells, 1, -1 do rev[#rev + 1] = cells[i] end

      -- Suavizado por línea de visión (String Pulling)
      if opts.smooth ~= false and #rev > 2 then
        local smoothed = { rev[1] }
        local anchor = 1
        while anchor < #rev do
          local farthest = anchor + 1
          for probe = #rev, anchor + 2, -1 do
            if self:hasLineOfSight(rev[anchor].cx, rev[anchor].cy, rev[probe].cx, rev[probe].cy) then
              farthest = probe
              break
            end
          end
          smoothed[#smoothed + 1] = rev[farthest]
          anchor = farthest
        end
        rev = smoothed
      end

      -- Convertir a coordenadas de mundo (último punto exacto = goalX, goalY)
      local path = {}
      for i = 2, #rev do
        if i == #rev then
          path[#path + 1] = { x = goalX, y = goalY }
        else
          local wx, wy = self:cellToWorld(rev[i].cx, rev[i].cy)
          path[#path + 1] = { x = wx, y = wy }
        end
      end
      return path
    end

    if not closed[cur] then
      closed[cur] = true
      expanded = expanded + 1
      local cy = floor((cur - 1) / self.cols) + 1
      local cx = ((cur - 1) % self.cols) + 1
      local baseG = gScore[cur]

      for d = 1, dirCount do
        local dir = DIRS[d]
        local nx, ny = cx + dir[1], cy + dir[2]
        if self:inBounds(nx, ny) and not self:isBlocked(nx, ny) then
          -- Evitar cortar esquinas en movimientos diagonales
          local okDiag = true
          if dir[1] ~= 0 and dir[2] ~= 0 then
            if self:isBlocked(cx + dir[1], cy) or self:isBlocked(cx, cy + dir[2]) then
              okDiag = false
            end
          end
          if okDiag then
            local nIdx = self:index(nx, ny)
            if not closed[nIdx] then
              local tentG = baseG + dir[3] * self:getCost(nx, ny)
              if not gScore[nIdx] or tentG < gScore[nIdx] then
                cameFrom[nIdx] = cur
                gScore[nIdx] = tentG
                heapPush(open, nIdx, tentG + h(nx, ny))
              end
            end
          end
        end
      end
    end
  end

  return nil
end

return NavGrid
