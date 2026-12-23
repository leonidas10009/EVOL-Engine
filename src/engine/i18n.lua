-- EVOL Engine — Sistema de Localización Multi-Idioma (I18n) [P1.2]
-- Soporta tablas por idioma ("es", "en", ...), interpolación de variables `{nombre}`
-- y respaldo automático (fallback) al idioma base si falta una traducción.

local I18n = {}
I18n.__index = I18n

function I18n.new(opts)
  opts = opts or {}
  return setmetatable({
    locale = opts.locale or "es",
    fallbackLocale = opts.fallbackLocale or "es",
    tables = {}, -- locale -> { key = text }
  }, I18n)
end

function I18n:loadLocale(locale, entries)
  assert(type(locale) == "string" and type(entries) == "table", "loadLocale requiere (locale, tabla)")
  local dst = self.tables[locale]
  if not dst then
    dst = {}
    self.tables[locale] = dst
  end
  for k, v in pairs(entries) do
    dst[k] = v
  end
end

function I18n:setLocale(locale)
  self.locale = locale
end

function I18n:getLocale()
  return self.locale
end

function I18n:t(key, vars)
  local tbl = self.tables[self.locale]
  local text = (tbl and tbl[key])
    or (self.tables[self.fallbackLocale] and self.tables[self.fallbackLocale][key])
    or key
  if type(vars) == "table" then
    text = text:gsub("{(%w+)}", function(name)
      local v = vars[name]
      return (v ~= nil) and tostring(v) or ("{" .. name .. "}")
    end)
  end
  return text
end

return I18n
