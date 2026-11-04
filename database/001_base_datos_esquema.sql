/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 001 - Base de datos y esquema
   Motor    : Microsoft SQL Server 2019 o superior
   Esquema  : dbo
   Version  : 2.0 (cifrado de aplicacion, rol DISEÑADOR, una imagen por
              reactivo y por respuesta)
   Nota     : Idempotente.
   ===================================================================== */
IF DB_ID(N'BancoReactivos') IS NULL
    CREATE DATABASE BancoReactivos COLLATE Latin1_General_100_CI_AI;
GO
USE BancoReactivos;
GO
IF SCHEMA_ID(N'dbo') IS NULL
    EXEC (N'CREATE SCHEMA dbo AUTHORIZATION dbo;');
GO
