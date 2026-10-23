<#
.SYNOPSIS
  Arranca la API en http://localhost:5235 contra la base de pruebas (por omisión) o la de trabajo.

.EXAMPLE
  .\scripts\iniciar-api.ps1            # base de pruebas: BancoReactivos_Test
  .\scripts\iniciar-api.ps1 -Trabajo   # base de trabajo: BancoReactivos
#>
param([switch]$Trabajo)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$base = if ($Trabajo) { 'BancoReactivos' } else { 'BancoReactivos_Test' }

sqllocaldb start MSSQLLocalDB | Out-Null
$existe = sqlcmd -S "(localdb)\MSSQLLocalDB" -E -C -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$base'"
if ([int]($existe | Select-Object -First 1) -eq 0) {
    throw "La base '$base' no existe. Créela con los scripts de database/ (vea el README)."
}

if (Get-NetTCPConnection -LocalPort 5235 -State Listen -ErrorAction SilentlyContinue) {
    throw 'El puerto 5235 ya está en uso: la API probablemente ya está corriendo.'
}

$env:ConnectionStrings__BancoReactivos = "Server=(localdb)\MSSQLLocalDB;Database=$base;Trusted_Connection=True;TrustServerCertificate=True"
Write-Host "Base de datos: $base" -ForegroundColor Cyan
Write-Host 'Cuando vea "Now listening on: http://localhost:5235" abra http://localhost:5235 (o recargue localhost:5173).' -ForegroundColor Cyan
dotnet run --project src\BancoReactivos.Api --launch-profile http
