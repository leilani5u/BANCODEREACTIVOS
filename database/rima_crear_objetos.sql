/* =====================================================================
   SBR - Creacion de objetos en ReactivosRIMA (esquema dbo)
   PARA EL DBA. Genera tablas, indices, funciones, triggers, vistas,
   procedimientos y catalogos. No crea la base de datos, no borra nada
   y no crea cuentas. Ejecutar UNA vez con un usuario db_owner.
   Despues, opcional: 014_cuenta_aplicacion.sql (rol sbr_aplicacion de
   privilegios minimos) y asociar a el la cuenta de la aplicacion.
   Es la concatenacion de 002,003,004,005,007,011,012,013,015,016,017,018,019,021,023,024,025,026,027,028,029.
   GENERADO: no se edita a mano. Al agregar un script numerado hay que
   regenerar este archivo, o una instalacion nueva quedara sin esas
   columnas y la API fallara al dar de alta y al listar reactivos.
   NOTA: 020 y 022 NO se incluyen: son datos de ejemplo.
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

/* ===== 017 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 017 - Argumentacion y dificultad propuesta (v2.2)
   Contenido: dos columnas nuevas en dbo.Reactivo.
              1) Argumentacion / justificacion de la respuesta correcta,
                 CIFRADA igual que la descripcion (RN-15): es contenido del
                 reactivo, no un metadato.
              2) GradoDificultadPropuestoId: la dificultad que PROPONE quien
                 captura. No sustituye a ReactivoEvaluacion.GradoDificultadId,
                 que es la que dictamina cada juez; conviven.
              Redefine trg_Reactivo_Bitacora y trg_Reactivo_Reglas de 004:
              ejecutelo despues de ese script.
   Las dos columnas admiten NULL para no invalidar los reactivos ya
   capturados. La API exige la argumentacion al guardar; la dificultad
   propuesta es opcional ("puede ser propuesta y despues reafirmada").
   Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Columnas ---------- */
IF COL_LENGTH(N'dbo.Reactivo', N'ArgumentacionCifrada') IS NULL
    ALTER TABLE dbo.Reactivo ADD ArgumentacionCifrada varbinary(max) NULL;
GO
IF COL_LENGTH(N'dbo.Reactivo', N'ArgumentacionHmac') IS NULL
    ALTER TABLE dbo.Reactivo ADD ArgumentacionHmac binary(32) NULL;
GO
IF COL_LENGTH(N'dbo.Reactivo', N'GradoDificultadPropuestoId') IS NULL
    ALTER TABLE dbo.Reactivo ADD GradoDificultadPropuestoId tinyint NULL;
GO

/* Las dos columnas de argumentacion van juntas o las dos nulas, igual que la imagen (CK_Reactivo_Imagen). */
IF OBJECT_ID(N'dbo.CK_Reactivo_Argumentacion', N'C') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT CK_Reactivo_Argumentacion CHECK (
        (ArgumentacionCifrada IS NULL     AND ArgumentacionHmac IS NULL)
     OR (ArgumentacionCifrada IS NOT NULL AND ArgumentacionHmac IS NOT NULL));
GO

IF OBJECT_ID(N'dbo.FK_Reactivo_DificultadPropuesta', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_DificultadPropuesta
        FOREIGN KEY (GradoDificultadPropuestoId) REFERENCES dbo.CatGradoDificultad (GradoDificultadId);
GO

/* ---------- Bitacora: igual que en 004, mas los dos campos nuevos ---------- */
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
               iArg   = i.ArgumentacionCifrada, dArg   = d.ArgumentacionCifrada,
               iArgH  = i.ArgumentacionHmac,    dArgH  = d.ArgumentacionHmac,
               iDif   = i.GradoDificultadPropuestoId, dDif = d.GradoDificultadPropuestoId,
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
        SELECT Id, Accion, N'ArgumentacionCifrada', CONVERT(nvarchar(max), dArg, 1), CONVERT(nvarchar(max), iArg, 1)
        FROM x WHERE ISNULL(iArgH, 0x) <> ISNULL(dArgH, 0x)
        UNION ALL
        SELECT Id, Accion, N'GradoDificultadPropuestoId', CONVERT(nvarchar(max), dDif), CONVERT(nvarchar(max), iDif)
        FROM x WHERE ISNULL(iDif, 0) <> ISNULL(dDif, 0)
        UNION ALL
        SELECT Id, Accion, N'ImagenHmac', CONVERT(nvarchar(max), dImgH, 1), CONVERT(nvarchar(max), iImgH, 1)
        FROM x WHERE ISNULL(iImgH, 0x) <> ISNULL(dImgH, 0x)
    ) q;
END;
GO

/* ---------- RN-12: la argumentacion es contenido, asi que su cambio reinicia el ciclo ----------
   La dificultad PROPUESTA no entra: es una sugerencia de quien captura, no contenido que el juez
   evaluo, y cambiarla no debe regresar a Registrado un reactivo ya Evaluado.
   El resto es identico al trigger de 004.                                                        */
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
       OR ISNULL(i.ArgumentacionHmac, 0x) <> ISNULL(d.ArgumentacionHmac, 0x)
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

GO

/* ===== 018 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 018 - Dificultad en letras F, M y D (v2.3)
   Origen   : reunion del 19/11/2026, 00:17:59. El area usuaria decidio
              trabajar la dificultad con letra: "Si lo hacemos con letra,
              es F, M o D. Facil, medio o dificil... A nosotros nos
              funciona en los comites con letra".

   DECISION DE MIGRACION (documentada aqui porque NO es reversible sola):
   La escala anterior tenia 5 grados y los jueces ya dictaminaron con
   4 de ellos. Para no reescribir dictamenes ya emitidos -que son dato
   auditable y la bitacora es inmutable- NINGUNA fila se borra ni se
   reasigna:
     - Los grados 2, 3 y 4 pasan a ser F, M y D (activos, valor 1, 2 y 3).
     - Los grados 1 (Muy facil) y 5 (Muy dificil) quedan INACTIVOS y
       marcados "(historico)". Los dictamenes que los usan siguen
       apuntando a ellos y se leen igual que antes.
   La API solo ofrece los activos, asi que ningun dictamen nuevo puede
   usar los historicos.

   Si el area decide despues remapear los historicos a F o D, es un
   script aparte: implica modificar dictamenes ya emitidos y esa es una
   decision del area usuaria, no tecnica.

   Idempotente: se puede ejecutar varias veces.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- 1. Columnas nuevas del catalogo ---------- */

/* Clave de una letra: es lo que el area usa en los comites. */
IF COL_LENGTH('dbo.CatGradoDificultad', 'Clave') IS NULL
    ALTER TABLE dbo.CatGradoDificultad ADD Clave varchar(1) NULL;
GO

/* Sin esta columna no habia forma de retirar un grado del catalogo sin borrarlo
   (y borrarlo es imposible: ReactivoEvaluacion lo referencia). */
IF COL_LENGTH('dbo.CatGradoDificultad', 'Activo') IS NULL
    ALTER TABLE dbo.CatGradoDificultad ADD Activo bit NOT NULL
        CONSTRAINT DF_CatGradoDificultad_Activo DEFAULT (1);
GO

/* ---------- 2. Migracion de los cinco grados ----------
   Un solo UPDATE: UQ_CatGradoDificultad_Valor se verifica al terminar la
   instruccion, no fila por fila, asi que los valores pueden intercambiarse.  */
UPDATE dbo.CatGradoDificultad
SET Clave  = CASE GradoDificultadId WHEN 2 THEN 'F' WHEN 3 THEN 'M' WHEN 4 THEN 'D' ELSE NULL END,
    Nombre = CASE GradoDificultadId
                 WHEN 1 THEN N'Muy fácil (histórico)'
                 WHEN 2 THEN N'Fácil'
                 WHEN 3 THEN N'Medio'
                 WHEN 4 THEN N'Difícil'
                 WHEN 5 THEN N'Muy difícil (histórico)'
                 ELSE Nombre END,
    Valor  = CASE GradoDificultadId WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 4 THEN 3
                                    WHEN 1 THEN 4 WHEN 5 THEN 5 ELSE Valor END,
    Activo = CASE WHEN GradoDificultadId IN (2, 3, 4) THEN 1 ELSE 0 END
WHERE GradoDificultadId BETWEEN 1 AND 5;
GO

/* ---------- 3. Una sola letra activa por clave ---------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_CatGradoDificultad_ClaveActiva')
    CREATE UNIQUE INDEX UX_CatGradoDificultad_ClaveActiva
        ON dbo.CatGradoDificultad (Clave) WHERE Activo = 1 AND Clave IS NOT NULL;
GO

/* Un grado activo debe tener su letra; un historico no la necesita. */
IF OBJECT_ID(N'dbo.CK_CatGradoDificultad_ClaveActiva', N'C') IS NULL
    ALTER TABLE dbo.CatGradoDificultad ADD CONSTRAINT CK_CatGradoDificultad_ClaveActiva
        CHECK (Activo = 0 OR Clave IS NOT NULL);
GO

/* ---------- 4. Comprobacion ---------- */
PRINT '--- Catalogo de dificultad despues de 018 ---';
SELECT GradoDificultadId, Clave, Valor, Nombre, Activo
FROM dbo.CatGradoDificultad
ORDER BY Activo DESC, Valor;

PRINT '--- Dictamenes por grado (ninguno debe haber cambiado) ---';
SELECT g.GradoDificultadId, g.Clave, g.Nombre, g.Activo,
       Dictamenes = (SELECT COUNT(*) FROM dbo.ReactivoEvaluacion e WHERE e.GradoDificultadId = g.GradoDificultadId),
       Propuestas = (SELECT COUNT(*) FROM dbo.Reactivo r WHERE r.GradoDificultadPropuestoId = g.GradoDificultadId)
FROM dbo.CatGradoDificultad g
ORDER BY g.Activo DESC, g.Valor;
GO

GO

/* ===== 019 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 019 - Dimensiones academicas del reactivo (v2.3)
   Origen   : reunion del 19/11/2026.
              00:02:xx  "Todos los reactivos tienen que tener
                         identificado un contenido y un PDA"
              00:01:55  "Es el grado, el nivel de dificultad y la fecha
                         en la que se elabora el reactivo"
              00:12:32  campo formativo; "Espaniol corresponde a
                         lenguajes. Y matematicas y ciencias corresponden
                         a saberes y pensamiento cientifico"
              00:16:04  "Nosotros siempre tomamos el texto. Porque
                         oficialmente en el plano analitico no estan
                         enumerados"  -> el texto oficial es el dato,
                         la clave es solo interna.

   Contenido:
     1) CatGrado            : 3o a 6o de primaria, 1o a 3o de secundaria
     2) CatCampoFormativo   : Lenguajes / Saberes y pensamiento cientifico
     3) CatArea.CampoFormativoId : la disciplina DERIVA su campo formativo,
                              no se captura dos veces (00:12:32)
     4) CatContenido        : contenidos del plan analitico, por grado y
                              disciplina, con su texto oficial completo
     5) CatPda              : PDA de cada contenido, con descriptor breve
     6) dbo.Reactivo        : GradoId, ContenidoId, PdaId (NULL para los
                              reactivos ya capturados; la API los exige
                              solo en los nuevos)
     7) Redefine trg_Reactivo_Bitacora (registra las tres columnas) y
        trg_Reactivo_Reglas (las tres son clasificacion, NO contenido:
        cambiarlas no reinicia el ciclo RN-12)

   DECISION: NO se renombra CatArea a CatDisciplina. CatArea ya cumple
   la funcion de disciplina (contiene Espaniol, Matematicas y Ciencias
   naturales) y renombrarla obligaria a tocar 5 vistas, 3 procedimientos
   y todo el front sin ganar nada funcional. Queda pendiente de que el
   area decida si quiere el renombre.

   Ejecutar DESPUES de 004 (redefine sus triggers) y de 017.
   Idempotente: se puede ejecutar varias veces.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ====================================================================
   1. Catalogo de grados
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatGrado', N'U') IS NULL
CREATE TABLE dbo.CatGrado (
    GradoId int IDENTITY(1,1) NOT NULL,
    Clave   varchar(10)  NOT NULL,            -- P3, P4, P5, P6, S1, S2, S3
    Nombre  nvarchar(60) NOT NULL,
    Nivel   varchar(12)  NOT NULL,            -- PRIMARIA | SECUNDARIA
    Orden   tinyint      NOT NULL,            -- para presentar en orden escolar
    Activo  bit          NOT NULL CONSTRAINT DF_CatGrado_Activo DEFAULT (1),
    CONSTRAINT PK_CatGrado PRIMARY KEY (GradoId),
    CONSTRAINT UQ_CatGrado_Clave UNIQUE (Clave),
    CONSTRAINT CK_CatGrado_Nivel CHECK (Nivel IN ('PRIMARIA', 'SECUNDARIA'))
);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.CatGrado)
INSERT dbo.CatGrado (Clave, Nombre, Nivel, Orden) VALUES
 ('P3', N'3.º de primaria',   'PRIMARIA',   1),
 ('P4', N'4.º de primaria',   'PRIMARIA',   2),
 ('P5', N'5.º de primaria',   'PRIMARIA',   3),
 ('P6', N'6.º de primaria',   'PRIMARIA',   4),
 ('S1', N'1.º de secundaria', 'SECUNDARIA', 5),
 ('S2', N'2.º de secundaria', 'SECUNDARIA', 6),
 ('S3', N'3.º de secundaria', 'SECUNDARIA', 7);
GO

/* ====================================================================
   2. Catalogo de campos formativos
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatCampoFormativo', N'U') IS NULL
CREATE TABLE dbo.CatCampoFormativo (
    CampoFormativoId int IDENTITY(1,1) NOT NULL,
    Clave  varchar(20)   NOT NULL,
    Nombre nvarchar(120) NOT NULL,
    Activo bit           NOT NULL CONSTRAINT DF_CatCampoFormativo_Activo DEFAULT (1),
    CONSTRAINT PK_CatCampoFormativo PRIMARY KEY (CampoFormativoId),
    CONSTRAINT UQ_CatCampoFormativo_Clave UNIQUE (Clave)
);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.CatCampoFormativo)
INSERT dbo.CatCampoFormativo (Clave, Nombre) VALUES
 ('LENG', N'Lenguajes'),
 ('SPC',  N'Saberes y pensamiento científico');
GO

/* ====================================================================
   3. La disciplina deriva su campo formativo
   ==================================================================== */
