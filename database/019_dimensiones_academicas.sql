/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 019 - Dimensiones academicas del reactivo (v2.3)
   Origen   : reunion del 19/11/2026.
              00:02:xx  "Todos los reactivos tienen que tener
                         identificado un contenido y un PDA"
              00:01:55  "Es el grado, el nivel de dificultad y la fecha
                         en la que se elabora el reactivo"
              00:12:32  campo formativo; "Espaniol corresponde a
                         lenguajes. Y matematicas y ciencias corresponden
                         a saberes y pensamiento cientifico"
              00:16:04  "Nosotros siempre tomamos el texto. Porque
                         oficialmente en el plano analitico no estan
                         enumerados"  -> el texto oficial es el dato,
                         la clave es solo interna.

   Contenido:
     1) CatGrado            : 3o a 6o de primaria, 1o a 3o de secundaria
     2) CatCampoFormativo   : Lenguajes / Saberes y pensamiento cientifico
     3) CatArea.CampoFormativoId : la disciplina DERIVA su campo formativo,
                              no se captura dos veces (00:12:32)
     4) CatContenido        : contenidos del plan analitico, por grado y
                              disciplina, con su texto oficial completo
     5) CatPda              : PDA de cada contenido, con descriptor breve
     6) dbo.Reactivo        : GradoId, ContenidoId, PdaId (NULL para los
                              reactivos ya capturados; la API los exige
                              solo en los nuevos)
     7) Redefine trg_Reactivo_Bitacora (registra las tres columnas) y
        trg_Reactivo_Reglas (las tres son clasificacion, NO contenido:
        cambiarlas no reinicia el ciclo RN-12)

   DECISION: NO se renombra CatArea a CatDisciplina. CatArea ya cumple
   la funcion de disciplina (contiene Espaniol, Matematicas y Ciencias
   naturales) y renombrarla obligaria a tocar 5 vistas, 3 procedimientos
   y todo el front sin ganar nada funcional. Queda pendiente de que el
   area decida si quiere el renombre.

   Ejecutar DESPUES de 004 (redefine sus triggers) y de 017.
   Idempotente: se puede ejecutar varias veces.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ====================================================================
   1. Catalogo de grados
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatGrado', N'U') IS NULL
CREATE TABLE dbo.CatGrado (
    GradoId int IDENTITY(1,1) NOT NULL,
    Clave   varchar(10)  NOT NULL,            -- P3, P4, P5, P6, S1, S2, S3
    Nombre  nvarchar(60) NOT NULL,
    Nivel   varchar(12)  NOT NULL,            -- PRIMARIA | SECUNDARIA
    Orden   tinyint      NOT NULL,            -- para presentar en orden escolar
    Activo  bit          NOT NULL CONSTRAINT DF_CatGrado_Activo DEFAULT (1),
    CONSTRAINT PK_CatGrado PRIMARY KEY (GradoId),
    CONSTRAINT UQ_CatGrado_Clave UNIQUE (Clave),
    CONSTRAINT CK_CatGrado_Nivel CHECK (Nivel IN ('PRIMARIA', 'SECUNDARIA'))
);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.CatGrado)
INSERT dbo.CatGrado (Clave, Nombre, Nivel, Orden) VALUES
 ('P3', N'3.º de primaria',   'PRIMARIA',   1),
 ('P4', N'4.º de primaria',   'PRIMARIA',   2),
 ('P5', N'5.º de primaria',   'PRIMARIA',   3),
 ('P6', N'6.º de primaria',   'PRIMARIA',   4),
 ('S1', N'1.º de secundaria', 'SECUNDARIA', 5),
 ('S2', N'2.º de secundaria', 'SECUNDARIA', 6),
 ('S3', N'3.º de secundaria', 'SECUNDARIA', 7);
GO

