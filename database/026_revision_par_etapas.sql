/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 026 - Revision par, estatus nuevos y etapas de la evaluacion (v2.8)
   Origen   : cambios del area usuaria del 11/12/2026.
     - Roles: el Capturista pasa a ser "Elaborador de reactivos y revisor
       par". El ADMIN elige por usuario: los dos (CAPT), solo Elaborador
       (ELAB) o solo Revisor par (REVPAR). El ADMIN se llama
       "Administrador general" (mismos permisos).
     - Revision par: el ADMIN asigna el reactivo a un revisor par que NO
       es su autor (y no ve quien es). El revisor aprueba (Revisado) o lo
       devuelve con observaciones (sigue Registrado); no edita.
     - Estatus del reactivo: Registrado -> Revisado -> Piloteado ->
       En jueceo -> Validado / No validado (+ Inactivo para bajas).
       Validado o No validado lo decide el ADMIN despues del jueceo.
       Migracion: En evaluacion pasa a En jueceo y Evaluado a Validado
       (mismos ids 2 y 3; solo cambian clave y nombre).
     - La puntuacion del juez deja de ser obligatoria (se conservan las
       ya capturadas, solo como consulta).
     - Etapas de la evaluacion (la misma evaluacion avanza; la avanza el
       ADMIN): Ensamble 0 (cuadernillo de pilotaje, reactivos Revisados)
       -> Pilotaje -> Jueceo (el juez puede editar el reactivo) ->
       Ensamble 1 (cuadernillo final, solo Validados).
       Las evaluaciones que ya existen quedan en Ensamble 1: sus reactivos
       ya estaban evaluados.
   Errores nuevos: 50044 (transicion no permitida, 409),
                   50045 (regla de negocio, 422).
   Redefine objetos de 004, 005, 007, 011, 015 y 019: ejecutelo despues.
   Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* =====================================================================
   1) Roles
   ===================================================================== */
UPDATE dbo.Rol SET Nombre = N'Administrador general' WHERE Clave = 'ADMIN';
-- Repara el nombre si un script anterior se aplicó sin -f 65001 (la Ñ quedaba mal leída).
UPDATE dbo.Rol SET Nombre = N'Diseñador de instrumentos de evaluacion' WHERE Clave = N'DISEÑADOR';
UPDATE dbo.Rol SET Nombre = N'Elaborador de reactivos y revisor par',
                   Descripcion = N'Elabora reactivos y revisa como par los reactivos de otros elaboradores'
WHERE Clave = 'CAPT';
IF NOT EXISTS (SELECT 1 FROM dbo.Rol WHERE Clave = 'ELAB')
    INSERT dbo.Rol (Clave, Nombre, Descripcion)
    VALUES ('ELAB', N'Elaborador de reactivos', N'Elabora reactivos y sus respuestas');
IF NOT EXISTS (SELECT 1 FROM dbo.Rol WHERE Clave = 'REVPAR')
    INSERT dbo.Rol (Clave, Nombre, Descripcion)
    VALUES ('REVPAR', N'Revisor par', N'Revisa los reactivos de otros elaboradores');
GO

/* Funciones de elaborador y de revisor par: CAPT tiene las dos. */
CREATE OR ALTER FUNCTION dbo.fn_EsElaborador (@UsuarioId int)
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN dbo.fn_UsuarioTieneRol(@UsuarioId, 'CAPT') = 1
                  OR dbo.fn_UsuarioTieneRol(@UsuarioId, 'ELAB') = 1 THEN 1 ELSE 0 END;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_EsRevisorPar (@UsuarioId int)
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN dbo.fn_UsuarioTieneRol(@UsuarioId, 'CAPT') = 1
                  OR dbo.fn_UsuarioTieneRol(@UsuarioId, 'REVPAR') = 1 THEN 1 ELSE 0 END;
END;
GO

/* =====================================================================
   2) Estatus del reactivo
   ===================================================================== */
UPDATE dbo.CatEstatusReactivo SET Clave = 'EN_JUECEO', Nombre = N'En jueceo' WHERE EstatusReactivoId = 2;
UPDATE dbo.CatEstatusReactivo SET Clave = 'VALIDADO',  Nombre = N'Validado'  WHERE EstatusReactivoId = 3;
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo WHERE EstatusReactivoId = 5)
    INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES (5, 'REVISADO', N'Revisado');
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo WHERE EstatusReactivoId = 6)
    INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES (6, 'PILOTEADO', N'Piloteado');
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo WHERE EstatusReactivoId = 7)
    INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES (7, 'NO_VALIDADO', N'No validado');
