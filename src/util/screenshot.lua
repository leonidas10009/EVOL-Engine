local Screenshot = {}

function Screenshot.capture(path, onDone)
  love.graphics.captureScreenshot(function(imageData)
    local ok, filedata = pcall(imageData.encode, imageData, "png")
    if not ok or not filedata then
      print("ERROR_CAPTURA no se pudo codificar el PNG: " .. tostring(filedata))
      if onDone then onDone(false) end
      return
    end
    local f, err = io.open(path, "wb")
    if not f then
      print("ERROR_CAPTURA no se pudo abrir " .. tostring(path) .. ": " .. tostring(err))
      if onDone then onDone(false) end
      return
    end
    local written, writeError = f:write(filedata:getString())
    local closed, closeError = f:close()
    if not written or not closed then
      print("ERROR_CAPTURA " .. tostring(writeError or closeError))
      if onDone then onDone(false) end
      return
    end
    print("CAPTURA_OK " .. path)
    if onDone then onDone(true) end
  end)
end

return Screenshot
