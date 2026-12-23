-- Auditor automático de escenas y UI para EVOL Engine (usado por tests y por el servidor MCP).
-- Detecta automáticamente:
--   1. Deformación de relación de aspecto en imágenes/marcos de EVOL UI Toolkit.
--   2. Barras (LayeredBar) cuyo fillRect se sale de los límites o es inválido.
--   3. Elementos UI fuera de pantalla o slots de habilidad solapados / fuera de su panel.
--   4. Solapamientos no deseados entre props sólidos estáticos en una Scene (ej. jarrones sobre hogueras).
local SceneAudit = {}

local function isStructuralTag(name)
  if not name then return false end
  local s = tostring(name):lower()
  return s:find("wall", 1, true) ~= nil
    or s:find("door", 1, true) ~= nil
    or s:find("arch", 1, true) ~= nil
    or s:find("gate", 1, true) ~= nil
    or s:find("pillar", 1, true) ~= nil
    or s:find("tree", 1, true) ~= nil
    or s:find("bush", 1, true) ~= nil
end

local function entityLabel(e)
  return e.tag or e.kind or (e.material and e.material.name) or ("entity@" .. math.floor(e.x) .. "," .. math.floor(e.y))
end

function SceneAudit.checkUI(doc, opts)
  opts = opts or {}
  local maxAspectDrift = opts.maxAspectDrift or 0.06
  local issues = {}
  local checked = 0

  local function walk(node, parent)
    if not node or not node.visible then return end
    checked = checked + 1
    local r = node.rect or { x = 0, y = 0, w = 0, h = 0 }
    local id = node.id or (node.type .. "@" .. math.floor(r.x) .. "," .. math.floor(r.y))

    -- 1. Relación de aspecto nativa (evita estiramientos en paneles, barras e imágenes)
    local img = (not node.nineSlice) and (node.frameImage or node.image) or nil
    if img and r.w > 0 and r.h > 0 then
      local iw, ih = img:getDimensions()
      if iw > 0 and ih > 0 then
        local nativeRatio = iw / ih
        local drawRatio = r.w / r.h
        local drift = math.abs(drawRatio - nativeRatio) / nativeRatio
        if drift > maxAspectDrift then
          issues[#issues + 1] = {
            kind = "ui_aspect_distortion",
            element = id,
            detail = string.format("draw=%.3f native=%.3f drift=%.1f%%", drawRatio, nativeRatio, drift * 100),
          }
        end
      end
    end

    -- 2. Integridad de fillRect en barras multicapa
    if node.type == "bar" and node.fillRect then
      local fr = node.fillRect
      if fr.x < -0.02 or fr.y < -0.02 or (fr.x + fr.w) > 1.02 or (fr.y + fr.h) > 1.02 or fr.w < 0.1 or fr.h < 0.08 then
        issues[#issues + 1] = {
          kind = "ui_bar_fill_bounds",
          element = id,
          detail = string.format("fillRect=(%.3f,%.3f,%.3f,%.3f)", fr.x, fr.y, fr.w, fr.h),
        }
      end
    end

    -- 3. Contención dentro del viewport
    if r.w > 0 and r.h > 0 then
      if r.x < -2 or r.y < -2 or (r.x + r.w) > (doc.width + 2) or (r.y + r.h) > (doc.height + 2) then
        issues[#issues + 1] = {
          kind = "ui_out_of_bounds",
          element = id,
          detail = string.format("rect=(%.0f,%.0f,%.0f,%.0f) viewport=%dx%d", r.x, r.y, r.w, r.h, doc.width, doc.height),
        }
      end
    end

    -- 4. Slots de habilidad: deben caber dentro de su panel padre sin solaparse entre sí
    if node.type == "skill" and parent and parent.rect then
      local pr = parent.rect
      if r.x < pr.x - 1 or r.y < pr.y - 1 or (r.x + r.w) > (pr.x + pr.w + 1) or (r.y + r.h) > (pr.y + pr.h + 1) then
        issues[#issues + 1] = {
          kind = "ui_slot_outside_panel",
          element = id,
          detail = string.format("slot=(%.0f,%.0f,%.0f,%.0f) panel=(%.0f,%.0f,%.0f,%.0f)", r.x, r.y, r.w, r.h, pr.x, pr.y, pr.w, pr.h),
        }
      end
    end

    -- Verificar solapamiento entre slots hermanos
    local skills = {}
    for _, c in ipairs(node.children or {}) do
      if c.visible and c.type == "skill" then skills[#skills + 1] = c end
      walk(c, node)
    end
    for i = 1, #skills do
      for j = i + 1, #skills do
        local a, b = skills[i].rect, skills[j].rect
        local overlapX = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
        local overlapY = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
        if overlapX > 1 and overlapY > 1 then
          issues[#issues + 1] = {
            kind = "ui_skill_overlap",
            element = (skills[i].hotkey or i) .. "+" .. (skills[j].hotkey or j),
            detail = string.format("overlap=%.0fx%.0fpx", overlapX, overlapY),
          }
        end
      end
    end
  end

  if doc and doc.root then
    doc:layout(doc.width, doc.height)
    walk(doc.root, nil)
  end
  return { ok = #issues == 0, checked = checked, issues = issues }
end

function SceneAudit.checkPropOverlaps(scene, opts)
  opts = opts or {}
  local overlapFactor = opts.overlapFactor or 0.72
  local issues = {}
  local all = scene:collectVisible({ x = -100000, y = -100000, w = 200000, h = 200000 })
  local solids = {}
  for _, e in ipairs(all) do
    if e.solid and not e.dynamic and (e.collisionRadius or 0) > 0 then
      solids[#solids + 1] = e
    end
  end

  for i = 1, #solids do
    local a = solids[i]
    local ax, ay = a.x, a.y + (a.collisionOffsetY or 0)
    local ar = a.collisionRadius
    local aStruct = isStructuralTag(entityLabel(a))
    for j = i + 1, #solids do
      local b = solids[j]
      local bStruct = isStructuralTag(entityLabel(b))
      -- Los muros y árboles perimetrales forman cadenas continuas intencionadas
      if not (aStruct and bStruct) then
        local bx, by = b.x, b.y + (b.collisionOffsetY or 0)
        local br = b.collisionRadius
        local dx, dy = ax - bx, ay - by
        local minDist = (ar + br) * overlapFactor
        if (dx * dx + dy * dy) < (minDist * minDist) then
          local dist = math.sqrt(dx * dx + dy * dy)
          issues[#issues + 1] = {
            kind = "prop_overlap",
            element = entityLabel(a) .. " <-> " .. entityLabel(b),
            detail = string.format("pos=(%.0f,%.0f)/(%.0f,%.0f) dist=%.1f min=%.1f", ax, ay, bx, by, dist, minDist),
          }
        end
      end
    end
  end
  return { ok = #issues == 0, checked = #solids, issues = issues }
end

function SceneAudit.runRuins(opts)
  opts = opts or {}
  local RuinsWorld = require("src.demo.ruins_world")
  local HudUI = require("src.demo.ruins.hud_ui")
  local w, h = opts.width or 1280, opts.height or 720
  local world = RuinsWorld.new({ width = w, height = h })
  world:update(1 / 60, nil)
  local doc = world._hudDoc or HudUI.new(world)
  doc:layout(w, h)
  doc:update(1 / 60, 0, 0, false)
  local uiRes = SceneAudit.checkUI(doc, opts)
  local propRes = SceneAudit.checkPropOverlaps(world.scene, opts)
  local issues = {}
  for _, it in ipairs(uiRes.issues) do issues[#issues + 1] = it end
  for _, it in ipairs(propRes.issues) do issues[#issues + 1] = it end
  return {
    ok = #issues == 0,
    ui = uiRes,
    props = propRes,
    issues = issues,
  }
end

-- Imprime un informe TSV estructurado en stdout para consumo directo del servidor MCP.
function SceneAudit.auditCLI(target)
  target = target or "ruins"
  local report = SceneAudit.runRuins({ width = 1280, height = 720 })
  print(string.format("AUDIT_SUMMARY\t%s\t%s\t%d\t%d\t%d",
    target, report.ok and "ok" or "issues", report.ui.checked, report.props.checked, #report.issues))
  for _, it in ipairs(report.issues) do
    print(string.format("AUDIT_ISSUE\t%s\t%s\t%s", it.kind, it.element, it.detail))
  end
  pcall(io.stdout.flush, io.stdout)
  return report.ok
end

return SceneAudit
