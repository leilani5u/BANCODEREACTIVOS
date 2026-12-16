/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 027 - Avisos dentro del sistema (v2.9)
   Origen   : solicitud del area usuaria del 14/12/2026.
     - Al revisor par: cuando el ADMIN le asigna un reactivo y cuando le
       cancela una asignacion.
     - Al elaborador (autor del reactivo): cuando el revisor par lo
       aprueba (pasa a Revisado) o lo devuelve con observaciones.
     - Solo avisos dentro del sistema (campana y aviso al entrar); no se
       envian correos.
     - Los avisos los crea un trigger de dbo.RevisionPar, en la misma
       transaccion que la operacion: no hay asignacion ni conclusion sin
       su aviso.
     - Confidencialidad: el aviso al elaborador no dice quien reviso y el
       aviso al revisor no dice quien elaboro.
     - Se dan por leidos solos: el de asignacion cuando la revision se
       concluye o se cancela, y el de devolucion cuando el reactivo se
       vuelve a enviar a revision par.
     - Al ADMIN (solicitud del 15/12/2026):
       * Aviso cuando el elaborador corrige un reactivo devuelto (una sola
         vez por devolucion; lo crea un trigger de dbo.ReactivoVersion).
         Queda leido solo cuando el reactivo se vuelve a enviar a revision.
       * Cuantos reactivos faltan por enviar a revision par: se calcula al
         consultar (dbo.fn_ReactivosPorRevisar), no se guarda como aviso,
         asi baja solo cuando el ADMIN los asigna.
   Requiere 026. Idempotente. Ejecutar con: sqlcmd ... -f 65001
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID(N'dbo.RevisionPar', N'U') IS NULL
    THROW 50000, N'Falta el script 026_revision_par_etapas.sql: apliquelo antes que este.', 1;
GO

/* =====================================================================
   1) Tabla
   ===================================================================== */
IF OBJECT_ID(N'dbo.Aviso', N'U') IS NULL
CREATE TABLE dbo.Aviso (
    AvisoId        int IDENTITY(1,1) NOT NULL,
    UsuarioId      int           NOT NULL,
    Tipo           varchar(30)   NOT NULL,
    ReactivoId     int           NULL,
    RevisionParId  int           NULL,
    Mensaje        nvarchar(300) NOT NULL,
    FechaCreacion  datetime2(0)  NOT NULL CONSTRAINT DF_Aviso_Fecha DEFAULT (SYSDATETIME()),
    FechaLectura   datetime2(0)  NULL,
    CONSTRAINT PK_Aviso PRIMARY KEY (AvisoId),
    CONSTRAINT FK_Aviso_Usuario     FOREIGN KEY (UsuarioId)     REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_Aviso_Reactivo    FOREIGN KEY (ReactivoId)    REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_Aviso_RevisionPar FOREIGN KEY (RevisionParId) REFERENCES dbo.RevisionPar (RevisionParId),
    CONSTRAINT CK_Aviso_Tipo CHECK (Tipo IN ('REVISION_ASIGNADA', 'REVISION_CANCELADA', 'REVISION_APROBADA',
                                             'REVISION_DEVUELTA', 'REVISION_CORREGIDA'))
);
GO
-- Bases donde ya se aplico la primera version de este script (sin REVISION_CORREGIDA).
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = N'CK_Aviso_Tipo' AND definition LIKE N'%REVISION_CORREGIDA%')
BEGIN
    ALTER TABLE dbo.Aviso DROP CONSTRAINT CK_Aviso_Tipo;
    ALTER TABLE dbo.Aviso ADD CONSTRAINT CK_Aviso_Tipo CHECK (Tipo IN ('REVISION_ASIGNADA', 'REVISION_CANCELADA',
        'REVISION_APROBADA', 'REVISION_DEVUELTA', 'REVISION_CORREGIDA'));
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_Usuario')
    CREATE INDEX IX_Aviso_Usuario ON dbo.Aviso (UsuarioId, AvisoId DESC) INCLUDE (FechaLectura);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_NoLeidos')
    CREATE INDEX IX_Aviso_NoLeidos ON dbo.Aviso (UsuarioId, Tipo) WHERE FechaLectura IS NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_RevisionPar')
    CREATE INDEX IX_Aviso_RevisionPar ON dbo.Aviso (RevisionParId) WHERE RevisionParId IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_Reactivo')
    CREATE INDEX IX_Aviso_Reactivo ON dbo.Aviso (ReactivoId) WHERE ReactivoId IS NOT NULL;
