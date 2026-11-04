/* =====================================================================
   SBR - Creacion de objetos en ReactivosRIMA (esquema dbo)
   PARA EL DBA. Genera tablas, indices, funciones, triggers, vistas,
   procedimientos y catalogos. No crea la base de datos, no borra nada
   y no crea cuentas. Ejecutar UNA vez con un usuario db_owner.
   Despues, opcional: 014_cuenta_aplicacion.sql (rol sbr_aplicacion de
   privilegios minimos) y asociar a el la cuenta de la aplicacion.
   Es la concatenacion de 002,003,004,005,007,011,012,013,015,016.
   ===================================================================== */

/* ===== 002 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 002 - Tablas (v2.0)
   Nota     : Cada tabla se crea solo si no existe. Ejecutar en orden.
              La base de datos NUNCA recibe contenido en claro de
              descripciones, textos ni imagenes (RN-15).
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Seguridad: roles y usuarios ---------- */
IF OBJECT_ID(N'dbo.Rol', N'U') IS NULL
CREATE TABLE dbo.Rol (
    RolId         int IDENTITY(1,1) NOT NULL,
    Clave         varchar(20)   NOT NULL,       -- ADMIN, CAPT, JUEZ, DISEÑADOR
    Nombre        nvarchar(60)  NOT NULL,
    Descripcion   nvarchar(250) NULL,
    Activo        bit           NOT NULL CONSTRAINT DF_Rol_Activo DEFAULT (1),
    FechaCreacion datetime2(0)  NOT NULL CONSTRAINT DF_Rol_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Rol PRIMARY KEY (RolId),
    CONSTRAINT UQ_Rol_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'dbo.Usuario', N'U') IS NULL
CREATE TABLE dbo.Usuario (
    UsuarioId        int IDENTITY(1,1) NOT NULL,
    RolId            int           NOT NULL,
    NombreUsuario    nvarchar(50)  NOT NULL,
    Nombre           nvarchar(80)  NOT NULL,
    ApellidoPaterno  nvarchar(80)  NOT NULL,
    ApellidoMaterno  nvarchar(80)  NULL,
    Correo           nvarchar(150) NOT NULL,
    PasswordHash     nvarchar(255) NOT NULL,    -- hash con sal, nunca texto plano
    IntentosFallidos tinyint       NOT NULL CONSTRAINT DF_Usuario_Intentos DEFAULT (0),
    BloqueadoHasta   datetime2(0)  NULL,        -- bloqueo tras intentos fallidos
    DebeCambiarPassword bit        NOT NULL CONSTRAINT DF_Usuario_DebeCambiar DEFAULT (0),  -- clave temporal
    VersionSesion    int           NOT NULL CONSTRAINT DF_Usuario_VersionSesion DEFAULT (1),    -- invalida sesiones abiertas
    Activo           bit           NOT NULL CONSTRAINT DF_Usuario_Activo DEFAULT (1),
    UltimoAcceso     datetime2(0)  NULL,
    FechaCreacion    datetime2(0)  NOT NULL CONSTRAINT DF_Usuario_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Usuario PRIMARY KEY (UsuarioId),
    CONSTRAINT UQ_Usuario_NombreUsuario UNIQUE (NombreUsuario),
    CONSTRAINT UQ_Usuario_Correo UNIQUE (Correo),
    CONSTRAINT FK_Usuario_Rol FOREIGN KEY (RolId) REFERENCES dbo.Rol (RolId)
);
GO

/* ---------- Catalogos ---------- */
IF OBJECT_ID(N'dbo.CatArea', N'U') IS NULL
CREATE TABLE dbo.CatArea (
    AreaId int IDENTITY(1,1) NOT NULL,
    Clave  varchar(20)   NOT NULL,
    Nombre nvarchar(120) NOT NULL,
    Activo bit           NOT NULL CONSTRAINT DF_CatArea_Activo DEFAULT (1),
    CONSTRAINT PK_CatArea PRIMARY KEY (AreaId),
    CONSTRAINT UQ_CatArea_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'dbo.CatEstatusReactivo', N'U') IS NULL
CREATE TABLE dbo.CatEstatusReactivo (
    EstatusReactivoId tinyint      NOT NULL,
    Clave             varchar(20)  NOT NULL,
    Nombre            nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusReactivo PRIMARY KEY (EstatusReactivoId),
    CONSTRAINT UQ_CatEstatusReactivo_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'dbo.CatEstatusAsignacion', N'U') IS NULL
CREATE TABLE dbo.CatEstatusAsignacion (
    EstatusAsignacionId tinyint      NOT NULL,
    Clave               varchar(20)  NOT NULL,
    Nombre              nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusAsignacion PRIMARY KEY (EstatusAsignacionId),
    CONSTRAINT UQ_CatEstatusAsignacion_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'dbo.CatGradoDificultad', N'U') IS NULL
CREATE TABLE dbo.CatGradoDificultad (
    GradoDificultadId tinyint      NOT NULL,
    Valor             tinyint      NOT NULL,
    Nombre            nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatGradoDificultad PRIMARY KEY (GradoDificultadId),
    CONSTRAINT UQ_CatGradoDificultad_Valor UNIQUE (Valor)
);
GO

IF OBJECT_ID(N'dbo.CatEstatusExamen', N'U') IS NULL
CREATE TABLE dbo.CatEstatusExamen (
    EstatusExamenId tinyint      NOT NULL,
    Clave           varchar(20)  NOT NULL,
    Nombre          nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusExamen PRIMARY KEY (EstatusExamenId),
    CONSTRAINT UQ_CatEstatusExamen_Clave UNIQUE (Clave)
);
GO

/* Metadatos de las llaves (KEK). El material de la llave NUNCA se guarda aqui:
   vive en Azure Key Vault. Alias = identificador/version de la llave en el vault. */
IF OBJECT_ID(N'dbo.CatLlaveCifrado', N'U') IS NULL
CREATE TABLE dbo.CatLlaveCifrado (
    LlaveCifradoId smallint IDENTITY(1,1) NOT NULL,
    Alias          nvarchar(150) NOT NULL,
    Algoritmo      varchar(30)   NOT NULL CONSTRAINT DF_Llave_Algoritmo DEFAULT ('AES-256-GCM'),
    Activa         bit           NOT NULL CONSTRAINT DF_Llave_Activa DEFAULT (1),  -- la usada para cifrar nuevo contenido
    FechaCreacion  datetime2(0)  NOT NULL CONSTRAINT DF_Llave_Fecha DEFAULT (SYSDATETIME()),
    FechaRetiro    datetime2(0)  NULL,                                              -- rotacion (RF-26)
    CONSTRAINT PK_CatLlaveCifrado PRIMARY KEY (LlaveCifradoId),
    CONSTRAINT UQ_CatLlaveCifrado_Alias UNIQUE (Alias)
);
GO

/* Solo una llave activa a la vez */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_CatLlaveCifrado_Activa')
CREATE UNIQUE INDEX UX_CatLlaveCifrado_Activa ON dbo.CatLlaveCifrado (Activa) WHERE Activa = 1;
GO

/* Parametros del sistema (valores que la organizacion puede cambiar sin tocar codigo) */
IF OBJECT_ID(N'dbo.Parametro', N'U') IS NULL
CREATE TABLE dbo.Parametro (
    Clave       varchar(60)   NOT NULL,
    Valor       nvarchar(200) NOT NULL,
    Descripcion nvarchar(250) NULL,
    CONSTRAINT PK_Parametro PRIMARY KEY (Clave)
);
GO