/* ====================================================================
   2. Catalogo de campos formativos
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatCampoFormativo', N'U') IS NULL
CREATE TABLE dbo.CatCampoFormativo (
    CampoFormativoId int IDENTITY(1,1) NOT NULL,
    Clave  varchar(20)   NOT NULL,
    Nombre nvarchar(120) NOT NULL,
    Activo bit           NOT NULL CONSTRAINT DF_CatCampoFormativo_Activo DEFAULT (1),
    CONSTRAINT PK_CatCampoFormativo PRIMARY KEY (CampoFormativoId),
    CONSTRAINT UQ_CatCampoFormativo_Clave UNIQUE (Clave)
);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.CatCampoFormativo)
INSERT dbo.CatCampoFormativo (Clave, Nombre) VALUES
 ('LENG', N'Lenguajes'),
 ('SPC',  N'Saberes y pensamiento científico');
GO

/* ====================================================================
   3. La disciplina deriva su campo formativo
   ==================================================================== */
IF COL_LENGTH('dbo.CatArea', 'CampoFormativoId') IS NULL
    ALTER TABLE dbo.CatArea ADD CampoFormativoId int NULL;
GO

IF OBJECT_ID(N'dbo.FK_CatArea_CampoFormativo', N'F') IS NULL
    ALTER TABLE dbo.CatArea ADD CONSTRAINT FK_CatArea_CampoFormativo
        FOREIGN KEY (CampoFormativoId) REFERENCES dbo.CatCampoFormativo (CampoFormativoId);
GO

/* Las tres disciplinas que nombro el area: "Es espaniol, matematicas o ciencias en el caso de
   secundaria. Es uno solo" (00:12:32). Una instalacion nueva solo trae el area General, que no
   es una disciplina y no tiene campo formativo: sin estas tres no se podria capturar ningun
   reactivo, porque contenido y PDA son obligatorios y dependen de la disciplina.
   Se buscan por CLAVE: si ya existen (aunque con otro nombre) no se duplican ni se renombran. */
INSERT dbo.CatArea (Clave, Nombre)
SELECT d.Clave, d.Nombre
FROM (VALUES ('ESP', N'Español'), ('MATE', N'Matemáticas'), ('CIEN', N'Ciencias')) d (Clave, Nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatArea a WHERE a.Clave = d.Clave);
GO

/* Regla de derivacion del area usuaria (00:12:32). Solo donde aun no se definio:
   un cambio manual del administrador no se pisa. */
UPDATE a
SET CampoFormativoId = c.CampoFormativoId
FROM dbo.CatArea a
JOIN dbo.CatCampoFormativo c
  ON c.Clave = CASE WHEN a.Clave = 'ESP' THEN 'LENG'
                    WHEN a.Clave IN ('MATE', 'CIEN') THEN 'SPC' END
WHERE a.CampoFormativoId IS NULL;
GO

/* ====================================================================
   4. Contenidos del plan analitico
   El texto oficial es el dato que el area usa; la clave es interna.
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatContenido', N'U') IS NULL
CREATE TABLE dbo.CatContenido (
    ContenidoId int IDENTITY(1,1) NOT NULL,
    GradoId     int            NOT NULL,
    AreaId      int            NOT NULL,          -- disciplina
    Clave       varchar(30)    NOT NULL,          -- numeracion interna (el plan analitico no numera)
    Texto       nvarchar(1000) NOT NULL,          -- texto oficial COMPLETO (00:16:04)
    Activo      bit            NOT NULL CONSTRAINT DF_CatContenido_Activo DEFAULT (1),
    /* Excluido de un cuadernillo por la mesa de colegiado (00:16:04). Distinto de Activo:
       un contenido vigente puede quedar fuera de un cuadernillo concreto. */
    Excluido    bit            NOT NULL CONSTRAINT DF_CatContenido_Excluido DEFAULT (0),
    CONSTRAINT PK_CatContenido PRIMARY KEY (ContenidoId),
    CONSTRAINT UQ_CatContenido_Clave UNIQUE (GradoId, AreaId, Clave),
    CONSTRAINT FK_CatContenido_Grado FOREIGN KEY (GradoId) REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT FK_CatContenido_Area  FOREIGN KEY (AreaId)  REFERENCES dbo.CatArea (AreaId)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_CatContenido_GradoArea')
    CREATE INDEX IX_CatContenido_GradoArea ON dbo.CatContenido (GradoId, AreaId) INCLUDE (Texto, Activo, Excluido);
