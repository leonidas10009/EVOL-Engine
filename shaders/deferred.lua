-- Carga los shaders del pipeline diferido.
-- El pipeline en sí vive en src/engine/deferred.lua.
local DeferredShaders = {}

function DeferredShaders.load()
  return {
    light = love.graphics.newShader("shaders/light.glsl"),
    combine = love.graphics.newShader("shaders/combine.glsl"),
    scene = love.graphics.newShader("shaders/scene_hdr.glsl"),
  }
end

return DeferredShaders