/* ---------- Reactivos y respuestas (contenido cifrado) ---------- */
IF OBJECT_ID(N'dbo.Reactivo', N'U') IS NULL
CREATE TABLE dbo.Reactivo (
    ReactivoId         int IDENTITY(1,1) NOT NULL,
    Clave              nvarchar(30)   NOT NULL,   -- en claro: metadato
    AreaId             int            NOT NULL,   -- en claro: metadato
    -- Contenido cifrado (AES-256-GCM: nonce + texto cifrado + etiqueta)
    DescripcionCifrada varbinary(max) NOT NULL,
    DescripcionHmac    binary(32)     NOT NULL,   -- HMAC-SHA256 del texto en claro
    ImagenCifrada      varbinary(max) NULL,       -- una imagen por reactivo
    ImagenTipoMime     varchar(100)   NULL,       -- no se guarda el nombre del archivo
    ImagenHmac         binary(32)     NULL,
    DekCifrada         varbinary(512) NOT NULL,   -- DEK envuelta con la KEK
    LlaveCifradoId     smallint       NOT NULL,   -- KEK usada para envolver la DEK
    -- Ciclo de vida
    EstatusReactivoId  tinyint        NOT NULL CONSTRAINT DF_Reactivo_Estatus DEFAULT (1),
    CicloActual        smallint       NOT NULL CONSTRAINT DF_Reactivo_Ciclo DEFAULT (1),
    VecesUtilizado     int            NOT NULL CONSTRAINT DF_Reactivo_Veces DEFAULT (0),
    CreadoPorUsuarioId int            NOT NULL,
    FechaCreacion      datetime2(0)   NOT NULL CONSTRAINT DF_Reactivo_Fecha DEFAULT (SYSDATETIME()),
    RowVer             rowversion     NOT NULL,
    CONSTRAINT PK_Reactivo PRIMARY KEY (ReactivoId),
    CONSTRAINT UQ_Reactivo_Clave UNIQUE (Clave),                                   -- RN-01
    CONSTRAINT CK_Reactivo_Veces CHECK (VecesUtilizado >= 0),
    CONSTRAINT CK_Reactivo_Imagen CHECK (                                          -- RN-16
        (ImagenCifrada IS NULL     AND ImagenTipoMime IS NULL     AND ImagenHmac IS NULL)
     OR (ImagenCifrada IS NOT NULL AND ImagenTipoMime IS NOT NULL AND ImagenHmac IS NOT NULL)),
    CONSTRAINT FK_Reactivo_Area      FOREIGN KEY (AreaId)             REFERENCES dbo.CatArea (AreaId),
    CONSTRAINT FK_Reactivo_Estatus   FOREIGN KEY (EstatusReactivoId)  REFERENCES dbo.CatEstatusReactivo (EstatusReactivoId),
    CONSTRAINT FK_Reactivo_Llave     FOREIGN KEY (LlaveCifradoId)     REFERENCES dbo.CatLlaveCifrado (LlaveCifradoId),
    CONSTRAINT FK_Reactivo_CreadoPor FOREIGN KEY (CreadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
);
GO

IF OBJECT_ID(N'dbo.ReactivoRespuesta', N'U') IS NULL
CREATE TABLE dbo.ReactivoRespuesta (
    RespuestaId    int IDENTITY(1,1) NOT NULL,
    ReactivoId     int            NOT NULL,
    Orden          tinyint        NOT NULL,           -- inciso (1, 2, 3...)
    TextoCifrado   varbinary(max) NULL,               -- texto y/o imagen (RN-16)
    TextoHmac      binary(32)     NULL,
    ImagenCifrada  varbinary(max) NULL,               -- una imagen por respuesta
    ImagenTipoMime varchar(100)   NULL,
    ImagenHmac     binary(32)     NULL,
    DekCifrada     varbinary(512) NOT NULL,
    LlaveCifradoId smallint       NOT NULL,
    EsCorrecta     bit            NOT NULL CONSTRAINT DF_Respuesta_EsCorrecta DEFAULT (0),
    FechaCreacion  datetime2(0)   NOT NULL CONSTRAINT DF_Respuesta_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ReactivoRespuesta PRIMARY KEY (RespuestaId),
    CONSTRAINT UQ_Respuesta_Orden UNIQUE (ReactivoId, Orden),
    CONSTRAINT CK_Respuesta_Texto CHECK (
        (TextoCifrado IS NULL AND TextoHmac IS NULL)
     OR (TextoCifrado IS NOT NULL AND TextoHmac IS NOT NULL)),
    CONSTRAINT CK_Respuesta_Imagen CHECK (
        (ImagenCifrada IS NULL     AND ImagenTipoMime IS NULL     AND ImagenHmac IS NULL)
     OR (ImagenCifrada IS NOT NULL AND ImagenTipoMime IS NOT NULL AND ImagenHmac IS NOT NULL)),
    CONSTRAINT CK_Respuesta_TextoOImagen CHECK                                      -- RN-16 / CA-13
        (TextoCifrado IS NOT NULL OR ImagenCifrada IS NOT NULL),
    CONSTRAINT FK_Respuesta_Reactivo FOREIGN KEY (ReactivoId)     REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_Respuesta_Llave    FOREIGN KEY (LlaveCifradoId) REFERENCES dbo.CatLlaveCifrado (LlaveCifradoId)
);
GO

/* ---------- Asignacion a jueces y evaluacion del juez ---------- */
IF OBJECT_ID(N'dbo.ReactivoAsignacion', N'U') IS NULL
CREATE TABLE dbo.ReactivoAsignacion (
    AsignacionId         int IDENTITY(1,1) NOT NULL,
    ReactivoId           int          NOT NULL,
    JuezUsuarioId        int          NOT NULL,
    AsignadoPorUsuarioId int          NOT NULL,
    Ciclo                smallint     NOT NULL CONSTRAINT DF_Asignacion_Ciclo DEFAULT (1),
    FechaAsignacion      datetime2(0) NOT NULL CONSTRAINT DF_Asignacion_Fecha DEFAULT (SYSDATETIME()),
    FechaLimite          date         NULL,
    EstatusAsignacionId  tinyint      NOT NULL CONSTRAINT DF_Asignacion_Estatus DEFAULT (1),
    FechaConclusion      datetime2(0) NULL,
    Indicaciones         nvarchar(500) NULL,       -- para el juez, en claro (ver 015)
    CONSTRAINT PK_ReactivoAsignacion PRIMARY KEY (AsignacionId),
    CONSTRAINT UQ_Asignacion_Juez UNIQUE (ReactivoId, JuezUsuarioId, Ciclo),        -- RN-04
    CONSTRAINT CK_Asignacion_Conclusion CHECK (EstatusAsignacionId <> 3 OR FechaConclusion IS NOT NULL),
    CONSTRAINT FK_Asignacion_Reactivo   FOREIGN KEY (ReactivoId)           REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_Asignacion_Juez       FOREIGN KEY (JuezUsuarioId)        REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_Asignacion_AsignadoPor FOREIGN KEY (AsignadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_Asignacion_Estatus    FOREIGN KEY (EstatusAsignacionId)  REFERENCES dbo.CatEstatusAsignacion (EstatusAsignacionId)
);
GO

IF OBJECT_ID(N'dbo.ReactivoEvaluacion', N'U') IS NULL
CREATE TABLE dbo.ReactivoEvaluacion (
    EvaluacionId       int IDENTITY(1,1) NOT NULL,
    AsignacionId       int           NOT NULL,
    GradoDificultadId  tinyint       NULL,        -- obligatorio para concluir (RN-06)
    Puntuacion         decimal(4,2)  NULL,        -- 0 a 10, obligatoria para concluir
    Observacion        nvarchar(2000) NULL,       -- en claro por decision del proyecto
    FechaCreacion      datetime2(0)  NOT NULL CONSTRAINT DF_Evaluacion_Fecha DEFAULT (SYSDATETIME()),
    FechaActualizacion datetime2(0)  NULL,
    CONSTRAINT PK_ReactivoEvaluacion PRIMARY KEY (EvaluacionId),
    CONSTRAINT UQ_Evaluacion_Asignacion UNIQUE (AsignacionId),
    CONSTRAINT CK_Evaluacion_Puntuacion CHECK (Puntuacion BETWEEN 0 AND 10),
    CONSTRAINT FK_Evaluacion_Asignacion FOREIGN KEY (AsignacionId)      REFERENCES dbo.ReactivoAsignacion (AsignacionId),
    CONSTRAINT FK_Evaluacion_Grado      FOREIGN KEY (GradoDificultadId) REFERENCES dbo.CatGradoDificultad (GradoDificultadId)
);
GO

/* ---------- Examenes (los crea el DISEÑADOR) ---------- */
IF OBJECT_ID(N'dbo.Examen', N'U') IS NULL
CREATE TABLE dbo.Examen (
    ExamenId           int IDENTITY(1,1) NOT NULL,
    Clave              nvarchar(30)  NOT NULL,
    Nombre             nvarchar(150) NOT NULL,
    Descripcion        nvarchar(500) NULL,
    FechaAplicacion    date          NULL,
    EstatusExamenId    tinyint       NOT NULL CONSTRAINT DF_Examen_Estatus DEFAULT (1),
    CreadoPorUsuarioId int           NOT NULL,    -- debe ser rol DISEÑADOR (lo valida el procedimiento)
    FechaCreacion      datetime2(0)  NOT NULL CONSTRAINT DF_Examen_Fecha DEFAULT (SYSDATETIME()),
    FechaCancelacion   datetime2(0)  NULL,
    CONSTRAINT PK_Examen PRIMARY KEY (ExamenId),
    CONSTRAINT UQ_Examen_Clave UNIQUE (Clave),
    CONSTRAINT FK_Examen_Estatus   FOREIGN KEY (EstatusExamenId)    REFERENCES dbo.CatEstatusExamen (EstatusExamenId),
    CONSTRAINT FK_Examen_CreadoPor FOREIGN KEY (CreadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
);
GO

IF OBJECT_ID(N'dbo.ExamenReactivo', N'U') IS NULL
CREATE TABLE dbo.ExamenReactivo (
    ExamenReactivoId         int IDENTITY(1,1) NOT NULL,
    ExamenId                 int          NOT NULL,
    ReactivoId               int          NOT NULL,
    Orden                    smallint     NULL,
    SeleccionadoPorUsuarioId int          NOT NULL,
    FechaSeleccion           datetime2(0) NOT NULL CONSTRAINT DF_ExamenReactivo_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ExamenReactivo PRIMARY KEY (ExamenReactivoId),
    CONSTRAINT UQ_ExamenReactivo UNIQUE (ExamenId, ReactivoId),
    CONSTRAINT FK_ExamenReactivo_Examen  FOREIGN KEY (ExamenId)                 REFERENCES dbo.Examen (ExamenId),
    CONSTRAINT FK_ExamenReactivo_Reactivo FOREIGN KEY (ReactivoId)              REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_ExamenReactivo_Usuario FOREIGN KEY (SeleccionadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
);
GO

/* ---------- Bitacora (solo insercion; la alimentan triggers) ---------- */
IF OBJECT_ID(N'dbo.Bitacora', N'U') IS NULL
CREATE TABLE dbo.Bitacora (
    BitacoraId    bigint IDENTITY(1,1) NOT NULL,
    FechaHora     datetime2(3)  NOT NULL CONSTRAINT DF_Bitacora_Fecha DEFAULT (SYSDATETIME()),
    UsuarioId     int           NULL,
    Entidad       varchar(40)   NOT NULL,
    EntidadId     int           NOT NULL,
    ReactivoId    int           NULL,                 -- sin FK: conserva historia
    Accion        varchar(25)   NOT NULL,
    Campo         nvarchar(100) NULL,
    ValorAnterior nvarchar(max) NULL,                 -- texto cifrado en hex / HMAC de imagenes
    ValorNuevo    nvarchar(max) NULL,
    Equipo        nvarchar(128) NULL CONSTRAINT DF_Bitacora_Equipo DEFAULT (HOST_NAME()),
    CONSTRAINT PK_Bitacora PRIMARY KEY (BitacoraId),
    CONSTRAINT FK_Bitacora_Usuario FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuario (UsuarioId)
);
GO

GO

/* ===== 003 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 003 - Indices y datos iniciales de catalogos (v2.0)
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Indices ---------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Usuario_Rol' AND object_id = OBJECT_ID(N'dbo.Usuario'))
CREATE INDEX IX_Usuario_Rol ON dbo.Usuario (RolId);
CREATE INDEX IX_Reactivo_Estatus ON dbo.Reactivo (EstatusReactivoId) INCLUDE (AreaId, VecesUtilizado);
CREATE INDEX IX_Reactivo_Area ON dbo.Reactivo (AreaId);
CREATE INDEX IX_Respuesta_Reactivo ON dbo.ReactivoRespuesta (ReactivoId) INCLUDE (EsCorrecta);
CREATE INDEX IX_Asignacion_Juez ON dbo.ReactivoAsignacion (JuezUsuarioId, EstatusAsignacionId) INCLUDE (ReactivoId);
CREATE INDEX IX_Asignacion_Reactivo ON dbo.ReactivoAsignacion (ReactivoId, Ciclo);
CREATE INDEX IX_ExamenReactivo_Reactivo ON dbo.ExamenReactivo (ReactivoId);
CREATE INDEX IX_Examen_Estatus ON dbo.Examen (EstatusExamenId);
CREATE INDEX IX_Bitacora_Reactivo ON dbo.Bitacora (ReactivoId, FechaHora);
CREATE INDEX IX_Bitacora_Usuario ON dbo.Bitacora (UsuarioId, FechaHora);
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

GO

/* ===== 004 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 004 - Funcion de rol y triggers (v2.0)
   Idempotente (CREATE OR ALTER).

   CATALOGO DE ERRORES (THROW)
     50001  El usuario no tiene el rol requerido (RN-09, CA-07)
     50002  La asignacion no pertenece al juez (CA-03)
     50010  Estatus del reactivo no permite asignarlo (RN-03)
     50011  Reactivo sin 2 respuestas o sin respuesta correcta (RN-02, CA-02)
     50012  El usuario a asignar no es un juez activo (RN-04)
     50013  El juez ya tiene asignacion vigente de ese reactivo (RN-04)
     50020  Falta dificultad o puntuacion para concluir (RN-06, CA-04)
     50021  La asignacion ya no es editable (RN-05, RN-07)
     50031  Solo pueden seleccionarse reactivos Evaluados (RN-09, CA-08)
     50033  El reactivo ya forma parte de otra evaluacion vigente (RN-10, CA-09)
     50034  La evaluacion no admite cambios en su estatus actual
     50035  El reactivo esta en una evaluacion vigente: solo lectura (RN-12)
     50036  Una evaluacion cancelada no puede reactivarse (RN-10)
     50037  No se permite cancelar evaluaciones aplicadas (parametro)
     50038  Registro no encontrado
     50040  La bitacora es de solo insercion (RN-14, CA-15)
     50041  No se eliminan reactivos: se aplica baja logica (RN-13)
     50042  Transicion de estatus de la evaluacion no permitida (script 011)
     50043  La evaluacion necesita al menos un reactivo para programarse (script 011)

   Nota: los triggers que rechazan una operacion hacen ROLLBACK y THROW,
   asi la transaccion completa se revierte (el contador no cambia, CA-08).
   El usuario de sesion para la bitacora se toma de
   SESSION_CONTEXT(N'UsuarioId'); la aplicacion debe establecerlo con
   sp_set_session_context en cada conexion/transaccion.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Funcion: el usuario esta activo y tiene el rol ---------- */
CREATE OR ALTER FUNCTION dbo.fn_UsuarioTieneRol (@UsuarioId int, @RolClave varchar(20))
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN EXISTS (
        SELECT 1
        FROM dbo.Usuario u
        JOIN dbo.Rol r ON r.RolId = u.RolId
        WHERE u.UsuarioId = @UsuarioId AND u.Activo = 1
          AND r.Activo = 1 AND r.Clave = @RolClave)
    THEN 1 ELSE 0 END;
END;
GO

/* =====================================================================
   BITACORA (RF-21). Una fila por campo modificado. Triggers set-based.
   - Texto cifrado: se guarda en hexadecimal tal cual esta en la columna
     y solo cuando cambia su HMAC (evita convertir blobs grandes).
   - Imagenes: solo se registra el HMAC.
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_Reactivo_Bitacora
ON dbo.Reactivo AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.ReactivoId, d.ReactivoId),
               Accion = CASE WHEN d.ReactivoId IS NULL THEN 'INSERT'
                             WHEN i.ReactivoId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
               iClave = i.Clave,                dClave = d.Clave,
               iArea  = i.AreaId,               dArea  = d.AreaId,
               iEst   = i.EstatusReactivoId,    dEst   = d.EstatusReactivoId,
               iVeces = i.VecesUtilizado,       dVeces = d.VecesUtilizado,
               iCiclo = i.CicloActual,          dCiclo = d.CicloActual,
               iDesc  = i.DescripcionCifrada,   dDesc  = d.DescripcionCifrada,
               iDescH = i.DescripcionHmac,      dDescH = d.DescripcionHmac,
               iImgH  = i.ImagenHmac,           dImgH  = d.ImagenHmac
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.ReactivoId = i.ReactivoId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Reactivo', Id, Id, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, Accion, N'Clave' AS Campo, CONVERT(nvarchar(max), dClave) AS Ant, CONVERT(nvarchar(max), iClave) AS Nuevo
        FROM x WHERE ISNULL(iClave, N'') <> ISNULL(dClave, N'')
        UNION ALL
        SELECT Id, Accion, N'AreaId', CONVERT(nvarchar(max), dArea), CONVERT(nvarchar(max), iArea)
        FROM x WHERE ISNULL(iArea, -1) <> ISNULL(dArea, -1)
        UNION ALL
        SELECT Id, Accion, N'EstatusReactivoId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, Accion, N'VecesUtilizado', CONVERT(nvarchar(max), dVeces), CONVERT(nvarchar(max), iVeces)
        FROM x WHERE ISNULL(iVeces, -1) <> ISNULL(dVeces, -1)
        UNION ALL
        SELECT Id, Accion, N'CicloActual', CONVERT(nvarchar(max), dCiclo), CONVERT(nvarchar(max), iCiclo)
        FROM x WHERE ISNULL(iCiclo, -1) <> ISNULL(dCiclo, -1)
        UNION ALL
        SELECT Id, Accion, N'DescripcionCifrada', CONVERT(nvarchar(max), dDesc, 1), CONVERT(nvarchar(max), iDesc, 1)
        FROM x WHERE ISNULL(iDescH, 0x) <> ISNULL(dDescH, 0x)
        UNION ALL
        SELECT Id, Accion, N'ImagenHmac', CONVERT(nvarchar(max), dImgH, 1), CONVERT(nvarchar(max), iImgH, 1)
        FROM x WHERE ISNULL(iImgH, 0x) <> ISNULL(dImgH, 0x)
    ) q;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Respuesta_Bitacora
ON dbo.ReactivoRespuesta AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.RespuestaId, d.RespuestaId),
               ReactivoId = COALESCE(i.ReactivoId, d.ReactivoId),
               Accion = CASE WHEN d.RespuestaId IS NULL THEN 'INSERT'
                             WHEN i.RespuestaId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
               iTxt  = i.TextoCifrado, dTxt  = d.TextoCifrado,
               iTxtH = i.TextoHmac,    dTxtH = d.TextoHmac,
               iImgH = i.ImagenHmac,   dImgH = d.ImagenHmac,
               iOk   = i.EsCorrecta,   dOk   = d.EsCorrecta,
               iOrd  = i.Orden,        dOrd  = d.Orden
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.RespuestaId = i.RespuestaId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'ReactivoRespuesta', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'TextoCifrado' AS Campo, CONVERT(nvarchar(max), dTxt, 1) AS Ant, CONVERT(nvarchar(max), iTxt, 1) AS Nuevo
        FROM x WHERE ISNULL(iTxtH, 0x) <> ISNULL(dTxtH, 0x)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'ImagenHmac', CONVERT(nvarchar(max), dImgH, 1), CONVERT(nvarchar(max), iImgH, 1)
        FROM x WHERE ISNULL(iImgH, 0x) <> ISNULL(dImgH, 0x)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'EsCorrecta', CONVERT(nvarchar(max), dOk), CONVERT(nvarchar(max), iOk)
        FROM x WHERE ISNULL(iOk, 2) <> ISNULL(dOk, 2)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Orden', CONVERT(nvarchar(max), dOrd), CONVERT(nvarchar(max), iOrd)
        FROM x WHERE ISNULL(iOrd, 0) <> ISNULL(dOrd, 0)
    ) q;
END;
GO

/* 015 redefine este trigger para registrar tambien las Indicaciones: si ejecuta este script, ejecute 015 despues. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Bitacora
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.AsignacionId, d.AsignacionId),
               ReactivoId = COALESCE(i.ReactivoId, d.ReactivoId),
               Accion = CASE WHEN d.AsignacionId IS NULL THEN 'ASIGNACION'
                             WHEN i.AsignacionId IS NULL THEN 'DELETE' ELSE 'ESTATUS' END,
               iJuez = i.JuezUsuarioId, dJuez = d.JuezUsuarioId,
               iEst  = i.EstatusAsignacionId, dEst = d.EstatusAsignacionId
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.AsignacionId = i.AsignacionId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'ReactivoAsignacion', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'JuezUsuarioId' AS Campo, CONVERT(nvarchar(max), dJuez) AS Ant, CONVERT(nvarchar(max), iJuez) AS Nuevo
        FROM x WHERE ISNULL(iJuez, -1) <> ISNULL(dJuez, -1)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'EstatusAsignacionId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
    ) q;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Evaluacion_Bitacora
ON dbo.ReactivoEvaluacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.EvaluacionId, d.EvaluacionId),
               ReactivoId = (SELECT s.ReactivoId FROM dbo.ReactivoAsignacion s
                             WHERE s.AsignacionId = COALESCE(i.AsignacionId, d.AsignacionId)),
               Accion = CASE WHEN d.EvaluacionId IS NULL THEN 'INSERT'
                             WHEN i.EvaluacionId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
               iGrado = i.GradoDificultadId, dGrado = d.GradoDificultadId,
               iPunt  = i.Puntuacion,        dPunt  = d.Puntuacion,
               iObs   = i.Observacion,       dObs   = d.Observacion
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.EvaluacionId = i.EvaluacionId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'ReactivoEvaluacion', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'GradoDificultadId' AS Campo, CONVERT(nvarchar(max), dGrado) AS Ant, CONVERT(nvarchar(max), iGrado) AS Nuevo
        FROM x WHERE ISNULL(iGrado, 0) <> ISNULL(dGrado, 0)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Puntuacion', CONVERT(nvarchar(max), dPunt), CONVERT(nvarchar(max), iPunt)
        FROM x WHERE ISNULL(iPunt, -1) <> ISNULL(dPunt, -1)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Observacion', dObs, iObs
        FROM x WHERE ISNULL(iObs, N'') <> ISNULL(dObs, N'')
    ) q;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_ExamenReactivo_Bitacora
ON dbo.ExamenReactivo AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'ExamenReactivo',
           COALESCE(i.ExamenReactivoId, d.ExamenReactivoId),
           COALESCE(i.ReactivoId, d.ReactivoId),
           CASE WHEN d.ExamenReactivoId IS NULL THEN 'SELECCION_EXAMEN'
                WHEN i.ExamenReactivoId IS NULL THEN 'QUITAR_EXAMEN'
                ELSE 'ORDEN_EXAMEN' END,
           CASE WHEN d.ExamenReactivoId IS NULL OR i.ExamenReactivoId IS NULL THEN N'ExamenId' ELSE N'Orden' END,
           CASE WHEN d.ExamenReactivoId IS NULL THEN NULL
                WHEN i.ExamenReactivoId IS NULL THEN CONVERT(nvarchar(max), d.ExamenId)
                ELSE CONVERT(nvarchar(max), d.Orden) END,
           CASE WHEN i.ExamenReactivoId IS NULL THEN NULL
                WHEN d.ExamenReactivoId IS NULL THEN CONVERT(nvarchar(max), i.ExamenId)
                ELSE CONVERT(nvarchar(max), i.Orden) END
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.ExamenReactivoId = i.ExamenReactivoId
    WHERE d.ExamenReactivoId IS NULL OR i.ExamenReactivoId IS NULL
       OR ISNULL(i.Orden, -1) <> ISNULL(d.Orden, -1);
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Examen_Bitacora
ON dbo.Examen AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = i.ExamenId,
               Accion = CASE WHEN d.ExamenId IS NULL THEN 'INSERT' ELSE 'UPDATE' END,
               iClave = i.Clave,  dClave = d.Clave,
               iNom   = i.Nombre, dNom   = d.Nombre,
               iDesc  = i.Descripcion, dDesc = d.Descripcion,
               iFecha = i.FechaAplicacion, dFecha = d.FechaAplicacion,
               iEst   = i.EstatusExamenId, dEst = d.EstatusExamenId
        FROM inserted i
        LEFT JOIN deleted d ON d.ExamenId = i.ExamenId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Examen', Id, NULL, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, Accion, N'Clave' AS Campo, CONVERT(nvarchar(max), dClave) AS Ant, CONVERT(nvarchar(max), iClave) AS Nuevo
        FROM x WHERE ISNULL(iClave, N'') <> ISNULL(dClave, N'')
        UNION ALL
        SELECT Id, Accion, N'Nombre', CONVERT(nvarchar(max), dNom), CONVERT(nvarchar(max), iNom)
        FROM x WHERE ISNULL(iNom, N'') <> ISNULL(dNom, N'')
        UNION ALL
        SELECT Id, Accion, N'Descripcion', CONVERT(nvarchar(max), dDesc), CONVERT(nvarchar(max), iDesc)
        FROM x WHERE ISNULL(iDesc, N'') <> ISNULL(dDesc, N'')
        UNION ALL
        SELECT Id, Accion, N'FechaAplicacion', CONVERT(nvarchar(max), dFecha, 23), CONVERT(nvarchar(max), iFecha, 23)
        FROM x WHERE ISNULL(iFecha, '19000101') <> ISNULL(dFecha, '19000101')
        UNION ALL
        SELECT Id, Accion, N'EstatusExamenId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
    ) q;
END;
GO

/* ---------- Inmutabilidad de la bitacora (RN-14, CA-15) ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Bitacora_Inmutable
ON dbo.Bitacora INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50040, N'La bitacora es de solo insercion: no se permite UPDATE ni DELETE.', 1;
END;
GO

/* =====================================================================
   REGLAS DE REACTIVOS
   ===================================================================== */

/* RN-12: un reactivo en una evaluacion vigente es de solo lectura (contenido).
   Si el reactivo esta Evaluado, no utilizado, y cambia su contenido, regresa
   a Registrado y abre un nuevo ciclo. Cambiar solo estatus/contador no cuenta. */
CREATE OR ALTER TRIGGER dbo.trg_Reactivo_Reglas
ON dbo.Reactivo AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c TABLE (ReactivoId int PRIMARY KEY, EstAnt tinyint, EstNuevo tinyint);

    INSERT @c (ReactivoId, EstAnt, EstNuevo)
    SELECT i.ReactivoId, d.EstatusReactivoId, i.EstatusReactivoId
    FROM inserted i
    JOIN deleted d ON d.ReactivoId = i.ReactivoId
    WHERE i.Clave <> d.Clave
       OR i.AreaId <> d.AreaId
       OR i.DescripcionHmac <> d.DescripcionHmac
       OR ISNULL(i.ImagenHmac, 0x) <> ISNULL(d.ImagenHmac, 0x);

    IF EXISTS (
        SELECT 1 FROM @c c
        WHERE EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                      JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = c.ReactivoId AND e.EstatusExamenId <> 4))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @c c ON c.ReactivoId = r.ReactivoId
    WHERE c.EstAnt = 3 AND c.EstNuevo = 3;
END;
GO

/* Mismo criterio para las respuestas (RN-12). */
CREATE OR ALTER TRIGGER dbo.trg_Respuesta_Reglas
ON dbo.ReactivoRespuesta AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    -- Solo cuentan altas, bajas y cambios de contenido (texto, imagen, correcta, orden). Un cambio de la DEK
    -- envuelta o de la llave (rotacion, RF-26) no es un cambio de contenido.
    DECLARE @ids TABLE (ReactivoId int PRIMARY KEY);
    INSERT @ids (ReactivoId)
    SELECT i.ReactivoId FROM inserted i
    WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.RespuestaId = i.RespuestaId)
    UNION
    SELECT d.ReactivoId FROM deleted d
    WHERE NOT EXISTS (SELECT 1 FROM inserted i WHERE i.RespuestaId = d.RespuestaId)
    UNION
    SELECT i.ReactivoId FROM inserted i
    JOIN deleted d ON d.RespuestaId = i.RespuestaId
    WHERE ISNULL(i.TextoHmac, 0x) <> ISNULL(d.TextoHmac, 0x)
       OR ISNULL(i.ImagenHmac, 0x) <> ISNULL(d.ImagenHmac, 0x)
       OR i.EsCorrecta <> d.EsCorrecta
       OR i.Orden <> d.Orden;

    IF EXISTS (
        SELECT 1 FROM @ids t
        WHERE EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                      JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = t.ReactivoId AND e.EstatusExamenId <> 4))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @ids t ON t.ReactivoId = r.ReactivoId
    WHERE r.EstatusReactivoId = 3;
END;
GO

/* =====================================================================
   EVALUACIONES (EXAMENES)
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_Examen_Reglas
ON dbo.Examen AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- RN-09 / CA-07: solo un DISEÑADOR crea evaluaciones
    IF EXISTS (
        SELECT 1 FROM inserted i
        LEFT JOIN deleted d ON d.ExamenId = i.ExamenId
        WHERE d.ExamenId IS NULL
          AND dbo.fn_UsuarioTieneRol(i.CreadoPorUsuarioId, 'DISEÑADOR') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede crear evaluaciones.', 1;
    END;

    -- RN-10: una evaluacion cancelada no puede reactivarse
    IF EXISTS (
        SELECT 1 FROM inserted i
        JOIN deleted d ON d.ExamenId = i.ExamenId
        WHERE d.EstatusExamenId = 4 AND i.EstatusExamenId <> 4)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50036, N'Una evaluacion cancelada no puede reactivarse.', 1;
    END;
END;
GO

/* Seleccion de reactivos: contador de uso y reglas RN-09, RN-10, RN-11.
   El UPDATE del contador va antes de la verificacion de duplicidad: toma el
   bloqueo de la fila del reactivo y serializa dos selecciones simultaneas. */
CREATE OR ALTER TRIGGER dbo.trg_ExamenReactivo_Uso
ON dbo.ExamenReactivo AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- RN-09: solo DISEÑADOR selecciona
    IF EXISTS (SELECT 1 FROM inserted
               WHERE dbo.fn_UsuarioTieneRol(SeleccionadoPorUsuarioId, 'DISEÑADOR') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede seleccionar reactivos.', 1;
    END;

    -- Solo se agregan o quitan reactivos en evaluaciones Borrador o Programado
    IF EXISTS (
        SELECT 1
        FROM (SELECT ExamenId FROM inserted UNION SELECT ExamenId FROM deleted) t
        JOIN dbo.Examen e ON e.ExamenId = t.ExamenId
        WHERE e.EstatusExamenId NOT IN (1, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50034, N'La evaluacion no admite cambios de reactivos en su estatus actual.', 1;
    END;

    -- RN-09 / CA-08: solo reactivos Evaluados
    IF EXISTS (SELECT 1 FROM inserted i
               JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               WHERE r.EstatusReactivoId <> 3)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50031, N'Solo pueden seleccionarse reactivos en estatus Evaluado.', 1;
    END;

    -- RN-11: +1 al agregar, -1 al quitar
    UPDATE r
    SET VecesUtilizado = r.VecesUtilizado + ISNULL(a.N, 0) - ISNULL(b.N, 0)
    FROM dbo.Reactivo r
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM inserted GROUP BY ReactivoId) a ON a.ReactivoId = r.ReactivoId
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM deleted  GROUP BY ReactivoId) b ON b.ReactivoId = r.ReactivoId
    WHERE a.ReactivoId IS NOT NULL OR b.ReactivoId IS NOT NULL;

    -- RN-10 / CA-09: un reactivo solo en una evaluacion vigente (error 50033)
    IF EXISTS (
        SELECT 1 FROM inserted i
        WHERE (SELECT COUNT(*)
               FROM dbo.ExamenReactivo er
               JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
               WHERE er.ReactivoId = i.ReactivoId AND e.EstatusExamenId <> 4) > 1)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50033, N'El reactivo ya forma parte de otra evaluacion vigente.', 1;
    END;
END;
GO

GO

/* ===== 005 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 005 - Vistas y procedimientos (v2.0)
   Idempotente (CREATE OR ALTER). Catalogo de errores: ver script 004.
   Cada procedimiento recibe el usuario que actua y lo publica en
   SESSION_CONTEXT para que los triggers lo registren en la bitacora.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Vistas ---------- */

/* Resumen por reactivo: metadatos + resultado de los jueces del ciclo vigente
   (RF-17). No expone contenido cifrado. */
CREATE OR ALTER VIEW dbo.vw_ReactivoResumen
AS
SELECT r.ReactivoId, r.Clave, r.AreaId, a.Nombre AS Area,
       r.EstatusReactivoId, es.Clave AS EstatusClave, es.Nombre AS Estatus,
       r.CicloActual, r.VecesUtilizado,
       CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                              JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                              WHERE er.ReactivoId = r.ReactivoId AND e.EstatusExamenId <> 4)
                 THEN 1 ELSE 0 END AS bit) AS EnExamenVigente,
       m.JuecesConcluidos, m.PuntuacionPromedio, m.DificultadPromedio
