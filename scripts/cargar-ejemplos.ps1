<#
.SYNOPSIS
  Crea reactivos de ejemplo a través de la API (con el cifrado normal de la aplicación).

.DESCRIPTION
  Requiere la API corriendo (.\scripts\iniciar-api.ps1). Entra como 'admin' para crear tres áreas
  (si no existen) y como 'capturista' para crear los reactivos EJ-001 a EJ-012.
  Es seguro repetirlo: lo que ya existe se omite.

  Con -Evaluar además lleva varios reactivos por el flujo, para poder armar evaluaciones (el Diseñador solo ve
  reactivos Evaluados): los asigna al usuario 'juez' y este concluye algunos. Queda así:
    EJ-001 a EJ-006  Evaluado (con puntuación y dificultad)
    EJ-007           En evaluación (el juez guardó un avance)
    EJ-008           Asignado (el juez aún no empieza)
    EJ-009 a EJ-012  Registrado

.EXAMPLE
  .\scripts\cargar-ejemplos.ps1
  .\scripts\cargar-ejemplos.ps1 -Evaluar
  .\scripts\cargar-ejemplos.ps1 -Url http://localhost:5235 -Password 'Cambiar-123!'
#>
param(
    [string]$Url = 'http://localhost:5235',
    [string]$Password = 'Cambiar-123!',
    [switch]$Evaluar
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Nueva-Sesion { New-Object Microsoft.PowerShell.Commands.WebRequestSession }

function Llamar($sesion, $metodo, $ruta, $cuerpo) {
    $a = @{ Uri = "$Url$ruta"; Method = $metodo; WebSession = $sesion; UseBasicParsing = $true }
    if ($null -ne $cuerpo) {
        $a.ContentType = 'application/json; charset=utf-8'
        $a.Body = [Text.Encoding]::UTF8.GetBytes(($cuerpo | ConvertTo-Json -Depth 8 -Compress))
    }
    try {
        $r = Invoke-WebRequest @a
        return @{ ok = $true; status = [int]$r.StatusCode; json = ($r.Content | ConvertFrom-Json -ErrorAction SilentlyContinue) }
    } catch {
        $texto = ''
        try { $texto = (New-Object IO.StreamReader($_.Exception.Response.GetResponseStream())).ReadToEnd() } catch {}
        return @{ ok = $false; status = [int]$_.Exception.Response.StatusCode; texto = $texto }
    }
}

# ---- Imágenes de ejemplo (PNG generados al vuelo, en Base64) ----
function Imagen-Base64([scriptblock]$dibujar, [int]$ancho = 240, [int]$alto = 160) {
    $bmp = New-Object System.Drawing.Bitmap $ancho, $alto
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::White)
    & $dibujar $g
    $g.Dispose()
    $ms = New-Object IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    [Convert]::ToBase64String($ms.ToArray())
}

$trianguloRectangulo = Imagen-Base64 {
    param($g)
    $lapiz = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(31, 56, 100)), 3
    $g.DrawPolygon($lapiz, @([System.Drawing.Point]::new(30, 130), [System.Drawing.Point]::new(190, 130), [System.Drawing.Point]::new(30, 40)))
    $g.DrawRectangle($lapiz, 30, 112, 18, 18)
    $f = New-Object System.Drawing.Font 'Arial', 12
    $g.DrawString('3 cm', $f, [System.Drawing.Brushes]::Black, 0, 75)
    $g.DrawString('4 cm', $f, [System.Drawing.Brushes]::Black, 95, 132)
    $g.DrawString('x', $f, [System.Drawing.Brushes]::Black, 115, 70)
}

function Figura([string]$forma) {
    Imagen-Base64 -ancho 120 -alto 120 -dibujar ({
        param($g)
        $pincel = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(79, 70, 229))
        switch ($forma) {
            'circulo'   { $g.FillEllipse($pincel, 20, 20, 80, 80) }
            'cuadrado'  { $g.FillRectangle($pincel, 20, 20, 80, 80) }
            'triangulo' { $g.FillPolygon($pincel, @([System.Drawing.Point]::new(60, 15), [System.Drawing.Point]::new(105, 100), [System.Drawing.Point]::new(15, 100))) }
            'rombo'     { $g.FillPolygon($pincel, @([System.Drawing.Point]::new(60, 10), [System.Drawing.Point]::new(110, 60), [System.Drawing.Point]::new(60, 110), [System.Drawing.Point]::new(10, 60))) }
        }
    }.GetNewClosure())
}