GO

/* =====================================================================
   2) Trigger: crea los avisos de la revision par
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_RevisionPar_Avisos
ON dbo.RevisionPar AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ahora datetime2(0) = SYSDATETIME();

    -- Asignacion nueva: aviso al revisor.
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT i.RevisorUsuarioId, 'REVISION_ASIGNADA', i.ReactivoId, i.RevisionParId,
           CONCAT(N'Se te asignó el reactivo ', r.Clave, N' para revisión par',
                  CASE WHEN i.FechaLimite IS NOT NULL
                       THEN CONCAT(N' (fecha límite: ', CONVERT(char(10), i.FechaLimite, 103), N')') END, N'.')
    FROM inserted i
    LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
    JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
    WHERE d.RevisionParId IS NULL AND i.EstatusRevisionParId = 1;

    -- Nuevo envio a revision: la devolucion anterior del mismo reactivo (y su correccion, avisada al ADMIN) ya se atendio.
    UPDATE a SET FechaLectura = @ahora
    FROM dbo.Aviso a
    JOIN inserted i ON i.ReactivoId = a.ReactivoId
    LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
    WHERE d.RevisionParId IS NULL AND a.Tipo IN ('REVISION_DEVUELTA', 'REVISION_CORREGIDA') AND a.FechaLectura IS NULL;

    -- Conclusion o cancelacion de una revision pendiente.
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT CASE WHEN i.EstatusRevisionParId = 4 THEN i.RevisorUsuarioId ELSE r.CreadoPorUsuarioId END,
           CASE i.EstatusRevisionParId WHEN 2 THEN 'REVISION_APROBADA'
                                       WHEN 3 THEN 'REVISION_DEVUELTA'
                                       ELSE 'REVISION_CANCELADA' END,
           i.ReactivoId, i.RevisionParId,
           CASE i.EstatusRevisionParId
                WHEN 2 THEN CONCAT(N'Tu reactivo ', r.Clave, N' se aprobó en la revisión par y pasó a Revisado.')
                WHEN 3 THEN CONCAT(N'Tu reactivo ', r.Clave, N' tiene observaciones de la revisión par. Revísalas y corrígelo.')
                ELSE CONCAT(N'Se canceló la revisión par del reactivo ', r.Clave, N'. Ya no necesitas revisarlo.') END
    FROM inserted i
    JOIN deleted d ON d.RevisionParId = i.RevisionParId
    JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
    WHERE d.EstatusRevisionParId = 1 AND i.EstatusRevisionParId IN (2, 3, 4);

    -- La revision ya no esta pendiente: su aviso de asignacion queda leido.
    UPDATE a SET FechaLectura = @ahora
    FROM dbo.Aviso a
    JOIN inserted i ON i.RevisionParId = a.RevisionParId
    JOIN deleted d ON d.RevisionParId = i.RevisionParId
    WHERE d.EstatusRevisionParId = 1 AND i.EstatusRevisionParId <> 1
      AND a.Tipo = 'REVISION_ASIGNADA' AND a.FechaLectura IS NULL;
END;
GO

/* =====================================================================
   3) Reactivos por enviar a revision par (para el ADMIN)
      Registrados, sin revision pendiente, con al menos 2 respuestas y 1
      correcta (lo que exige usp_AsignarRevisionPar) y que ademas:
        NUEVO     : nunca han tenido una revision concluida;
        CORREGIDO : su ultima revision los devolvio y el contenido cambio
                    despues (version EDICION del linaje, script 025);
        EDITADO   : su ultima revision los aprobo, pero el ADMIN los edito
                    y volvieron a Registrado (RN-12).
      Los devueltos que aun no se corrigen no cuentan: esperan al elaborador.
   ===================================================================== */
