-- EVOL Studio — Console Avanzada (Collapse, Clear on Play, Error Pause, Filtro, Buscador y Stack Trace)
local Theme = require("src.engine.studio.theme")
local C = Theme.C

local ConsolePanel = {}
ConsolePanel.__index = ConsolePanel

function ConsolePanel.new()
  return setmetatable({
    collapse = false,
    clearOnPlay = false,
    errorPause = false,
    search = "",
    selectedIdx = nil,
  }, ConsolePanel)
end

--- Agrupa (si collapse=true) y filtra los logs según nivel y búsqueda.
function ConsolePanel:getEntries(logs, levelFilter)
  local q = (self.search or ""):lower():match("^%s*(.-)%s*$")
  local filtered = {}
  local collapsedMap = {}
  local counts = { ALL = 0, INFO = 0, WARN = 0, ERROR = 0 }

  for _, item in ipairs(logs or {}) do
    local lv = item.level or "INFO"
    counts.ALL = counts.ALL + 1
    if counts[lv] ~= nil then counts[lv] = counts[lv] + 1 end
    local matchLvl = (levelFilter == "ALL" or lv == levelFilter)
    local matchQ = (q == "" or tostring(item.msg or ""):lower():find(q, 1, true) ~= nil)
    if matchLvl and matchQ then
      if self.collapse then
        local key = lv .. "|" .. tostring(item.msg or "")
        local existing = collapsedMap[key]
        if existing then
          existing.count = existing.count + 1
        else
          local entry = { level = lv, msg = tostring(item.msg or ""), trace = item.trace, count = 1 }
          collapsedMap[key] = entry
          filtered[#filtered + 1] = entry
        end
      else
        filtered[#filtered + 1] = { level = lv, msg = tostring(item.msg or ""), trace = item.trace, count = 1 }
      end
    end
  end
  return filtered, counts
end

function ConsolePanel:draw(studio, g, drawChip, x, y, w, h, tabH)
  local barY = y + tabH
  g.setColor(C.bar); g.rectangle("fill", x, barY, w, 22)
  local entries, counts = self:getEntries(studio.logs, studio.consoleFilter)

  drawChip(studio, g, "con_clr",  x + 6,   barY + 2, 52, 18, "Limpiar", false, function()
    studio.logs = {}
    self.selectedIdx = nil
  end)
  drawChip(studio, g, "con_col",  x + 62,  barY + 2, 64, 18, "Collapse", self.collapse, function()
    self.collapse = not self.collapse
  end, C.cyan)
  drawChip(studio, g, "con_cop",  x + 130, barY + 2, 82, 18, "ClearOnPlay", self.clearOnPlay, function()
    self.clearOnPlay = not self.clearOnPlay
  end, C.blue)
  drawChip(studio, g, "con_ep",   x + 216, barY + 2, 76, 18, "ErrorPause", self.errorPause, function()
    self.errorPause = not self.errorPause
  end, C.red)

  local fx = x + 300
  drawChip(studio, g, "con_all", fx,       barY + 2, 56, 18, "Todo:" .. counts.ALL,  studio.consoleFilter == "ALL",   function() studio.consoleFilter = "ALL" end, C.blue)
  drawChip(studio, g, "con_inf", fx + 60,  barY + 2, 56, 18, "Info:" .. counts.INFO, studio.consoleFilter == "INFO",  function() studio.consoleFilter = "INFO" end, C.green)
  drawChip(studio, g, "con_wrn", fx + 120, barY + 2, 60, 18, "Warn:" .. counts.WARN, studio.consoleFilter == "WARN",  function() studio.consoleFilter = "WARN" end, C.amber)
  drawChip(studio, g, "con_err", fx + 184, barY + 2, 58, 18, "Err:" .. counts.ERROR, studio.consoleFilter == "ERROR", function() studio.consoleFilter = "ERROR" end, C.red)

  -- Buscador en Console
  local sx = fx + 248
  local sw = math.max(90, x + w - sx - 8)
  if sw >= 90 then
    local act = studio.textFocus:isActive("con_search")
    studio:_addBtn("con_sbtn", sx, barY + 2, sw, 18, function()
      studio.textFocus:open("con_search", self.search, {
        numeric = false,
        onCommit = function(v) self.search = v or "" end,
      })
    end)
    g.setColor(act and C.inputFocus or C.inputBg)
    g.rectangle("fill", sx, barY + 2, sw, 18, 3, 3)
    g.setColor(act and C.blue or C.border); g.setLineWidth(1)
    g.rectangle("line", sx, barY + 2, sw, 18, 3, 3)
    g.setFont(studio.fontSmall)
    if act then
      self.search = studio.textFocus.active.text
      g.setColor(C.text); g.print(self.search .. "|", sx + 5, barY + 4)
    elseif self.search ~= "" then
      g.setColor(C.text); g.print(self.search, sx + 5, barY + 4)
    else
      g.setColor(C.muted); g.print("Filtrar logs...", sx + 5, barY + 4)
    end
  end

  -- Lista de logs + panel de detalle inferior cuando hay selección
  local detailH = (self.selectedIdx and entries[self.selectedIdx]) and 42 or 0
  local listY = barY + 24
  local listH = math.max(20, (y + h) - listY - detailH - 2)
  local maxRows = math.max(1, math.floor(listH / 19))
  local startIdx = math.max(1, #entries - maxRows + 1)

  g.setFont(studio.fontSmall)
  local ly = listY
  for i = startIdx, #entries do
    local item = entries[i]
    local isSel = (self.selectedIdx == i)
    studio:_addBtn("crow_" .. i, x + 2, ly, w - 4, 18, function()
      self.selectedIdx = isSel and nil or i
    end)
    if isSel then
      g.setColor(C.rowSel); g.rectangle("fill", x + 2, ly, w - 4, 18)
    end
    g.setColor(item.level == "ERROR" and C.red or (item.level == "WARN" and C.amber or C.green))
    g.print("[" .. item.level .. "]", x + 10, ly + 2)
    g.setColor(isSel and { 1, 1, 1, 1 } or C.text)
    g.print(item.msg:sub(1, 128), x + 60, ly + 2)
    if item.count > 1 then
      g.setColor(C.header); g.rectangle("fill", x + w - 42, ly + 1, 34, 16, 8, 8)
      g.setColor(C.cyan); g.printf("x" .. item.count, x + w - 42, ly + 2, 34, "center")
    end
    ly = ly + 19
  end

  -- Subpanel inferior de detalle / Stack Trace
  if detailH > 0 then
    local sel = entries[self.selectedIdx]
    local dy = y + h - detailH
    g.setColor(C.divider); g.line(x, dy, x + w, dy)
    g.setColor(0.08, 0.09, 0.115, 1); g.rectangle("fill", x, dy + 1, w, detailH - 1)
    g.setColor(C.amber); g.print("Detalle [" .. sel.level .. "]: " .. sel.msg, x + 10, dy + 5)
    g.setColor(C.muted); g.print(sel.trace or "Fuente: EVOL Studio Runtime (sin traza de error adicional)", x + 10, dy + 22)
  end
  g.setFont(studio.fontBody)
end

return ConsolePanel
