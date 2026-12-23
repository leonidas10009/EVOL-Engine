local evol = require("src.engine.evol")
local Atlas = {}

local function number(value, field, row)
  local result = tonumber(value)
  assert(result and math.abs(result) < math.huge, "Invalid " .. field .. " at atlas row " .. row)
  return result
end

-- Rectangles are in sheet pixels; pivots are in pixels relative to the rectangle.
function Atlas.parse(image, manifest)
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
      local duration = number(ms, "duration", row) / 1000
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
        pivotX = px ~= "" and x + number(px, "pivot X", row) or nil,
        pivotY = py ~= "" and y + number(py, "pivot Y", row) or nil,
        duration = duration,
        event = event ~= "" and event or nil,
      }
    end
  end
  assert(next(clips), "Atlas manifest needs at least one frame")
  return clips
end

function Atlas.load(imagePath, manifestPath)
  local manifest = assert(evol.filesystem.read(manifestPath))
  return Atlas.parse(evol.graphics.newImage(imagePath), manifest)
end

return Atlas