IF COL_LENGTH('dbo.CatArea', 'CampoFormativoId') IS NULL
    ALTER TABLE dbo.CatArea ADD CampoFormativoId int NULL;
GO

IF OBJECT_ID(N'dbo.FK_CatArea_CampoFormativo', N'F') IS NULL
    ALTER TABLE dbo.CatArea ADD CONSTRAINT FK_CatArea_CampoFormativo
        FOREIGN KEY (CampoFormativoId) REFERENCES dbo.CatCampoFormativo (CampoFormativoId);
GO

/* Las tres disciplinas que nombro el area: "Es espaniol, matematicas o ciencias en el caso de
   secundaria. Es uno solo" (00:12:32). Una instalacion nueva solo trae el area General, que no
   es una disciplina y no tiene campo formativo: sin estas tres no se podria capturar ningun
   reactivo, porque contenido y PDA son obligatorios y dependen de la disciplina.
   Se buscan por CLAVE: si ya existen (aunque con otro nombre) no se duplican ni se renombran. */
INSERT dbo.CatArea (Clave, Nombre)
SELECT d.Clave, d.Nombre
FROM (VALUES ('ESP', N'Español'), ('MATE', N'Matemáticas'), ('CIEN', N'Ciencias')) d (Clave, Nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatArea a WHERE a.Clave = d.Clave);
GO

/* Regla de derivacion del area usuaria (00:12:32). Solo donde aun no se definio:
   un cambio manual del administrador no se pisa. */
UPDATE a
SET CampoFormativoId = c.CampoFormativoId
FROM dbo.CatArea a
JOIN dbo.CatCampoFormativo c
  ON c.Clave = CASE WHEN a.Clave = 'ESP' THEN 'LENG'
                    WHEN a.Clave IN ('MATE', 'CIEN') THEN 'SPC' END
WHERE a.CampoFormativoId IS NULL;
GO

/* ====================================================================
   4. Contenidos del plan analitico
   El texto oficial es el dato que el area usa; la clave es interna.
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatContenido', N'U') IS NULL
CREATE TABLE dbo.CatContenido (
    ContenidoId int IDENTITY(1,1) NOT NULL,
    GradoId     int            NOT NULL,
    AreaId      int            NOT NULL,          -- disciplina
    Clave       varchar(30)    NOT NULL,          -- numeracion interna (el plan analitico no numera)
    Texto       nvarchar(1000) NOT NULL,          -- texto oficial COMPLETO (00:16:04)
    Activo      bit            NOT NULL CONSTRAINT DF_CatContenido_Activo DEFAULT (1),
    /* Excluido de un cuadernillo por la mesa de colegiado (00:16:04). Distinto de Activo:
       un contenido vigente puede quedar fuera de un cuadernillo concreto. */
    Excluido    bit            NOT NULL CONSTRAINT DF_CatContenido_Excluido DEFAULT (0),
    CONSTRAINT PK_CatContenido PRIMARY KEY (ContenidoId),
    CONSTRAINT UQ_CatContenido_Clave UNIQUE (GradoId, AreaId, Clave),
    CONSTRAINT FK_CatContenido_Grado FOREIGN KEY (GradoId) REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT FK_CatContenido_Area  FOREIGN KEY (AreaId)  REFERENCES dbo.CatArea (AreaId)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_CatContenido_GradoArea')
    CREATE INDEX IX_CatContenido_GradoArea ON dbo.CatContenido (GradoId, AreaId) INCLUDE (Texto, Activo, Excluido);
GO

/* ====================================================================
   5. PDA de cada contenido
   ==================================================================== */
