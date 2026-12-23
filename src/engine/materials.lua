-- Materiales del renderizador diferido.
-- Un material agrupa la textura de albedo y, opcionalmente, su normal map y su
-- textura de emisión. Las tres comparten tamaño para reutilizar los mismos quads.
local evol = require("src.engine.evol")
local Materials = {}
Materials.__index = Materials

local nextId = 1

--- Crea un material.
-- opts:
--   name     (string)  nombre legible
--   texture  (Image)   albedo
--   normal   (Image)   normal map opcional (mismo tamaño que texture)
--   emission (Image)   mapa de emisión opcional (mismo tamaño que texture)
--   emissionOutsideAlbedo (bool)  la emisión puede extenderse fuera de la silueta
--   width/height       tamaño lógico del quad (por defecto, el de la textura)
--   order    (number)  orden de dibujo dentro de la misma capa
--   wrap     "repeat"|"clamp"|"mirroredrepeat" (opcional)
function Materials.new(opts)
  assert(opts and opts.texture, "Materials.new necesita opts.texture")
  local tex = opts.texture
  local tw, th = tex:getDimensions()
  local m = {
    id = nextId,
    name = opts.name or ("material_" .. nextId),
    texture = tex,
    normal = opts.normal,
    emission = opts.emission,
    emissionOutsideAlbedo = opts.emissionOutsideAlbedo == true,
    width = opts.width or tw,
    height = opts.height or th,
    order = opts.order or 10,
    wrap = opts.wrap,
  }
  nextId = nextId + 1

  if m.wrap then
    local function applyWrap(image)
      if image then image:setWrap(m.wrap, m.wrap) end
    end
    applyWrap(m.texture)
    applyWrap(m.normal)
    applyWrap(m.emission)
  end

  local iw, ih = m.width, m.height
  m.quad = evol.graphics.newQuad(0, 0, iw, ih, tw, th)
  if m.normal then
    local nw, nh = m.normal:getDimensions()
    m.normalQuad = evol.graphics.newQuad(0, 0, iw, ih, nw, nh)
  end
  if m.emission then
    local ew, eh = m.emission:getDimensions()
    m.emissionQuad = evol.graphics.newQuad(0, 0, iw, ih, ew, eh)
  end
  return setmetatable(m, Materials)
end

--- Quad que repite la textura del material sobre un rectángulo en unidades de mundo.
function Materials.tiledQuad(material, width, height)
  return evol.graphics.newQuad(0, 0, width, height, material.texture:getDimensions())
end

return Materials
