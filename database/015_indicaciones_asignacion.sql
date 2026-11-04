/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 015 - Indicaciones para el juez (v2.1)
   Contenido: columna Indicaciones en dbo.ReactivoAsignacion (migracion de
              bases creadas antes de este script; las instalaciones nuevas ya
              la traen en 002), usp_AsignarReactivo con el parametro
              @Indicaciones y bitacora de su cambio.
              Redefine el procedimiento de 005 y el trigger de 004: ejecutelo
              despues de ellos.
   Las indicaciones se guardan en claro, igual que la observacion del juez:
   son instrucciones de trabajo, no contenido del reactivo.
   Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH(N'dbo.ReactivoAsignacion', N'Indicaciones') IS NULL
    ALTER TABLE dbo.ReactivoAsignacion ADD Indicaciones nvarchar(500) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_AsignarReactivo
    @ReactivoId     int,
    @JuezUsuarioId  int,
    @AdminUsuarioId int,
    @FechaLimite    date = NULL,
    @Indicaciones   nvarchar(500) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede asignar reactivos a jueces.', 1;

    SET @Indicaciones = NULLIF(LTRIM(RTRIM(@Indicaciones)), N'');

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est NOT IN (1, 2)                                              -- RN-03
            THROW 50010, N'Solo se asignan reactivos Registrados o En evaluacion.', 1;
        IF dbo.fn_UsuarioTieneRol(@JuezUsuarioId, 'JUEZ') = 0              -- RN-04
            THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta
                          WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)  -- RN-02 / CA-02
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para asignarse.', 1;

        DECLARE @asigId int, @asigEst tinyint;
        SELECT @asigId = AsignacionId, @asigEst = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion
        WHERE ReactivoId = @ReactivoId AND JuezUsuarioId = @JuezUsuarioId AND Ciclo = @ciclo;

        IF @asigId IS NOT NULL AND @asigEst <> 4
            THROW 50013, N'El juez ya tiene una asignacion de este reactivo en el ciclo vigente.', 1;

        IF @asigId IS NOT NULL      -- reasignacion de una asignacion cancelada
            UPDATE dbo.ReactivoAsignacion
            SET EstatusAsignacionId = 1, FechaConclusion = NULL, FechaAsignacion = SYSDATETIME(),
                FechaLimite = @FechaLimite, Indicaciones = @Indicaciones, AsignadoPorUsuarioId = @AdminUsuarioId
            WHERE AsignacionId = @asigId;
        ELSE
            INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite, Indicaciones)
            VALUES (@ReactivoId, @JuezUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite, @Indicaciones);

        UPDATE dbo.Reactivo SET EstatusReactivoId = 2
        WHERE ReactivoId = @ReactivoId AND EstatusReactivoId = 1;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Igual que en 004, mas el cambio de Indicaciones. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Bitacora
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.AsignacionId, d.AsignacionId),
               ReactivoId = COALESCE(i.ReactivoId, d.ReactivoId),
               Accion = CASE WHEN d.AsignacionId IS NULL THEN 'ASIGNACION'
                             WHEN i.AsignacionId IS NULL THEN 'DELETE' ELSE 'ESTATUS' END,
               iJuez = i.JuezUsuarioId, dJuez = d.JuezUsuarioId,
               iEst  = i.EstatusAsignacionId, dEst = d.EstatusAsignacionId,
               iInd  = i.Indicaciones, dInd = d.Indicaciones
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.AsignacionId = i.AsignacionId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'ReactivoAsignacion', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'JuezUsuarioId' AS Campo, CONVERT(nvarchar(max), dJuez) AS Ant, CONVERT(nvarchar(max), iJuez) AS Nuevo
        FROM x WHERE ISNULL(iJuez, -1) <> ISNULL(dJuez, -1)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'EstatusAsignacionId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Indicaciones', dInd, iInd
        FROM x WHERE ISNULL(iInd, N'') <> ISNULL(dInd, N'')
    ) q;
END;
GO
