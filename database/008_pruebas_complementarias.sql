/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 008 - Pruebas complementarias de la BD
   USO      : Base de pruebas con los scripts 001 a 007 (puede ejecutarse
              despues del 006). No es reejecutable.
              Deja listos el reactivo 'RC' y las evaluaciones 'EX-C1' y
              'EX-C2' para la prueba de concurrencia (010_prueba_concurrencia.ps1).
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
GO

CREATE TABLE #r (Caso varchar(50), Esperado nvarchar(60), Obtenido nvarchar(60));
GO

/* ---------- Datos base (si no existen) ---------- */
IF NOT EXISTS (SELECT 1 FROM dbo.CatLlaveCifrado)
    INSERT dbo.CatLlaveCifrado (Alias) VALUES (N'kek-prueba');
INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash)
SELECT r.RolId, v.u, v.u, N'Prueba', v.u + N'@prueba.test', N'hash-de-prueba'
FROM (VALUES ('ADMIN', N'admin1'), ('CAPT', N'capt1'), ('CAPT', N'capt2'), ('JUEZ', N'juez1'),
             ('JUEZ', N'juez2'), ('DISEÑADOR', N'dis1')) v(rol, u)
JOIN dbo.Rol r ON r.Clave = v.rol
WHERE NOT EXISTS (SELECT 1 FROM dbo.Usuario x WHERE x.NombreUsuario = v.u);
GO

/* Ayudante: crea un reactivo valido y, si @Evaluar = 1, lo lleva a Evaluado */
CREATE PROCEDURE #mk @Clave nvarchar(30), @Evaluar bit, @Id int OUTPUT
AS
BEGIN
    DECLARE @capt int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'capt1');
    DECLARE @admin int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'admin1');
    DECLARE @j1 int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'juez1');
    DECLARE @area int = (SELECT TOP 1 AreaId FROM dbo.CatArea ORDER BY AreaId);
    DECLARE @llave smallint = (SELECT LlaveCifradoId FROM dbo.CatLlaveCifrado WHERE Activa = 1);
    DECLARE @a int;
    EXEC sp_set_session_context N'UsuarioId', @capt;
    INSERT dbo.Reactivo (Clave, AreaId, DescripcionCifrada, DescripcionHmac, DekCifrada, LlaveCifradoId, CreadoPorUsuarioId)
    VALUES (@Clave, @area, 0xA1, CONVERT(binary(32), HASHBYTES('SHA2_256', @Clave)), 0xD1, @llave, @capt);
    SET @Id = SCOPE_IDENTITY();
    INSERT dbo.ReactivoRespuesta (ReactivoId, Orden, TextoCifrado, TextoHmac, DekCifrada, LlaveCifradoId, EsCorrecta)
    VALUES (@Id, 1, 0xB1, CONVERT(binary(32), HASHBYTES('SHA2_256', N'1')), 0xD0, @llave, 1),
           (@Id, 2, 0xB2, CONVERT(binary(32), HASHBYTES('SHA2_256', N'2')), 0xD0, @llave, 0);
    IF @Evaluar = 1
    BEGIN
        EXEC dbo.usp_AsignarReactivo @Id, @j1, @admin;
        SELECT @a = AsignacionId FROM dbo.ReactivoAsignacion WHERE ReactivoId = @Id AND JuezUsuarioId = @j1;
        EXEC dbo.usp_GuardarEvaluacion @a, @j1, 3, 8.00;
        EXEC dbo.usp_ConcluirEvaluacion @a, @j1;
    END;
END;
GO

DECLARE @admin int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'admin1');
DECLARE @capt1 int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'capt1');
DECLARE @capt2 int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'capt2');
DECLARE @j1 int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'juez1');
DECLARE @j2 int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'juez2');
DECLARE @dis int = (SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = N'dis1');
DECLARE @e nvarchar(60), @s nvarchar(60), @ex1 int, @ex2 int, @exc1 int, @exc2 int, @k smallint;
DECLARE @T1 int, @T2 int, @T3 int, @T4 int, @T5 int, @T7 int, @RC int, @aT1 int;

