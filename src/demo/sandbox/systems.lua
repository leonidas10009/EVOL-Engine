-- Adaptador del Sandbox que delega en los módulos reutilizables oficiales de EVOL Engine
-- (`src/engine/mechanics/*`, expuestos también en `evol.Mechanics2D`).

local Geometry       = require("src.engine.mechanics.geometry")
local SignalNetwork  = require("src.engine.mechanics.signals")
local LaserOptics    = require("src.engine.mechanics.lasers")
local SurfacePhysics = require("src.engine.mechanics.surfaces")
local PortalSystem   = require("src.engine.mechanics.portals")

local M = {
  clamp             = Geometry.clamp,
  dist              = Geometry.dist,
  pointInRect       = Geometry.pointInRect,
  rectOverlap       = Geometry.rectOverlap,
  resolveCircleRect = Geometry.resolveCircleRect,
  raycastRect       = Geometry.raycastRect,
  raycastSegment    = Geometry.raycastSegment,
  hasLineOfSight    = Geometry.hasLineOfSight,

  newSignalNetwork  = SignalNetwork.new,
  computeLasers     = LaserOptics.compute,
  sampleSurface     = SurfacePhysics.sampleList,
  tryTeleportEntity = PortalSystem.tryTeleportList,
}

return M
