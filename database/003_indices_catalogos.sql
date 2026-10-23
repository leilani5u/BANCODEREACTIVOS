/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 003 - Indices y datos iniciales de catalogos (v2.0)
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Indices ---------- */
CREATE INDEX IX_Usuario_Rol ON bdr.Usuario (RolId);
CREATE INDEX IX_Reactivo_Estatus ON bdr.Reactivo (EstatusReactivoId) INCLUDE (AreaId, VecesUtilizado);
CREATE INDEX IX_Reactivo_Area ON bdr.Reactivo (AreaId);
CREATE INDEX IX_Respuesta_Reactivo ON bdr.ReactivoRespuesta (ReactivoId) INCLUDE (EsCorrecta);
CREATE INDEX IX_Asignacion_Juez ON bdr.ReactivoAsignacion (JuezUsuarioId, EstatusAsignacionId) INCLUDE (ReactivoId);
CREATE INDEX IX_Asignacion_Reactivo ON bdr.ReactivoAsignacion (ReactivoId, Ciclo);
CREATE INDEX IX_ExamenReactivo_Reactivo ON bdr.ExamenReactivo (ReactivoId);
CREATE INDEX IX_Examen_Estatus ON bdr.Examen (EstatusExamenId);
CREATE INDEX IX_Bitacora_Reactivo ON bdr.Bitacora (ReactivoId, FechaHora);
CREATE INDEX IX_Bitacora_Usuario ON bdr.Bitacora (UsuarioId, FechaHora);
CREATE INDEX IX_Bitacora_Entidad ON bdr.Bitacora (Entidad, EntidadId);
GO

/* ---------- Datos iniciales ---------- */
IF NOT EXISTS (SELECT 1 FROM bdr.Rol)
INSERT bdr.Rol (Clave, Nombre, Descripcion) VALUES
 ('ADMIN',     N'Administrador',                      N'Administra usuarios, catalogos, reactivos y jueces; consulta evaluaciones y bitacora'),
 ('CAPT',      N'Capturista',                         N'Registra reactivos y sus respuestas'),
 ('JUEZ',      N'Juez evaluador',                     N'Evalua los reactivos que le son asignados'),
 ('DISEÑADOR', N'Diseñador de instrumentos de evaluacion', N'Crea evaluaciones y selecciona reactivos evaluados');

IF NOT EXISTS (SELECT 1 FROM bdr.CatEstatusReactivo)
INSERT bdr.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES
 (1, 'REGISTRADO',    N'Registrado'),
 (2, 'EN_EVALUACION', N'En evaluacion'),
 (3, 'EVALUADO',      N'Evaluado'),
 (4, 'INACTIVO',      N'Inactivo');

IF NOT EXISTS (SELECT 1 FROM bdr.CatEstatusAsignacion)
INSERT bdr.CatEstatusAsignacion (EstatusAsignacionId, Clave, Nombre) VALUES
 (1, 'ASIGNADO',      N'Asignado'),
 (2, 'EN_EVALUACION', N'En evaluacion'),
 (3, 'EVALUADO',      N'Evaluado (concluido)'),
 (4, 'CANCELADO',     N'Cancelado');

IF NOT EXISTS (SELECT 1 FROM bdr.CatGradoDificultad)
INSERT bdr.CatGradoDificultad (GradoDificultadId, Valor, Nombre) VALUES
 (1, 1, N'Muy facil'), (2, 2, N'Facil'), (3, 3, N'Media'),
 (4, 4, N'Dificil'),   (5, 5, N'Muy dificil');

IF NOT EXISTS (SELECT 1 FROM bdr.CatEstatusExamen)
INSERT bdr.CatEstatusExamen (EstatusExamenId, Clave, Nombre) VALUES
 (1, 'BORRADOR',   N'Borrador'),
 (2, 'PROGRAMADO', N'Programado'),
 (3, 'APLICADO',   N'Aplicado'),
 (4, 'CANCELADO',  N'Cancelado');

IF NOT EXISTS (SELECT 1 FROM bdr.CatArea)
INSERT bdr.CatArea (Clave, Nombre) VALUES ('GEN', N'General');

/* ¿Se puede cancelar un examen APLICADO? CU-06 del EDT exige que la evaluacion no este
   aplicada: valor por omision 0 = no. Con 1 se permite. Lo lee usp_CancelarExamen. */
IF NOT EXISTS (SELECT 1 FROM bdr.Parametro WHERE Clave = 'EXAMEN_CANCELAR_APLICADO')
INSERT bdr.Parametro (Clave, Valor, Descripcion) VALUES
 ('EXAMEN_CANCELAR_APLICADO', N'0', N'1 = permite cancelar examenes en estatus Aplicado; 0 = no');
GO
