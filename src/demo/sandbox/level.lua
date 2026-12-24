-- EVOL Engine — Diseño del Mapa de 6 Salas Interactivas (2400 x 1600)
-- Cada sala está dedicada a un bloque de mecánicas 2D interconectadas:
--   1. Plaza Central & Checkpoints (NPC Dialogue, Antorchas, TriggerZone curación)
--   2. Laboratorio de Física y Superficies (Hielo, Barro, Cintas, Viento, Bumpers, Plataforma Móvil)
--   3. Taller de Señales y Lógica (Cajas Empujables, Placas AND, Palanca OR, Botón Temporizado, Cables)
--   4. Cámara Óptica y Portales (Láser + 3 Espejos Rotables + Receptor + Portales Azul/Naranja)
--   5. Arena de Combate, IA y Trampas (Autómata A*, Torreta Centinela, Sierra, Pinchos, Dianas, Cajas)
--   6. Cámara del Tesoro y Pruebas Libres (Puerta con Llave, Cofre Final, Altar Día/Noche)

local Systems = require("src.demo.sandbox.systems")

local Level = {}

Level.WORLD_W = 2400
Level.WORLD_H = 1600

Level.ZONES = {
  { id = 1, name = "1 · Plaza Central",      subtitle = "NPC · Antorchas · Curación",   x = 0,    y = 0,   w = 800, h = 800, spawnX = 250,  spawnY = 430,  color = { 0.30, 0.72, 0.96 } },
  { id = 2, name = "2 · Física & Superficies", subtitle = "Hielo · Viento · Plataforma", x = 800,  y = 0,   w = 800, h = 800, spawnX = 870,  spawnY = 420,  color = { 0.38, 0.85, 0.75 } },
  { id = 3, name = "3 · Señales & Lógica",   subtitle = "AND · OR · Placas · Cables",  x = 1600, y = 0,   w = 800, h = 800, spawnX = 1680, spawnY = 420,  color = { 0.98, 0.72, 0.24 } },
  { id = 4, name = "4 · Óptica & Portales",  subtitle = "Láser · Espejos · Portales",  x = 0,    y = 800, w = 800, h = 800, spawnX = 240,  spawnY = 920,  color = { 0.88, 0.36, 0.92 } },
  { id = 5, name = "5 · Combate, IA & Trampas", subtitle = "A* · Torreta · Sierra",    x = 800,  y = 800, w = 800, h = 800, spawnX = 900,  spawnY = 1200, color = { 0.96, 0.38, 0.36 } },
  { id = 6, name = "6 · Cámara del Tesoro",  subtitle = "Llave · Cofre · Día/Noche",   x = 1600, y = 800, w = 800, h = 800, spawnX = 1720, spawnY = 1200, color = { 0.44, 0.90, 0.52 } },
}

