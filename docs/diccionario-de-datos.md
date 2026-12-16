# Diccionario de datos — Sistema de Banco de Reactivos

Versión 2.2 (corresponde a `database/002_tablas.sql` más las migraciones 015 y 017, EDT octubre/2026 y Diagrama ER). Reemplaza al diccionario v1.1, que describía el contenido en claro, guardaba el nombre de los archivos de imagen y no incluía el rol DISEÑADOR.

PK = llave primaria · FK = llave foránea · UQ = única. Esquema `dbo`. **La base de datos nunca recibe contenido en claro de descripciones, textos ni imágenes (RN-15).**

## Seguridad

### dbo.Rol
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| RolId | int IDENTITY | NO | PK |
| Clave | varchar(20) | NO | UQ. ADMIN (Administrador general), CAPT (Elaborador de reactivos y revisor par), ELAB (solo elaborador), REVPAR (solo revisor par), JUEZ, DISEÑADOR. ELAB y REVPAR desde el script 026 |
| Nombre | nvarchar(60) | NO | Nombre del rol |
| Descripcion | nvarchar(250) | SÍ | Funciones del rol |
| Activo | bit | NO | Default 1 |
| FechaCreacion | datetime2(0) | NO | Default SYSDATETIME() |

### dbo.Usuario
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| UsuarioId | int IDENTITY | NO | PK |
| RolId | int | NO | FK → Rol |
| NombreUsuario | nvarchar(50) | NO | UQ. Cuenta de acceso |
| Nombre / ApellidoPaterno | nvarchar(80) | NO | |
| ApellidoMaterno | nvarchar(80) | SÍ | |
| Correo | nvarchar(150) | NO | UQ |
| PasswordHash | nvarchar(255) | NO | Hash con sal (PBKDF2); nunca texto plano ni en bitácora |
| IntentosFallidos | tinyint | NO | Default 0. Bloqueo por intentos fallidos |
| BloqueadoHasta | datetime2(0) | SÍ | Fin del bloqueo |
| DebeCambiarPassword | bit | NO | 1 = clave temporal asignada por el administrador |
| VersionSesion | int | NO | Sube con baja, cambio de rol o restablecimiento; invalida sesiones abiertas |
| Activo | bit | NO | Baja lógica. Default 1 |
| UltimoAcceso | datetime2(0) | SÍ | |
| FechaCreacion | datetime2(0) | NO | |

## Catálogos

| Tabla | Columnas | Valores |
|---|---|---|
| **CatArea** | AreaId int IDENTITY PK; Clave varchar(20) UQ; Nombre nvarchar(120); Activo bit | General (GEN) y las que defina la organización |
| **CatEstatusReactivo** | EstatusReactivoId tinyint PK; Clave varchar(20) UQ; Nombre nvarchar(60) | 1 Registrado, 2 En jueceo, 3 Validado, 4 Inactivo, 5 Revisado, 6 Piloteado, 7 No validado (script 026; antes 2 En evaluación y 3 Evaluado) |
| **CatEstatusAsignacion** | EstatusAsignacionId tinyint PK; Clave UQ; Nombre | 1 Asignado, 2 En evaluación, 3 Evaluado, 4 Cancelado (nombres corregidos por el script 016) |
| **CatGradoDificultad** | GradoDificultadId tinyint PK; Valor tinyint UQ; Nombre nvarchar(60) | 1 Muy fácil … 5 Muy difícil |
| **CatEstatusExamen** | EstatusExamenId tinyint PK; Clave UQ; Nombre | 1 Borrador, 2 Programado, 3 Aplicado, 4 Cancelado |
| **CatEtapaExamen** | EtapaExamenId tinyint PK; Clave UQ; Nombre | 0 Ensamble 0, 1 Pilotaje, 2 Jueceo, 3 Ensamble 1 (script 026) |
| **CatEstatusRevisionPar** | EstatusRevisionParId tinyint PK; Clave UQ; Nombre | 1 Asignada, 2 Aprobada, 3 Devuelta con observaciones, 4 Cancelada (script 026) |

