# Publicar el Banco de Reactivos en IIS

Guía para instalar el sistema en un servidor Windows con IIS. La aplicación es **un solo sitio**: la API de .NET 10 sirve también el front compilado (React), así que navegador y API comparten el mismo origen.

> **`/sbr/...` no es una carpeta.** Rutas como `/sbr/reactivos` o `/sbr/login` son pantallas de React. Las resuelve la aplicación, que devuelve `index.html` para cualquier ruta que no sea `/api` ni `/health`. Si IIS responde **404** en esas rutas, casi siempre significa que el sitio **no está apuntando al paquete publicado** (ver "Errores frecuentes").

---

## 1. Qué se copia al servidor

**Solo el contenido del paquete publicado**, no el repositorio.

En la carpeta física del sitio (por ejemplo `D:\sitios\BancoReactivos`) deben quedar **directamente**:

```
web.config
BancoReactivos.Api.dll   (o BancoReactivos.Api.exe)
appsettings.json
wwwroot\index.html
wwwroot\assets\...
*.dll
```

**Nunca** copie al servidor: `src\`, `web\`, `database\`, `docs\`, `tests\`, `.claude\`, `AUDITORIA_RIMA\`, `salidas_agente\`, `appsettings.Development.json` ni ninguna carpeta `.llaves-dev\`. Esta última contiene **llaves de cifrado**.

### Generar el paquete (en la PC de desarrollo)

```powershell
cd web
npm install
npm run build                     # deja el front en src\BancoReactivos.Api\wwwroot
cd ..
dotnet publish src\BancoReactivos.Api -c Release -o publicar\BancoReactivos
Remove-Item publicar\BancoReactivos\appsettings.Development.json -ErrorAction SilentlyContinue
Compress-Archive publicar\BancoReactivos\* publicar\BancoReactivos-iis.zip -Force
```

En el servidor, descomprima `BancoReactivos-iis.zip` **dentro** de la carpeta del sitio, de modo que `web.config` quede en la raíz y no en una subcarpeta.

---

## 2. Requisitos del servidor

1. **IIS** con la característica *Contenido estático* (WebSockets no se necesita).
2. **.NET 10 Hosting Bundle** (ASP.NET Core Runtime + ASP.NET Core Module V2). Descárguelo de <https://dotnet.microsoft.com/download/dotnet/10.0>, opción *Hosting Bundle*.
   Después de instalarlo, ejecute `iisreset` (o reinicie el servidor).
   Para comprobarlo: `dotnet --list-runtimes` debe mostrar `Microsoft.AspNetCore.App 10.x`.
3. **Certificado HTTPS** para el dominio (por ejemplo `bancoreactivospruebas.seg.guanajuato.gob.mx`). La cookie de sesión **solo funciona por HTTPS** fuera de Desarrollo.
4. Acceso de red al **SQL Server** y a **Azure Key Vault** (`https://<almacen>.vault.azure.net`, puerto 443).

---

## 3. Crear el sitio en IIS

### Application Pool

| Opción | Valor |
|---|---|
| Versión de .NET CLR | **Sin código administrado** |
| Modo de canalización | Integrado |
| Identidad | `ApplicationPoolIdentity`, o una cuenta de servicio del dominio si SQL usa autenticación de Windows |
| Iniciar automáticamente | Sí |

### Sitio

| Opción | Valor |
|---|---|
| Ruta física | La carpeta donde quedó `web.config` (por ejemplo `D:\sitios\BancoReactivos`) |
| Enlace | `https`, puerto 443, nombre de host = dominio real, certificado del paso 2 |
| Enlace http (opcional) | Puerto 80, solo para redirigir: la app ya redirige a HTTPS |

Instale el sitio **en la raíz del dominio**, no como aplicación virtual (`dominio/algo`). El front usa rutas absolutas (`/sbr/...`, `/api/...`).

### Permisos de carpeta