IF OBJECT_ID(N'dbo.CatPda', N'U') IS NULL
CREATE TABLE dbo.CatPda (
    PdaId       int IDENTITY(1,1) NOT NULL,
    ContenidoId int            NOT NULL,
    Clave       varchar(30)    NOT NULL,
    Texto       nvarchar(1000) NOT NULL,          -- texto oficial COMPLETO
    /* "que no sea tan grande, que sea muy especifico de lo que queremos
       lograr con ese reactivo" (00:14:17) */
    Descriptor  nvarchar(250)  NULL,
    Activo      bit            NOT NULL CONSTRAINT DF_CatPda_Activo DEFAULT (1),
    Excluido    bit            NOT NULL CONSTRAINT DF_CatPda_Excluido DEFAULT (0),
    CONSTRAINT PK_CatPda PRIMARY KEY (PdaId),
    CONSTRAINT UQ_CatPda_Clave UNIQUE (ContenidoId, Clave),
    CONSTRAINT FK_CatPda_Contenido FOREIGN KEY (ContenidoId) REFERENCES dbo.CatContenido (ContenidoId)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_CatPda_Contenido')
    CREATE INDEX IX_CatPda_Contenido ON dbo.CatPda (ContenidoId) INCLUDE (Texto, Activo, Excluido);
GO

/* ====================================================================
   6. El reactivo queda clasificado
   Las tres columnas admiten NULL para no invalidar los reactivos ya
   capturados. La API las exige al guardar uno nuevo.
   ==================================================================== */
IF COL_LENGTH('dbo.Reactivo', 'GradoId') IS NULL
    ALTER TABLE dbo.Reactivo ADD GradoId int NULL;
GO
IF COL_LENGTH('dbo.Reactivo', 'ContenidoId') IS NULL
    ALTER TABLE dbo.Reactivo ADD ContenidoId int NULL;
GO
IF COL_LENGTH('dbo.Reactivo', 'PdaId') IS NULL
    ALTER TABLE dbo.Reactivo ADD PdaId int NULL;
GO

IF OBJECT_ID(N'dbo.FK_Reactivo_Grado', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Grado
        FOREIGN KEY (GradoId) REFERENCES dbo.CatGrado (GradoId);
GO
IF OBJECT_ID(N'dbo.FK_Reactivo_Contenido', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Contenido
        FOREIGN KEY (ContenidoId) REFERENCES dbo.CatContenido (ContenidoId);
GO
IF OBJECT_ID(N'dbo.FK_Reactivo_Pda', N'F') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Pda
        FOREIGN KEY (PdaId) REFERENCES dbo.CatPda (PdaId);
GO

/* Contenido y PDA van juntos o no van: un PDA suelto no identifica nada (00:02:xx). */
IF OBJECT_ID(N'dbo.CK_Reactivo_ContenidoPda', N'C') IS NULL
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT CK_Reactivo_ContenidoPda
        CHECK ((ContenidoId IS NULL AND PdaId IS NULL) OR (ContenidoId IS NOT NULL AND PdaId IS NOT NULL));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reactivo_Clasificacion')
    CREATE INDEX IX_Reactivo_Clasificacion ON dbo.Reactivo (GradoId, AreaId, ContenidoId, PdaId);
GO

/* ====================================================================
   7. Vista de clasificacion: la base de la tabla de especificaciones
   ==================================================================== */
CREATE OR ALTER VIEW dbo.vw_ReactivoClasificacion
AS
SELECT r.ReactivoId,
       r.Clave,
       r.EstatusReactivoId,
       GradoId          = g.GradoId,
       Grado            = g.Nombre,
       GradoOrden       = g.Orden,
       AreaId           = a.AreaId,
       Disciplina       = a.Nombre,
       CampoFormativoId = cf.CampoFormativoId,
       CampoFormativo   = cf.Nombre,
       ContenidoId      = c.ContenidoId,
       Contenido        = c.Texto,
       PdaId            = p.PdaId,
       Pda              = p.Texto,
       PdaDescriptor    = p.Descriptor,
       DificultadPropuesta       = dp.Clave,
       DificultadPropuestaNombre = dp.Nombre,
       Elaborador       = u.Nombre + N' ' + u.ApellidoPaterno,
       r.FechaCreacion
FROM dbo.Reactivo r
JOIN dbo.CatArea a              ON a.AreaId = r.AreaId
JOIN dbo.Usuario u              ON u.UsuarioId = r.CreadoPorUsuarioId
LEFT JOIN dbo.CatCampoFormativo cf ON cf.CampoFormativoId = a.CampoFormativoId
LEFT JOIN dbo.CatGrado g        ON g.GradoId = r.GradoId
LEFT JOIN dbo.CatContenido c    ON c.ContenidoId = r.ContenidoId
LEFT JOIN dbo.CatPda p          ON p.PdaId = r.PdaId
LEFT JOIN dbo.CatGradoDificultad dp ON dp.GradoDificultadId = r.GradoDificultadPropuestoId;
GO

/* ====================================================================
   8. Bitacora: lo de 017 mas las tres columnas de clasificacion
   ==================================================================== */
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
               iArg   = i.ArgumentacionCifrada, dArg   = d.ArgumentacionCifrada,
               iArgH  = i.ArgumentacionHmac,    dArgH  = d.ArgumentacionHmac,
               iDif   = i.GradoDificultadPropuestoId, dDif = d.GradoDificultadPropuestoId,
               iImgH  = i.ImagenHmac,           dImgH  = d.ImagenHmac,
               iGrado = i.GradoId,              dGrado = d.GradoId,
               iCont  = i.ContenidoId,          dCont  = d.ContenidoId,
               iPda   = i.PdaId,                dPda   = d.PdaId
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
        SELECT Id, Accion, N'ArgumentacionCifrada', CONVERT(nvarchar(max), dArg, 1), CONVERT(nvarchar(max), iArg, 1)
        FROM x WHERE ISNULL(iArgH, 0x) <> ISNULL(dArgH, 0x)
        UNION ALL
        SELECT Id, Accion, N'GradoDificultadPropuestoId', CONVERT(nvarchar(max), dDif), CONVERT(nvarchar(max), iDif)
        FROM x WHERE ISNULL(iDif, 0) <> ISNULL(dDif, 0)
        UNION ALL
        SELECT Id, Accion, N'ImagenHmac', CONVERT(nvarchar(max), dImgH, 1), CONVERT(nvarchar(max), iImgH, 1)
        FROM x WHERE ISNULL(iImgH, 0x) <> ISNULL(dImgH, 0x)
        UNION ALL
        SELECT Id, Accion, N'GradoId', CONVERT(nvarchar(max), dGrado), CONVERT(nvarchar(max), iGrado)
        FROM x WHERE ISNULL(iGrado, -1) <> ISNULL(dGrado, -1)
        UNION ALL
        SELECT Id, Accion, N'ContenidoId', CONVERT(nvarchar(max), dCont), CONVERT(nvarchar(max), iCont)
        FROM x WHERE ISNULL(iCont, -1) <> ISNULL(dCont, -1)
        UNION ALL
        SELECT Id, Accion, N'PdaId', CONVERT(nvarchar(max), dPda), CONVERT(nvarchar(max), iPda)
        FROM x WHERE ISNULL(iPda, -1) <> ISNULL(dPda, -1)
    ) q;
END;
GO

/* ====================================================================
   9. RN-12: que cambio reinicia el ciclo
   Grado, contenido y PDA son CLASIFICACION, no contenido del reactivo:
   corregir una mala clasificacion no debe regresar a Registrado un
   reactivo que el juez ya evaluo. Por eso NO entran aqui, igual que la
   dificultad propuesta en 017. El resto es identico a 017.
   ==================================================================== */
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
       OR ISNULL(i.ArgumentacionHmac, 0x) <> ISNULL(d.ArgumentacionHmac, 0x)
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

/* ====================================================================
   10. Comprobacion
   ==================================================================== */
PRINT '--- Grados ---';
SELECT GradoId, Clave, Nombre, Nivel, Orden FROM dbo.CatGrado ORDER BY Orden;

PRINT '--- Disciplinas y su campo formativo derivado ---';
SELECT a.AreaId, a.Clave, Disciplina = a.Nombre, CampoFormativo = c.Nombre
FROM dbo.CatArea a LEFT JOIN dbo.CatCampoFormativo c ON c.CampoFormativoId = a.CampoFormativoId
ORDER BY a.AreaId;

PRINT '--- Columnas nuevas en Reactivo ---';
SELECT Columna = name, Tipo = TYPE_NAME(user_type_id), AdmiteNulo = is_nullable
FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Reactivo') AND name IN ('GradoId', 'ContenidoId', 'PdaId');

PRINT '--- Contenidos y PDA cargados (0 hasta que se cargue el plan analitico) ---';
SELECT Contenidos = (SELECT COUNT(*) FROM dbo.CatContenido), Pda = (SELECT COUNT(*) FROM dbo.CatPda);
GO

GO

/* ===== 021 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 021 - Diagnostico de pilotaje (psicometricos) (v2.4)
   Origen   : reunion del 19/11/2026, 00:33:43 a 00:37:08, y el archivo
              de ejemplo que envio el area "Diagnostico_Pilotaje RIMA
              2026", una hoja por grado mas la hoja "Alfa de Cronbach".

   COMO ENTRAN LOS DATOS (supuesto vigente): el area calcula los
   psicometricos fuera del sistema y trabaja "todo por Excel". El sistema
   IMPORTA ese resultado tal cual (no recalcula IRT) y le agrega lo que
   hoy cruzan a mano: reactivo, contenido, PDA, elaborador, dificultad
   dictaminada, y el dictamen segun las reglas de la reunion.

   REGLAS VERIFICADAS contra los 52 items completos de 6.o de primaria:
     issues     = numero de columnas x_* marcadas
     x_alfa     = alfa_si_elim > alfa
     x_pbis     = pbis < 0.20
     x_irt_dif  = |irt_dif| > 3
     x_irt_disc = irt_disc < 0.5   (deducido: marcados <= 0.411, no
                                     marcados >= 0.557)
     x_dif      = nunca se activa en el ejemplo; se importa tal cual.
   Por eso Issues tiene un CHECK: debe ser la suma de las marcas.

   REGLAS DE DICTAMEN (parametros PSICO_* en dbo.Parametro, editables):
     Issues 0 Conservar | 1-2 Revisar | >= PSICO_ISSUES_DESCARTAR Descartar
     Media de aciertos >= PSICO_MEDIA_ALTA (0.90) Descartar   [reunion]
     Media de aciertos <= PSICO_MEDIA_BAJA (0.20) Revisar     [SUPUESTO]
     Dictamen final = el mas severo de los dos.
       Caso real: ESP_10 de 6.o primaria tiene 0 issues y 93.2 % de
       aciertos -> Descartar. Es el ejemplo "93,23" de la reunion.
     Alfa por grado < PSICO_ALFA_MINIMO (0.70) Analisis mas profundo,
       >= PSICO_ALFA_INDICADO (0.80) Indicado, en medio Aceptable.
     Dificultad empirica: media >= PSICO_DIF_F_MIN (0.70) F,
       <= PSICO_DIF_D_MAX (0.40) D, en medio M                [SUPUESTO]

   LIGA CON LOS REACTIVOS: el "item" del archivo (p. ej. MAT_21) es la
   POSICION en el cuadernillo de pilotaje del grado, no la clave del
   reactivo. DiagnosticoCuadernillo dice que evaluacion (dbo.Examen) fue
   el cuadernillo de cada grado; el item N es el reactivo con Orden = N
   en esa evaluacion. Sin esa liga el diagnostico se descarga igual, con
   las columnas del reactivo vacias.

   Ejecutar DESPUES de 019. Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ====================================================================
   1. Parametros de las reglas
   ==================================================================== */
INSERT dbo.Parametro (Clave, Valor, Descripcion)
SELECT p.Clave, p.Valor, p.Descripcion
FROM (VALUES
 ('PSICO_ISSUES_DESCARTAR', N'3',    N'Issues a partir de los cuales se descarta el item (1 a este valor menos 1: revisar). Reunion 19/11/2026'),
 ('PSICO_MEDIA_ALTA',       N'0.90', N'Media de aciertos igual o mayor: se descarta ("casi regalaste la pregunta"). Reunion 19/11/2026'),
 ('PSICO_MEDIA_BAJA',       N'0.20', N'Media de aciertos igual o menor: revision obligatoria. SUPUESTO: el area no dio el numero'),
 ('PSICO_ALFA_MINIMO',      N'0.70', N'Alfa de Cronbach por grado menor: analisis mas profundo. Reunion 19/11/2026'),
 ('PSICO_ALFA_INDICADO',    N'0.80', N'Alfa de Cronbach por grado igual o mayor: indicado. Reunion 19/11/2026'),
 ('PSICO_DIF_F_MIN',        N'0.70', N'Media de aciertos igual o mayor: dificultad empirica F. SUPUESTO'),
 ('PSICO_DIF_D_MAX',        N'0.40', N'Media de aciertos igual o menor: dificultad empirica D. SUPUESTO')
) p (Clave, Valor, Descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Parametro x WHERE x.Clave = p.Clave);
GO

/* ====================================================================
   2. Un diagnostico = una carga del archivo de un pilotaje
   ==================================================================== */
IF OBJECT_ID(N'dbo.DiagnosticoPilotaje', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoPilotaje (
    DiagnosticoId       int IDENTITY(1,1) NOT NULL,
    Nombre              nvarchar(150) NOT NULL,
    Ciclo               nvarchar(20)  NOT NULL,          -- p. ej. 2026
    Origen              nvarchar(260) NULL,              -- archivo del que se cargo
    FechaCarga          datetime2(0)  NOT NULL CONSTRAINT DF_Diagnostico_Fecha DEFAULT (SYSDATETIME()),
    CargadoPorUsuarioId int           NULL,
    CONSTRAINT PK_DiagnosticoPilotaje PRIMARY KEY (DiagnosticoId),
    CONSTRAINT UQ_DiagnosticoPilotaje_Nombre UNIQUE (Nombre),
    CONSTRAINT FK_Diagnostico_Usuario FOREIGN KEY (CargadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
);
GO

/* Alfa de Cronbach por grado (hoja "Alfa de Cronbach"). */
IF OBJECT_ID(N'dbo.DiagnosticoAlfaGrado', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoAlfaGrado (
    DiagnosticoId int          NOT NULL,
    GradoId       int          NOT NULL,
    Alfa          decimal(9,6) NOT NULL,
    NElementos    smallint     NOT NULL,
    CONSTRAINT PK_DiagnosticoAlfaGrado PRIMARY KEY (DiagnosticoId, GradoId),
    CONSTRAINT FK_DiagAlfa_Diagnostico FOREIGN KEY (DiagnosticoId) REFERENCES dbo.DiagnosticoPilotaje (DiagnosticoId),
    CONSTRAINT FK_DiagAlfa_Grado       FOREIGN KEY (GradoId)       REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT CK_DiagAlfa_Rango CHECK (Alfa <= 1 AND NElementos > 0)
);
GO

/* Que evaluacion fue el cuadernillo de pilotaje de cada grado. */
IF OBJECT_ID(N'dbo.DiagnosticoCuadernillo', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoCuadernillo (
    DiagnosticoId int NOT NULL,
    GradoId       int NOT NULL,
    ExamenId      int NOT NULL,
    CONSTRAINT PK_DiagnosticoCuadernillo PRIMARY KEY (DiagnosticoId, GradoId),
    CONSTRAINT FK_DiagCuad_Diagnostico FOREIGN KEY (DiagnosticoId) REFERENCES dbo.DiagnosticoPilotaje (DiagnosticoId),
    CONSTRAINT FK_DiagCuad_Grado       FOREIGN KEY (GradoId)       REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT FK_DiagCuad_Examen      FOREIGN KEY (ExamenId)      REFERENCES dbo.Examen (ExamenId)
);
GO

/* Un renglon por item, con las mismas columnas del archivo del area. */
IF OBJECT_ID(N'dbo.DiagnosticoItem', N'U') IS NULL
CREATE TABLE dbo.DiagnosticoItem (
    DiagnosticoItemId int IDENTITY(1,1) NOT NULL,
    DiagnosticoId     int         NOT NULL,
    GradoId           int         NOT NULL,
    AreaId            int         NOT NULL,          -- asignatura (CIE, ESP, MAT)
    Item              varchar(20) NOT NULL,          -- tal como viene: MAT_21
    NumeroItem        smallint    NOT NULL,          -- posicion en el cuadernillo: 21
    IrtDif            float       NULL,
    IrtDisc           float       NULL,
    N                 int         NULL,
    MediaAciertos     float       NULL,
    DsAciertos        float       NULL,
    Pbis              float       NULL,
    PbisSiElim        float       NULL,
    AlfaSiElim        float       NULL,
    AlfaAsignatura    float       NULL,              -- columna "alfa": por grado y asignatura
    XIrtDisc          bit         NOT NULL CONSTRAINT DF_DiagItem_XIrtDisc DEFAULT (0),
    XIrtDif           bit         NOT NULL CONSTRAINT DF_DiagItem_XIrtDif  DEFAULT (0),
    XPbis             bit         NOT NULL CONSTRAINT DF_DiagItem_XPbis    DEFAULT (0),
    XDif              bit         NOT NULL CONSTRAINT DF_DiagItem_XDif     DEFAULT (0),
    XAlfa             bit         NOT NULL CONSTRAINT DF_DiagItem_XAlfa    DEFAULT (0),
    Issues            tinyint     NOT NULL,
    CONSTRAINT PK_DiagnosticoItem PRIMARY KEY (DiagnosticoItemId),
    CONSTRAINT UQ_DiagnosticoItem UNIQUE (DiagnosticoId, GradoId, Item),
    CONSTRAINT FK_DiagItem_Diagnostico FOREIGN KEY (DiagnosticoId) REFERENCES dbo.DiagnosticoPilotaje (DiagnosticoId),
    CONSTRAINT FK_DiagItem_Grado       FOREIGN KEY (GradoId)       REFERENCES dbo.CatGrado (GradoId),
    CONSTRAINT FK_DiagItem_Area        FOREIGN KEY (AreaId)        REFERENCES dbo.CatArea (AreaId),
    /* Verificado en el archivo del area: issues es la suma de las cinco marcas. */
    CONSTRAINT CK_DiagItem_Issues CHECK (Issues = CAST(XIrtDisc AS tinyint) + CAST(XIrtDif AS tinyint)
                                                + CAST(XPbis AS tinyint) + CAST(XDif AS tinyint) + CAST(XAlfa AS tinyint)),
    CONSTRAINT CK_DiagItem_Media CHECK (MediaAciertos IS NULL OR MediaAciertos BETWEEN 0 AND 1)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_DiagnosticoItem_Grado' AND object_id = OBJECT_ID(N'dbo.DiagnosticoItem'))
    CREATE INDEX IX_DiagnosticoItem_Grado ON dbo.DiagnosticoItem (DiagnosticoId, GradoId, NumeroItem);
GO

/* ====================================================================
   3. Vista del diagnostico ya "llenado": item + reactivo + dictamen
   ==================================================================== */
CREATE OR ALTER VIEW dbo.vw_DiagnosticoItem
AS
WITH p AS (
    SELECT IssuesDescartar = ISNULL(TRY_CONVERT(int,          MAX(CASE WHEN Clave = 'PSICO_ISSUES_DESCARTAR' THEN Valor END)), 3),
           MediaAlta       = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_MEDIA_ALTA'       THEN Valor END)), 0.90),
           MediaBaja       = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_MEDIA_BAJA'       THEN Valor END)), 0.20),
           DifFMin         = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_DIF_F_MIN'        THEN Valor END)), 0.70),
           DifDMax         = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_DIF_D_MAX'        THEN Valor END)), 0.40)
    FROM dbo.Parametro
    WHERE Clave LIKE 'PSICO[_]%'
), base AS (
    SELECT d.*,
           GradoClave = g.Clave, Grado = g.Nombre, GradoOrden = g.Orden,
           AsignaturaClave = a.Clave, Asignatura = a.Nombre,
           r.ReactivoId, ReactivoClave = r.Clave,
           rc.Contenido, rc.Pda, rc.Elaborador,
           DificultadPropuesta = rc.DificultadPropuesta,
           DificultadJuez = dj.Clave,
           DictamenIssues = CASE WHEN d.Issues >= p.IssuesDescartar THEN 'Descartar'
                                 WHEN d.Issues >= 1 THEN 'Revisar' ELSE 'Conservar' END,
           DictamenMedia  = CASE WHEN d.MediaAciertos >= p.MediaAlta THEN 'Descartar'
                                 WHEN d.MediaAciertos <= p.MediaBaja THEN 'Revisar' ELSE 'Sin observación' END,
           DificultadEmpirica = CASE WHEN d.MediaAciertos IS NULL THEN NULL
                                     WHEN d.MediaAciertos >= p.DifFMin THEN 'F'
                                     WHEN d.MediaAciertos <= p.DifDMax THEN 'D' ELSE 'M' END
    FROM dbo.DiagnosticoItem d
    CROSS JOIN p
    JOIN dbo.CatGrado g ON g.GradoId = d.GradoId
    JOIN dbo.CatArea  a ON a.AreaId  = d.AreaId
    LEFT JOIN dbo.DiagnosticoCuadernillo dc ON dc.DiagnosticoId = d.DiagnosticoId AND dc.GradoId = d.GradoId
    LEFT JOIN dbo.ExamenReactivo er         ON er.ExamenId = dc.ExamenId AND er.Orden = d.NumeroItem
    LEFT JOIN dbo.Reactivo r                ON r.ReactivoId = er.ReactivoId
    LEFT JOIN dbo.vw_ReactivoClasificacion rc ON rc.ReactivoId = r.ReactivoId
    /* Dificultad dictaminada: la que mas eligieron los jueces en el ciclo vigente. */
    OUTER APPLY (
        SELECT TOP (1) gd.Clave
        FROM dbo.ReactivoAsignacion s
        JOIN dbo.ReactivoEvaluacion e   ON e.AsignacionId = s.AsignacionId
        JOIN dbo.CatGradoDificultad gd  ON gd.GradoDificultadId = e.GradoDificultadId
        WHERE s.ReactivoId = r.ReactivoId AND s.Ciclo = r.CicloActual AND s.EstatusAsignacionId = 3
        GROUP BY gd.Clave, gd.Valor
        ORDER BY COUNT(*) DESC, gd.Valor
    ) dj
)
SELECT base.*,
       DictamenFinal = CASE WHEN 'Descartar' IN (DictamenIssues, DictamenMedia) THEN 'Descartar'
                            WHEN 'Revisar'   IN (DictamenIssues, DictamenMedia) THEN 'Revisar'
                            ELSE 'Conservar' END,
       CoincideDificultad = CASE WHEN DificultadJuez IS NULL OR DificultadEmpirica IS NULL THEN NULL
                                 WHEN DificultadJuez = DificultadEmpirica THEN 'Sí' ELSE 'No' END
FROM base;
GO

CREATE OR ALTER VIEW dbo.vw_DiagnosticoAlfa
AS
WITH p AS (
    SELECT AlfaMinimo   = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_ALFA_MINIMO'   THEN Valor END)), 0.70),
           AlfaIndicado = ISNULL(TRY_CONVERT(decimal(9,4), MAX(CASE WHEN Clave = 'PSICO_ALFA_INDICADO' THEN Valor END)), 0.80)
    FROM dbo.Parametro
    WHERE Clave LIKE 'PSICO[_]%'
)
SELECT x.DiagnosticoId, x.GradoId, GradoClave = g.Clave, Grado = g.Nombre, GradoOrden = g.Orden,
       x.Alfa, x.NElementos,
       Interpretacion = CASE WHEN x.Alfa < p.AlfaMinimo THEN 'Análisis más profundo'
                             WHEN x.Alfa >= p.AlfaIndicado THEN 'Indicado' ELSE 'Aceptable' END,
       ItemsCargados = (SELECT COUNT(*) FROM dbo.DiagnosticoItem i WHERE i.DiagnosticoId = x.DiagnosticoId AND i.GradoId = x.GradoId)
FROM dbo.DiagnosticoAlfaGrado x
CROSS JOIN p
JOIN dbo.CatGrado g ON g.GradoId = x.GradoId;
GO

PRINT '--- Parametros de las reglas ---';
SELECT Clave, Valor FROM dbo.Parametro WHERE Clave LIKE 'PSICO[_]%' ORDER BY Clave;
GO

GO

/* ===== 023 ===== */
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
USE ReactivosRIMA;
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

/* ===== 024 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 024 - Asistente de IA en el alta de reactivos (v2.6)
   Origen   : decision del area usuaria del 09/12/2026. La IA (Azure
              OpenAI) sugiere enunciado, argumentacion y respuestas a
              partir del plan analitico; el docente acepta, edita o
              descarta cada sugerencia.
   Contenido:
     Parametros en dbo.Parametro (los cambia el ADMIN en
     Administracion > Asistente IA, sin reiniciar el sitio):
       IA_HABILITADA     1 = encendido, 0 = apagado
       IA_LIMITE_DIARIO  sugerencias por usuario al dia (50)
   La conexion con Azure OpenAI (endpoint, despliegue y nombre del
   secreto con la llave) va en appsettings / web.config, seccion "IA".
   Bitacora (sin tablas nuevas):
       Accion IA_SUGERENCIA : cada sugerencia pedida (sin el texto).
       Accion IA_RESULTADO  : al guardar, que piezas se aceptaron,
                              editaron o descartaron.
       Accion CONFIG_IA     : cambios de estos parametros.
   Idempotente: no pisa valores que el ADMIN ya haya cambiado.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

INSERT dbo.Parametro (Clave, Valor, Descripcion)
SELECT p.Clave, p.Valor, p.Descripcion
FROM (VALUES
    ('IA_HABILITADA',    N'1',  N'Asistente de IA en el alta de reactivos (1 = encendido, 0 = apagado)'),
    ('IA_LIMITE_DIARIO', N'50', N'Sugerencias de IA por usuario al día')
) AS p (Clave, Valor, Descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Parametro x WHERE x.Clave = p.Clave);
GO

PRINT '--- Parametros del asistente de IA ---';
SELECT Clave, Valor, Descripcion FROM dbo.Parametro WHERE Clave LIKE 'IA[_]%' ORDER BY Clave;
GO

/* ===== 025 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 025 - Linaje de reactivos y revision con IA para jueces (v2.7)
   Origen   : decision del area usuaria del 10/12/2026.
              "El linaje como en el ejemplo, con versiones completas,
               variantes y eventos". Lo ven el ADMIN y el capturista
              duenio del reactivo; el juez no (no debe saber quien lo
              escribio).
   Contenido:
     1) dbo.Reactivo.ReactivoOrigenId : de que reactivo es variante
        (boton "Crear variante"). Nulo en los reactivos originales.
     2) dbo.ReactivoVersion : copia completa del contenido cada vez que
        cambia (alta, edicion del capturista o ADMIN, cambio del juez).
        El contenido va CIFRADO con la llave de datos del propio
        reactivo (campo 6 = ReactivoVersion en la API); la rotacion de
        llaves no la toca porque la llave de datos no cambia, solo se
        reenvuelve. Solo insercion: es constancia, como la bitacora.
        Resumen guarda NOMBRES de campos cambiados, nunca contenido.
     3) Parametro IA_JUEZ_HABILITADA (0 por omision): revision del
        reactivo con IA para el juez. ENVIA EL CONTENIDO DEL REACTIVO a
        Azure OpenAI, a diferencia del alta (solo textos del catalogo,
        decision del 09/12/2026). Encenderlo requiere autorizacion del
        area; el ADMIN lo cambia en Administracion > Asistente IA.
   Los reactivos capturados antes de este script no tienen versiones:
   la API guarda su estado actual como version "INICIAL" la primera vez
   que se modifican.
   Idempotente.
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* 1) Origen de las variantes */
IF COL_LENGTH(N'dbo.Reactivo', N'ReactivoOrigenId') IS NULL
    ALTER TABLE dbo.Reactivo ADD ReactivoOrigenId int NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_Reactivo_Origen')
    ALTER TABLE dbo.Reactivo ADD CONSTRAINT FK_Reactivo_Origen
        FOREIGN KEY (ReactivoOrigenId) REFERENCES dbo.Reactivo (ReactivoId);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reactivo_Origen' AND object_id = OBJECT_ID(N'dbo.Reactivo'))
    CREATE INDEX IX_Reactivo_Origen ON dbo.Reactivo (ReactivoOrigenId) WHERE ReactivoOrigenId IS NOT NULL;
GO

/* 2) Versiones completas del contenido */
IF OBJECT_ID(N'dbo.ReactivoVersion', N'U') IS NULL
CREATE TABLE dbo.ReactivoVersion (
    VersionId         int IDENTITY(1,1) NOT NULL,
    ReactivoId        int            NOT NULL,
    NumeroVersion     smallint       NOT NULL,
    Ciclo             smallint       NOT NULL,
    Motivo            varchar(10)    NOT NULL,
    Resumen           nvarchar(400)  NULL,
    ContenidoCifrado  varbinary(max) NOT NULL,
    ContenidoHmac     binary(32)     NOT NULL,
    UsuarioId         int            NOT NULL,
    FechaVersion      datetime2(0)   NOT NULL CONSTRAINT DF_ReactivoVersion_Fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ReactivoVersion PRIMARY KEY (VersionId),
    CONSTRAINT UQ_ReactivoVersion_Numero UNIQUE (ReactivoId, NumeroVersion),
    CONSTRAINT FK_ReactivoVersion_Reactivo FOREIGN KEY (ReactivoId) REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_ReactivoVersion_Usuario  FOREIGN KEY (UsuarioId)  REFERENCES dbo.Usuario (UsuarioId),
    /* ALTA: primera version. VARIANTE: alta como variante de otro reactivo.
       EDICION: capturista o ADMIN. JUEZ: cambio del juez al evaluar.
       INICIAL: estado de un reactivo anterior a este script. */
    CONSTRAINT CK_ReactivoVersion_Motivo CHECK (Motivo IN ('ALTA', 'VARIANTE', 'EDICION', 'JUEZ', 'INICIAL'))
);
GO

/* La version es constancia: no se modifica ni se borra. */
CREATE OR ALTER TRIGGER dbo.trg_ReactivoVersion_SoloInsercion
ON dbo.ReactivoVersion
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 51025, N'Las versiones de un reactivo no se pueden modificar ni borrar.', 1;
END;
GO

/* 3) Revision con IA para el juez: apagada hasta que el area la autorice */
INSERT dbo.Parametro (Clave, Valor, Descripcion)
SELECT N'IA_JUEZ_HABILITADA', N'0',
       N'Revision de reactivos con IA para el juez (1 = encendido). Envia el contenido del reactivo a Azure OpenAI.'
WHERE NOT EXISTS (SELECT 1 FROM dbo.Parametro WHERE Clave = N'IA_JUEZ_HABILITADA');
GO

PRINT '--- Linaje de reactivos ---';
SELECT ConOrigen = (SELECT COUNT(*) FROM dbo.Reactivo WHERE ReactivoOrigenId IS NOT NULL),
       Versiones = (SELECT COUNT(*) FROM dbo.ReactivoVersion),
       IaJuez    = (SELECT Valor FROM dbo.Parametro WHERE Clave = N'IA_JUEZ_HABILITADA');
GO

/* ===== 026 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 026 - Revision par, estatus nuevos y etapas de la evaluacion (v2.8)
   Origen   : cambios del area usuaria del 11/12/2026.
     - Roles: el Capturista pasa a ser "Elaborador de reactivos y revisor
       par". El ADMIN elige por usuario: los dos (CAPT), solo Elaborador
       (ELAB) o solo Revisor par (REVPAR). El ADMIN se llama
       "Administrador general" (mismos permisos).
     - Revision par: el ADMIN asigna el reactivo a un revisor par que NO
       es su autor (y no ve quien es). El revisor aprueba (Revisado) o lo
       devuelve con observaciones (sigue Registrado); no edita.
     - Estatus del reactivo: Registrado -> Revisado -> Piloteado ->
       En jueceo -> Validado / No validado (+ Inactivo para bajas).
       Validado o No validado lo decide el ADMIN despues del jueceo.
       Migracion: En evaluacion pasa a En jueceo y Evaluado a Validado
       (mismos ids 2 y 3; solo cambian clave y nombre).
     - La puntuacion del juez deja de ser obligatoria (se conservan las
       ya capturadas, solo como consulta).
     - Etapas de la evaluacion (la misma evaluacion avanza; la avanza el
       ADMIN): Ensamble 0 (cuadernillo de pilotaje, reactivos Revisados)
       -> Pilotaje -> Jueceo (el juez puede editar el reactivo) ->
       Ensamble 1 (cuadernillo final, solo Validados).
       Las evaluaciones que ya existen quedan en Ensamble 1: sus reactivos
       ya estaban evaluados.
   Errores nuevos: 50044 (transicion no permitida, 409),
                   50045 (regla de negocio, 422).
   Redefine objetos de 004, 005, 007, 011, 015 y 019: ejecutelo despues.
   Idempotente.
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* =====================================================================
   1) Roles
   ===================================================================== */
UPDATE dbo.Rol SET Nombre = N'Administrador general' WHERE Clave = 'ADMIN';
-- Repara el nombre si un script anterior se aplicó sin -f 65001 (la Ñ quedaba mal leída).
UPDATE dbo.Rol SET Nombre = N'Diseñador de instrumentos de evaluacion' WHERE Clave = N'DISEÑADOR';
UPDATE dbo.Rol SET Nombre = N'Elaborador de reactivos y revisor par',
                   Descripcion = N'Elabora reactivos y revisa como par los reactivos de otros elaboradores'
WHERE Clave = 'CAPT';
IF NOT EXISTS (SELECT 1 FROM dbo.Rol WHERE Clave = 'ELAB')
    INSERT dbo.Rol (Clave, Nombre, Descripcion)
    VALUES ('ELAB', N'Elaborador de reactivos', N'Elabora reactivos y sus respuestas');
IF NOT EXISTS (SELECT 1 FROM dbo.Rol WHERE Clave = 'REVPAR')
    INSERT dbo.Rol (Clave, Nombre, Descripcion)
    VALUES ('REVPAR', N'Revisor par', N'Revisa los reactivos de otros elaboradores');
GO

/* Funciones de elaborador y de revisor par: CAPT tiene las dos. */
CREATE OR ALTER FUNCTION dbo.fn_EsElaborador (@UsuarioId int)
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN dbo.fn_UsuarioTieneRol(@UsuarioId, 'CAPT') = 1
                  OR dbo.fn_UsuarioTieneRol(@UsuarioId, 'ELAB') = 1 THEN 1 ELSE 0 END;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_EsRevisorPar (@UsuarioId int)
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN dbo.fn_UsuarioTieneRol(@UsuarioId, 'CAPT') = 1
                  OR dbo.fn_UsuarioTieneRol(@UsuarioId, 'REVPAR') = 1 THEN 1 ELSE 0 END;
END;
GO

/* =====================================================================
   2) Estatus del reactivo
   ===================================================================== */
UPDATE dbo.CatEstatusReactivo SET Clave = 'EN_JUECEO', Nombre = N'En jueceo' WHERE EstatusReactivoId = 2;
UPDATE dbo.CatEstatusReactivo SET Clave = 'VALIDADO',  Nombre = N'Validado'  WHERE EstatusReactivoId = 3;
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo WHERE EstatusReactivoId = 5)
    INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES (5, 'REVISADO', N'Revisado');
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo WHERE EstatusReactivoId = 6)
    INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES (6, 'PILOTEADO', N'Piloteado');
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusReactivo WHERE EstatusReactivoId = 7)
    INSERT dbo.CatEstatusReactivo (EstatusReactivoId, Clave, Nombre) VALUES (7, 'NO_VALIDADO', N'No validado');
GO

/* =====================================================================
   3) Etapas de la evaluacion
   ===================================================================== */
IF OBJECT_ID(N'dbo.CatEtapaExamen', N'U') IS NULL
CREATE TABLE dbo.CatEtapaExamen (
    EtapaExamenId tinyint      NOT NULL,
    Clave         varchar(20)  NOT NULL,
    Nombre        nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEtapaExamen PRIMARY KEY (EtapaExamenId),
    CONSTRAINT UQ_CatEtapaExamen_Clave UNIQUE (Clave)
);
GO
IF NOT EXISTS (SELECT 1 FROM dbo.CatEtapaExamen)
INSERT dbo.CatEtapaExamen (EtapaExamenId, Clave, Nombre) VALUES
 (0, 'ENSAMBLE_0', N'Ensamble 0'),
 (1, 'PILOTAJE',   N'Pilotaje'),
 (2, 'JUECEO',     N'Jueceo'),
 (3, 'ENSAMBLE_1', N'Ensamble 1');
GO

IF COL_LENGTH(N'dbo.Examen', N'EtapaExamenId') IS NULL
BEGIN
    ALTER TABLE dbo.Examen ADD EtapaExamenId tinyint NOT NULL
        CONSTRAINT DF_Examen_Etapa DEFAULT (0)
        CONSTRAINT FK_Examen_Etapa REFERENCES dbo.CatEtapaExamen (EtapaExamenId);
    -- Las evaluaciones anteriores se armaron con reactivos ya evaluados: quedan en el cuadernillo final.
    EXEC (N'UPDATE dbo.Examen SET EtapaExamenId = 3;');
END;
GO

/* =====================================================================
   4) Revision par
   ===================================================================== */
IF OBJECT_ID(N'dbo.CatEstatusRevisionPar', N'U') IS NULL
CREATE TABLE dbo.CatEstatusRevisionPar (
    EstatusRevisionParId tinyint      NOT NULL,
    Clave                varchar(20)  NOT NULL,
    Nombre               nvarchar(60) NOT NULL,
    CONSTRAINT PK_CatEstatusRevisionPar PRIMARY KEY (EstatusRevisionParId),
    CONSTRAINT UQ_CatEstatusRevisionPar_Clave UNIQUE (Clave)
);
GO
IF NOT EXISTS (SELECT 1 FROM dbo.CatEstatusRevisionPar)
INSERT dbo.CatEstatusRevisionPar (EstatusRevisionParId, Clave, Nombre) VALUES
 (1, 'ASIGNADA',  N'Asignada'),
 (2, 'APROBADA',  N'Aprobada'),
 (3, 'DEVUELTA',  N'Devuelta con observaciones'),
 (4, 'CANCELADA', N'Cancelada');
GO

/* Las observaciones van en claro, igual que la observacion del juez: son
   comentarios de trabajo, no contenido del reactivo. */
IF OBJECT_ID(N'dbo.RevisionPar', N'U') IS NULL
CREATE TABLE dbo.RevisionPar (
    RevisionParId        int IDENTITY(1,1) NOT NULL,
    ReactivoId           int            NOT NULL,
    RevisorUsuarioId     int            NOT NULL,
    AsignadoPorUsuarioId int            NOT NULL,
    Ciclo                smallint       NOT NULL,
    EstatusRevisionParId tinyint        NOT NULL CONSTRAINT DF_RevisionPar_Estatus DEFAULT (1),
    FechaAsignacion      datetime2(0)   NOT NULL CONSTRAINT DF_RevisionPar_Fecha DEFAULT (SYSDATETIME()),
    FechaLimite          date           NULL,
    FechaConclusion      datetime2(0)   NULL,
    Observaciones        nvarchar(2000) NULL,
    CONSTRAINT PK_RevisionPar PRIMARY KEY (RevisionParId),
    CONSTRAINT FK_RevisionPar_Reactivo FOREIGN KEY (ReactivoId)           REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_RevisionPar_Revisor  FOREIGN KEY (RevisorUsuarioId)     REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_RevisionPar_Admin    FOREIGN KEY (AsignadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_RevisionPar_Estatus  FOREIGN KEY (EstatusRevisionParId) REFERENCES dbo.CatEstatusRevisionPar (EstatusRevisionParId),
    CONSTRAINT CK_RevisionPar_Conclusion CHECK (EstatusRevisionParId IN (1, 4) OR FechaConclusion IS NOT NULL),
    CONSTRAINT CK_RevisionPar_Devuelta CHECK (EstatusRevisionParId <> 3 OR Observaciones IS NOT NULL)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RevisionPar_Revisor')
    CREATE INDEX IX_RevisionPar_Revisor ON dbo.RevisionPar (RevisorUsuarioId, EstatusRevisionParId);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RevisionPar_Reactivo')
    CREATE INDEX IX_RevisionPar_Reactivo ON dbo.RevisionPar (ReactivoId, Ciclo);
-- Una sola revision pendiente por reactivo.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_RevisionPar_Pendiente')
    CREATE UNIQUE INDEX UX_RevisionPar_Pendiente ON dbo.RevisionPar (ReactivoId) WHERE EstatusRevisionParId = 1;
GO

/* El revisor nunca es el autor y debe tener la funcion de revisor par. */
CREATE OR ALTER TRIGGER dbo.trg_RevisionPar_Reglas
ON dbo.RevisionPar AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted d LEFT JOIN inserted i ON i.RevisionParId = d.RevisionParId
               WHERE i.RevisionParId IS NULL)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50044, N'Las revisiones par no se eliminan.', 1;
    END;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               WHERE r.CreadoPorUsuarioId = i.RevisorUsuarioId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50045, N'El revisor par no puede revisar sus propios reactivos.', 1;
    END;
    IF EXISTS (SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
               WHERE d.RevisionParId IS NULL AND dbo.fn_EsRevisorPar(i.RevisorUsuarioId) = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50045, N'El usuario no es un revisor par activo.', 1;
    END;
    -- Una revision concluida o cancelada no se reabre.
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.RevisionParId = i.RevisionParId
               WHERE d.EstatusRevisionParId <> 1 AND i.EstatusRevisionParId <> d.EstatusRevisionParId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50044, N'La revision par ya fue concluida o cancelada.', 1;
    END;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_RevisionPar_Bitacora
ON dbo.RevisionPar AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = i.RevisionParId, i.ReactivoId,
               Accion = CASE WHEN d.RevisionParId IS NULL THEN 'ASIGNACION' ELSE 'ESTATUS' END,
               iRev = i.RevisorUsuarioId, dRev = d.RevisorUsuarioId,
               iEst = i.EstatusRevisionParId, dEst = d.EstatusRevisionParId,
               iObs = i.Observaciones, dObs = d.Observaciones
        FROM inserted i
        LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
    )
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'RevisionPar', Id, ReactivoId, Accion, Campo, Ant, Nuevo
    FROM (
        SELECT Id, ReactivoId, Accion, N'RevisorUsuarioId' AS Campo, CONVERT(nvarchar(max), dRev) AS Ant, CONVERT(nvarchar(max), iRev) AS Nuevo
        FROM x WHERE ISNULL(iRev, -1) <> ISNULL(dRev, -1)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'EstatusRevisionParId', CONVERT(nvarchar(max), dEst), CONVERT(nvarchar(max), iEst)
        FROM x WHERE ISNULL(iEst, 0) <> ISNULL(dEst, 0)
        UNION ALL
        SELECT Id, ReactivoId, Accion, N'Observaciones', dObs, iObs
        FROM x WHERE ISNULL(iObs, N'') <> ISNULL(dObs, N'')
    ) q;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_AsignarRevisionPar
    @ReactivoId       int,
    @RevisorUsuarioId int,
    @AdminUsuarioId   int,
    @FechaLimite      date = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general asigna revisiones par.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint, @autor int;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual, @autor = CreadoPorUsuarioId
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est <> 1 THROW 50044, N'Solo se envian a revision par reactivos Registrados.', 1;
        IF @autor = @RevisorUsuarioId THROW 50045, N'El revisor par no puede revisar sus propios reactivos.', 1;
        IF dbo.fn_EsRevisorPar(@RevisorUsuarioId) = 0 THROW 50045, N'El usuario no es un revisor par activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para revisarse.', 1;
        IF EXISTS (SELECT 1 FROM dbo.RevisionPar WHERE ReactivoId = @ReactivoId AND EstatusRevisionParId = 1)
            THROW 50044, N'El reactivo ya tiene una revision par pendiente.', 1;

        INSERT dbo.RevisionPar (ReactivoId, RevisorUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite)
        VALUES (@ReactivoId, @RevisorUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite);
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* El revisor aprueba (el reactivo pasa a Revisado) o devuelve con observaciones (sigue Registrado). */
CREATE OR ALTER PROCEDURE dbo.usp_ConcluirRevisionPar
    @RevisionParId    int,
    @RevisorUsuarioId int,
    @Aprobada         bit,
    @Observaciones    nvarchar(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @RevisorUsuarioId;
    SET @Observaciones = NULLIF(LTRIM(RTRIM(@Observaciones)), N'');

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @rev int, @est tinyint, @reactivo int;
        SELECT @rev = RevisorUsuarioId, @est = EstatusRevisionParId, @reactivo = ReactivoId
        FROM dbo.RevisionPar WITH (UPDLOCK) WHERE RevisionParId = @RevisionParId;

        IF @rev IS NULL OR @rev <> @RevisorUsuarioId THROW 50002, N'La revision par no le pertenece.', 1;
        IF @est <> 1 THROW 50044, N'La revision par ya fue concluida o cancelada.', 1;
        IF @Aprobada = 0 AND @Observaciones IS NULL
            THROW 50045, N'Para devolver el reactivo escriba las observaciones para el elaborador.', 1;
        IF (SELECT EstatusReactivoId FROM dbo.Reactivo WITH (UPDLOCK) WHERE ReactivoId = @reactivo) <> 1
            THROW 50044, N'El reactivo ya no esta Registrado.', 1;

        UPDATE dbo.RevisionPar
        SET EstatusRevisionParId = CASE WHEN @Aprobada = 1 THEN 2 ELSE 3 END,
            Observaciones = @Observaciones, FechaConclusion = SYSDATETIME()
        WHERE RevisionParId = @RevisionParId;

        IF @Aprobada = 1
            UPDATE dbo.Reactivo SET EstatusReactivoId = 5 WHERE ReactivoId = @reactivo;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CancelarRevisionPar
    @RevisionParId  int,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general cancela revisiones par.', 1;

    DECLARE @est tinyint;
    SELECT @est = EstatusRevisionParId FROM dbo.RevisionPar WHERE RevisionParId = @RevisionParId;
    IF @est IS NULL THROW 50038, N'La revision par no existe.', 1;
    IF @est <> 1 THROW 50044, N'Solo se cancelan revisiones pendientes.', 1;

    UPDATE dbo.RevisionPar SET EstatusRevisionParId = 4 WHERE RevisionParId = @RevisionParId;
END;
GO

/* =====================================================================
   5) Jueceo: asignacion, conclusion y dictamen del ADMIN
   ===================================================================== */

/* Con pendientes: En jueceo. Sin pendientes: sigue En jueceo hasta que el ADMIN dictamine,
   salvo que todas se cancelaran: entonces regresa a Piloteado. */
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

    IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion
                   WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo AND EstatusAsignacionId <> 4)
        UPDATE dbo.Reactivo SET EstatusReactivoId = 6 WHERE ReactivoId = @ReactivoId;
END;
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
        IF @est NOT IN (6, 2)
            THROW 50010, N'Solo se envian a jueceo reactivos Piloteados o En jueceo.', 1;
        IF dbo.fn_UsuarioTieneRol(@JuezUsuarioId, 'JUEZ') = 0
            THROW 50012, N'El usuario a asignar no es un juez activo.', 1;
        IF (SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @ReactivoId) < 2
           OR NOT EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta
                          WHERE ReactivoId = @ReactivoId AND EsCorrecta = 1)
            THROW 50011, N'El reactivo requiere al menos 2 respuestas y 1 correcta para asignarse.', 1;

        DECLARE @asigId int, @asigEst tinyint;
        SELECT @asigId = AsignacionId, @asigEst = EstatusAsignacionId
        FROM dbo.ReactivoAsignacion
        WHERE ReactivoId = @ReactivoId AND JuezUsuarioId = @JuezUsuarioId AND Ciclo = @ciclo;

        IF @asigId IS NOT NULL AND @asigEst <> 4
            THROW 50013, N'El juez ya tiene una asignacion de este reactivo en el ciclo vigente.', 1;

        IF @asigId IS NOT NULL
            UPDATE dbo.ReactivoAsignacion
            SET EstatusAsignacionId = 1, FechaConclusion = NULL, FechaAsignacion = SYSDATETIME(),
                FechaLimite = @FechaLimite, Indicaciones = @Indicaciones, AsignadoPorUsuarioId = @AdminUsuarioId
            WHERE AsignacionId = @asigId;
        ELSE
            INSERT dbo.ReactivoAsignacion (ReactivoId, JuezUsuarioId, AsignadoPorUsuarioId, Ciclo, FechaLimite, Indicaciones)
            VALUES (@ReactivoId, @JuezUsuarioId, @AdminUsuarioId, @ciclo, @FechaLimite, @Indicaciones);

        UPDATE dbo.Reactivo SET EstatusReactivoId = 2
        WHERE ReactivoId = @ReactivoId AND EstatusReactivoId = 6;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Para concluir basta el grado de dificultad: la puntuacion ya no se pide. */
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

        IF @juez IS NULL OR @juez <> @JuezUsuarioId
            THROW 50002, N'La asignacion no pertenece al juez.', 1;
        IF @est NOT IN (1, 2)
            THROW 50021, N'La evaluacion ya fue concluida o cancelada.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion
                       WHERE AsignacionId = @AsignacionId AND GradoDificultadId IS NOT NULL)
            THROW 50020, N'Para concluir es obligatorio el grado de dificultad.', 1;

        UPDATE dbo.ReactivoAsignacion
        SET EstatusAsignacionId = 3, FechaConclusion = SYSDATETIME()
        WHERE AsignacionId = @AsignacionId;

        EXEC dbo.usp_RecalcularEstatusReactivo @ReactivoId = @reactivo;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Validado o No validado: lo decide el ADMIN cuando ya no hay jueces pendientes. */
CREATE OR ALTER PROCEDURE dbo.usp_DictaminarReactivo
    @ReactivoId     int,
    @Validado       bit,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general valida reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @ciclo smallint;
        SELECT @est = EstatusReactivoId, @ciclo = CicloActual
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @est <> 2 THROW 50044, N'Solo se valida un reactivo En jueceo.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion
                   WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo AND EstatusAsignacionId IN (1, 2))
            THROW 50044, N'Aun hay jueces con la evaluacion pendiente.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion
                       WHERE ReactivoId = @ReactivoId AND Ciclo = @ciclo AND EstatusAsignacionId = 3)
            THROW 50044, N'Ningun juez ha concluido la evaluacion del reactivo.', 1;

        UPDATE dbo.Reactivo SET EstatusReactivoId = CASE WHEN @Validado = 1 THEN 3 ELSE 7 END
        WHERE ReactivoId = @ReactivoId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Reglas de la asignacion (de 007), con los estatus nuevos y sin la puntuacion obligatoria. */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_Reglas
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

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
               WHERE r.EstatusReactivoId NOT IN (6, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50010, N'Solo se envian a jueceo reactivos Piloteados o En jueceo.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE (d.AsignacionId IS NULL AND i.EstatusAsignacionId = 3)
                  OR (d.EstatusAsignacionId = 3 AND i.EstatusAsignacionId <> 3))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50021, N'Una asignacion concluida no puede crearse ni reabrirse.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AsignacionId = i.AsignacionId
               WHERE i.EstatusAsignacionId = 3 AND d.EstatusAsignacionId <> 3
                 AND NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion e
                                 WHERE e.AsignacionId = i.AsignacionId AND e.GradoDificultadId IS NOT NULL))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50020, N'Para concluir es obligatorio el grado de dificultad.', 1;
    END;
