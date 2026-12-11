# 05 · Mapa del estado actual

Arquitectura y módulos realmente existentes, con la cadena completa front → API → servicio → tabla. Todo lo de este documento está verificado contra el código, no contra la documentación.

---

## 1. Arquitectura general

```
┌──────────────────────────────────────────────────────────────┐
│  web/  ·  React 19 + Vite 8 + TypeScript 6                   │
│  Dos capas de pantallas que coexisten (ver sección 6):       │
│    web/src/sbr/paginas/   diseño nuevo, rutas /sbr/*         │
│    web/src/pages/         diseño anterior, rutas /*          │
│  Compila a  src/BancoReactivos.Api/wwwroot/                  │
└───────────────────────────┬──────────────────────────────────┘
                            │  cookie  sbr.sesion
                            │  HttpOnly · SameSite=Strict · 20 min deslizante
                            ▼
┌──────────────────────────────────────────────────────────────┐
│  src/BancoReactivos.Api/  ·  .NET 10 Minimal API + Dapper    │
│  6 módulos de endpoints, registrados en Program.cs:          │
│    MapAutenticacion · MapReactivos · MapEvaluacion           │
│    MapExamenes · MapAuditoria · MapAdministracion            │
│  Autorización: FallbackPolicy = RequireAuthenticatedUser     │
│    (un endpoint nuevo NUNCA queda público por omisión)       │
│  Sirve también el front desde wwwroot con MapFallbackToFile  │
└──────────┬────────────────────────────────┬──────────────────┘
           │                                │
           ▼                                ▼
┌─────────────────────────┐   ┌──────────────────────────────────┐
│ src/BancoReactivos.     │   │  SQL Server                      │
│ Cifrado/                │   │  BancoReactivos (desarrollo)      │
│ AES-256-GCM             │   │  ReactivosRIMA  (destino real)    │
│ DEK por registro        │   │  16 tablas · 9 vistas             │
│ envuelta por KEK        │   │  14 procedimientos · 15 triggers  │
│ KEK: Azure Key Vault    │   │  Bitácora insert-only             │
│      (prod)             │   │  Concurrencia por rowversion      │
│      archivos (dev)     │   └──────────────────────────────────┘
└─────────────────────────┘
```

**Tecnologías confirmadas:** .NET 10 (`net10.0`), Dapper, `Microsoft.Data.SqlClient`, ClosedXML (exportación XLSX), `Azure.Security.KeyVault.Keys` y `.Secrets`, ASP.NET Core Identity solo para `PasswordHasher`. Front: React 19, Vite 8, React Router, TypeScript 6, oxlint.

**Sin ORM.** Todo el acceso a datos es SQL explícito con Dapper, y la lógica transaccional crítica vive en procedimientos almacenados. Esa decisión explica por qué el modelo de datos y el código están tan acoplados: cambiar una columna obliga a revisar procedimientos, vistas y repositorio.

---

## 2. Módulos existentes, con su cadena completa

### Módulo 1 · Seguridad y sesión

| Capa | Evidencia |
|---|---|
| Front | `web/src/sbr/paginas/Login.tsx`, `web/src/auth.tsx`, `web/src/pages/CambiarPassword.tsx`, `web/src/sbr/MenuCuenta.tsx` |
| API | `POST /api/auth/login` (anónimo, con límite por IP) · `POST /api/auth/logout` · `GET /api/auth/yo` · `POST /api/auth/cambiar-password` |
| Servicio | `Seguridad/ServicioAutenticacion.cs`, `PoliticaContrasena.cs`, `ValidadorSesion.cs` |
| Tablas | `dbo.Usuario`, `dbo.Rol` |
| Pruebas | 10 métodos en `AutenticacionTests.cs` |

Mecanismos reales: bloqueo tras 5 intentos fallidos por 15 minutos; límite de 10 intentos por minuto por IP; `VersionSesion` que invalida sesiones abiertas cuando el ADMIN cambia rol o da de baja; contraseña temporal que bloquea todo salvo `/api/auth` y `/health`; respuesta idéntica para usuario inexistente y contraseña incorrecta.

