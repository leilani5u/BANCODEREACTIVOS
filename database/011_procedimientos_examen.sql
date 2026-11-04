/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 011 - Edicion y estatus de evaluaciones (v2.0)
   Idempotente (CREATE OR ALTER). Catalogo de errores: ver script 004
   (agrega 50042 y 50043).
     50042  Transicion de estatus de la evaluacion no permitida
     50043  La evaluacion necesita al menos un reactivo para programarse
   Estatus: 1 Borrador, 2 Programado, 3 Aplicado, 4 Cancelado.
   Transiciones: Borrador -> Programado, Programado -> Borrador,
   Programado -> Aplicado. La cancelacion se hace con usp_CancelarExamen.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* Edita los datos de una evaluacion Borrador o Programado (la clave no cambia). */
CREATE OR ALTER PROCEDURE dbo.usp_ActualizarExamen
    @ExamenId        int,
    @UsuarioId       int,
    @Nombre          nvarchar(150),
    @Descripcion     nvarchar(500) = NULL,
    @FechaAplicacion date = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede editar evaluaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est NOT IN (1, 2) THROW 50034, N'La evaluacion no admite cambios en su estatus actual.', 1;

        UPDATE dbo.Examen
        SET Nombre = @Nombre, Descripcion = @Descripcion, FechaAplicacion = @FechaAplicacion
        WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Cambia el estatus: Borrador <-> Programado y Programado -> Aplicado. */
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
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK, HOLDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @EstatusId = 4 THROW 50042, N'Para cancelar una evaluacion use la cancelacion.', 1;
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
