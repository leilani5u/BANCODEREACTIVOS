/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 003 - Indices y datos iniciales de catalogos (v2.0)
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Indices ---------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Usuario_Rol' AND object_id = OBJECT_ID(N'dbo.Usuario'))
CREATE INDEX IX_Usuario_Rol ON dbo.Usuario (RolId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reactivo_Estatus' AND object_id = OBJECT_ID(N'dbo.Reactivo'))
CREATE INDEX IX_Reactivo_Estatus ON dbo.Reactivo (EstatusReactivoId) INCLUDE (AreaId, VecesUtilizado);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reactivo_Area' AND object_id = OBJECT_ID(N'dbo.Reactivo'))
CREATE INDEX IX_Reactivo_Area ON dbo.Reactivo (AreaId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Respuesta_Reactivo' AND object_id = OBJECT_ID(N'dbo.ReactivoRespuesta'))
CREATE INDEX IX_Respuesta_Reactivo ON dbo.ReactivoRespuesta (ReactivoId) INCLUDE (EsCorrecta);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Asignacion_Juez' AND object_id = OBJECT_ID(N'dbo.ReactivoAsignacion'))
CREATE INDEX IX_Asignacion_Juez ON dbo.ReactivoAsignacion (JuezUsuarioId, EstatusAsignacionId) INCLUDE (ReactivoId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Asignacion_Reactivo' AND object_id = OBJECT_ID(N'dbo.ReactivoAsignacion'))
CREATE INDEX IX_Asignacion_Reactivo ON dbo.ReactivoAsignacion (ReactivoId, Ciclo);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ExamenReactivo_Reactivo' AND object_id = OBJECT_ID(N'dbo.ExamenReactivo'))
CREATE INDEX IX_ExamenReactivo_Reactivo ON dbo.ExamenReactivo (ReactivoId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Examen_Estatus' AND object_id = OBJECT_ID(N'dbo.Examen'))
CREATE INDEX IX_Examen_Estatus ON dbo.Examen (EstatusExamenId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Reactivo' AND object_id = OBJECT_ID(N'dbo.Bitacora'))
CREATE INDEX IX_Bitacora_Reactivo ON dbo.Bitacora (ReactivoId, FechaHora);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Usuario' AND object_id = OBJECT_ID(N'dbo.Bitacora'))
CREATE INDEX IX_Bitacora_Usuario ON dbo.Bitacora (UsuarioId, FechaHora);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Entidad' AND object_id = OBJECT_ID(N'dbo.Bitacora'))
CREATE INDEX IX_Bitacora_Entidad ON dbo.Bitacora (Entidad, EntidadId);
GO

/* ---------- Datos iniciales ---------- */
IF NOT EXISTS (SELECT 1 FROM dbo.Rol)
INSERT dbo.Rol (Clave, Nombre, Descripcion) VALUES
 ('ADMIN',     N'Administrador',                      N'Administra usuarios, catalogos, reactivos y jueces; consulta evaluaciones y bitacora'),
 ('CAPT',      N'Capturista',                         N'Registra reactivos y sus respuestas'),
 ('JUEZ',      N'Juez evaluador',                     N'Evalua los reactivos que le son asignados'),
 ('DISEÑADOR', N'Diseñador de instrumentos de evaluacion', N'Crea evaluaciones y selecciona reactivos evaluados');

IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo)
INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES
 (1, 'REGISTRADO',    N'Registrado'),
 (2, 'EN_EVALUACION', N'En evaluacion'),
 (3, 'EVALUADO',      N'Evaluado'),
 (4, 'INACTIVO',      N'Inactivo');

IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusAsignacion)
INSERT dbo.CatEstatusAsignacion (EstatusAsignacionId, Clave, Nombre) VALUES
 (1, 'ASIGNADO',      N'Asignado'),
 (2, 'EN_EVALUACION', N'En evaluacion'),
 (3, 'EVALUADO',      N'Evaluado (concluido)'),
 (4, 'CANCELADO',     N'Cancelado');

IF NOT EXISTS (SELECT 1 FROM dbo.CatGradoDificultad)
INSERT dbo.CatGradoDificultad (GradoDificultadId, Valor, Nombre) VALUES
 (1, 1, N'Muy facil'), (2, 2, N'Facil'), (3, 3, N'Media'),
 (4, 4, N'Dificil'),   (5, 5, N'Muy dificil');

IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusExamen)
INSERT dbo.CatEstatusExamen (EstatusExamenId, Clave, Nombre) VALUES
 (1, 'BORRADOR',   N'Borrador'),
 (2, 'PROGRAMADO', N'Programado'),
 (3, 'APLICADO',   N'Aplicado'),
 (4, 'CANCELADO',  N'Cancelado');

IF NOT EXISTS (SELECT 1 FROM dbo.CatArea)
INSERT dbo.CatArea (Clave, Nombre) VALUES ('GEN', N'General');

/* ¿Se puede cancelar un examen APLICADO? CU-06 del EDT exige que la evaluacion no este
   aplicada: valor por omision 0 = no. Con 1 se permite. Lo lee usp_CancelarExamen. */
IF NOT EXISTS (SELECT 1 FROM dbo.Parametro WHERE Clave = 'EXAMEN_CANCELAR_APLICADO')
INSERT dbo.Parametro (Clave, Valor, Descripcion) VALUES
 ('EXAMEN_CANCELAR_APLICADO', N'0', N'1 = permite cancelar examenes en estatus Aplicado; 0 = no');
GO
