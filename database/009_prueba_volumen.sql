/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 009 - Prueba de volumen (50,000 reactivos)
   USO      : SOLO en una base de pruebas (scripts 001 a 007). Genera
              datos sinteticos y mide las consultas de la pantalla de
              seleccion y de los listados. Criterio (EDT 3.3): cada
              consulta < 3000 ms con 50,000 reactivos, sin descifrar.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
GO

/* ---------- Datos base ---------- */
IF NOT EXISTS (SELECT 1 FROM bdr.CatLlaveCifrado)
    INSERT bdr.CatLlaveCifrado (Alias) VALUES (N'kek-volumen');
INSERT bdr.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash)
SELECT r.RolId, v.u, v.u, N'Volumen', v.u + N'@volumen.test', N'hash-de-prueba'
FROM (VALUES ('ADMIN', N'vadmin'), ('CAPT', N'vcapt'), ('JUEZ', N'vjuez'), ('DISEÑADOR', N'vdis')) v(rol, u)
JOIN bdr.Rol r ON r.Clave = v.rol
WHERE NOT EXISTS (SELECT 1 FROM bdr.Usuario x WHERE x.NombreUsuario = v.u);

INSERT bdr.CatArea (Clave, Nombre)
SELECT 'V' + CAST(n AS varchar(3)), N'Area de volumen ' + CAST(n AS nvarchar(3))
FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10)) a(n)
WHERE NOT EXISTS (SELECT 1 FROM bdr.CatArea WHERE Clave = 'V' + CAST(n AS varchar(3)));
GO

/* ---------- Generacion ---------- */
DECLARE @t0 datetime2 = SYSDATETIME();
DECLARE @capt int  = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'vcapt');
DECLARE @juez int  = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'vjuez');
DECLARE @admin int = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'vadmin');
DECLARE @dis int   = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'vdis');
DECLARE @llave smallint = (SELECT LlaveCifradoId FROM bdr.CatLlaveCifrado WHERE Activa = 1);
DECLARE @areas TABLE (n int IDENTITY(1,1), AreaId int);
INSERT @areas (AreaId) SELECT AreaId FROM bdr.CatArea WHERE Clave LIKE 'V%' ORDER BY AreaId;

EXEC sp_set_session_context N'UsuarioId', @capt;

/* 50,000 reactivos: 60% se llevaran a Evaluado, 20% Registrado, 10% En evaluacion, 10% Inactivo */
;WITH g AS (
    SELECT TOP (50000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
    FROM sys.all_objects a CROSS JOIN sys.all_objects b)
INSERT bdr.Reactivo (Clave, AreaId, DescripcionCifrada, DescripcionHmac, DekCifrada, LlaveCifradoId,
                     EstatusReactivoId, CreadoPorUsuarioId)
SELECT N'P' + RIGHT(N'000000' + CAST(g.i AS nvarchar(10)), 6),
       (SELECT AreaId FROM @areas WHERE n = (g.i % 10) + 1),
       CAST(REPLICATE(CAST(0xAB AS varbinary(max)), 600) AS varbinary(max)),   -- ~600 bytes
       CONVERT(binary(32), HASHBYTES('SHA2_256', CAST(g.i AS varchar(10)))),
       0xD1, @llave,
       CASE WHEN g.i % 10 < 6 THEN 2          -- se llevan a Evaluado mas abajo
            WHEN g.i % 10 < 8 THEN 1
            WHEN g.i % 10 < 9 THEN 2
            ELSE 4 END,
       @capt
FROM g;

/* 4 respuestas por reactivo */
INSERT bdr.ReactivoRespuesta (ReactivoId, Orden, TextoCifrado, TextoHmac, DekCifrada, LlaveCifradoId, EsCorrecta)
SELECT r.ReactivoId, o.o, 0xB0, CONVERT(binary(32), HASHBYTES('SHA2_256', CAST(o.o AS varchar(2)))),
       0xD0, @llave, CASE WHEN o.o = 1 THEN 1 ELSE 0 END
FROM bdr.Reactivo r
CROSS JOIN (VALUES (1),(2),(3),(4)) o(o)
WHERE r.Clave LIKE N'P%';

/* Asignacion + evaluacion + conclusion para el 60% (claves terminadas en 0-5) */
EXEC sp_set_session_context N'UsuarioId', @admin;
INSERT bdr.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, EstatusAsignacionId)
SELECT ReactivoId, @juez, @admin, 1, 2
FROM bdr.Reactivo
WHERE Clave LIKE N'P%' AND CAST(RIGHT(Clave, 6) AS int) % 10 < 6;

INSERT bdr.ReactivoEvaluacion (AsignacionId, GradoDificultadId, Puntuacion)
SELECT a.AsignacionId, 1 + (a.AsignacionId % 5), CAST(5 + (a.AsignacionId % 6) AS decimal(4,2))
FROM bdr.ReactivoAsignacion a
JOIN bdr.Reactivo r ON r.ReactivoId = a.ReactivoId
WHERE r.Clave LIKE N'P%';

UPDATE a SET EstatusAsignacionId = 3, FechaConclusion = SYSDATETIME()
FROM bdr.ReactivoAsignacion a
JOIN bdr.Reactivo r ON r.ReactivoId = a.ReactivoId
WHERE r.Clave LIKE N'P%';

UPDATE bdr.Reactivo SET EstatusReactivoId = 3
WHERE Clave LIKE N'P%' AND CAST(RIGHT(Clave, 6) AS int) % 10 < 6;