GO

/* =====================================================================
   3) Etapas de la evaluacion
   ===================================================================== */
IF OBJECT_ID(N'dbo.CatEtapaExamen', N'U') IS NULL
CREATE TABLE dbo.CatEtapaExamen (
    EtapaExamenId tinyint      NOT NULL,
    Clave         varchar(20)  NOT NULL,
    Nombre        nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEtapaExamen PRIMARY KEY (EtapaExamenId),
    CONSTRAINT UQ_CatEtapaExamen_Clave UNIQUE (Clave)
);
GO
IF NOT EXISTS (SELECT 1 FROM dbo.CatEtapaExamen)
INSERT dbo.CatEtapaExamen (EtapaExamenId, Clave, Nombre) VALUES
 (0, 'ENSAMBLE_0', N'Ensamble 0'),
 (1, 'PILOTAJE',   N'Pilotaje'),
 (2, 'JUECEO',     N'Jueceo'),
 (3, 'ENSAMBLE_1', N'Ensamble 1');
GO

IF COL_LENGTH(N'dbo.Examen', N'EtapaExamenId') IS NULL
BEGIN
    ALTER TABLE dbo.Examen ADD EtapaExamenId tinyint NOT NULL
        CONSTRAINT DF_Examen_Etapa DEFAULT (0)
        CONSTRAINT FK_Examen_Etapa REFERENCES dbo.CatEtapaExamen (EtapaExamenId);
    -- Las evaluaciones anteriores se armaron con reactivos ya evaluados: quedan en el cuadernillo final.
    EXEC (N'UPDATE dbo.Examen SET EtapaExamenId = 3;');
END;
GO

/* =====================================================================
   4) Revision par
   ===================================================================== */
IF OBJECT_ID(N'dbo.CatEstatusRevisionPar', N'U') IS NULL
CREATE TABLE dbo.CatEstatusRevisionPar (
    EstatusRevisionParId tinyint      NOT NULL,
    Clave                varchar(20)  NOT NULL,
    Nombre               nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusRevisionPar PRIMARY KEY (EstatusRevisionParId),
    CONSTRAINT UQ_CatEstatusRevisionPar_Clave UNIQUE (Clave)
);
GO
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusRevisionPar)
INSERT dbo.CatEstatusRevisionPar (EstatusRevisionParId, Clave, Nombre) VALUES
 (1, 'ASIGNADA',  N'Asignada'),
 (2, 'APROBADA',  N'Aprobada'),
 (3, 'DEVUELTA',  N'Devuelta con observaciones'),
 (4, 'CANCELADA', N'Cancelada');
GO

/* Las observaciones van en claro, igual que la observacion del juez: son
   comentarios de trabajo, no contenido del reactivo. */
