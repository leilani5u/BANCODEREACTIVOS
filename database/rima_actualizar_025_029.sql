/* =====================================================================
   SBR - Actualizacion de ReactivosRIMA (DELFIN) con los scripts 025 a 029
   Para una base ReactivosRIMA que ya tiene los objetos hasta el 024
   (compruebelo antes con scripts\faltantes-rima.sql, que solo lee).
   Es la concatenacion de 025, 026, 027, 028 y 029 con USE ReactivosRIMA
   en lugar de USE BancoReactivos. Cada script es idempotente: si una
   ejecucion anterior se detuvo a medias, se puede volver a correr completo.
   Ejecutar con: sqlcmd -S DELFIN.seg.guanajuato.gob.mx -d ReactivosRIMA ... -I -f 65001 -b -i rima_actualizar_025_029.sql
   ===================================================================== */

/* ===== 025 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 025 - Linaje de reactivos y revision con IA para jueces (v2.7)
   Origen   : decision del area usuaria del 10/12/2026.
              "El linaje como en el ejemplo, con versiones completas,
               variantes y eventos". Lo ven el ADMIN y el capturista
              duenio del reactivo; el juez no (no debe saber quien lo
              escribio).
   Contenido:
     1) dbo.Reactivo.ReactivoOrigenId : de que reactivo es variante
        (boton "Crear variante"). Nulo en los reactivos originales.
     2) dbo.ReactivoVersion : copia completa del contenido cada vez que
        cambia (alta, edicion del capturista o ADMIN, cambio del juez).
        El contenido va CIFRADO con la llave de datos del propio
        reactivo (campo 6 = ReactivoVersion en la API); la rotacion de
        llaves no la toca porque la llave de datos no cambia, solo se
        reenvuelve. Solo insercion: es constancia, como la bitacora.
        Resumen guarda NOMBRES de campos cambiados, nunca contenido.
     3) Parametro IA_JUEZ_HABILITADA (0 por omision): revision del
        reactivo con IA para el juez. ENVIA EL CONTENIDO DEL REACTIVO a
        Azure OpenAI, a diferencia del alta (solo textos del catalogo,
        decision del 09/12/2026). Encenderlo requiere autorizacion del
        area; el ADMIN lo cambia en Administracion > Asistente IA.
   Los reactivos capturados antes de este script no tienen versiones:
   la API guarda su estado actual como version "INICIAL" la primera vez
   que se modifican.
   Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* 1) Origen de las variantes */
IF COL_LENGTH(N'dbo.Reactivo', N'ReactivoOrigenId') IS NULL
    ALTER TABLE dbo.Reactivo ADD ReactivoOrigenId int NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_Reactivo_Origen')
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Origen
        FOREIGN KEY (ReactivoOrigenId) REFERENCES dbo.Reactivo (ReactivoId);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reactivo_Origen' AND object_id = OBJECT_ID(N'dbo.Reactivo'))
    CREATE INDEX IX_Reactivo_Origen ON dbo.Reactivo (ReactivoOrigenId) WHERE ReactivoOrigenId IS NOT NULL;
GO

/* 2) Versiones completas del contenido */
IF OBJECT_ID(N'dbo.ReactivoVersion', N'U') IS NULL
CREATE TABLE dbo.ReactivoVersion (
    VersionId         int IDENTITY(1,1) NOT NULL,
    ReactivoId        int            NOT NULL,
    NumeroVersion     smallint       NOT NULL,
    Ciclo             smallint       NOT NULL,
    Motivo            varchar(10)    NOT NULL,
    Resumen           nvarchar(400)  NULL,
    ContenidoCifrado  varbinary(max) NOT NULL,
    ContenidoHmac     binary(32)     NOT NULL,
    UsuarioId         int            NOT NULL,
    FechaVersion      datetime2(0)   NOT NULL CONSTRAINT DF_ReactivoVersion_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ReactivoVersion PRIMARY KEY (VersionId),
    CONSTRAINT UQ_ReactivoVersion_Numero UNIQUE (ReactivoId, NumeroVersion),
    CONSTRAINT FK_ReactivoVersion_Reactivo FOREIGN KEY (ReactivoId) REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_ReactivoVersion_Usuario  FOREIGN KEY (UsuarioId)  REFERENCES dbo.Usuario (UsuarioId),
    /* ALTA: primera version. VARIANTE: alta como variante de otro reactivo.
       EDICION: capturista o ADMIN. JUEZ: cambio del juez al evaluar.
       INICIAL: estado de un reactivo anterior a este script. */
    CONSTRAINT CK_ReactivoVersion_Motivo CHECK (Motivo IN ('ALTA', 'VARIANTE', 'EDICION', 'JUEZ', 'INICIAL'))
);
GO

