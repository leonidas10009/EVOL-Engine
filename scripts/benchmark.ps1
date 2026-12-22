<#
.SYNOPSIS
  Ejecuta el benchmark de Lumen 2D y guarda el informe (.md o .json).
.DESCRIPTION
  Ejemplos (desde una sesión de PowerShell en la raíz del proyecto):
    .\scripts\benchmark.ps1
    .\scripts\benchmark.ps1 -Segundos 8 -Salida docs\benchmark.json
    .\scripts\benchmark.ps1 -Segundos 8 -Tamano 1920x1080 -Salida docs\benchmark_1080p.md
#>
param(
  [ValidateRange(1, 600)]
  [double]$Segundos = 8,
  [string]$Salida = "docs\benchmark.md",
  [string]$Tamano = "",
  [ValidateSet("0", "1")]
  [string]$Vsync = "0"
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

$loveArgs = @(".", "--benchmark", "--seconds=$Segundos", "--out=$Salida", "--vsync=$Vsync")
if ($Tamano) { $loveArgs += "--size=$Tamano" }

Push-Location $root
try {
  & $exe @loveArgs
  $code = $LASTEXITCODE
} finally {
  Pop-Location
}

if ($code -eq 0 -and (Test-Path -LiteralPath $Salida)) {
  Write-Host "Informe escrito en $Salida." -ForegroundColor Green
  exit 0
} else {
  Write-Host "El benchmark no pudo completarse (codigo $code)." -ForegroundColor Red
  exit 1
}
