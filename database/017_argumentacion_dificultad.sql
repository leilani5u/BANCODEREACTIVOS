/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 017 - Argumentacion y dificultad propuesta (v2.2)
   Contenido: dos columnas nuevas en dbo.Reactivo.
              1) Argumentacion / justificacion de la respuesta correcta,
                 CIFRADA igual que la descripcion (RN-15): es contenido del
                 reactivo, no un metadato.
              2) GradoDificultadPropuestoId: la dificultad que PROPONE quien
                 captura. No sustituye a ReactivoEvaluacion.GradoDificultadId,
                 que es la que dictamina cada juez; conviven.
              Redefine trg_Reactivo_Bitacora y trg_Reactivo_Reglas de 004:
              ejecutelo despues de ese script.
   Las dos columnas admiten NULL para no invalidar los reactivos ya
   capturados. La API exige la argumentacion al guardar; la dificultad
   propuesta es opcional ("puede ser propuesta y despues reafirmada").
   Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Columnas ---------- */
IF COL_LENGTH(N'dbo.Reactivo', N'ArgumentacionCifrada') IS NULL
    ALTER TABLE dbo.Reactivo ADD ArgumentacionCifrada varbinary(max) NULL;
GO
IF COL_LENGTH(N'dbo.Reactivo', N'ArgumentacionHmac') IS NULL
    ALTER TABLE dbo.Reactivo ADD ArgumentacionHmac binary(32) NULL;
GO
IF COL_LENGTH(N'dbo.Reactivo', N'GradoDificultadPropuestoId') IS NULL
    ALTER TABLE dbo.Reactivo ADD GradoDificultadPropuestoId tinyint NULL;
GO

/* Las dos columnas de argumentacion van juntas o las dos nulas, igual que la imagen (CK_Reactivo_Imagen). */
IF OBJECT_ID(N'dbo.CK_Reactivo_Argumentacion', N'C') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT CK_Reactivo_Argumentacion CHECK (
        (ArgumentacionCifrada IS NULL     AND ArgumentacionHmac IS NULL)
     OR (ArgumentacionCifrada IS NOT NULL AND ArgumentacionHmac IS NOT NULL));
GO

IF OBJECT_ID(N'dbo.FK_Reactivo_DificultadPropuesta', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_DificultadPropuesta
        FOREIGN KEY (GradoDificultadPropuestoId) REFERENCES dbo.CatGradoDificultad (GradoDificultadId);
GO

/* ---------- Bitacora: igual que en 004, mas los dos campos nuevos ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Reactivo_Bitacora
ON dbo.Reactivo AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.ReactivoId, d.ReactivoId),
               Accion = CASE WHEN d.ReactivoId IS NULL THEN 'INSERT'
                             WHEN i.ReactivoId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
               iClave = i.Clave,                dClave = d.Clave,
               iArea  = i.AreaId,               dArea  = d.AreaId,
               iEst   = i.EstatusReactivoId,    dEst   = d.EstatusReactivoId,
               iVeces = i.VecesUtilizado,       dVeces = d.VecesUtilizado,
               iCiclo = i.CicloActual,          dCiclo = d.CicloActual,
               iDesc  = i.DescripcionCifrada,   dDesc  = d.DescripcionCifrada,
               iDescH = i.DescripcionHmac,      dDescH = d.DescripcionHmac,
               iArg   = i.ArgumentacionCifrada, dArg   = d.ArgumentacionCifrada,
               iArgH  = i.ArgumentacionHmac,    dArgH  = d.ArgumentacionHmac,
               iDif   = i.GradoDificultadPropuestoId, dDif = d.GradoDificultadPropuestoId,
               iImgH  = i.ImagenHmac,           dImgH  = d.ImagenHmac
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.ReactivoId = i.ReactivoId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Reactivo', Id, Id, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, Accion, N'Clave' AS Campo, CONVERT(nvarchar(max), dClave) AS Ant, CONVERT(nvarchar(max), iClave) AS Nuevo
        FROM x WHERE ISNULL(iClave, N'') <> ISNULL(dClave, N'')
        UNION ALL
        SELECT Id, Accion, N'AreaId', CONVERT(nvarchar(max), dArea), CONVERT(nvarchar(max), iArea)
        FROM x WHERE ISNULL(iArea, -1) <> ISNULL(dArea, -1)
        UNION ALL
        SELECT Id, Accion, N'EstatusReactivoId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, Accion, N'VecesUtilizado', CONVERT(nvarchar(max), dVeces), CONVERT(nvarchar(max), iVeces)
        FROM x WHERE ISNULL(iVeces, -1) <> ISNULL(dVeces, -1)
        UNION ALL
        SELECT Id, Accion, N'CicloActual', CONVERT(nvarchar(max), dCiclo), CONVERT(nvarchar(max), iCiclo)
        FROM x WHERE ISNULL(iCiclo, -1) <> ISNULL(dCiclo, -1)
        UNION ALL
        SELECT Id, Accion, N'DescripcionCifrada', CONVERT(nvarchar(max), dDesc, 1), CONVERT(nvarchar(max), iDesc, 1)
        FROM x WHERE ISNULL(iDescH, 0x) <> ISNULL(dDescH, 0x)
        UNION ALL
        SELECT Id, Accion, N'ArgumentacionCifrada', CONVERT(nvarchar(max), dArg, 1), CONVERT(nvarchar(max), iArg, 1)
        FROM x WHERE ISNULL(iArgH, 0x) <> ISNULL(dArgH, 0x)
        UNION ALL
        SELECT Id, Accion, N'GradoDificultadPropuestoId', CONVERT(nvarchar(max), dDif), CONVERT(nvarchar(max), iDif)
        FROM x WHERE ISNULL(iDif, 0) <> ISNULL(dDif, 0)
        UNION ALL
        SELECT Id, Accion, N'ImagenHmac', CONVERT(nvarchar(max), dImgH, 1), CONVERT(nvarchar(max), iImgH, 1)
        FROM x WHERE ISNULL(iImgH, 0x) <> ISNULL(dImgH, 0x)
    ) q;
END;
GO

/* ---------- RN-12: la argumentacion es contenido, asi que su cambio reinicia el ciclo ----------
   La dificultad PROPUESTA no entra: es una sugerencia de quien captura, no contenido que el juez
   evaluo, y cambiarla no debe regresar a Registrado un reactivo ya Evaluado.
   El resto es identico al trigger de 004.                                                        */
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
                      WHERE er.ReactivoId = c.ReactivoId AND e.EstatusExamenId <> 4))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @c c ON c.ReactivoId = r.ReactivoId
    WHERE c.EstAnt = 3 AND c.EstNuevo = 3;
END;
GO