IF OBJECT_ID(N'dbo.RevisionPar', N'U') IS NULL
CREATE TABLE dbo.RevisionPar (
    RevisionParId        int IDENTITY(1,1) NOT NULL,
    ReactivoId           int            NOT NULL,
    RevisorUsuarioId     int            NOT NULL,
    AsignadoPorUsuarioId int            NOT NULL,
    Ciclo                smallint       NOT NULL,
    EstatusRevisionParId tinyint        NOT NULL CONSTRAINT DF_RevisionPar_Estatus DEFAULT (1),
    FechaAsignacion      datetime2(0)   NOT NULL CONSTRAINT DF_RevisionPar_Fecha DEFAULT (SYSDATETIME()),
    FechaLimite          date           NULL,
    FechaConclusion      datetime2(0)   NULL,
    Observaciones        nvarchar(2000) NULL,
    CONSTRAINT PK_RevisionPar PRIMARY KEY (RevisionParId),
    CONSTRAINT FK_RevisionPar_Reactivo FOREIGN KEY (ReactivoId)           REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_RevisionPar_Revisor  FOREIGN KEY (RevisorUsuarioId)     REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_RevisionPar_Admin    FOREIGN KEY (AsignadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_RevisionPar_Estatus  FOREIGN KEY (EstatusRevisionParId) REFERENCES dbo.CatEstatusRevisionPar (EstatusRevisionParId),
    CONSTRAINT CK_RevisionPar_Conclusion CHECK (EstatusRevisionParId IN (1, 4) OR FechaConclusion IS NOT NULL),
    CONSTRAINT CK_RevisionPar_Devuelta CHECK (EstatusRevisionParId <> 3 OR Observaciones IS NOT NULL)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RevisionPar_Revisor')
    CREATE INDEX IX_RevisionPar_Revisor ON dbo.RevisionPar (RevisorUsuarioId, EstatusRevisionParId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RevisionPar_Reactivo')
    CREATE INDEX IX_RevisionPar_Reactivo ON dbo.RevisionPar (ReactivoId, Ciclo);
-- Una sola revision pendiente por reactivo.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_RevisionPar_Pendiente')
    CREATE UNIQUE INDEX UX_RevisionPar_Pendiente ON dbo.RevisionPar (ReactivoId) WHERE EstatusRevisionParId = 1;
GO

/* El revisor nunca es el autor y debe tener la funcion de revisor par. */
CREATE OR ALTER TRIGGER dbo.trg_RevisionPar_Reglas
ON dbo.RevisionPar AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted d LEFT JOIN inserted i ON i.RevisionParId = d.RevisionParId
               WHERE i.RevisionParId IS NULL)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50044, N'Las revisiones par no se eliminan.', 1;
    END;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               WHERE r.CreadoPorUsuarioId = i.RevisorUsuarioId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50045, N'El revisor par no puede revisar sus propios reactivos.', 1;
    END;
    IF EXISTS (SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
               WHERE d.RevisionParId IS NULL AND dbo.fn_EsRevisorPar(i.RevisorUsuarioId) = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50045, N'El usuario no es un revisor par activo.', 1;
    END;
    -- Una revision concluida o cancelada no se reabre.
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.RevisionParId = i.RevisionParId
               WHERE d.EstatusRevisionParId <> 1 AND i.EstatusRevisionParId <> d.EstatusRevisionParId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50044, N'La revision par ya fue concluida o cancelada.', 1;
    END;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_RevisionPar_Bitacora
ON dbo.RevisionPar AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = i.RevisionParId, i.ReactivoId,
               Accion = CASE WHEN d.RevisionParId IS NULL THEN 'ASIGNACION' ELSE 'ESTATUS' END,
               iRev = i.RevisorUsuarioId, dRev = d.RevisorUsuarioId,
               iEst = i.EstatusRevisionParId, dEst = d.EstatusRevisionParId,
               iObs = i.Observaciones, dObs = d.Observaciones
        FROM inserted i
        LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'RevisionPar', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'RevisorUsuarioId' AS Campo, CONVERT(nvarchar(max), dRev) AS Ant, CONVERT(nvarchar(max), iRev) AS Nuevo
        FROM x WHERE ISNULL(iRev, -1) <> ISNULL(dRev, -1)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'EstatusRevisionParId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Observaciones', dObs, iObs
        FROM x WHERE ISNULL(iObs, N'') <> ISNULL(dObs, N'')
    ) q;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_AsignarRevisionPar
    @ReactivoId       int,
    @RevisorUsuarioId int,
    @AdminUsuarioId   int,
    @FechaLimite      date = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general asigna revisiones par.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint, @autor int;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual, @autor = CreadoPorUsuarioId
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est <> 1 THROW 50044, N'Solo se envian a revision par reactivos Registrados.', 1;
        IF @autor = @RevisorUsuarioId THROW 50045, N'El revisor par no puede revisar sus propios reactivos.', 1;
        IF dbo.fn_EsRevisorPar(@RevisorUsuarioId) = 0 THROW 50045, N'El usuario no es un revisor par activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para revisarse.', 1;
        IF EXISTS (SELECT 1 FROM dbo.RevisionPar WHERE ReactivoId = @ReactivoId AND EstatusRevisionParId = 1)
            THROW 50044, N'El reactivo ya tiene una revision par pendiente.', 1;

        INSERT dbo.RevisionPar (ReactivoId, RevisorUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite)
        VALUES (@ReactivoId, @RevisorUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite);
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* El revisor aprueba (el reactivo pasa a Revisado) o devuelve con observaciones (sigue Registrado). */
CREATE OR ALTER PROCEDURE dbo.usp_ConcluirRevisionPar
    @RevisionParId    int,
    @RevisorUsuarioId int,
    @Aprobada         bit,
    @Observaciones    nvarchar(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @RevisorUsuarioId;
    SET @Observaciones = NULLIF(LTRIM(RTRIM(@Observaciones)), N'');

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @rev int, @est tinyint, @reactivo int;
        SELECT @rev = RevisorUsuarioId, @est = EstatusRevisionParId, @reactivo = ReactivoId
        FROM dbo.RevisionPar WITH (UPDLOCK) WHERE RevisionParId = @RevisionParId;

        IF @rev IS NULL OR @rev <> @RevisorUsuarioId THROW 50002, N'La revision par no le pertenece.', 1;
        IF @est <> 1 THROW 50044, N'La revision par ya fue concluida o cancelada.', 1;
        IF @Aprobada = 0 AND @Observaciones IS NULL
            THROW 50045, N'Para devolver el reactivo escriba las observaciones para el elaborador.', 1;
        IF (SELECT EstatusReactivoId FROM dbo.Reactivo WITH (UPDLOCK) WHERE ReactivoId = @reactivo) <> 1
            THROW 50044, N'El reactivo ya no esta Registrado.', 1;

        UPDATE dbo.RevisionPar
        SET EstatusRevisionParId = CASE WHEN @Aprobada = 1 THEN 2 ELSE 3 END,
            Observaciones = @Observaciones, FechaConclusion = SYSDATETIME()
        WHERE RevisionParId = @RevisionParId;

        IF @Aprobada = 1
            UPDATE dbo.Reactivo SET EstatusReactivoId = 5 WHERE ReactivoId = @reactivo;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CancelarRevisionPar
    @RevisionParId  int,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general cancela revisiones par.', 1;

    DECLARE @est tinyint;
    SELECT @est = EstatusRevisionParId FROM dbo.RevisionPar WHERE RevisionParId = @RevisionParId;
    IF @est IS NULL THROW 50038, N'La revision par no existe.', 1;
    IF @est <> 1 THROW 50044, N'Solo se cancelan revisiones pendientes.', 1;

    UPDATE dbo.RevisionPar SET EstatusRevisionParId = 4 WHERE RevisionParId = @RevisionParId;
END;
GO

/* =====================================================================
   5) Jueceo: asignacion, conclusion y dictamen del ADMIN
   ===================================================================== */

/* Con pendientes: En jueceo. Sin pendientes: sigue En jueceo hasta que el ADMIN dictamine,
   salvo que todas se cancelaran: entonces regresa a Piloteado. */
CREATE OR ALTER PROCEDURE dbo.usp_RecalcularEstatusReactivo
    @ReactivoId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @est tinyint, @ciclo smallint;

    SELECT @est = EstatusReactivoId, @ciclo = CicloActual
    FROM dbo.Reactivo WITH (UPDLOCK) WHERE ReactivoId = @ReactivoId;

    IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
    IF @est <> 2 RETURN;

    IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion
                   WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo AND EstatusAsignacionId <> 4)
        UPDATE dbo.Reactivo SET EstatusReactivoId = 6 WHERE ReactivoId = @ReactivoId;
END;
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
        IF @est NOT IN (6, 2)
            THROW 50010, N'Solo se envian a jueceo reactivos Piloteados o En jueceo.', 1;
        IF dbo.fn_UsuarioTieneRol(@JuezUsuarioId, 'JUEZ') = 0
            THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta
                          WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para asignarse.', 1;

        DECLARE @asigId int, @asigEst tinyint;
        SELECT @asigId = AsignacionId, @asigEst = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion
        WHERE ReactivoId = @ReactivoId AND JuezUsuarioId = @JuezUsuarioId AND Ciclo = @ciclo;

        IF @asigId IS NOT NULL AND @asigEst <> 4
            THROW 50013, N'El juez ya tiene una asignacion de este reactivo en el ciclo vigente.', 1;

        IF @asigId IS NOT NULL
            UPDATE dbo.ReactivoAsignacion
            SET EstatusAsignacionId = 1, FechaConclusion = NULL, FechaAsignacion = SYSDATETIME(),
                FechaLimite = @FechaLimite, Indicaciones = @Indicaciones, AsignadoPorUsuarioId = @AdminUsuarioId
            WHERE AsignacionId = @asigId;
        ELSE
            INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite, Indicaciones)
            VALUES (@ReactivoId, @JuezUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite, @Indicaciones);

        UPDATE dbo.Reactivo SET EstatusReactivoId = 2
        WHERE ReactivoId = @ReactivoId AND EstatusReactivoId = 6;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Para concluir basta el grado de dificultad: la puntuacion ya no se pide. */
CREATE OR ALTER PROCEDURE dbo.usp_ConcluirEvaluacion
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
        FROM dbo.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @juez IS NULL OR @juez <> @JuezUsuarioId
            THROW 50002, N'La asignacion no pertenece al juez.', 1;
        IF @est NOT IN (1, 2)
            THROW 50021, N'La evaluacion ya fue concluida o cancelada.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion
                       WHERE AsignacionId = @AsignacionId AND GradoDificultadId IS NOT NULL)
            THROW 50020, N'Para concluir es obligatorio el grado de dificultad.', 1;

        UPDATE dbo.ReactivoAsignacion
        SET EstatusAsignacionId = 3, FechaConclusion = SYSDATETIME()
        WHERE AsignacionId = @AsignacionId;

        EXEC dbo.usp_RecalcularEstatusReactivo @ReactivoId = @reactivo;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Validado o No validado: lo decide el ADMIN cuando ya no hay jueces pendientes. */
