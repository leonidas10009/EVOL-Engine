local evol = require("src.engine.evol")
local Layout = {}

local function reliableRange(first, last, crossFirst, crossLast, sample)
  local inset = math.floor((crossLast - crossFirst + 1) * 0.12)
  local start, finish
  for i = first, last do
    local solid = 0
    for j = crossFirst + inset, crossLast - inset do
      if sample(i, j) >= 0.85 then solid = solid + 1 end
    end
    if solid >= (crossLast - crossFirst + 1 - inset * 2) * 0.94 then
      start, finish = start or i, i
    end
  end
  if start and finish - start >= 1 then return start, finish end
  return first, last
end

local function region(texture, x, y, w, h)
  return { x = x, y = y, w = w, h = h, quad = evol.graphics.newQuad(x, y, w, h, texture:getDimensions()) }
end

function Layout.fromImageData(data, options)
  local w, h = data:getDimensions()
  local minX, minY, maxX, maxY = w, h, -1, -1
  local function opacity(x, y)
    local _, _, _, a = data:getPixel(x, y)
    return a
  end
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      if opacity(x, y) >= 0.08 then
        minX, minY = math.min(minX, x), math.min(minY, y)
        maxX, maxY = math.max(maxX, x), math.max(maxY, y)
      end
    end
  end
  assert(maxX >= minX, "Sprite has no visible pixels")
  local image = evol.graphics.newImage(data)
  image:setFilter("nearest", "nearest")
  local firstX, lastX = reliableRange(minX, maxX, minY, maxY, opacity)
  local firstY, lastY = reliableRange(minY, maxY, minX, maxX, function(y, x) return opacity(x, y) end)
  local r, g, b = data:getPixel(math.floor((firstX + lastX) / 2), math.floor((firstY + lastY) / 2))
  return {
    image = image,
    bounds = region(image, minX, minY, maxX - minX + 1, maxY - minY + 1),
    repeatX = region(image, firstX, minY, lastX - firstX + 1, maxY - minY + 1),
    repeatY = region(image, minX, firstY, maxX - minX + 1, lastY - firstY + 1),
    fill = { r, g, b, 1 },
    seamData = options and options.analyzeSeams and data or nil,
  }
end

function Layout.load(path, options)
  return Layout.fromImageData(evol.image.newImageData(path), options)
end

function Layout.fit(asset, w, h)
  local source = asset.bounds
  local scale = math.min(w / source.w, h / source.h)
  return source.w * scale, source.h * scale, scale
end

function Layout.drawFit(asset, x, y, w, h)
  local fittedW, fittedH, scale = Layout.fit(asset, w, h)
  evol.graphics.draw(asset.image, asset.bounds.quad, x + (w - fittedW) / 2, y + h - fittedH, 0, scale, scale)
end

function Layout.drawAtFeet(asset, x, y, scale, facing)
  local b = asset.bounds
  evol.graphics.draw(asset.image, b.quad, x, y, 0, scale * (facing or 1), scale, b.w / 2, b.h)
end

function Layout.cover(asset, w, h)
  local b = asset.bounds
  local scale = math.max(w / b.w, h / b.h)
  local sw, sh = w / scale, h / scale
  local source = region(asset.image, b.x + (b.w - sw) / 2, b.y + b.h - sh, sw, sh)
  return { image = asset.image, quad = source.quad, scale = scale }
end

local function slice(asset, source)
  return { asset = asset, source = source }
end

local function narrow(piece, horizontal, offset, length)
  if length == (horizontal and piece.source.w or piece.source.h) and offset == 0 then return piece end
  local r = piece.source
  local x, y = r.x + (horizontal and offset or 0), r.y + (horizontal and 0 or offset)
  local w, h = horizontal and length or r.w, horizontal and r.h or length
  return slice(piece.asset, region(piece.asset.image, x, y, w, h))
end

local function sourceLength(piece, horizontal)
  return horizontal and piece.source.w or piece.source.h
