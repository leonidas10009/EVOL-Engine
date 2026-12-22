<#
.SYNOPSIS
  Ejecuta las pruebas automatizadas de Lumen 2D (lovec.exe . --test).
.DESCRIPTION
  Devuelve el código de salida de las pruebas (0 = todas correctas).
  Ejemplos (desde una sesion de PowerShell en la raiz del proyecto):
    .\scripts\probar.ps1
    .\scripts\probar.ps1 --verbose
  Con el interprete de otro directorio:
    powershell -ExecutionPolicy Bypass -File scripts\probar.ps1
#>
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Rest
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root "tools\love-11.5\love-11.5-win64\lovec.exe"
if (-not (Test-Path -LiteralPath $exe)) {
  Write-Error "No se encuentra lovec.exe en $exe"
  exit 1
}

$loveArgs = @(".", "--test")
if ($Rest) { $loveArgs += $Rest }

Push-Location $root
try {
  & $exe @loveArgs
  $code = $LASTEXITCODE
} finally {
  Pop-Location
}

if ($code -eq 0) {
  Write-Host "Pruebas superadas." -ForegroundColor Green
} else {
  Write-Host "Pruebas fallidas (codigo $code)." -ForegroundColor Red
}
exit $code
