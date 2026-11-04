# Operación en producción

Complementa el EDT (secciones 3.3, 4.4, 4.8 y 7). Los bloques de T-SQL y de comandos son **plantillas**: sustituya los nombres, rutas y servidores por los reales y pruébelos primero en un ambiente de pruebas. Nada de esto se ejecuta solo.

## 1. Cuenta de la aplicación (EDT 4.8)

La API no debe conectarse como `sa`, `dbo` ni `db_owner`. Ejecute `database/014_cuenta_aplicacion.sql`: crea el rol `sbr_aplicacion` con lectura, inserción, actualización y ejecución sobre el esquema `dbo`, borrado solo de `dbo.ReactivoRespuesta`, y **UPDATE y DELETE negados sobre `dbo.Bitacora`**. Después asocie la cuenta de servicio como indica el final del script.

Con esa cuenta no se pueden crear ni alterar tablas: los scripts de `database/` se ejecutan con una cuenta administradora, nunca con la de la aplicación.

## 2. TLS hacia SQL Server

1. Instale en el servidor SQL un certificado válido (nombre del servidor en el CN o SAN) y active *Force Encryption* en el Administrador de configuración de SQL Server.
2. En la cadena de conexión de producción use `Encrypt=True;TrustServerCertificate=False`. Nunca `TrustServerCertificate=True` (solo es aceptable en el LocalDB de desarrollo).
3. Configure la cadena por variable de entorno o almacén de secretos (`ConnectionStrings__BancoReactivos`).

## 3. Cifrado de la base en reposo (TDE)

Segunda capa de protección. Cifra los archivos de datos, el log y **los respaldos**.

```sql
USE master;
CREATE MASTER KEY ENCRYPTION BY PASSWORD = '<contraseña larga>';
CREATE CERTIFICATE CertTdeSbr WITH SUBJECT = 'TDE Banco de Reactivos';
-- RESPALDE el certificado y su llave privada AHORA y guárdelos aparte de los respaldos de la base:
BACKUP CERTIFICATE CertTdeSbr TO FILE = 'D:\llaves\CertTdeSbr.cer'
  WITH PRIVATE KEY (FILE = 'D:\llaves\CertTdeSbr.pvk', ENCRYPTION BY PASSWORD = '<otra contraseña>');

USE BancoReactivos;
CREATE DATABASE ENCRYPTION KEY WITH ALGORITHM = AES_256 ENCRYPTION BY SERVER CERTIFICATE CertTdeSbr;
ALTER DATABASE BancoReactivos SET ENCRYPTION ON;
```

Sin ese certificado **no se puede restaurar** ningún respaldo de la base cifrada con TDE. Trátelo igual que la llave maestra de reactivos (sección 5).

## 4. Respaldos de la base de datos (EDT 3.3)

Modelo de recuperación `FULL`, con respaldo completo diario y respaldos del log de transacciones frecuentes (por ejemplo cada 15 minutos). Programe los trabajos con el Agente de SQL Server o con el plan de mantenimiento de TI.

```sql
ALTER DATABASE BancoReactivos SET RECOVERY FULL;

-- Diario
BACKUP DATABASE BancoReactivos TO DISK = 'D:\respaldos\BancoReactivos_full.bak'
  WITH COMPRESSION, CHECKSUM, INIT, STATS = 10;
-- Cada 15 minutos
BACKUP LOG BancoReactivos TO DISK = 'D:\respaldos\BancoReactivos_log.trn'
  WITH COMPRESSION, CHECKSUM, STATS = 10;
```

Use nombres con fecha y hora para no sobrescribir, copie los archivos a otro equipo o a almacenamiento de objetos, y defina con TI el tiempo de retención.

**Probar la restauración** al menos una vez por trimestre, en un servidor distinto al de producción:

```sql
RESTORE VERIFYONLY FROM DISK = 'D:\respaldos\BancoReactivos_full.bak' WITH CHECKSUM;
RESTORE DATABASE BancoReactivos_Restaurada FROM DISK = 'D:\respaldos\BancoReactivos_full.bak'
  WITH MOVE '<nombre lógico datos>' TO 'D:\datos\BancoReactivos_Restaurada.mdf',
       MOVE '<nombre lógico log>'   TO 'D:\datos\BancoReactivos_Restaurada.ldf', STATS = 10;
```

Después abra un reactivo en una instancia de la API apuntada a esa copia: si el contenido se descifra, la base **y** las llaves están bien respaldadas. Registre la fecha y el resultado de cada prueba.

## 5. Llaves de cifrado de los reactivos (EDT 4.4 y 7)

**Sin la llave maestra (KEK) el contenido de los reactivos es irrecuperable**, y sin el secreto HMAC no se puede detectar la alteración del contenido. Ambos viven en Azure Key Vault (`Cifrado:AzureKeyVault`), no en la base ni en el código.

- Active **soft-delete y purge protection** en el almacén, y use redundancia geográfica.
- Limite quién puede administrar el almacén. La cuenta de servicio de la aplicación solo necesita **wrapKey y unwrapKey** sobre la llave y **get** sobre el secreto; no debe poder exportar ni borrar la KEK.
- Haga un respaldo de cada llave y secreto y guárdelo cifrado y separado de los respaldos de la base:

```powershell
az keyvault key backup    --vault-name <almacen> --name <nombre-de-la-kek> --file kek.backup
az keyvault secret backup --vault-name <almacen> --name sbr-hmac           --file hmac.backup
```

- **Rotación:** desde Administración → Llaves (rotar y reenvolver). La llave retirada debe seguir disponible en el almacén hasta que no queden llaves de datos pendientes; no la borre antes.
- **Prueba de restauración:** junto con la de la base (sección 4), restaure la llave en un almacén de pruebas (`az keyvault key restore`) y verifique que un reactivo se abre.

## 6. Retención de la bitácora (EDT 7)

La bitácora es de solo inserción (`INSTEAD OF` impide modificar y borrar) y crece sin límite. Antes de producción defina con el área usuaria:

- cuánto tiempo debe estar en línea (por ejemplo 2 años) y cuánto archivada; los plazos los fija la normativa de la Secretaría;
- cómo se archiva: como la tabla no admite `DELETE`, el archivado se hace con respaldos por filegroup o con particionamiento por fecha por parte del administrador de la base, no desde la aplicación;
- que el respaldo de la base incluya la bitácora completa: ahí está la evidencia de quién cambió qué.

Vigile el tamaño de `dbo.Bitacora` y de las tablas con imágenes cifradas (`dbo.Reactivo`, `dbo.ReactivoRespuesta`); si crecen demasiado, el EDT recomienda mover el binario a FILESTREAM o a almacenamiento de objetos.

## 7. Despliegue de la API

- `ASPNETCORE_ENVIRONMENT=Production`: no se siembran usuarios y la aplicación no arranca con el proveedor de llaves `Local`.
- Sirva el sitio solo por HTTPS (la cookie lo exige) y configure `AllowedHosts` con el dominio real.
- El límite de inicios de sesión por IP es `Seguridad:LoginPorMinuto` (10 por omisión). Si hay un proxy inverso, configure el middleware de cabeceras reenviadas para que la IP sea la del cliente y no la del proxy.
- Los eventos de autenticación (inicios correctos y fallidos, bloqueos y cambios de contraseña) salen por el registro de la aplicación; envíelo a un destino persistente y revíselo.