### Módulo 2 · Reactivos

| Capa | Evidencia |
|---|---|
| Front | `web/src/sbr/paginas/Reactivos.tsx` (listado), `ReactivoFormulario.tsx` (alta y edición), `web/src/pages/reactivos/Detalle.tsx`, `UsoEHistorial.tsx`, `SelectorImagen.tsx` |
| API | `POST /api/reactivos` · `GET /api/reactivos` · `GET /api/reactivos/{id}` · `PUT /api/reactivos/{id}` · `POST /api/reactivos/{id}/baja` · `GET /api/reactivos/siguiente-clave` · `GET /api/reactivos/clave-disponible` · `GET /api/catalogos/areas` |
| Servicio | `Reactivos/ReactivoServicio.cs`, `ReactivoRepositorio.cs`, `ValidadorReactivo.cs`, `SugerenciaClave.cs` |
| Tablas | `dbo.Reactivo`, `dbo.ReactivoRespuesta`, `dbo.CatArea`, `dbo.CatEstatusReactivo` |
| Procedimiento | `usp_InactivarReactivo` |
| Triggers | `trg_Reactivo_Reglas`, `trg_Respuesta_Reglas`, `trg_Reactivo_NoEliminar`, `trg_Reactivo_Bitacora`, `trg_Respuesta_Bitacora` |
| Pruebas | 26 métodos en `ReactivoTests.cs` + 4 en `SugerenciaClaveTests.cs` |

**Lo que este módulo clasifica:** solo `AreaId`. No hay grado, campo formativo, contenido ni PDA. Es el hueco central del que depende todo lo faltante.

**Campos cifrados:** descripción, argumentación, imagen del reactivo, texto e imagen de cada respuesta. Cada uno con su HMAC-SHA256 para detectar alteración sin descifrar, y el `CampoCifrado` como AAD para que un texto cifrado no pueda moverse de campo (hay prueba: `El_contenido_no_puede_moverse_a_otro_campo`).

### Módulo 3 · Evaluación por jueces

| Capa | Evidencia |
|---|---|
| Front | `web/src/sbr/paginas/Asignaciones.tsx`, `JuezBandeja.tsx`, `JuezEvaluar.tsx`; `web/src/pages/asignaciones/Enviar.tsx`, `Seguimiento.tsx`; `web/src/pages/ResultadosReactivo.tsx` |
| API | `POST /api/asignaciones` · `GET /api/asignaciones` · `GET /api/asignaciones/vigentes` · `POST /api/asignaciones/{id}/cancelar` · `POST /api/asignaciones/{id}/reasignar` · `GET /api/juez/reactivos` · `GET /api/juez/asignaciones/{id}` · `PUT /api/juez/asignaciones/{id}` · `POST /api/juez/asignaciones/{id}/concluir` · `GET /api/reactivos/{id}/resultados` · `GET /api/catalogos/dificultades` |
| Servicio | `Evaluacion/EvaluacionServicio.cs` |
| Tablas | `dbo.ReactivoAsignacion`, `dbo.ReactivoEvaluacion`, `dbo.CatGradoDificultad`, `dbo.CatEstatusAsignacion` |
| Procedimientos | `usp_AsignarReactivo`, `usp_CancelarAsignacion`, `usp_GuardarEvaluacion`, `usp_ConcluirEvaluacion`, `usp_RecalcularEstatusReactivo` |
| Vista | `vw_EvaluacionPorJuez` |
| Triggers | `trg_Asignacion_Reglas`, `trg_Evaluacion_Reglas`, `trg_Asignacion_Bitacora`, `trg_Evaluacion_Bitacora` |
| Pruebas | 23 métodos en `EvaluacionTests.cs` |