EXEC #mk N'T1', 1, @T1 OUTPUT;     -- Evaluado
EXEC #mk N'T2', 1, @T2 OUTPUT;     -- Evaluado
EXEC #mk N'T3', 0, @T3 OUTPUT;     -- Registrado
EXEC #mk N'T4', 1, @T4 OUTPUT;     -- Evaluado
EXEC #mk N'T5', 1, @T5 OUTPUT;     -- Evaluado
EXEC #mk N'T7', 0, @T7 OUTPUT;     -- Registrado
EXEC #mk N'RC', 1, @RC OUTPUT;     -- Evaluado, para concurrencia
SELECT @aT1 = AsignacionId FROM dbo.ReactivoAsignacion WHERE ReactivoId = @T1;

/* ---------- Reglas de integridad directas ---------- */
-- RN-13: no se elimina un reactivo
SET @e = N'OK';
BEGIN TRY DELETE dbo.Reactivo WHERE ReactivoId = @T3; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-13 DELETE reactivo', N'50041', @e);

-- RN-07: evaluacion de una asignacion concluida no se modifica por UPDATE directo
SET @e = N'OK';
BEGIN TRY UPDATE dbo.ReactivoEvaluacion SET Puntuacion = 1 WHERE AsignacionId = @aT1; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-07 UPDATE evaluacion concluida', N'50021', @e);

SET @e = N'OK';
BEGIN TRY DELETE dbo.ReactivoEvaluacion WHERE AsignacionId = @aT1; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-07 DELETE evaluacion', N'50021', @e);

-- RN-06: concluir saltandose el procedimiento y sin evaluacion
EXEC dbo.usp_AsignarReactivo @T3, @j1, @admin;
SET @e = N'OK';
BEGIN TRY
    UPDATE dbo.ReactivoAsignacion SET EstatusAsignacionId = 3, FechaConclusion = SYSDATETIME()
    WHERE ReactivoId = @T3 AND JuezUsuarioId = @j1;
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-06 concluir sin evaluacion (UPDATE)', N'50020', @e);

-- RN-07: reabrir una asignacion concluida
SET @e = N'OK';
BEGIN TRY UPDATE dbo.ReactivoAsignacion SET EstatusAsignacionId = 2 WHERE AsignacionId = @aT1; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-07 reabrir asignacion concluida', N'50021', @e);

-- RN-04: INSERT directo con alguien que no es juez
SET @e = N'OK';
BEGIN TRY
    INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo)
    VALUES (@T3, @capt1, @admin, 1);
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-04 INSERT asignacion a no juez', N'50012', @e);

-- RN-03: INSERT directo sobre un reactivo Evaluado
SET @e = N'OK';
BEGIN TRY
    INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo)
    VALUES (@T2, @j2, @admin, 1);
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-03 INSERT asignacion a Evaluado', N'50010', @e);

-- RN-09: asignar como no-admin
SET @e = N'OK';
BEGIN TRY
    INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo)
    VALUES (@T3, @j2, @capt1, 1);
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Asignar como no administrador', N'50001', @e);

