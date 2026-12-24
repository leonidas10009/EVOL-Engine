-- EVOL Engine — Fachada Plug & Play de Mecánicas Interactivas 2D (`evol.Mechanics2D`)
-- Reúne en un único controlador listo para usar:
--   * `signals`  (evol.SignalNetwork): placas, palancas, temporizadores, compuertas AND/OR/NOT/XOR y cables
--   * `lasers`   (evol.LaserOptics):   raycasting láser, espejos rotables y receptores fotoeléctricos
--   * `surfaces` (evol.SurfacePhysics): hielo, barro, cintas, viento, bumpers y plataformas móviles
--   * `portals`  (evol.PortalSystem):  portales bidireccionales para jugador, cajas y proyectiles
--   * `combat`   (evol.Combat2D):      proyectiles con rebote, parry/deflect, pinchos, sierras y torretas
--   * `Geometry`:                      utilidades AABB, Círculo-AABB, Raycast y Línea de Visión
--
-- Ejemplo mínimo de integración en cualquier juego de EVOL Engine:
--   local evol = require("src.engine.evol")
--   local mech = evol.Mechanics2D.new()
--   mech.signals:addGate({ op = "AND", inputs = { "p1", "p2" }, output = "puerta" })
--   mech.surfaces:addSurface({ kind = "ice", x = 100, y = 100, w = 240, h = 140 })
--   mech.portals:addPair({ x = 60, y = 200 }, { x = 500, y = 200 })
--   -- En update(dt): mech:update(dt, { player = player, actors = { player }, walls = walls, doors = doors })
--   -- En draw():     mech:draw(evol.graphics, time)

local Geometry       = require("src.engine.mechanics.geometry")
local SignalNetwork  = require("src.engine.mechanics.signals")
local LaserOptics    = require("src.engine.mechanics.lasers")
local SurfacePhysics = require("src.engine.mechanics.surfaces")
local PortalSystem   = require("src.engine.mechanics.portals")
local Combat2D       = require("src.engine.mechanics.combat")

local Mechanics2D = {
  Geometry       = Geometry,
  SignalNetwork  = SignalNetwork,
  LaserOptics    = LaserOptics,
  SurfacePhysics = SurfacePhysics,
  PortalSystem   = PortalSystem,
  Combat2D       = Combat2D,
}
Mechanics2D.__index = Mechanics2D

function Mechanics2D.new(opts)
  opts = opts or {}
  local signals = SignalNetwork.new()
  local self = setmetatable({
    signals  = signals,
    lasers   = LaserOptics.new({ signals = signals, maxBounces = opts.maxBounces, maxDist = opts.maxDist }),
    surfaces = SurfacePhysics.new(),
    portals  = PortalSystem.new(),
    combat   = Combat2D.new(),
    time     = 0,
  }, Mechanics2D)
  return self
end

-- Actualiza todos los subsistemas en orden determinista.
-- ctx opcional: { player, actors, walls, doors, crates, onDamage, onBounce, onTeleport, onHitWall, onHitTarget }
function Mechanics2D:update(dt, ctx)
  dt = dt or 0
  ctx = ctx or {}
  self.time = self.time + dt

  local walls  = ctx.walls or {}
  local doors  = ctx.doors or {}
  local crates = ctx.crates or {}
  local player = ctx.player

  -- 1. Plataformas móviles y bumpers
  self.surfaces:updatePlatforms(dt)
  if player then
    self.surfaces:carryEntity(player, dt)
    self.surfaces:applyBumpers(player, dt, ctx.onBounce)
    self.portals:updateEntity(player, dt, ctx.onTeleport)
  end

  -- 2. Óptica láser (actualiza señales de receptores automáticamente)
  self.lasers:solve(walls, doors, crates)

  -- 3. Red de señales (placas de presión + temporizadores + compuertas lógicas)
  local actors = ctx.actors
  if not actors and player then
    actors = { player }
    for _, c in ipairs(crates) do actors[#actors + 1] = c end
  end
  self.signals:update(dt, actors)

  -- 4. Puertas vinculadas por señal
  for _, d in ipairs(doors) do
    if d.signal then
      d.open = self.signals:get(d.signal)
    end
  end

  -- 5. Trampas y proyectiles
  self.combat:updateTraps(dt, player, { walls = walls, doors = doors, onDamage = ctx.onDamage })
  self.combat:updateProjectiles(dt, {
    walls = walls, doors = doors, portals = self.portals,
    onHitWall = ctx.onHitWall, onHitTarget = ctx.onHitTarget,
  })
end

function Mechanics2D:draw(g, time)
  local t = time or self.time
  self.signals:drawWires(g, t)
  self.portals:draw(g, t)
  self.lasers:draw(g)
  self.combat:drawProjectiles(g)
end

return Mechanics2D
