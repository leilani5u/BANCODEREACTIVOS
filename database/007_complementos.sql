/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 007 - Complementos (v2.0)
   Contenido: reglas de integridad que no dependen del procedimiento,
              reordenar evaluacion, baja logica, rotacion de llaves y
              vistas de reportes / bitacora.
   Idempotente (CREATE OR ALTER). Catalogo de errores: ver script 004.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* =====================================================================
   REGLAS DE INTEGRIDAD (valen aunque se modifique fuera del procedimiento)
   ===================================================================== */

/* RN-13: no se eliminan reactivos; se aplica baja logica. */
CREATE OR ALTER TRIGGER dbo.trg_Reactivo_NoEliminar
ON dbo.Reactivo INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50041, N'No se eliminan reactivos: use la baja logica (estatus Inactivo).', 1;
END;
GO

/* RN-04, RN-06, RN-07: reglas de la asignacion. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Reglas
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Alta o reasignacion (cancelada -> vigente)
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
               WHERE r.EstatusReactivoId NOT IN (1, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50010, N'Solo se asignan reactivos Registrados o En evaluacion.', 1;
    END;

    -- Una asignacion concluida no puede nacer concluida ni reabrirse (RN-07)
    IF EXISTS (SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE (d.AsignacionId IS NULL AND i.EstatusAsignacionId = 3)
                  OR (d.EstatusAsignacionId = 3 AND i.EstatusAsignacionId <> 3))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'Una asignacion concluida no puede crearse ni reabrirse.', 1;
    END;

    -- Para concluir: dificultad y puntuacion capturadas (RN-06)
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE i.EstatusAsignacionId = 3 AND d.EstatusAsignacionId <> 3
                 AND NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion e
                                 WHERE e.AsignacionId = i.AsignacionId
                                   AND e.GradoDificultadId IS NOT NULL AND e.Puntuacion IS NOT NULL))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50020, N'Para concluir son obligatorios el grado de dificultad y la puntuacion.', 1;
    END;
END;
GO

/* RN-07: la evaluacion del juez solo cambia mientras su asignacion este
   Asignado o En evaluacion; las evaluaciones no se eliminan. */
CREATE OR ALTER TRIGGER dbo.trg_Evaluacion_Reglas
ON dbo.ReactivoEvaluacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM deleted d LEFT JOIN inserted i ON i.EvaluacionId = d.EvaluacionId
               WHERE i.EvaluacionId IS NULL)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'Las evaluaciones del juez no se eliminan.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM (SELECT AsignacionId FROM inserted UNION SELECT AsignacionId FROM deleted) t
        JOIN dbo.ReactivoAsignacion a ON a.AsignacionId = t.AsignacionId
        WHERE a.EstatusAsignacionId NOT IN (1, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'La evaluacion ya fue concluida o cancelada y no puede modificarse.', 1;
    END;
END;
GO

/* =====================================================================
   PROCEDIMIENTOS
   ===================================================================== */

/* Tipo para reordenar los reactivos de una evaluacion */
IF TYPE_ID(N'dbo.tt_OrdenReactivo') IS NULL
    CREATE TYPE dbo.tt_OrdenReactivo AS TABLE (
        ReactivoId int      NOT NULL PRIMARY KEY,
        Orden      smallint NOT NULL
    );
GO

/* RF-19: ordenar los reactivos de una evaluacion. */
CREATE OR ALTER PROCEDURE dbo.usp_ReordenarReactivosExamen
    @ExamenId  int,
    @UsuarioId int,
    @Orden     dbo.tt_OrdenReactivo READONLY
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede ordenar reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est NOT IN (1, 2) THROW 50034, N'La evaluacion no admite cambios en su estatus actual.', 1;

        IF EXISTS (SELECT 1 FROM @Orden o
                   WHERE NOT EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                                     WHERE er.ExamenId = @ExamenId AND er.ReactivoId = o.ReactivoId))
            THROW 50038, N'Alguno de los reactivos no forma parte de la evaluacion.', 1;

        UPDATE er SET Orden = o.Orden
        FROM dbo.ExamenReactivo er
        JOIN @Orden o ON o.ReactivoId = er.ReactivoId
        WHERE er.ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* RF-09 / RN-13: baja logica. El ADMIN da de baja reactivos Registrados o
   Evaluados; el CAPT solo los propios en estatus Registrado. Un reactivo
   utilizado en una evaluacion vigente no se puede dar de baja (RN-12). */
