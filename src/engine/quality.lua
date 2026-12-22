local Quality = {}
Quality.names = { "baja", "media", "alta" }
Quality.profiles = {
  baja = { particles = 96, particleRate = 0.45, radiance = { 128, 96 } },
  media = { particles = 160, particleRate = 0.7, radiance = { 160, 96 } },
  alta = { particles = 256, particleRate = 1, radiance = { 192, 128 } },
}

function Quality.next(name)
  for index, key in ipairs(Quality.names) do
    if key == name then return Quality.names[index % #Quality.names + 1] end
  end
  return "alta"
end

return Quality
