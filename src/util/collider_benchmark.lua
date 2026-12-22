local Collider = require("src.engine.sprite_collider")
local Benchmark = {}

local ASSETS = {
  { 79, "Pinchos" }, { 83, "Zarza espinosa" },
  { 91, "Enemigo espinoso" }, { 34, "Pendiente" },
}
local DT, WARMUP, STEPS, RUNS = 1 / 120, 45, 180, 5

local function percentile(values, proportion)
  table.sort(values)
  return values[math.ceil(#values * proportion)]
end

local function area(points)
  local sum = 0
  for i = 1, #points, 2 do
    local nextIndex = (i + 1) % #points + 1
    sum = sum + points[i] * points[nextIndex + 1] - points[nextIndex] * points[i + 1]
  end
  return math.abs(sum) / 2
end

local function measureWorld(image, options, count)
  local world = love.physics.newWorld(0, 900, true)
  local floor = love.physics.newBody(world, 0, 256)
  love.physics.newFixture(floor, love.physics.newRectangleShape(4000, 24))
  local bodies, fixtures = {}, 0
  for i = 1, count do
    local x = ((i - 1) % 24) * 32
    local y = 200 - math.floor((i - 1) / 24) * 32
    local body = love.physics.newBody(world, x, y, "dynamic")
    local _, parts = Collider.attachConvexMesh(body, image, options)
    bodies[i], fixtures = body, fixtures + #parts
  end
  local function step(number)
    -- Alternate the side impulse to keep the workload active after settling.
    if number % 12 == 0 then
      local direction = number % 24 == 0 and -1 or 1
      for i = 1, #bodies, 3 do
        local body = bodies[i]
        body:applyLinearImpulse(direction * body:getMass() * 18, -body:getMass() * 12)
      end
    end
    local start = love.timer.getTime()
    world:update(DT)
    return (love.timer.getTime() - start) * 1000
  end
  for i = 1, WARMUP do step(i) end
  local samples, contacts = {}, 0
  for i = 1, STEPS do
    samples[i] = step(i + WARMUP)
    contacts = contacts + world:getContactCount()
  end
  world:destroy()
  return {
    p50 = percentile(samples, 0.5), p95 = percentile(samples, 0.95),
    fixtures = fixtures, contacts = contacts / STEPS,
  }
end

local function measureSprite(count, asset)
  local image = love.image.newImageData(("assets/examples/sprites/tiles-and-props/sprite_%03d.png"):format(asset[1]))
  local scale = 24 / math.max(image:getWidth(), image:getHeight())
  local profiles = {
    { name = "Base", threshold = 0.6, scale = scale, merge = false },
    { name = "Optimizada (1,5 px)", threshold = 0.6, scale = scale, tolerance = 1.5 },
  }
  for _, profile in ipairs(profiles) do
    profile.build, profile.runs = {}, {}
    for i = 1, 21 do
      local start = love.timer.getTime()
      local mesh = Collider.buildConvexMesh(image, profile)
      profile.build[i] = (love.timer.getTime() - start) * 1000
      profile.vertices = 0
      profile.area = 0
      profile.exactCover = mesh.exactCover
      for _, piece in ipairs(mesh.pieces) do
        profile.vertices = profile.vertices + #piece / 2
        profile.area = profile.area + area(piece)
      end
    end
  end
  for i = 1, RUNS do
    for j = 1, #profiles do
      local profile = profiles[i % 2 == 0 and (#profiles + 1 - j) or j]
      profile.runs[i] = measureWorld(image, profile, count)
    end
  end
  image:release()
  print(("\n%s (sprite_%03d.png)"):format(asset[2], asset[1]))
  for _, profile in ipairs(profiles) do
    local medians, tails, contacts = {}, {}, {}
    for _, run in ipairs(profile.runs) do
      medians[#medians + 1], tails[#tails + 1], contacts[#contacts + 1] = run.p50, run.p95, run.contacts
    end
    print(("%s | piezas/sprite %d | vértices/sprite %d | build p50 %.3f ms | paso p50 %.3f ms | paso p95 %.3f ms | contactos medios %.1f")
      :format(profile.name, profile.runs[1].fixtures / count, profile.vertices,
        percentile(profile.build, 0.5), percentile(medians, 0.5),
        percentile(tails, 0.5), percentile(contacts, 0.5)))
  end
  print(("Área conservada: %.2f%% | cobertura rectangular exacta: %s")
    :format(100 * profiles[2].area / profiles[1].area, profiles[2].exactCover and "sí" or "no"))
end

function Benchmark.run(count)
  print(("EVOL Engine | Box2D | %d cuerpos por sprite | %d rondas | %d + %d pasos por ronda | 120 Hz")
    :format(count, RUNS, WARMUP, STEPS))
  for _, asset in ipairs(ASSETS) do measureSprite(count, asset) end
end

return Benchmark
