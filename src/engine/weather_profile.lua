local Profile = {}

Profile.order = { "hojas", "niebla", "nieve", "lluvia", "noche", "luciernagas", "rayo" }
Profile.parameters = {
  hojas = { "cantidad", 0, 100 }, niebla = { "cantidad", 0, 40 },
  nieve = { "cantidad", 0, 350 }, lluvia = { "cantidad", 0, 450 },
  noche = { "oscuridad", 0, 1 }, luciernagas = { "cantidad", 0, 60 },
  rayo = { "destello", 0, 0.1 },
}

function Profile.parse(line, profile)
  local name, value = line:match("^weather,(%a+),([^,]+)$")
  local parameter = Profile.parameters[name]
  value = tonumber(value)
  if name == "wind" then
    assert(value and math.abs(value) <= 200 and not profile.wind, "Invalid or duplicate weather wind")
    profile.wind = value
  elseif name == "clear" then
    assert(value == 1 and not next(profile), "weather,clear,1 must come before other weather rows")
    profile.clear = true
  else
    assert(parameter and value and value >= parameter[2] and value <= parameter[3]
      and not profile[name], "Invalid or duplicate weather effect")
    assert(parameter[1] ~= "cantidad" or value % 1 == 0, "Weather particle count must be an integer")
    profile[name] = value
  end
end

return Profile