La identidad del Application Pool (`IIS AppPool\<NombreDelPool>`) necesita **lectura** sobre la carpeta del sitio. Para usar los logs del paso 7, también necesita **escritura** en `logs\`.

---

## 4. Configuración (variables de entorno en `web.config`)

**No guarde contraseñas en `appsettings.json`.** Póngalas como variables de entorno dentro de `web.config`, que IIS no sirve al navegador, o en la configuración del Application Pool.

Agregue el bloque `<environmentVariables>` dentro de `<aspNetCore>`:

```xml
<aspNetCore processPath="dotnet" arguments=".\BancoReactivos.Api.dll"
            stdoutLogEnabled="false" stdoutLogFile=".\logs\stdout" hostingModel="inprocess">
  <environmentVariables>
    <environmentVariable name="ASPNETCORE_ENVIRONMENT" value="Production" />

    <!-- Base de datos -->
    <environmentVariable name="ConnectionStrings__BancoReactivos"
      value="Server=DELFIN.seg.guanajuato.gob.mx;Database=ReactivosRIMA;User Id=sbr_app;Password=***;Encrypt=True" />

    <!-- Cifrado: Azure Key Vault -->
    <environmentVariable name="Cifrado__Proveedor" value="AzureKeyVault" />
    <environmentVariable name="Cifrado__AzureKeyVault__VaultUri" value="https://<almacen>.vault.azure.net/" />
    <environmentVariable name="Cifrado__AzureKeyVault__NombreSecretoHmac" value="sbr-hmac" />

    <!-- Identidad para entrar al Key Vault (registro de aplicación en Entra ID) -->
    <environmentVariable name="AZURE_TENANT_ID" value="<tenant-id>" />
    <environmentVariable name="AZURE_CLIENT_ID" value="<client-id>" />
    <environmentVariable name="AZURE_CLIENT_SECRET" value="<secreto>" />

    <!-- Asistente de IA (Azure OpenAI). La llave va en el Key Vault, secreto sbr-azure-openai-key -->
    <environmentVariable name="IA__AzureOpenAI__Endpoint" value="https://aoai-automatizacion-dev-1.services.ai.azure.com/openai/v1/responses" />
    <environmentVariable name="IA__AzureOpenAI__Deployment" value="gpt-6-astra-2" />

    <!-- Dominios permitidos (separados por ;) -->
    <environmentVariable name="AllowedHosts" value="bancoreactivospruebas.seg.guanajuato.gob.mx" />
  </environmentVariables>
</aspNetCore>
```

Si el paquete trae `BancoReactivos.Api.exe`, puede usar `processPath=".\BancoReactivos.Api.exe"` sin `arguments`. Las dos formas funcionan.

### Detalle de cada valor

- **`ASPNETCORE_ENVIRONMENT=Production`**: obligatorio. En este modo no se crean usuarios de prueba y la app **se niega a arrancar** si el cifrado no es `AzureKeyVault`.
- **Cadena de conexión**: use la cuenta con permisos mínimos (rol `sbr_aplicacion`, script `database\014_cuenta_aplicacion.sql`), nunca `sa` ni `db_owner`. Agregue `TrustServerCertificate=True` **solo** si el certificado de SQL no es verificable.
  - Con autenticación de Windows, use `Trusted_Connection=True` en lugar de usuario y contraseña. Corra el Application Pool con la cuenta de dominio y cree el login para ella (ver el script 014).
- **Key Vault**: la app usa `DefaultAzureCredential`. En un servidor que no está en Azure, la forma práctica son las variables `AZURE_TENANT_ID`, `AZURE_CLIENT_ID` y `AZURE_CLIENT_SECRET` de un registro de aplicación. En lugar del secreto puede usar un certificado con `AZURE_CLIENT_CERTIFICATE_PATH`.
  Permisos que necesita esa identidad en el almacén:
  - **Llaves**: `get`, `wrapKey`, `unwrapKey` (rol RBAC *Key Vault Crypto User*).
  - **Secretos**: `get` (rol *Key Vault Secrets User*), para leer `sbr-hmac`.
- **Asistente de IA (Azure OpenAI)**: sugiere enunciado, respuestas y argumentación en el alta de reactivos.
  - `IA__AzureOpenAI__Endpoint`: la dirección del recurso (`https://<recurso>.openai.azure.com`, sin `/openai/...`). `IA__AzureOpenAI__Deployment`: el nombre del despliegue del modelo (p. ej. `gpt-4o`), tal como aparece en Azure AI Foundry.
  - La **llave de API** se guarda como secreto en el mismo Key Vault del cifrado, con el nombre `sbr-azure-openai-key` (se puede cambiar con `IA__AzureOpenAI__NombreSecretoApiKey`). La identidad de la app ya tiene `get` sobre secretos, así que no hace falta otro permiso. Si rota la llave, actualice el secreto: la app lo vuelve a leer en menos de una hora (o al reiniciar el Application Pool).
  - El servidor debe poder salir por HTTPS (443) a `<recurso>.openai.azure.com`. Si sale por proxy, configure la variable `HTTPS_PROXY` del Application Pool.
  - Encender/apagar y el límite diario por usuario (50) se cambian en **Administración › Asistente IA**, sin reiniciar. Requiere el script `024_asistente_ia.sql`; sin él, el asistente queda apagado.
  - Sin `Endpoint` y `Deployment` el sistema funciona igual, solo que no ofrece el asistente.
