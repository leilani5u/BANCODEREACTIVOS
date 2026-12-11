/* =====================================================================
   SBR - Perfiles iniciales en ReactivosRIMA (ejecutar DESPUES de rima_datos_iniciales.sql)
   Crea capturista, juez y diseñador con contrasena TEMPORAL (la API obliga a cambiarla
   en el primer ingreso). Cambie nombre y correo antes de ejecutar. Idempotente.
   Para crear usuarios reales use mejor la pantalla Administracion > Usuarios (admin).
   ===================================================================== */
USE ReactivosRIMA;
GO
SET QUOTED_IDENTIFIER ON;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE NombreUsuario = N'capturista')
    INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash, DebeCambiarPassword)
    SELECT RolId, N'capturista', N'Capturista', N'SBR', N'capturista@CAMBIAR.gob.mx',
           N'AQAAAAIAAYagAAAAEC+e2OkaHtg0cZEoyyql3CCE6YKgUjtiDACivT2G9hV8z90C7HCbaN9xKVBkkRbyKw==', 1
    FROM dbo.Rol WHERE Clave = N'CAPT';
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE NombreUsuario = N'juez')
    INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash, DebeCambiarPassword)
    SELECT RolId, N'juez', N'Juez', N'SBR', N'juez@CAMBIAR.gob.mx',
           N'AQAAAAIAAYagAAAAEPPP10/craRvZppakJB61HulUbONMJQCUT6xemg2DJX9vH9qCCr2Fg5jMEx4dGcdLA==', 1
    FROM dbo.Rol WHERE Clave = N'JUEZ';
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE NombreUsuario = N'diseñador')
    INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash, DebeCambiarPassword)
    SELECT RolId, N'diseñador', N'Diseñador', N'SBR', N'diseñador@CAMBIAR.gob.mx',
           N'AQAAAAIAAYagAAAAEEByG3OiZuew0ViZO99gVBKE/GCO6rm8ITDCnveBnX+2KuYfG1DoDxt/nqkp4cTIIA==', 1
    FROM dbo.Rol WHERE Clave = N'DISEÑADOR';
GO
