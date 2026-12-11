/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 016 - Nombres de los catalogos (v2.1)
   Contenido: corrige los nombres que 003 siembra sin acentos en
              CatGradoDificultad, CatEstatusReactivo y CatEstatusAsignacion,
              y renombra el estatus de asignacion 3 de "Evaluado (concluido)"
              a "Evaluado".
              Solo cambia un nombre si conserva el valor original de 003: un
              grado que el administrador ya renombro no se toca. La
              comparacion es sensible a acentos (la base usa CI_AI): una
              segunda ejecucion no cambia nada.
              Las letras acentuadas se escriben con NCHAR() para que el
              resultado no dependa de la codificacion con que se lea este
              archivo (sqlcmd sin -f 65001 lo leeria mal).
              Las claves (REGISTRADO, EN_EVALUACION...) no cambian.
   Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @a nchar(1) = NCHAR(225),   -- á
        @i nchar(1) = NCHAR(237),   -- í
        @o nchar(1) = NCHAR(243);   -- ó

UPDATE dbo.CatGradoDificultad SET Nombre = N'Muy f' + @a + N'cil'   WHERE GradoDificultadId = 1 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Muy facil';
UPDATE dbo.CatGradoDificultad SET Nombre = N'F' + @a + N'cil'       WHERE GradoDificultadId = 2 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Facil';
UPDATE dbo.CatGradoDificultad SET Nombre = N'Dif' + @i + N'cil'     WHERE GradoDificultadId = 4 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Dificil';
UPDATE dbo.CatGradoDificultad SET Nombre = N'Muy dif' + @i + N'cil' WHERE GradoDificultadId = 5 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Muy dificil';

UPDATE dbo.CatEstatusReactivo   SET Nombre = N'En evaluaci' + @o + N'n' WHERE EstatusReactivoId = 2   AND Nombre COLLATE Latin1_General_100_CS_AS = N'En evaluacion';
UPDATE dbo.CatEstatusAsignacion SET Nombre = N'En evaluaci' + @o + N'n' WHERE EstatusAsignacionId = 2 AND Nombre COLLATE Latin1_General_100_CS_AS = N'En evaluacion';
-- Mismo nombre que el estatus del reactivo y que las pantallas del diseño.
UPDATE dbo.CatEstatusAsignacion SET Nombre = N'Evaluado' WHERE EstatusAsignacionId = 3 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Evaluado (concluido)';
GO