FROM dbo.Reactivo r
JOIN dbo.CatArea a ON a.AreaId = r.AreaId
JOIN dbo.CatEstatusReactivo es ON es.EstatusReactivoId = r.EstatusReactivoId
OUTER APPLY (
    SELECT COUNT(*) AS JuecesConcluidos,
           AVG(e.Puntuacion) AS PuntuacionPromedio,
           AVG(CAST(g.Valor AS decimal(5,2))) AS DificultadPromedio
    FROM dbo.ReactivoAsignacion s
    JOIN dbo.ReactivoEvaluacion e ON e.AsignacionId = s.AsignacionId
    JOIN dbo.CatGradoDificultad g ON g.GradoDificultadId = e.GradoDificultadId
    WHERE s.ReactivoId = r.ReactivoId AND s.Ciclo = r.CicloActual AND s.EstatusAsignacionId = 3
) m;
GO

/* Fuente de la pantalla de seleccion del Diseñador (RF-18):
   solo reactivos Evaluados y no utilizados en una evaluacion vigente. */
CREATE OR ALTER VIEW dbo.vw_ReactivosDisponibles
AS
SELECT ReactivoId, Clave, AreaId, Area, VecesUtilizado, CicloActual,
       JuecesConcluidos, PuntuacionPromedio, DificultadPromedio, EnExamenVigente
