-- EVOL Engine — Codec JSON ligero en Lua puro (sin dependencias externas).
-- Soporta objetos, arrays, cadenas con escapes, números, booleanos y null.

local JSON = {}

local ESCAPE_MAP = {
  ["\\"] = "\\\\",
  ['"']  = '\\"',
  ["\b"] = "\\b",
  ["\f"] = "\\f",
  ["\n"] = "\\n",
  ["\r"] = "\\r",
  ["\t"] = "\\t",
}

local function escapeString(s)
  return '"' .. s:gsub('[\\"\b\f\n\r\t]', ESCAPE_MAP) .. '"'
end

local function isArray(tbl)
  local maxIdx = 0
  local count = 0
  for k, _ in pairs(tbl) do
    if type(k) ~= "number" or k <= 0 or math.floor(k) ~= k then
      return false
    end
    if k > maxIdx then maxIdx = k end
    count = count + 1
  end
  return count > 0 and maxIdx == count
end

local function encodeValue(val, visited)
  local t = type(val)
  if val == nil then
    return "null"
  elseif t == "boolean" then
    return val and "true" or "false"
  elseif t == "number" then
    if val ~= val or val == math.huge or val == -math.huge then
      return "null"
    end
    return string.format("%.14g", val)
  elseif t == "string" then
    return escapeString(val)
  elseif t == "table" then
    if visited[val] then
      error("JSON.encode: referencia circular detectada")
    end
    visited[val] = true
    local out
    if isArray(val) then
      local parts = {}
      for i = 1, #val do
        parts[i] = encodeValue(val[i], visited)
      end
      out = "[" .. table.concat(parts, ",") .. "]"
    else
      local keys = {}
      for k in pairs(val) do
        if type(k) == "string" or type(k) == "number" then
          keys[#keys + 1] = k
        end
      end
      table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
      local parts = {}
      for _, k in ipairs(keys) do
        parts[#parts + 1] = escapeString(tostring(k)) .. ":" .. encodeValue(val[k], visited)
      end
      out = "{" .. table.concat(parts, ",") .. "}"
    end
    visited[val] = nil
    return out
  end
  return "null"
end

function JSON.encode(val)
  return encodeValue(val, {})
end

-- === Decoder ===
function JSON.decode(str)
  assert(type(str) == "string", "JSON.decode requiere una cadena")
  local pos = 1
  local len = #str

  local function skipWs()
    while pos <= len do
      local b = str:byte(pos)
      if b == 32 or b == 9 or b == 10 or b == 13 then
        pos = pos + 1
      else
        break
      end
    end
  end

  local parseValue

  local function parseString()
    pos = pos + 1 -- saltar '"'
    local buf = {}
    while pos <= len do
      local ch = str:sub(pos, pos)
      if ch == '"' then
        pos = pos + 1
        return table.concat(buf)
      elseif ch == "\\" then
        pos = pos + 1
        local esc = str:sub(pos, pos)
        if esc == "n" then buf[#buf + 1] = "\n"
        elseif esc == "r" then buf[#buf + 1] = "\r"
        elseif esc == "t" then buf[#buf + 1] = "\t"
        elseif esc == "b" then buf[#buf + 1] = "\b"
        elseif esc == "f" then buf[#buf + 1] = "\f"
        elseif esc == '"' or esc == "\\" or esc == "/" then buf[#buf + 1] = esc
        elseif esc == "u" then
          local hex = str:sub(pos + 1, pos + 4)
          local code = tonumber(hex, 16) or 32
          buf[#buf + 1] = (code < 128) and string.char(code) or "?"
          pos = pos + 4
        else
          buf[#buf + 1] = esc
        end
        pos = pos + 1
      else
        buf[#buf + 1] = ch
        pos = pos + 1
      end
    end
    error("JSON.decode: cadena sin cerrar")
  end

  local function parseNumber()
    local start = pos
    local s, e = str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    if not s then error("JSON.decode: número inválido en posición " .. start) end
    pos = e + 1
    return tonumber(str:sub(s, e))
  end

  local function parseArray()
    pos = pos + 1 -- '['
    local arr = {}
    skipWs()
    if str:sub(pos, pos) == "]" then
      pos = pos + 1
      return arr
    end
    while pos <= len do
      skipWs()
      arr[#arr + 1] = parseValue()
      skipWs()
      local ch = str:sub(pos, pos)
      if ch == "]" then
        pos = pos + 1
        return arr
      elseif ch == "," then
        pos = pos + 1
      else
        error("JSON.decode: se esperaba ',' o ']' en posición " .. pos)
      end
    end
    error("JSON.decode: array sin cerrar")
  end

  local function parseObject()
    pos = pos + 1 -- '{'
    local obj = {}
    skipWs()
    if str:sub(pos, pos) == "}" then
      pos = pos + 1
      return obj
    end
    while pos <= len do
      skipWs()
      if str:sub(pos, pos) ~= '"' then
        error("JSON.decode: se esperaba clave string en posición " .. pos)
      end
      local key = parseString()
      skipWs()
      if str:sub(pos, pos) ~= ":" then
        error("JSON.decode: se esperaba ':' en posición " .. pos)
      end
      pos = pos + 1
      skipWs()
      obj[key] = parseValue()
      skipWs()
      local ch = str:sub(pos, pos)
      if ch == "}" then
        pos = pos + 1
        return obj
      elseif ch == "," then
        pos = pos + 1
      else
        error("JSON.decode: se esperaba ',' o '}' en posición " .. pos)
      end
    end
    error("JSON.decode: objeto sin cerrar")
  end

  parseValue = function()
    skipWs()
    local ch = str:sub(pos, pos)
    if ch == '"' then return parseString()
    elseif ch == "{" then return parseObject()
    elseif ch == "[" then return parseArray()
    elseif ch == "t" and str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif ch == "f" and str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif ch == "n" and str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else return parseNumber()
    end
  end

  return parseValue()
end

return JSON
