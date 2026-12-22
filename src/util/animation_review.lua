local Review = {}

-- Samples timed playback on a fixed anchor and compares the rendered pixels.
function Review.sample(animation, clipName, path, scale)
  local clip = assert(animation.definition.clips[clipName], "Unknown review clip")
  local preview = require("src.engine.animator").new({ initial = clipName, clips = { [clipName] = clip } })
  local g, size = love.graphics, 128
  local frame = g.newCanvas(size, size, { dpiscale = 1 })
  local sheet = g.newCanvas(size * #clip, size, { dpiscale = 1 })
  local previous, changed = nil, 0
  g.push("all")
  g.origin()
  g.setScissor()
  g.setShader()
  g.setCanvas(sheet)
  g.clear(0.10, 0.12, 0.17, 1)
  for index, item in ipairs(clip) do
    g.setCanvas(frame)
    g.clear(0, 0, 0, 0)
    g.setColor(1, 1, 1, 1)
    g.setBlendMode("alpha")
    preview:draw(64, 106, scale)
    g.setCanvas()
    local pixels = frame:newImageData():getString()
    if previous and pixels ~= previous then changed = changed + 1 end
    previous = pixels
    g.setCanvas(sheet)
    g.setBlendMode("alpha", "premultiplied")
    g.draw(frame, (index - 1) * size, 0)
    preview:update(item.duration)
  end
  g.setCanvas()
  g.pop()
  if path then
    local file = assert(io.open(path, "wb"))
    assert(file:write(sheet:newImageData():encode("png"):getString()))
    assert(file:close())
  end
  frame:release()
  sheet:release()
  return changed, #clip
end

return Review