FROM dbo.vw_ReactivoResumen
WHERE EstatusReactivoId = 3 AND EnExamenVigente = 0;
GO

/* ---------- Asignacion a jueces ---------- */

/* Recalcula el estatus de un reactivo En evaluacion segun sus asignaciones
   del ciclo vigente (RN-08): con pendientes sigue En evaluacion; sin
   pendientes y con al menos una concluida pasa a Evaluado; si todas se
   cancelaron regresa a Registrado. */
CREATE OR ALTER PROCEDURE dbo.usp_RecalcularEstatusReactivo
    @ReactivoId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @est tinyint, @ciclo smallint;

    SELECT @est = EstatusReactivoId, @ciclo = CicloActual
    FROM dbo.Reactivo WITH (UPDLOCK) WHERE ReactivoId = @ReactivoId;

    IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
    IF @est <> 2 RETURN;

    DECLARE @pend int, @concl int;
    SELECT @pend  = COUNT(CASE WHEN EstatusAsignacionId IN (1, 2) THEN 1 END),
           @concl = COUNT(CASE WHEN EstatusAsignacionId = 3 THEN 1 END)
    FROM dbo.ReactivoAsignacion
    WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo;

    DECLARE @nuevo tinyint = CASE WHEN @pend > 0 THEN 2 WHEN @concl > 0 THEN 3 ELSE 1 END;
    IF @nuevo <> @est
        UPDATE dbo.Reactivo SET EstatusReactivoId = @nuevo WHERE ReactivoId = @ReactivoId;