END;
GO

/* =====================================================================
   6) Contenido de solo lectura (RN-12) segun la etapa
      Un reactivo en una evaluacion vigente es de solo lectura, salvo en la
      etapa de Jueceo (el juez lo edita). Si cambia el contenido de un
      reactivo Revisado, Validado o No validado, regresa a Registrado y
      abre un ciclo nuevo (debe revisarse otra vez).
   ===================================================================== */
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
       OR ISNULL(i.ArgumentacionHmac, 0x) <> ISNULL(d.ArgumentacionHmac, 0x)
       OR ISNULL(i.ImagenHmac, 0x) <> ISNULL(d.ImagenHmac, 0x);

    IF EXISTS (
        SELECT 1 FROM @c c
        WHERE EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                      JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = c.ReactivoId AND e.EstatusExamenId <> 4 AND e.EtapaExamenId <> 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @c c ON c.ReactivoId = r.ReactivoId
    WHERE c.EstAnt IN (3, 5, 7) AND c.EstNuevo = c.EstAnt;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Respuesta_Reglas
ON dbo.ReactivoRespuesta AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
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
                      WHERE er.ReactivoId = t.ReactivoId AND e.EstatusExamenId <> 4 AND e.EtapaExamenId <> 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM dbo.Reactivo r
    JOIN @ids t ON t.ReactivoId = r.ReactivoId
    WHERE r.EstatusReactivoId IN (3, 5, 7);
END;
GO

/* Baja logica: el elaborador, sus Registrados; el ADMIN, los que no estan en proceso. */
CREATE OR ALTER PROCEDURE dbo.usp_InactivarReactivo
    @ReactivoId int,
    @UsuarioId  int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @UsuarioId;

    DECLARE @esAdmin bit = dbo.fn_UsuarioTieneRol(@UsuarioId, 'ADMIN');
    IF @esAdmin = 0 AND dbo.fn_EsElaborador(@UsuarioId) = 0
        THROW 50001, N'Solo el administrador general o un elaborador puede dar de baja reactivos.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @creador int;
        SELECT @est = EstatusReactivoId, @creador = CreadoPorUsuarioId
        FROM dbo.Reactivo WITH (UPDLOCK, HOLDLOCK) WHERE ReactivoId = @ReactivoId;

        IF @est IS NULL THROW 50038, N'El reactivo no existe.', 1;
        IF @esAdmin = 0 AND (@creador <> @UsuarioId OR @est <> 1)
            THROW 50001, N'El elaborador solo da de baja sus propios reactivos en estatus Registrado.', 1;
        IF @est NOT IN (1, 3, 5, 7)
            THROW 50010, N'Solo se da de baja un reactivo Registrado, Revisado, Validado o No validado.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er
                   JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                   WHERE er.ReactivoId = @ReactivoId AND e.EstatusExamenId <> 4)
            THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;

        UPDATE dbo.RevisionPar SET EstatusRevisionParId = 4
        WHERE ReactivoId = @ReactivoId AND EstatusRevisionParId = 1;
        UPDATE dbo.Reactivo SET EstatusReactivoId = 4 WHERE ReactivoId = @ReactivoId;
    COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* =====================================================================
   7) Evaluaciones: seleccion por etapa, estatus y avance de etapa
   ===================================================================== */