end

function Layout.stripStyle(asset, axis, options)
  assert(axis == "x" or axis == "y", "Invalid terrain strip axis")
  local o = options or {}
  local horizontal = axis == "x"
  local full = slice(asset, asset.bounds)
  local length = sourceLength(full, horizontal)
  local startPixels, endPixels = o.startPixels or 0, o.endPixels or 0
  assert(startPixels >= 0 and endPixels >= 0 and startPixels + endPixels < length,
    "Strip caps need to leave a repeating center")
  assert(not (o.startAsset and startPixels > 0) and not (o.endAsset and endPixels > 0),
    "Choose a cap asset or a cap cut from the sprite")

  local repeatSource = horizontal and asset.repeatX or asset.repeatY
  local repeatStart = (horizontal and repeatSource.x - asset.bounds.x or repeatSource.y - asset.bounds.y)
  local repeatEnd = repeatStart + (horizontal and repeatSource.w or repeatSource.h)
  local startCenter = math.max(startPixels, repeatStart)
  local endCenter = math.min(length - endPixels, repeatEnd)
  if o.centerRange then
    startCenter, endCenter = o.centerRange[1], o.centerRange[2]
    assert(startCenter >= 0 and endCenter <= length, "Center range is outside the visible sprite")
  end
  assert(endCenter > startCenter, "Strip caps overlap the usable repeating center")
  local start = o.startAsset and slice(o.startAsset, o.startAsset.bounds)
    or (startPixels > 0 and narrow(full, horizontal, 0, startPixels) or nil)
  local finish = o.endAsset and slice(o.endAsset, o.endAsset.bounds)
    or (endPixels > 0 and narrow(full, horizontal, length - endPixels, endPixels) or nil)
  return {
    axis = axis, center = narrow(full, horizontal, startCenter, endCenter - startCenter),
    start = start, finish = finish, fill = o.fill or asset.fill,
  }
end

local function edgePixel(piece, horizontal, far, cross)
  local r = piece.source
  local x = horizontal and (far and r.x + r.w - 0.001 or r.x) or (r.x + r.w * cross)
  local y = horizontal and (r.y + r.h * cross) or (far and r.y + r.h - 0.001 or r.y)
  return piece.asset.seamData:getPixel(math.floor(x), math.floor(y))
end

local function compareEdges(left, right, horizontal)
  if not (left.asset.seamData and right.asset.seamData) then return "unknown", 0, 0 end
  local transparent, mismatched = 0, 0
  local samples = 24
  for i = 0, samples - 1 do
    -- Ignore the decorative top and bottom silhouettes.
    local cross = 0.12 + 0.76 * (i + 0.5) / samples
    local ar, ag, ab, aa = edgePixel(left, horizontal, true, cross)
    local br, bg, bb, ba = edgePixel(right, horizontal, false, cross)
    if math.min(aa, ba) < 0.85 then
      transparent = transparent + 1
    elseif (math.abs(ar - br) + math.abs(ag - bg) + math.abs(ab - bb)) / 3 > 0.24 then
      mismatched = mismatched + 1
    end
  end
  local status = transparent > 0 and "alpha" or (mismatched >= 4 and "color" or "clean")
  return status, transparent, mismatched
end

