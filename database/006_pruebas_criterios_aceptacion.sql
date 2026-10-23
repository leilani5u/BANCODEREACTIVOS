/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 006 - Pruebas de los criterios de aceptacion de la BD
   USO      : SOLO en una base de datos de pruebas recien creada con los
              scripts 001 a 005. Inserta datos de prueba y NO es
              reejecutable (la bitacora es inmutable). Cubre CA-01 a CA-10,
              CA-13, CA-14, CA-15 y reglas RN-12 / parametro de cancelacion.
              Los contenidos "cifrados" son bytes de relleno: el cifrado real
              lo hace la aplicacion.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
GO

CREATE TABLE #r (Caso varchar(40), Esperado nvarchar(60), Obtenido nvarchar(60));
GO

/* ---------- Datos base ---------- */
INSERT bdr.CatLlaveCifrado (Alias) VALUES (N'kek-prueba');
DECLARE @pw nvarchar(255) = N'hash-de-prueba';
INSERT bdr.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash)
SELECT r.RolId, v.u, v.u, N'Prueba', v.u + N'@prueba.test', @pw
FROM (VALUES ('ADMIN', N'admin1'), ('CAPT', N'capt1'), ('JUEZ', N'juez1'),
             ('JUEZ', N'juez2'), ('DISEÑADOR', N'dis1')) v(rol, u)
JOIN bdr.Rol r ON r.Clave = v.rol;
GO

DECLARE @admin int = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'admin1');
DECLARE @capt  int = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'capt1');
DECLARE @j1    int = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'juez1');
DECLARE @j2    int = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'juez2');
DECLARE @dis   int = (SELECT UsuarioId FROM bdr.Usuario WHERE NombreUsuario = N'dis1');
DECLARE @area  int = (SELECT AreaId FROM bdr.CatArea WHERE Clave = 'GEN');
DECLARE @llave smallint = (SELECT LlaveCifradoId FROM bdr.CatLlaveCifrado WHERE Alias = N'kek-prueba');
DECLARE @hmac binary(32) = CONVERT(binary(32), HASHBYTES('SHA2_256', N'base'));
DECLARE @e nvarchar(60), @n int, @ex1 int, @ex2 int, @a1 int, @a2 int, @a3 int;
DECLARE @R1 int, @R2 int, @R3 int, @R4 int;

EXEC sp_set_session_context N'UsuarioId', @capt;

/* Reactivos: R1 y R3 validos, R2 sin respuesta correcta, R4 solo para CA-01/CA-08 */
INSERT bdr.Reactivo (Clave, AreaId, DescripcionCifrada, DescripcionHmac, DekCifrada, LlaveCifradoId, CreadoPorUsuarioId)
VALUES (N'R1', @area, 0xA1A1, CONVERT(binary(32), HASHBYTES('SHA2_256', N'R1')), 0xD1, @llave, @capt),
       (N'R2', @area, 0xA2A2, CONVERT(binary(32), HASHBYTES('SHA2_256', N'R2')), 0xD2, @llave, @capt),
       (N'R3', @area, 0xA3A3, CONVERT(binary(32), HASHBYTES('SHA2_256', N'R3')), 0xD3, @llave, @capt);
SELECT @R1 = ReactivoId FROM bdr.Reactivo WHERE Clave = N'R1';
SELECT @R2 = ReactivoId FROM bdr.Reactivo WHERE Clave = N'R2';
SELECT @R3 = ReactivoId FROM bdr.Reactivo WHERE Clave = N'R3';

INSERT bdr.ReactivoRespuesta (ReactivoId, Orden, TextoCifrado, TextoHmac, DekCifrada, LlaveCifradoId, EsCorrecta)
SELECT x.rid, x.o, 0xB0, @hmac, 0xD0, @llave, x.ok
FROM (VALUES (@R1,1,1),(@R1,2,0),(@R2,1,0),(@R2,2,0),(@R3,1,1),(@R3,2,0)) x(rid,o,ok);

/* CA-01: clave duplicada */
SET @e = N'OK';
BEGIN TRY
    INSERT bdr.Reactivo (Clave, AreaId, DescripcionCifrada, DescripcionHmac, DekCifrada, LlaveCifradoId, CreadoPorUsuarioId)
    VALUES (N'R1', @area, 0xAA, @hmac, 0xD1, @llave, @capt);
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-01 clave duplicada', N'2627', @e);

/* CA-13: respuesta solo con imagen se acepta; sin texto ni imagen se rechaza */
SET @e = N'OK';
BEGIN TRY
    INSERT bdr.ReactivoRespuesta (ReactivoId, Orden, ImagenCifrada, ImagenTipoMime, ImagenHmac, DekCifrada, LlaveCifradoId)
    VALUES (@R2, 3, 0xCC, 'image/png', @hmac, 0xD0, @llave);
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-13a respuesta solo imagen', N'OK', @e);

