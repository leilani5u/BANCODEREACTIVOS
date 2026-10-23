<#
  Prueba de concurrencia (RN-10, CA-09): dos sesiones seleccionan el MISMO
  reactivo en DOS evaluaciones distintas al mismo tiempo. Debe ganar una y la
  otra recibir el error 50033; el contador debe quedar en 1.
  Requisito: haber ejecutado el script 008 (deja el reactivo 'RC' y las
  evaluaciones 'EX-C1' y 'EX-C2'). No es reejecutable sobre los mismos datos.
  Uso: .\010_prueba_concurrencia.ps1 [-Servidor "(localdb)\MSSQLLocalDB"]
#>
param([string]$Servidor = "(localdb)\MSSQLLocalDB", [int]$Rondas = 1)

function Consulta($sql) {
    (sqlcmd -S $Servidor -E -d BancoReactivos -h -1 -W -b -Q "SET NOCOUNT ON; $sql").Trim()
}

$rc  = Consulta "SELECT ReactivoId FROM bdr.Reactivo WHERE Clave = N'RC'"
$c1  = Consulta "SELECT ExamenId FROM bdr.Examen WHERE Clave = N'EX-C1'"
$c2  = Consulta "SELECT ExamenId FROM bdr.Examen WHERE Clave = N'EX-C2'"
$dis = Consulta "SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'dis1'"
if (-not ($rc -and $c1 -and $c2 -and $dis)) { throw "Faltan datos: ejecute primero el script 008." }

$hora = (Get-Date).AddSeconds(8).ToString("HH:mm:ss")
$trabajo = {
    param($srv, $examen, $reactivo, $usuario, $hora)
    sqlcmd -S $srv -E -d BancoReactivos -h -1 -W -Q "SET NOCOUNT ON; WAITFOR TIME '$hora'; EXEC bdr.usp_AgregarReactivoExamen @ExamenId=$examen, @ReactivoId=$reactivo, @UsuarioId=$usuario; PRINT 'EXITO';" 2>&1 | Out-String
}
$j1 = Start-Job $trabajo -ArgumentList $Servidor, $c1, $rc, $dis, $hora
$j2 = Start-Job $trabajo -ArgumentList $Servidor, $c2, $rc, $dis, $hora
$r1 = $j1, $j2 | Wait-Job | Receive-Job
$r1 | ForEach-Object { "--- sesion ---"; $_.Trim() }

$exitos  = @($r1 | Where-Object { $_ -match 'EXITO' }).Count
$rechazo = @($r1 | Where-Object { $_ -match '50033' }).Count
$interb  = @($r1 | Where-Object { $_ -match '1205' }).Count
$vigente = Consulta "SELECT COUNT(*) FROM bdr.ExamenReactivo er JOIN bdr.Examen e ON e.ExamenId = er.ExamenId WHERE er.ReactivoId = $rc AND e.EstatusExamenId <> 4"
$veces   = Consulta "SELECT VecesUtilizado FROM bdr.Reactivo WHERE ReactivoId = $rc"

"`nExitos: $exitos | Rechazos 50033: $rechazo | Interbloqueos: $interb | En evaluaciones vigentes: $vigente | VecesUtilizado: $veces"
if ($exitos -eq 1 -and $rechazo -eq 1 -and $interb -eq 0 -and $vigente -eq 1 -and $veces -eq 1) { "RESULTADO: OK" } else { "RESULTADO: FALLA"; exit 1 }
