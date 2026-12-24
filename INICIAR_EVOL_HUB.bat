@echo off
setlocal
set "ROOT=%~dp0"
if exist "%ROOT%.venv-mcp\Scripts\pythonw.exe" (
  start "" "%ROOT%.venv-mcp\Scripts\pythonw.exe" "%ROOT%tools\evol_hub\evol_hub.py"
) else (
  start "" pythonw "%ROOT%tools\evol_hub\evol_hub.py"
)
exit /b 0