CREATE OR ALTER PROCEDURE dbo.usp_DictaminarReactivo
    @ReactivoId     int,
    @Validado       bit,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general valida reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est <> 2 THROW 50044, N'Solo se valida un reactivo En jueceo.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion
                   WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo AND EstatusAsignacionId IN (1, 2))
            THROW 50044, N'Aun hay jueces con la evaluacion pendiente.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion
                       WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo AND EstatusAsignacionId = 3)
            THROW 50044, N'Ningun juez ha concluido la evaluacion del reactivo.', 1;

        UPDATE dbo.Reactivo SET EstatusReactivoId = CASE WHEN @Validado = 1 THEN 3 ELSE 7 END
        WHERE ReactivoId = @ReactivoId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Reglas de la asignacion (de 007), con los estatus nuevos y sin la puntuacion obligatoria. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Reglas
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @nuevas TABLE (AsignacionId int PRIMARY KEY);
    INSERT @nuevas (AsignacionId)
    SELECT i.AsignacionId
    FROM inserted i
    LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
    WHERE d.AsignacionId IS NULL
       OR (d.EstatusAsignacionId = 4 AND i.EstatusAsignacionId <> 4);

    IF EXISTS (SELECT 1 FROM inserted i JOIN @nuevas n ON n.AsignacionId = i.AsignacionId
               WHERE dbo.fn_UsuarioTieneRol(i.AsignadoPorUsuarioId, 'ADMIN') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un administrador puede asignar reactivos a jueces.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i JOIN @nuevas n ON n.AsignacionId = i.AsignacionId
               WHERE dbo.fn_UsuarioTieneRol(i.JuezUsuarioId, 'JUEZ') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i JOIN @nuevas n ON n.AsignacionId = i.AsignacionId
               JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               WHERE r.EstatusReactivoId NOT IN (6, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50010, N'Solo se envian a jueceo reactivos Piloteados o En jueceo.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE (d.AsignacionId IS NULL AND i.EstatusAsignacionId = 3)
                  OR (d.EstatusAsignacionId = 3 AND i.EstatusAsignacionId <> 3))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'Una asignacion concluida no puede crearse ni reabrirse.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE i.EstatusAsignacionId = 3 AND d.EstatusAsignacionId <> 3
                 AND NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion e
                                 WHERE e.AsignacionId = i.AsignacionId AND e.GradoDificultadId IS NOT NULL))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50020, N'Para concluir es obligatorio el grado de dificultad.', 1;
    END;
