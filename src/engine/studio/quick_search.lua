-- EVOL Studio — Quick Search (Ctrl+K) estilo Unity Search / VS Code Command Palette
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local QuickSearch = {}
QuickSearch.__index = QuickSearch

function QuickSearch.new()
  return setmetatable({
    open = false,
    query = "",
    selectedIdx = 1,
    results = {},
    allItems = {},
  }, QuickSearch)
end

function QuickSearch:show(items)
  self.allItems = items or {}
  self.query = ""
  self.selectedIdx = 1
  self.open = true
  self:_filter()
end

function QuickSearch:close()
  self.open = false
  self.query = ""
  self.results = {}
end

function QuickSearch:_filter()
  local q = (self.query or ""):lower():match("^%s*(.-)%s*$")
  local out = {}
  for _, it in ipairs(self.allItems) do
    local hay = ((it.label or "") .. " " .. (it.category or "") .. " " .. (it.detail or "")):lower()
    if q == "" or hay:find(q, 1, true) then
      out[#out + 1] = it
    end
  end
  self.results = out
  if self.selectedIdx > #out then self.selectedIdx = math.max(1, #out) end
end

function QuickSearch:textinput(ch)
  if not self.open then return false end
  if type(ch) == "string" and ch ~= "" then
    self.query = self.query .. ch
    self.selectedIdx = 1
    self:_filter()
  end
  return true
end

function QuickSearch:executeSelected()
  local it = self.results[self.selectedIdx]
  self:close()
  if it and it.onSelect then
    it.onSelect()
    return true
  end
  return false
end

function QuickSearch:keypressed(key)
  if not self.open then return false end
  if key == "escape" then
    self:close()
    return true
  elseif key == "return" or key == "kpenter" then
    self:executeSelected()
    return true
  elseif key == "up" then
    self.selectedIdx = math.max(1, self.selectedIdx - 1)
    return true
  elseif key == "down" then
    self.selectedIdx = math.min(math.max(1, #self.results), self.selectedIdx + 1)
    return true
  elseif key == "backspace" then
    if #self.query > 0 then
      local b = #self.query
      while b > 1 and self.query:byte(b) >= 128 and self.query:byte(b) < 192 do b = b - 1 end
      self.query = self.query:sub(1, b - 1)
      self.selectedIdx = 1
      self:_filter()
    end
    return true
  end
  return true
end

function QuickSearch:mousepressed(x, y, button, W, H)
  if not self.open then return false end
  local mw, mh = 520, 320
  local mx, my = math.floor((W - mw) * 0.5), math.floor(H * 0.16)
  if x < mx or x > mx + mw or y < my or y > my + mh then
    self:close()
    return true
  end
  if button == 1 then
    local listY = my + 44
    local maxShow = math.min(10, #self.results)
    for i = 1, maxShow do
      local ry = listY + (i - 1) * 26
      if y >= ry and y <= ry + 24 then
        self.selectedIdx = i
        self:executeSelected()
        return true
      end
    end
  end
  return true
end

function QuickSearch:draw(g, fontBody, fontSmall, W, H)
  if not self.open then return end
  local mw, mh = 520, 320
  local mx, my = math.floor((W - mw) * 0.5), math.floor(H * 0.16)
  g.setColor(0.02, 0.03, 0.05, 0.55)
  g.rectangle("fill", 0, 0, W, H)

  g.setColor(0.10, 0.11, 0.145, 0.98)
  g.rectangle("fill", mx, my, mw, mh, 7, 7)
  g.setColor(C.blue); g.setLineWidth(1.5)
  g.rectangle("line", mx, my, mw, mh, 7, 7)

  -- Campo de búsqueda
  g.setColor(C.inputFocus)
  g.rectangle("fill", mx + 10, my + 10, mw - 20, 26, 4, 4)
  g.setColor(C.blue); g.setLineWidth(1)
  g.rectangle("line", mx + 10, my + 10, mw - 20, 26, 4, 4)
  if fontBody then g.setFont(fontBody) end
  if self.query == "" then
    g.setColor(C.muted)
    g.print("Quick Search (Ctrl+K): busca objetos, comandos o paneles...", mx + 18, my + 16)
  else
    g.setColor(C.text)
    g.print(self.query .. "|", mx + 18, my + 16)
  end

  -- Lista de resultados
  local listY = my + 44
  local maxShow = math.min(10, #self.results)
  if fontSmall then g.setFont(fontSmall) end
  if maxShow == 0 then
    g.setColor(C.muted)
    g.print("Sin coincidencias para '" .. self.query .. "'", mx + 18, listY + 8)
  else
    for i = 1, maxShow do
      local it = self.results[i]
      local ry = listY + (i - 1) * 26
      local isSel = (i == self.selectedIdx)
      if isSel then
        g.setColor(C.rowSel)
        g.rectangle("fill", mx + 10, ry, mw - 20, 24, 3, 3)
      end
      local catCol = it.category == "Escena" and C.amber or (it.category == "Comando" and C.cyan or C.green)
      g.setColor(catCol)
      g.print("[" .. (it.category or "Item") .. "]", mx + 16, ry + 5)
      g.setColor(isSel and { 1, 1, 1, 1 } or C.text)
      g.print(it.label or "", mx + 98, ry + 5)
      if it.detail then
        g.setColor(C.muted)
        g.printf(it.detail, mx + 98, ry + 5, mw - 116, "right")
      end
    end
  end
  if fontBody then g.setFont(fontBody) end
end

return QuickSearch