### dbo.CatLlaveCifrado
Metadatos de las llaves maestras (KEK). El material de la llave vive en Azure Key Vault, nunca aquí.
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| LlaveCifradoId | smallint IDENTITY | NO | PK |
| Alias | nvarchar(150) | NO | UQ. Identificador/versión de la llave en el almacén |
| Algoritmo | varchar(30) | NO | Default AES-256-GCM |
| Activa | bit | NO | Solo una llave activa a la vez (índice único filtrado) |
| FechaCreacion | datetime2(0) | NO | |
| FechaRetiro | datetime2(0) | SÍ | Rotación (RF-26) |

### dbo.Parametro
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| Clave | varchar(60) | NO | PK |
| Valor | nvarchar(200) | NO | |
| Descripcion | nvarchar(250) | SÍ | |

Parámetro vigente: `EXAMEN_CANCELAR_APLICADO` (default **0**: no se cancelan evaluaciones Aplicadas, CU-06; 1 lo permite).

## Reactivos y respuestas (contenido cifrado)

### dbo.Reactivo
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| ReactivoId | int IDENTITY | NO | PK |
| Clave | nvarchar(30) | NO | UQ (RN-01). En claro: metadato |
| AreaId | int | NO | FK → CatArea. En claro |
| DescripcionCifrada | varbinary(max) | NO | **Cifrada** (AES-256-GCM: versión + nonce + texto + etiqueta) |
| DescripcionHmac | binary(32) | NO | HMAC-SHA256 del texto en claro; detecta cambios sin descifrar |
| ArgumentacionCifrada | varbinary(max) | SÍ | **Cifrada**. Sustento de la respuesta correcta (script 017). Nula solo en reactivos anteriores a ese script: la API la exige al guardar |
| ArgumentacionHmac | binary(32) | SÍ | Las dos columnas van juntas o ambas nulas (CK_Reactivo_Argumentacion) |
| GradoDificultadPropuestoId | tinyint | SÍ | FK → CatGradoDificultad. Dificultad que **propone** quien captura (script 017); la que dictamina cada juez vive en ReactivoEvaluacion |
| ImagenCifrada | varbinary(max) | SÍ | **Cifrada**. Una imagen por reactivo |
| ImagenTipoMime | varchar(100) | SÍ | image/png, image/jpeg, image/gif. No se guarda el nombre del archivo |
| ImagenHmac | binary(32) | SÍ | Las tres columnas de imagen van juntas o todas nulas (CK_Reactivo_Imagen) |
| DekCifrada | varbinary(512) | NO | Llave de datos envuelta con la KEK |
| LlaveCifradoId | smallint | NO | FK → CatLlaveCifrado (KEK que envuelve la DEK) |
| EstatusReactivoId | tinyint | NO | FK → CatEstatusReactivo. Default 1 |
| CicloActual | smallint | NO | Ciclo de evaluación vigente. Default 1; sube cuando un Evaluado vuelve a Registrado (RN-12) |
| VecesUtilizado | int | NO | Default 0, ≥ 0. Lo mantiene `trg_ExamenReactivo_Uso` |
| CreadoPorUsuarioId | int | NO | FK → Usuario |
| FechaCreacion | datetime2(0) | NO | |
| RowVer | rowversion | NO | Concurrencia optimista |

