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
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Funcion: el usuario esta activo y tiene el rol ---------- */
CREATE OR ALTER FUNCTION bdr.fn_UsuarioTieneRol (@UsuarioId int, @RolClave varchar(20))
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN EXISTS (
        SELECT 1
        FROM bdr.Usuario u
        JOIN bdr.Rol r ON r.RolId = u.RolId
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
CREATE OR ALTER TRIGGER bdr.trg_Reactivo_Bitacora
ON bdr.Reactivo AFTER INSERT, UPDATE, DELETE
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
    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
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

CREATE OR ALTER TRIGGER bdr.trg_Respuesta_Bitacora
ON bdr.ReactivoRespuesta AFTER INSERT, UPDATE, DELETE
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
    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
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
CREATE OR ALTER TRIGGER bdr.trg_Asignacion_Bitacora
ON bdr.ReactivoAsignacion AFTER INSERT, UPDATE, DELETE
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
    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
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

CREATE OR ALTER TRIGGER bdr.trg_Evaluacion_Bitacora
ON bdr.ReactivoEvaluacion AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    ;WITH x AS (
        SELECT Id = COALESCE(i.EvaluacionId, d.EvaluacionId),
               ReactivoId = (SELECT s.ReactivoId FROM bdr.ReactivoAsignacion s
                             WHERE s.AsignacionId = COALESCE(i.AsignacionId, d.AsignacionId)),
               Accion = CASE WHEN d.EvaluacionId IS NULL THEN 'INSERT'
                             WHEN i.EvaluacionId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
               iGrado = i.GradoDificultadId, dGrado = d.GradoDificultadId,
               iPunt  = i.Puntuacion,        dPunt  = d.Puntuacion,
               iObs   = i.Observacion,       dObs   = d.Observacion
        FROM inserted i
        FULL OUTER JOIN deleted d ON d.EvaluacionId = i.EvaluacionId
    )
    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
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

CREATE OR ALTER TRIGGER bdr.trg_ExamenReactivo_Bitacora
ON bdr.ExamenReactivo AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u int = TRY_CONVERT(int, SESSION_CONTEXT(N'UsuarioId'));

    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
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

CREATE OR ALTER TRIGGER bdr.trg_Examen_Bitacora
ON bdr.Examen AFTER INSERT, UPDATE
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
    INSERT bdr.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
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
CREATE OR ALTER TRIGGER bdr.trg_Bitacora_Inmutable
ON bdr.Bitacora INSTEAD OF UPDATE, DELETE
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
CREATE OR ALTER TRIGGER bdr.trg_Reactivo_Reglas
ON bdr.Reactivo AFTER UPDATE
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
        WHERE EXISTS (SELECT 1 FROM bdr.ExamenReactivo er
                      JOIN bdr.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = c.ReactivoId AND e.EstatusExamenId <> 4))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM bdr.Reactivo r
    JOIN @c c ON c.ReactivoId = r.ReactivoId
    WHERE c.EstAnt = 3 AND c.EstNuevo = 3;
END;
GO

/* Mismo criterio para las respuestas (RN-12). */
CREATE OR ALTER TRIGGER bdr.trg_Respuesta_Reglas
ON bdr.ReactivoRespuesta AFTER INSERT, UPDATE, DELETE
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
        WHERE EXISTS (SELECT 1 FROM bdr.ExamenReactivo er
                      JOIN bdr.Examen e ON e.ExamenId = er.ExamenId
                      WHERE er.ReactivoId = t.ReactivoId AND e.EstatusExamenId <> 4))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50035, N'El reactivo esta en una evaluacion vigente y es de solo lectura.', 1;
    END;

    UPDATE r
    SET EstatusReactivoId = 1, CicloActual = r.CicloActual + 1
    FROM bdr.Reactivo r
    JOIN @ids t ON t.ReactivoId = r.ReactivoId
    WHERE r.EstatusReactivoId = 3;
END;
GO

/* =====================================================================
   EVALUACIONES (EXAMENES)
   ===================================================================== */
CREATE OR ALTER TRIGGER bdr.trg_Examen_Reglas
ON bdr.Examen AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- RN-09 / CA-07: solo un DISEÑADOR crea evaluaciones
    IF EXISTS (
        SELECT 1 FROM inserted i
        LEFT JOIN deleted d ON d.ExamenId = i.ExamenId
        WHERE d.ExamenId IS NULL
          AND bdr.fn_UsuarioTieneRol(i.CreadoPorUsuarioId, 'DISEÑADOR') = 0)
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
CREATE OR ALTER TRIGGER bdr.trg_ExamenReactivo_Uso
ON bdr.ExamenReactivo AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- RN-09: solo DISEÑADOR selecciona
    IF EXISTS (SELECT 1 FROM inserted
               WHERE bdr.fn_UsuarioTieneRol(SeleccionadoPorUsuarioId, 'DISEÑADOR') = 0)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50001, N'Solo un usuario con rol DISEÑADOR puede seleccionar reactivos.', 1;
    END;

    -- Solo se agregan o quitan reactivos en evaluaciones Borrador o Programado
    IF EXISTS (
        SELECT 1
        FROM (SELECT ExamenId FROM inserted UNION SELECT ExamenId FROM deleted) t
        JOIN bdr.Examen e ON e.ExamenId = t.ExamenId
        WHERE e.EstatusExamenId NOT IN (1, 2))
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50034, N'La evaluacion no admite cambios de reactivos en su estatus actual.', 1;
    END;

    -- RN-09 / CA-08: solo reactivos Evaluados
    IF EXISTS (SELECT 1 FROM inserted i
               JOIN bdr.Reactivo r ON r.ReactivoId = i.ReactivoId
               WHERE r.EstatusReactivoId <> 3)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50031, N'Solo pueden seleccionarse reactivos en estatus Evaluado.', 1;
    END;

    -- RN-11: +1 al agregar, -1 al quitar
    UPDATE r
    SET VecesUtilizado = r.VecesUtilizado + ISNULL(a.N, 0) - ISNULL(b.N, 0)
    FROM bdr.Reactivo r
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM inserted GROUP BY ReactivoId) a ON a.ReactivoId = r.ReactivoId
    LEFT JOIN (SELECT ReactivoId, COUNT(*) AS N FROM deleted  GROUP BY ReactivoId) b ON b.ReactivoId = r.ReactivoId
    WHERE a.ReactivoId IS NOT NULL OR b.ReactivoId IS NOT NULL;

    -- RN-10 / CA-09: un reactivo solo en una evaluacion vigente (error 50033)
    IF EXISTS (
        SELECT 1 FROM inserted i
        WHERE (SELECT COUNT(*)
               FROM bdr.ExamenReactivo er
               JOIN bdr.Examen e ON e.ExamenId = er.ExamenId
               WHERE er.ReactivoId = i.ReactivoId AND e.EstatusExamenId <> 4) > 1)
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50033, N'El reactivo ya forma parte de otra evaluacion vigente.', 1;
    END;
END;
GO
