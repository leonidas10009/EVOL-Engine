-- Estadísticas y generación de informes del benchmark (Markdown y JSON).
local Report = {}

local COUNT_ORDER = {
  { "trees", "árboles" }, { "bushes", "arbustos" }, { "rocks", "rocas" },
  { "tufts", "matujos" }, { "crates", "cajas" }, { "pillars", "pilares" },
  { "runePillars", "pilares rúnicos" }, { "braziers", "braseros" },
  { "extraCrystals", "cristales sueltos" }, { "crystalClusters", "racimos de cristales" },
}
local CPU_ORDER = {
  { "update", "Actualización del mundo" }, { "prepare", "Preparación de efectos" },
  { "scene", "Visibilidad y agrupación" }, { "geometry", "Geometría" },
  { "lights", "Luces y sombras" }, { "radiance", "Luz indirecta" }, { "bloom", "Bloom" }, { "compose", "Composición" },
}

--- Estadística descriptiva de una lista de muestras (ms).
function Report.summarize(samples)
  local n = #samples
  if n == 0 then
    return { n = 0, mean = 0, p50 = 0, p95 = 0, p99 = 0, min = 0, max = 0, sum = 0 }
  end
  local sorted = {}
  local sum = 0
  for i = 1, n do
    sorted[i] = samples[i]
    sum = sum + samples[i]
  end
  table.sort(sorted)
  local function pct(p)
    local idx = math.max(1, math.min(n, math.ceil(p * n)))
    return sorted[idx]
  end
  return {
    n = n, sum = sum, mean = sum / n,
    p50 = pct(0.5), p95 = pct(0.95), p99 = pct(0.99),
    min = sorted[1], max = sorted[n],
  }
end

function Report.cpuSummary(frames)
  local cpu, pairsMax, omittedMax = {}, 0, 0
  for _, field in ipairs(CPU_ORDER) do
    local key, samples = field[1], {}
    for i, frame in ipairs(frames) do samples[i] = frame.cpu[key] or 0 end
    cpu[key] = Report.summarize(samples)
  end
  for _, frame in ipairs(frames) do
    pairsMax = math.max(pairsMax, frame.shadowPairs)
    omittedMax = math.max(omittedMax, frame.omittedShadowPairs)
  end
  return cpu, pairsMax, omittedMax
end