**Advertencia de nombre:** `GET /api/reactivos/{id}/resultados` y la pantalla «Resultados» son los resultados del **jueceo** (quién dictaminó qué, con qué puntuación y observación, más promedios). **No son análisis psicométrico.** Las clases son `ResultadoJuez` y `ResultadoReactivo` en `Evaluacion/Modelos.cs`.

### Módulo 4 · Exámenes (que el front llama «Evaluaciones»)

| Capa | Evidencia |
|---|---|
| Front | `web/src/pages/examenes/Listado.tsx`, `Formulario.tsx`, `Detalle.tsx`, `Seleccionar.tsx`; `web/src/sbr/paginas/Seleccion.tsx`; `web/src/pages/Utilizados.tsx`, `Resultados.tsx` |
| API | `POST /api/examenes` · `GET /api/examenes` · `GET /api/examenes/{id}` · `PUT /api/examenes/{id}` · `POST /api/examenes/{id}/estatus` · `POST /api/examenes/{id}/cancelar` · `POST /api/examenes/{id}/reactivos` · `DELETE /api/examenes/{id}/reactivos/{reactivoId}` · `PUT /api/examenes/{id}/orden` · `GET /api/reactivos/disponibles` · `GET /api/reactivos/utilizados` |
| Servicio | `Examenes/ExamenServicio.cs` |
| Tablas | `dbo.Examen`, `dbo.ExamenReactivo`, `dbo.CatEstatusExamen`, `dbo.Parametro` |
| Procedimientos | `usp_CrearExamen`, `usp_ActualizarExamen`, `usp_AgregarReactivoExamen`, `usp_QuitarReactivoExamen`, `usp_ReordenarReactivosExamen`, `usp_CambiarEstatusExamen`, `usp_CancelarExamen` |
| Vistas | `vw_ReactivosDisponibles`, `vw_ReactivosUtilizados` |
| Triggers | `trg_Examen_Reglas`, `trg_ExamenReactivo_Uso`, `trg_Examen_Bitacora`, `trg_ExamenReactivo_Bitacora` |
| Pruebas | 17 métodos en `ExamenTests.cs` |

**Nota terminológica que conviene resolver:** la tabla se llama `Examen`, el front dice «Evaluaciones» y el área usuaria dice «cuadernillo». Tres nombres para lo mismo. Y a su vez `ReactivoEvaluacion` significa otra cosa (el dictamen de un juez). Esta ambigüedad ya está en el código y empeorará cuando entren pilotaje y ensamble.

### Módulo 5 · Auditoría y reportes

| Capa | Evidencia |
|---|---|
| Front | `web/src/sbr/paginas/Bitacora.tsx`, `web/src/pages/bitacora/Bitacora.tsx`, `web/src/pages/reportes/Reportes.tsx`, `web/src/sbr/valoresBitacora.ts` |
| API | `GET /api/bitacora` · `GET /api/bitacora/exportar` (csv o xlsx) · `GET /api/reportes/reactivos-por-estatus` · `GET /api/reportes/reactivos-por-area` · `GET /api/reportes/avance-jueces` · `GET /api/reportes/uso` |
| Servicio | `Auditoria/BitacoraServicio.cs`, `ReporteServicio.cs` |
| Tablas | `dbo.Bitacora` |
| Vistas | `vw_Bitacora`, `vw_Rep_ReactivosPorEstatus`, `vw_Rep_ReactivosPorArea`, `vw_Rep_AvanceJuez`, `vw_ReactivoResumen` |
| Trigger | `trg_Bitacora_Inmutable` + `DENY UPDATE, DELETE` al rol de aplicación |
| Pruebas | 12 métodos en `AuditoriaTests.cs` |

La bitácora guarda un renglón por campo cambiado, con el valor anterior y el nuevo **cifrados**. Solo el ADMIN puede pedir el descifrado, y ese descifrado queda él mismo registrado en la bitácora (`Descifrar_y_exportar_dejan_constancia_en_la_bitacora`). Topes de exportación configurables: 50 000 filas, 5 000 si van descifradas.

### Módulo 6 · Administración

