/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 005 - Vistas y procedimientos (v2.0)
   Idempotente (CREATE OR ALTER). Catalogo de errores: ver script 004.
   Cada procedimiento recibe el usuario que actua y lo publica en
   SESSION_CONTEXT para que los triggers lo registren en la bitacora.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Vistas ---------- */

/* Resumen por reactivo: metadatos + resultado de los jueces del ciclo vigente
   (RF-17). No expone contenido cifrado. */
CREATE OR ALTER VIEW bdr.vw_ReactivoResumen
AS
SELECT r.ReactivoId, r.Clave, r.AreaId, a.Nombre AS Area,
       r.EstatusReactivoId, es.Clave AS EstatusClave, es.Nombre AS Estatus,
       r.CicloActual, r.VecesUtilizado,
       CAST(CASE WHEN EXISTS (SELECT 1 FROM bdr.ExamenReactivo er
                              JOIN bdr.Examen e ON e.ExamenId = er.ExamenId
                              WHERE er.ReactivoId = r.ReactivoId AND e.EstatusExamenId <> 4)
                 THEN 1 ELSE 0 END AS bit) AS EnExamenVigente,
       m.JuecesConcluidos, m.PuntuacionPromedio, m.DificultadPromedio
FROM bdr.Reactivo r
JOIN bdr.CatArea a ON a.AreaId = r.AreaId
JOIN bdr.CatEstatusReactivo es ON es.EstatusReactivoId = r.EstatusReactivoId
OUTER APPLY (
    SELECT COUNT(*) AS JuecesConcluidos,
           AVG(e.Puntuacion) AS PuntuacionPromedio,
           AVG(CAST(g.Valor AS decimal(5,2))) AS DificultadPromedio
    FROM bdr.ReactivoAsignacion s
    JOIN bdr.ReactivoEvaluacion e ON e.AsignacionId = s.AsignacionId
    JOIN bdr.CatGradoDificultad g ON g.GradoDificultadId = e.GradoDificultadId
    WHERE s.ReactivoId = r.ReactivoId AND s.Ciclo = r.CicloActual AND s.EstatusAsignacionId = 3
) m;
GO

/* Fuente de la pantalla de seleccion del Diseñador (RF-18):
   solo reactivos Evaluados y no utilizados en una evaluacion vigente. */
CREATE OR ALTER VIEW bdr.vw_ReactivosDisponibles
AS
SELECT ReactivoId, Clave, AreaId, Area, VecesUtilizado, CicloActual,
       JuecesConcluidos, PuntuacionPromedio, DificultadPromedio, EnExamenVigente
FROM bdr.vw_ReactivoResumen
WHERE EstatusReactivoId = 3 AND EnExamenVigente = 0;
GO

/* ---------- Asignacion a jueces ---------- */

/* Recalcula el estatus de un reactivo En evaluacion segun sus asignaciones
   del ciclo vigente (RN-08): con pendientes sigue En evaluacion; sin
   pendientes y con al menos una concluida pasa a Evaluado; si todas se
   cancelaron regresa a Registrado. */
CREATE OR ALTER PROCEDURE bdr.usp_RecalcularEstatusReactivo
    @ReactivoId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @est tinyint, @ciclo smallint;

    SELECT @est = EstatusReactivoId, @ciclo = CicloActual
    FROM bdr.Reactivo WITH (UPDLOCK) WHERE ReactivoId = @ReactivoId;

    IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
    IF @est <> 2 RETURN;

    DECLARE @pend int, @concl int;
    SELECT @pend  = COUNT(CASE WHEN EstatusAsignacionId IN (1, 2) THEN 1 END),
           @concl = COUNT(CASE WHEN EstatusAsignacionId = 3 THEN 1 END)
    FROM bdr.ReactivoAsignacion
    WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo;

    DECLARE @nuevo tinyint = CASE WHEN @pend > 0 THEN 2 WHEN @concl > 0 THEN 3 ELSE 1 END;
    IF @nuevo <> @est
        UPDATE bdr.Reactivo SET EstatusReactivoId = @nuevo WHERE ReactivoId = @ReactivoId;
END;
GO

