<#
.SYNOPSIS
  Ejecuta la demo interactiva de Lumen 2D.
.DESCRIPTION
  Lanza love.exe con la carpeta del proyecto, espera a que se cierre la ventana
  y devuelve su codigo de salida. Los argumentos extra se reenvian tal cual.
  Ejemplos (desde una sesion de PowerShell en la raiz del proyecto):
    .\scripts\ejecutar.ps1
    .\scripts\ejecutar.ps1 --view=luz
  Si la política de ejecución bloquea los scripts:
    powershell -ExecutionPolicy Bypass -File scripts\ejecutar.ps1
#>
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Rest
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root "tools\love-11.5\love-11.5-win64\love.exe"
if (-not (Test-Path -LiteralPath $exe)) {
  Write-Error "No se encuentra el ejecutable de LOVE en $exe"
  exit 1
}

$loveArgs = @(".")
if ($Rest) { $loveArgs += $Rest }
# Start-Process une los argumentos con espacios: entrecomillar los que los tengan.
$quoted = @()
foreach ($a in $loveArgs) {
  if ($a -match '\s') { $quoted += ('"' + $a + '"') } else { $quoted += $a }
}

$proc = Start-Process -FilePath $exe -ArgumentList $quoted -WorkingDirectory $root -Wait -PassThru
exit $proc.ExitCode