CREATE OR ALTER PROCEDURE dbo.usp_InactivarReactivo
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    DECLARE @esAdmin bit = dbo.fn_UsuarioTieneRol(@UsuarioId, 'ADMIN');
    IF @esAdmin = 0 AND dbo.fn_UsuarioTieneRol(@UsuarioId, 'CAPT') = 0
        THROW 50001, N'Solo un administrador o capturista puede dar de baja reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @creador int;
        SELECT @est = EstatusReactivoId, @creador = CreadoPorUsuarioId
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @esAdmin = 0 AND (@creador <> @UsuarioId OR @est <> 1)
            THROW 50001, N'El capturista solo da de baja sus propios reactivos en estatus Registrado.', 1;
        IF @est NOT IN (1, 3)
            THROW 50010, N'Solo se da de baja un reactivo Registrado o Evaluado.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                   JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                   WHERE er.ReactivoId = @ReactivoId AND e.EstatusExamenId <> 4)
            THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;

        UPDATE dbo.Reactivo SET EstatusReactivoId = 4 WHERE ReactivoId = @ReactivoId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* RF-26: rotacion de la llave maestra (KEK). Retira la llave activa y
   registra la nueva. El rewrap de las DEK lo hace la aplicacion; la vista
   vw_DekPendienteRotacion lista lo que aun usa una llave retirada. */
CREATE OR ALTER PROCEDURE dbo.usp_RotarLlaveCifrado
    @Alias           nvarchar(150),
    @AdminUsuarioId  int,
    @LlaveCifradoId  smallint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede rotar llaves de cifrado.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @anterior smallint =
            (SELECT LlaveCifradoId FROM dbo.CatLlaveCifrado WITH (UPDLOCK, HOLDLOCK) WHERE Activa = 1);

        UPDATE dbo.CatLlaveCifrado SET Activa = 0, FechaRetiro = SYSDATETIME() WHERE Activa = 1;
        INSERT dbo.CatLlaveCifrado (Alias) VALUES (@Alias);
        SET @LlaveCifradoId = SCOPE_IDENTITY();

        INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
        VALUES (@AdminUsuarioId, 'CatLlaveCifrado', @LlaveCifradoId, NULL, 'ROTACION_LLAVE',
                N'LlaveCifradoId', CONVERT(nvarchar(max), @anterior), CONVERT(nvarchar(max), @LlaveCifradoId));
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* =====================================================================
   VISTAS
   ===================================================================== */

/* Contenido cuya DEK sigue envuelta con una llave retirada (RF-26). */
CREATE OR ALTER VIEW dbo.vw_DekPendienteRotacion
AS
SELECT 'Reactivo' AS Entidad, r.ReactivoId AS EntidadId, r.ReactivoId, r.LlaveCifradoId
FROM dbo.Reactivo r
JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = r.LlaveCifradoId AND k.Activa = 0
UNION ALL
SELECT 'ReactivoRespuesta', s.RespuestaId, s.ReactivoId, s.LlaveCifradoId
FROM dbo.ReactivoRespuesta s
JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = s.LlaveCifradoId AND k.Activa = 0;
GO

/* RF-17: detalle de la evaluacion de cada reactivo por juez. */
CREATE OR ALTER VIEW dbo.vw_EvaluacionPorJuez
AS
SELECT r.ReactivoId, r.Clave, a.Ciclo, a.AsignacionId,
       a.JuezUsuarioId, u.NombreUsuario AS Juez,
       a.EstatusAsignacionId, ea.Nombre AS EstatusAsignacion,
       g.Valor AS DificultadValor, g.Nombre AS Dificultad,
       e.Puntuacion, e.Observacion,
       a.FechaAsignacion, a.FechaLimite, a.FechaConclusion
