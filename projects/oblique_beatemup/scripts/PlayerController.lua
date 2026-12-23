-- Beat 'em Up (Oblicua / Caballera) · PlayerController generado por EVOL Engine
-- Perfil de visualización: Oblicua (caballera) (Oblicua / caballera (frente 1:1; profundidad -0,65, 0,45)) · Movimiento: beatEmUp
local evol = require("src.engine.evol")
local VP = evol.ViewProfiles

local PlayerController = {}
PlayerController.profileId = "oblique"
PlayerController.movement = "beatEmUp"
PlayerController.speed = 220

function PlayerController.projectToScreen(x, y, z, originX, originY, zoom)
  local p = VP.profiles[PlayerController.profileId]
  local a = p.axes
  zoom = zoom or 1
  return (originX or 0) + (a.x[1] * x + a.y[1] * y + a.z[1] * (z or 0)) * zoom,
         (originY or 0) + (a.x[2] * x + a.y[2] * y + a.z[2] * (z or 0)) * zoom
end

function PlayerController.step(state, inputX, inputY, jumpPressed, dt)
  dt = dt or (1 / 60)
  if PlayerController.movement == "platformer" then
    state.x = (state.x or 0) + inputX * PlayerController.speed * dt
    state.vz = (state.vz or 0) - 980 * dt
    if jumpPressed and (state.z or 0) <= 0.01 then state.vz = 420 end
    state.z = math.max(0, (state.z or 0) + state.vz * dt)
  elseif PlayerController.movement == "aerial" then
    state.x = (state.x or 0) + inputX * PlayerController.speed * dt
    state.y = (state.y or 0) + inputY * PlayerController.speed * dt
    state.z = 1.6 + math.sin((state.t or 0) * 3) * 0.25
    state.t = (state.t or 0) + dt
  else
    local len = math.sqrt(inputX * inputX + inputY * inputY)
    if len > 1 then inputX, inputY = inputX / len, inputY / len end
    state.x = (state.x or 0) + inputX * PlayerController.speed * dt
    state.y = (state.y or 0) + inputY * PlayerController.speed * dt
  end
  return state
end

return PlayerController