# ---- Sesiones ----
$admin = Nueva-Sesion
$capt = Nueva-Sesion
foreach ($par in @(@($admin, 'admin'), @($capt, 'capturista'))) {
    $r = Llamar $par[0] POST '/api/auth/login' @{ usuario = $par[1]; password = $Password }
    if (-not $r.ok) { throw "No se pudo iniciar sesión como '$($par[1])' (código $($r.status)). ¿Está corriendo la API y es correcta la contraseña?" }
}

# ---- Áreas ----
$areas = @{}
foreach ($a in @(@('MATE', 'Matemáticas'), @('ESP', 'Español'), @('CIEN', 'Ciencias naturales'))) {
    $r = Llamar $admin POST '/api/admin/areas' @{ clave = $a[0]; nombre = $a[1] }
    if ($r.ok) { Write-Host "Área creada: $($a[1])" }
}
foreach ($a in (Llamar $capt GET '/api/catalogos/areas' $null).json) { $areas[$a.nombre] = $a.areaId }

function Resp($texto, $correcta, $imagen = $null) { @{ texto = $texto; imagen = $imagen; esCorrecta = [bool]$correcta } }

# ---- Reactivos ----
$reactivos = @(
    @{ clave = 'EJ-001'; area = 'Matemáticas'; descripcion = '¿Cuál es el resultado de 15 × 4 - 10?'; resp = @((Resp '40' 0), (Resp '50' 1), (Resp '60' 0), (Resp '70' 0)) },
    @{ clave = 'EJ-002'; area = 'Matemáticas'; descripcion = 'En el triángulo rectángulo de la figura, los catetos miden 3 cm y 4 cm. ¿Cuánto mide la hipotenusa x?'; imagen = $trianguloRectangulo;
       resp = @((Resp '5 cm' 1), (Resp '6 cm' 0), (Resp '7 cm' 0), (Resp '12 cm' 0)) },
    @{ clave = 'EJ-003'; area = 'Matemáticas'; descripcion = 'Si una camisa cuesta $400 y tiene 25% de descuento, ¿cuánto se paga por ella?'; resp = @((Resp '$100' 0), (Resp '$300' 1), (Resp '$350' 0), (Resp '$375' 0)) },
    @{ clave = 'EJ-004'; area = 'Matemáticas'; descripcion = '¿Cuál de las siguientes figuras tiene exactamente tres lados?';
       resp = @((Resp 'Círculo' 0 (Figura 'circulo')), (Resp 'Cuadrado' 0 (Figura 'cuadrado')), (Resp 'Triángulo' 1 (Figura 'triangulo')), (Resp 'Rombo' 0 (Figura 'rombo'))) },
    @{ clave = 'EJ-005'; area = 'Español'; descripcion = '¿Cuál de las siguientes palabras está escrita correctamente?'; resp = @((Resp 'Exagerar' 1), (Resp 'Exajerar' 0), (Resp 'Exagerrar' 0), (Resp 'Ezagerar' 0)) },
    @{ clave = 'EJ-006'; area = 'Español'; descripcion = 'Seleccione la oración en la que la coma está bien empleada.';
       resp = @((Resp 'Ana, compró pan leche y huevos.' 0), (Resp 'Ana compró pan, leche y huevos.' 1), (Resp 'Ana compró, pan leche, y huevos.' 0)) },
    @{ clave = 'EJ-007'; area = 'Español'; descripcion = '"Sus ojos eran dos luceros." ¿Qué figura literaria se utiliza en esta frase?'; resp = @((Resp 'Metáfora' 1), (Resp 'Hipérbole' 0), (Resp 'Ironía' 0), (Resp 'Onomatopeya' 0)) },
    @{ clave = 'EJ-008'; area = 'Español'; descripcion = '¿Qué palabra es sinónimo de "efímero"?'; resp = @((Resp 'Duradero' 0), (Resp 'Pasajero' 1), (Resp 'Valioso' 0), (Resp 'Antiguo' 0)) },
    @{ clave = 'EJ-009'; area = 'Ciencias naturales'; descripcion = '¿Cuál es el gas que las plantas absorben del aire para realizar la fotosíntesis?'; resp = @((Resp 'Oxígeno' 0), (Resp 'Nitrógeno' 0), (Resp 'Dióxido de carbono' 1), (Resp 'Hidrógeno' 0)) },
    @{ clave = 'EJ-010'; area = 'Ciencias naturales'; descripcion = '¿A qué temperatura, en grados Celsius, hierve el agua al nivel del mar?'; resp = @((Resp '90 °C' 0), (Resp '100 °C' 1), (Resp '110 °C' 0), (Resp '120 °C' 0)) },
    @{ clave = 'EJ-011'; area = 'Ciencias naturales'; descripcion = 'Seleccione los dos planetas que pertenecen al grupo de los planetas gaseosos.';
       resp = @((Resp 'Júpiter' 1), (Resp 'Marte' 0), (Resp 'Saturno' 1), (Resp 'Mercurio' 0)) },
    @{ clave = 'EJ-012'; area = 'Ciencias naturales'; descripcion = '¿Cuál es la función principal de los glóbulos rojos en la sangre?';
       resp = @((Resp 'Combatir infecciones' 0), (Resp 'Transportar oxígeno' 1), (Resp 'Coagular la sangre' 0), (Resp 'Producir hormonas' 0)) }
)

