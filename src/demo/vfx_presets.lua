local art = "assets/examples/sprites/animated-objects/"
local library = require("src.engine.vfx_library")

local presets = {
  platformer = {
    landing_dust = {
      layer = "ground",
      particles = { count = 10, life = { 0.22, 0.39 }, vx = { -95, 95 }, vy = { -53, -17 },
        gravity = -12, spread = 8, size = { 10, 23 }, endScale = 1.65, color = { 0.86, 0.76, 0.63, 0.85 } },
      flipbook = { frames = { art .. "sprite_056.png", art .. "sprite_058.png", art .. "sprite_062.png" },
        fps = 16, width = 32, color = { 0.88, 0.81, 0.72, 0.52 } },
    },
    crate_dust = {
      layer = "ground",
      particles = { count = 4, life = { 0.23, 0.36 }, vx = { -47, -20 }, vy = { -35, -11 },
        spread = 4, size = { 9, 17 }, endScale = 1.5, color = { 0.78, 0.63, 0.49, 0.8 } },
    },
    trampoline = {
      particles = { count = 19, life = { 0.2, 0.58 }, vx = { -85, 85 }, vy = { -190, -65 },
        gravity = 220, spread = 6, size = { 7, 18 }, endScale = 0.4, color = { 0.47, 0.85, 1, 0.95 } },
      flipbook = { frames = { art .. "sprite_075.png", art .. "sprite_077.png", art .. "sprite_080.png" },
        fps = 14, width = 54, color = { 0.8, 0.96, 1, 0.9 } },
      wave = { life = 0.35, from = 31, to = 112, color = { 0.4, 0.92, 1, 0.95 } },
    },
    gate_sparks = {
      particles = { count = 23, life = { 0.22, 0.61 }, vx = { -125, 125 }, vy = { -145, -25 },
        gravity = 410, spread = 9, size = { 8, 16 }, endScale = 0.3, color = { 1, 0.71, 0.27, 0.95 } },
      wave = { life = 0.5, from = 24, to = 90, color = { 1, 0.77, 0.32, 0.9 } },
    },
  },
  lighting = {
    brazier_embers = {
      layer = "emission", rate = 17,
      particles = { life = { 0.65, 1.12 }, vx = { -32, 32 }, vy = { -75, -28 },
        gravity = -21, spread = 9, size = { 5, 13 }, endScale = 0.3, color = { 1, 0.65, 0.24, 0.94 } },
    },
    brazier_flare = {
      layer = "emission",
      light = { life = 0.6, radius = 420, intensity = 1.35, color = { 1, 0.68, 0.34 } },
      particles = { count = 56, life = { 0.45, 1.05 }, vx = { -130, 130 }, vy = { -185, -55 },
        gravity = 120, drag = 0.8, spread = 16, size = { 7, 17 }, endScale = 0.25,
        color = { 1, 0.78, 0.36, 1 }, endColor = { 1, 0.32, 0.1, 0.7 } },
      wave = { life = 0.45, from = 26, to = 210, color = { 1, 0.72, 0.32, 0.85 } },
    },
  },
}
for name, effect in pairs(library) do presets.platformer[name] = effect end
return presets
