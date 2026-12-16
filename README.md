# Banco de Reactivos (SBR)

API en .NET 10 (ASP.NET Core, minimal APIs) sobre SQL Server para administrar un banco de reactivos de examen:
captura, evaluación por jueces, armado de exámenes y auditoría. El contenido de los reactivos se guarda cifrado.

## Estructura

| Ruta | Contenido |
|---|---|
| `src/BancoReactivos.Api` | API: módulos Reactivos, Evaluacion, Examenes, Seguridad, Auditoria, Administracion |
| `src/BancoReactivos.Cifrado` | Cifrado de sobre (AES-256-GCM + HMAC) con llaves locales o Azure Key Vault |
| `web/` | Front (React + TypeScript + Vite); compila hacia `src/BancoReactivos.Api/wwwroot` |
| `database/` | Scripts SQL numerados |
| `tests/` | Pruebas xUnit (`Api.Tests` e `Cifrado.Tests`) |

## Roles

| Rol | Puede |
|---|---|
| `ADMIN` | Gestionar usuarios, catálogos y llaves; consultar todo; asignar jueces |
| `CAPT` (Capturista) | Crear, editar y dar de baja sus propios reactivos |
| `JUEZ` | Evaluar los reactivos que se le asignan |
| `DISEÑADOR` | Crear exámenes y seleccionar reactivos ya evaluados |

## Requisitos

- .NET SDK 10
- SQL Server 2019 o superior. En desarrollo basta **LocalDB** (`(localdb)\MSSQLLocalDB`), que viene con Visual Studio o con SQL Server Express.
- `sqlcmd` para aplicar los scripts (opcional si usa SSMS o Azure Data Studio).

## Puesta en marcha (desarrollo)

### 1. Crear la base de datos

Ejecute los scripts en este orden (el `010` es un script de PowerShell de pruebas de concurrencia; los demás son idempotentes). El `015` debe ir después del `005`, porque redefine `usp_AsignarReactivo`: si vuelve a aplicar el `005` sin el `015`, la API falla al asignar reactivos a jueces.

```
001_base_datos_esquema.sql
002_tablas.sql
003_indices_catalogos.sql
004_funciones_triggers.sql
005_vistas_procedimientos.sql
007_complementos.sql
011_procedimientos_examen.sql
012_indices_bitacora.sql
013_administracion.sql
015_indicaciones_asignacion.sql
016_acentos_catalogos.sql
017_argumentacion_dificultad.sql
018_dificultad_letras.sql          (dificultad F, M, D; los grados viejos quedan como histórico)
019_dimensiones_academicas.sql     (grado, campo formativo, contenido y PDA)
020_contenidos_ejemplo.sql         (SOLO DESARROLLO: contenidos y PDA de ejemplo, no oficiales)
021_diagnostico_pilotaje.sql       (diagnóstico de pilotaje: tablas, reglas PSICO_* y vistas)
022_diagnostico_ejemplo.sql        (SOLO DESARROLLO: diagnóstico de prueba de 6.º prim y 2.º sec)
023_carta_confidencialidad.sql     (carta de confidencialidad: versiones y aceptaciones; texto inicial en BORRADOR)
024_asistente_ia.sql               (asistente de IA: parámetros IA_HABILITADA e IA_LIMITE_DIARIO)
025_linaje_reactivos.sql           (linaje: origen de variantes, versiones cifradas y parámetro IA_JUEZ_HABILITADA)
026_revision_par_etapas.sql        (revisión par, estatus Revisado/Piloteado/Validado/No validado y etapas Ensamble 0 → Pilotaje → Jueceo → Ensamble 1)
027_avisos.sql                     (avisos dentro del sistema: al revisor par cuando se le asigna o cancela, al elaborador cuando su reactivo se aprueba o se devuelve, y al ADMIN cuando se corrige un devuelto y cuántos faltan por enviar a revisión par)
028_conflicto_juez.sql             (un juez no puede juecear un instrumento en el que elaboró o revisó como par algún reactivo)
029_varios_roles.sql               (un usuario puede tener varios roles: rol principal más roles adicionales; nombres: Elaborador crea reactivos, Diseñador de evaluaciones crea evaluaciones)
```

Con `sqlcmd`, desde la raíz del repositorio (PowerShell):

```powershell
$srv = "(localdb)\MSSQLLocalDB"
sqllocaldb start MSSQLLocalDB
foreach ($f in "001_base_datos_esquema","002_tablas","003_indices_catalogos","004_funciones_triggers","005_vistas_procedimientos","007_complementos","011_procedimientos_examen","012_indices_bitacora","013_administracion","015_indicaciones_asignacion","016_acentos_catalogos","017_argumentacion_dificultad","018_dificultad_letras","019_dimensiones_academicas","020_contenidos_ejemplo","021_diagnostico_pilotaje","022_diagnostico_ejemplo","023_carta_confidencialidad","024_asistente_ia","025_linaje_reactivos","026_revision_par_etapas","027_avisos","028_conflicto_juez","029_varios_roles") {
    sqlcmd -S $srv -E -C -b -f 65001 -i "database\$f.sql"
}
```

