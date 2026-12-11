/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 021 - Diagnostico de pilotaje (psicometricos) (v2.4)
   Origen   : reunion del 19/11/2026, 00:33:43 a 00:37:08, y el archivo
              de ejemplo que envio el area "Diagnostico_Pilotaje RIMA
              2026", una hoja por grado mas la hoja "Alfa de Cronbach".

   COMO ENTRAN LOS DATOS (supuesto vigente): el area calcula los
   psicometricos fuera del sistema y trabaja "todo por Excel". El sistema
   IMPORTA ese resultado tal cual (no recalcula IRT) y le agrega lo que
   hoy cruzan a mano: reactivo, contenido, PDA, elaborador, dificultad
   dictaminada, y el dictamen segun las reglas de la reunion.

   REGLAS VERIFICADAS contra los 52 items completos de 6.o de primaria:
     issues     = numero de columnas x_* marcadas
     x_alfa     = alfa_si_elim > alfa
     x_pbis     = pbis < 0.20
     x_irt_dif  = |irt_dif| > 3
     x_irt_disc = irt_disc < 0.5   (deducido: marcados <= 0.411, no
                                     marcados >= 0.557)
     x_dif      = nunca se activa en el ejemplo; se importa tal cual.
   Por eso Issues tiene un CHECK: debe ser la suma de las marcas.

   REGLAS DE DICTAMEN (parametros PSICO_* en dbo.Parametro, editables):
     Issues 0 Conservar | 1-2 Revisar | >= PSICO_ISSUES_DESCARTAR Descartar
     Media de aciertos >= PSICO_MEDIA_ALTA (0.90) Descartar   [reunion]
     Media de aciertos <= PSICO_MEDIA_BAJA (0.20) Revisar     [SUPUESTO]
     Dictamen final = el mas severo de los dos.
       Caso real: ESP_10 de 6.o primaria tiene 0 issues y 93.2 % de
       aciertos -> Descartar. Es el ejemplo "93,23" de la reunion.
     Alfa por grado < PSICO_ALFA_MINIMO (0.70) Analisis mas profundo,
       >= PSICO_ALFA_INDICADO (0.80) Indicado, en medio Aceptable.
     Dificultad empirica: media >= PSICO_DIF_F_MIN (0.70) F,
       <= PSICO_DIF_D_MAX (0.40) D, en medio M                [SUPUESTO]

   LIGA CON LOS REACTIVOS: el "item" del archivo (p. ej. MAT_21) es la
   POSICION en el cuadernillo de pilotaje del grado, no la clave del
   reactivo. DiagnosticoCuadernillo dice que evaluacion (dbo.Examen) fue
   el cuadernillo de cada grado; el item N es el reactivo con Orden = N
   en esa evaluacion. Sin esa liga el diagnostico se descarga igual, con
   las columnas del reactivo vacias.

   Ejecutar DESPUES de 019. Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ====================================================================
   1. Parametros de las reglas
   ==================================================================== */
INSERT dbo.Parametro (Clave, Valor, Descripcion)
SELECT p.Clave, p.Valor, p.Descripcion
FROM (VALUES
 ('PSICO_ISSUES_DESCARTAR', N'3',    N'Issues a partir de los cuales se descarta el item (1 a este valor menos 1: revisar). Reunion 19/11/2026'),
 ('PSICO_MEDIA_ALTA',       N'0.90', N'Media de aciertos igual o mayor: se descarta ("casi regalaste la pregunta"). Reunion 19/11/2026'),
 ('PSICO_MEDIA_BAJA',       N'0.20', N'Media de aciertos igual o menor: revision obligatoria. SUPUESTO: el area no dio el numero'),
 ('PSICO_ALFA_MINIMO',      N'0.70', N'Alfa de Cronbach por grado menor: analisis mas profundo. Reunion 19/11/2026'),
 ('PSICO_ALFA_INDICADO',    N'0.80', N'Alfa de Cronbach por grado igual o mayor: indicado. Reunion 19/11/2026'),
 ('PSICO_DIF_F_MIN',        N'0.70', N'Media de aciertos igual o mayor: dificultad empirica F. SUPUESTO'),
 ('PSICO_DIF_D_MAX',        N'0.40', N'Media de aciertos igual o menor: dificultad empirica D. SUPUESTO')
) p (Clave, Valor, Descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Parametro x WHERE x.Clave = p.Clave);
GO

