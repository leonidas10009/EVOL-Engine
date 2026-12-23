-- Sistema de audio para Lumen 2D: sonidos generados proceduralmente y reproducción segura.
--
-- Los efectos y la música ambiental se sintetizan en tiempo de ejecución con
-- evol.sound.newSoundData, sin depender de archivos externos ni assets. Cada
-- llamada a evol.audio está protegida con pcall: si el dispositivo falla o no
-- existe, el motor sigue funcionando en modo silencioso sin lanzar errores.
local evol = require("src.engine.evol")
local Audio = {}
Audio.__index = Audio

local RATE = 44100 -- Velocidad por defecto de evol.sound.newSoundData (ver código fuente LÖVE).

-- Crea un búfer vacío listo para rellenarse muestra a muestra.
local function newBuffer(sampleCount)
  return evol.sound.newSoundData(sampleCount, RATE, 16, 1)
end

-- Rellena un búder con una función por muestra: fn(phase, seconds) → amplitud -1..1.
local function synth(sampleCount, fn)
  local data = newBuffer(sampleCount)
  local last = math.max(1, sampleCount - 1)
  for i = 0, sampleCount - 1 do
    local value = fn(i / last, i / RATE)
    if value > 1 then value = 1 elseif value < -1 then value = -1 end
    data:setSample(i, value)
  end
  return data
end

-- Envolvente con ataque rápido y caída suave (los primeros fase-ataque suben, después decaen).
local function envelope(phase)
  if phase < 0.08 then return phase / 0.08 end
  local t = (phase - 0.08) / 0.92
  local decay = 1 - t
  return decay * decay
end

-- Barrido de frecuencia (chirp): de f0 Hz a f1 Hz durante seconds segundos.
local function chirp(f0, f1, seconds, amp)
  return function(phase)
    local time = phase * seconds
    local angle = 2 * math.pi * (f0 * time + (f1 - f0) * time * time / (2 * seconds))
    return amp * envelope(phase) * math.sin(angle)
  end
end

-- Tono senoidal con caída exponencial.
local function tone(freq, seconds, amp)
  return function(phase)
    local angle = 2 * math.pi * freq * phase * seconds
    local decay = math.exp(-6 * phase)
    local attack = math.min(1, phase / 0.05)
    return amp * decay * attack * math.sin(angle)
  end
end

-- Chasquido metálico (placa de presión): armónicos que decaen rápido más un ruido breve.
local function clank()
  local freqs = { 880, 1320, 1980 }
  local amps = { 0.60, 0.45, 0.30 }
  return function(phase)
    local value = 0
    for k = 1, 3 do
      local angle = 2 * math.pi * freqs[k] * phase * 0.25
      value = value + amps[k] * math.exp(-9 * phase) * math.sin(angle)
    end
    if phase < 0.06 then
      -- Ruido determinista para el golpe inicial del metal.
      local noise = math.sin(phase * 937.1) * math.sin(phase * 613.3)
      value = value + 0.25 * noise
    end
    return value
  end
end

-- Campanillo (meta alcanzada): armónicos con caída lenta y golpe inicial.
local function bell()
  local freqs = { 660, 1320, 1980, 2640 }
  local amps = { 0.80, 0.55, 0.40, 0.25 }
  return function(phase)
    local value = 0
    for k = 1, 4 do
      local angle = 2 * math.pi * freqs[k] * phase * 1.1 -- ~1.1 s de campana
      value = value + amps[k] * math.exp(-3.5 * phase) * math.sin(angle)
    end
    if phase < 0.04 then
      local noise = math.sin(phase * 1277.3) * math.sin(phase * 863.1)
      value = value + 0.3 * noise
    end
    return value
  end
end