/* 015 redefine este procedimiento con el parametro @Indicaciones: si ejecuta este script, ejecute 015 despues. */
CREATE OR ALTER PROCEDURE bdr.usp_AsignarReactivo
    @ReactivoId     int,
    @JuezUsuarioId  int,
    @AdminUsuarioId int,
    @FechaLimite    date = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF bdr.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede asignar reactivos a jueces.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual
        FROM bdr.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est NOT IN (1, 2)                                              -- RN-03
            THROW 50010, N'Solo se asignan reactivos Registrados o En evaluacion.', 1;
        IF bdr.fn_UsuarioTieneRol(@JuezUsuarioId, 'JUEZ') = 0              -- RN-04
            THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
        IF (SELECT COUNT(*) FROM bdr.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM bdr.ReactivoRespuesta
                          WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)  -- RN-02 / CA-02
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para asignarse.', 1;

        DECLARE @asigId int, @asigEst tinyint;
        SELECT @asigId = AsignacionId, @asigEst = EstatusAsignacionId
        FROM bdr.ReactivoAsignacion
        WHERE ReactivoId = @ReactivoId AND JuezUsuarioId = @JuezUsuarioId AND Ciclo = @ciclo;

        IF @asigId IS NOT NULL AND @asigEst <> 4
            THROW 50013, N'El juez ya tiene una asignacion de este reactivo en el ciclo vigente.', 1;

        IF @asigId IS NOT NULL      -- reasignacion de una asignacion cancelada
            UPDATE bdr.ReactivoAsignacion
            SET EstatusAsignacionId = 1, FechaConclusion = NULL, FechaAsignacion = SYSDATETIME(),
                FechaLimite = @FechaLimite, AsignadoPorUsuarioId = @AdminUsuarioId
            WHERE AsignacionId = @asigId;
        ELSE
            INSERT bdr.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite)
            VALUES (@ReactivoId, @JuezUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite);

        UPDATE bdr.Reactivo SET EstatusReactivoId = 2
        WHERE ReactivoId = @ReactivoId AND EstatusReactivoId = 1;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE bdr.usp_CancelarAsignacion
    @AsignacionId   int,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF bdr.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede cancelar asignaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @reactivo int, @est tinyint;
        SELECT @reactivo = ReactivoId, @est = EstatusAsignacionId
        FROM bdr.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @reactivo IS NULL THROW 50038, N'La asignacion no existe.', 1;
        IF @est NOT IN (1, 2) THROW 50021, N'Solo se cancelan asignaciones pendientes.', 1;

        UPDATE bdr.ReactivoAsignacion SET EstatusAsignacionId = 4 WHERE AsignacionId = @AsignacionId;
        EXEC bdr.usp_RecalcularEstatusReactivo @ReactivoId = @reactivo;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* ---------- Evaluacion del juez ---------- */