CREATE OR ALTER FUNCTION dbo.fn_ReactivosPorRevisar ()
RETURNS TABLE
AS
RETURN
    SELECT r.ReactivoId,
           Motivo = CASE WHEN u.RevisionParId IS NULL THEN 'NUEVO'
                         WHEN u.EstatusRevisionParId = 2 THEN 'EDITADO'
                         ELSE 'CORREGIDO' END
    FROM dbo.Reactivo r
    OUTER APPLY (SELECT TOP 1 p.RevisionParId, p.EstatusRevisionParId, p.FechaConclusion
                 FROM dbo.RevisionPar p
                 WHERE p.ReactivoId = r.ReactivoId AND p.EstatusRevisionParId IN (2, 3)
                 ORDER BY p.RevisionParId DESC) u
    WHERE r.EstatusReactivoId = 1
      AND NOT EXISTS (SELECT 1 FROM dbo.RevisionPar p WHERE p.ReactivoId = r.ReactivoId AND p.EstatusRevisionParId = 1)
      AND (SELECT COUNT(*) FROM dbo.ReactivoRespuesta x WHERE x.ReactivoId = r.ReactivoId) >= 2
      AND EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta x WHERE x.ReactivoId = r.ReactivoId AND x.EsCorrecta = 1)
      AND (u.RevisionParId IS NULL
           OR u.EstatusRevisionParId = 2
           OR EXISTS (SELECT 1 FROM dbo.ReactivoVersion v
                      WHERE v.ReactivoId = r.ReactivoId AND v.Motivo = 'EDICION' AND v.FechaVersion >= u.FechaConclusion));
GO

/* =====================================================================
   4) Trigger: aviso al ADMIN cuando se corrige un reactivo devuelto
      Una vez por devolucion y por ADMIN activo; no se avisa al ADMIN que
      hizo la correccion.
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_ReactivoVersion_Avisos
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
        WHERE i.Motivo = 'EDICION' AND r.EstatusReactivoId = 1 AND u.EstatusRevisionParId = 3
          AND NOT EXISTS (SELECT 1 FROM dbo.RevisionPar p WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId = 1)
    ), admins AS (
        SELECT u.UsuarioId FROM dbo.Usuario u WHERE dbo.fn_UsuarioTieneRol(u.UsuarioId, 'ADMIN') = 1   -- activo, principal o adicional (029)
    )
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT a.UsuarioId, 'REVISION_CORREGIDA', c.ReactivoId, c.RevisionParId,
           CONCAT(N'El reactivo ', c.Clave, N' se corrigió después de la revisión par y está listo para volver a enviarse.')
    FROM corregidos c
    CROSS JOIN admins a
    WHERE a.UsuarioId <> c.Editor
      AND NOT EXISTS (SELECT 1 FROM dbo.Aviso x
                      WHERE x.Tipo = 'REVISION_CORREGIDA' AND x.RevisionParId = c.RevisionParId AND x.UsuarioId = a.UsuarioId);
END;
GO

/* =====================================================================
   5) Comprobacion
   ===================================================================== */
SELECT Tabla = OBJECT_NAME(object_id), Indice = name FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Aviso') AND name IS NOT NULL;
SELECT Trigger_ = name FROM sys.triggers WHERE name IN (N'trg_RevisionPar_Avisos', N'trg_ReactivoVersion_Avisos');
SELECT Motivo, Reactivos = COUNT(*) FROM dbo.fn_ReactivosPorRevisar() GROUP BY Motivo;
GO