GO

/* ====================================================================
   5. PDA de cada contenido
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatPda', N'U') IS NULL
CREATE TABLE dbo.CatPda (
    PdaId       int IDENTITY(1,1) NOT NULL,
    ContenidoId int            NOT NULL,
    Clave       varchar(30)    NOT NULL,
    Texto       nvarchar(1000) NOT NULL,          -- texto oficial COMPLETO
    /* "que no sea tan grande, que sea muy especifico de lo que queremos
       lograr con ese reactivo" (00:14:17) */
    Descriptor  nvarchar(250)  NULL,
    Activo      bit            NOT NULL CONSTRAINT DF_CatPda_Activo DEFAULT (1),
    Excluido    bit            NOT NULL CONSTRAINT DF_CatPda_Excluido DEFAULT (0),
    CONSTRAINT PK_CatPda PRIMARY KEY (PdaId),
    CONSTRAINT UQ_CatPda_Clave UNIQUE (ContenidoId, Clave),
    CONSTRAINT FK_CatPda_Contenido FOREIGN KEY (ContenidoId) REFERENCES dbo.CatContenido (ContenidoId)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_CatPda_Contenido')
    CREATE INDEX IX_CatPda_Contenido ON dbo.CatPda (ContenidoId) INCLUDE (Texto, Activo, Excluido);
GO

/* ====================================================================
   6. El reactivo queda clasificado
   Las tres columnas admiten NULL para no invalidar los reactivos ya
   capturados. La API las exige al guardar uno nuevo.
   ==================================================================== */
IF COL_LENGTH('dbo.Reactivo', 'GradoId') IS NULL
    ALTER TABLE dbo.Reactivo ADD GradoId int NULL;
GO
IF COL_LENGTH('dbo.Reactivo', 'ContenidoId') IS NULL
    ALTER TABLE dbo.Reactivo ADD ContenidoId int NULL;
GO
IF COL_LENGTH('dbo.Reactivo', 'PdaId') IS NULL
    ALTER TABLE dbo.Reactivo ADD PdaId int NULL;
GO

