local ShaderGraph = require("src.engine.shader_graph")

return {
  flame_graph = {
    layer = "emission", rate = 58,
    particles = { life = { 0.4, 0.85 }, vx = { -18, 18 }, vy = { -55, -22 },
      spread = 8, size = { 25, 48 }, endScale = 0.35, gravity = -35,
      graph = ShaderGraph.ejemplo() },
  },
  smoke_drift = {
    rate = 19,
    particles = { life = { 1.5, 2.4 }, vx = { -14, 14 }, vy = { -42, -24 },
      gravity = -5, drag = 0.55, spread = 7, size = { 18, 34 }, endScale = 2.9,
      color = { 0.36, 0.39, 0.45, 0.72 }, endColor = { 0.62, 0.64, 0.68, 0.4 } },
  },
  sparks_trail = {
    layer = "emission", rate = 37,
    particles = { life = { 0.28, 0.8 }, vx = { -92, 92 }, vy = { -165, -64 },
      gravity = 300, drag = 0.7, stretch = 0.015, spread = 5, size = { 4, 9 }, endScale = 0.3,
      color = { 1, 0.87, 0.44, 1 }, endColor = { 0.95, 0.22, 0.07, 0.75 } },
  },
  magic_motes = {
    layer = "emission", rate = 34,
    particles = { life = { 0.8, 1.3 }, vx = { -26, 26 }, vy = { -52, -18 },
      gravity = -14, drag = 1.2, spread = 24, size = { 6, 15 }, endScale = 0.15,
      color = { 0.49, 0.8, 1, 1 }, endColor = { 0.73, 0.22, 1, 1 } },
  },
  shock_burst = {
    layer = "emission",
    light = { life = 0.43, radius = 145, intensity = 1.65, color = { 1, 0.55, 0.22 } },
    particles = { count = 72, life = { 0.4, 0.94 }, vx = { -250, 250 }, vy = { -210, 135 },
      gravity = 95, drag = 2.8, stretch = 0.008, size = { 11, 27 }, endScale = 0.08,
      color = { 1, 0.86, 0.54, 1 }, endColor = { 0.85, 0.16, 0.06, 0.75 } },
    wave = { life = 0.55, from = 18, to = 200, color = { 1, 0.62, 0.24, 0.8 } },
  },
}