function Level.build()
  local W, H = Level.WORLD_W, Level.WORLD_H
  local T = 28 -- grosor de muros

  local walls = {
    -- Perímetro exterior
    { x = 0,     y = 0,     w = W, h = T },
    { x = 0,     y = H - T, w = W, h = T },
    { x = 0,     y = 0,     w = T, h = H },
    { x = W - T, y = 0,     w = T, h = H },

    -- Separadores verticales entre columnas (x = 800 y x = 1600), con pasillos amplios de 160 px
    -- Columna 1 | Columna 2 (fila superior: pasillo en y=340..500)
    { x = 786, y = T,   w = T, h = 312 },
    { x = 786, y = 500, w = T, h = 300 },
    -- Columna 2 | Columna 3 (fila superior: pasillo en y=340..500)
    { x = 1586, y = T,   w = T, h = 312 },
    { x = 1586, y = 500, w = T, h = 300 },

    -- Columna 1 | Columna 2 (fila inferior: pasillo en y=1120..1280)
    { x = 786, y = 800,  w = T, h = 320 },
    { x = 786, y = 1280, w = T, h = 320 - T },
    -- Columna 2 | Columna 3 (fila inferior: puerta con cerradura en y=1140..1260)
    { x = 1586, y = 800,  w = T, h = 340 },
    { x = 1586, y = 1260, w = T, h = 340 - T },

    -- Separador horizontal entre fila superior e inferior (y = 800), con pasillos en cada columna
    -- Sala 1 <-> Sala 4 (pasillo x=320..480)
    { x = T,   y = 786, w = 292, h = T },
    { x = 480, y = 786, w = 320, h = T },
    -- Sala 2 <-> Sala 5 (pasillo x=1120..1280)
    { x = 800,  y = 786, w = 320, h = T },
    { x = 1280, y = 786, w = 320, h = T },
    -- Sala 3 <-> Sala 6 (cerrada por muro continuo, se entra por Sala 5 con llave o NPC)
    { x = 1600, y = 786, w = 800 - T, h = T },

    -- Sub-muros internos de Sala 3 (cámara de la llave protegida por puerta AND)
    { x = 2070, y = T,   w = 24, h = 230 },
    { x = 2070, y = 370, w = 24, h = 416 },

    -- Sub-muros internos de Sala 4 (cámara del premio óptico)
    { x = 540, y = 814, w = 24, h = 110 },
    { x = 540, y = 1044, w = 24, h = 100 },

    -- Pilares de cobertura en Sala 5 (para demostrar Pathfinding A* y rebote de proyectiles)
    { x = 1040, y = 1020, w = 72, h = 72 },
    { x = 1260, y = 1020, w = 72, h = 72 },
    { x = 1140, y = 1220, w = 90, h = 56 },
  }

  -- Puertas mecánicas (por señal lógica o cerradura con llave)
  local doors = {
    { id = "door_logic",  label = "Puerta AND",   x = 2070, y = 258,  w = 24, h = 112, open = false, signal = "gate_and",   color = { 0.98, 0.72, 0.24 } },
    { id = "door_laser",  label = "Barrera OR",   x = 1850, y = 580,  w = 130, h = 22, open = false, signal = "gate_or",    color = { 0.30, 0.85, 0.96 } },
    { id = "door_optic",  label = "Puerta Láser", x = 540,  y = 924,  w = 24, h = 120, open = false, signal = "optic_ok",   color = { 0.88, 0.36, 0.92 } },
    { id = "door_vault",  label = "Puerta Llave", x = 1586, y = 1140, w = 28, h = 120, open = false, requiresKey = true,    color = { 0.98, 0.84, 0.28 } },
  }

  -- Red de señales y compuertas lógicas
  local signals = Systems.newSignalNetwork()
  signals:addGate({ id = "g_and", op = "AND", inputs = { "plate_a", "plate_b" }, output = "gate_and" })
  signals:addGate({ id = "g_or",  op = "OR",  inputs = { "lever_1", "timer_1" }, output = "gate_or" })

  -- Placas de presión (Sala 3)
  local plates = {
    { id = "plate_a", label = "Placa A", x = 1940, y = 220, r = 24, pressed = false },
    { id = "plate_b", label = "Placa B", x = 1940, y = 410, r = 24, pressed = false },
  }

  -- Palancas toggle y botones temporizados
  local levers = {
    { id = "lever_1", label = "Palanca OR",   x = 1710, y = 630, active = false, kind = "toggle" },
    { id = "timer_1", label = "Botón 6s",     x = 1710, y = 710, active = false, kind = "timed", duration = 6.0, remaining = 0 },
  }

  -- Cables visuales animados en el suelo
  signals:addWire(1940, 220, 2020, 285, "plate_a")
  signals:addWire(1940, 410, 2020, 340, "plate_b")
  signals:addWire(2020, 312, 2082, 312, "gate_and")
  signals:addWire(1710, 630, 1810, 591, "lever_1")
  signals:addWire(1710, 710, 1810, 591, "timer_1")
  signals:addWire(1810, 591, 1915, 591, "gate_or")
  signals:addWire(640, 984,  552, 984,  "optic_ok")

  -- Superficies físicas (Sala 2)
  local surfaces = {
    { kind = "ice",      label = "Hielo (baja fricción)", x = 860,  y = 80,  w = 330, h = 190 },
    { kind = "mud",      label = "Barro (alta fricción)", x = 1230, y = 80,  w = 300, h = 190 },
    { kind = "conveyor", label = "Cinta →",               x = 860,  y = 320, w = 310, h = 72, vx = 185, vy = 0 },
    { kind = "conveyor", label = "← Cinta",               x = 860,  y = 430, w = 310, h = 72, vx = -185, vy = 0 },
    { kind = "wind",     label = "Túnel de Viento ↑",     x = 1250, y = 310, w = 260, h = 210, vx = 0, vy = -230, enabled = true },
  }

  -- Foso energético + Plataforma Móvil (Sala 2)
  local pits = {
    { x = 940, y = 590, w = 480, h = 130, label = "Foso Energético" },
  }
  local platforms = {
    {
      id = "plat_1", x = 1000, y = 655, w = 104, h = 76,
      ax = 1000, ay = 655, bx = 1360, by = 655,
      speed = 115, t = 0, dir = 1, vx = 0, vy = 0,
    },
  }

  -- Bumpers / Trampolines elásticos (Sala 2)
  local bumpers = {
    { x = 1020, y = 175, r = 22, power = 520, pulse = 0 },
    { x = 1210, y = 415, r = 22, power = 520, pulse = 0 },
    { x = 1480, y = 655, r = 22, power = 480, pulse = 0 },
  }

  -- Cajas empujables (Sala 3 + Sala 4) y cajas destructibles (Sala 5)
  local crates = {
    -- Empujables de Sala 3 (para activar las 2 placas AND)
    { id = "push_1", x = 1790, y = 220, w = 38, h = 38, pushable = true, destructible = false, vx = 0, vy = 0 },
    { id = "push_2", x = 1790, y = 410, w = 38, h = 38, pushable = true, destructible = false, vx = 0, vy = 0 },
    -- Empujable en Sala 4 (puede cruzar portales o cortar el rayo láser)
    { id = "push_3", x = 240,  y = 1170, w = 38, h = 38, pushable = true, destructible = false, vx = 0, vy = 0 },
    -- Destructibles en Sala 5 (sueltan loot al romperse)
    { id = "brk_1",  x = 920,  y = 940,  w = 36, h = 36, pushable = false, destructible = true, hp = 2, maxHp = 2, loot = "heart" },
    { id = "brk_2",  x = 970,  y = 940,  w = 36, h = 36, pushable = false, destructible = true, hp = 2, maxHp = 2, loot = "coin" },
    { id = "brk_3",  x = 1460, y = 1460, w = 36, h = 36, pushable = false, destructible = true, hp = 2, maxHp = 2, loot = "coin" },
    { id = "brk_4",  x = 1510, y = 1460, w = 36, h = 36, pushable = false, destructible = true, hp = 2, maxHp = 2, loot = "heart" },
  }

  -- Óptica: Emisor Láser, 3 Espejos Rotables y Receptor Fotoeléctrico (Sala 4)
  local laserEmitters = {
    { id = "em_1", x = 68, y = 1040, angle = 0, color = { 1.0, 0.24, 0.42 }, enabled = true },
  }
  -- Ángulos: 0 = horizontal, pi/4 = 45° (\), pi/2 = vertical, 3*pi/4 = 135° (/)
  -- Para resolver: Espejo 1 a 45° (desvía E->S), Espejo 2 a 45° (desvía S->E), Espejo 3 a 135° (desvía E->N hacia el receptor)
  local mirrors = {
    { id = "mir_1", label = "Espejo 1", x = 380, y = 1040, angle = math.pi * 0.5,  len = 46 }, -- rotar 1-3 veces hasta 45°
    { id = "mir_2", label = "Espejo 2", x = 380, y = 1320, angle = math.pi * 0.25, len = 46 }, -- ya alineado S->E
    { id = "mir_3", label = "Espejo 3", x = 640, y = 1320, angle = math.pi * 0.5,  len = 46 }, -- rotar 1 vez hasta 135°
  }
  local laserReceivers = {
    { id = "rec_1", label = "Receptor Óptico", x = 640, y = 984, r = 20, hit = false, signal = "optic_ok" },
  }

  -- Portales Bidireccionales (Sala 4)
  local portals = {
    {
      id = "portal_1",
      a = { x = 150, y = 1380, r = 24, color = { 0.22, 0.72, 1.0 }, exitDx = 1, exitDy = 0, label = "Portal A" },
      b = { x = 680, y = 1480, r = 24, color = { 1.0, 0.55, 0.16 }, exitDx = -1, exitDy = 0, label = "Portal B" },
    },
  }

  -- Trampas (Sala 5)
  local spikes = {
    { x = 960,  y = 1320, w = 54, h = 54, period = 3.0, activeTime = 1.1, timer = 0.0 },
    { x = 1030, y = 1320, w = 54, h = 54, period = 3.0, activeTime = 1.1, timer = 0.8 },
    { x = 1100, y = 1320, w = 54, h = 54, period = 3.0, activeTime = 1.1, timer = 1.6 },
  }
  local saws = {
    { x = 960, y = 1470, r = 22, ax = 900, ay = 1470, bx = 1380, by = 1470, speed = 170, dir = 1, rot = 0 },
  }
  local turrets = {
    { id = "tur_1", x = 1485, y = 930, r = 20, range = 440, angle = math.pi * 0.75, cooldown = 1.8, aimTimer = 0, fireInterval = 2.0 },
  }
  -- Dianas de rebote (Sala 5: disparar proyectil rebotado o directo)
  local targets = {
    { id = "tgt_1", x = 1185, y = 860, r = 18, hit = false },
    { id = "tgt_2", x = 1520, y = 1120, r = 18, hit = false },
  }

  -- Enemigo IA con Pathfinding A* (Sala 5)
  local enemies = {
    {
      id = "guard_1", name = "Autómata A*",
      x = 1200, y = 1140, r = 18,
      hp = 6, maxHp = 6, speed = 112,
      state = "patrol", -- patrol | alert | chase | stunned
      facing = 0, visionRange = 280,
      waypoints = {
        { x = 960, y = 1140 },
        { x = 1380, y = 1140 },
        { x = 1380, y = 940 },
        { x = 960, y = 940 },
      },
      wpIdx = 1,
      path = nil, pathTimer = 0,
      stunTimer = 0, hurtTimer = 0, attackCd = 0,
      vx = 0, vy = 0, alive = true,
    },
  }

  -- Antorchas encendibles (Sala 1 y Sala 6)
  local torches = {
    { x = 170,  y = 250, lit = true },
    { x = 350,  y = 250, lit = false },
    { x = 530,  y = 250, lit = false },
    { x = 1880, y = 1040, lit = true },
    { x = 2160, y = 1040, lit = true },
  }

  -- Checkpoints (Sala 1, 3 y 5)
  local checkpoints = {
    { id = "cp_1", x = 250,  y = 330, activated = true,  label = "CP Plaza" },
    { id = "cp_2", x = 2220, y = 260, activated = false, label = "CP Lógica" },
    { id = "cp_3", x = 880,  y = 1200, activated = false, label = "CP Arena" },
  }

  -- Objetos coleccionables iniciales (Llave Dorada detrás de puerta AND + monedas)
  local pickups = {
    { id = "key_gold", kind = "key",  x = 2230, y = 340, r = 14, collected = false },
    { id = "coin_1",   kind = "coin", x = 670,  y = 920, r = 11, collected = false },
    { id = "coin_2",   kind = "coin", x = 710,  y = 920, r = 11, collected = false },
    { id = "coin_3",   kind = "coin", x = 1180, y = 655, r = 11, collected = false },
    { id = "coin_4",   kind = "coin", x = 2000, y = 680, r = 11, collected = false },
  }

  -- NPC Ingeniero (Sala 1) + Cofre del Tesoro y Altar Día/Noche (Sala 6)
  local npcs = {
    { id = "npc_eng", name = "Ing. Vega", x = 440, y = 360, r = 18 },
  }
  local interactables = {
    { id = "chest_final", kind = "chest",      label = "Cofre del Tesoro", x = 2020, y = 1190, r = 24, opened = false },
    { id = "altar_night", kind = "daynight",   label = "Altar Día / Noche", x = 2020, y = 1360, r = 22 },
  }

  return {
    width = W,
    height = H,
    zones = Level.ZONES,
    walls = walls,
    doors = doors,
    signals = signals,
    plates = plates,
    levers = levers,
    surfaces = surfaces,
    pits = pits,
    platforms = platforms,
    bumpers = bumpers,
    crates = crates,
    laserEmitters = laserEmitters,
    mirrors = mirrors,
    laserReceivers = laserReceivers,
    portals = portals,
    spikes = spikes,
    saws = saws,
    turrets = turrets,
    targets = targets,
    enemies = enemies,
    torches = torches,
    checkpoints = checkpoints,
    pickups = pickups,
    npcs = npcs,
    interactables = interactables,
  }
end

return Level