- **`AllowedHosts`**: si el dominio con el que entran los usuarios no está en la lista, la app responde **400 Bad Request**.

Las llaves de **desarrollo** (`.llaves-dev`) no sirven en producción y no deben copiarse. Los datos cifrados con ellas no se pueden abrir con las llaves del Key Vault.

---

## 5. Base de datos

En el servidor SQL, ejecute los scripts de `database\` **en el orden indicado en el `README.md`** (sección 1), con `sqlcmd -f 65001` para que los acentos y la `Ñ` queden bien. Además:

- Ejecute `014_cuenta_aplicacion.sql` y asocie la cuenta de la aplicación al rol `sbr_aplicacion`.
- **No** ejecute en producción `020_contenidos_ejemplo.sql` ni `022_diagnostico_ejemplo.sql` (datos de ejemplo), ni `006`, `008`, `009` o `010` (pruebas).
- Respaldo, TDE y llaves: ver `docs/operacion.md`.

---

## 6. Verificar

Después de `iisreset` o de reciclar el Application Pool:

| Prueba | Resultado esperado |
|---|---|
| `https://<dominio>/health` | `{"estado":"ok"}` |
| `https://<dominio>/` | Pantalla de inicio de sesión |
| `https://<dominio>/sbr/reactivos` (recargando con F5) | Carga la app; pide iniciar sesión si no hay sesión |
| `https://<dominio>/api/catalogos` sin sesión | **401** (es lo correcto) |
| Iniciar sesión y abrir un reactivo | Se ve el contenido: confirma que el Key Vault funciona |

---

## 7. Errores frecuentes

| Síntoma | Causa probable | Solución |
|---|---|---|
| **404** en `/sbr/...` o en `/`, o se lista la carpeta | La ruta física apunta al repositorio o a una carpeta superior; no hay `web.config` en la raíz | Apunte el sitio a la carpeta donde están `web.config` y `BancoReactivos.Api.dll` |
| **500.19** | Falta el Hosting Bundle (IIS no conoce `AspNetCoreModuleV2`) | Instale el .NET 10 Hosting Bundle y ejecute `iisreset` |
| **500.30 / 500.31** "failed to start" | Falta el runtime de .NET 10, o la app falló al arrancar (configuración) | Active el log (abajo) y lea el error |
| Arranca y cae con *"Cifrado:Proveedor debe ser 'AzureKeyVault'"* | `Cifrado__Proveedor` no está definido | Agregue las variables del paso 4 |
| *"VaultUri es obligatorio"* | Falta `Cifrado__AzureKeyVault__VaultUri` | Agréguela |
| Error de credenciales o **403** del Key Vault | Faltan las variables `AZURE_*` o los permisos en el almacén | Revise el paso 4 |
| **400 Bad Request** con el dominio | El dominio no está en `AllowedHosts` | Agréguelo |
| Inicia sesión pero vuelve a pedirla | Se entra por **http**: la cookie solo viaja por HTTPS | Use el enlace https |
| No conecta a SQL | Firewall, cadena de conexión o certificado de SQL | Pruebe con `sqlcmd` desde el servidor con la misma cuenta |

### Ver el error real al arrancar

En `web.config`, cambie temporalmente `stdoutLogEnabled="false"` a `"true"`, cree la carpeta `logs\` y dé escritura a la identidad del pool. Recicle el pool y abra el archivo `logs\stdout_*.log`.
**Vuelva a ponerlo en `false` al terminar**, porque el log crece sin límite.

También aparece en el **Visor de eventos → Registros de Windows → Aplicación**, origen *IIS AspNetCore Module V2*.

---

## 8. Actualizar a una versión nueva

1. Genere el paquete nuevo (paso 1).
2. En el servidor, cree un archivo `app_offline.htm` en la raíz del sitio. IIS detiene la app y libera los `.dll`.
3. Copie los archivos nuevos encima. **Conserve su `web.config`** si tiene ahí las variables de entorno: el paquete trae uno sin ellas.
4. Borre `app_offline.htm`.
5. Si hay scripts de base de datos nuevos (`database\0NN_*.sql`), ejecútelos antes de abrir el sitio.