### dbo.ReactivoRespuesta
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| RespuestaId | int IDENTITY | NO | PK |
| ReactivoId | int | NO | FK → Reactivo. UQ con Orden |
| Orden | tinyint | NO | Inciso (1, 2, 3…) |
| TextoCifrado | varbinary(max) | SÍ | **Cifrado** |
| TextoHmac | binary(32) | SÍ | Nulo si y solo si TextoCifrado es nulo |
| ImagenCifrada | varbinary(max) | SÍ | **Cifrada**. Una imagen por respuesta |
| ImagenTipoMime | varchar(100) | SÍ | |
| ImagenHmac | binary(32) | SÍ | Imagen: las tres columnas juntas o nulas |
| DekCifrada | varbinary(512) | NO | DEK propia de la respuesta, envuelta con la KEK |
| LlaveCifradoId | smallint | NO | FK → CatLlaveCifrado |
| EsCorrecta | bit | NO | Default 0. En claro |
| FechaCreacion | datetime2(0) | NO | |

Restricción RN-16 / CA-13: debe existir texto, imagen o ambos (CK_Respuesta_TextoOImagen).

## Asignación y evaluación del juez

### dbo.ReactivoAsignacion
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| AsignacionId | int IDENTITY | NO | PK |
| ReactivoId | int | NO | FK → Reactivo |
| JuezUsuarioId | int | NO | FK → Usuario (rol JUEZ) |
| AsignadoPorUsuarioId | int | NO | FK → Usuario (ADMIN) |
| Ciclo | smallint | NO | UQ con ReactivoId y JuezUsuarioId (RN-04) |
| FechaAsignacion | datetime2(0) | NO | |
| FechaLimite | date | SÍ | Opcional |
| EstatusAsignacionId | tinyint | NO | FK → CatEstatusAsignacion. Default 1 |
| FechaConclusion | datetime2(0) | SÍ | Obligatoria si el estatus es 3 |
| Indicaciones | nvarchar(500) | SÍ | Indicaciones del administrador para el juez; en claro (script 015) |

### dbo.ReactivoEvaluacion
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| EvaluacionId | int IDENTITY | NO | PK |
| AsignacionId | int | NO | FK → ReactivoAsignacion. UQ (1:1) |
| GradoDificultadId | tinyint | SÍ | FK → CatGradoDificultad. Obligatorio para concluir |
| Puntuacion | decimal(4,2) | SÍ | 0 a 10. Obligatoria para concluir |
| Observacion | nvarchar(2000) | SÍ | En claro en esta versión |
| FechaCreacion | datetime2(0) | NO | |
| FechaActualizacion | datetime2(0) | SÍ | |

### dbo.RevisionPar
Revisión par (script 026). El ADMIN asigna un reactivo Registrado a un revisor par que no es su autor; el revisor no ve quién lo elaboró y no edita.
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| RevisionParId | int IDENTITY | NO | PK |
| ReactivoId | int | NO | FK → Reactivo. Solo una revisión pendiente por reactivo (índice único filtrado `UX_RevisionPar_Pendiente`) |
| RevisorUsuarioId | int | NO | FK → Usuario; rol CAPT o REVPAR y distinto del autor (`trg_RevisionPar_Reglas`) |
| AsignadoPorUsuarioId | int | NO | FK → Usuario (ADMIN) |
| Ciclo | smallint | NO | Ciclo del reactivo al asignar |
| EstatusRevisionParId | tinyint | NO | FK → CatEstatusRevisionPar. Default 1. Aprobada → reactivo Revisado; Devuelta → sigue Registrado |
| FechaAsignacion | datetime2(0) | NO | Default SYSDATETIME() |
| FechaLimite | date | SÍ | |
| FechaConclusion | datetime2(0) | SÍ | |
| Observaciones | nvarchar(2000) | SÍ | Comentarios de trabajo del revisor (obligatorias al devolver) |