| Capa | Evidencia |
|---|---|
| Front | `web/src/pages/admin/Usuarios.tsx`, `Roles.tsx`, `Catalogos.tsx`, `Llaves.tsx` |
| API | 8 rutas bajo `/api/admin/usuarios` · 3 bajo `/roles` · 3 bajo `/areas` · 2 bajo `/dificultades` · 3 bajo `/llaves` · `GET /api/catalogos/estatus` |
| Servicio | `Administracion/UsuarioAdminServicio.cs`, `CatalogoAdminServicio.cs`, `LlaveServicio.cs` |
| Tablas | `dbo.Usuario`, `dbo.Rol`, `dbo.CatArea`, `dbo.CatGradoDificultad`, `dbo.CatLlaveCifrado` |
| Procedimiento | `usp_RotarLlaveCifrado` |
| Vista | `vw_DekPendienteRotacion` |
| Trigger | `trg_Usuario_Bitacora` |
| Pruebas | 24 métodos en `AdministracionTests.cs` |

Todo este grupo exige la política `Admin` (`RequireRole(ADMIN)`) a nivel de `MapGroup`, no endpoint por endpoint.

### Módulo transversal · Cifrado

| | |
|---|---|
| Proyecto | `src/BancoReactivos.Cifrado/` |
| Contratos | `Contratos.cs` con el enum `CampoCifrado`: `ReactivoDescripcion`, `ReactivoImagen`, `RespuestaTexto`, `RespuestaImagen`, `ReactivoArgumentacion` |
| Implementación | `ServicioCifrado.cs` (AES-256-GCM, DEK por registro envuelta por KEK) |
| Proveedores de KEK | `ProveedorLlavesAzureKeyVault.cs` (producción, obligatorio fuera de Desarrollo) · `ProveedorLlavesLocal.cs` (desarrollo, archivos en `.llaves-dev/`) |
| Catálogo | `CatalogoLlavesEnMemoria.cs` + `Api/Infraestructura/LlaveCatalogoSql.cs` |
| Pruebas | 24 métodos (29 casos) en `ServicioCifradoTests.cs` e `IntegracionSqlTests.cs` |

`Program.cs` tiene un seguro explícito: si el entorno no es Desarrollo y el proveedor es `Local` o nulo, la aplicación **no arranca**.

---

## 3. Modelo de datos: las 16 tablas y lo que falta

```
Rol ──< Usuario ──┬──< Reactivo ──┬──< ReactivoRespuesta
                  │               ├──< ReactivoAsignacion ──< ReactivoEvaluacion
                  │               └──< ExamenReactivo >── Examen
                  ├──< Examen
                  └──< Bitacora

Catálogos:  CatArea · CatEstatusReactivo · CatEstatusAsignacion
            CatGradoDificultad · CatEstatusExamen · CatLlaveCifrado · Parametro
```

**Tablas que el proceso descrito necesita y no existen:**

```
Convocatoria · Docente · DocumentoDocente · SolicitudParticipacion
PlantillaCarta · CartaAceptada
CatGrado · CatCampoFormativo · CatContenido · CatPda · CatTema
EncomiendaContenido (contenido/PDA → docente)
RespuestaCampo · IndicadorPsicometrico · Issue
Ensamble · RevisionEnsamble · TablaEspecificaciones
```

Son **17 tablas nuevas** frente a las 16 existentes. Eso da la dimensión real de lo que falta: el modelo de datos tiene que duplicarse.

---

## 4. Lo que está conectado correctamente

Estas verificaciones se hicieron una a una y no encontraron problema:

