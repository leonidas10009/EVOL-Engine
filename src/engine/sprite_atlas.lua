-- EVOL Engine — SpriteAtlas & Slicer (compatible con Sprites Estudio v1)
-- Algoritmos portados de `Sprites Estudio` (`slicing/boxes.ts`, `slicing/grid.ts`, `atlas/index.ts`):
--   - Corte automático por silueta (componentes conexos por canal alfa + fusión transitiva Union-Find `mergeGap`)
--   - Corte por cuadrícula (`cols`/`rows` o `cellW`/`cellH`) con descarte de celdas vacías y `fitRectToContent`
--   - Soporte nativo para el manifiesto `format: "sprites-estudio-atlas"` (versión 1)
--   - Pivotes (`pivot` / `sourcePivot`) y Cajas de Colisión 2D (`collider`) por sprite

local evol = require("src.engine.evol")
local JSON = require("src.util.json")

local SpriteAtlas = {}
SpriteAtlas.__index = SpriteAtlas

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- === 1. Algoritmos de Cajas (portados de Sprites Estudio: slicing/boxes.ts) ===

--- true si dos rectángulos están separados por como mucho `gap` píxeles (o se solapan).
function SpriteAtlas.rectsWithinGap(a, b, gap)
  local g = math.max(0, math.floor(tonumber(gap) or 0))
  return a.x <= b.x + b.w + g and b.x <= a.x + a.w + g
     and a.y <= b.y + b.h + g and b.y <= a.y + a.h + g
end