/* La version es constancia: no se modifica ni se borra. */
CREATE OR ALTER TRIGGER dbo.trg_ReactivoVersion_SoloInsercion
ON dbo.ReactivoVersion
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 51025, N'Las versiones de un reactivo no se pueden modificar ni borrar.', 1;
END;
GO

/* 3) Revision con IA para el juez: apagada hasta que el area la autorice */
INSERT dbo.Parametro (Clave, Valor, Descripcion)
SELECT N'IA_JUEZ_HABILITADA', N'0',
       N'Revision de reactivos con IA para el juez (1 = encendido). Envia el contenido del reactivo a Azure OpenAI.'
WHERE NOT EXISTS (SELECT 1 FROM dbo.Parametro WHERE Clave = N'IA_JUEZ_HABILITADA');
GO

PRINT '--- Linaje de reactivos ---';
SELECT ConOrigen = (SELECT COUNT(*) FROM dbo.Reactivo WHERE ReactivoOrigenId IS NOT NULL),
       Versiones = (SELECT COUNT(*) FROM dbo.ReactivoVersion),
       IaJuez    = (SELECT Valor FROM dbo.Parametro WHERE Clave = N'IA_JUEZ_HABILITADA');
GO

/* ===== 026 ===== */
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
USE ReactivosRIMA;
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

/* ===== 027 ===== */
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

/* ===== 028 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 028 - Conflicto de interes del juez (v2.10)
   Origen   : reunion con el area usuaria del 15/12/2026.
     - "Los jueces pueden ser tambien elaboradores, pero no pueden juecear
       instrumentos en los que hayan colaborado."
     - Colaboro en el instrumento quien elaboro o reviso como par (revision
       no cancelada) el reactivo o cualquier otro reactivo de la misma
       evaluacion vigente (no cancelada).
     - La regla esta en un trigger de dbo.ReactivoAsignacion: cubre la
       asignacion y la reasignacion (las dos usan usp_AsignarReactivo).
     - dbo.fn_ColaboradoresInstrumento sirve tambien para consultar quien
       no puede juecear un reactivo.
   Requiere 026. Idempotente. Ejecutar con: sqlcmd ... -I -f 65001
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID(N'dbo.RevisionPar', N'U') IS NULL
    THROW 50000, N'Falta el script 026 (revision par y etapas).', 1;
GO

/* Quienes colaboraron en el instrumento del reactivo: el reactivo mismo y
   los demas reactivos de sus evaluaciones vigentes. */
CREATE OR ALTER FUNCTION dbo.fn_ColaboradoresInstrumento (@ReactivoId int)
RETURNS TABLE
AS
RETURN
    WITH Instrumento AS (
        SELECT @ReactivoId AS ReactivoId
        UNION
        SELECT er2.ReactivoId
        FROM dbo.ExamenReactivo er
        JOIN dbo.Examen e ON e.ExamenId = er.ExamenId AND e.EstatusExamenId <> 4
        JOIN dbo.ExamenReactivo er2 ON er2.ExamenId = er.ExamenId
        WHERE er.ReactivoId = @ReactivoId
    )
    SELECT r.CreadoPorUsuarioId AS UsuarioId, i.ReactivoId, CAST('ELABORADOR' AS varchar(12)) AS Papel
    FROM Instrumento i
    JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
    UNION ALL
    SELECT rp.RevisorUsuarioId, i.ReactivoId, CAST('REVISOR_PAR' AS varchar(12))
    FROM Instrumento i
    JOIN dbo.RevisionPar rp ON rp.ReactivoId = i.ReactivoId
    WHERE rp.EstatusRevisionParId <> 4;
GO

/* Asignaciones nuevas o reabiertas (misma deteccion que trg_Asignacion_Reglas). */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_ConflictoJuez
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
        CROSS APPLY dbo.fn_ColaboradoresInstrumento(i.ReactivoId) c
        WHERE (d.AsignacionId IS NULL
               OR (d.EstatusAsignacionId = 4 AND i.EstatusAsignacionId <> 4)
               OR d.JuezUsuarioId <> i.JuezUsuarioId)
          AND i.EstatusAsignacionId <> 4
          AND c.UsuarioId = i.JuezUsuarioId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50046, N'El juez colaboro en este instrumento (elaboro o reviso como par alguno de sus reactivos) y no puede juecearlo.', 1;
    END;
END;
GO

/* =====================================================================
   Verificacion
   ===================================================================== */
SELECT Objeto = name, Tipo = type_desc FROM sys.objects
WHERE name IN (N'fn_ColaboradoresInstrumento', N'trg_Asignacion_ConflictoJuez');
GO

/* ===== 029 ===== */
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