END;
GO

/* =====================================================================
   6) Contenido de solo lectura (RN-12) segun la etapa
      Un reactivo en una evaluacion vigente es de solo lectura, salvo en la
      etapa de Jueceo (el juez lo edita). Si cambia el contenido de un
      reactivo Revisado, Validado o No validado, regresa a Registrado y
      abre un ciclo nuevo (debe revisarse otra vez).
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_Reactivo_Reglas
ON dbo.Reactivo AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c TABLE (ReactivoId int PRIMARY KEY, EstAnt tinyint, EstNuevo tinyint);

    INSERT @c (ReactivoId, EstAnt, EstNuevo)
    SELECT i.ReactivoId, d.EstatusReactivoId, i.EstatusReactivoId
    FROM inserted i
    JOIN deleted d ON d.ReactivoId = i.ReactivoId
    WHERE i.Clave <> d.Clave
       OR i.AreaId <> d.AreaId
       OR i.DescripcionHmac <> d.DescripcionHmac
       OR ISNULL(i.ArgumentacionHmac, 0x) <> ISNULL(d.ArgumentacionHmac, 0x)
       OR ISNULL(i.ImagenHmac, 0x) <> ISNULL(d.ImagenHmac, 0x);

    IF EXISTS (
        SELECT 1 FROM @c c
        WHERE EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                      JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = c.ReactivoId AND e.EstatusExamenId <> 4 AND e.EtapaExamenId <> 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @c c ON c.ReactivoId = r.ReactivoId
    WHERE c.EstAnt IN (3, 5, 7) AND c.EstNuevo = c.EstAnt;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Respuesta_Reglas
ON dbo.ReactivoRespuesta AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ids TABLE (ReactivoId int PRIMARY KEY);
    INSERT @ids (ReactivoId)
    SELECT i.ReactivoId FROM inserted i
    WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.RespuestaId = i.RespuestaId)
    UNION
    SELECT d.ReactivoId FROM deleted d
    WHERE NOT EXISTS (SELECT 1 FROM inserted i WHERE i.RespuestaId = d.RespuestaId)
    UNION
    SELECT i.ReactivoId FROM inserted i
    JOIN deleted d ON d.RespuestaId = i.RespuestaId
    WHERE ISNULL(i.TextoHmac, 0x) <> ISNULL(d.TextoHmac, 0x)
       OR ISNULL(i.ImagenHmac, 0x) <> ISNULL(d.ImagenHmac, 0x)
       OR i.EsCorrecta <> d.EsCorrecta
       OR i.Orden <> d.Orden;

    IF EXISTS (
        SELECT 1 FROM @ids t
        WHERE EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                      JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = t.ReactivoId AND e.EstatusExamenId <> 4 AND e.EtapaExamenId <> 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @ids t ON t.ReactivoId = r.ReactivoId
    WHERE r.EstatusReactivoId IN (3, 5, 7);
END;
GO

/* Baja logica: el elaborador, sus Registrados; el ADMIN, los que no estan en proceso. */
CREATE OR ALTER PROCEDURE dbo.usp_InactivarReactivo
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    DECLARE @esAdmin bit = dbo.fn_UsuarioTieneRol(@UsuarioId, 'ADMIN');
    IF @esAdmin = 0 AND dbo.fn_EsElaborador(@UsuarioId) = 0
        THROW 50001, N'Solo el administrador general o un elaborador puede dar de baja reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @creador int;
        SELECT @est = EstatusReactivoId, @creador = CreadoPorUsuarioId
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @esAdmin = 0 AND (@creador <> @UsuarioId OR @est <> 1)
            THROW 50001, N'El elaborador solo da de baja sus propios reactivos en estatus Registrado.', 1;
        IF @est NOT IN (1, 3, 5, 7)
            THROW 50010, N'Solo se da de baja un reactivo Registrado, Revisado, Validado o No validado.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                   JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                   WHERE er.ReactivoId = @ReactivoId AND e.EstatusExamenId <> 4)
            THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;

        UPDATE dbo.RevisionPar SET EstatusRevisionParId = 4
        WHERE ReactivoId = @ReactivoId AND EstatusRevisionParId = 1;
        UPDATE dbo.Reactivo SET EstatusReactivoId = 4 WHERE ReactivoId = @ReactivoId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* =====================================================================
   7) Evaluaciones: seleccion por etapa, estatus y avance de etapa
   ===================================================================== */

