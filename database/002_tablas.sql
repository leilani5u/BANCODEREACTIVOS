/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 002 - Tablas (v2.0)
   Nota     : Cada tabla se crea solo si no existe. Ejecutar en orden.
              La base de datos NUNCA recibe contenido en claro de
              descripciones, textos ni imagenes (RN-15).
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Seguridad: roles y usuarios ---------- */
IF OBJECT_ID(N'bdr.Rol', N'U') IS NULL
CREATE TABLE bdr.Rol (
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

IF OBJECT_ID(N'bdr.Usuario', N'U') IS NULL
CREATE TABLE bdr.Usuario (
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
    CONSTRAINT FK_Usuario_Rol FOREIGN KEY (RolId) REFERENCES bdr.Rol (RolId)
);
GO

/* ---------- Catalogos ---------- */
IF OBJECT_ID(N'bdr.CatArea', N'U') IS NULL
CREATE TABLE bdr.CatArea (
    AreaId int IDENTITY(1,1) NOT NULL,
    Clave  varchar(20)   NOT NULL,
    Nombre nvarchar(120) NOT NULL,
    Activo bit           NOT NULL CONSTRAINT DF_CatArea_Activo DEFAULT (1),
    CONSTRAINT PK_CatArea PRIMARY KEY (AreaId),
    CONSTRAINT UQ_CatArea_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'bdr.CatEstatusReactivo', N'U') IS NULL
CREATE TABLE bdr.CatEstatusReactivo (
    EstatusReactivoId tinyint      NOT NULL,
    Clave             varchar(20)  NOT NULL,
    Nombre            nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusReactivo PRIMARY KEY (EstatusReactivoId),
    CONSTRAINT UQ_CatEstatusReactivo_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'bdr.CatEstatusAsignacion', N'U') IS NULL
CREATE TABLE bdr.CatEstatusAsignacion (
    EstatusAsignacionId tinyint      NOT NULL,
    Clave               varchar(20)  NOT NULL,
    Nombre              nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusAsignacion PRIMARY KEY (EstatusAsignacionId),
    CONSTRAINT UQ_CatEstatusAsignacion_Clave UNIQUE (Clave)
);
GO

IF OBJECT_ID(N'bdr.CatGradoDificultad', N'U') IS NULL
CREATE TABLE bdr.CatGradoDificultad (
    GradoDificultadId tinyint      NOT NULL,
    Valor             tinyint      NOT NULL,
    Nombre            nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatGradoDificultad PRIMARY KEY (GradoDificultadId),
    CONSTRAINT UQ_CatGradoDificultad_Valor UNIQUE (Valor)
);
GO

IF OBJECT_ID(N'bdr.CatEstatusExamen', N'U') IS NULL
CREATE TABLE bdr.CatEstatusExamen (
    EstatusExamenId tinyint      NOT NULL,
    Clave           varchar(20)  NOT NULL,
    Nombre          nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusExamen PRIMARY KEY (EstatusExamenId),
    CONSTRAINT UQ_CatEstatusExamen_Clave UNIQUE (Clave)
);
GO

/* Metadatos de las llaves (KEK). El material de la llave NUNCA se guarda aqui:
   vive en Azure Key Vault. Alias = identificador/version de la llave en el vault. */
IF OBJECT_ID(N'bdr.CatLlaveCifrado', N'U') IS NULL
CREATE TABLE bdr.CatLlaveCifrado (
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
CREATE UNIQUE INDEX UX_CatLlaveCifrado_Activa ON bdr.CatLlaveCifrado (Activa) WHERE Activa = 1;
GO

/* Parametros del sistema (valores que la organizacion puede cambiar sin tocar codigo) */
IF OBJECT_ID(N'bdr.Parametro', N'U') IS NULL
CREATE TABLE bdr.Parametro (
    Clave       varchar(60)   NOT NULL,
    Valor       nvarchar(200) NOT NULL,
    Descripcion nvarchar(250) NULL,
    CONSTRAINT PK_Parametro PRIMARY KEY (Clave)
);
GO

/* ---------- Reactivos y respuestas (contenido cifrado) ---------- */
IF OBJECT_ID(N'bdr.Reactivo', N'U') IS NULL
CREATE TABLE bdr.Reactivo (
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
    CONSTRAINT FK_Reactivo_Area      FOREIGN KEY (AreaId)             REFERENCES bdr.CatArea (AreaId),
    CONSTRAINT FK_Reactivo_Estatus   FOREIGN KEY (EstatusReactivoId)  REFERENCES bdr.CatEstatusReactivo (EstatusReactivoId),
    CONSTRAINT FK_Reactivo_Llave     FOREIGN KEY (LlaveCifradoId)     REFERENCES bdr.CatLlaveCifrado (LlaveCifradoId),
    CONSTRAINT FK_Reactivo_CreadoPor FOREIGN KEY (CreadoPorUsuarioId) REFERENCES bdr.Usuario (UsuarioId)
);
GO

IF OBJECT_ID(N'bdr.ReactivoRespuesta', N'U') IS NULL
CREATE TABLE bdr.ReactivoRespuesta (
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
    CONSTRAINT FK_Respuesta_Reactivo FOREIGN KEY (ReactivoId)     REFERENCES bdr.Reactivo (ReactivoId),
    CONSTRAINT FK_Respuesta_Llave    FOREIGN KEY (LlaveCifradoId) REFERENCES bdr.CatLlaveCifrado (LlaveCifradoId)
);
GO

/* ---------- Asignacion a jueces y evaluacion del juez ---------- */
IF OBJECT_ID(N'bdr.ReactivoAsignacion', N'U') IS NULL
CREATE TABLE bdr.ReactivoAsignacion (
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
    CONSTRAINT FK_Asignacion_Reactivo   FOREIGN KEY (ReactivoId)           REFERENCES bdr.Reactivo (ReactivoId),
    CONSTRAINT FK_Asignacion_Juez       FOREIGN KEY (JuezUsuarioId)        REFERENCES bdr.Usuario (UsuarioId),
    CONSTRAINT FK_Asignacion_AsignadoPor FOREIGN KEY (AsignadoPorUsuarioId) REFERENCES bdr.Usuario (UsuarioId),
    CONSTRAINT FK_Asignacion_Estatus    FOREIGN KEY (EstatusAsignacionId)  REFERENCES bdr.CatEstatusAsignacion (EstatusAsignacionId)
);
GO

IF OBJECT_ID(N'bdr.ReactivoEvaluacion', N'U') IS NULL
CREATE TABLE bdr.ReactivoEvaluacion (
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
    CONSTRAINT FK_Evaluacion_Asignacion FOREIGN KEY (AsignacionId)      REFERENCES bdr.ReactivoAsignacion (AsignacionId),
    CONSTRAINT FK_Evaluacion_Grado      FOREIGN KEY (GradoDificultadId) REFERENCES bdr.CatGradoDificultad (GradoDificultadId)
);
GO

/* ---------- Examenes (los crea el DISEÑADOR) ---------- */
IF OBJECT_ID(N'bdr.Examen', N'U') IS NULL
CREATE TABLE bdr.Examen (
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
    CONSTRAINT FK_Examen_Estatus   FOREIGN KEY (EstatusExamenId)    REFERENCES bdr.CatEstatusExamen (EstatusExamenId),
    CONSTRAINT FK_Examen_CreadoPor FOREIGN KEY (CreadoPorUsuarioId) REFERENCES bdr.Usuario (UsuarioId)
);
GO

IF OBJECT_ID(N'bdr.ExamenReactivo', N'U') IS NULL
CREATE TABLE bdr.ExamenReactivo (
    ExamenReactivoId         int IDENTITY(1,1) NOT NULL,
    ExamenId                 int          NOT NULL,
    ReactivoId               int          NOT NULL,
    Orden                    smallint     NULL,
    SeleccionadoPorUsuarioId int          NOT NULL,
    FechaSeleccion           datetime2(0) NOT NULL CONSTRAINT DF_ExamenReactivo_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ExamenReactivo PRIMARY KEY (ExamenReactivoId),
    CONSTRAINT UQ_ExamenReactivo UNIQUE (ExamenId, ReactivoId),
    CONSTRAINT FK_ExamenReactivo_Examen  FOREIGN KEY (ExamenId)                 REFERENCES bdr.Examen (ExamenId),
    CONSTRAINT FK_ExamenReactivo_Reactivo FOREIGN KEY (ReactivoId)              REFERENCES bdr.Reactivo (ReactivoId),
    CONSTRAINT FK_ExamenReactivo_Usuario FOREIGN KEY (SeleccionadoPorUsuarioId) REFERENCES bdr.Usuario (UsuarioId)
);
GO

/* ---------- Bitacora (solo insercion; la alimentan triggers) ---------- */
IF OBJECT_ID(N'bdr.Bitacora', N'U') IS NULL
CREATE TABLE bdr.Bitacora (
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
    CONSTRAINT FK_Bitacora_Usuario FOREIGN KEY (UsuarioId) REFERENCES bdr.Usuario (UsuarioId)
);
GO