SET @e = N'OK';
BEGIN TRY
    INSERT bdr.ReactivoRespuesta (ReactivoId, Orden, DekCifrada, LlaveCifradoId)
    VALUES (@R2, 4, 0xD0, @llave);
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-13b respuesta vacia', N'547', @e);

/* CA-02: asignar sin respuesta correcta */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_AsignarReactivo @R2, @j1, @admin; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-02 sin respuesta correcta', N'50011', @e);

/* RN-04: asignar a quien no es juez */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_AsignarReactivo @R1, @capt, @admin; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-04 asignar a no juez', N'50012', @e);

/* Flujo con dos jueces sobre R1 */
EXEC bdr.usp_AsignarReactivo @R1, @j1, @admin;
EXEC bdr.usp_AsignarReactivo @R1, @j2, @admin;
INSERT #r SELECT 'Asignar: reactivo En evaluacion', N'2', CAST(EstatusReactivoId AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;

SELECT @a1 = AsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @R1 AND JuezUsuarioId = @j1;
SELECT @a2 = AsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @R1 AND JuezUsuarioId = @j2;

/* CA-03: un juez no opera la asignacion de otro */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_GuardarEvaluacion @a1, @j2, 3, 7.5, N'x'; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-03 asignacion ajena', N'50002', @e);

/* CA-04: concluir sin puntuacion */
EXEC bdr.usp_GuardarEvaluacion @a1, @j1, @GradoDificultadId = 3;
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_ConcluirEvaluacion @a1, @j1; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-04 concluir sin puntuacion', N'50020', @e);

/* CA-05: concluye solo un juez */
EXEC bdr.usp_GuardarEvaluacion @a1, @j1, @Puntuacion = 8.00, @Observacion = N'Buen reactivo';
EXEC bdr.usp_ConcluirEvaluacion @a1, @j1;
INSERT #r SELECT 'CA-05 un juez concluye', N'2', CAST(EstatusReactivoId AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;

/* RN-07: no se modifica una evaluacion concluida */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_GuardarEvaluacion @a1, @j1, 5, 5.0, N'cambio'; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-07 evaluacion concluida', N'50021', @e);

/* CA-06: concluye el segundo juez */
EXEC bdr.usp_GuardarEvaluacion @a2, @j2, 4, 6.00;
EXEC bdr.usp_ConcluirEvaluacion @a2, @j2;
INSERT #r SELECT 'CA-06 segundo juez concluye', N'3', CAST(EstatusReactivoId AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;
INSERT #r SELECT 'RF-17 promedios (7.00 / 3.50)', N'7.000000 / 3.500000',
       CAST(PuntuacionPromedio AS nvarchar(30)) + N' / ' + CAST(DificultadPromedio AS nvarchar(30))
FROM bdr.vw_ReactivoResumen WHERE ReactivoId = @R1;

/* R3 con un solo juez -> Evaluado */
EXEC bdr.usp_AsignarReactivo @R3, @j1, @admin;
SELECT @a3 = AsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @R3;
EXEC bdr.usp_GuardarEvaluacion @a3, @j1, 2, 9.00;
EXEC bdr.usp_ConcluirEvaluacion @a3, @j1;

/* CA-07: ADMIN no crea evaluaciones (procedimiento y trigger) */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_CrearExamen N'EX-ADM', N'Intento admin', NULL, NULL, @admin, @n OUTPUT; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-07a ADMIN crea examen (proc)', N'50001', @e);
SET @e = N'OK';
BEGIN TRY INSERT bdr.Examen (Clave, Nombre, CreadoPorUsuarioId) VALUES (N'EX-ADM2', N'Directo', @admin); END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-07b ADMIN crea examen (INSERT)', N'50001', @e);

EXEC bdr.usp_CrearExamen N'EX-A', N'Examen A', NULL, NULL, @dis, @ex1 OUTPUT;
EXEC bdr.usp_CrearExamen N'EX-B', N'Examen B', NULL, NULL, @dis, @ex2 OUTPUT;

/* CA-08: reactivo no Evaluado */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_AgregarReactivoExamen @ex1, @R2, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-08 reactivo no Evaluado', N'50031', @e);
INSERT #r SELECT 'CA-08 contador sin cambio', N'0', CAST(VecesUtilizado AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R2;

/* ADMIN no selecciona reactivos (RN-09) */
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_AgregarReactivoExamen @ex1, @R1, @admin; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-09 ADMIN selecciona', N'50001', @e);

/* Disponibles antes de usar R1 */
INSERT #r SELECT 'RF-18 R1 disponible', N'1', CAST(COUNT(*) AS nvarchar(60)) FROM bdr.vw_ReactivosDisponibles WHERE ReactivoId = @R1;

