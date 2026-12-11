/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 018 - Dificultad en letras F, M y D (v2.3)
   Origen   : reunion del 19/11/2026, 00:17:59. El area usuaria decidio
              trabajar la dificultad con letra: "Si lo hacemos con letra,
              es F, M o D. Facil, medio o dificil... A nosotros nos
              funciona en los comites con letra".

   DECISION DE MIGRACION (documentada aqui porque NO es reversible sola):
   La escala anterior tenia 5 grados y los jueces ya dictaminaron con
   4 de ellos. Para no reescribir dictamenes ya emitidos -que son dato
   auditable y la bitacora es inmutable- NINGUNA fila se borra ni se
   reasigna:
     - Los grados 2, 3 y 4 pasan a ser F, M y D (activos, valor 1, 2 y 3).
     - Los grados 1 (Muy facil) y 5 (Muy dificil) quedan INACTIVOS y
       marcados "(historico)". Los dictamenes que los usan siguen
       apuntando a ellos y se leen igual que antes.
   La API solo ofrece los activos, asi que ningun dictamen nuevo puede
   usar los historicos.

   Si el area decide despues remapear los historicos a F o D, es un
   script aparte: implica modificar dictamenes ya emitidos y esa es una
   decision del area usuaria, no tecnica.

   Idempotente: se puede ejecutar varias veces.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- 1. Columnas nuevas del catalogo ---------- */

/* Clave de una letra: es lo que el area usa en los comites. */
IF COL_LENGTH('dbo.CatGradoDificultad', 'Clave') IS NULL
    ALTER TABLE dbo.CatGradoDificultad ADD Clave varchar(1) NULL;
GO

/* Sin esta columna no habia forma de retirar un grado del catalogo sin borrarlo
   (y borrarlo es imposible: ReactivoEvaluacion lo referencia). */
IF COL_LENGTH('dbo.CatGradoDificultad', 'Activo') IS NULL
    ALTER TABLE dbo.CatGradoDificultad ADD Activo bit NOT NULL
        CONSTRAINT DF_CatGradoDificultad_Activo DEFAULT (1);
GO

/* ---------- 2. Migracion de los cinco grados ----------
   Un solo UPDATE: UQ_CatGradoDificultad_Valor se verifica al terminar la
   instruccion, no fila por fila, asi que los valores pueden intercambiarse.  */
UPDATE dbo.CatGradoDificultad
SET Clave  = CASE GradoDificultadId WHEN 2 THEN 'F' WHEN 3 THEN 'M' WHEN 4 THEN 'D' ELSE NULL END,
    Nombre = CASE GradoDificultadId
                 WHEN 1 THEN N'Muy fácil (histórico)'
                 WHEN 2 THEN N'Fácil'
                 WHEN 3 THEN N'Medio'
                 WHEN 4 THEN N'Difícil'
                 WHEN 5 THEN N'Muy difícil (histórico)'
                 ELSE Nombre END,
    Valor  = CASE GradoDificultadId WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 4 THEN 3
                                    WHEN 1 THEN 4 WHEN 5 THEN 5 ELSE Valor END,
    Activo = CASE WHEN GradoDificultadId IN (2, 3, 4) THEN 1 ELSE 0 END
WHERE GradoDificultadId BETWEEN 1 AND 5;
GO

/* ---------- 3. Una sola letra activa por clave ---------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_CatGradoDificultad_ClaveActiva')
    CREATE UNIQUE INDEX UX_CatGradoDificultad_ClaveActiva
        ON dbo.CatGradoDificultad (Clave) WHERE Activo = 1 AND Clave IS NOT NULL;
GO

/* Un grado activo debe tener su letra; un historico no la necesita. */
IF OBJECT_ID(N'dbo.CK_CatGradoDificultad_ClaveActiva', N'C') IS NULL
    ALTER TABLE dbo.CatGradoDificultad ADD CONSTRAINT CK_CatGradoDificultad_ClaveActiva
        CHECK (Activo = 0 OR Clave IS NOT NULL);
GO

/* ---------- 4. Comprobacion ---------- */
PRINT '--- Catalogo de dificultad despues de 018 ---';
SELECT GradoDificultadId, Clave, Valor, Nombre, Activo
FROM dbo.CatGradoDificultad
ORDER BY Activo DESC, Valor;

PRINT '--- Dictamenes por grado (ninguno debe haber cambiado) ---';
SELECT g.GradoDificultadId, g.Clave, g.Nombre, g.Activo,
       Dictamenes = (SELECT COUNT(*) FROM dbo.ReactivoEvaluacion e WHERE e.GradoDificultadId = g.GradoDificultadId),
       Propuestas = (SELECT COUNT(*) FROM dbo.Reactivo r WHERE r.GradoDificultadPropuestoId = g.GradoDificultadId)
FROM dbo.CatGradoDificultad g
ORDER BY g.Activo DESC, g.Valor;
GO