END;
GO

/* 015 redefine este procedimiento con el parametro @Indicaciones: si ejecuta este script, ejecute 015 despues. */
CREATE OR ALTER PROCEDURE dbo.usp_AsignarReactivo
    @ReactivoId     int,
    @JuezUsuarioId  int,
    @AdminUsuarioId int,
    @FechaLimite    date = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede asignar reactivos a jueces.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est NOT IN (1, 2)                                              -- RN-03
            THROW 50010, N'Solo se asignan reactivos Registrados o En evaluacion.', 1;
        IF dbo.fn_UsuarioTieneRol(@JuezUsuarioId, 'JUEZ') = 0              -- RN-04
            THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta
                          WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)  -- RN-02 / CA-02
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para asignarse.', 1;

        DECLARE @asigId int, @asigEst tinyint;
        SELECT @asigId = AsignacionId, @asigEst = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion
        WHERE ReactivoId = @ReactivoId AND JuezUsuarioId = @JuezUsuarioId AND Ciclo = @ciclo;

        IF @asigId IS NOT NULL AND @asigEst <> 4
            THROW 50013, N'El juez ya tiene una asignacion de este reactivo en el ciclo vigente.', 1;

        IF @asigId IS NOT NULL      -- reasignacion de una asignacion cancelada
            UPDATE dbo.ReactivoAsignacion
            SET EstatusAsignacionId = 1, FechaConclusion = NULL, FechaAsignacion = SYSDATETIME(),
                FechaLimite = @FechaLimite, AsignadoPorUsuarioId = @AdminUsuarioId
            WHERE AsignacionId = @asigId;
        ELSE
            INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite)
            VALUES (@ReactivoId, @JuezUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite);

        UPDATE dbo.Reactivo SET EstatusReactivoId = 2
        WHERE ReactivoId = @ReactivoId AND EstatusReactivoId = 1;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CancelarAsignacion
    @AsignacionId   int,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede cancelar asignaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @reactivo int, @est tinyint;
        SELECT @reactivo = ReactivoId, @est = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @reactivo IS NULL THROW 50038, N'La asignacion no existe.', 1;
        IF @est NOT IN (1, 2) THROW 50021, N'Solo se cancelan asignaciones pendientes.', 1;

        UPDATE dbo.ReactivoAsignacion SET EstatusAsignacionId = 4 WHERE AsignacionId = @AsignacionId;
        EXEC dbo.usp_RecalcularEstatusReactivo @ReactivoId = @reactivo;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* ---------- Evaluacion del juez ---------- */

/* Guarda avances (RF-14). Los parametros nulos dejan el valor actual. */
CREATE OR ALTER PROCEDURE dbo.usp_GuardarEvaluacion
    @AsignacionId      int,
    @JuezUsuarioId     int,
    @GradoDificultadId tinyint       = NULL,
    @Puntuacion        decimal(4,2)  = NULL,
    @Observacion       nvarchar(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @JuezUsuarioId;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @juez int, @est tinyint;
        SELECT @juez = JuezUsuarioId, @est = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @juez IS NULL OR @juez <> @JuezUsuarioId                         -- RN-05 / CA-03
            THROW 50002, N'La asignacion no pertenece al juez.', 1;
        IF @est NOT IN (1, 2)                                               -- RN-07
            THROW 50021, N'La evaluacion ya fue concluida o cancelada y no puede modificarse.', 1;

        UPDATE dbo.ReactivoEvaluacion
        SET GradoDificultadId = COALESCE(@GradoDificultadId, GradoDificultadId),
            Puntuacion        = COALESCE(@Puntuacion, Puntuacion),
            Observacion       = COALESCE(@Observacion, Observacion),
            FechaActualizacion = SYSDATETIME()
        WHERE AsignacionId = @AsignacionId;

        IF @@ROWCOUNT = 0
            INSERT dbo.ReactivoEvaluacion (AsignacionId, GradoDificultadId, Puntuacion, Observacion)
            VALUES (@AsignacionId, @GradoDificultadId, @Puntuacion, @Observacion);

        UPDATE dbo.ReactivoAsignacion SET EstatusAsignacionId = 2
        WHERE AsignacionId = @AsignacionId AND EstatusAsignacionId = 1;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Concluye y envia como evaluada (RF-15, RF-16). */
CREATE OR ALTER PROCEDURE dbo.usp_ConcluirEvaluacion
    @AsignacionId  int,
    @JuezUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @JuezUsuarioId;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @juez int, @est tinyint, @reactivo int;
        SELECT @juez = JuezUsuarioId, @est = EstatusAsignacionId, @reactivo = ReactivoId
        FROM dbo.ReactivoAsignacion WITH (UPDLOCK) WHERE AsignacionId = @AsignacionId;

        IF @juez IS NULL OR @juez <> @JuezUsuarioId                         -- CA-03
            THROW 50002, N'La asignacion no pertenece al juez.', 1;
        IF @est NOT IN (1, 2)
            THROW 50021, N'La evaluacion ya fue concluida o cancelada.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion              -- RN-06 / CA-04
                       WHERE AsignacionId = @AsignacionId
                         AND GradoDificultadId IS NOT NULL AND Puntuacion IS NOT NULL)
            THROW 50020, N'Para concluir son obligatorios el grado de dificultad y la puntuacion.', 1;

        UPDATE dbo.ReactivoAsignacion
        SET EstatusAsignacionId = 3, FechaConclusion = SYSDATETIME()
        WHERE AsignacionId = @AsignacionId;

        EXEC dbo.usp_RecalcularEstatusReactivo @ReactivoId = @reactivo;    -- CA-05 / CA-06
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* ---------- Evaluaciones (examenes) ---------- */
CREATE OR ALTER PROCEDURE dbo.usp_CrearExamen
    @Clave           nvarchar(30),
    @Nombre          nvarchar(150),
    @Descripcion     nvarchar(500) = NULL,
    @FechaAplicacion date = NULL,
    @UsuarioId       int,
    @ExamenId        int OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    -- El trigger trg_Examen_Reglas tambien lo valida (CA-07)
    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede crear evaluaciones.', 1;

    INSERT dbo.Examen (Clave, Nombre, Descripcion, FechaAplicacion, CreadoPorUsuarioId)
    VALUES (@Clave, @Nombre, @Descripcion, @FechaAplicacion, @UsuarioId);
    SET @ExamenId = SCOPE_IDENTITY();
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_AgregarReactivoExamen
    @ExamenId   int,
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede seleccionar reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        -- Bloquea primero el reactivo: serializa selecciones simultaneas y evita
        -- interbloqueos con trg_ExamenReactivo_Uso.
        IF NOT EXISTS (SELECT 1 FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId)
            THROW 50038, N'El reactivo no existe.', 1;
        DECLARE @orden smallint = ISNULL((SELECT MAX(Orden) FROM dbo.ExamenReactivo WITH (UPDLOCK, HOLDLOCK)
                                          WHERE ExamenId = @ExamenId), 0) + 1;
        -- Las reglas RN-09, RN-10 y RN-11 las aplica trg_ExamenReactivo_Uso
        INSERT dbo.ExamenReactivo (ExamenId, ReactivoId, Orden, SeleccionadoPorUsuarioId)
        VALUES (@ExamenId, @ReactivoId, @orden, @UsuarioId);
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_QuitarReactivoExamen
    @ExamenId   int,
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede quitar reactivos.', 1;

    DELETE dbo.ExamenReactivo WHERE ExamenId = @ExamenId AND ReactivoId = @ReactivoId;
    IF @@ROWCOUNT = 0 THROW 50038, N'El reactivo no forma parte de la evaluacion.', 1;
