local Animator = require("src.engine.animator")
local Layout = require("src.engine.sprite_layout")

local Animations = {}

local function playerClip(name, duration, anchors, loop)
  local clip = { loop = loop }
  for i, anchor in ipairs(anchors) do
    local path = ("assets/platformer/player_%s_%d.png"):format(name, i - 1)
    if name == "land" then path = "assets/examples/sprites/characters/sprite_024.png" end
    clip[i] = { asset = Layout.load(path), duration = duration, pivotX = anchor[1], pivotY = anchor[2] }
  end
  return clip
end

local function locomotion(p, a, running)
  return p.grounded and p.running == running and (a.state ~= "land" or a.finished)
end

local function player()
  local air = playerClip("air", 0.1, { { 60, 154 }, { 64, 155 } })
  local run = playerClip("run", 1 / 12,
    { { 66, 149 }, { 73, 148 }, { 66, 151 }, { 67, 151 }, { 66, 150 }, { 73, 149 } }, true)
  run[1].event, run[4].event = "footstep", "footstep"
  return Animator.new({
    initial = "idle",
    clips = {
      idle = playerClip("idle", 0.25, { { 77, 158 }, { 74, 160 }, { 76, 162 }, { 78, 159 } }, true),
      run = run,
      jump = { air[1] },
      fall = { air[2] },
      land = playerClip("land", 0.12, { { 67, 132 } }),
    },
    transitions = {
      { from = "*", to = "jump", when = function(p) return not p.grounded and p.rising end },
      { from = "*", to = "fall", when = function(p) return not p.grounded and not p.rising end },
      { from = "*", to = "land", when = function(p) return p.grounded and p.landed end },
      { from = "*", to = "run", onFinish = true, when = function(p, a) return locomotion(p, a, true) end },
      { from = "*", to = "idle", onFinish = true, when = function(p, a) return locomotion(p, a, false) end },
    },
  })
end

local function catalogClip(group, indices, duration, loop, width, height)
  local clip, maxWidth, maxHeight = { loop = loop }, 0, 0
  local loaded = {}
  for i, index in ipairs(indices) do
    local asset = loaded[index]
    if not asset then
      asset = Layout.load(("assets/examples/sprites/%s/sprite_%03d.png"):format(group, index))
      loaded[index] = asset
    end
    maxWidth, maxHeight = math.max(maxWidth, asset.bounds.w), math.max(maxHeight, asset.bounds.h)
    clip[i] = { asset = asset, duration = duration }
  end
  local scale = math.min(width / maxWidth, height / maxHeight)
  for _, frame in ipairs(clip) do frame.scale = scale end
  return clip
end

function Animations.new()
  local group = "animated-objects"
  local spring = catalogClip(group, { 22, 24, 26, 25, 22 }, 0.035, false, 29, 22)
  local portal = catalogClip(group, { 34, 35, 36, 37, 38, 39 }, 0.085, false, 46, 50)
  return {
    player = player(),
    torch = Animator.new({ initial = "burn",
      clips = { burn = catalogClip(group, { 41, 43, 44, 43 }, 0.095, true, 26, 25) } }),
    beetle = Animator.new({ initial = "walk",
      clips = { walk = catalogClip("enemies", { 9, 10, 11, 12 }, 0.125, true, 30, 21) } }),
    spring = Animator.new({ initial = "idle",
      clips = { idle = { spring[1] }, recoil = spring },
      transitions = {
        { from = "recoil", to = "idle", onFinish = true, when = function(_, a) return a.finished end },
      } }),
    portal = Animator.new({ initial = "closed",
      clips = { closed = { portal[1] }, opening = portal, closing = {
        portal[6], portal[5], portal[4], portal[3], portal[2], portal[1],
      } } }),
    goal = Animator.new({ initial = "closed",
      clips = { closed = { portal[1] }, opening = portal } }),
  }
end

function Animations.reversePortal(portal, state)
  local firstFrame = 1
  if portal.state ~= "closed" then
    firstFrame = #portal.definition.clips[state] + 1 - portal.frameIndex
  end
  portal:setState(state, false, firstFrame)
end

return Animations