function Layout.planStrip(style, w, h)
  assert(w > 0 and h > 0, "Terrain strip requires a positive size")
  local horizontal = style.axis == "x"
  local length = horizontal and w or h
  local thickness = horizontal and h or w
  local function scaleFor(piece)
    return thickness / (horizontal and piece.source.h or piece.source.w)
  end
  local function span(piece)
    return piece and sourceLength(piece, horizontal) * scaleFor(piece) or 0
  end
  local parts, seams, cursor = {}, {}, 0
  local function append(piece, want, fromEnd, role)
    if not piece or want <= 1e-6 then return end
    local scale = scaleFor(piece)
    local units = math.min(sourceLength(piece, horizontal), want / scale)
    local offset = fromEnd and sourceLength(piece, horizontal) - units or 0
    piece = narrow(piece, horizontal, offset, units)
    local previous = parts[#parts]
    if previous then
      local status, transparent, mismatched = compareEdges(previous.piece, piece, horizontal)
      seams[#seams + 1] = { offset = cursor, status = status, transparent = transparent, mismatched = mismatched }
    end
    parts[#parts + 1] = { offset = cursor, piece = piece, quad = piece.source.quad,
      length = want, scale = scale, role = role }
    cursor = cursor + want
  end
  local start, finish = span(style.start), span(style.finish)
  local capSum = start + finish
  if capSum > length then
    start, finish = length * start / capSum, length * finish / capSum
  end
  append(style.start, start, false, "start")
  local centerEnd = length - finish
  local period = span(style.center)
  while centerEnd - cursor > 1e-6 do
    local remaining = centerEnd - cursor
    append(style.center, math.min(remaining, period), remaining < period and finish > 0, "center")
  end
  append(style.finish, finish, true, "end")
  local fillFrom = start - math.min(2, start * 0.3)
  local fillTo = length - finish + math.min(2, finish * 0.3)
  return { fill = style.fill, w = w, h = h, axis = style.axis,
    fillFrom = fillFrom, fillLength = fillTo - fillFrom,
    scale = scaleFor(style.center), parts = parts, seams = seams }
end

function Layout.strip(asset, w, h, axis)
  return Layout.planStrip(Layout.stripStyle(asset, axis), w, h)
end

function Layout.drawStrip(strip, x, y)
  local g = evol.graphics
  local horizontal = strip.axis == "x"
  g.setColor(unpack(strip.fill))
  if horizontal then
    g.rectangle("fill", x + strip.fillFrom, y, strip.fillLength, strip.h)
  else
    g.rectangle("fill", x, y + strip.fillFrom, strip.w, strip.fillLength)
  end
  g.setColor(1, 1, 1, 1)
  for _, part in ipairs(strip.parts) do
    g.draw(part.piece.asset.image, part.quad, x + (horizontal and part.offset or 0),
      y + (horizontal and 0 or part.offset), 0, part.scale, part.scale)
  end
end

function Layout.drawSeams(strip, x, y)
  local colors = { clean = { 0.32, 1, 0.72 }, alpha = { 1, 0.37, 0.37 },
    color = { 1, 0.78, 0.28 }, unknown = { 0.68, 0.72, 0.8 } }
  local g, horizontal = evol.graphics, strip.axis == "x"
  g.push("all")
  g.setLineWidth(1)
  for _, seam in ipairs(strip.seams) do
    g.setColor(unpack(colors[seam.status]))
    if horizontal then
      g.line(x + seam.offset, y - 3, x + seam.offset, y + strip.h + 3)
    else
      g.line(x - 3, y + seam.offset, x + strip.w + 3, y + seam.offset)
    end
  end
  g.pop()
end

-- Only coalesce touching strips with the same cross section and material.
function Layout.mergeHorizontal(rectangles)
  local ordered, result = {}, {}
  for _, rect in ipairs(rectangles) do
    ordered[#ordered + 1] = { x = rect.x, y = rect.y, w = rect.w, h = rect.h, style = rect.style }
  end
  table.sort(ordered, function(a, b)
    if a.y ~= b.y then return a.y < b.y end
    if a.h ~= b.h then return a.h < b.h end
    if a.style ~= b.style then return a.style < b.style end
    return a.x < b.x
  end)
  for _, rect in ipairs(ordered) do
    local previous = result[#result]
    if previous and previous.y == rect.y and previous.h == rect.h and previous.style == rect.style
      and math.abs(previous.x + previous.w - rect.x) < 1e-6 then
      previous.w = previous.w + rect.w
    else
      result[#result + 1] = rect
    end
  end
  return result
end

return Layout
