/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 024 - Asistente de IA en el alta de reactivos (v2.6)
   Origen   : decision del area usuaria del 09/12/2026. La IA (Azure
              OpenAI) sugiere enunciado, argumentacion y respuestas a
              partir del plan analitico; el docente acepta, edita o
              descarta cada sugerencia.
   Contenido:
     Parametros en dbo.Parametro (los cambia el ADMIN en
     Administracion > Asistente IA, sin reiniciar el sitio):
       IA_HABILITADA     1 = encendido, 0 = apagado
       IA_LIMITE_DIARIO  sugerencias por usuario al dia (50)
   La conexion con Azure OpenAI (endpoint, despliegue y nombre del
   secreto con la llave) va en appsettings / web.config, seccion "IA".
   Bitacora (sin tablas nuevas):
       Accion IA_SUGERENCIA : cada sugerencia pedida (sin el texto).
       Accion IA_RESULTADO  : al guardar, que piezas se aceptaron,
                              editaron o descartaron.
       Accion CONFIG_IA     : cambios de estos parametros.
   Idempotente: no pisa valores que el ADMIN ya haya cambiado.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

INSERT dbo.Parametro (Clave, Valor, Descripcion)
SELECT p.Clave, p.Valor, p.Descripcion
FROM (VALUES
    ('IA_HABILITADA',    N'1',  N'Asistente de IA en el alta de reactivos (1 = encendido, 0 = apagado)'),
    ('IA_LIMITE_DIARIO', N'50', N'Sugerencias de IA por usuario al día')
) AS p (Clave, Valor, Descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Parametro x WHERE x.Clave = p.Clave);
GO

PRINT '--- Parametros del asistente de IA ---';
SELECT Clave, Valor, Descripcion FROM dbo.Parametro WHERE Clave LIKE 'IA[_]%' ORDER BY Clave;
GO
