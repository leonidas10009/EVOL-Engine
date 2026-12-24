-- EVOL Studio — Pila unificada de Undo / Redo (Command Stack)
-- Soporta tanto comandos generales { label, undo, redo } como entradas heredadas { kind = "move", ox, oy, nx, ny, apply }.

local History = {}
History.__index = History

function History.new(opts)
  opts = opts or {}
  return setmetatable({
    undoStack = {},
    redoStack = {},
    maxSize = opts.maxSize or 100,
  }, History)
end

function History:push(entry)
  if not entry then return end
  self.undoStack[#self.undoStack + 1] = entry
  if #self.undoStack > self.maxSize then
    table.remove(self.undoStack, 1)
  end
  -- Cualquier nueva acción invalida la rama de rehacer
  self.redoStack = {}
end

function History:canUndo()
  return #self.undoStack > 0
end

function History:canRedo()
  return #self.redoStack > 0
end

function History:peekUndoLabel()
  local top = self.undoStack[#self.undoStack]
  if not top then return nil end
  return top.label or (top.kind == "move" and "Mover objeto") or "Acción"
end

function History:peekRedoLabel()
  local top = self.redoStack[#self.redoStack]
  if not top then return nil end
  return top.label or (top.kind == "move" and "Mover objeto") or "Acción"
end

function History:undo()
  local item = table.remove(self.undoStack)
  if not item then return false, nil end
  local ok = false
  if type(item.undo) == "function" then
    item.undo()
    ok = true
  elseif item.kind == "move" and type(item.apply) == "function" then
    item.apply(item.ox, item.oy)
    ok = true
  end
  if ok then
    self.redoStack[#self.redoStack + 1] = item
    return true, item.label or (item.kind == "move" and "Mover objeto") or "Acción"
  end
  return false, nil
end

function History:redo()
  local item = table.remove(self.redoStack)
  if not item then return false, nil end
  local ok = false
  if type(item.redo) == "function" then
    item.redo()
    ok = true
  elseif item.kind == "move" and type(item.apply) == "function" and item.nx ~= nil and item.ny ~= nil then
    item.apply(item.nx, item.ny)
    ok = true
  end
  if ok then
    self.undoStack[#self.undoStack + 1] = item
    return true, item.label or (item.kind == "move" and "Mover objeto") or "Acción"
  end
  return false, nil
end

function History:clear()
  self.undoStack = {}
  self.redoStack = {}
end

return History