| Verificación | Resultado |
|---|---|
| Endpoints huérfanos | **Ninguno.** Las 39 rutas de la API son consumidas por el front |
| Procedimientos huérfanos | **Ninguno.** Los 14 `usp_*` definidos en `database/` son exactamente los 14 invocados desde C# |
| Formularios sin persistencia | **Ninguno.** Toda pantalla de captura llega a su endpoint y a su tabla |
| Integridad referencial | **Completa.** Las 16 tablas declaran sus FK. `Bitacora.ReactivoId` es deliberadamente sin FK para conservar la historia, y está comentado como tal en el script |
| Autorización por omisión | **Denegada.** `FallbackPolicy = RequireAuthenticatedUser` en `Program.cs` y toda decisión de rol termina en `_ => false` |
| Secretos versionados | **Ninguno.** `ConnectionStrings` y `VaultUri` vacíos en `appsettings.json`; `.gitignore` cubre `appsettings.Local.json`, `secrets.json`, `.env*`, `.llaves-dev/` y `*.key` |
| Concurrencia | **Resuelta.** `rowversion` en `Reactivo`, con pruebas de dos jueces editando a la vez y dos diseñadores seleccionando el mismo reactivo |
| Cabeceras de seguridad | CSP, `X-Frame-Options: DENY`, `nosniff`, `Referrer-Policy: no-referrer`, `no-store` en todo `/api` |

---

## 5. Módulos y piezas incompletas o desconectadas

| Pieza | Problema | Evidencia |
|---|---|---|
| `database/rima_crear_objetos.sql` | **No incluye el script 017.** La API lee y escribe `ArgumentacionCifrada`, `ArgumentacionHmac` y `GradoDificultadPropuestoId` sin condición. Una instalación nueva de RIMA rompe el alta y el listado | Su encabezado declara ser la concatenación de 002…016; `grep` de las columnas nuevas devuelve 0 |
| `database/017_argumentacion_dificultad.sql` | Empieza con `USE BancoReactivos;`, así que no se puede ejecutar sobre `ReactivosRIMA` sin editarlo | Línea de cabecera del script |
| `web/src/pages/Pendiente.tsx` | **Código muerto.** Nunca se monta: el filtro del menú en `App.tsx` excluye las 9 rutas del menú, y `Pendiente` solo se usa para las rutas que quedan fuera de ese filtro, que son cero | `web/src/App.tsx`, bloque `menu.filter(...)` |
| Argumentación (RT-E04) | Sin prueba automatizada. Es la función más nueva y la única verificada solo a mano | Ningún método de prueba la menciona |
| 111 pruebas de integración | No corren sin `SBR_TEST_CONNECTION`, y dejan datos permanentes porque la bitácora es inmutable | `tests/BancoReactivos.Api.Tests/ApiFixture.cs:17` |
| `GradoDificultadPropuestoId` | Llega hasta la base de datos, pero ningún reporte ni vista lo usa todavía | No aparece en ninguna `vw_*` |
| `CatArea` | Hace de disciplina sin llamarse así, y su valor sembrado `General` no es una disciplina | `database/003_indices_catalogos.sql:60` |

---

## 6. El punto estructural: dos capas de front coexistiendo

Esto no es un defecto, es una migración a medias, y conviene tenerlo presente antes de agregar pantallas.

```
web/src/App.tsx
 ├── /sbr/*     →  RutasSbr.tsx   →  web/src/sbr/paginas/    (diseño nuevo)
 │                 Reactivos · ReactivoFormulario · Asignaciones
 │                 Bitacora · Inicio · JuezBandeja · JuezEvaluar · Seleccion · Login
 │
 └── /*         →  Marco + Diseno →  web/src/pages/          (diseño anterior)
                   examenes/ · admin/ · reportes/ · reactivos/Detalle
                   Utilizados · Resultados · CambiarPassword
```

Las rutas antiguas que ya tienen pantalla nueva **redirigen**: `/reactivos` → `/sbr/reactivos`, `/asignaciones` → `/sbr/asignaciones`, `/bitacora` → `/sbr/bitacora`, `/juez` → `/sbr/juez`, `/login` → `/sbr/login`. Desde el commit del 28 de octubre las dos capas comparten el mismo marco visual (`Marco.tsx` monta `MarcoSbr`), así que el usuario no nota el cambio.