/* ---------- Reordenar reactivos de una evaluacion (RF-19) ---------- */
EXEC dbo.usp_CrearExamen N'EX-T1', N'Examen T1', NULL, NULL, @dis, @ex1 OUTPUT;
EXEC dbo.usp_AgregarReactivoExamen @ex1, @T1, @dis;
EXEC dbo.usp_AgregarReactivoExamen @ex1, @T2, @dis;
INSERT #r SELECT 'Orden inicial', N'T1:1,T2:2',
    STRING_AGG(CAST(r.Clave + N':' + CAST(er.Orden AS nvarchar(5)) AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY er.Orden)
FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId WHERE er.ExamenId = @ex1;

DECLARE @o dbo.tt_OrdenReactivo;
INSERT @o VALUES (@T1, 2), (@T2, 1);
EXEC dbo.usp_ReordenarReactivosExamen @ex1, @dis, @o;
INSERT #r SELECT 'Orden tras reordenar', N'T2:1,T1:2',
    STRING_AGG(CAST(r.Clave + N':' + CAST(er.Orden AS nvarchar(5)) AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY er.Orden)
FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId WHERE er.ExamenId = @ex1;
INSERT #r SELECT 'Bitacora ORDEN_EXAMEN', N'2', CAST(COUNT(*) AS nvarchar(60)) FROM dbo.Bitacora WHERE Accion = 'ORDEN_EXAMEN';

DECLARE @o2 dbo.tt_OrdenReactivo;
INSERT @o2 VALUES (@T3, 1);
SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_ReordenarReactivosExamen @ex1, @dis, @o2; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Reordenar reactivo ajeno', N'50038', @e);

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_ReordenarReactivosExamen @ex1, @admin, @o; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Reordenar como ADMIN', N'50001', @e);

EXEC dbo.usp_CrearExamen N'EX-T2', N'Examen T2', NULL, NULL, @dis, @ex2 OUTPUT;
EXEC dbo.usp_CancelarExamen @ex2, @dis;
SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_ReordenarReactivosExamen @ex2, @dis, @o2; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Reordenar evaluacion cancelada', N'50034', @e);

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_AgregarReactivoExamen @ex2, @T4, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Agregar a evaluacion cancelada', N'50034', @e);

/* ---------- Baja logica (RF-09, RN-13) ---------- */
EXEC dbo.usp_AgregarReactivoExamen @ex1, @T4, @dis;    -- T4 queda en evaluacion vigente

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_InactivarReactivo @T4, @admin; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Baja de reactivo utilizado', N'50035', @e);

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_InactivarReactivo @T3, @admin; END TRY      -- T3 esta En evaluacion
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Baja de reactivo En evaluacion', N'50010', @e);

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_InactivarReactivo @T5, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Baja por DISEÑADOR', N'50001', @e);

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_InactivarReactivo @T7, @capt2; END TRY      -- reactivo de capt1
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CAPT da de baja reactivo ajeno', N'50001', @e);

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_InactivarReactivo @T5, @capt1; END TRY      -- propio pero Evaluado
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CAPT da de baja propio Evaluado', N'50001', @e);

EXEC dbo.usp_InactivarReactivo @T7, @capt1;                         -- propio y Registrado
INSERT #r SELECT 'CAPT da de baja propio Registrado', N'4', CAST(EstatusReactivoId AS nvarchar(60)) FROM dbo.Reactivo WHERE ReactivoId = @T7;

EXEC dbo.usp_InactivarReactivo @T5, @admin;                         -- ADMIN, Evaluado libre
INSERT #r SELECT 'ADMIN da de baja Evaluado libre', N'4', CAST(EstatusReactivoId AS nvarchar(60)) FROM dbo.Reactivo WHERE ReactivoId = @T5;
INSERT #r SELECT 'Inactivo no aparece en seleccion', N'0', CAST(COUNT(*) AS nvarchar(60)) FROM dbo.vw_ReactivosDisponibles WHERE ReactivoId = @T5;

SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_AgregarReactivoExamen @ex1, @T5, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Inactivo no se selecciona', N'50031', @e);

/* ---------- Rotacion de llaves (RF-26) ---------- */
SET @e = N'OK';
BEGIN TRY EXEC dbo.usp_RotarLlaveCifrado N'kek-prueba-2', @capt1, @k OUTPUT; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Rotar llave sin ser ADMIN', N'50001', @e);

EXEC dbo.usp_RotarLlaveCifrado N'kek-prueba-2', @admin, @k OUTPUT;
INSERT #r SELECT 'Una sola llave activa', N'1', CAST(COUNT(*) AS nvarchar(60)) FROM dbo.CatLlaveCifrado WHERE Activa = 1;
INSERT #r SELECT 'Llave anterior retirada', N'1', CAST(COUNT(*) AS nvarchar(60)) FROM dbo.CatLlaveCifrado WHERE Activa = 0 AND FechaRetiro IS NOT NULL;
INSERT #r SELECT 'Bitacora ROTACION_LLAVE', N'1', CAST(COUNT(*) AS nvarchar(60)) FROM dbo.Bitacora WHERE Accion = 'ROTACION_LLAVE';
INSERT #r SELECT 'DEK pendientes de rotar > 0', N'1', CASE WHEN COUNT(*) > 0 THEN N'1' ELSE N'0' END FROM dbo.vw_DekPendienteRotacion;

/* ---------- Vistas ---------- */
INSERT #r SELECT 'vw_EvaluacionPorJuez T1', N'8.00 / Media', CAST(Puntuacion AS nvarchar(20)) + N' / ' + Dificultad FROM dbo.vw_EvaluacionPorJuez WHERE ReactivoId = @T1;
INSERT #r SELECT 'vw_ReactivosUtilizados T1', N'EX-T1 / 1', ExamenClave + N' / ' + CAST(COUNT(*) OVER () AS nvarchar(5)) FROM dbo.vw_ReactivosUtilizados WHERE ReactivoId = @T1;
INSERT #r SELECT 'vw_Bitacora con usuario', N'1', CASE WHEN COUNT(*) > 0 THEN N'1' ELSE N'0' END FROM dbo.vw_Bitacora WHERE Usuario IS NOT NULL AND ReactivoClave IS NOT NULL;
INSERT #r SELECT 'Rep. por estatus suma = total', N'1',
    CASE WHEN (SELECT SUM(Total) FROM dbo.vw_Rep_ReactivosPorEstatus) = (SELECT COUNT(*) FROM dbo.Reactivo) THEN N'1' ELSE N'0' END;
INSERT #r SELECT 'Rep. por area suma = total', N'1',
    CASE WHEN (SELECT SUM(Total) FROM dbo.vw_Rep_ReactivosPorArea) = (SELECT COUNT(*) FROM dbo.Reactivo) THEN N'1' ELSE N'0' END;
INSERT #r SELECT 'Rep. avance juez: 2 jueces', N'2', CAST(COUNT(*) AS nvarchar(60)) FROM dbo.vw_Rep_AvanceJuez;

/* ---------- Rotacion de llaves: reenvolver una DEK no es un cambio de contenido (RF-26, RN-12) ---------- */
-- T1 esta Evaluado y en una evaluacion vigente (EX-T1): cambiar la DEK envuelta de sus respuestas y del reactivo no
-- debe rechazarse (50035) ni regresarlo a Registrado.
EXEC sp_set_session_context N'UsuarioId', @admin;
UPDATE dbo.ReactivoRespuesta SET DekCifrada = 0xD9 WHERE ReactivoId = @T1;
UPDATE dbo.Reactivo SET DekCifrada = 0xD8 WHERE ReactivoId = @T1;
INSERT #r SELECT 'Reenvolver DEK de reactivo usado: sigue Evaluado', N'3',
    CAST(EstatusReactivoId AS nvarchar(60)) FROM dbo.Reactivo WHERE ReactivoId = @T1;
-- en cambio, modificar el contenido de una respuesta si es de solo lectura
SET @e = N'OK';
BEGIN TRY UPDATE dbo.ReactivoRespuesta SET EsCorrecta = 1 - EsCorrecta WHERE ReactivoId = @T1; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Cambiar contenido de respuesta de reactivo usado', N'50035', @e);

/* ---------- Preparar prueba de concurrencia ---------- */
EXEC dbo.usp_CrearExamen N'EX-C1', N'Concurrencia 1', NULL, NULL, @dis, @exc1 OUTPUT;
EXEC dbo.usp_CrearExamen N'EX-C2', N'Concurrencia 2', NULL, NULL, @dis, @exc2 OUTPUT;

SELECT CASE WHEN Esperado = Obtenido THEN 'OK  ' ELSE 'FALLA' END AS Res, Caso, Esperado, Obtenido FROM #r;
SELECT SUM(CASE WHEN Esperado = Obtenido THEN 1 ELSE 0 END) AS Aprobadas,
       SUM(CASE WHEN Esperado <> Obtenido THEN 1 ELSE 0 END) AS Fallidas FROM #r;
GO
DROP TABLE #r;
GO