/* Disponibles para el Diseñador: Revisados (Ensamble 0) y Validados (Ensamble 1)
   que no estan en otra evaluacion vigente. La API filtra por la etapa. */
CREATE OR ALTER VIEW dbo.vw_ReactivosDisponibles
AS
SELECT ReactivoId, Clave, AreaId, Area, VecesUtilizado, CicloActual,
       JuecesConcluidos, PuntuacionPromedio, DificultadPromedio, EnExamenVigente, EstatusReactivoId
FROM dbo.vw_ReactivoResumen
WHERE EstatusReactivoId IN (3, 5) AND EnExamenVigente = 0;
GO

CREATE OR ALTER TRIGGER dbo.trg_ExamenReactivo_Uso
ON dbo.ExamenReactivo AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Selecciona el DISEÑADOR; el ADMIN solo quita (los No validados al pasar a Ensamble 1).
    IF EXISTS (SELECT 1 FROM inserted
               WHERE dbo.fn_UsuarioTieneRol(SeleccionadoPorUsuarioId, 'DISEÑADOR') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede seleccionar reactivos.', 1;
    END;

    -- Solo se agregan o quitan reactivos en Ensamble 0 o Ensamble 1, Borrador o Programado.
    -- El paso a Ensamble 1 quita los No validados con la evaluacion aun en Jueceo (SESSION_CONTEXT).
    IF EXISTS (
        SELECT 1
        FROM (SELECT ExamenId FROM inserted UNION SELECT ExamenId FROM deleted) t
        JOIN dbo.Examen e ON e.ExamenId = t.ExamenId
        WHERE e.EstatusExamenId NOT IN (1, 2)
           OR (e.EtapaExamenId NOT IN (0, 3) AND ISNULL(TRY_CONVERT(bit, SESSION_CONTEXT(N'AvanceEtapa')), 0) = 0))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50034, N'La evaluacion no admite cambios de reactivos en su etapa o estatus actual.', 1;
    END;

    -- Ensamble 0: reactivos Revisados. Ensamble 1: solo Validados.
    IF EXISTS (SELECT 1 FROM inserted i
               JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
               JOIN dbo.Examen e ON e.ExamenId = i.ExamenId
               WHERE (e.EtapaExamenId = 0 AND r.EstatusReactivoId <> 5)
                  OR (e.EtapaExamenId = 3 AND r.EstatusReactivoId <> 3))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50031, N'En Ensamble 0 solo se seleccionan reactivos Revisados; en Ensamble 1, solo Validados.', 1;
    END;

    UPDATE r
    SET VecesUtilizado = r.VecesUtilizado + ISNULL(a.N, 0) - ISNULL(b.N, 0)
    FROM dbo.Reactivo r
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM inserted GROUP BY ReactivoId) a ON a.ReactivoId = r.ReactivoId
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM deleted  GROUP BY ReactivoId) b ON b.ReactivoId = r.ReactivoId
    WHERE a.ReactivoId IS NOT NULL OR b.ReactivoId IS NOT NULL;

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