**Use siempre `-f 65001`.** Los scripts están en UTF-8; sin esa opción `sqlcmd` lee mal las letras acentuadas y la `Ñ` de `DISEÑADOR` queda como `DISEÃ‘ADOR`. La clave del rol no coincide con la de la API y no se puede crear el usuario `diseñador` ni los exámenes.

El `014_cuenta_aplicacion.sql` es solo para producción (cuenta con permisos mínimos, ver `docs/operacion.md`). Los scripts `006`, `008` y `009` son pruebas de la base de datos. Úselos solo en una base de pruebas vacía, nunca en la de trabajo.

### 2. Ejecutar la API

```powershell
dotnet run --project src\BancoReactivos.Api --launch-profile http
```

Queda en `http://localhost:5235`. La configuración de desarrollo está en `src/BancoReactivos.Api/appsettings.Development.json`:

- Cadena de conexión a LocalDB (cámbiela si usa otra instancia).
- Cifrado con proveedor `Local`: genera las llaves en `.llaves-dev/` la primera vez. No suba esa carpeta al repositorio.
  **Al mover o clonar el proyecto, copie `src\BancoReactivos.Api\.llaves-dev\`** junto con la base: no está en Git y sin ella los reactivos ya cifrados no se pueden abrir («El contenido almacenado no superó la verificación de integridad»). Si faltan las llaves y la base ya tiene reactivos, la API no arranca y lo indica, en lugar de generar llaves nuevas; con la base vacía las genera como siempre.
- `Desarrollo:SembrarUsuarios`: si la tabla de usuarios está vacía, crea `admin`, `capturista`, `juez` y `diseñador` con la contraseña `Cambiar-123!` y registra la llave de cifrado.

#### Conectar a ReactivosRIMA (DELFIN.seg.guanajuato.gob.mx)

```powershell
$env:SBR_SQL_USER = 'usuario_sql'      # la contraseña se pide por consola (o SBR_SQL_PWD)
.\scripts\iniciar-api.ps1 -Rima          # agregue -ConfiarCertificado solo si el certificado del servidor no es verificable
```

La cadena se arma en memoria y se pasa por variable de entorno del proceso: no se guarda en ningún archivo. Va cifrada (`Encrypt=True`), no siembra usuarios de desarrollo y no debe versionarse ninguna credencial (`.gitignore` ya excluye `appsettings.Local.json`, `secrets.json` y `.env*`). Para producción use una cuenta SQL con permisos mínimos sobre el esquema `dbo` (no `sa` ni db_owner) y guarde la cadena en el almacén de secretos del servidor.

**Actualizar la base de DELFIN.** Los scripts numerados (`025_…`, `026_…`) empiezan con `USE BancoReactivos;`, el nombre de la base local: no los ejecute tal cual en DELFIN. Primero vea qué falta con `scripts\faltantes-rima.sql` (solo lee: lista, por script, los objetos que no existen). Si lo único que falta es del 025 en adelante, ejecute `database\rima_actualizar_025_029.sql`, que ya trae `USE ReactivosRIMA;` y se puede volver a correr si una ejecución anterior se detuvo a medias:

```powershell
sqlcmd -S DELFIN.seg.guanajuato.gob.mx -d ReactivosRIMA -U usuario_sql -I -f 65001 -W -i scripts\faltantes-rima.sql
sqlcmd -S DELFIN.seg.guanajuato.gob.mx -d ReactivosRIMA -U usuario_sql -I -f 65001 -b -i database\rima_actualizar_025_029.sql
```

### 3. Front

Requiere Node.js 20 o superior. La API sirve el front compilado desde `wwwroot`, de modo que navegador y API comparten origen (la cookie es `SameSite=Strict`).

```powershell
cd web
npm install
npm run build        # genera src\BancoReactivos.Api\wwwroot
cd ..
dotnet run --project src\BancoReactivos.Api --launch-profile http
```

Abra `http://localhost:5235`. Para desarrollar con recarga en vivo, deje la API corriendo y ejecute `npm run dev` en `web/` (abre `http://localhost:5173`, que reenvía `/api` a la API).

El menú depende del rol; la autorización real la hace siempre la API.

**Encabezado, pie y tema.** Todas las pantallas llevan el encabezado y el pie de la Secretaría de Educación de Guanajuato. En el icono de persona (arriba a la derecha) se elige el tema: Claro, Oscuro o Sistema (sigue al sistema operativo); la elección se recuerda en el navegador.