-- Música ambiental: los armónicos completan ciclos enteros por periodo, así que el
-- bucle no presenta saltos entre muestras (período exacto de 0.8 s).
local PERIOD = 0.8
local HARMONICS = {}
local TOTAL = 0
for k = 1, 28 do
  local amp = 1 / (k ^ 0.8) -- Los armónicos altos aportan timbre; los bajos dominan.
  TOTAL = TOTAL + amp
  HARMONICS[#HARMONICS + 1] = { freq = k / PERIOD, amp = amp, phase = (k * 9 % 7) * math.pi / 4 }
end

local function ambient(phase, seconds)
  local value = 0
  for _, h in ipairs(HARMONICS) do
    value = value + h.amp * math.sin(2 * math.pi * h.freq * seconds + h.phase)
  end
  return value / TOTAL -- Normalizado para que no recorte ni sature.
end

-- Ruido determinista suave para percusión, viento y impactos.
local function hashNoise(n)
  local x = math.sin(n * 12.9898 + 78.233) * 43758.5453
  return (x - math.floor(x)) * 2 - 1
end

-- Arpegio cristalino (cofres, pickups, subida de nivel).
local function arpeggio(notes, seconds, amp, decayRate)
  local count = #notes
  return function(phase, t)
    local idx = math.min(count, 1 + math.floor(phase * count))
    local localPhase = (phase * count) - (idx - 1)
    local freq = notes[idx]
    local env = math.min(1, localPhase / 0.08) * math.exp(-(decayRate or 4.5) * localPhase)
    local s = math.sin(2 * math.pi * freq * t) + 0.35 * math.sin(4 * math.pi * freq * t)
    return amp * env * s * 0.75
  end
end

-- Orbe Solar: barrido mágico cálido + destello armónico.
local function sfxOrb()
  return function(phase, t)
    local env = math.min(1, phase / 0.05) * math.exp(-7.5 * phase)
    local f = 620 + 480 * (1 - phase)
    local s = math.sin(2 * math.pi * f * t) + 0.45 * math.sin(2 * math.pi * f * 1.5 * t)
    return 0.45 * env * s
  end
end

-- Nova de Linterna: sub-grave explosivo + ruido filtrado + brillo dorado.
local function sfxNova()
  return function(phase, t)
    local env = math.min(1, phase / 0.03) * math.exp(-4.2 * phase)
    local f = 140 * math.exp(-3.0 * phase) + 42
    local sub = math.sin(2 * math.pi * f * t)
    local shimmer = 0.32 * math.sin(2 * math.pi * 880 * t) * math.exp(-6 * phase)
    local noise = 0.35 * hashNoise(math.floor(t * 9000)) * math.exp(-8 * phase)
    return 0.65 * env * (sub + shimmer + noise)
  end
end

-- Rayo Purificador: haz FM armónico sostenido con chispa.
local function sfxBeam()
  return function(phase, t)
    local env = math.min(1, phase / 0.04) * math.exp(-3.4 * phase)
    local mod = math.sin(2 * math.pi * 52 * t) * 140
    local f = 540 - 180 * phase + mod
    local s = math.sin(2 * math.pi * f * t) + 0.3 * math.sin(2 * math.pi * (f * 2.0) * t)
    local air = 0.18 * hashNoise(math.floor(t * 14000))
    return 0.50 * env * (s + air)
  end
end

-- Paso de Luz (Dash): ráfaga de aire luminoso.
local function sfxDash()
  return function(phase, t)
    local env = math.sin(math.pi * phase)
    local air = hashNoise(math.floor(t * (7000 + 6000 * phase)))
    local tone = 0.25 * math.sin(2 * math.pi * (420 + 380 * phase) * t)
    return 0.40 * env * (air * 0.7 + tone)
  end
end

-- Impacto en enemigo / caja / daño al jugador / golpe sísmico del Gólem.
local function sfxImpact(baseFreq, endFreq, noiseAmt, decayRate, amp)
  return function(phase, t)
    local env = math.min(1, phase / 0.02) * math.exp(-decayRate * phase)
    local f = baseFreq + (endFreq - baseFreq) * phase
    local body = math.sin(2 * math.pi * f * t)
    local grit = noiseAmt * hashNoise(math.floor(t * 11000)) * math.exp(-decayRate * 1.4 * phase)
    return amp * env * (body + grit)
  end
end

local DEFS = {
  jump = { seconds = 0.13, gen = chirp(520, 1500, 0.13, 0.55) },
  select = { seconds = 0.07, gen = tone(980, 0.07, 0.40) },
  trampoline = { seconds = 0.18, gen = chirp(340, 900, 0.18, 0.50) },
  plate = { seconds = 0.25, gen = clank() },
  goal = { seconds = 1.10, gen = bell() },
  respawn = { seconds = 0.45, gen = chirp(700, 190, 0.45, 0.35) },
  ambient = { seconds = PERIOD, gen = ambient },
  -- Sonidos RPG de la demo técnica de Ruinas
  orb = { seconds = 0.18, gen = sfxOrb() },
  nova = { seconds = 0.42, gen = sfxNova() },
  beam = { seconds = 0.36, gen = sfxBeam() },
  dash = { seconds = 0.20, gen = sfxDash() },
  hit = { seconds = 0.12, gen = sfxImpact(240, 85, 0.55, 11.0, 0.55) },
  hurt = { seconds = 0.22, gen = sfxImpact(190, 58, 0.45, 7.5, 0.65) },
  crate = { seconds = 0.16, gen = sfxImpact(170, 62, 0.90, 12.0, 0.60) },
  pickup = { seconds = 0.22, gen = arpeggio({ 660, 990 }, 0.22, 0.48, 5.0) },
  chest = { seconds = 0.48, gen = arpeggio({ 523.25, 659.25, 783.99, 1046.5 }, 0.48, 0.52, 4.0) },
  shrine = { seconds = 0.85, gen = arpeggio({ 329.63, 493.88, 659.25 }, 0.85, 0.58, 3.0) },
  levelup = { seconds = 0.68, gen = arpeggio({ 523.25, 659.25, 783.99, 1046.5 }, 0.68, 0.58, 3.2) },
  boss_slam = { seconds = 0.48, gen = sfxImpact(105, 28, 0.65, 5.2, 0.78) },
}

for key, def in pairs(DEFS) do
  def.samples = math.floor(def.seconds * RATE)
end

-- Devuelve los datos sintetizados de un sonido (útil para pruebas y depuración).
function Audio.preview(key)
  local def = DEFS[key]
  if not def then return nil end
  return synth(def.samples, def.gen)
end

local function clamp(value, low, high)
  if value < low then return low elseif value > high then return high end
  return value
end

function Audio.new(opts)
  opts = opts or {}
  local sfxVol = clamp(opts.sfxVolume or 0.65, 0, 1)
  local musicVol = clamp(opts.musicVolume or 0.35, 0, 1)
  return setmetatable({
    enabled = opts.audio ~= false,
    volumes = {
      master = clamp(opts.masterVolume or 1.0, 0, 1),
      sfx = sfxVol,
      music = musicVol,
      ambient = clamp(opts.ambientVolume or 0.50, 0, 1),
    },
    muted = {},
    sources = {},
    musicOn = false,
    activeMusic = nil,
    crossfade = nil, -- { fromSource, toSource, timer, duration }
    available = true, -- Pasa a false si el dispositivo deja de responder.
  }, Audio)
end

function Audio:setBusVolume(bus, value)
  if self.volumes[bus] == nil then return end
  self.volumes[bus] = clamp(value or 0, 0, 1)
  if (bus == "master" or bus == "music") and self.activeMusic then
    pcall(function() self.activeMusic:setVolume(self:effectiveVolume("music", 1)) end)
  end
end

function Audio:getBusVolume(bus)
  return self.volumes[bus] or 0
end

function Audio:setBusMuted(bus, flag)
  self.muted[bus] = flag == true
  if (bus == "master" or bus == "music") and self.activeMusic then
    pcall(function() self.activeMusic:setVolume(self:effectiveVolume("music", 1)) end)
  end
end

function Audio:effectiveVolume(bus, localVolume)
  if not self.enabled or self.muted.master or self.muted[bus] then return 0 end
  local master = self.volumes.master or 1
  local busVol = self.volumes[bus] or 1
  local loc = (localVolume == nil) and 1 or clamp(localVolume, 0, 1)
  return clamp(master * busVol * loc, 0, 1)
end

-- Construye (y cachea) la fuente de un sonido bajo demanda.
local function ensureSource(self, key)
  local cached = self.sources[key]
  if cached then return cached end
  local def = DEFS[key]
  if not def then return nil end
  local data = synth(def.samples, def.gen)
  local ok, source = pcall(function() return evol.audio.newSource(data) end)
  if not ok or not source then
    self.available = false
    return nil
  end
  self.sources[key] = source
  return source
end

function Audio:playSfx(key, volume, pitchJitter)
  if not self.enabled then return false end
  local source = ensureSource(self, key)
  if not source or not self.available then return false end
  local vol = (volume ~= nil) and clamp((self.volumes.master or 1) * volume, 0, 1) or self:effectiveVolume("sfx", 1)
  if vol <= 0 then return false end
  -- Polifonía con clone() + ligera variación orgánica de tono para evitar sonido robótico
  local ok, played = pcall(function()
    local inst = source:isPlaying() and source:clone() or source
    inst:setVolume(vol)
    if inst.setPitch then
      local jitter = pitchJitter or 0.06
      inst:setPitch(1 + (math.random() * 2 - 1) * jitter)
    end
    return inst:play()
  end)
  local success = ok and played ~= false
  if not success then self.available = false end
  return success
end

-- Audio espacial 2D: atenúa volumen por distancia y aplica paneo estéreo izquierda/derecha
function Audio:playSpatial2D(key, x, y, listenerX, listenerY, maxDist, baseVolume)
  maxDist = math.max(1, maxDist or 520)
  local dx = (x or 0) - (listenerX or 0)
  local dy = (y or 0) - (listenerY or 0)
  local dist = math.sqrt(dx * dx + dy * dy)
  if dist >= maxDist then return false, 0, 0 end
  local att = (1 - dist / maxDist) ^ 1.6
  local pan = clamp(dx / (maxDist * 0.65), -1, 1)
  local vol = self:effectiveVolume("sfx", (baseVolume or 1) * att)
  if not self.enabled or vol <= 0.005 then return false, att, pan end
  local source = ensureSource(self, key)
  if not source or not self.available then return false, att, pan end
  local ok, played = pcall(function()
    local inst = source:isPlaying() and source:clone() or source
    inst:setVolume(vol)
    if inst.setPosition then pcall(inst.setPosition, inst, pan, 0, 0) end
    return inst:play()
  end)
  return (ok and played ~= false), att, pan
end

function Audio:startMusic()
  if not self.enabled or self.musicOn then return self.musicOn end
  local source = ensureSource(self, "ambient")
  if not source or not self.available then return false end
  source:setLooping(true)
  source:setVolume(self:effectiveVolume("music", 1))
  local ok, played = pcall(function() return source:play() end)
  local success = ok and played ~= false
  self.musicOn = success and true or false
  if success then self.activeMusic = source end
  if not success then self.available = false end
  return self.musicOn
end

-- Transición suave (crossfade) entre la pista musical actual y una nueva fuente o clave
function Audio:playMusicCrossfade(trackKeyOrSource, duration)
  local target = (type(trackKeyOrSource) == "string") and ensureSource(self, trackKeyOrSource) or trackKeyOrSource
  if not target then return false end
  duration = math.max(0.05, duration or 1.0)
  local prev = self.activeMusic
  if prev == target then return true end
  pcall(function()
    if target.setLooping then target:setLooping(true) end
    target:setVolume(0)
    if self.enabled then target:play() end
  end)
  self.crossfade = { fromSource = prev, toSource = target, timer = 0, duration = duration }
  self.activeMusic = target
  self.musicOn = true
  return true
end

function Audio:update(dt)
  local cf = self.crossfade
  if not cf then return end
  cf.timer = cf.timer + (dt or 0)
  local t = clamp(cf.timer / cf.duration, 0, 1)
  local maxVol = self:effectiveVolume("music", 1)
  if cf.fromSource then
    pcall(function() cf.fromSource:setVolume(maxVol * (1 - t)) end)
  end
  if cf.toSource then
    pcall(function() cf.toSource:setVolume(maxVol * t) end)
  end
  if t >= 1 then
    if cf.fromSource then pcall(function() cf.fromSource:stop() end) end
    self.crossfade = nil
  end
end

function Audio:stopMusic()
  local source = self.activeMusic or self.sources.ambient
  if source then pcall(function() source:stop() end) end
  if self.crossfade and self.crossfade.fromSource then
    pcall(function() self.crossfade.fromSource:stop() end)
  end
  self.crossfade = nil
  self.musicOn = false
end

function Audio:toggleMusic()
  if not self.enabled then return false end
  if self.musicOn then
    self:stopMusic()
  else
    self:startMusic()
  end
  return self.musicOn == true
end

function Audio:setSfxVolume(value)
  self:setBusVolume("sfx", value)
end

function Audio:setMusicVolume(value)
  self:setBusVolume("music", value)
end

return Audio