/* Programar y aplicar es solo del cuadernillo final (Ensamble 1). */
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
        DECLARE @est tinyint, @etapa tinyint;
        SELECT @est = EstatusExamenId, @etapa = EtapaExamenId
        FROM dbo.Examen WITH (UPDLOCK, HOLDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @EstatusId = 4 THROW 50042, N'Para cancelar una evaluacion use la cancelacion.', 1;
        IF @etapa <> 3 THROW 50042, N'Solo el cuadernillo final (Ensamble 1) se programa o se aplica.', 1;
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

/* El ADMIN avanza la evaluacion una etapa:
     Ensamble 0 -> Pilotaje : al menos un reactivo, todos Revisados.
     Pilotaje   -> Jueceo   : sus reactivos Revisados pasan a Piloteado.
     Jueceo     -> Ensamble 1 : todos dictaminados; los No validados salen del cuadernillo. */
CREATE OR ALTER PROCEDURE dbo.usp_AvanzarEtapaExamen
    @ExamenId       int,
    @AdminUsuarioId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC sp_set_session_context N'UsuarioId', @AdminUsuarioId;

    IF dbo.fn_UsuarioTieneRol(@AdminUsuarioId, 'ADMIN') = 0
        THROW 50001, N'Solo el administrador general avanza la etapa de una evaluacion.', 1;

    BEGIN TRY
    BEGIN TRAN;
        DECLARE @est tinyint, @etapa tinyint;
        SELECT @est = EstatusExamenId, @etapa = EtapaExamenId
        FROM dbo.Examen WITH (UPDLOCK, HOLDLOCK) WHERE ExamenId = @ExamenId;

        IF @est IS NULL THROW 50038, N'La evaluacion no existe.', 1;
        IF @est <> 1 THROW 50044, N'Solo avanza de etapa una evaluacion en Borrador.', 1;
        IF @etapa = 3 THROW 50044, N'La evaluacion ya esta en Ensamble 1, la ultima etapa.', 1;

        IF @etapa = 0
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.ExamenReactivo WHERE ExamenId = @ExamenId)
                THROW 50043, N'El Ensamble 0 necesita al menos un reactivo para pasar a Pilotaje.', 1;
            IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
                       WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId <> 5)
                THROW 50044, N'Todos los reactivos del Ensamble 0 deben estar Revisados.', 1;
        END
        ELSE IF @etapa = 1
        BEGIN
            UPDATE r SET EstatusReactivoId = 6
            FROM dbo.Reactivo r JOIN dbo.ExamenReactivo er ON er.ReactivoId = r.ReactivoId
            WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId = 5;
        END
        ELSE
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
                       WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId NOT IN (3, 7))
                THROW 50044, N'Todos los reactivos deben estar Validados o No validados para pasar a Ensamble 1.', 1;

            EXEC sp_set_session_context N'AvanceEtapa', 1;
            DELETE er FROM dbo.ExamenReactivo er JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
            WHERE er.ExamenId = @ExamenId AND r.EstatusReactivoId = 7;
            EXEC sp_set_session_context N'AvanceEtapa', 0;
        END;

        UPDATE dbo.Examen SET EtapaExamenId = @etapa + 1 WHERE ExamenId = @ExamenId;
    COMMIT;
    END TRY
    BEGIN CATCH
        EXEC sp_set_session_context N'AvanceEtapa', 0;
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Bitacora de la evaluacion (de 004) mas el cambio de etapa. */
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
               iEst   = i.EstatusExamenId, dEst = d.EstatusExamenId,
               iEtapa = i.EtapaExamenId, dEtapa = d.EtapaExamenId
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
        UNION ALL
        SELECT Id, Accion, N'EtapaExamenId', CONVERT(nvarchar(max), dEtapa), CONVERT(nvarchar(max), iEtapa)
        FROM x WHERE ISNULL(iEtapa, 255) <> ISNULL(dEtapa, 255)
    ) q;
