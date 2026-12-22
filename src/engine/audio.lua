-- Sistema de audio para Lumen 2D: sonidos generados proceduralmente y reproducción segura.
--
-- Los efectos y la música ambiental se sintetizan en tiempo de ejecución con
-- love.sound.newSoundData, sin depender de archivos externos ni assets. Cada
-- llamada a love.audio está protegida con pcall: si el dispositivo falla o no
-- existe, el motor sigue funcionando en modo silencioso sin lanzar errores.
local Audio = {}
Audio.__index = Audio

local RATE = 44100 -- Velocidad por defecto de love.sound.newSoundData (ver código fuente LÖVE).

-- Crea un búfer vacío listo para rellenarse muestra a muestra.
local function newBuffer(sampleCount)
  return love.sound.newSoundData(sampleCount, RATE, 16, 1)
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

local DEFS = {
  jump = { seconds = 0.13, gen = chirp(520, 1500, 0.13, 0.55) },
  select = { seconds = 0.07, gen = tone(980, 0.07, 0.40) },
  trampoline = { seconds = 0.18, gen = chirp(340, 900, 0.18, 0.50) },
  plate = { seconds = 0.25, gen = clank() },
  goal = { seconds = 1.10, gen = bell() },
  respawn = { seconds = 0.45, gen = chirp(700, 190, 0.45, 0.35) },
  ambient = { seconds = PERIOD, gen = ambient },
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
  return setmetatable({
    enabled = opts.audio ~= false,
    volumes = {
      sfx = clamp(opts.sfxVolume or 0.65, 0, 1),
      music = clamp(opts.musicVolume or 0.35, 0, 1),
    },
    sources = {},
    musicOn = false,
    available = true, -- Pasa a false si el dispositivo deja de responder.
  }, Audio)
end

-- Construye (y cachea) la fuente de un sonido bajo demanda.
local function ensureSource(self, key)
  local cached = self.sources[key]
  if cached then return cached end
  local def = DEFS[key]
  if not def then return nil end
  local data = synth(def.samples, def.gen)
  local ok, source = pcall(function() return love.audio.newSource(data) end)
  if not ok or not source then
    self.available = false
    return nil
  end
  self.sources[key] = source
  return source
end

function Audio:playSfx(key, volume)
  if not self.enabled then return false end
  local source = ensureSource(self, key)
  if not source or not self.available then return false end
  source:setVolume(volume or self.volumes.sfx)
  local ok, played = pcall(function() return source:play() end)
  local success = ok and played ~= false
  if not success then self.available = false end
  return success
end

function Audio:startMusic()
  if not self.enabled or self.musicOn then return self.musicOn end
  local source = ensureSource(self, "ambient")
  if not source or not self.available then return false end
  source:setLooping(true)
  source:setVolume(self.volumes.music)
  local ok, played = pcall(function() return source:play() end)
  local success = ok and played ~= false
  self.musicOn = success and true or false
  if not success then self.available = false end
  return self.musicOn
end

function Audio:stopMusic()
  local source = self.sources.ambient
  if source then pcall(function() source:stop() end) end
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
  self.volumes.sfx = clamp(value or 0, 0, 1)
end

function Audio:setMusicVolume(value)
  self.volumes.music = clamp(value or 0, 0, 1)
end

return Audio
