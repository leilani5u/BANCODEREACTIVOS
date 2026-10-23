/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 013 - Administracion de usuarios (v2.0)
   Contenido: columnas de seguridad de sesion en bdr.Usuario (migracion de
              bases creadas antes de este script; las instalaciones nuevas ya
              las traen en 002) y bitacora de cambios de usuarios.
   Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* DebeCambiarPassword: la clave fue asignada por el administrador y debe cambiarse al entrar.
   VersionSesion: sube con cada baja, cambio de rol o restablecimiento; las sesiones abiertas con una version
   anterior dejan de ser validas. */
IF COL_LENGTH(N'bdr.Usuario', N'DebeCambiarPassword') IS NULL
    ALTER TABLE bdr.Usuario ADD DebeCambiarPassword bit NOT NULL
        CONSTRAINT DF_Usuario_DebeCambiar DEFAULT (0);
IF COL_LENGTH(N'bdr.Usuario', N'VersionSesion') IS NULL
    ALTER TABLE bdr.Usuario ADD VersionSesion int NOT NULL
        CONSTRAINT DF_Usuario_VersionSesion DEFAULT (1);
GO

/* Bitacora de usuarios. NUNCA se guarda el hash de la contrasena: solo el hecho de que cambio. Los intentos
   fallidos, el ultimo acceso y la version de sesion son operativos y no se registran. */
CREATE OR ALTER TRIGGER bdr.trg_Usuario_Bitacora
ON bdr.Usuario AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = i.UsuarioId,
               Accion = CASE WHEN d.UsuarioId IS NULL THEN 'INSERT' ELSE 'UPDATE' END,
               iNombre = i.NombreUsuario, dNombre = d.NombreUsuario,
               iCorreo = i.Correo,        dCorreo = d.Correo,
               iRol    = i.RolId,         dRol    = d.RolId,
               iActivo = i.Activo,        dActivo = d.Activo,
               iDebe   = i.DebeCambiarPassword, dDebe = d.DebeCambiarPassword,
               cambioHash = CASE WHEN d.UsuarioId IS NOT NULL AND i.PasswordHash <> d.PasswordHash THEN 1 ELSE 0 END
        FROM inserted i
        LEFT JOIN deleted d ON d.UsuarioId = i.UsuarioId
    )
    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Usuario', Id, NULL, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, Accion, N'NombreUsuario' AS Campo, CONVERT(nvarchar(max), dNombre) AS Ant, CONVERT(nvarchar(max), iNombre) AS Nuevo
        FROM x WHERE ISNULL(iNombre, N'') <> ISNULL(dNombre, N'')
        UNION ALL
        SELECT Id, Accion, N'Correo', CONVERT(nvarchar(max), dCorreo), CONVERT(nvarchar(max), iCorreo)
        FROM x WHERE ISNULL(iCorreo, N'') <> ISNULL(dCorreo, N'')
        UNION ALL
        SELECT Id, Accion, N'RolId', CONVERT(nvarchar(max), dRol), CONVERT(nvarchar(max), iRol)
        FROM x WHERE ISNULL(iRol, -1) <> ISNULL(dRol, -1)
        UNION ALL
        SELECT Id, Accion, N'Activo', CONVERT(nvarchar(max), dActivo), CONVERT(nvarchar(max), iActivo)
        FROM x WHERE ISNULL(iActivo, 2) <> ISNULL(dActivo, 2)
        UNION ALL
        SELECT Id, Accion, N'DebeCambiarPassword', CONVERT(nvarchar(max), dDebe), CONVERT(nvarchar(max), iDebe)
        FROM x WHERE ISNULL(iDebe, 2) <> ISNULL(dDebe, 2)
        UNION ALL
        SELECT Id, Accion, N'PasswordHash', NULL, N'(cambiada)'
        FROM x WHERE cambioHash = 1
    ) q;
END;
GO