/* ====================================================================
   2. Un diagnostico = una carga del archivo de un pilotaje
   ==================================================================== */
IF OBJECT_ID(N'dbo.DiagnosticoPilotaje', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoPilotaje (
    DiagnosticoId       int IDENTITY(1,1) NOT NULL,
    Nombre              nvarchar(150) NOT NULL,
    Ciclo               nvarchar(20)  NOT NULL,          -- p. ej. 2026
    Origen              nvarchar(260) NULL,              -- archivo del que se cargo
    FechaCarga          datetime2(0)  NOT NULL CONSTRAINT DF_Diagnostico_Fecha DEFAULT (SYSDATETIME()),
    CargadoPorUsuarioId int           NULL,
    CONSTRAINT PK_DiagnosticoPilotaje PRIMARY KEY (DiagnosticoId),
    CONSTRAINT UQ_DiagnosticoPilotaje_Nombre UNIQUE (Nombre),
    CONSTRAINT FK_Diagnostico_Usuario FOREIGN KEY (CargadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
);
GO

/* Alfa de Cronbach por grado (hoja "Alfa de Cronbach"). */
IF OBJECT_ID(N'dbo.DiagnosticoAlfaGrado', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoAlfaGrado (
    DiagnosticoId int          NOT NULL,
    GradoId       int          NOT NULL,
    Alfa          decimal(9,6) NOT NULL,
    NElementos    smallint     NOT NULL,
    CONSTRAINT PK_DiagnosticoAlfaGrado PRIMARY KEY (DiagnosticoId, GradoId),
    CONSTRAINT FK_DiagAlfa_Diagnostico FOREIGN KEY (DiagnosticoId) REFERENCES dbo.DiagnosticoPilotaje (DiagnosticoId),
    CONSTRAINT FK_DiagAlfa_Grado       FOREIGN KEY (GradoId)       REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT CK_DiagAlfa_Rango CHECK (Alfa <= 1 AND NElementos > 0)
);
GO

/* Que evaluacion fue el cuadernillo de pilotaje de cada grado. */
IF OBJECT_ID(N'dbo.DiagnosticoCuadernillo', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoCuadernillo (
    DiagnosticoId int NOT NULL,
    GradoId       int NOT NULL,
    ExamenId      int NOT NULL,
    CONSTRAINT PK_DiagnosticoCuadernillo PRIMARY KEY (DiagnosticoId, GradoId),
    CONSTRAINT FK_DiagCuad_Diagnostico FOREIGN KEY (DiagnosticoId) REFERENCES dbo.DiagnosticoPilotaje (DiagnosticoId),
    CONSTRAINT FK_DiagCuad_Grado       FOREIGN KEY (GradoId)       REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT FK_DiagCuad_Examen      FOREIGN KEY (ExamenId)      REFERENCES dbo.Examen (ExamenId)
);
GO

/* Un renglon por item, con las mismas columnas del archivo del area. */
IF OBJECT_ID(N'dbo.DiagnosticoItem', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoItem (
    DiagnosticoItemId int IDENTITY(1,1) NOT NULL,
    DiagnosticoId     int         NOT NULL,
    GradoId           int         NOT NULL,
    AreaId            int         NOT NULL,          -- asignatura (CIE, ESP, MAT)
    Item              varchar(20) NOT NULL,          -- tal como viene: MAT_21
    NumeroItem        smallint    NOT NULL,          -- posicion en el cuadernillo: 21
    IrtDif            float       NULL,
    IrtDisc           float       NULL,
    N                 int         NULL,
    MediaAciertos     float       NULL,
    DsAciertos        float       NULL,
    Pbis              float       NULL,
    PbisSiElim        float       NULL,
    AlfaSiElim        float       NULL,
    AlfaAsignatura    float       NULL,              -- columna "alfa": por grado y asignatura
    XIrtDisc          bit         NOT NULL CONSTRAINT DF_DiagItem_XIrtDisc DEFAULT (0),
    XIrtDif           bit         NOT NULL CONSTRAINT DF_DiagItem_XIrtDif  DEFAULT (0),
    XPbis             bit         NOT NULL CONSTRAINT DF_DiagItem_XPbis    DEFAULT (0),
    XDif              bit         NOT NULL CONSTRAINT DF_DiagItem_XDif     DEFAULT (0),
    XAlfa             bit         NOT NULL CONSTRAINT DF_DiagItem_XAlfa    DEFAULT (0),
    Issues            tinyint     NOT NULL,
    CONSTRAINT PK_DiagnosticoItem PRIMARY KEY (DiagnosticoItemId),
    CONSTRAINT UQ_DiagnosticoItem UNIQUE (DiagnosticoId, GradoId, Item),
    CONSTRAINT FK_DiagItem_Diagnostico FOREIGN KEY (DiagnosticoId) REFERENCES dbo.DiagnosticoPilotaje (DiagnosticoId),
    CONSTRAINT FK_DiagItem_Grado       FOREIGN KEY (GradoId)       REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT FK_DiagItem_Area        FOREIGN KEY (AreaId)        REFERENCES dbo.CatArea (AreaId),
    /* Verificado en el archivo del area: issues es la suma de las cinco marcas. */
    CONSTRAINT CK_DiagItem_Issues CHECK (Issues = CAST(XIrtDisc AS tinyint) + CAST(XIrtDif AS tinyint)
                                                + CAST(XPbis AS tinyint) + CAST(XDif AS tinyint) + CAST(XAlfa AS tinyint)),
    CONSTRAINT CK_DiagItem_Media CHECK (MediaAciertos IS NULL OR MediaAciertos BETWEEN 0 AND 1)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_DiagnosticoItem_Grado' AND object_id = OBJECT_ID(N'dbo.DiagnosticoItem'))
    CREATE INDEX IX_DiagnosticoItem_Grado ON dbo.DiagnosticoItem (DiagnosticoId, GradoId, NumeroItem);
GO

/* ====================================================================
   3. Vista del diagnostico ya "llenado": item + reactivo + dictamen
   ==================================================================== */
CREATE OR ALTER VIEW dbo.vw_DiagnosticoItem
AS
WITH p AS (
    SELECT IssuesDescartar = ISNULL(TRY_CONVERT(int,          MAX(CASE WHEN Clave = 'PSICO_ISSUES_DESCARTAR' THEN Valor END)), 3),
           MediaAlta       = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_MEDIA_ALTA'       THEN Valor END)), 0.90),
           MediaBaja       = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_MEDIA_BAJA'       THEN Valor END)), 0.20),
           DifFMin         = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_DIF_F_MIN'        THEN Valor END)), 0.70),
           DifDMax         = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_DIF_D_MAX'        THEN Valor END)), 0.40)
    FROM dbo.Parametro
    WHERE Clave LIKE 'PSICO[_]%'
), base AS (
    SELECT d.*,
           GradoClave = g.Clave, Grado = g.Nombre, GradoOrden = g.Orden,
           AsignaturaClave = a.Clave, Asignatura = a.Nombre,
           r.ReactivoId, ReactivoClave = r.Clave,
           rc.Contenido, rc.Pda, rc.Elaborador,
           DificultadPropuesta = rc.DificultadPropuesta,
           DificultadJuez = dj.Clave,
           DictamenIssues = CASE WHEN d.Issues >= p.IssuesDescartar THEN 'Descartar'
                                 WHEN d.Issues >= 1 THEN 'Revisar' ELSE 'Conservar' END,
           DictamenMedia  = CASE WHEN d.MediaAciertos >= p.MediaAlta THEN 'Descartar'
                                 WHEN d.MediaAciertos <= p.MediaBaja THEN 'Revisar' ELSE 'Sin observación' END,
           DificultadEmpirica = CASE WHEN d.MediaAciertos IS NULL THEN NULL
                                     WHEN d.MediaAciertos >= p.DifFMin THEN 'F'
                                     WHEN d.MediaAciertos <= p.DifDMax THEN 'D' ELSE 'M' END
    FROM dbo.DiagnosticoItem d
    CROSS JOIN p
    JOIN dbo.CatGrado g ON g.GradoId = d.GradoId
    JOIN dbo.CatArea  a ON a.AreaId  = d.AreaId
    LEFT JOIN dbo.DiagnosticoCuadernillo dc ON dc.DiagnosticoId = d.DiagnosticoId AND dc.GradoId = d.GradoId
    LEFT JOIN dbo.ExamenReactivo er         ON er.ExamenId = dc.ExamenId AND er.Orden = d.NumeroItem
    LEFT JOIN dbo.Reactivo r                ON r.ReactivoId = er.ReactivoId
    LEFT JOIN dbo.vw_ReactivoClasificacion rc ON rc.ReactivoId = r.ReactivoId
    /* Dificultad dictaminada: la que mas eligieron los jueces en el ciclo vigente. */
    OUTER APPLY (
        SELECT TOP (1) gd.Clave
        FROM dbo.ReactivoAsignacion s
        JOIN dbo.ReactivoEvaluacion e   ON e.AsignacionId = s.AsignacionId
        JOIN dbo.CatGradoDificultad gd  ON gd.GradoDificultadId = e.GradoDificultadId
        WHERE s.ReactivoId = r.ReactivoId AND s.Ciclo = r.CicloActual AND s.EstatusAsignacionId = 3
        GROUP BY gd.Clave, gd.Valor
        ORDER BY COUNT(*) DESC, gd.Valor
    ) dj
)
SELECT base.*,
       DictamenFinal = CASE WHEN 'Descartar' IN (DictamenIssues, DictamenMedia) THEN 'Descartar'
                            WHEN 'Revisar'   IN (DictamenIssues, DictamenMedia) THEN 'Revisar'
                            ELSE 'Conservar' END,
       CoincideDificultad = CASE WHEN DificultadJuez IS NULL OR DificultadEmpirica IS NULL THEN NULL
                                 WHEN DificultadJuez = DificultadEmpirica THEN 'Sí' ELSE 'No' END
FROM base;
GO

CREATE OR ALTER VIEW dbo.vw_DiagnosticoAlfa
AS
WITH p AS (
    SELECT AlfaMinimo   = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_ALFA_MINIMO'   THEN Valor END)), 0.70),
           AlfaIndicado = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_ALFA_INDICADO' THEN Valor END)), 0.80)
    FROM dbo.Parametro
    WHERE Clave LIKE 'PSICO[_]%'
)
SELECT x.DiagnosticoId, x.GradoId, GradoClave = g.Clave, Grado = g.Nombre, GradoOrden = g.Orden,
       x.Alfa, x.NElementos,
       Interpretacion = CASE WHEN x.Alfa < p.AlfaMinimo THEN 'Análisis más profundo'
                             WHEN x.Alfa >= p.AlfaIndicado THEN 'Indicado' ELSE 'Aceptable' END,
       ItemsCargados = (SELECT COUNT(*) FROM dbo.DiagnosticoItem i WHERE i.DiagnosticoId = x.DiagnosticoId AND i.GradoId = x.GradoId)
FROM dbo.DiagnosticoAlfaGrado x
CROSS JOIN p
JOIN dbo.CatGrado g ON g.GradoId = x.GradoId;
GO

PRINT '--- Parametros de las reglas ---';
SELECT Clave, Valor FROM dbo.Parametro WHERE Clave LIKE 'PSICO[_]%' ORDER BY Clave;
GO
