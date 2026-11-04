<#
.SYNOPSIS
  Arranca la API en http://localhost:5235 contra la base de pruebas (por omisión), la de trabajo o la de DELFIN.

.EXAMPLE
  .\scripts\iniciar-api.ps1            # base de pruebas: BancoReactivos_Test (LocalDB)
  .\scripts\iniciar-api.ps1 -Trabajo   # base de trabajo: BancoReactivos (LocalDB)
  .\scripts\iniciar-api.ps1 -Rima      # ReactivosRIMA en DELFIN.seg.guanajuato.gob.mx

  Con -Rima la conexión va cifrada (Encrypt=True, certificado verificado) y se usa autenticación de Windows,
  o la de SQL Server si define SBR_SQL_USER (la contraseña sale de SBR_SQL_PWD o se pide por consola, sin eco).
  Si el certificado de DELFIN no es de una CA que este equipo confíe, agregue -ConfiarCertificado.
  Nunca escriba usuarios ni contraseñas en este archivo ni en appsettings*.json (se versionan).
  Con -Rima NO se siembran usuarios de desarrollo en la base compartida.
#>
param([switch]$Trabajo, [switch]$Rima, [switch]$ConfiarCertificado)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

if (Get-NetTCPConnection -LocalPort 5235 -State Listen -ErrorAction SilentlyContinue) {
    throw 'El puerto 5235 ya está en uso: la API probablemente ya está corriendo.'
}

if ($Rima) {
    $base = 'ReactivosRIMA'
    $servidor = 'DELFIN.seg.guanajuato.gob.mx'
    $confiar = if ($ConfiarCertificado) { 'True' } else { 'False' }
    $cadena = "Server=$servidor;Database=$base;Encrypt=True;TrustServerCertificate=$confiar;Application Name=BancoReactivos"
    if ($env:SBR_SQL_USER) {
        $usuarioSql = $env:SBR_SQL_USER.Trim()
        $clave = $env:SBR_SQL_PWD
        if ($clave) { Write-Host 'Aviso: se usa la contraseña de la variable SBR_SQL_PWD (para que se pregunte, ejecute: Remove-Item Env:SBR_SQL_PWD).' -ForegroundColor Yellow }
        else {
            $seguro = Read-Host "Contraseña de $usuarioSql en $servidor" -AsSecureString
            $clave = [System.Net.NetworkCredential]::new('', $seguro).Password
        }
        # Se escapa con comillas por si la contraseña contiene ; o comillas
        $cadena += ";User Id=$usuarioSql;Password=`"$($clave.Replace('"', '""'))`""

        # Se prueba el acceso antes de arrancar la API, para fallar aquí con un mensaje claro
        $env:SQLCMDPASSWORD = $clave
        $argsSql = @('-S', $servidor, '-d', $base, '-U', $usuarioSql, '-N', '-l', '15', '-b', '-h', '-1', '-W', '-Q', 'SET NOCOUNT ON; SELECT DB_NAME()')
        if ($ConfiarCertificado) { $argsSql += '-C' }
        $ErrorActionPreference = 'Continue'
        $prueba = sqlcmd @argsSql 2>&1 | ForEach-Object { "$_" }
        $codigo = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        $env:SQLCMDPASSWORD = $null
        if ($codigo -ne 0) {
            throw "No se pudo entrar a $base en $servidor como '$usuarioSql' (contraseña de $($clave.Length) caracteres): $($prueba -join ' ')"
        }
        Write-Host "Acceso verificado: $usuarioSql en $servidor, base $(($prueba | Select-Object -First 1))." -ForegroundColor Green
    }
    else { $cadena += ';Integrated Security=True' }
    # Base compartida: nada de usuarios de desarrollo con contraseña conocida
    $env:Desarrollo__SembrarUsuarios = 'false'
}
else {
    $base = if ($Trabajo) { 'BancoReactivos' } else { 'BancoReactivos_Test' }

    sqllocaldb start MSSQLLocalDB | Out-Null
    $existe = sqlcmd -S "(localdb)\MSSQLLocalDB" -E -C -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$base'"
    if ([int]($existe | Select-Object -First 1) -eq 0) {
        throw "La base '$base' no existe. Créela con los scripts de database/ (vea el README)."
    }
    $cadena = "Server=(localdb)\MSSQLLocalDB;Database=$base;Trusted_Connection=True;TrustServerCertificate=True"
}

$env:ConnectionStrings__BancoReactivos = $cadena
Write-Host "Base de datos: $base" -ForegroundColor Cyan
Write-Host 'Cuando vea "Now listening on: http://localhost:5235" abra http://localhost:5235 (o recargue localhost:5173).' -ForegroundColor Cyan
dotnet run --project src\BancoReactivos.Api --launch-profile http