END;
GO

/* =====================================================================
   8) Comprobacion
   ===================================================================== */
SELECT Clave, Nombre FROM dbo.Rol ORDER BY RolId;
SELECT EstatusReactivoId, Clave, Nombre FROM dbo.CatEstatusReactivo ORDER BY EstatusReactivoId;
SELECT EtapaExamenId, Nombre, Evaluaciones = (SELECT COUNT(*) FROM dbo.Examen e WHERE e.EtapaExamenId = c.EtapaExamenId)
FROM dbo.CatEtapaExamen c ORDER BY EtapaExamenId;
GO

/* ===== 027 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 027 - Avisos dentro del sistema (v2.9)
   Origen   : solicitud del area usuaria del 14/12/2026.
     - Al revisor par: cuando el ADMIN le asigna un reactivo y cuando le
       cancela una asignacion.
     - Al elaborador (autor del reactivo): cuando el revisor par lo
       aprueba (pasa a Revisado) o lo devuelve con observaciones.
     - Solo avisos dentro del sistema (campana y aviso al entrar); no se
       envian correos.
     - Los avisos los crea un trigger de dbo.RevisionPar, en la misma
       transaccion que la operacion: no hay asignacion ni conclusion sin
       su aviso.
     - Confidencialidad: el aviso al elaborador no dice quien reviso y el
       aviso al revisor no dice quien elaboro.
     - Se dan por leidos solos: el de asignacion cuando la revision se
       concluye o se cancela, y el de devolucion cuando el reactivo se
       vuelve a enviar a revision par.
     - Al ADMIN (solicitud del 15/12/2026):
       * Aviso cuando el elaborador corrige un reactivo devuelto (una sola
         vez por devolucion; lo crea un trigger de dbo.ReactivoVersion).
         Queda leido solo cuando el reactivo se vuelve a enviar a revision.
       * Cuantos reactivos faltan por enviar a revision par: se calcula al
         consultar (dbo.fn_ReactivosPorRevisar), no se guarda como aviso,
         asi baja solo cuando el ADMIN los asigna.
   Requiere 026. Idempotente. Ejecutar con: sqlcmd ... -f 65001
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID(N'dbo.RevisionPar', N'U') IS NULL
    THROW 50000, N'Falta el script 026_revision_par_etapas.sql: apliquelo antes que este.', 1;
GO

/* =====================================================================
   1) Tabla
   ===================================================================== */
IF OBJECT_ID(N'dbo.Aviso', N'U') IS NULL
CREATE TABLE dbo.Aviso (
    AvisoId        int IDENTITY(1,1) NOT NULL,
    UsuarioId      int           NOT NULL,
    Tipo           varchar(30)   NOT NULL,
    ReactivoId     int           NULL,
    RevisionParId  int           NULL,
    Mensaje        nvarchar(300) NOT NULL,
    FechaCreacion  datetime2(0)  NOT NULL CONSTRAINT DF_Aviso_Fecha DEFAULT (SYSDATETIME()),
    FechaLectura   datetime2(0)  NULL,
    CONSTRAINT PK_Aviso PRIMARY KEY (AvisoId),
    CONSTRAINT FK_Aviso_Usuario     FOREIGN KEY (UsuarioId)     REFERENCES dbo.Usuario (UsuarioId),
    CONSTRAINT FK_Aviso_Reactivo    FOREIGN KEY (ReactivoId)    REFERENCES dbo.Reactivo (ReactivoId),
    CONSTRAINT FK_Aviso_RevisionPar FOREIGN KEY (RevisionParId) REFERENCES dbo.RevisionPar (RevisionParId),
    CONSTRAINT CK_Aviso_Tipo CHECK (Tipo IN ('REVISION_ASIGNADA', 'REVISION_CANCELADA', 'REVISION_APROBADA',
                                             'REVISION_DEVUELTA', 'REVISION_CORREGIDA'))
);
GO
-- Bases donde ya se aplico la primera version de este script (sin REVISION_CORREGIDA).
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = N'CK_Aviso_Tipo' AND definition LIKE N'%REVISION_CORREGIDA%')
BEGIN
    ALTER TABLE dbo.Aviso DROP CONSTRAINT CK_Aviso_Tipo;
    ALTER TABLE dbo.Aviso ADD CONSTRAINT CK_Aviso_Tipo CHECK (Tipo IN ('REVISION_ASIGNADA', 'REVISION_CANCELADA',
        'REVISION_APROBADA', 'REVISION_DEVUELTA', 'REVISION_CORREGIDA'));
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_Usuario')
    CREATE INDEX IX_Aviso_Usuario ON dbo.Aviso (UsuarioId, AvisoId DESC) INCLUDE (FechaLectura);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_NoLeidos')
    CREATE INDEX IX_Aviso_NoLeidos ON dbo.Aviso (UsuarioId, Tipo) WHERE FechaLectura IS NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_RevisionPar')
    CREATE INDEX IX_Aviso_RevisionPar ON dbo.Aviso (RevisionParId) WHERE RevisionParId IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Aviso_Reactivo')
    CREATE INDEX IX_Aviso_Reactivo ON dbo.Aviso (ReactivoId) WHERE ReactivoId IS NOT NULL;
GO

/* =====================================================================
   2) Trigger: crea los avisos de la revision par
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_RevisionPar_Avisos
ON dbo.RevisionPar AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ahora datetime2(0) = SYSDATETIME();

    -- Asignacion nueva: aviso al revisor.
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT i.RevisorUsuarioId, 'REVISION_ASIGNADA', i.ReactivoId, i.RevisionParId,
           CONCAT(N'Se te asignó el reactivo ', r.Clave, N' para revisión par',
                  CASE WHEN i.FechaLimite IS NOT NULL
                       THEN CONCAT(N' (fecha límite: ', CONVERT(char(10), i.FechaLimite, 103), N')') END, N'.')
    FROM inserted i
    LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
    JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
    WHERE d.RevisionParId IS NULL AND i.EstatusRevisionParId = 1;

    -- Nuevo envio a revision: la devolucion anterior del mismo reactivo (y su correccion, avisada al ADMIN) ya se atendio.
    UPDATE a SET FechaLectura = @ahora
    FROM dbo.Aviso a
    JOIN inserted i ON i.ReactivoId = a.ReactivoId
    LEFT JOIN deleted d ON d.RevisionParId = i.RevisionParId
    WHERE d.RevisionParId IS NULL AND a.Tipo IN ('REVISION_DEVUELTA', 'REVISION_CORREGIDA') AND a.FechaLectura IS NULL;

    -- Conclusion o cancelacion de una revision pendiente.
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT CASE WHEN i.EstatusRevisionParId = 4 THEN i.RevisorUsuarioId ELSE r.CreadoPorUsuarioId END,
           CASE i.EstatusRevisionParId WHEN 2 THEN 'REVISION_APROBADA'
                                       WHEN 3 THEN 'REVISION_DEVUELTA'
                                       ELSE 'REVISION_CANCELADA' END,
           i.ReactivoId, i.RevisionParId,
           CASE i.EstatusRevisionParId
                WHEN 2 THEN CONCAT(N'Tu reactivo ', r.Clave, N' se aprobó en la revisión par y pasó a Revisado.')
                WHEN 3 THEN CONCAT(N'Tu reactivo ', r.Clave, N' tiene observaciones de la revisión par. Revísalas y corrígelo.')
                ELSE CONCAT(N'Se canceló la revisión par del reactivo ', r.Clave, N'. Ya no necesitas revisarlo.') END
    FROM inserted i
    JOIN deleted d ON d.RevisionParId = i.RevisionParId
    JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
    WHERE d.EstatusRevisionParId = 1 AND i.EstatusRevisionParId IN (2, 3, 4);

    -- La revision ya no esta pendiente: su aviso de asignacion queda leido.
    UPDATE a SET FechaLectura = @ahora
    FROM dbo.Aviso a
    JOIN inserted i ON i.RevisionParId = a.RevisionParId
    JOIN deleted d ON d.RevisionParId = i.RevisionParId
    WHERE d.EstatusRevisionParId = 1 AND i.EstatusRevisionParId <> 1
      AND a.Tipo = 'REVISION_ASIGNADA' AND a.FechaLectura IS NULL;
END;
GO

/* =====================================================================
   3) Reactivos por enviar a revision par (para el ADMIN)
      Registrados, sin revision pendiente, con al menos 2 respuestas y 1
      correcta (lo que exige usp_AsignarRevisionPar) y que ademas:
        NUEVO     : nunca han tenido una revision concluida;
        CORREGIDO : su ultima revision los devolvio y el contenido cambio
                    despues (version EDICION del linaje, script 025);
        EDITADO   : su ultima revision los aprobo, pero el ADMIN los edito
                    y volvieron a Registrado (RN-12).
      Los devueltos que aun no se corrigen no cuentan: esperan al elaborador.
   ===================================================================== */
CREATE OR ALTER FUNCTION dbo.fn_ReactivosPorRevisar ()
RETURNS TABLE
AS
RETURN
    SELECT r.ReactivoId,
           Motivo = CASE WHEN u.RevisionParId IS NULL THEN 'NUEVO'
                         WHEN u.EstatusRevisionParId = 2 THEN 'EDITADO'
                         ELSE 'CORREGIDO' END
    FROM dbo.Reactivo r
    OUTER APPLY (SELECT TOP 1 p.RevisionParId, p.EstatusRevisionParId, p.FechaConclusion
                 FROM dbo.RevisionPar p
                 WHERE p.ReactivoId = r.ReactivoId AND p.EstatusRevisionParId IN (2, 3)
                 ORDER BY p.RevisionParId DESC) u
    WHERE r.EstatusReactivoId = 1
      AND NOT EXISTS (SELECT 1 FROM dbo.RevisionPar p WHERE p.ReactivoId = r.ReactivoId AND p.EstatusRevisionParId = 1)
      AND (SELECT COUNT(*) FROM dbo.ReactivoRespuesta x WHERE x.ReactivoId = r.ReactivoId) >= 2
      AND EXISTS (SELECT 1 FROM dbo.ReactivoRespuesta x WHERE x.ReactivoId = r.ReactivoId AND x.EsCorrecta = 1)
      AND (u.RevisionParId IS NULL
           OR u.EstatusRevisionParId = 2
           OR EXISTS (SELECT 1 FROM dbo.ReactivoVersion v
                      WHERE v.ReactivoId = r.ReactivoId AND v.Motivo = 'EDICION' AND v.FechaVersion >= u.FechaConclusion));
GO

/* =====================================================================
   4) Trigger: aviso al ADMIN cuando se corrige un reactivo devuelto
      Una vez por devolucion y por ADMIN activo; no se avisa al ADMIN que
      hizo la correccion.
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_ReactivoVersion_Avisos
ON dbo.ReactivoVersion AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH corregidos AS (
        SELECT DISTINCT i.ReactivoId, r.Clave, u.RevisionParId, Editor = i.UsuarioId
        FROM inserted i
        JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
        CROSS APPLY (SELECT TOP 1 p.RevisionParId, p.EstatusRevisionParId
                     FROM dbo.RevisionPar p
                     WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId IN (2, 3)
                     ORDER BY p.RevisionParId DESC) u
        WHERE i.Motivo = 'EDICION' AND r.EstatusReactivoId = 1 AND u.EstatusRevisionParId = 3
          AND NOT EXISTS (SELECT 1 FROM dbo.RevisionPar p WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId = 1)
    ), admins AS (
        SELECT u.UsuarioId FROM dbo.Usuario u WHERE dbo.fn_UsuarioTieneRol(u.UsuarioId, 'ADMIN') = 1   -- activo, principal o adicional (029)
    )
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT a.UsuarioId, 'REVISION_CORREGIDA', c.ReactivoId, c.RevisionParId,
           CONCAT(N'El reactivo ', c.Clave, N' se corrigió después de la revisión par y está listo para volver a enviarse.')
    FROM corregidos c
    CROSS JOIN admins a
    WHERE a.UsuarioId <> c.Editor
      AND NOT EXISTS (SELECT 1 FROM dbo.Aviso x
                      WHERE x.Tipo = 'REVISION_CORREGIDA' AND x.RevisionParId = c.RevisionParId AND x.UsuarioId = a.UsuarioId);
END;
GO

/* =====================================================================
   5) Comprobacion
   ===================================================================== */