local function countsLine(counts)
  local parts = {}
  for i = 1, #COUNT_ORDER do
    local key, label = COUNT_ORDER[i][1], COUNT_ORDER[i][2]
    local v = counts and counts[key]
    if v and v > 0 then parts[#parts + 1] = v .. " " .. label end
  end
  return table.concat(parts, ", ")
end

--- Informe legible en Markdown.
function Report.markdown(r)
  local tmp = {}
  local function add(s) tmp[#tmp + 1] = s end
  add("# Benchmark — Lumen 2D")
  add("")
  add("- **Fecha:** " .. r.date)
  add(string.format("- **Resolución:** %d×%d", r.width, r.height))
  add("- **VSync:** " .. (r.vsync and "activado" or "desactivado"))
  add(string.format("- **Renderer:** %s | %s | %s | %s", tostring(r.gpuName), tostring(r.gpuVersion), tostring(r.gpuVendor), tostring(r.gpuDevice)))
  add("- **Buffer de luz:** " .. (r.hdr and "HDR rgba16f" or "LDR rgba8 (fallback)"))
  add(string.format("- **Duración medida:** %.2f s (%d fotogramas tras %d de calentamiento; %d en total)", r.seconds, r.frames, r.warmup, r.totalFrames))
  add("")
  add("| Métrica | Valor |")
  add("| --- | ---: |")
  add(string.format("| FPS medio | %.1f |", r.fpsMean))
  add(string.format("| ms/fotograma medio | %.3f |", r.msMean))
  add(string.format("| ms/fotograma p50 | %.3f |", r.msP50))
  add(string.format("| ms/fotograma p95 | %.3f |", r.msP95))
  add(string.format("| ms/fotograma p99 | %.3f |", r.msP99))
  add(string.format("| ms/fotograma mín / máx | %.3f / %.3f |", r.msMin, r.msMax))
  add(string.format("| Sprites en escena | %d |", r.spritesTotal))
  add(string.format("| Sprites visibles (medio / máx) | %.1f / %d |", r.spritesVisibleMean, r.spritesVisibleMax))
  add(string.format("| Luces en escena | %d |", r.lightsTotal))
  add(string.format("| Luces visibles (medio / máx) | %.1f / %d |", r.lightsVisibleMean, r.lightsVisibleMax))
  add(string.format("| Draw calls (medio / máx) | %.1f / %d |", r.drawCallsMean, r.drawCallsMax))
  add(string.format("| Lotes SpriteBatch (medio) | %.1f |", r.batchesMean))
  add(string.format("| Grupos capa+material (medio) | %.1f |", r.groupsMean))
  add("")
  if r.cpu then
    add("- **Escenario:** " .. r.scenario)
    if r.quality then add("- **Calidad:** " .. r.quality) end
    if r.radianceWidth then add(("- **Radiancia:** %d × %d"):format(r.radianceWidth, r.radianceHeight)) end
    add(string.format("- **Texturas y canvases:** %.2f MiB (estimación de LÖVE)", r.textureMiB))
    add(string.format("- **Pares luz/oclusor máximos:** %d (%d omitidos como máximo)", r.shadowPairsMax, r.omittedShadowPairsMax))
    add("")
    add("| Tiempo medido en CPU | Medio (ms) | p95 (ms) | p99 (ms) |")
    add("| --- | ---: | ---: | ---: |")
    for _, field in ipairs(CPU_ORDER) do
      local t = r.cpu[field[1]]
      add(string.format("| %s | %.3f | %.3f | %.3f |", field[2], t.mean, t.p95, t.p99))
    end
    add("")
  end
  local cl = countsLine(r.counts)
  if cl ~= "" then
    add("**Composición de la escena:** " .. cl .. ".")
    add("")
  end
  return table.concat(tmp, "\n")
end

local function jstr(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' end
    if c == "\\" then return "\\\\" end
    if c == "\n" then return "\\n" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end

--- Informe en JSON.
function Report.json(r)
  local p = {}
  local function add(k, v) p[#p + 1] = "  " .. jstr(k) .. ": " .. v end
  local function num(v) return string.format("%.4f", v) end
  add("date", jstr(r.date))
  add("width", tostring(r.width))
  add("height", tostring(r.height))
  add("vsync", r.vsync and "true" or "false")
  add("hdr", r.hdr and "true" or "false")
  add("gpu", jstr(string.format("%s | %s | %s | %s", tostring(r.gpuName), tostring(r.gpuVersion), tostring(r.gpuVendor), tostring(r.gpuDevice))))
  add("seconds", num(r.seconds))
  add("frames", tostring(r.frames))
  add("totalFrames", tostring(r.totalFrames))
  add("warmupFrames", tostring(r.warmup))
  add("fpsMean", num(r.fpsMean))
  add("msMean", num(r.msMean))
  add("msP50", num(r.msP50))
  add("msP95", num(r.msP95))
  add("msP99", num(r.msP99))
  add("msMin", num(r.msMin))
  add("msMax", num(r.msMax))
  add("spritesTotal", tostring(r.spritesTotal))
  add("spritesVisibleMean", num(r.spritesVisibleMean))
  add("spritesVisibleMax", tostring(r.spritesVisibleMax))
  add("lightsTotal", tostring(r.lightsTotal))
  add("lightsVisibleMean", num(r.lightsVisibleMean))
  add("lightsVisibleMax", tostring(r.lightsVisibleMax))
  add("drawCallsMean", num(r.drawCallsMean))
  add("drawCallsMax", tostring(r.drawCallsMax))
  add("batchesMean", num(r.batchesMean))
  add("groupsMean", num(r.groupsMean))
  if r.cpu then
    add("scenario", jstr(r.scenario))
    if r.quality then add("quality", jstr(r.quality)) end
    if r.radianceWidth then
      add("radianceWidth", tostring(r.radianceWidth))
      add("radianceHeight", tostring(r.radianceHeight))
    end
    add("textureMiB", num(r.textureMiB))
    add("shadowPairsMax", tostring(r.shadowPairsMax))
    add("omittedShadowPairsMax", tostring(r.omittedShadowPairsMax))
    local fields = {}
    for _, field in ipairs(CPU_ORDER) do
      local key = field[1]
      local s = r.cpu[key]
      fields[#fields + 1] = '    ' .. jstr(key) .. ': {"mean": ' .. num(s.mean)
        .. ', "p95": ' .. num(s.p95) .. ', "p99": ' .. num(s.p99) .. '}'
    end
    add("cpuMs", "{\n" .. table.concat(fields, ",\n") .. "\n  }")
  end
  local cp = {}
  for i = 1, #COUNT_ORDER do
    local key = COUNT_ORDER[i][1]
    if r.counts and r.counts[key] and r.counts[key] > 0 then
      cp[#cp + 1] = '    ' .. jstr(key) .. ": " .. tostring(r.counts[key])
    end
  end
  p[#p + 1] = '  "counts": {\n' .. table.concat(cp, ",\n") .. "\n  }"
  return "{\n" .. table.concat(p, ",\n") .. "\n}\n"
end

return Report
