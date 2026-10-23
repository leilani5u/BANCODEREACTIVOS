/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 012 - Indices de consulta de la bitacora (v2.0)
   Soporta la consulta por rango de fechas y por accion (RF-22), con el
   orden FechaHora descendente de la pantalla. Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Fecha' AND object_id = OBJECT_ID(N'bdr.Bitacora'))
    CREATE INDEX IX_Bitacora_Fecha ON bdr.Bitacora (FechaHora);

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Accion' AND object_id = OBJECT_ID(N'bdr.Bitacora'))
    CREATE INDEX IX_Bitacora_Accion ON bdr.Bitacora (Accion, FechaHora);
GO