/* Una evaluacion con 200 reactivos (seleccion set-based) */
DECLARE @ex int;
EXEC bdr.usp_CrearExamen N'EX-VOL', N'Evaluacion de volumen', NULL, NULL, @dis, @ex OUTPUT;
EXEC sp_set_session_context N'UsuarioId', @dis;
INSERT bdr.ExamenReactivo (ExamenId, ReactivoId, Orden, SeleccionadoPorUsuarioId)
SELECT TOP (200) @ex, ReactivoId, ROW_NUMBER() OVER (ORDER BY ReactivoId), @dis
FROM bdr.Reactivo WHERE EstatusReactivoId = 3 AND Clave LIKE N'P%' ORDER BY ReactivoId;

SELECT N'Generacion (ms)' AS Paso, DATEDIFF(MILLISECOND, @t0, SYSDATETIME()) AS Ms;
SELECT COUNT(*) AS Reactivos, (SELECT COUNT(*) FROM bdr.ReactivoRespuesta) AS Respuestas,
       (SELECT COUNT(*) FROM bdr.Bitacora) AS FilasBitacora FROM bdr.Reactivo;
GO

/* ---------- Mediciones (cada una en su propio lote, cache tibia) ---------- */
CREATE TABLE #m (Consulta nvarchar(80), Ms int, Filas int);
GO
DECLARE @t datetime2, @n int;

SET @t = SYSDATETIME();
SELECT TOP (50) ReactivoId, Clave, Area, VecesUtilizado, PuntuacionPromedio, DificultadPromedio
INTO #x1 FROM bdr.vw_ReactivosDisponibles ORDER BY Clave;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Seleccion del Diseñador: primera pagina (50)', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT @n = COUNT(*) FROM bdr.vw_ReactivosDisponibles;
INSERT #m VALUES (N'Seleccion del Diseñador: total disponibles', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT ReactivoId, Clave, Area, EstatusClave, VecesUtilizado
INTO #x2 FROM bdr.vw_ReactivoResumen
WHERE EstatusReactivoId = 3 AND AreaId = (SELECT MIN(AreaId) FROM bdr.CatArea WHERE Clave LIKE 'V%')
ORDER BY Clave OFFSET 500 ROWS FETCH NEXT 50 ROWS ONLY;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Listado filtrado por area y estatus (pagina 11)', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT ReactivoId, Clave, Area, EstatusClave
INTO #x3 FROM bdr.vw_ReactivoResumen WHERE Clave LIKE N'P0123%' ORDER BY Clave;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Busqueda por clave (prefijo)', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT * INTO #x4 FROM bdr.vw_Rep_ReactivosPorArea;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Reporte por area', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT * INTO #x5 FROM bdr.vw_Rep_AvanceJuez;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Reporte de avance por juez', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT TOP (50) * INTO #x6 FROM bdr.vw_Bitacora WHERE ReactivoId = (SELECT MIN(ReactivoId) FROM bdr.Reactivo WHERE Clave = N'P012345') ORDER BY FechaHora DESC;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Bitacora de un reactivo', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

/* Bitacora (RF-22): misma forma que las consultas de la API, con el indice del script 012 */
SET @t = SYSDATETIME();
SELECT TOP (50) b.BitacoraId, b.FechaHora, b.Usuario, b.Accion, b.Campo INTO #x7
FROM bdr.vw_Bitacora b ORDER BY b.FechaHora DESC, b.BitacoraId DESC;
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Bitacora: ultimas 50 filas sin filtros', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT @n = COUNT(*) FROM bdr.vw_Bitacora b;
INSERT #m VALUES (N'Bitacora: total sin filtros', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT b.BitacoraId, b.FechaHora, b.Usuario, b.Accion INTO #x8
FROM bdr.vw_Bitacora b WHERE b.FechaHora >= CAST(SYSDATETIME() AS date) AND b.FechaHora < DATEADD(DAY, 1, CAST(SYSDATETIME() AS date))
ORDER BY b.FechaHora DESC, b.BitacoraId DESC OFFSET 1000 ROWS FETCH NEXT 50 ROWS ONLY OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Bitacora: hoy, pagina 21', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT b.BitacoraId, b.FechaHora, b.Usuario, b.Accion INTO #x9
FROM bdr.vw_Bitacora b WHERE b.Accion = 'UPDATE'
ORDER BY b.FechaHora DESC, b.BitacoraId DESC OFFSET 0 ROWS FETCH NEXT 50 ROWS ONLY OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Bitacora: por accion UPDATE', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT @n = COUNT(*) FROM bdr.vw_Bitacora b WHERE b.UsuarioId = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'vcapt') OPTION (RECOMPILE);
INSERT #m VALUES (N'Bitacora: total de un usuario', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SET @t = SYSDATETIME();
SELECT TOP (50) b.BitacoraId, b.FechaHora, b.Campo INTO #x10
FROM bdr.vw_Bitacora b WHERE b.ReactivoClave LIKE N'P0123%' ORDER BY b.FechaHora DESC, b.BitacoraId DESC OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT #m VALUES (N'Bitacora: por prefijo de clave de reactivo', DATEDIFF(MILLISECOND, @t, SYSDATETIME()), @n);

SELECT CASE WHEN Ms < 3000 THEN 'OK  ' ELSE 'LENTO' END AS Res, Consulta, Ms, Filas FROM #m;
GO
DROP TABLE #m;
GO