- **Logo:** `web/public/logo-educacion.png`, el PNG oficial de la Secretaría (`https://segcdn.blob.core.windows.net/imagenes/SIIEG/Iconos/seg-logo-icon.png`, 316 × 100 px, fondo transparente). Está copiado en el proyecto para no depender de la red externa; para actualizarlo, descargue el archivo y sustituya ese nombre.
- **Aviso de Privacidad:** el pie enlaza a `https://www.seg.guanajuato.gob.mx/SitePages/Aviso_privacidad.aspx`. Para usar otra dirección, cree `web/.env` con `VITE_AVISO_PRIVACIDAD_URL=https://…` y vuelva a ejecutar `npm run build`.
- **Colores:** el tema claro usa la paleta institucional de la Secretaría (tokens Material 3: azul `#005CBB`, contenedores `#D7E3FF` y `#DAE2F9`, texto `#1A1B1F`/`#44474E`, bordes `#C4C6D0`, error `#BA1A1A`); el encabezado y el pie conservan los colores de la plantilla de la Secretaría. Todos los colores están como variables al principio de `web/src/index.css` (claro, oscuro y "sistema").
- **Tipografía:** los títulos usan Vollkorn (la serifa del sitio de la Secretaría), incluida en `web/public/fonts/` con su licencia (SIL OFL) para no depender de internet; el texto usa Helvetica/Arial.
- **Año del pie:** se toma del reloj del navegador.
- Después de `npm run build`, la API debe reiniciarse para que sirva los archivos nuevos.

### 4. Probar

Verificar que la API y el cifrado responden:

```powershell
curl http://localhost:5235/health
curl http://localhost:5235/health/cifrado     # solo en Desarrollo
```

Iniciar sesión (la cookie `sbr.sesion` se guarda en `cookies.txt`). Los usuarios sembrados tienen contraseña temporal, así que primero hay que cambiarla:

```powershell
curl -c cookies.txt -b cookies.txt -H "Content-Type: application/json" `
  -d '{\"usuario\":\"capturista\",\"password\":\"Cambiar-123!\"}' http://localhost:5235/api/auth/login

curl -c cookies.txt -b cookies.txt -H "Content-Type: application/json" `
  -d '{\"actual\":\"Cambiar-123!\",\"nueva\":\"UnaClave-Nueva-2026!\"}' http://localhost:5235/api/auth/cambiar-password

curl -b cookies.txt http://localhost:5235/api/auth/yo
```

Los nombres exactos de los campos están en `src/BancoReactivos.Api/Seguridad/`.

### 5. Pruebas automatizadas

```powershell
$env:SBR_TEST_CONNECTION = "Server=(localdb)\MSSQLLocalDB;Database=BancoReactivos_Test;Trusted_Connection=True;TrustServerCertificate=True"
dotnet test BancoReactivos.slnx
```

Las pruebas de integración usan la base que indique `SBR_TEST_CONNECTION` y le insertan datos (usuarios `it_*`). Sin esa variable se omiten. Use una base de pruebas aparte, creada con los scripts 001 a 013, y no la de trabajo.

## Endpoints principales

| Grupo | Ruta base |
|---|---|
| Autenticación | `/api/auth` (`login`, `logout`, `yo`, `cambiar-password`) |
| Reactivos | `/api/reactivos` (alta, consulta, edición, `baja`, `disponibles`, `utilizados`) |
| Evaluación | `/api/asignaciones`, `/api/juez`, `/api/reactivos/{id}/resultados` |
| Exámenes | `/api/examenes` (estatus, cancelar, reactivos, orden) |
| Auditoría | `/api/bitacora`, `/api/reportes` |
| Administración | `/api/admin` (usuarios, roles, áreas, dificultades, llaves) |
| Catálogos | `/api/catalogos/areas`, `/estatus`, `/dificultades` |

## Seguridad

- Cada reactivo y cada respuesta tienen su propia llave de datos (DEK), envuelta con una llave maestra. El contenido se cifra con AES-256-GCM y el nombre del campo se autentica junto con el contenido.
- Se guarda un HMAC por campo para detectar cambios sin descifrar.
- La base de datos no puede buscar en texto cifrado: la búsqueda por texto descifra en la aplicación hasta 500 candidatos filtrados por metadatos.
- Sesión por cookie `HttpOnly` y `SameSite=Strict`, con expiración. Una contraseña temporal bloquea el uso de la API hasta cambiarla.
- La edición usa control de concurrencia (`rowVer`).
- Cabeceras de seguridad (CSP, `X-Frame-Options`, `nosniff`, `Referrer-Policy`) y HSTS fuera de Desarrollo. Las respuestas bajo `/api` llevan `Cache-Control: no-store`.
- El inicio de sesión tiene límite por IP (`Seguridad:LoginPorMinuto`, 10 por minuto) además del bloqueo por cuenta.
- Todo endpoint exige sesión por omisión (política de respaldo); los públicos lo declaran con `AllowAnonymous`.
- Solo `/api/reactivos` admite cuerpos de hasta 30 MB (imágenes); el resto, 1 MB.

## Producción

Para instalar en IIS, paso a paso, vea [LEEME-IIS.md](LEEME-IIS.md).

- `Cifrado:Proveedor` debe ser `AzureKeyVault` (configure `VaultUri` y el secreto HMAC). La aplicación no arranca con `Local` fuera de Desarrollo.
- Configure `ConnectionStrings:BancoReactivos` por variable de entorno o almacén de secretos, no en `appsettings.json`.
- No se siembran usuarios: los da de alta el `ADMIN`.
- La cookie exige HTTPS.
- Cuenta de base de datos con permisos mínimos, TLS, TDE, respaldos y respaldo de las llaves: vea [docs/operacion.md](docs/operacion.md).