END;
GO

/* Cancela una evaluacion (RF-19, RF-25, CA-10). Los reactivos se liberan y su
   contador baja en 1 (RN-11). Los registros de ExamenReactivo se conservan
   como historia. Cancelar una evaluacion Aplicada depende del parametro
   EXAMEN_CANCELAR_APLICADO. */
CREATE OR ALTER PROCEDURE dbo.usp_CancelarExamen
    @ExamenId  int,
    @UsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede cancelar evaluaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est = 4     THROW 50036, N'La evaluacion ya esta cancelada.', 1;
        IF @est = 3 AND ISNULL((SELECT TRY_CONVERT(bit, Valor) FROM dbo.Parametro
                                WHERE Clave = 'EXAMEN_CANCELAR_APLICADO'), 0) = 0
            THROW 50037, N'No se permite cancelar evaluaciones ya aplicadas.', 1;

        UPDATE r SET VecesUtilizado = r.VecesUtilizado - 1
        FROM dbo.Reactivo r
        JOIN dbo.ExamenReactivo er ON er.ReactivoId = r.ReactivoId
        WHERE er.ExamenId = @ExamenId AND r.VecesUtilizado > 0;

        UPDATE dbo.Examen
        SET EstatusExamenId = 4, FechaCancelacion = SYSDATETIME()
        WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

GO

/* ===== 007 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 007 - Complementos (v2.0)
   Contenido: reglas de integridad que no dependen del procedimiento,
              reordenar evaluacion, baja logica, rotacion de llaves y
              vistas de reportes / bitacora.
   Idempotente (CREATE OR ALTER). Catalogo de errores: ver script 004.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* =====================================================================
   REGLAS DE INTEGRIDAD (valen aunque se modifique fuera del procedimiento)
   ===================================================================== */

/* RN-13: no se eliminan reactivos; se aplica baja logica. */
CREATE OR ALTER TRIGGER dbo.trg_Reactivo_NoEliminar
ON dbo.Reactivo INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50041, N'No se eliminan reactivos: use la baja logica (estatus Inactivo).', 1;
END;
GO

/* RN-04, RN-06, RN-07: reglas de la asignacion. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Reglas
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Alta o reasignacion (cancelada -> vigente)
    DECLARE @nuevas TABLE (AsignacionId int PRIMARY KEY);
    INSERT @nuevas (AsignacionId)
    SELECT i.AsignacionId
    FROM inserted i
    LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
    WHERE d.AsignacionId IS NULL
       OR (d.EstatusAsignacionId = 4 AND i.EstatusAsignacionId <> 4);

    IF EXISTS (SELECT 1 FROM inserted i JOIN @nuevas n ON n.AsignacionId = i.AsignacionId
               WHERE dbo.fn_UsuarioTieneRol(i.AsignadoPorUsuarioId, 'ADMIN') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un administrador puede asignar reactivos a jueces.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i JOIN @nuevas n ON n.AsignacionId = i.AsignacionId
               WHERE dbo.fn_UsuarioTieneRol(i.JuezUsuarioId, 'JUEZ') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i JOIN @nuevas n ON n.AsignacionId = i.AsignacionId
               JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               WHERE r.EstatusReactivoId NOT IN (1, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50010, N'Solo se asignan reactivos Registrados o En evaluacion.', 1;
    END;

    -- Una asignacion concluida no puede nacer concluida ni reabrirse (RN-07)
    IF EXISTS (SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE (d.AsignacionId IS NULL AND i.EstatusAsignacionId = 3)
                  OR (d.EstatusAsignacionId = 3 AND i.EstatusAsignacionId <> 3))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'Una asignacion concluida no puede crearse ni reabrirse.', 1;
    END;

    -- Para concluir: dificultad y puntuacion capturadas (RN-06)
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE i.EstatusAsignacionId = 3 AND d.EstatusAsignacionId <> 3
                 AND NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion e
                                 WHERE e.AsignacionId = i.AsignacionId
                                   AND e.GradoDificultadId IS NOT NULL AND e.Puntuacion IS NOT NULL))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50020, N'Para concluir son obligatorios el grado de dificultad y la puntuacion.', 1;
    END;
END;
GO

/* RN-07: la evaluacion del juez solo cambia mientras su asignacion este
   Asignado o En evaluacion; las evaluaciones no se eliminan. */
CREATE OR ALTER TRIGGER dbo.trg_Evaluacion_Reglas
ON dbo.ReactivoEvaluacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM deleted d LEFT JOIN inserted i ON i.EvaluacionId = d.EvaluacionId
               WHERE i.EvaluacionId IS NULL)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'Las evaluaciones del juez no se eliminan.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM (SELECT AsignacionId FROM inserted UNION SELECT AsignacionId FROM deleted) t
        JOIN dbo.ReactivoAsignacion a ON a.AsignacionId = t.AsignacionId
        WHERE a.EstatusAsignacionId NOT IN (1, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'La evaluacion ya fue concluida o cancelada y no puede modificarse.', 1;
    END;
END;
GO

/* =====================================================================
   PROCEDIMIENTOS
   ===================================================================== */

/* Tipo para reordenar los reactivos de una evaluacion */
IF TYPE_ID(N'dbo.tt_OrdenReactivo') IS NULL
    CREATE TYPE dbo.tt_OrdenReactivo AS TABLE (
        ReactivoId int      NOT NULL PRIMARY KEY,
        Orden      smallint NOT NULL
    );
GO

/* RF-19: ordenar los reactivos de una evaluacion. */
CREATE OR ALTER PROCEDURE dbo.usp_ReordenarReactivosExamen
    @ExamenId  int,
    @UsuarioId int,
    @Orden     dbo.tt_OrdenReactivo READONLY
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede ordenar reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est NOT IN (1, 2) THROW 50034, N'La evaluacion no admite cambios en su estatus actual.', 1;

        IF EXISTS (SELECT 1 FROM @Orden o
                   WHERE NOT EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                                     WHERE er.ExamenId = @ExamenId AND er.ReactivoId = o.ReactivoId))
            THROW 50038, N'Alguno de los reactivos no forma parte de la evaluacion.', 1;

        UPDATE er SET Orden = o.Orden
        FROM dbo.ExamenReactivo er
        JOIN @Orden o ON o.ReactivoId = er.ReactivoId
        WHERE er.ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* RF-09 / RN-13: baja logica. El ADMIN da de baja reactivos Registrados o
   Evaluados; el CAPT solo los propios en estatus Registrado. Un reactivo
   utilizado en una evaluacion vigente no se puede dar de baja (RN-12). */
CREATE OR ALTER PROCEDURE dbo.usp_InactivarReactivo
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    DECLARE @esAdmin bit = dbo.fn_UsuarioTieneRol(@UsuarioId, 'ADMIN');
    IF @esAdmin = 0 AND dbo.fn_UsuarioTieneRol(@UsuarioId, 'CAPT') = 0
        THROW 50001, N'Solo un administrador o capturista puede dar de baja reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @creador int;
        SELECT @est = EstatusReactivoId, @creador = CreadoPorUsuarioId
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @esAdmin = 0 AND (@creador <> @UsuarioId OR @est <> 1)
            THROW 50001, N'El capturista solo da de baja sus propios reactivos en estatus Registrado.', 1;
        IF @est NOT IN (1, 3)
            THROW 50010, N'Solo se da de baja un reactivo Registrado o Evaluado.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                   JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                   WHERE er.ReactivoId = @ReactivoId AND e.EstatusExamenId <> 4)
            THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;

        UPDATE dbo.Reactivo SET EstatusReactivoId = 4 WHERE ReactivoId = @ReactivoId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* RF-26: rotacion de la llave maestra (KEK). Retira la llave activa y
   registra la nueva. El rewrap de las DEK lo hace la aplicacion; la vista
   vw_DekPendienteRotacion lista lo que aun usa una llave retirada. */
