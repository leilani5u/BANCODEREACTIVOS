/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 023 - Carta de confidencialidad (v2.5)
   Origen   : reunion del 03/12/2026, 00:01:42.
              "Que una vez que ingresen por primera vez a la aplicacion
               les aparezca la carta de confidencialidad y que la puedan
               aceptar" -> "Si". Sustituye la carta en papel que hoy se
               firma al llegar a la mesa.
   Contenido:
     1) dbo.CartaConfidencialidad : versiones del texto. Solo una vigente.
        Publicar una version nueva obliga a todos a aceptarla otra vez.
     2) dbo.CartaAceptacion       : quien acepto que version, cuando y
        desde que direccion. Solo insercion (no se edita ni se borra):
        es la constancia que sustituye la firma.
     3) Texto inicial (version 1). ES UN BORRADOR: el area usuaria y
        juridico deben validarlo. Para cambiarlo, inserte una version
        nueva y marque la anterior como no vigente (ver al final).
   A quien aplica: a todos los roles menos ADMIN (lo decide la API).
   Idempotente.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID(N'dbo.CartaConfidencialidad', N'U') IS NULL
CREATE TABLE dbo.CartaConfidencialidad (
    CartaId          int IDENTITY(1,1) NOT NULL,
    Version          smallint       NOT NULL,
    Titulo           nvarchar(150)  NOT NULL,
    Texto            nvarchar(max)  NOT NULL,
    Vigente          bit            NOT NULL CONSTRAINT DF_Carta_Vigente DEFAULT (0),
    FechaPublicacion datetime2(0)   NOT NULL CONSTRAINT DF_Carta_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_CartaConfidencialidad PRIMARY KEY (CartaId),
    CONSTRAINT UQ_CartaConfidencialidad_Version UNIQUE (Version)
);
GO
/* Una sola version vigente a la vez. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Carta_Vigente' AND object_id = OBJECT_ID(N'dbo.CartaConfidencialidad'))
    CREATE UNIQUE INDEX UX_Carta_Vigente ON dbo.CartaConfidencialidad (Vigente) WHERE Vigente = 1;
GO

IF OBJECT_ID(N'dbo.CartaAceptacion', N'U') IS NULL
CREATE TABLE dbo.CartaAceptacion (
    UsuarioId       int           NOT NULL,
    CartaId         int           NOT NULL,
    FechaAceptacion datetime2(0)  NOT NULL CONSTRAINT DF_CartaAcept_Fecha DEFAULT (SYSDATETIME()),
    DireccionIp     nvarchar(45)  NULL,
    CONSTRAINT PK_CartaAceptacion PRIMARY KEY (UsuarioId, CartaId),
    CONSTRAINT FK_CartaAcept_Usuario FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_CartaAcept_Carta   FOREIGN KEY (CartaId)   REFERENCES dbo.CartaConfidencialidad (CartaId)
);
GO

/* La aceptacion es constancia: no se modifica ni se borra. */
CREATE OR ALTER TRIGGER dbo.trg_CartaAceptacion_SoloInsercion
ON dbo.CartaAceptacion
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 51023, N'La aceptacion de la carta de confidencialidad no se puede modificar ni borrar.', 1;
END;
GO

/* Texto inicial. BORRADOR para validar con el area usuaria y juridico. */
IF NOT EXISTS (SELECT 1 FROM dbo.CartaConfidencialidad)
INSERT dbo.CartaConfidencialidad (Version, Titulo, Texto, Vigente) VALUES
(1, N'Carta de confidencialidad',
N'Al usar el Banco de Reactivos de la Secretaría de Educación de Guanajuato me comprometo a:

1. Guardar estricta confidencialidad sobre los reactivos, sus respuestas, argumentaciones, imágenes, dictámenes, evaluaciones y cuadernillos a los que tenga acceso, antes, durante y después de mi participación.

2. No copiar, fotografiar, grabar, imprimir, transcribir, compartir ni divulgar por ningún medio, total o parcialmente, el contenido del sistema, salvo cuando mi función lo requiera y con autorización expresa del área responsable.

3. Usar mi cuenta solo de forma personal, sin prestarla ni compartir mi contraseña, y cerrar la sesión al terminar.

4. Elaborar reactivos originales, de mi autoría, y reconocer que los derechos sobre el material elaborado en el marco de este proceso corresponden a la Secretaría de Educación de Guanajuato.

5. Avisar de inmediato al área responsable si identifico cualquier uso indebido o la posible divulgación de información del banco.

Entiendo que el sistema registra mis accesos y acciones, y que el incumplimiento de estos compromisos puede dar lugar a las responsabilidades administrativas, civiles o penales que correspondan conforme a la normatividad aplicable.',
 1);
GO

PRINT '--- Carta vigente ---';
SELECT CartaId, Version, Titulo, FechaPublicacion FROM dbo.CartaConfidencialidad WHERE Vigente = 1;
GO

/* Para publicar una version nueva (todos la aceptan de nuevo al entrar):
   BEGIN TRAN;
     UPDATE dbo.CartaConfidencialidad SET Vigente = 0 WHERE Vigente = 1;
     INSERT dbo.CartaConfidencialidad (Version, Titulo, Texto, Vigente) VALUES (2, N'...', N'...', 1);
   COMMIT;
*/