/* Disponibles para el Diseñador: Revisados (Ensamble 0) y Validados (Ensamble 1)
   que no estan en otra evaluacion vigente. La API filtra por la etapa. */
CREATE OR ALTER VIEW dbo.vw_ReactivosDisponibles
AS
SELECT ReactivoId, Clave, AreaId, Area, VecesUtilizado, CicloActual,
       JuecesConcluidos, PuntuacionPromedio, DificultadPromedio, EnExamenVigente, EstatusReactivoId
FROM dbo.vw_ReactivoResumen
WHERE EstatusReactivoId IN (3, 5) AND EnExamenVigente = 0;
GO

CREATE OR ALTER TRIGGER dbo.trg_ExamenReactivo_Uso
ON dbo.ExamenReactivo AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Selecciona el DISEÑADOR; el ADMIN solo quita (los No validados al pasar a Ensamble 1).
    IF EXISTS (SELECT 1 FROM inserted
               WHERE dbo.fn_UsuarioTieneRol(SeleccionadoPorUsuarioId, 'DISEÑADOR') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede seleccionar reactivos.', 1;
    END;

    -- Solo se agregan o quitan reactivos en Ensamble 0 o Ensamble 1, Borrador o Programado.
    -- El paso a Ensamble 1 quita los No validados con la evaluacion aun en Jueceo (SESSION_CONTEXT).
    IF EXISTS (
        SELECT 1
        FROM (SELECT ExamenId FROM inserted UNION SELECT ExamenId FROM deleted) t
        JOIN dbo.Examen e ON e.ExamenId = t.ExamenId
        WHERE e.EstatusExamenId NOT IN (1, 2)
           OR (e.EtapaExamenId NOT IN (0, 3) AND ISNULL(TRY_CONVERT(bit, SESSION_CONTEXT(N'AvanceEtapa')), 0) = 0))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50034, N'La evaluacion no admite cambios de reactivos en su etapa o estatus actual.', 1;
    END;

    -- Ensamble 0: reactivos Revisados. Ensamble 1: solo Validados.
    IF EXISTS (SELECT 1 FROM inserted i
               JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               JOIN dbo.Examen e ON e.ExamenId = i.ExamenId
               WHERE (e.EtapaExamenId = 0 AND r.EstatusReactivoId <> 5)
                  OR (e.EtapaExamenId = 3 AND r.EstatusReactivoId <> 3))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50031, N'En Ensamble 0 solo se seleccionan reactivos Revisados; en Ensamble 1, solo Validados.', 1;
    END;

    UPDATE r
    SET VecesUtilizado = r.VecesUtilizado + ISNULL(a.N, 0) - ISNULL(b.N, 0)
    FROM dbo.Reactivo r
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM inserted GROUP BY ReactivoId) a ON a.ReactivoId = r.ReactivoId
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM deleted  GROUP BY ReactivoId) b ON b.ReactivoId = r.ReactivoId
    WHERE a.ReactivoId IS NOT NULL OR b.ReactivoId IS NOT NULL;

    IF EXISTS (
        SELECT 1 FROM inserted i
        WHERE (SELECT COUNT(*)
               FROM dbo.ExamenReactivo er
               JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
               WHERE er.ReactivoId = i.ReactivoId AND e.EstatusExamenId <> 4) > 1)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50033, N'El reactivo ya forma parte de otra evaluacion vigente.', 1;
    END;