### dbo.Aviso
Avisos dentro del sistema (script 027): campana del encabezado y aviso al entrar. Los crea el trigger `trg_RevisionPar_Avisos` en la misma transacción que la revisión par. No se envían correos. El aviso al elaborador no dice quién revisó y el aviso al revisor no dice quién elaboró.
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| AvisoId | int IDENTITY | NO | PK |
| UsuarioId | int | NO | FK → Usuario. Destinatario: solo él lo ve |
| Tipo | varchar(30) | NO | CHECK: `REVISION_ASIGNADA` y `REVISION_CANCELADA` (al revisor), `REVISION_APROBADA` y `REVISION_DEVUELTA` (al autor del reactivo), `REVISION_CORREGIDA` (a cada ADMIN activo, una vez por devolución, cuando el elaborador corrige el reactivo; la crea `trg_ReactivoVersion_Avisos`) |
| ReactivoId | int | SÍ | FK → Reactivo |
| RevisionParId | int | SÍ | FK → RevisionPar |
| Mensaje | nvarchar(300) | NO | Texto que se muestra (incluye la clave del reactivo) |
| FechaCreacion | datetime2(0) | NO | Default SYSDATETIME() |
| FechaLectura | datetime2(0) | SÍ | NULL = sin leer. Se llena al abrirlo, con «Marcar todos como leídos», o solo: el de asignación cuando la revisión se concluye o se cancela, y los de devolución y corrección cuando el reactivo se vuelve a enviar a revisión |

`dbo.fn_ReactivosPorRevisar()` (script 027) devuelve los reactivos que faltan por enviar a revisión par, con `Motivo` NUEVO, CORREGIDO (devuelto y editado después) o EDITADO (aprobado, editado por el ADMIN y de vuelta en Registrado). Excluye los que tienen revisión pendiente, los devueltos aún sin corregir y los que no cumplen 2 respuestas y 1 correcta. Alimenta el aviso de pendientes del ADMIN y el filtro `porRevisar` de `GET /api/reactivos`; no se guarda.

`dbo.fn_ColaboradoresInstrumento(@ReactivoId)` (script 028) devuelve quién colaboró en el instrumento del reactivo: el autor (`ELABORADOR`) y los revisores par con revisión no cancelada (`REVISOR_PAR`) del reactivo y de los demás reactivos de sus evaluaciones vigentes. La usa el trigger `trg_Asignacion_ConflictoJuez` de `dbo.ReactivoAsignacion`, que rechaza con el error 50046 asignar (o reasignar, o reabrir) un reactivo a un juez que aparezca ahí: los jueces pueden ser elaboradores, pero no juecean instrumentos en los que colaboraron (reunión del 15/12/2026).

### dbo.UsuarioRolAdicional (script 029)

Roles adicionales de un usuario, además de su rol principal (`dbo.Usuario.RolId`, que decide la pantalla de inicio). Un usuario puede ser, por ejemplo, Elaborador y Juez a la vez.

| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| UsuarioId | int | NO | PK, FK a `dbo.Usuario`. |
| RolId | int | NO | PK, FK a `dbo.Rol`. No puede ser el rol principal (error 50047). |
| FechaAsignacion | datetime2(0) | NO | Cuándo se dio el rol. |
| AsignadoPorUsuarioId | int | SÍ | ADMIN que lo asignó. |

El trigger `trg_UsuarioRolAdicional_Reglas` rechaza un rol adicional igual al principal (50047) y registra los cambios en la bitácora (Entidad `Usuario`, Campo `RolAdicional`); `trg_Usuario_RolPrincipal` quita el adicional que coincida cuando cambia el rol principal. `dbo.fn_UsuarioTieneRol` considera el rol principal y los adicionales activos, y `dbo.fn_RolesUsuario(@UsuarioId)` devuelve todos los roles del usuario con `EsPrincipal`. El inicio de sesión lleva todos los roles activos; al cambiarlos se cierra la sesión del usuario.

## Evaluaciones (exámenes)

### dbo.Examen
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| ExamenId | int IDENTITY | NO | PK |
| Clave | nvarchar(30) | NO | UQ |
| Nombre | nvarchar(150) | NO | |
| Descripcion | nvarchar(500) | SÍ | |
| FechaAplicacion | date | SÍ | |
| EstatusExamenId | tinyint | NO | FK → CatEstatusExamen. Default 1. Programar y aplicar solo en Ensamble 1 |
| EtapaExamenId | tinyint | NO | FK → CatEtapaExamen. Default 0. La avanza el ADMIN con `usp_AvanzarEtapaExamen` (script 026; las evaluaciones anteriores quedaron en 3) |
| CreadoPorUsuarioId | int | NO | FK → Usuario; debe tener rol **DISEÑADOR** (RN-09) |
| FechaCreacion | datetime2(0) | NO | |
| FechaCancelacion | datetime2(0) | SÍ | |

