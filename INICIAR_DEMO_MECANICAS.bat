@echo off
title EVOL Engine - Demo de Sistemas Interactivos y Mecanicas 2D
cd /d "%~dp0"
if exist "tools\love-11.5\love-11.5-win64\love.exe" (
    start "" "tools\love-11.5\love-11.5-win64\love.exe" . --mechanics
) else (
    echo No se encontro tools\love-11.5\love-11.5-win64\love.exe
    pause
)