CREATE OR ALTER PROCEDURE dbo.usp_RotarLlaveCifrado
    @Alias           nvarchar(150),
    @AdminUsuarioId  int,
    @LlaveCifradoId  smallint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede rotar llaves de cifrado.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @anterior smallint =
            (SELECT LlaveCifradoId FROM dbo.CatLlaveCifrado WITH (UPDLOCK, HOLDLOCK) WHERE Activa = 1);

        UPDATE dbo.CatLlaveCifrado SET Activa = 0, FechaRetiro = SYSDATETIME() WHERE Activa = 1;
        INSERT dbo.CatLlaveCifrado (Alias) VALUES (@Alias);
        SET @LlaveCifradoId = SCOPE_IDENTITY();

        INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
        VALUES (@AdminUsuarioId, 'CatLlaveCifrado', @LlaveCifradoId, NULL, 'ROTACION_LLAVE',
                N'LlaveCifradoId', CONVERT(nvarchar(max), @anterior), CONVERT(nvarchar(max), @LlaveCifradoId));
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* =====================================================================
   VISTAS
   ===================================================================== */

/* Contenido cuya DEK sigue envuelta con una llave retirada (RF-26). */
CREATE OR ALTER VIEW dbo.vw_DekPendienteRotacion
AS
SELECT 'Reactivo' AS Entidad, r.ReactivoId AS EntidadId, r.ReactivoId, r.LlaveCifradoId
FROM dbo.Reactivo r
JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = r.LlaveCifradoId AND k.Activa = 0
UNION ALL
SELECT 'ReactivoRespuesta', s.RespuestaId, s.ReactivoId, s.LlaveCifradoId
FROM dbo.ReactivoRespuesta s
JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = s.LlaveCifradoId AND k.Activa = 0;
GO

/* RF-17: detalle de la evaluacion de cada reactivo por juez. */
CREATE OR ALTER VIEW dbo.vw_EvaluacionPorJuez
AS
SELECT r.ReactivoId, r.Clave, a.Ciclo, a.AsignacionId,
       a.JuezUsuarioId, u.NombreUsuario AS Juez,
       a.EstatusAsignacionId, ea.Nombre AS EstatusAsignacion,
       g.Valor AS DificultadValor, g.Nombre AS Dificultad,
       e.Puntuacion, e.Observacion,
       a.FechaAsignacion, a.FechaLimite, a.FechaConclusion
FROM dbo.ReactivoAsignacion a
JOIN dbo.Reactivo r ON r.ReactivoId = a.ReactivoId
JOIN dbo.Usuario u ON u.UsuarioId = a.JuezUsuarioId
JOIN dbo.CatEstatusAsignacion ea ON ea.EstatusAsignacionId = a.EstatusAsignacionId
LEFT JOIN dbo.ReactivoEvaluacion e ON e.AsignacionId = a.AsignacionId
LEFT JOIN dbo.CatGradoDificultad g ON g.GradoDificultadId = e.GradoDificultadId;
GO

/* Pantalla "Reactivos utilizados": reactivo y evaluacion vigente donde se uso. */
CREATE OR ALTER VIEW dbo.vw_ReactivosUtilizados
AS
SELECT r.ReactivoId, r.Clave AS ReactivoClave,
       x.ExamenId, x.Clave AS ExamenClave, x.Nombre AS ExamenNombre,
       ce.Nombre AS EstatusExamen, er.Orden, er.FechaSeleccion,
       u.NombreUsuario AS SeleccionadoPor
FROM dbo.ExamenReactivo er
JOIN dbo.Examen x ON x.ExamenId = er.ExamenId AND x.EstatusExamenId <> 4
JOIN dbo.CatEstatusExamen ce ON ce.EstatusExamenId = x.EstatusExamenId
JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
JOIN dbo.Usuario u ON u.UsuarioId = er.SeleccionadoPorUsuarioId;
GO

/* RF-22: bitacora con usuario y clave del reactivo. Los valores cifrados se
   descifran en la aplicacion solo para quien tenga permiso. */
CREATE OR ALTER VIEW dbo.vw_Bitacora
AS
SELECT b.BitacoraId, b.FechaHora, b.UsuarioId, u.NombreUsuario AS Usuario,
       b.Entidad, b.EntidadId, b.ReactivoId, r.Clave AS ReactivoClave,
       b.Accion, b.Campo, b.ValorAnterior, b.ValorNuevo, b.Equipo
FROM dbo.Bitacora b
LEFT JOIN dbo.Usuario u ON u.UsuarioId = b.UsuarioId
LEFT JOIN dbo.Reactivo r ON r.ReactivoId = b.ReactivoId;
GO

/* RF-23: reportes */
CREATE OR ALTER VIEW dbo.vw_Rep_ReactivosPorEstatus
AS
SELECT es.EstatusReactivoId, es.Nombre AS Estatus, COUNT(r.ReactivoId) AS Total
FROM dbo.CatEstatusReactivo es
LEFT JOIN dbo.Reactivo r ON r.EstatusReactivoId = es.EstatusReactivoId
GROUP BY es.EstatusReactivoId, es.Nombre;
GO

CREATE OR ALTER VIEW dbo.vw_Rep_ReactivosPorArea
AS
SELECT AreaId, Area,
       COUNT(*) AS Total,
       SUM(CASE WHEN EstatusReactivoId = 1 THEN 1 ELSE 0 END) AS Registrados,
       SUM(CASE WHEN EstatusReactivoId = 2 THEN 1 ELSE 0 END) AS EnEvaluacion,
       SUM(CASE WHEN EstatusReactivoId = 3 THEN 1 ELSE 0 END) AS Evaluados,
       SUM(CASE WHEN EstatusReactivoId = 4 THEN 1 ELSE 0 END) AS Inactivos,
       SUM(CASE WHEN EnExamenVigente = 1 THEN 1 ELSE 0 END) AS Utilizados,
       SUM(CASE WHEN EstatusReactivoId = 3 AND EnExamenVigente = 0 THEN 1 ELSE 0 END) AS Disponibles
FROM dbo.vw_ReactivoResumen
GROUP BY AreaId, Area;
GO

CREATE OR ALTER VIEW dbo.vw_Rep_AvanceJuez
AS
SELECT u.UsuarioId AS JuezUsuarioId, u.NombreUsuario AS Juez,
       COUNT(a.AsignacionId) AS Asignados,
       COUNT(CASE WHEN a.EstatusAsignacionId = 1 THEN 1 END) AS SinIniciar,
       COUNT(CASE WHEN a.EstatusAsignacionId = 2 THEN 1 END) AS EnProceso,
       COUNT(CASE WHEN a.EstatusAsignacionId = 3 THEN 1 END) AS Concluidos,
       COUNT(CASE WHEN a.EstatusAsignacionId = 4 THEN 1 END) AS Cancelados,
       COUNT(CASE WHEN a.EstatusAsignacionId IN (1, 2)
                   AND a.FechaLimite < CAST(SYSDATETIME() AS date) THEN 1 END) AS Vencidos
FROM dbo.Usuario u
JOIN dbo.Rol ro ON ro.RolId = u.RolId AND ro.Clave = 'JUEZ'
LEFT JOIN dbo.ReactivoAsignacion a ON a.JuezUsuarioId = u.UsuarioId
GROUP BY u.UsuarioId, u.NombreUsuario;
GO

GO

/* ===== 011 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 011 - Edicion y estatus de evaluaciones (v2.0)
   Idempotente (CREATE OR ALTER). Catalogo de errores: ver script 004
   (agrega 50042 y 50043).
     50042  Transicion de estatus de la evaluacion no permitida
     50043  La evaluacion necesita al menos un reactivo para programarse
   Estatus: 1 Borrador, 2 Programado, 3 Aplicado, 4 Cancelado.
   Transiciones: Borrador -> Programado, Programado -> Borrador,
   Programado -> Aplicado. La cancelacion se hace con usp_CancelarExamen.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* Edita los datos de una evaluacion Borrador o Programado (la clave no cambia). */
CREATE OR ALTER PROCEDURE dbo.usp_ActualizarExamen
    @ExamenId        int,
    @UsuarioId       int,
    @Nombre          nvarchar(150),
    @Descripcion     nvarchar(500) = NULL,
    @FechaAplicacion date = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede editar evaluaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est NOT IN (1, 2) THROW 50034, N'La evaluacion no admite cambios en su estatus actual.', 1;

        UPDATE dbo.Examen
        SET Nombre = @Nombre, Descripcion = @Descripcion, FechaAplicacion = @FechaAplicacion
        WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Cambia el estatus: Borrador <-> Programado y Programado -> Aplicado. */