--- Une de forma transitiva (Union-Find) todos los rectángulos separados <= `gap` píxeles.
function SpriteAtlas.mergeNearbyRects(rects, gap)
  local n = #rects
  if n == 0 then return {} end
  local g = math.max(0, math.floor(tonumber(gap) or 0))
  if g == 0 and n == 1 then
    local r = rects[1]
    return { { x = r.x, y = r.y, w = r.w, h = r.h } }
  end

  local parent = {}
  for i = 1, n do parent[i] = i end
  local function find(i)
    local root = i
    while parent[root] ~= root do root = parent[root] end
    local cur = i
    while parent[cur] ~= root do
      local nxt = parent[cur]
      parent[cur] = root
      cur = nxt
    end
    return root
  end
  local function unite(a, b)
    local ra, rb = find(a), find(b)
    if ra ~= rb then parent[rb] = ra end
  end

  for i = 1, n do
    for j = i + 1, n do
      if SpriteAtlas.rectsWithinGap(rects[i], rects[j], g) then
        unite(i, j)
      end
    end
  end

  local groups = {}
  local order = {}
  for i = 1, n do
    local root = find(i)
    local r = rects[i]
    local acc = groups[root]
    if not acc then
      acc = { x1 = r.x, y1 = r.y, x2 = r.x + r.w, y2 = r.y + r.h }
      groups[root] = acc
      order[#order + 1] = root
    else
      if r.x < acc.x1 then acc.x1 = r.x end
      if r.y < acc.y1 then acc.y1 = r.y end
      if r.x + r.w > acc.x2 then acc.x2 = r.x + r.w end
      if r.y + r.h > acc.y2 then acc.y2 = r.y + r.h end
    end
  end

  local out = {}
  for _, root in ipairs(order) do
    local acc = groups[root]
    out[#out + 1] = {
      x = acc.x1, y = acc.y1,
      w = acc.x2 - acc.x1, h = acc.y2 - acc.y1,
    }
  end
  table.sort(out, function(a, b)
    if math.abs(a.y - b.y) > 12 then return a.y < b.y end
    return a.x < b.x
  end)
  return out
end

--- Obtiene canal alfa (0..1) de un ImageData de LÖVE o de una tabla sintética `{ width, height, getAlpha }`.
local function sampleAlpha(imgData, x, y)
  if type(imgData) == "table" and imgData.getAlpha then
    return imgData.getAlpha(x, y)
  end
  local _, _, _, a = imgData:getPixel(x, y)
  return a or 0
end

local function imageDims(imgData)
  if type(imgData) == "table" then
    return imgData.width or 0, imgData.height or 0
  end
  return imgData:getDimensions()
end

--- Ajusta un rectángulo a la caja envolvente de sus píxeles visibles (alfa > threshold).
function SpriteAtlas.fitRectToContent(imgData, rect, alphaThreshold)
  local iw, ih = imageDims(imgData)
  local x0 = clamp(math.floor(rect.x), 0, iw)
  local y0 = clamp(math.floor(rect.y), 0, ih)
  local x1 = clamp(math.ceil(rect.x + rect.w), 0, iw)
  local y1 = clamp(math.ceil(rect.y + rect.h), 0, ih)
  if x1 <= x0 or y1 <= y0 then return nil end

  local thr = tonumber(alphaThreshold) or 0.05
  local minX, minY, maxX, maxY = x1, y1, -1, -1
  for y = y0, y1 - 1 do
    for x = x0, x1 - 1 do
      if sampleAlpha(imgData, x, y) > thr then
        if x < minX then minX = x end
        if x > maxX then maxX = x end
        if y < minY then minY = y end
        if y > maxY then maxY = y end
      end
    end
  end
  if maxX < 0 then return nil end
  return { x = minX, y = minY, w = maxX - minX + 1, h = maxY - minY + 1 }
end

local function makeDefaultSprite(name, x, y, w, h, order)
  -- Pivote por defecto en el centro inferior (ideal para top-down y plataformas)
  -- y caja de colisión centrada en la base/cuerpo del sprite.
  local cx = math.floor(w * 0.15)
  local cy = math.floor(h * 0.55)
  local cw = math.max(4, math.floor(w * 0.70))
  local ch = math.max(4, math.floor(h * 0.42))
  return {
    name = name,
    x = x, y = y, w = w, h = h,
    sourceX = x, sourceY = y,
    sourceWidth = w, sourceHeight = h,
    trimX = 0, trimY = 0,
    pivot = { x = math.floor(w * 0.5), y = math.floor(h * 0.90) },
    sourcePivot = { x = math.floor(w * 0.5), y = math.floor(h * 0.90) },
    collider = { kind = "box", x = cx, y = cy, w = cw, h = ch },
    order = order or 1,
  }
end

-- === 2. Auto-Slicer por Silueta (componentes conexos + mergeGap) ===

function SpriteAtlas.sliceBySilhouette(imgData, opts)
  opts = opts or {}
  local iw, ih = imageDims(imgData)
  if iw <= 0 or ih <= 0 then return {} end

  local thr = tonumber(opts.alphaThreshold) or 0.05
  local mergeGap = math.max(0, math.floor(tonumber(opts.mergeGap) or 4))
  local minSize = math.max(2, math.floor(tonumber(opts.minSize) or 6))
  local prefix = opts.prefix or "sprite"

  -- Paso adaptativo para hojas gigantes (> 512 px) manteniendo precisión luego con fitRectToContent
  local step = tonumber(opts.sampleStep)
  if not step then
    local maxDim = math.max(iw, ih)
    step = maxDim > 1600 and 4 or (maxDim > 768 and 2 or 1)
  end

  local gw = math.floor((iw + step - 1) / step)
  local gh = math.floor((ih + step - 1) / step)
  local mask = {}
  for gy = 0, gh - 1 do
    local py = math.min(ih - 1, gy * step)
    local rowOff = gy * gw
    for gx = 0, gw - 1 do
      local px = math.min(iw - 1, gx * step)
      mask[rowOff + gx + 1] = sampleAlpha(imgData, px, py) > thr
    end
  end

  local visited = {}
  local rawRects = {}
  local qx, qy = {}, {}

  for gy = 0, gh - 1 do
    local rowOff = gy * gw
    for gx = 0, gw - 1 do
      local idx = rowOff + gx + 1
      if mask[idx] and not visited[idx] then
        visited[idx] = true
        local head, tail = 1, 1
        qx[1], qy[1] = gx, gy
        local minX, maxX, minY, maxY = gx, gx, gy, gy

        while head <= tail do
          local cx, cy = qx[head], qy[head]
          head = head + 1
          if cx < minX then minX = cx end
          if cx > maxX then maxX = cx end
          if cy < minY then minY = cy end
          if cy > maxY then maxY = cy end

          -- 4-vecinos
          local nbs = {
            { cx - 1, cy }, { cx + 1, cy },
            { cx, cy - 1 }, { cx, cy + 1 },
          }
          for k = 1, 4 do
            local nx, ny = nbs[k][1], nbs[k][2]
            if nx >= 0 and nx < gw and ny >= 0 and ny < gh then
              local nidx = ny * gw + nx + 1
              if mask[nidx] and not visited[nidx] then
                visited[nidx] = true
                tail = tail + 1
                qx[tail], qy[tail] = nx, ny
              end
            end
          end
        end

        local rx = minX * step
        local ry = minY * step
        local rw = math.min(iw - rx, (maxX - minX + 1) * step)
        local rh = math.min(ih - ry, (maxY - minY + 1) * step)
        if rw >= minSize and rh >= minSize then
          rawRects[#rawRects + 1] = { x = rx, y = ry, w = rw, h = rh }
        end
      end
    end
  end

  local merged = SpriteAtlas.mergeNearbyRects(rawRects, mergeGap)
  local sprites = {}
  for i, r in ipairs(merged) do
    -- Refinar bordes exactos a nivel de píxel si se usó step > 1 o fitToContent
    local finalR = (step > 1 or opts.fitToContent ~= false)
      and (SpriteAtlas.fitRectToContent(imgData, {
        x = math.max(0, r.x - step),
        y = math.max(0, r.y - step),
        w = r.w + step * 2,
        h = r.h + step * 2,
      }, thr) or r) or r
    if finalR.w >= minSize and finalR.h >= minSize then
      local name = string.format("%s_%03d", prefix, #sprites + 1)
      sprites[#sprites + 1] = makeDefaultSprite(name, finalR.x, finalR.y, finalR.w, finalR.h, #sprites + 1)
    end
  end
  return sprites
end

-- === 3. Slicer por Cuadrícula (portado de Sprites Estudio: slicing/grid.ts) ===

function SpriteAtlas.sliceByGrid(imgData, opts)
  opts = opts or {}
  local iw, ih = imageDims(imgData)
  if iw <= 0 or ih <= 0 then return {} end

  local cols = tonumber(opts.cols)
  local rows = tonumber(opts.rows)
  local cellW = tonumber(opts.cellW) or (cols and math.floor(iw / math.max(1, cols))) or 64
  local cellH = tonumber(opts.cellH) or (rows and math.floor(ih / math.max(1, rows))) or 64
  cols = cols or math.max(1, math.floor(iw / math.max(1, cellW)))
  rows = rows or math.max(1, math.floor(ih / math.max(1, cellH)))

  local prefix = opts.prefix or "cell"
  local skipEmpty = opts.skipEmpty ~= false
  local trim = opts.trimToContent == true
  local thr = tonumber(opts.alphaThreshold) or 0.05

  local sprites = {}
  for r = 0, rows - 1 do
    for c = 0, cols - 1 do
      local rx = c * cellW
      local ry = r * cellH
      local rw = math.min(cellW, iw - rx)
      local rh = math.min(cellH, ih - ry)
      if rw > 0 and rh > 0 then
        local rect = { x = rx, y = ry, w = rw, h = rh }
        local content = (skipEmpty or trim) and SpriteAtlas.fitRectToContent(imgData, rect, thr) or rect
        if content or not skipEmpty then
          local useR = (trim and content) and content or rect
          local name = string.format("%s_f%d_c%d", prefix, r + 1, c + 1)
          sprites[#sprites + 1] = makeDefaultSprite(name, useR.x, useR.y, useR.w, useR.h, #sprites + 1)
        end
      end
    end
  end
  return sprites
end

-- === 4. Objeto SpriteAtlas (Carga, Quads, Pivotes, Colliders y Exportación v1) ===

function SpriteAtlas.fromManifest(manifest, image, opts)
  opts = opts or {}
  local self = setmetatable({
    format = manifest.format or "sprites-estudio-atlas",
    version = manifest.version or 1,
    imagePath = manifest.image or opts.imagePath or "atlas.png",
    sheet = manifest.sheet or opts.sheet or "hoja",
    mode = manifest.mode or "components",
    padding = manifest.padding or 0,
    image = image,
    width = manifest.width or (image and image:getWidth()) or 0,
    height = manifest.height or (image and image:getHeight()) or 0,
    sprites = {},
    byName = {},
    quads = {},
  }, SpriteAtlas)

  local rawList = manifest.sprites or manifest.frames or {}
  for i, s in ipairs(rawList) do
    local name = s.name or s.id or ("sprite_" .. i)
    local pivot = s.pivot or s.sourcePivot or { x = math.floor((s.w or 0) * 0.5), y = math.floor((s.h or 0) * 0.9) }
    local col = s.collider or {
      kind = "box",
      x = math.floor((s.w or 0) * 0.15),
      y = math.floor((s.h or 0) * 0.55),
      w = math.max(4, math.floor((s.w or 0) * 0.70)),
      h = math.max(4, math.floor((s.h or 0) * 0.42)),
    }
    local entry = {
      name = name,
      x = s.x or 0, y = s.y or 0, w = s.w or 0, h = s.h or 0,
      sourceX = s.sourceX or s.x or 0, sourceY = s.sourceY or s.y or 0,
      sourceWidth = s.sourceWidth or s.w or 0, sourceHeight = s.sourceHeight or s.h or 0,
      trimX = s.trimX or 0, trimY = s.trimY or 0,
      pivot = { x = pivot.x or 0, y = pivot.y or 0 },
      sourcePivot = s.sourcePivot and { x = s.sourcePivot.x or 0, y = s.sourcePivot.y or 0 }
        or { x = pivot.x or 0, y = pivot.y or 0 },
      collider = { kind = col.kind or "box", x = col.x or 0, y = col.y or 0, w = col.w or 0, h = col.h or 0 },
      order = s.order or i,
    }
    self.sprites[#self.sprites + 1] = entry
    self.byName[name] = entry
    if image and evol and evol.graphics and evol.graphics.newQuad and self.width > 0 and self.height > 0 then
      self.quads[name] = evol.graphics.newQuad(entry.x, entry.y, entry.w, entry.h, self.width, self.height)
    end
  end
  return self
end

function SpriteAtlas.load(manifestPath, imagePathOverride)
  if not (evol and evol.filesystem and evol.filesystem.read) then
    return nil, "evol.filesystem no disponible"
  end
  local raw, err = evol.filesystem.read(manifestPath)
  if not raw then return nil, err or "No se pudo leer el manifiesto" end
  local ok, manifest = pcall(JSON.decode, raw)
  if not ok or type(manifest) ~= "table" then
    return nil, "JSON de atlas inválido: " .. tostring(manifest)
  end

  local dir = manifestPath:match("^(.*[/\\])[^/\\]+$") or ""
  local imgPath = imagePathOverride or (manifest.image and (dir .. manifest.image)) or nil
  local image = nil
  if imgPath and evol.graphics and evol.filesystem.getInfo(imgPath) then
    local okImg, im = pcall(evol.graphics.newImage, imgPath)
    if okImg then image = im end
  end
  return SpriteAtlas.fromManifest(manifest, image, { imagePath = imgPath })
end

function SpriteAtlas:get(name)
  return self.byName[name]
end

function SpriteAtlas:list()
  return self.sprites
end

--- Dibuja un sprite del atlas alineado exactamente a su punto de pivote.
function SpriteAtlas:draw(name, x, y, rot, sx, sy)
  local s = self.byName[name]
  local q = self.quads[name]
  if not (s and q and self.image and evol and evol.graphics) then return false end
  evol.graphics.draw(self.image, q, x, y, rot or 0, sx or 1, sy or (sx or 1), s.pivot.x, s.pivot.y)
  return true
end

--- Devuelve la caja de colisión 2D del sprite en coordenadas de mundo (respetando pivote y escala).
function SpriteAtlas:getColliderWorld(name, x, y, sx, sy)
  local s = self.byName[name]
  if not s then return nil end
  sx = sx or 1
  sy = sy or sx
  local c = s.collider
  local wx = (x or 0) + (c.x - s.pivot.x) * sx
  local wy = (y or 0) + (c.y - s.pivot.y) * sy
  return {
    kind = c.kind or "box",
    x = wx, y = wy,
    w = c.w * math.abs(sx),
    h = c.h * math.abs(sy),
  }
end

--- Exporta a formato 100 % compatible con `sprites-estudio-atlas` v1 (+ campo `collider` EVOL).
function SpriteAtlas:toManifest(opts)
  opts = opts or {}
  local outSprites = {}
  for i, s in ipairs(self.sprites) do
    outSprites[#outSprites + 1] = {
      name = s.name,
      x = s.x, y = s.y, w = s.w, h = s.h,
      sourceX = s.sourceX or s.x, sourceY = s.sourceY or s.y,
      sourceWidth = s.sourceWidth or s.w, sourceHeight = s.sourceHeight or s.h,
      trimX = s.trimX or 0, trimY = s.trimY or 0,
      pivot = { x = s.pivot.x, y = s.pivot.y },
      sourcePivot = { x = (s.sourcePivot and s.sourcePivot.x) or s.pivot.x, y = (s.sourcePivot and s.sourcePivot.y) or s.pivot.y },
      collider = { kind = s.collider.kind or "box", x = s.collider.x, y = s.collider.y, w = s.collider.w, h = s.collider.h },
      order = i,
    }
  end
  return {
    format = "sprites-estudio-atlas",
    version = 1,
    image = opts.image or self.imagePath or "atlas.png",
    width = self.width,
    height = self.height,
    sheet = opts.sheet or self.sheet or "hoja",
    mode = opts.mode or self.mode or "components",
    batch = opts.batch or os.date("%Y-%m-%d_%H-%M-%S"),
    padding = self.padding or 0,
    sprites = outSprites,
  }
end

function SpriteAtlas:save(path, opts)
  local encoded = JSON.encode(self:toManifest(opts))
  if evol and evol.filesystem and evol.filesystem.write then
    local ok, err = evol.filesystem.write(path, encoded)
    if ok then return true, path, encoded end
    -- Fallback a escritura directa en el workspace si AppData de LÖVE no es escribible
    local f = io.open(path, "wb")
    if f then
      f:write(encoded)
      f:close()
      return true, path, encoded
    end
    local flatPath = "assets/" .. (path:match("([^/\\]+)$") or "atlas.json")
    local f2 = io.open(flatPath, "wb")
    if f2 then
      f2:write(encoded)
      f2:close()
      return true, flatPath, encoded
    end
    return false, err
  end
  local f, err = io.open(path, "wb")
  if not f then return false, err end
  f:write(encoded)
  f:close()
  return true, path, encoded
end

-- === Compatibilidad con manifiestos CSV `atlas,1` para Animator ===

local function parseAtlasNumber(value, field, row)
  local result = tonumber(value)
  assert(result and math.abs(result) < math.huge, "Invalid " .. field .. " at atlas row " .. row)
  return result
end

--- Parsea un manifiesto CSV `atlas,1` en clips compatibles con `Animator`.
--- Los rectángulos están en píxeles de hoja y los pivotes son relativos al rectángulo.
function SpriteAtlas.parse(image, manifest)
  local width, height = image:getDimensions()
  local clips, row = {}, 0
  for line in manifest:gmatch("[^\r\n]+") do
    row = row + 1
    if row == 1 then
      assert(line == "atlas,1", "Unsupported atlas manifest version")
    else
      local name, loop, x, y, w, h, px, py, ms, event = line:match(
        "^([%w_]+),([01]),(%d+),(%d+),(%d+),(%d+),([^,]*),([^,]*),([^,]+),([%w_-]*)$")
      assert(name, "Invalid atlas row " .. row)
      x, y, w, h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
      assert(w > 0 and h > 0 and x + w <= width and y + h <= height,
        "Frame outside the atlas at row " .. row)
      assert((px == "") == (py == ""), "Provide both pivot coordinates at atlas row " .. row)
      local duration = parseAtlasNumber(ms, "duration", row) / 1000
      assert(duration > 0, "Frame duration must be positive at atlas row " .. row)
      local clip = clips[name]
      local loops = loop == "1"
      if not clip then
        clip = { loop = loops }
        clips[name] = clip
      end
      assert(clip.loop == loops, "Conflicting loop settings for clip " .. name)
      clip[#clip + 1] = {
        asset = { image = image, bounds = {
          x = x, y = y, w = w, h = h,
          quad = evol.graphics.newQuad(x, y, w, h, width, height),
        } },
        pivotX = px ~= "" and x + parseAtlasNumber(px, "pivot X", row) or nil,
        pivotY = py ~= "" and y + parseAtlasNumber(py, "pivot Y", row) or nil,
        duration = duration,
        event = event ~= "" and event or nil,
      }
    end
  end
  assert(next(clips), "Atlas manifest needs at least one frame")
  return clips
end

return SpriteAtlas
