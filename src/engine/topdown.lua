local TopDown = {}

TopDown.PLANE = { ground = 0, objects = 1, overhead = 2 }

-- In the oblique projection, a positive rise moves artwork up on the screen.
-- The depth pivot remains at the designated point on the ground.
function TopDown.place(entity, groundX, groundY, pivotOffsetY, rise)
  local offset = (pivotOffsetY or 0) + (rise or 0)
  entity.x, entity.y = groundX, groundY - offset
  entity.depthOffsetY = offset
  return entity
end

function TopDown.depthY(entity)
  return entity.y + (entity.depthOffsetY or 0)
end

function TopDown.plane(entity)
  return entity.depthPlane or TopDown.PLANE.objects
end

function TopDown.behind(a, b)
  local additiveA, additiveB = a.additiveEmission == true, b.additiveEmission == true
  if additiveA ~= additiveB then return additiveA end
  local ap, bp = TopDown.plane(a), TopDown.plane(b)
  if ap ~= bp then return ap < bp end
  local ay, by = TopDown.depthY(a), TopDown.depthY(b)
  if ay ~= by then return ay < by end
  return a.id < b.id
end

return TopDown