CREATE OR ALTER PROCEDURE dbo.usp_CambiarEstatusExamen
    @ExamenId   int,
    @UsuarioId  int,
    @EstatusId  tinyint
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    IF dbo.fn_UsuarioTieneRol(@UsuarioId, 'DISEÑADOR') = 0
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede cambiar el estatus de evaluaciones.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint;
        SELECT @est = EstatusExamenId FROM dbo.Examen WITH (UPDLOCK, HOLDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @EstatusId = 4 THROW 50042, N'Para cancelar una evaluacion use la cancelacion.', 1;
        IF NOT ((@est = 1 AND @EstatusId = 2) OR (@est = 2 AND @EstatusId IN (1, 3)))
            THROW 50042, N'La transicion de estatus solicitada no esta permitida.', 1;
        IF @EstatusId = 2 AND NOT EXISTS (SELECT 1 FROM dbo.ExamenReactivo WHERE ExamenId = @ExamenId)
            THROW 50043, N'La evaluacion necesita al menos un reactivo para programarse.', 1;

        UPDATE dbo.Examen SET EstatusExamenId = @EstatusId WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

GO

/* ===== 012 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 012 - Indices de consulta de la bitacora (v2.0)
   Soporta la consulta por rango de fechas y por accion (RF-22), con el
   orden FechaHora descendente de la pantalla. Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Fecha' AND object_id = OBJECT_ID(N'dbo.Bitacora'))
    CREATE INDEX IX_Bitacora_Fecha ON dbo.Bitacora (FechaHora);

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bitacora_Accion' AND object_id = OBJECT_ID(N'dbo.Bitacora'))
    CREATE INDEX IX_Bitacora_Accion ON dbo.Bitacora (Accion, FechaHora);
GO

GO

/* ===== 013 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 013 - Administracion de usuarios (v2.0)
   Contenido: columnas de seguridad de sesion en dbo.Usuario (migracion de
              bases creadas antes de este script; las instalaciones nuevas ya
              las traen en 002) y bitacora de cambios de usuarios.
   Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* DebeCambiarPassword: la clave fue asignada por el administrador y debe cambiarse al entrar.
   VersionSesion: sube con cada baja, cambio de rol o restablecimiento; las sesiones abiertas con una version
   anterior dejan de ser validas. */
IF COL_LENGTH(N'dbo.Usuario', N'DebeCambiarPassword') IS NULL
    ALTER TABLE dbo.Usuario ADD DebeCambiarPassword bit NOT NULL
        CONSTRAINT DF_Usuario_DebeCambiar DEFAULT (0);
IF COL_LENGTH(N'dbo.Usuario', N'VersionSesion') IS NULL
    ALTER TABLE dbo.Usuario ADD VersionSesion int NOT NULL
        CONSTRAINT DF_Usuario_VersionSesion DEFAULT (1);
GO

/* Bitacora de usuarios. NUNCA se guarda el hash de la contrasena: solo el hecho de que cambio. Los intentos
   fallidos, el ultimo acceso y la version de sesion son operativos y no se registran. */
CREATE OR ALTER TRIGGER dbo.trg_Usuario_Bitacora
ON dbo.Usuario AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = i.UsuarioId,
               Accion = CASE WHEN d.UsuarioId IS NULL THEN 'INSERT' ELSE 'UPDATE' END,
               iNombre = i.NombreUsuario, dNombre = d.NombreUsuario,
               iCorreo = i.Correo,        dCorreo = d.Correo,
               iRol    = i.RolId,         dRol    = d.RolId,
               iActivo = i.Activo,        dActivo = d.Activo,
               iDebe   = i.DebeCambiarPassword, dDebe = d.DebeCambiarPassword,
               cambioHash = CASE WHEN d.UsuarioId IS NOT NULL AND i.PasswordHash <> d.PasswordHash THEN 1 ELSE 0 END
        FROM inserted i
        LEFT JOIN deleted d ON d.UsuarioId = i.UsuarioId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Usuario', Id, NULL, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, Accion, N'NombreUsuario' AS Campo, CONVERT(nvarchar(max), dNombre) AS Ant, CONVERT(nvarchar(max), iNombre) AS Nuevo
        FROM x WHERE ISNULL(iNombre, N'') <> ISNULL(dNombre, N'')
        UNION ALL
        SELECT Id, Accion, N'Correo', CONVERT(nvarchar(max), dCorreo), CONVERT(nvarchar(max), iCorreo)
        FROM x WHERE ISNULL(iCorreo, N'') <> ISNULL(dCorreo, N'')
        UNION ALL
        SELECT Id, Accion, N'RolId', CONVERT(nvarchar(max), dRol), CONVERT(nvarchar(max), iRol)
        FROM x WHERE ISNULL(iRol, -1) <> ISNULL(dRol, -1)
        UNION ALL
        SELECT Id, Accion, N'Activo', CONVERT(nvarchar(max), dActivo), CONVERT(nvarchar(max), iActivo)
        FROM x WHERE ISNULL(iActivo, 2) <> ISNULL(dActivo, 2)
        UNION ALL
        SELECT Id, Accion, N'DebeCambiarPassword', CONVERT(nvarchar(max), dDebe), CONVERT(nvarchar(max), iDebe)
        FROM x WHERE ISNULL(iDebe, 2) <> ISNULL(dDebe, 2)
        UNION ALL
        SELECT Id, Accion, N'PasswordHash', NULL, N'(cambiada)'
        FROM x WHERE cambioHash = 1
    ) q;
END;
GO

GO

/* ===== 015 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 015 - Indicaciones para el juez (v2.1)
   Contenido: columna Indicaciones en dbo.ReactivoAsignacion (migracion de
              bases creadas antes de este script; las instalaciones nuevas ya
              la traen en 002), usp_AsignarReactivo con el parametro
              @Indicaciones y bitacora de su cambio.
              Redefine el procedimiento de 005 y el trigger de 004: ejecutelo
              despues de ellos.
   Las indicaciones se guardan en claro, igual que la observacion del juez:
   son instrucciones de trabajo, no contenido del reactivo.
   Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH(N'dbo.ReactivoAsignacion', N'Indicaciones') IS NULL
    ALTER TABLE dbo.ReactivoAsignacion ADD Indicaciones nvarchar(500) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_AsignarReactivo
    @ReactivoId     int,
    @JuezUsuarioId  int,
    @AdminUsuarioId int,
    @FechaLimite    date = NULL,
    @Indicaciones   nvarchar(500) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo un administrador puede asignar reactivos a jueces.', 1;

    SET @Indicaciones = NULLIF(LTRIM(RTRIM(@Indicaciones)), N'');

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est NOT IN (1, 2)                                              -- RN-03
            THROW 50010, N'Solo se asignan reactivos Registrados o En evaluacion.', 1;
        IF dbo.fn_UsuarioTieneRol(@JuezUsuarioId, 'JUEZ') = 0              -- RN-04
            THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta
                          WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)  -- RN-02 / CA-02
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para asignarse.', 1;

        DECLARE @asigId int, @asigEst tinyint;
        SELECT @asigId = AsignacionId, @asigEst = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion
        WHERE ReactivoId = @ReactivoId AND JuezUsuarioId = @JuezUsuarioId AND Ciclo = @ciclo;

        IF @asigId IS NOT NULL AND @asigEst <> 4
            THROW 50013, N'El juez ya tiene una asignacion de este reactivo en el ciclo vigente.', 1;

        IF @asigId IS NOT NULL      -- reasignacion de una asignacion cancelada
            UPDATE dbo.ReactivoAsignacion
            SET EstatusAsignacionId = 1, FechaConclusion = NULL, FechaAsignacion = SYSDATETIME(),
                FechaLimite = @FechaLimite, Indicaciones = @Indicaciones, AsignadoPorUsuarioId = @AdminUsuarioId
            WHERE AsignacionId = @asigId;
        ELSE
            INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite, Indicaciones)
            VALUES (@ReactivoId, @JuezUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite, @Indicaciones);

        UPDATE dbo.Reactivo SET EstatusReactivoId = 2
        WHERE ReactivoId = @ReactivoId AND EstatusReactivoId = 1;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Igual que en 004, mas el cambio de Indicaciones. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Bitacora
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.AsignacionId, d.AsignacionId),
               ReactivoId = COALESCE(i.ReactivoId, d.ReactivoId),
               Accion = CASE WHEN d.AsignacionId IS NULL THEN 'ASIGNACION'
                             WHEN i.AsignacionId IS NULL THEN 'DELETE' ELSE 'ESTATUS' END,
               iJuez = i.JuezUsuarioId, dJuez = d.JuezUsuarioId,
               iEst  = i.EstatusAsignacionId, dEst = d.EstatusAsignacionId,
               iInd  = i.Indicaciones, dInd = d.Indicaciones
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.AsignacionId = i.AsignacionId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'ReactivoAsignacion', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'JuezUsuarioId' AS Campo, CONVERT(nvarchar(max), dJuez) AS Ant, CONVERT(nvarchar(max), iJuez) AS Nuevo
        FROM x WHERE ISNULL(iJuez, -1) <> ISNULL(dJuez, -1)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'EstatusAsignacionId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Indicaciones', dInd, iInd
        FROM x WHERE ISNULL(iInd, N'') <> ISNULL(dInd, N'')
    ) q;
END;
GO

GO

/* ===== 016 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 016 - Nombres de los catalogos (v2.1)
   Contenido: corrige los nombres que 003 siembra sin acentos en
              CatGradoDificultad, CatEstatusReactivo y CatEstatusAsignacion,
              y renombra el estatus de asignacion 3 de "Evaluado (concluido)"
              a "Evaluado".
              Solo cambia un nombre si conserva el valor original de 003: un
              grado que el administrador ya renombro no se toca. La
              comparacion es sensible a acentos (la base usa CI_AI): una
              segunda ejecucion no cambia nada.
              Las letras acentuadas se escriben con NCHAR() para que el
              resultado no dependa de la codificacion con que se lea este
              archivo (sqlcmd sin -f 65001 lo leeria mal).
              Las claves (REGISTRADO, EN_EVALUACION...) no cambian.
   Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @a nchar(1) = NCHAR(225),   -- á
        @i nchar(1) = NCHAR(237),   -- í
        @o nchar(1) = NCHAR(243);   -- ó

UPDATE dbo.CatGradoDificultad SET Nombre = N'Muy f' + @a + N'cil'   WHERE GradoDificultadId = 1 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Muy facil';
UPDATE dbo.CatGradoDificultad SET Nombre = N'F' + @a + N'cil'       WHERE GradoDificultadId = 2 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Facil';
UPDATE dbo.CatGradoDificultad SET Nombre = N'Dif' + @i + N'cil'     WHERE GradoDificultadId = 4 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Dificil';
UPDATE dbo.CatGradoDificultad SET Nombre = N'Muy dif' + @i + N'cil' WHERE GradoDificultadId = 5 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Muy dificil';

UPDATE dbo.CatEstatusReactivo   SET Nombre = N'En evaluaci' + @o + N'n' WHERE EstatusReactivoId = 2   AND Nombre COLLATE Latin1_General_100_CS_AS = N'En evaluacion';
UPDATE dbo.CatEstatusAsignacion SET Nombre = N'En evaluaci' + @o + N'n' WHERE EstatusAsignacionId = 2 AND Nombre COLLATE Latin1_General_100_CS_AS = N'En evaluacion';
-- Mismo nombre que el estatus del reactivo y que las pantallas del diseño.
UPDATE dbo.CatEstatusAsignacion SET Nombre = N'Evaluado' WHERE EstatusAsignacionId = 3 AND Nombre COLLATE Latin1_General_100_CS_AS = N'Evaluado (concluido)';
GO

GO
