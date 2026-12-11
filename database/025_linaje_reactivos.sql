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
USE BancoReactivos;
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