END;
GO

/* Programar y aplicar es solo del cuadernillo final (Ensamble 1). */
CREATE OR ALTER PROCEDURE dbo.usp_CambiarEstatusExamen
    @ExamenId   int,
    @UsuarioId  int,
    @EstatusId  tinyint
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede cambiar el estatus de evaluaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @etapa tinyint;
        SELECT @est = EstatusExamenId, @etapa = EtapaExamenId
        FROM dbo.Examen WITH (UPDLOCK, HOLDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @EstatusId = 4 THROW 50042, N'Para cancelar una evaluacion use la cancelacion.', 1;
        IF @etapa <> 3 THROW 50042, N'Solo el cuadernillo final (Ensamble 1) se programa o se aplica.', 1;
        IF NOT ((@est = 1 AND @EstatusId = 2) OR (@est = 2 AND @EstatusId IN (1, 3)))
            THROW 50042, N'La transicion de estatus solicitada no esta permitida.', 1;
        IF @EstatusId = 2 AND NOT EXISTS (SELECT 1 FROM dbo.ExamenReactivo WHERE ExamenId = @ExamenId)
            THROW 50043, N'La evaluacion necesita al menos un reactivo para programarse.', 1;

        UPDATE dbo.Examen SET EstatusExamenId = @EstatusId WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* El ADMIN avanza la evaluacion una etapa:
     Ensamble 0 -> Pilotaje : al menos un reactivo, todos Revisados.
     Pilotaje   -> Jueceo   : sus reactivos Revisados pasan a Piloteado.
     Jueceo     -> Ensamble 1 : todos dictaminados; los No validados salen del cuadernillo. */
CREATE OR ALTER PROCEDURE dbo.usp_AvanzarEtapaExamen
    @ExamenId       int,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general avanza la etapa de una evaluacion.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @etapa tinyint;
        SELECT @est = EstatusExamenId, @etapa = EtapaExamenId
        FROM dbo.Examen WITH (UPDLOCK, HOLDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est <> 1 THROW 50044, N'Solo avanza de etapa una evaluacion en Borrador.', 1;
        IF @etapa = 3 THROW 50044, N'La evaluacion ya esta en Ensamble 1, la ultima etapa.', 1;

        IF @etapa = 0
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.ExamenReactivo WHERE ExamenId = @ExamenId)
                THROW 50043, N'El Ensamble 0 necesita al menos un reactivo para pasar a Pilotaje.', 1;
            IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
                       WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId <> 5)
                THROW 50044, N'Todos los reactivos del Ensamble 0 deben estar Revisados.', 1;
        END
        ELSE IF @etapa = 1
        BEGIN
            UPDATE r SET EstatusReactivoId = 6
            FROM dbo.Reactivo r JOIN dbo.ExamenReactivo er ON er.ReactivoId = r.ReactivoId
            WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId = 5;
        END
        ELSE
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
                       WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId NOT IN (3, 7))
                THROW 50044, N'Todos los reactivos deben estar Validados o No validados para pasar a Ensamble 1.', 1;

            EXEC sp_set_session_context N'AvanceEtapa', 1;
            DELETE er FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
            WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId = 7;
            EXEC sp_set_session_context N'AvanceEtapa', 0;
        END;

        UPDATE dbo.Examen SET EtapaExamenId = @etapa + 1 WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        EXEC sp_set_session_context N'AvanceEtapa', 0;
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Bitacora de la evaluacion (de 004) mas el cambio de etapa. */
CREATE OR ALTER TRIGGER dbo.trg_Examen_Bitacora
ON dbo.Examen AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = i.ExamenId,
               Accion = CASE WHEN d.ExamenId IS NULL THEN 'INSERT' ELSE 'UPDATE' END,
               iClave = i.Clave,  dClave = d.Clave,
               iNom   = i.Nombre, dNom   = d.Nombre,
               iDesc  = i.Descripcion, dDesc = d.Descripcion,
               iFecha = i.FechaAplicacion, dFecha = d.FechaAplicacion,
               iEst   = i.EstatusExamenId, dEst = d.EstatusExamenId,
               iEtapa = i.EtapaExamenId, dEtapa = d.EtapaExamenId
        FROM inserted i
        LEFT JOIN deleted d ON d.ExamenId = i.ExamenId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Examen', Id, NULL, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, Accion, N'Clave' AS Campo, CONVERT(nvarchar(max), dClave) AS Ant, CONVERT(nvarchar(max), iClave) AS Nuevo
        FROM x WHERE ISNULL(iClave, N'') <> ISNULL(dClave, N'')
        UNION ALL
        SELECT Id, Accion, N'Nombre', CONVERT(nvarchar(max), dNom), CONVERT(nvarchar(max), iNom)
        FROM x WHERE ISNULL(iNom, N'') <> ISNULL(dNom, N'')
        UNION ALL
        SELECT Id, Accion, N'Descripcion', CONVERT(nvarchar(max), dDesc), CONVERT(nvarchar(max), iDesc)
        FROM x WHERE ISNULL(iDesc, N'') <> ISNULL(dDesc, N'')
        UNION ALL
        SELECT Id, Accion, N'FechaAplicacion', CONVERT(nvarchar(max), dFecha, 23), CONVERT(nvarchar(max), iFecha, 23)
        FROM x WHERE ISNULL(iFecha, '19000101') <> ISNULL(dFecha, '19000101')
        UNION ALL
        SELECT Id, Accion, N'EstatusExamenId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, Accion, N'EtapaExamenId', CONVERT(nvarchar(max), dEtapa), CONVERT(nvarchar(max), iEtapa)
        FROM x WHERE ISNULL(iEtapa, 255) <> ISNULL(dEtapa, 255)
    ) q;
END;
GO

/* =====================================================================
   8) Comprobacion
   ===================================================================== */
SELECT Clave, Nombre FROM dbo.Rol ORDER BY RolId;
SELECT EstatusReactivoId, Clave, Nombre FROM dbo.CatEstatusReactivo ORDER BY EstatusReactivoId;
SELECT EtapaExamenId, Nombre, Evaluaciones = (SELECT COUNT(*) FROM dbo.Examen e WHERE e.EtapaExamenId = c.EtapaExamenId)
FROM dbo.CatEtapaExamen c ORDER BY EtapaExamenId;
GO
