/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 014 - Rol de base de datos para la cuenta de la aplicacion
   Objetivo : EDT 4.8 - "cuenta de la aplicacion con permisos minimos (sin
              UPDATE/DELETE sobre Bitacora)". La API NO debe conectarse como
              sa, dbo ni db_owner: debe usar una cuenta miembro de este rol.
   Permisos : SELECT, INSERT, UPDATE y EXECUTE sobre el esquema dbo; DELETE
              solo sobre dbo.ReactivoRespuesta (la unica tabla de la que la
              API borra filas: al editar un reactivo con menos respuestas).
              Sobre dbo.Bitacora se NIEGA UPDATE y DELETE (INSERT y SELECT
              quedan: la aplicacion registra los descifrados y exportaciones).
              Sin permisos de DDL: no puede crear, alterar ni borrar objetos.
   Idempotente. Ejecutar con un usuario administrador de la base.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF DATABASE_PRINCIPAL_ID(N'sbr_aplicacion') IS NULL
    CREATE ROLE sbr_aplicacion AUTHORIZATION dbo;
GO

GRANT SELECT, INSERT, UPDATE, EXECUTE ON SCHEMA::dbo TO sbr_aplicacion;
GRANT DELETE ON dbo.ReactivoRespuesta TO sbr_aplicacion;
DENY UPDATE, DELETE ON dbo.Bitacora TO sbr_aplicacion;     -- un DENY prevalece sobre el GRANT del esquema
GO

/* ---------------------------------------------------------------------
   Asociar la cuenta de servicio de la aplicacion (una sola vez, con el
   nombre real; el siguiente ejemplo NO se ejecuta):

   -- Cuenta de Windows / grupo de dominio con el que corre el sitio:
   CREATE LOGIN [DOMINIO\svc-sbr] FROM WINDOWS;           -- en master, si no existe
   CREATE USER  [DOMINIO\svc-sbr] FOR LOGIN [DOMINIO\svc-sbr];
   ALTER ROLE sbr_aplicacion ADD MEMBER [DOMINIO\svc-sbr];

   -- Con autenticacion de SQL Server (la contrasena va en un almacen de
   -- secretos, nunca en appsettings.json):
   CREATE LOGIN sbr_app WITH PASSWORD = '<contrasena larga y aleatoria>', CHECK_POLICY = ON;
   CREATE USER  sbr_app FOR LOGIN sbr_app;
   ALTER ROLE sbr_aplicacion ADD MEMBER sbr_app;

   Cadena de conexion de produccion: Encrypt=True;TrustServerCertificate=False
   (TLS con un certificado valido en el servidor SQL, ver docs/operacion.md).
   --------------------------------------------------------------------- */