IF OBJECT_ID(N'dbo.FK_Reactivo_Grado', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Grado
        FOREIGN KEY (GradoId) REFERENCES dbo.CatGrado (GradoId);
GO
IF OBJECT_ID(N'dbo.FK_Reactivo_Contenido', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Contenido
        FOREIGN KEY (ContenidoId) REFERENCES dbo.CatContenido (ContenidoId);
GO
IF OBJECT_ID(N'dbo.FK_Reactivo_Pda', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Pda
        FOREIGN KEY (PdaId) REFERENCES dbo.CatPda (PdaId);
GO

/* Contenido y PDA van juntos o no van: un PDA suelto no identifica nada (00:02:xx). */
IF OBJECT_ID(N'dbo.CK_Reactivo_ContenidoPda', N'C') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT CK_Reactivo_ContenidoPda
        CHECK ((ContenidoId IS NULL AND PdaId IS NULL) OR (ContenidoId IS NOT NULL AND PdaId IS NOT NULL));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reactivo_Clasificacion')
    CREATE INDEX IX_Reactivo_Clasificacion ON dbo.Reactivo (GradoId, AreaId, ContenidoId, PdaId);
GO

/* ====================================================================
   7. Vista de clasificacion: la base de la tabla de especificaciones
   ==================================================================== */
CREATE OR ALTER VIEW dbo.vw_ReactivoClasificacion
AS
SELECT r.ReactivoId,
       r.Clave,
       r.EstatusReactivoId,
       GradoId          = g.GradoId,
       Grado            = g.Nombre,
       GradoOrden       = g.Orden,
       AreaId           = a.AreaId,
       Disciplina       = a.Nombre,
       CampoFormativoId = cf.CampoFormativoId,
       CampoFormativo   = cf.Nombre,
       ContenidoId      = c.ContenidoId,
       Contenido        = c.Texto,
       PdaId            = p.PdaId,
       Pda              = p.Texto,
       PdaDescriptor    = p.Descriptor,
       DificultadPropuesta       = dp.Clave,
       DificultadPropuestaNombre = dp.Nombre,
       Elaborador       = u.Nombre + N' ' + u.ApellidoPaterno,
       r.FechaCreacion
FROM dbo.Reactivo r
JOIN dbo.CatArea a              ON a.AreaId = r.AreaId
JOIN dbo.Usuario u              ON u.UsuarioId = r.CreadoPorUsuarioId
LEFT JOIN dbo.CatCampoFormativo cf ON cf.CampoFormativoId = a.CampoFormativoId
LEFT JOIN dbo.CatGrado g        ON g.GradoId = r.GradoId
LEFT JOIN dbo.CatContenido c    ON c.ContenidoId = r.ContenidoId
LEFT JOIN dbo.CatPda p          ON p.PdaId = r.PdaId
LEFT JOIN dbo.CatGradoDificultad dp ON dp.GradoDificultadId = r.GradoDificultadPropuestoId;
GO

/* ====================================================================
   8. Bitacora: lo de 017 mas las tres columnas de clasificacion
   ==================================================================== */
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
               iImgH  = i.ImagenHmac,           dImgH  = d.ImagenHmac,
               iGrado = i.GradoId,              dGrado = d.GradoId,
               iCont  = i.ContenidoId,          dCont  = d.ContenidoId,
               iPda   = i.PdaId,                dPda   = d.PdaId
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
        UNION ALL
        SELECT Id, Accion, N'GradoId', CONVERT(nvarchar(max), dGrado), CONVERT(nvarchar(max), iGrado)
        FROM x WHERE ISNULL(iGrado, -1) <> ISNULL(dGrado, -1)
        UNION ALL
        SELECT Id, Accion, N'ContenidoId', CONVERT(nvarchar(max), dCont), CONVERT(nvarchar(max), iCont)
        FROM x WHERE ISNULL(iCont, -1) <> ISNULL(dCont, -1)
        UNION ALL
        SELECT Id, Accion, N'PdaId', CONVERT(nvarchar(max), dPda), CONVERT(nvarchar(max), iPda)
        FROM x WHERE ISNULL(iPda, -1) <> ISNULL(dPda, -1)
    ) q;
END;
GO

/* ====================================================================
   9. RN-12: que cambio reinicia el ciclo
   Grado, contenido y PDA son CLASIFICACION, no contenido del reactivo:
   corregir una mala clasificacion no debe regresar a Registrado un
   reactivo que el juez ya evaluo. Por eso NO entran aqui, igual que la
   dificultad propuesta en 017. El resto es identico a 017.
   ==================================================================== */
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

/* ====================================================================
   10. Comprobacion
   ==================================================================== */
PRINT '--- Grados ---';
SELECT GradoId, Clave, Nombre, Nivel, Orden FROM dbo.CatGrado ORDER BY Orden;

PRINT '--- Disciplinas y su campo formativo derivado ---';
SELECT a.AreaId, a.Clave, Disciplina = a.Nombre, CampoFormativo = c.Nombre
FROM dbo.CatArea a LEFT JOIN dbo.CatCampoFormativo c ON c.CampoFormativoId = a.CampoFormativoId
ORDER BY a.AreaId;

PRINT '--- Columnas nuevas en Reactivo ---';
SELECT Columna = name, Tipo = TYPE_NAME(user_type_id), AdmiteNulo = is_nullable
FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Reactivo') AND name IN ('GradoId', 'ContenidoId', 'PdaId');

PRINT '--- Contenidos y PDA cargados (0 hasta que se cargue el plan analitico) ---';
SELECT Contenidos = (SELECT COUNT(*) FROM dbo.CatContenido), Pda = (SELECT COUNT(*) FROM dbo.CatPda);
GO