/* Guarda avances (RF-14). Los parametros nulos dejan el valor actual. */
CREATE OR ALTER PROCEDURE bdr.usp_GuardarEvaluacion
    @AsignacionId      int,
    @JuezUsuarioId     int,
    @GradoDificultadId tinyint       = NULL,
    @Puntuacion        decimal(4,2)  = NULL,
    @Observacion       nvarchar(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @JuezUsuarioId;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @juez int, @est tinyint;
        SELECT @juez = JuezUsuarioId, @est = EstatusAsignacionId
        FROM bdr.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @juez IS NULL OR @juez <> @JuezUsuarioId                         -- RN-05 / CA-03
            THROW 50002, N'La asignacion no pertenece al juez.', 1;
        IF @est NOT IN (1, 2)                                               -- RN-07
            THROW 50021, N'La evaluacion ya fue concluida o cancelada y no puede modificarse.', 1;

        UPDATE bdr.ReactivoEvaluacion
        SET GradoDificultadId = COALESCE(@GradoDificultadId, GradoDificultadId),
            Puntuacion        = COALESCE(@Puntuacion, Puntuacion),
            Observacion       = COALESCE(@Observacion, Observacion),
            FechaActualizacion = SYSDATETIME()
        WHERE AsignacionId = @AsignacionId;

        IF @@ROWCOUNT = 0
            INSERT bdr.ReactivoEvaluacion (AsignacionId, GradoDificultadId, Puntuacion, Observacion)
            VALUES (@AsignacionId, @GradoDificultadId, @Puntuacion, @Observacion);

        UPDATE bdr.ReactivoAsignacion SET EstatusAsignacionId = 2
        WHERE AsignacionId = @AsignacionId AND EstatusAsignacionId = 1;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Concluye y envia como evaluada (RF-15, RF-16). */
CREATE OR ALTER PROCEDURE bdr.usp_ConcluirEvaluacion
    @AsignacionId  int,
    @JuezUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @JuezUsuarioId;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @juez int, @est tinyint, @reactivo int;
        SELECT @juez = JuezUsuarioId, @est = EstatusAsignacionId, @reactivo = ReactivoId
        FROM bdr.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @juez IS NULL OR @juez <> @JuezUsuarioId                         -- CA-03
            THROW 50002, N'La asignacion no pertenece al juez.', 1;
        IF @est NOT IN (1, 2)
            THROW 50021, N'La evaluacion ya fue concluida o cancelada.', 1;

        IF NOT EXISTS (SELECT 1 FROM bdr.ReactivoEvaluacion              -- RN-06 / CA-04
                       WHERE AsignacionId = @AsignacionId
                         AND GradoDificultadId IS NOT NULL AND Puntuacion IS NOT NULL)
            THROW 50020, N'Para concluir son obligatorios el grado de dificultad y la puntuacion.', 1;

        UPDATE bdr.ReactivoAsignacion
        SET EstatusAsignacionId = 3, FechaConclusion = SYSDATETIME()
        WHERE AsignacionId = @AsignacionId;

        EXEC bdr.usp_RecalcularEstatusReactivo @ReactivoId = @reactivo;    -- CA-05 / CA-06
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* ---------- Evaluaciones (examenes) ---------- */
CREATE OR ALTER PROCEDURE bdr.usp_CrearExamen
    @Clave           nvarchar(30),
    @Nombre          nvarchar(150),
    @Descripcion     nvarchar(500) = NULL,
    @FechaAplicacion date = NULL,
    @UsuarioId       int,
    @ExamenId        int OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    -- El trigger trg_Examen_Reglas tambien lo valida (CA-07)
    IF bdr.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede crear evaluaciones.', 1;

    INSERT bdr.Examen (Clave, Nombre, Descripcion, FechaAplicacion, CreadoPorUsuarioId)
    VALUES (@Clave, @Nombre, @Descripcion, @FechaAplicacion, @UsuarioId);
    SET @ExamenId = SCOPE_IDENTITY();
END;
GO

CREATE OR ALTER PROCEDURE bdr.usp_AgregarReactivoExamen
    @ExamenId   int,
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF bdr.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede seleccionar reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        -- Bloquea primero el reactivo: serializa selecciones simultaneas y evita
        -- interbloqueos con trg_ExamenReactivo_Uso.
        IF NOT EXISTS (SELECT 1 FROM bdr.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId)
            THROW 50038, N'El reactivo no existe.', 1;
        DECLARE @orden smallint = ISNULL((SELECT MAX(Orden) FROM bdr.ExamenReactivo WITH (UPDLOCK, HOLDLOCK)
                                          WHERE ExamenId = @ExamenId), 0) + 1;
        -- Las reglas RN-09, RN-10 y RN-11 las aplica trg_ExamenReactivo_Uso
        INSERT bdr.ExamenReactivo (ExamenId, ReactivoId, Orden, SeleccionadoPorUsuarioId)
        VALUES (@ExamenId, @ReactivoId, @orden, @UsuarioId);
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE bdr.usp_QuitarReactivoExamen
    @ExamenId   int,
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF bdr.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede quitar reactivos.', 1;

    DELETE bdr.ExamenReactivo WHERE ExamenId = @ExamenId AND ReactivoId = @ReactivoId;
    IF @@ROWCOUNT = 0 THROW 50038, N'El reactivo no forma parte de la evaluacion.', 1;
END;
GO

/* Cancela una evaluacion (RF-19, RF-25, CA-10). Los reactivos se liberan y su
   contador baja en 1 (RN-11). Los registros de ExamenReactivo se conservan
   como historia. Cancelar una evaluacion Aplicada depende del parametro
   EXAMEN_CANCELAR_APLICADO. */
CREATE OR ALTER PROCEDURE bdr.usp_CancelarExamen
    @ExamenId  int,
    @UsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF bdr.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede cancelar evaluaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM bdr.Examen WITH (UPDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est = 4     THROW 50036, N'La evaluacion ya esta cancelada.', 1;
        IF @est = 3 AND ISNULL((SELECT TRY_CONVERT(bit, Valor) FROM bdr.Parametro
                                WHERE Clave = 'EXAMEN_CANCELAR_APLICADO'), 0) = 0
            THROW 50037, N'No se permite cancelar evaluaciones ya aplicadas.', 1;

        UPDATE r SET VecesUtilizado = r.VecesUtilizado - 1
        FROM bdr.Reactivo r
        JOIN bdr.ExamenReactivo er ON er.ReactivoId = r.ReactivoId
        WHERE er.ExamenId = @ExamenId AND r.VecesUtilizado > 0;

        UPDATE bdr.Examen
        SET EstatusExamenId = 4, FechaCancelacion = SYSDATETIME()
        WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
