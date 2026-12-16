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
