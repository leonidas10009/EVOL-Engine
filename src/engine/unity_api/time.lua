-- EVOL Engine Unity-like API: Time
-- Control temporal centralizado con timeScale, deltaTime acotado, unscaledDeltaTime y fixedDeltaTime.

local Time = {
  deltaTime = 0,
  unscaledDeltaTime = 0,
  fixedDeltaTime = 1 / 60,
  maximumDeltaTime = 0.05,
  time = 0,
  unscaledTime = 0,
  timeScale = 1.0,
  frameCount = 0,
}

function Time.reset()
  Time.deltaTime = 0
  Time.unscaledDeltaTime = 0
  Time.fixedDeltaTime = 1 / 60
  Time.time = 0
  Time.unscaledTime = 0
  Time.timeScale = 1.0
  Time.frameCount = 0
end

function Time.step(rawDt)
  rawDt = rawDt or 0
  if rawDt < 0 then rawDt = 0 end
  local clamped = math.min(rawDt, Time.maximumDeltaTime)
  local scale = math.max(0, Time.timeScale)
  Time.unscaledDeltaTime = clamped
  Time.deltaTime = clamped * scale
  Time.unscaledTime = Time.unscaledTime + clamped
  Time.time = Time.time + Time.deltaTime
  Time.frameCount = Time.frameCount + 1
  return Time.deltaTime
end

return Time
