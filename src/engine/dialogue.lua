-- EVOL Engine — Sistema de Diálogos Ramificados (Dialogue) [P1.2]
-- Grafos de conversación con hablante, texto localizado vía I18n, elecciones condicionales
-- y emisión automática de eventos hacia TriggerZone o callbacks de gameplay.

local Dialogue = {}
Dialogue.__index = Dialogue

function Dialogue.new(opts)
  opts = opts or {}
  return setmetatable({
    i18n = opts.i18n,
    eventBus = opts.eventBus, -- instancia opcional de TriggerZone para emitir eventos
    graph = nil,
    currentId = nil,
    context = {},
  }, Dialogue)
end

function Dialogue:start(graph, startNodeId, context)
  assert(type(graph) == "table", "Dialogue:start requiere una tabla graph")
  self.graph = graph
  self.currentId = startNodeId or "start"
  self.context = context or {}
  local node = self.graph[self.currentId]
  if node and node.onEnter then node.onEnter(self.context) end
  if node and node.emit and self.eventBus then
    self.eventBus:emit(node.emit, node.payload or self.context)
  end
  return self:getCurrent()
end

function Dialogue:isActive()
  return self.graph ~= nil and self.currentId ~= nil and self.graph[self.currentId] ~= nil
end

function Dialogue:close()
  self.graph = nil
  self.currentId = nil
end

function Dialogue:_resolveText(raw)
  if type(raw) ~= "string" then return "" end
  if self.i18n then
    return self.i18n:t(raw, self.context)
  end
  return raw
end

function Dialogue:getCurrent()
  if not self:isActive() then return nil end
  local node = self.graph[self.currentId]
  local visibleChoices = {}
  if node.choices then
    for idx, ch in ipairs(node.choices) do
      if not ch.condition or ch.condition(self.context) then
        visibleChoices[#visibleChoices + 1] = {
          index = #visibleChoices + 1,
          _origIndex = idx,
          label = self:_resolveText(ch.label),
          next = ch.next,
          choice = ch,
        }
      end
    end
  end
  return {
    id = self.currentId,
    speaker = self:_resolveText(node.speaker or ""),
    text = self:_resolveText(node.text or ""),
    portrait = node.portrait,
    choices = visibleChoices,
    hasNext = node.next ~= nil,
  }
end

function Dialogue:_jumpTo(nextId)
  if not nextId or not self.graph or not self.graph[nextId] then
    self:close()
    return nil
  end
  self.currentId = nextId
  local node = self.graph[nextId]
  if node.onEnter then node.onEnter(self.context) end
  if node.emit and self.eventBus then
    self.eventBus:emit(node.emit, node.payload or self.context)
  end
  return self:getCurrent()
end

function Dialogue:advance()
  if not self:isActive() then return nil end
  local node = self.graph[self.currentId]
  if node.choices and #node.choices > 0 then
    return self:getCurrent() -- requiere choose(idx)
  end
  return self:_jumpTo(node.next)
end

function Dialogue:choose(visibleIndex)
  local cur = self:getCurrent()
  if not cur or not cur.choices[visibleIndex] then return nil end
  local picked = cur.choices[visibleIndex].choice
  if picked.onSelect then picked.onSelect(self.context) end
  if picked.emit and self.eventBus then
    self.eventBus:emit(picked.emit, picked.payload or self.context)
  end
  return self:_jumpTo(picked.next)
end

return Dialogue
