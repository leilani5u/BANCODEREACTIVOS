/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 029 - Varios roles por usuario (v2.11)
   Origen   : reunion con el area usuaria del 15/12/2026 y su respuesta
              del 16/12/2026.
     - "Es el mismo usuario, pero diferentes roles, dentro de la misma
       pantalla": un elaborador puede ser tambien revisor par y juez.
     - Cada usuario conserva su rol principal (dbo.Usuario.RolId, como
       antes) y puede tener roles adicionales (dbo.UsuarioRolAdicional).
     - dbo.fn_UsuarioTieneRol revisa los dos, asi que todos los
       procedimientos y triggers que ya la usan aceptan los roles
       adicionales sin cambios.
     - Si el rol principal pasa a ser uno de los adicionales, el
       adicional se quita (no se repite).
     - Los cambios de roles adicionales quedan en la bitacora (Entidad
       Usuario, Campo RolAdicional).
     - Los conflictos de interes no dependen del rol: el revisor par no
       revisa sus reactivos (026) y el juez no juecea instrumentos en los
       que colaboro (028).
   Requiere 026. Idempotente. Ejecutar con: sqlcmd ... -I -f 65001
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* 1) Roles adicionales */
IF OBJECT_ID(N'dbo.UsuarioRolAdicional', N'U') IS NULL
    CREATE TABLE dbo.UsuarioRolAdicional
    (
        UsuarioId            int          NOT NULL,
        RolId                int          NOT NULL,
        FechaAsignacion      datetime2(0) NOT NULL CONSTRAINT DF_UsuarioRolAdicional_Fecha DEFAULT SYSDATETIME(),
        AsignadoPorUsuarioId int          NULL,
        CONSTRAINT PK_UsuarioRolAdicional PRIMARY KEY (UsuarioId, RolId),
        CONSTRAINT FK_UsuarioRolAdicional_Usuario FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuario (UsuarioId),
        CONSTRAINT FK_UsuarioRolAdicional_Rol FOREIGN KEY (RolId) REFERENCES dbo.Rol (RolId),
        CONSTRAINT FK_UsuarioRolAdicional_AsignadoPor FOREIGN KEY (AsignadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
    );
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_UsuarioRolAdicional_Rol' AND object_id = OBJECT_ID(N'dbo.UsuarioRolAdicional'))
    CREATE INDEX IX_UsuarioRolAdicional_Rol ON dbo.UsuarioRolAdicional (RolId) INCLUDE (UsuarioId);
GO

/* 2) Un rol adicional nunca repite el principal; altas y bajas a la bitacora */
CREATE OR ALTER TRIGGER dbo.trg_UsuarioRolAdicional_Reglas
ON dbo.UsuarioRolAdicional AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Usuario u ON u.UsuarioId = i.UsuarioId AND u.RolId = i.RolId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50047, N'El rol adicional ya es el rol principal del usuario.', 1;
    END;

    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Usuario', i.UsuarioId, NULL, 'UPDATE', N'RolAdicional', NULL, r.Clave
    FROM inserted i JOIN dbo.Rol r ON r.RolId = i.RolId
    UNION ALL
    SELECT @u, 'Usuario', d.UsuarioId, NULL, 'UPDATE', N'RolAdicional', r.Clave, NULL
    FROM deleted d JOIN dbo.Rol r ON r.RolId = d.RolId;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Usuario_RolPrincipal
ON dbo.Usuario AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(RolId) RETURN;
    DELETE a
    FROM dbo.UsuarioRolAdicional a
    JOIN inserted i ON i.UsuarioId = a.UsuarioId AND i.RolId = a.RolId;
END;
GO

/* 3) El usuario tiene el rol si es el principal o uno adicional (activos los dos: usuario y rol) */
CREATE OR ALTER FUNCTION dbo.fn_UsuarioTieneRol (@UsuarioId int, @RolClave varchar(20))
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN EXISTS (
        SELECT 1
        FROM dbo.Usuario u
        JOIN dbo.Rol r ON r.RolId = u.RolId
        WHERE u.UsuarioId = @UsuarioId AND u.Activo = 1 AND r.Activo = 1 AND r.Clave = @RolClave)
      OR EXISTS (
        SELECT 1
        FROM dbo.Usuario u
        JOIN dbo.UsuarioRolAdicional a ON a.UsuarioId = u.UsuarioId
        JOIN dbo.Rol r ON r.RolId = a.RolId
        WHERE u.UsuarioId = @UsuarioId AND u.Activo = 1 AND r.Activo = 1 AND r.Clave = @RolClave)
    THEN 1 ELSE 0 END;
END;
GO

/* Todos los roles del usuario: el principal primero. Para la sesion y las pantallas de administracion. */
CREATE OR ALTER FUNCTION dbo.fn_RolesUsuario (@UsuarioId int)
RETURNS TABLE
AS
RETURN
    SELECT r.RolId, r.Clave, r.Nombre, r.Activo, CAST(1 AS bit) AS EsPrincipal
    FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId
    WHERE u.UsuarioId = @UsuarioId
    UNION ALL
    SELECT r.RolId, r.Clave, r.Nombre, r.Activo, CAST(0 AS bit)
    FROM dbo.UsuarioRolAdicional a JOIN dbo.Rol r ON r.RolId = a.RolId
    WHERE a.UsuarioId = @UsuarioId;
GO

/* 4) Avance de jueces: tambien quien tiene JUEZ como rol adicional */
CREATE OR ALTER VIEW dbo.vw_Rep_AvanceJuez
AS
SELECT u.UsuarioId AS JuezUsuarioId, u.NombreUsuario AS Juez,
       COUNT(a.AsignacionId) AS Asignados,
       COUNT(CASE WHEN a.EstatusAsignacionId = 1 THEN 1 END) AS SinIniciar,
       COUNT(CASE WHEN a.EstatusAsignacionId = 2 THEN 1 END) AS EnProceso,
       COUNT(CASE WHEN a.EstatusAsignacionId = 3 THEN 1 END) AS Concluidos,
       COUNT(CASE WHEN a.EstatusAsignacionId = 4 THEN 1 END) AS Cancelados,
       COUNT(CASE WHEN a.EstatusAsignacionId IN (1, 2)
                   AND a.FechaLimite < CAST(SYSDATETIME() AS date) THEN 1 END) AS Vencidos
FROM dbo.Usuario u
LEFT JOIN dbo.ReactivoAsignacion a ON a.JuezUsuarioId = u.UsuarioId
WHERE EXISTS (SELECT 1 FROM dbo.Rol ro WHERE ro.RolId = u.RolId AND ro.Clave = 'JUEZ')
   OR EXISTS (SELECT 1 FROM dbo.UsuarioRolAdicional x JOIN dbo.Rol ro ON ro.RolId = x.RolId
              WHERE x.UsuarioId = u.UsuarioId AND ro.Clave = 'JUEZ')
GROUP BY u.UsuarioId, u.NombreUsuario;
GO

/* 5) Aviso al ADMIN por correccion (027): tambien a quien tiene ADMIN como rol adicional */
IF OBJECT_ID(N'dbo.trg_ReactivoVersion_Avisos', N'TR') IS NOT NULL
    EXEC (N'
ALTER TRIGGER dbo.trg_ReactivoVersion_Avisos
ON dbo.ReactivoVersion AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH corregidos AS (
        SELECT DISTINCT i.ReactivoId, r.Clave, u.RevisionParId, Editor = i.UsuarioId
        FROM inserted i
        JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
        CROSS APPLY (SELECT TOP 1 p.RevisionParId, p.EstatusRevisionParId
                     FROM dbo.RevisionPar p
                     WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId IN (2, 3)
                     ORDER BY p.RevisionParId DESC) u
        WHERE i.Motivo = ''EDICION'' AND r.EstatusReactivoId = 1 AND u.EstatusRevisionParId = 3
          AND NOT EXISTS (SELECT 1 FROM dbo.RevisionPar p WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId = 1)
    ), admins AS (
        SELECT u.UsuarioId FROM dbo.Usuario u WHERE dbo.fn_UsuarioTieneRol(u.UsuarioId, ''ADMIN'') = 1
    )
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT a.UsuarioId, ''REVISION_CORREGIDA'', c.ReactivoId, c.RevisionParId,
           CONCAT(N''El reactivo '', c.Clave, N'' se corrigió después de la revisión par y está listo para volver a enviarse.'')
    FROM corregidos c
    CROSS JOIN admins a
    WHERE a.UsuarioId <> c.Editor
      AND NOT EXISTS (SELECT 1 FROM dbo.Aviso x
                      WHERE x.Tipo = ''REVISION_CORREGIDA'' AND x.RevisionParId = c.RevisionParId AND x.UsuarioId = a.UsuarioId);
END;');
GO

/* =====================================================================
   Nombres de roles (reunion 15/12/2026): quien crea reactivos es el Elaborador;
   el Diseñador crea las evaluaciones (no reactivos).
   ===================================================================== */
UPDATE dbo.Rol SET Nombre = N'Diseñador de evaluaciones', Descripcion = N'Crea las evaluaciones y selecciona sus reactivos; no elabora reactivos' WHERE Clave = N'DISEÑADOR';
UPDATE dbo.Rol SET Nombre = N'Elaborador de reactivos' WHERE Clave = N'ELAB';
UPDATE dbo.Rol SET Nombre = N'Elaborador de reactivos y revisor par' WHERE Clave = N'CAPT';
GO

/* =====================================================================
   Verificacion
   ===================================================================== */
SELECT Objeto = name, Tipo = type_desc FROM sys.objects
WHERE name IN (N'UsuarioRolAdicional', N'trg_UsuarioRolAdicional_Reglas', N'trg_Usuario_RolPrincipal', N'fn_RolesUsuario');
SELECT RolesAdicionales = COUNT(*) FROM dbo.UsuarioRolAdicional;
GO