### dbo.ExamenReactivo
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| ExamenReactivoId | int IDENTITY | NO | PK |
| ExamenId | int | NO | FK → Examen. UQ con ReactivoId |
| ReactivoId | int | NO | FK → Reactivo (debe estar Evaluado) |
| Orden | smallint | SÍ | Posición en el examen |
| SeleccionadoPorUsuarioId | int | NO | FK → Usuario (DISEÑADOR) |
| FechaSeleccion | datetime2(0) | NO | |

## Auditoría

### dbo.Bitacora
Solo inserción (`trg_Bitacora_Inmutable` rechaza UPDATE y DELETE; además el rol de la aplicación tiene DENY). Una fila por campo modificado.
| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| BitacoraId | bigint IDENTITY | NO | PK |
| FechaHora | datetime2(3) | NO | |
| UsuarioId | int | SÍ | FK → Usuario; viene de `SESSION_CONTEXT('UsuarioId')` |
| Entidad | varchar(40) | NO | Tabla afectada |
| EntidadId | int | NO | Id del registro |
| ReactivoId | int | SÍ | Reactivo relacionado (sin FK: conserva la historia) |
| Accion | varchar(25) | NO | INSERT, UPDATE, DELETE, ASIGNACION, ESTATUS, SELECCION_EXAMEN, QUITAR_EXAMEN, ORDEN_EXAMEN, ROTACION_LLAVE, DESCIFRAR_BITACORA, EXPORTAR_BITACORA |
| Campo | nvarchar(100) | SÍ | Campo modificado |
| ValorAnterior / ValorNuevo | nvarchar(max) | SÍ | Texto cifrado en hexadecimal; imágenes solo como HMAC |
| Equipo | nvarchar(128) | SÍ | HOST_NAME() |

## Relaciones
| Padre | Hija | Llave foránea |
|---|---|---|
| Rol | Usuario | RolId |
| CatArea | Reactivo | AreaId |
| CatEstatusReactivo | Reactivo | EstatusReactivoId |
| CatGradoDificultad | Reactivo | GradoDificultadPropuestoId |
| CatLlaveCifrado | Reactivo, ReactivoRespuesta | LlaveCifradoId |
| Usuario | Reactivo | CreadoPorUsuarioId |
| Reactivo | ReactivoRespuesta | ReactivoId |
| Reactivo | ReactivoAsignacion | ReactivoId |
| Usuario | ReactivoAsignacion | JuezUsuarioId, AsignadoPorUsuarioId |
| CatEstatusAsignacion | ReactivoAsignacion | EstatusAsignacionId |
| ReactivoAsignacion | ReactivoEvaluacion (1:1) | AsignacionId |
| CatGradoDificultad | ReactivoEvaluacion | GradoDificultadId |
| CatEstatusExamen | Examen | EstatusExamenId |
| Usuario | Examen | CreadoPorUsuarioId |
| Examen / Reactivo / Usuario | ExamenReactivo | ExamenId / ReactivoId / SeleccionadoPorUsuarioId |
| Usuario | Bitacora | UsuarioId |

Reactivo–Examen y Reactivo–Juez son de muchos a muchos mediante ExamenReactivo y ReactivoAsignacion.

## Datos iniciales
Roles: ADMIN, CAPT, JUEZ, DISEÑADOR · estatus de reactivo, asignación y examen y escala de dificultad 1–5 (ver arriba) · área GEN · parámetro `EXAMEN_CANCELAR_APLICADO = 0`.
