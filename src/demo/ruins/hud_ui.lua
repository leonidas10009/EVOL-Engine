-- HUD de fantasía del Nivel 1 construido con EVOL UI Toolkit.
-- Todas las imágenes respetan estrictamente su relación de aspecto original (0 deformación)
-- y los 5 slots de habilidad encajan al píxel en los 5 huecos de skill_bar_frame.png.
local UI = require("src.engine.ui_toolkit")

local HudUI = {}
local imgCache = {}

local function loadImg(relPath)
  local path = "assets/ruins/ui/" .. relPath
  if not imgCache[path] then
    local im = love.graphics.newImage(path)
    im:setFilter("linear", "linear")
    imgCache[path] = im
  end
  return imgCache[path]
end

-- Calcula altura exacta manteniendo la relación de aspecto nativa de la imagen
local function heightForWidth(img, w)
  local iw, ih = img:getDimensions()
  return math.floor(w * (ih / iw) + 0.5)
end

local STYLESHEET = {
  [".hud-stack"] = {
    position = "absolute", left = 14, top = 10, width = 280, height = 310,
    direction = "column", gap = 2,
  },
  [".bar-label"] = {
    fontSize = 11, textAlign = "center", textAlignV = "center",
    color = { 1.0, 0.96, 0.88, 0.96 },
  },
  [".status-pill"] = {
    height = 24, width = 224, radius = 6, padding = { 4, 10, 4, 10 },
    background = { 0.03, 0.045, 0.085, 0.78 },
    borderColor = { 0.48, 0.78, 0.96, 0.42 },
    fontSize = 11, color = { 0.62, 0.90, 1.0, 1 }, textAlignV = "center",
  },
  [".buff-pill"] = {
    height = 24, width = 224, radius = 6, padding = { 4, 10, 4, 10 },
    background = { 0.03, 0.08, 0.16, 0.84 },
    borderColor = { 0.35, 0.92, 1.0, 0.80 },
    fontSize = 11, color = { 0.45, 0.95, 1.0, 1 }, textAlignV = "center",
  },
  [".skill-slot:hover"] = {
    borderColor = { 1.0, 0.88, 0.42, 0.95 }, borderWidth = 2, radius = 4,
  },
  [".compass-box"] = {
    position = "absolute", right = 14, top = 12, width = 124, height = 140,
    direction = "column", align = "center", gap = 4,
  },
  [".tech-hint"] = {
    position = "absolute", right = 144, top = 16, width = 228, height = 46,
    radius = 8, padding = { 6, 10, 6, 10 },
    background = { 0.03, 0.045, 0.085, 0.72 },
    borderColor = { 0.36, 0.56, 0.80, 0.36 },
    fontSize = 11, color = { 0.74, 0.86, 0.98, 0.95 },
  },
}