FROM dbo.ReactivoAsignacion a
JOIN dbo.Reactivo r ON r.ReactivoId = a.ReactivoId
JOIN dbo.Usuario u ON u.UsuarioId = a.JuezUsuarioId
JOIN dbo.CatEstatusAsignacion ea ON ea.EstatusAsignacionId = a.EstatusAsignacionId
LEFT JOIN dbo.ReactivoEvaluacion e ON e.AsignacionId = a.AsignacionId
LEFT JOIN dbo.CatGradoDificultad g ON g.GradoDificultadId = e.GradoDificultadId;
GO

/* Pantalla "Reactivos utilizados": reactivo y evaluacion vigente donde se uso. */
CREATE OR ALTER VIEW dbo.vw_ReactivosUtilizados
AS
SELECT r.ReactivoId, r.Clave AS ReactivoClave,
       x.ExamenId, x.Clave AS ExamenClave, x.Nombre AS ExamenNombre,
       ce.Nombre AS EstatusExamen, er.Orden, er.FechaSeleccion,
       u.NombreUsuario AS SeleccionadoPor
FROM dbo.ExamenReactivo er
JOIN dbo.Examen x ON x.ExamenId = er.ExamenId AND x.EstatusExamenId <> 4
JOIN dbo.CatEstatusExamen ce ON ce.EstatusExamenId = x.EstatusExamenId
JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
JOIN dbo.Usuario u ON u.UsuarioId = er.SeleccionadoPorUsuarioId;
GO

/* RF-22: bitacora con usuario y clave del reactivo. Los valores cifrados se
   descifran en la aplicacion solo para quien tenga permiso. */
CREATE OR ALTER VIEW dbo.vw_Bitacora
AS
SELECT b.BitacoraId, b.FechaHora, b.UsuarioId, u.NombreUsuario AS Usuario,
       b.Entidad, b.EntidadId, b.ReactivoId, r.Clave AS ReactivoClave,
       b.Accion, b.Campo, b.ValorAnterior, b.ValorNuevo, b.Equipo
FROM dbo.Bitacora b
LEFT JOIN dbo.Usuario u ON u.UsuarioId = b.UsuarioId
LEFT JOIN dbo.Reactivo r ON r.ReactivoId = b.ReactivoId;
GO

/* RF-23: reportes */
CREATE OR ALTER VIEW dbo.vw_Rep_ReactivosPorEstatus
AS
SELECT es.EstatusReactivoId, es.Nombre AS Estatus, COUNT(r.ReactivoId) AS Total
FROM dbo.CatEstatusReactivo es
LEFT JOIN dbo.Reactivo r ON r.EstatusReactivoId = es.EstatusReactivoId
GROUP BY es.EstatusReactivoId, es.Nombre;
GO

CREATE OR ALTER VIEW dbo.vw_Rep_ReactivosPorArea
AS
SELECT AreaId, Area,
       COUNT(*) AS Total,
       SUM(CASE WHEN EstatusReactivoId = 1 THEN 1 ELSE 0 END) AS Registrados,
       SUM(CASE WHEN EstatusReactivoId = 2 THEN 1 ELSE 0 END) AS EnEvaluacion,
       SUM(CASE WHEN EstatusReactivoId = 3 THEN 1 ELSE 0 END) AS Evaluados,
       SUM(CASE WHEN EstatusReactivoId = 4 THEN 1 ELSE 0 END) AS Inactivos,
       SUM(CASE WHEN EnExamenVigente = 1 THEN 1 ELSE 0 END) AS Utilizados,
       SUM(CASE WHEN EstatusReactivoId = 3 AND EnExamenVigente = 0 THEN 1 ELSE 0 END) AS Disponibles
FROM dbo.vw_ReactivoResumen
GROUP BY AreaId, Area;
GO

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
JOIN dbo.Rol ro ON ro.RolId = u.RolId AND ro.Clave = 'JUEZ'
LEFT JOIN dbo.ReactivoAsignacion a ON a.JuezUsuarioId = u.UsuarioId
GROUP BY u.UsuarioId, u.NombreUsuario;
GO