**Lo que esto implica para el trabajo nuevo:** hay nombres duplicados (`Reactivos.tsx` existe en las dos capas, `Bitacora.tsx` también) y el riesgo real de arreglar una pantalla y no la otra. Ya ocurrió: `web/src/pages/reactivos/Formulario.tsx` tuvo que eliminarse porque era código muerto que rompía la compilación al agregarle los campos nuevos. **Las pantallas nuevas deben ir en `web/src/sbr/paginas/`.**

---

## 7. Base de datos: desarrollo y destino real

| | Desarrollo | Destino real |
|---|---|---|
| Nombre | `BancoReactivos` | `ReactivosRIMA` |
| Motor | SQL Server LocalDB | SQL Server del servidor |
| Scripts | `001` a `017`, en orden | `rima_crear_objetos.sql` + `rima_datos_iniciales.sql` + `rima_usuarios_iniciales.sql` |
| Cifrado | Proveedor `Local`, llaves en `.llaves-dev/` | Azure Key Vault, obligatorio |
| Cadena de conexión | `appsettings.Development.json` | Variable de entorno `ConnectionStrings__BancoReactivos` |

**Dos trampas conocidas en el despliegue:**

1. Los scripts contienen `ñ` (el rol es `DISEÑADOR`). Hay que ejecutarlos con `sqlcmd -f 65001` o guardarlos en UTF-8 con BOM; si no, el `Ñ` se corrompe y el rol queda inservible.
2. `rima_crear_objetos.sql` no incluye 017 — ver sección 5. **Esto hay que arreglarlo antes del siguiente despliegue.**

---

## 8. Despliegue

```
web/  ──npm run build──►  src/BancoReactivos.Api/wwwroot/
                                      │
src/BancoReactivos.Api/ ──dotnet publish -r win-x64 --self-contained──►  publicar/
                                      │
                                      ▼
                    IIS · AspNetCoreModuleV2 · hostingModel="inprocess"
                    https://bancoreactivospruebas.seg.guanajuato.gob.mx
```

**Estado conocido del servidor de pruebas:** el sitio responde 404 con la cabecera `Server: Microsoft-HTTPAPI/2.0`, lo que significa que el binding de IIS no existe o no apunta a la carpeta correcta. Los archivos están en su lugar y el DNS resuelve. Es un pendiente de infraestructura, no del código.

**En desarrollo** Vite corre en 5173 y hace proxy de `/api` y `/health` a `localhost:5235`, así que el front se trabaja con recarga en caliente contra la API real.

---

## 9. Cobertura de pruebas, por módulo

Métodos de prueba por archivo, contando `[Fact]`, `[Theory]`, `[SkippableFact]` y `[SkippableTheory]`:

| Archivo | Módulo | Métodos |
|---|---|---:|
| `ServicioCifradoTests.cs` | Cifrado (unitarias) | 21 |
| `IntegracionSqlTests.cs` | Cifrado (integración SQL) | 3 |
| `ReactivoTests.cs` | Reactivos | 26 |
| `AdministracionTests.cs` | Administración | 24 |
| `EvaluacionTests.cs` | Evaluación / jueces | 23 |
| `ExamenTests.cs` | Exámenes | 17 |
| `AuditoriaTests.cs` | Auditoría | 12 |
| `AutenticacionTests.cs` | Autenticación | 10 |
| `SugerenciaClaveTests.cs` | Sugerencia de clave | 4 |
| **Total** | | **140** |

Esos 140 métodos producen **167 casos** al ejecutarse, porque los `[Theory]` se expanden en varios. Resultado medido con `dotnet test BancoReactivos.slnx --no-build -v minimal`:

```
Cifrado.Tests:  26 superadas,   3 omitidas,  29 total
Api.Tests:      27 superadas, 111 omitidas, 138 total
Con error: 0
```

**53 casos se ejecutan sin base de datos; 114 se omiten.** El 68 % de los casos usa el atributo `[SkippableFact]`, que los omite cuando no está definida `SBR_TEST_CONNECTION`. No se corrieron en esta auditoría y no afirmo nada sobre lo que verifican.