/* CA-09: R1 en A, luego en B */
EXEC bdr.usp_AgregarReactivoExamen @ex1, @R1, @dis;
INSERT #r SELECT 'CA-09 VecesUtilizado = 1', N'1', CAST(VecesUtilizado AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_AgregarReactivoExamen @ex2, @R1, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-09 evaluacion B lo rechaza', N'50033', @e);
INSERT #r SELECT 'CA-09 contador sigue en 1', N'1', CAST(VecesUtilizado AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;
INSERT #r SELECT 'CA-09 no aparece en seleccion', N'0', CAST(COUNT(*) AS nvarchar(60)) FROM bdr.vw_ReactivosDisponibles WHERE ReactivoId = @R1;

/* RN-12: reactivo usado en evaluacion vigente es de solo lectura */
SET @e = N'OK';
BEGIN TRY
    UPDATE bdr.Reactivo SET DescripcionCifrada = 0xFFFF, DescripcionHmac = CONVERT(binary(32), HASHBYTES('SHA2_256', N'otro'))
    WHERE ReactivoId = @R1;
END TRY BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-12 reactivo usado: solo lectura', N'50035', @e);

/* CA-10: cancelar A libera R1 */
EXEC bdr.usp_CancelarExamen @ex1, @dis;
INSERT #r SELECT 'CA-10 R1 vuelve a seleccion', N'1', CAST(COUNT(*) AS nvarchar(60)) FROM bdr.vw_ReactivosDisponibles WHERE ReactivoId = @R1;
INSERT #r SELECT 'CA-10 contador regresa a 0', N'0', CAST(VecesUtilizado AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;

/* RN-10: una evaluacion cancelada no se reactiva */
SET @e = N'OK';
BEGIN TRY UPDATE bdr.Examen SET EstatusExamenId = 1 WHERE ExamenId = @ex1; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('RN-10 no reactivar cancelada', N'50036', @e);

/* R1 ahora puede usarse en B */
EXEC bdr.usp_AgregarReactivoExamen @ex2, @R1, @dis;
INSERT #r SELECT 'R1 usable en B tras cancelar A', N'1', CAST(VecesUtilizado AS nvarchar(60)) FROM bdr.Reactivo WHERE ReactivoId = @R1;

/* Parametro: cancelar examen Aplicado */
UPDATE bdr.Examen SET EstatusExamenId = 3 WHERE ExamenId = @ex2;
UPDATE bdr.Parametro SET Valor = N'0' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO';
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_CancelarExamen @ex2, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Param=0: no cancela Aplicado', N'50037', @e);
UPDATE bdr.Parametro SET Valor = N'1' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO';
SET @e = N'OK';
BEGIN TRY EXEC bdr.usp_CancelarExamen @ex2, @dis; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('Param=1: cancela Aplicado', N'OK', @e);
UPDATE bdr.Parametro SET Valor = N'0' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO';   -- valor por omision (CU-06)

/* RN-12: R3 Evaluado y no utilizado; el admin modifica contenido -> Registrado, ciclo 2 */
EXEC sp_set_session_context N'UsuarioId', @admin;
UPDATE bdr.Reactivo
SET DescripcionCifrada = 0xEEEE, DescripcionHmac = CONVERT(binary(32), HASHBYTES('SHA2_256', N'R3-nuevo'))
WHERE ReactivoId = @R3;
INSERT #r SELECT 'RN-12 R3 vuelve a Registrado, ciclo 2', N'1 / 2',
       CAST(EstatusReactivoId AS nvarchar(10)) + N' / ' + CAST(CicloActual AS nvarchar(10))
FROM bdr.Reactivo WHERE ReactivoId = @R3;

/* CA-14: la bitacora guarda el cambio de descripcion (cifrado) y el usuario */
INSERT #r SELECT 'CA-14 bitacora descripcion', N'0xA3A3 -> 0xEEEE (usuario admin)',
       ValorAnterior + N' -> ' + ValorNuevo + CASE WHEN UsuarioId = @admin THEN N' (usuario admin)' ELSE N' (otro usuario)' END
FROM bdr.Bitacora WHERE ReactivoId = @R3 AND Campo = N'DescripcionCifrada' AND Accion = 'UPDATE';

/* CA-15: la bitacora es inmutable */
SET @e = N'OK';
BEGIN TRY UPDATE bdr.Bitacora SET Campo = N'x'; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-15 UPDATE bitacora', N'50040', @e);
SET @e = N'OK';
BEGIN TRY DELETE bdr.Bitacora; END TRY
BEGIN CATCH SET @e = CAST(ERROR_NUMBER() AS nvarchar(60)); END CATCH;
INSERT #r VALUES ('CA-15 DELETE bitacora', N'50040', @e);

/* Resultado */
SELECT CASE WHEN Esperado = Obtenido THEN 'OK  ' ELSE 'FALLA' END AS Res, Caso, Esperado, Obtenido FROM #r;
SELECT SUM(CASE WHEN Esperado = Obtenido THEN 1 ELSE 0 END) AS Aprobadas,
       SUM(CASE WHEN Esperado <> Obtenido THEN 1 ELSE 0 END) AS Fallidas FROM #r;
GO
DROP TABLE #r;
GO