function HudUI.new(world)
  local hpFrame = loadImg("hp_frame.png")
  local hpFill = loadImg("hp_fill.png")
  local portrait = loadImg("portrait.png")
  local lanternFrame = loadImg("lantern_frame.png")
  local lanternFill = loadImg("lantern_fill.png")
  local lanternIcon = loadImg("lantern_icon.png")
  local xpFrame = loadImg("xp_frame.png")
  local xpFill = loadImg("xp_fill.png")
  local skillBarFrame = loadImg("skill_bar_frame.png")
  local compass = loadImg("minimap_compass.png")
  local scroll = loadImg("dialogue_scroll.png")

  local iconOrb = loadImg("skills/skill_03.png")
  local iconNova = loadImg("skills/skill_01.png")
  local iconBeam = loadImg("skills/skill_02.png")
  local iconDash = loadImg("skills/skill_15.png")
  local iconShield = loadImg("skills/skill_11.png")

  -- Dimensiones exactas respetando la relación de aspecto nativa de cada PNG
  local hpW = 264; local hpH = heightForWidth(hpFrame, hpW)             -- 264 x 102
  local lanW = 224; local lanH = heightForWidth(lanternFrame, lanW)     -- 224 x 95
  local xpW = 224; local xpH = heightForWidth(xpFrame, xpW)             -- 224 x 58
  local compW = 104; local compH = heightForWidth(compass, compW)       -- 104 x 109
  local dockW = 392; local dockH = heightForWidth(skillBarFrame, dockW) -- 392 x 107
  local scrW = 540; local scrH = heightForWidth(scroll, scrW)           -- 540 x 176

  -- Coordenadas exactas de los 5 huecos dentro de skill_bar_frame.png (804 x 219)
  local slotSize = 54
  local slotTop = math.floor(dockH * 0.245)
  local slotXs = { 26, 98, 169, 240, 311 }

  local function makeSlot(idx, icon, key, maxCd, cost, cdField)
    return UI.Element({
      type = "skill", classes = { "skill-slot" },
      style = { position = "absolute", left = slotXs[idx], top = slotTop, width = slotSize, height = slotSize },
      icon = icon, hotkey = key, maxCooldown = maxCd,
      bind = {
        cooldown = function() return world[cdField] or 0 end,
        disabled = function() return world.lanternEnergy < cost end,
      },
      onClick = function() world:keypressed(key) end,
    })
  end

  local doc = UI.Document({
    stylesheet = STYLESHEET,
    root = UI.Element({
      type = "box",
      style = { width = "100%", height = "100%" },
      children = {
        -- Columna superior izquierda con proporciones 1:1 exactas
        UI.Element({
          type = "box", classes = { "hud-stack" },
          children = {
            UI.Element({
              type = "bar", classes = { "bar-label" },
              style = { width = hpW, height = hpH, textPadding = { 36, 22, 36, 92 } },
              frameImage = hpFrame, fillImage = hpFill, overlayImage = portrait,
              fillRect = { x = 0.34, y = 0.37, w = 0.58, h = 0.24 },
              overlayRect = { x = 0.068, y = 0.12, w = 0.275, h = 0.73 },
              bind = {
                value = function() return world.hp / math.max(1, world.maxHp) end,
                text = function() return string.format("%d / %d", math.ceil(world.hp), world.maxHp) end,
              },
            }),
            UI.Element({
              type = "bar", classes = { "bar-label" },
              style = { width = lanW, height = lanH, textPadding = { 26, 18, 30, 62 } },
              frameImage = lanternFrame, fillImage = lanternFill, overlayImage = lanternIcon,
              fillRect = { x = 0.27, y = 0.34, w = 0.64, h = 0.28 },
              overlayRect = { x = 0.02, y = 0.05, w = 0.27, h = 0.86 },
              bind = {
                value = function() return world.lanternEnergy / math.max(1, world.maxEnergy) end,
                text = function() return string.format("%d / %d", math.floor(world.lanternEnergy), world.maxEnergy) end,
              },
            }),
            UI.Element({
              type = "bar", classes = { "bar-label" },
              style = { width = xpW, height = xpH, textPadding = { 0, 12, 0, 12 } },
              frameImage = xpFrame, fillImage = xpFill, value = 0,
              fillRect = { x = 0.07, y = 0.24, w = 0.86, h = 0.52 },
              bind = {
                value = function() return (world.xp or 0) / math.max(1, world.xpToNext or 80) end,
                text = function() return string.format("NV. %d  ·  XP %d/%d", world.level or 1, world.xp or 0, world.xpToNext or 80) end,
              },
            }),
            UI.Element({
              type = "label", classes = { "status-pill" },
              bind = {
                text = function()
                  if world.sanctuaryActive then return "Derrota al Gólem en el Santuario" end
                  return string.format("Cristales: %d / %d   ·   Bajas: %d", world.shrinesActivated, #world.shrines, world.kills)
                end,
              },
            }),
            UI.Element({
              type = "label", classes = { "buff-pill" },
              bind = {
                visible = function() return (world.buffTimer or 0) > 0 end,
                text = function() return string.format("BENDICIÓN RÚNICA %.0fs (+Vel · ×2 Luz)", world.buffTimer or 0) end,
              },
            }),
          },
        }),

        -- Esquina superior derecha: Brújula con proporción exacta + Atajos de Demo Técnica
        UI.Element({
          type = "label", classes = { "tech-hint" },
          text = "DEMO TÉCNICA · EVOL ENGINE\nF2: G-Buffer · F7: GI · F1: Stats",
        }),
        UI.Element({
          type = "box", classes = { "compass-box" },
          children = {
            UI.Element({ type = "image", image = compass, style = { width = compW, height = compH } }),
            UI.Element({
              type = "label",
              style = { width = 128, height = 20, fontSize = 10, textAlign = "center", color = { 0.88, 0.90, 0.96, 0.92 } },
              bind = { text = function() return world.currentZone and world.currentZone.name or "RUINAS" end },
            }),
          },
        }),

        -- Parte inferior central: Barra de 5 Habilidades alineada al píxel con los 5 huecos del marco
        UI.Element({
          type = "panel",
          style = { position = "absolute", bottom = 10, centerX = true, width = dockW, height = dockH },
          image = skillBarFrame,
          children = {
            makeSlot(1, iconOrb, "1", 0.25, 8, "cdOrb"),
            makeSlot(2, iconNova, "2", 2.4, 26, "cdNova"),
            makeSlot(3, iconBeam, "3", 3.6, 34, "cdBeam"),
            makeSlot(4, iconDash, "4", 0.85, 14, "cdDash"),
            makeSlot(5, iconShield, "5", 6.0, 24, "cdShield"),
          },
        }),

        -- Cuadro de Diálogo / Lore sobre pergamino con proporción exacta
        UI.Element({
          type = "panel",
          style = {
            position = "absolute", bottom = dockH + 14, centerX = true, width = scrW, height = scrH,
            padding = { 34, 62, 34, 62 },
            fontSize = 13, color = { 0.16, 0.11, 0.07, 1 }, textAlign = "center", textAlignV = "center",
          },
          image = scroll,
          bind = {
            visible = function() return world.dialogue ~= nil end,
            text = function()
              if not world.dialogue then return "" end
              return (world.dialogue.title or "") .. "\n" .. (world.dialogue.text or "")
            end,
          },
        }),
      },
    }),
  })
  return doc
end

return HudUI
