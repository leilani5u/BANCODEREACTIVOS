/* =====================================================================
   SBR - Datos iniciales en ReactivosRIMA (ejecutar DESPUES de rima_crear_objetos.sql)
   1) Registra la llave de cifrado activa (solo su alias; el material no se guarda aqui).
   2) Crea el usuario administrador inicial con contrasena TEMPORAL: la API obliga a
      cambiarla en el primer inicio de sesion. Cambie nombre y correo antes de ejecutar.
   Idempotente: si ya existe una llave activa o algun usuario, no inserta.
   ===================================================================== */
USE ReactivosRIMA;
GO
SET QUOTED_IDENTIFIER ON;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.CatLlaveCifrado WHERE Activa = 1)
    INSERT dbo.CatLlaveCifrado (Alias) VALUES (N'desarrollo');   -- = Cifrado:Local:Aliases; en produccion, el alias en Key Vault
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Usuario)
    INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash, DebeCambiarPassword)
    SELECT RolId, N'admin', N'Administrador', N'SBR', N'admin@CAMBIAR.gob.mx',
           N'AQAAAAIAAYagAAAAEIw8z1piIS06B+VOHziAzX2tNjrsBjGdYuSOCJKefxzbZm32bWF+187C/KPUSesrZQ==', 1
    FROM dbo.Rol WHERE Clave = N'ADMIN';
GO
