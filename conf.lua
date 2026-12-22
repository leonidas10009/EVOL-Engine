function love.conf(t)
  t.identity = "lumen2d"
  t.version = "11.5"
  t.console = false
  t.accelerometerjoystick = false
  t.modules.joystick = false
  t.modules.physics = true
  t.modules.touch = false
  t.modules.video = false
  t.modules.audio = true

  t.window.title = "EVOL Engine — Motor de iluminación diferida"
  t.window.icon = "assets/branding/evol-engine-icon.png"
  t.window.width = 1280
  t.window.height = 720
  t.window.minwidth = 960
  t.window.minheight = 540
  t.window.resizable = true
  t.window.vsync = 1
  t.window.highdpi = false
  t.window.centered = true
  t.window.gammacorrect = false
end