$creados = 0; $omitidos = 0
foreach ($x in $reactivos) {
    $cuerpo = @{
        clave = $x.clave; areaId = $areas[$x.area]; descripcion = $x.descripcion
        imagen = $x.imagen; respuestas = $x.resp
    }
    $r = Llamar $capt POST '/api/reactivos' $cuerpo
    if ($r.ok) { $creados++; Write-Host "  creado  $($x.clave)  ($($x.area))" }
    elseif ($r.status -eq 409) { $omitidos++; Write-Host "  ya existe $($x.clave)" }
    else { Write-Host "  FALLÓ   $($x.clave): $($r.status) $($r.texto)" -ForegroundColor Red }
}
Write-Host "Listo: $creados creados, $omitidos ya existían." -ForegroundColor Cyan

# ---- Flujo de evaluación (opcional) ----
if ($Evaluar) {
    Write-Host 'Llevando reactivos por el flujo de evaluación…' -ForegroundColor Cyan
    $juez = Nueva-Sesion
    $r = Llamar $juez POST '/api/auth/login' @{ usuario = 'juez'; password = $Password }
    if (-not $r.ok) { throw "No se pudo iniciar sesión como 'juez' (código $($r.status))." }
    $juezId = $r.json.usuarioId

    # Ids de los reactivos EJ-001 a EJ-008 (el listado del administrador ve todos)
    $lista = (Llamar $admin GET '/api/reactivos?clave=EJ-&tamano=100' $null).json.items
    $ids = @{}
    foreach ($i in $lista) { $ids[$i.clave] = $i.reactivoId }
    $aEnviar = 1..8 | ForEach-Object { 'EJ-{0:D3}' -f $_ } | Where-Object { $ids.ContainsKey($_) } | ForEach-Object { $ids[$_] }

    $env = Llamar $admin POST '/api/asignaciones' @{ reactivoIds = @($aEnviar); juezIds = @($juezId); fechaLimite = $null }
    if ($env.ok) { Write-Host "  asignados al juez: $($env.json.exitosas) (con error o ya asignados: $($env.json.fallidas))" }
    else { Write-Host "  FALLÓ la asignación: $($env.status) $($env.texto)" -ForegroundColor Red }

    # Asignación de cada reactivo en la bandeja del juez
    $bandeja = (Llamar $juez GET '/api/juez/reactivos' $null).json
    $asig = @{}
    foreach ($b in $bandeja) { $asig[$b.clave] = $b.asignacionId }

    # clave, dificultad (1 a 5), puntuación (0 a 10)
    $notas = @(
        @('EJ-001', 3, 8.0), @('EJ-002', 4, 10.0), @('EJ-003', 3, 8.0),
        @('EJ-004', 2, 7.0), @('EJ-005', 2, 9.0), @('EJ-006', 5, 6.5)
    )
    foreach ($n in $notas) {
        if (-not $asig.ContainsKey($n[0])) { continue }
        $c = Llamar $juez POST "/api/juez/asignaciones/$($asig[$n[0]])/concluir" @{ gradoDificultadId = $n[1]; puntuacion = $n[2]; observacion = 'Reactivo de ejemplo.' }
        if ($c.ok) { Write-Host "  evaluado  $($n[0])  (dificultad $($n[1]), puntuación $($n[2]))" }
        elseif ($c.status -eq 409) { Write-Host "  ya estaba concluido $($n[0])" }
        else { Write-Host "  FALLÓ   $($n[0]): $($c.status) $($c.texto)" -ForegroundColor Red }
    }
    # EJ-007: solo un avance (queda En evaluación); EJ-008 queda Asignado
    if ($asig.ContainsKey('EJ-007')) {
        $g = Llamar $juez PUT "/api/juez/asignaciones/$($asig['EJ-007'])" @{ gradoDificultadId = 3; observacion = 'Avance sin concluir.' }
        if ($g.ok) { Write-Host '  EJ-007 con avance guardado (En evaluación)' }
    }
    Write-Host 'Listo: ya hay reactivos Evaluados para armar evaluaciones con el usuario "diseñador".' -ForegroundColor Cyan
}
