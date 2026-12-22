-- Carga todos los materiales procedurales de la demo (una sola vez).
local Terrain = require("src.demo.art.terrain")
local Objects = require("src.demo.art.objects")
local Magic = require("src.demo.art.magic")

local Textures = {}

function Textures.load()
  return {
    ground = Terrain.ground(),
    tree = Terrain.tree(),
    bush = Terrain.bush(),
    rock = Terrain.rock(),
    tuft = Terrain.tuft(),
    crate = Objects.crate(),
    pillar = Objects.pillar(),
    runePillar = Objects.runePillar(),
    crystal = Magic.crystal(),
    brazier = Magic.brazier(),
    player = Magic.player(),
    wisp = Magic.wisp(),
    glow = Magic.glow(),
  }
end

return Textures