SELECT Tabla = OBJECT_NAME(object_id), Indice = name FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Aviso') AND name IS NOT NULL;
SELECT Trigger_ = name FROM sys.triggers WHERE name IN (N'trg_RevisionPar_Avisos', N'trg_ReactivoVersion_Avisos');
SELECT Motivo, Reactivos = COUNT(*) FROM dbo.fn_ReactivosPorRevisar() GROUP BY Motivo;
GO

/* ===== 028 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 028 - Conflicto de interes del juez (v2.10)
   Origen   : reunion con el area usuaria del 15/12/2026.
     - "Los jueces pueden ser tambien elaboradores, pero no pueden juecear
       instrumentos en los que hayan colaborado."
     - Colaboro en el instrumento quien elaboro o reviso como par (revision
       no cancelada) el reactivo o cualquier otro reactivo de la misma
       evaluacion vigente (no cancelada).
     - La regla esta en un trigger de dbo.ReactivoAsignacion: cubre la
       asignacion y la reasignacion (las dos usan usp_AsignarReactivo).
     - dbo.fn_ColaboradoresInstrumento sirve tambien para consultar quien
       no puede juecear un reactivo.
   Requiere 026. Idempotente. Ejecutar con: sqlcmd ... -I -f 65001
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID(N'dbo.RevisionPar', N'U') IS NULL
    THROW 50000, N'Falta el script 026 (revision par y etapas).', 1;
GO

/* Quienes colaboraron en el instrumento del reactivo: el reactivo mismo y
   los demas reactivos de sus evaluaciones vigentes. */
CREATE OR ALTER FUNCTION dbo.fn_ColaboradoresInstrumento (@ReactivoId int)
RETURNS TABLE
AS
RETURN
    WITH Instrumento AS (
        SELECT @ReactivoId AS ReactivoId
        UNION
        SELECT er2.ReactivoId
        FROM dbo.ExamenReactivo er
        JOIN dbo.Examen e ON e.ExamenId = er.ExamenId AND e.EstatusExamenId <> 4
        JOIN dbo.ExamenReactivo er2 ON er2.ExamenId = er.ExamenId
        WHERE er.ReactivoId = @ReactivoId
    )
    SELECT r.CreadoPorUsuarioId AS UsuarioId, i.ReactivoId, CAST('ELABORADOR' AS varchar(12)) AS Papel
    FROM Instrumento i
    JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
    UNION ALL
    SELECT rp.RevisorUsuarioId, i.ReactivoId, CAST('REVISOR_PAR' AS varchar(12))
    FROM Instrumento i
    JOIN dbo.RevisionPar rp ON rp.ReactivoId = i.ReactivoId
    WHERE rp.EstatusRevisionParId <> 4;
GO

/* Asignaciones nuevas o reabiertas (misma deteccion que trg_Asignacion_Reglas). */
CREATE OR ALTER TRIGGER dbo.trg_Asignacion_ConflictoJuez
ON dbo.ReactivoAsignacion AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.AsignacionId = i.AsignacionId
        CROSS APPLY dbo.fn_ColaboradoresInstrumento(i.ReactivoId) c
        WHERE (d.AsignacionId IS NULL
               OR (d.EstatusAsignacionId = 4 AND i.EstatusAsignacionId <> 4)
               OR d.JuezUsuarioId <> i.JuezUsuarioId)
          AND i.EstatusAsignacionId <> 4
          AND c.UsuarioId = i.JuezUsuarioId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50046, N'El juez colaboro en este instrumento (elaboro o reviso como par alguno de sus reactivos) y no puede juecearlo.', 1;
    END;
END;
GO

/* =====================================================================
   Verificacion
   ===================================================================== */
SELECT Objeto = name, Tipo = type_desc FROM sys.objects
WHERE name IN (N'fn_ColaboradoresInstrumento', N'trg_Asignacion_ConflictoJuez');
GO

/* ===== 029 ===== */
/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 029 - Varios roles por usuario (v2.11)
   Origen   : reunion con el area usuaria del 15/12/2026 y su respuesta
              del 16/12/2026.
     - "Es el mismo usuario, pero diferentes roles, dentro de la misma
       pantalla": un elaborador puede ser tambien revisor par y juez.
     - Cada usuario conserva su rol principal (dbo.Usuario.RolId, como
       antes) y puede tener roles adicionales (dbo.UsuarioRolAdicional).
     - dbo.fn_UsuarioTieneRol revisa los dos, asi que todos los
       procedimientos y triggers que ya la usan aceptan los roles
       adicionales sin cambios.
     - Si el rol principal pasa a ser uno de los adicionales, el
       adicional se quita (no se repite).
     - Los cambios de roles adicionales quedan en la bitacora (Entidad
       Usuario, Campo RolAdicional).
     - Los conflictos de interes no dependen del rol: el revisor par no
       revisa sus reactivos (026) y el juez no juecea instrumentos en los
       que colaboro (028).
   Requiere 026. Idempotente. Ejecutar con: sqlcmd ... -I -f 65001
   ===================================================================== */
USE ReactivosRIMA;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* 1) Roles adicionales */
IF OBJECT_ID(N'dbo.UsuarioRolAdicional', N'U') IS NULL
    CREATE TABLE dbo.UsuarioRolAdicional
    (
        UsuarioId            int          NOT NULL,
        RolId                int          NOT NULL,
        FechaAsignacion      datetime2(0) NOT NULL CONSTRAINT DF_UsuarioRolAdicional_Fecha DEFAULT SYSDATETIME(),
        AsignadoPorUsuarioId int          NULL,
        CONSTRAINT PK_UsuarioRolAdicional PRIMARY KEY (UsuarioId, RolId),
        CONSTRAINT FK_UsuarioRolAdicional_Usuario FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuario (UsuarioId),
        CONSTRAINT FK_UsuarioRolAdicional_Rol FOREIGN KEY (RolId) REFERENCES dbo.Rol (RolId),
        CONSTRAINT FK_UsuarioRolAdicional_AsignadoPor FOREIGN KEY (AsignadoPorUsuarioId) REFERENCES dbo.Usuario (UsuarioId)
    );
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_UsuarioRolAdicional_Rol' AND object_id = OBJECT_ID(N'dbo.UsuarioRolAdicional'))
    CREATE INDEX IX_UsuarioRolAdicional_Rol ON dbo.UsuarioRolAdicional (RolId) INCLUDE (UsuarioId);
GO

/* 2) Un rol adicional nunca repite el principal; altas y bajas a la bitacora */
CREATE OR ALTER TRIGGER dbo.trg_UsuarioRolAdicional_Reglas
ON dbo.UsuarioRolAdicional AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Usuario u ON u.UsuarioId = i.UsuarioId AND u.RolId = i.RolId)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50047, N'El rol adicional ya es el rol principal del usuario.', 1;
    END;

    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));
    INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
    SELECT @u, 'Usuario', i.UsuarioId, NULL, 'UPDATE', N'RolAdicional', NULL, r.Clave
    FROM inserted i JOIN dbo.Rol r ON r.RolId = i.RolId
    UNION ALL
    SELECT @u, 'Usuario', d.UsuarioId, NULL, 'UPDATE', N'RolAdicional', r.Clave, NULL
    FROM deleted d JOIN dbo.Rol r ON r.RolId = d.RolId;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Usuario_RolPrincipal
ON dbo.Usuario AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(RolId) RETURN;
    DELETE a
    FROM dbo.UsuarioRolAdicional a
    JOIN inserted i ON i.UsuarioId = a.UsuarioId AND i.RolId = a.RolId;
END;
GO

/* 3) El usuario tiene el rol si es el principal o uno adicional (activos los dos: usuario y rol) */
CREATE OR ALTER FUNCTION dbo.fn_UsuarioTieneRol (@UsuarioId int, @RolClave varchar(20))
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN EXISTS (
        SELECT 1
        FROM dbo.Usuario u
        JOIN dbo.Rol r ON r.RolId = u.RolId
        WHERE u.UsuarioId = @UsuarioId AND u.Activo = 1 AND r.Activo = 1 AND r.Clave = @RolClave)
      OR EXISTS (
        SELECT 1
        FROM dbo.Usuario u
        JOIN dbo.UsuarioRolAdicional a ON a.UsuarioId = u.UsuarioId
        JOIN dbo.Rol r ON r.RolId = a.RolId
        WHERE u.UsuarioId = @UsuarioId AND u.Activo = 1 AND r.Activo = 1 AND r.Clave = @RolClave)
    THEN 1 ELSE 0 END;
END;
GO

/* Todos los roles del usuario: el principal primero. Para la sesion y las pantallas de administracion. */
CREATE OR ALTER FUNCTION dbo.fn_RolesUsuario (@UsuarioId int)
RETURNS TABLE
AS
RETURN
    SELECT r.RolId, r.Clave, r.Nombre, r.Activo, CAST(1 AS bit) AS EsPrincipal
    FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId
    WHERE u.UsuarioId = @UsuarioId
    UNION ALL
    SELECT r.RolId, r.Clave, r.Nombre, r.Activo, CAST(0 AS bit)
    FROM dbo.UsuarioRolAdicional a JOIN dbo.Rol r ON r.RolId = a.RolId
    WHERE a.UsuarioId = @UsuarioId;
GO

/* 4) Avance de jueces: tambien quien tiene JUEZ como rol adicional */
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
LEFT JOIN dbo.ReactivoAsignacion a ON a.JuezUsuarioId = u.UsuarioId
WHERE EXISTS (SELECT 1 FROM dbo.Rol ro WHERE ro.RolId = u.RolId AND ro.Clave = 'JUEZ')
   OR EXISTS (SELECT 1 FROM dbo.UsuarioRolAdicional x JOIN dbo.Rol ro ON ro.RolId = x.RolId
              WHERE x.UsuarioId = u.UsuarioId AND ro.Clave = 'JUEZ')
GROUP BY u.UsuarioId, u.NombreUsuario;
GO

/* 5) Aviso al ADMIN por correccion (027): tambien a quien tiene ADMIN como rol adicional */
IF OBJECT_ID(N'dbo.trg_ReactivoVersion_Avisos', N'TR') IS NOT NULL
    EXEC (N'
ALTER TRIGGER dbo.trg_ReactivoVersion_Avisos
ON dbo.ReactivoVersion AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH corregidos AS (
        SELECT DISTINCT i.ReactivoId, r.Clave, u.RevisionParId, Editor = i.UsuarioId
        FROM inserted i
        JOIN dbo.Reactivo r ON r.ReactivoId = i.ReactivoId
        CROSS APPLY (SELECT TOP 1 p.RevisionParId, p.EstatusRevisionParId
                     FROM dbo.RevisionPar p
                     WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId IN (2, 3)
                     ORDER BY p.RevisionParId DESC) u
        WHERE i.Motivo = ''EDICION'' AND r.EstatusReactivoId = 1 AND u.EstatusRevisionParId = 3
          AND NOT EXISTS (SELECT 1 FROM dbo.RevisionPar p WHERE p.ReactivoId = i.ReactivoId AND p.EstatusRevisionParId = 1)
    ), admins AS (
        SELECT u.UsuarioId FROM dbo.Usuario u WHERE dbo.fn_UsuarioTieneRol(u.UsuarioId, ''ADMIN'') = 1
    )
    INSERT dbo.Aviso (UsuarioId, Tipo, ReactivoId, RevisionParId, Mensaje)
    SELECT a.UsuarioId, ''REVISION_CORREGIDA'', c.ReactivoId, c.RevisionParId,
           CONCAT(N''El reactivo '', c.Clave, N'' se corrigió después de la revisión par y está listo para volver a enviarse.'')
    FROM corregidos c
    CROSS JOIN admins a
    WHERE a.UsuarioId <> c.Editor
      AND NOT EXISTS (SELECT 1 FROM dbo.Aviso x
                      WHERE x.Tipo = ''REVISION_CORREGIDA'' AND x.RevisionParId = c.RevisionParId AND x.UsuarioId = a.UsuarioId);
END;');
GO

/* =====================================================================
   Nombres de roles (reunion 15/12/2026): quien crea reactivos es el Elaborador;
   el Diseñador crea las evaluaciones (no reactivos).
   ===================================================================== */
UPDATE dbo.Rol SET Nombre = N'Diseñador de evaluaciones', Descripcion = N'Crea las evaluaciones y selecciona sus reactivos; no elabora reactivos' WHERE Clave = N'DISEÑADOR';
UPDATE dbo.Rol SET Nombre = N'Elaborador de reactivos' WHERE Clave = N'ELAB';
UPDATE dbo.Rol SET Nombre = N'Elaborador de reactivos y revisor par' WHERE Clave = N'CAPT';
GO

/* =====================================================================
   Verificacion
   ===================================================================== */
SELECT Objeto = name, Tipo = type_desc FROM sys.objects
WHERE name IN (N'UsuarioRolAdicional', N'trg_UsuarioRolAdicional_Reglas', N'trg_Usuario_RolPrincipal', N'fn_RolesUsuario');
SELECT RolesAdicionales = COUNT(*) FROM dbo.UsuarioRolAdicional;
GO
