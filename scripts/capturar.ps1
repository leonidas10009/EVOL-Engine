<#
.SYNOPSIS
  Guarda una captura PNG de Lumen 2D y sale.
.DESCRIPTION
  Ejemplos (desde una sesión de PowerShell en la raíz del proyecto):
    .\scripts\capturar.ps1
    .\scripts\capturar.ps1 -Vista normal -Hud 0 -Salida docs\capturas\lumen_normales.png
    .\scripts\capturar.ps1 -Vista luz -Tamano 1920x1080 -Tiempo 2
#>
param(
  [string]$Salida = "docs\capturas\lumen_final.png",
  [ValidateSet("final", "albedo", "normal", "luz", "emision", "0", "1", "2", "3", "4")]
  [string]$Vista = "final",
  [ValidateSet("0", "1")]
  [string]$Hud = "0",
  [ValidateRange(1, 600)]
  [int]$Frames = 10,
  [string]$Tamano = "",
  [double]$Tiempo = -1
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root "tools\love-11.5\love-11.5-win64\lovec.exe"
if (-not (Test-Path -LiteralPath $exe)) {
  Write-Error "No se encuentra lovec.exe en $exe"
  exit 1
}

if (-not [System.IO.Path]::IsPathRooted($Salida)) {
  $Salida = Join-Path $root $Salida
}
$Salida = [System.IO.Path]::GetFullPath($Salida)
$dir = Split-Path -Parent $Salida
if ($dir -and -not (Test-Path -LiteralPath $dir)) {
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
}

$loveArgs = @(".", "--screenshot=$Salida", "--frames=$Frames", "--view=$Vista", "--hud=$Hud")
if ($Tamano) { $loveArgs += "--size=$Tamano" }
if ($Tiempo -ge 0) { $loveArgs += "--time=$Tiempo" }

Push-Location $root
try {
  & $exe @loveArgs
  $code = $LASTEXITCODE
} finally {
  Pop-Location
}

if ($code -eq 0 -and (Test-Path -LiteralPath $Salida)) {
  $size = (Get-Item -LiteralPath $Salida).Length
  Write-Host "Captura guardada en $Salida ($size bytes)." -ForegroundColor Green
  exit 0
} else {
  Write-Host "No se pudo guardar la captura (codigo $code)." -ForegroundColor Red
  exit 1
}
