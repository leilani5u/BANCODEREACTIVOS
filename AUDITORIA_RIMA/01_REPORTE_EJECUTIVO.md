# 01 · Reporte ejecutivo

**Auditoría del Sistema de Banco de Reactivos (SBR) frente a los requerimientos de la reunión del 19 de noviembre de 2026**

| | |
|---|---|
| Fecha de la auditoría | 23 de noviembre de 2026 |
| Repositorio auditado | `c:\Users\a_barrientos.m\REACTIVOS BY BOB`, rama `main`, último commit `f0e0871` |
| Fuente de requerimientos | `REUNION REACTIVOS.txt` (transcripción de la grabación del 19/11/2026) |
| Código inspeccionado | 34 archivos `.cs` de la API, 2 proyectos de pruebas, 68 archivos `.ts`/`.tsx` del front, 19 scripts SQL |
| Pruebas ejecutadas | Sí — ver «Pruebas realmente ejecutadas» más abajo |

---

## 1. Conclusión en una frase

**El sistema construido es un banco de reactivos con jueceo; el proceso que describió el área usuaria en la reunión es un ciclo editorial completo de RIMA. El sistema cubre bien la parte central de ese ciclo —capturar un reactivo, mandarlo a jueces, dictaminarlo y meterlo en un instrumento— y no cubre nada de lo que ocurre antes (convocatoria, registro y validación de docentes, asignación de contenidos y PDA) ni nada de lo que ocurre después (pilotaje, análisis psicométrico, ensamble, tabla de especificaciones, publicación).**

---

## 2. Estado general

El proyecto **no es un prototipo**: es un sistema construido con cuidado, que compila sin advertencias, tiene 167 pruebas automatizadas, cifrado de contenido por registro, bitácora inmutable y control de concurrencia. Esa calidad es real y está verificada en esta auditoría.

El problema no es de calidad, es de **alcance**. El modelo de datos tiene 16 tablas y **ninguna** representa a un docente elaborador, un grado escolar, un contenido curricular, un PDA, un campo formativo, un temario, un pilotaje, un resultado psicométrico ni una carta de confidencialidad. La búsqueda de esos términos en todo el código fuente, el front y los scripts SQL devuelve **cero coincidencias**:

```
convocatoria 0   docente 0      elaborador 0    CBE 0           probatorio 0
confidencialidad 0              campo formativo 0               disciplina 0
temario 0        pilotaje 0     psicometric 0   Cronbach 0      CONALITEG 0
especificacion 0 micrositio 0   cuadernillo 0   ensamble 0      PDA 0
media de aciertos 0             RIMA 0          contenido curricular 0
```

*(Búsqueda sobre `src/`, `web/src/` y `database/` en `.cs`, `.ts`, `.tsx`, `.sql`, `.json`, excluyendo `obj/`.)*

---

## 3. Qué módulos existen y en qué estado están

| Módulo | Existe | Estado real | Evidencia principal |
|---|---|---|---|
| Autenticación y sesión | Sí | **Desarrollado** | `src/BancoReactivos.Api/Seguridad/`, 11 pruebas de integración |
| Administración de usuarios y roles | Sí | **Desarrollado** | `Administracion/AdministracionEndpoints.cs`, `web/src/pages/admin/` |
| Catálogos (áreas, dificultad, llaves) | Sí | **Desarrollado** | `Administracion/CatalogoAdminServicio.cs` |
| Captura de reactivos con cifrado | Sí | **Desarrollado** | `Reactivos/`, `web/src/sbr/paginas/ReactivoFormulario.tsx` |
| Argumentación de la respuesta | Sí | **Desarrollado, con riesgo de despliegue** | `database/017_argumentacion_dificultad.sql` — ver riesgo R1 |
| Envío a jueces y seguimiento | Sí | **Desarrollado** | `Evaluacion/`, `web/src/sbr/paginas/Asignaciones.tsx` |
| Jueceo (dictamen de dificultad y puntuación) | Sí | **Desarrollado** | `Evaluacion/EvaluacionServicio.cs`, `web/src/sbr/paginas/JuezEvaluar.tsx` |
| Resultados por reactivo | Sí | **Desarrollado** | `GET /api/reactivos/{id}/resultados`, `web/src/pages/ResultadosReactivo.tsx` |
| Armado de instrumentos («Evaluaciones») | Sí | **Desarrollado** | `Examenes/`, `web/src/sbr/paginas/Seleccion.tsx` |
| Bitácora y exportación | Sí | **Desarrollado** | `Auditoria/`, triggers `trg_*_Bitacora` |
| Reportes operativos | Sí | **Desarrollado** | `Auditoria/ReporteServicio.cs`, 4 vistas `vw_Rep_*` |
| Rotación de llaves de cifrado | Sí | **Desarrollado** | `usp_RotarLlaveCifrado`, `Administracion/LlaveServicio.cs` |
| Convocatoria y registro de docentes | **No** | **Ausente** | — |
| Validación de perfiles de docentes | **No** | **Ausente** | — |
| Carta de confidencialidad | **No** | **Ausente** | — |
| Grados, contenidos, PDA, campos formativos | **No** | **Ausente** | — |
| Temarios | **No** | **Ausente** | — |
| Pilotaje | **No** | **Ausente** | — |
| Análisis psicométrico | **No** | **Ausente** | — |
| Tabla de especificaciones | **No** | **Ausente** | — |
| Ensamble y publicación | **No** | **Ausente** | — |
| Integración con CONALITEG | **No** | **Ausente** | — |

---

## 4. Avance medido, con su denominador explícito

De la transcripción extraje **77 requerimientos** individuales (matriz completa en `02_MATRIZ_REQUERIMIENTOS.csv`). Repartidos por estado:

| Estado | Cantidad | % de 77 |
|---|---:|---:|
| IMPLEMENTADO | 9 | 11.7 % |
| PARCIAL | 14 | 18.2 % |
| EN CONFLICTO | 2 | 2.6 % |
| POR CONFIRMAR | 3 | 3.9 % |
| NO VERIFICABLE | 1 | 1.3 % |
| FALTANTE | 48 | 62.3 % |

Por módulo: A·9, B·6, C·5, D·9, E·14, F·6, G·2, H·6, I·7, J·7, K·5, L·1.
Por prioridad: ALTA·38, MEDIA·26, BAJA·5, sin prioridad (ya resueltos)·8.

**Cómo se calcula:** el denominador son los 77 requerimientos que la transcripción enuncia. Un requerimiento cuenta como IMPLEMENTADO solo si encontré las cuatro capas (base de datos, backend, API y front) y además hay una prueba o una comprobación en ejecución. No conté como avance la documentación.

**Lectura honesta de ese número:** el 11.7 % subestima el trabajo hecho y el 62.3 % faltante lo exagera, porque los 77 requerimientos no son del mismo tamaño. Los 9 implementados son los más costosos del sistema (cifrado por registro, concurrencia, bitácora inmutable). Pero los 48 faltantes incluyen **cinco módulos enteros que no existen** (registro de docentes, catálogos curriculares, pilotaje, psicométrico, tabla de especificaciones), y cada uno es comparable en esfuerzo a todo el módulo de reactivos ya construido. **Si hay que elegir un solo número, el honesto es: el sistema cubre una de las ocho etapas del proceso que describió el área usuaria.**

---

## 5. Las ocho etapas del proceso descrito, y dónde está el sistema

```
1. Convocatoria y registro de docentes          ──  AUSENTE
2. Validación de perfiles y alta de usuario     ──  AUSENTE (el alta existe, manual y por ADMIN)
3. Carta de confidencialidad y cédula           ──  AUSENTE
4. Asignación de contenido y PDA por docente    ──  AUSENTE
5. Elaboración del reactivo                     ──  CUBIERTA  ◄── aquí está el sistema
6. Jueceo / revisión cualitativa                ──  CUBIERTA  ◄──
7. Pilotaje + análisis psicométrico             ──  AUSENTE
8. Ensamble, tabla de especificaciones, publicación ── AUSENTE
```

---

## 6. Principales riesgos

### R1 · El script de despliegue de RIMA no incluye la última migración — ALTO

`database/rima_crear_objetos.sql` es el script que se entrega al DBA para crear los objetos en la base real `ReactivosRIMA`. Su propio encabezado dice que es *«la concatenación de 002, 003, 004, 005, 007, 011, 012, 013, 015, 016»* — **no incluye 017**. Verificado:

```
grep -c "Argumentacion|GradoDificultadPropuesto" database/rima_crear_objetos.sql  →  0
```

Pero la API ya **lee y escribe** esas columnas de forma incondicional ([ReactivoRepositorio.cs:14-15, 69-70, 87-88](../src/BancoReactivos.Api/Reactivos/ReactivoRepositorio.cs#L14)). Una instalación nueva de RIMA con ese script produce una API que **falla en el alta y en el listado de reactivos**. Agravante: `017_argumentacion_dificultad.sql` empieza con `USE BancoReactivos;`, así que tal como está **no se puede ejecutar sobre `ReactivosRIMA`** sin editar esa línea.

### R2 · La escala de dificultad del sistema contradice la decisión del área — ALTO

El área usuaria decidió en la reunión [00:17:59]: *«Si lo hacemos con letra, es F, M o D. Fácil, medio o difícil… A nosotros nos funciona en los comités con letra.»*

El sistema tiene cinco grados numéricos (`Muy fácil`, `Fácil`, `Media`, `Difícil`, `Muy difícil`), confirmado en vivo contra `GET /api/catalogos/dificultades`. La migración no es un simple `UPDATE` de nombres: `CatGradoDificultad` **no tiene columna `Activo`**, así que no hay forma de ocultar los grados que sobran, y los jueces ya dictaminaron reactivos con cuatro de los cinco valores. Hay que decidir qué pasa con esos dictámenes antes de tocar el catálogo.

### R3 · El modelo de datos no tiene dónde colgar lo académico — ALTO

`Reactivo` solo clasifica por `AreaId`. No existen `Grado`, `CampoFormativo`, `Contenido` ni `PDA`. La transcripción es tajante en que esto no es opcional [00:02:xx]: *«Todos los reactivos tienen que tener identificado un contenido y un PDA.»* Sin esas cuatro dimensiones **la tabla de especificaciones no se puede generar**, y esa tabla es, en palabras del área, *«uno de los productos que nosotros tenemos para los docentes»* y *«un producto final»* que se publica en el micrositio. Es decir: el entregable que el área considera el resultado del proceso es hoy imposible de producir.

### R4 · El módulo psicométrico no está especificado lo suficiente para construirlo — MEDIO

La reunión da umbrales (`alfa < 0.7` → análisis profundo; `alfa ≥ 0.8` → indicado; media de aciertos ≈ 90 % → descartar; 1–2 issues → revisar, 3–4 issues → descartar) pero **no define qué es un «issue»**, ni de qué formato llega la base de ceros y unos, ni cómo se vincula una respuesta de campo con un `ReactivoId`. El área ya envió un ejemplo de psicométricos [00:33:43 «Ah, ya lo envió»] que **no está en el repositorio**. Construir este módulo sin ese archivo significaría inventar reglas de negocio.

### R5 · El rol nuevo no se puede crear solo con datos — MEDIO

El área nombró un rol nuevo: *«Validador de los entes»* [00:30:22]. El sistema **sí permite** dar de alta un rol (`POST /api/admin/roles`), pero la autorización está escrita en código contra cuatro constantes (`ADMIN`, `CAPT`, `JUEZ`, `DISEÑADOR` en [Seguridad/Usuario.cs:5-11](../src/BancoReactivos.Api/Seguridad/Usuario.cs#L5)) y toda decisión termina en `_ => false` ([ReactivoServicio.cs:349](../src/BancoReactivos.Api/Reactivos/ReactivoServicio.cs#L349)). Un rol nuevo entra al sistema **sin permiso alguno**. Es seguro, pero significa que agregar el validador es trabajo de programación, no de configuración.

### R6 · El docente elaborador no es el capturista que el sistema modela — MEDIO

El rol `CAPT` es un capturista interno. El docente de la transcripción es externo, se registra él mismo, sube documentos, firma una carta, participa en uno o dos grados y solo puede elaborar sobre los contenidos que se le asignaron. `Usuario` no tiene grado, ni documentos, ni estado de validación, ni carta. Reutilizar `CAPT` tal cual deja fuera todas esas restricciones.

### R7 · 111 de las 167 pruebas no se ejecutan en el ciclo normal — MEDIO

Las pruebas de integración se omiten sin la variable `SBR_TEST_CONNECTION`. Peor: `tests/BancoReactivos.Api.Tests/ApiFixture.cs:17` advierte que *«los datos de prueba se conservan»* y la bitácora es inmutable por diseño, así que correrlas contra una base deja rastro permanente. No hay base de pruebas desechable ni se crea una al vuelo, por lo que en la práctica **el 66 % de la cobertura no se usa**.

### R8 · Trabajo sin respaldo remoto — MEDIO

El `.slnx`, 7 archivos modificados y la migración `017` están **solo en este disco**. `git push` sigue sin resolverse (el repositorio `leilani5u/REACTIVOS-BY-BOB` responde 404 y `gh` no está autenticado). La migración 017 ni siquiera está en un commit.

---

## 7. Requerimientos nuevos surgidos en la reunión

Detalle completo en `04_CAMBIOS_Y_NUEVOS_REQUERIMIENTOS.md`. En resumen, nueve:

1. **Rol «Validador de los entes»** para aceptar o rechazar perfiles de docentes [00:30:22].
2. **Dos tablas de especificaciones distintas** —pilotaje y aplicación— con finalidades que el área pidió expresamente no confundir [00:12:32].
3. **Catálogo de temario de 3.º de secundaria**, separado de contenidos y PDA, visible solo en ese grado [00:26:51].
4. **Carta de confidencialidad con firma en línea** en lugar de impresa [00:23:30].
5. **Enlace a CONALITEG** para que los docentes citen libros de texto [00:28:35].
6. **Dificultad en letra F/M/D** en lugar de escala numérica [00:17:59].
7. **Detección de contenido y PDA repetidos** entre reactivos, para poder descartar [00:08:57].
8. **Descarga de la carpeta de formatos** desde el sistema [00:26:51].
9. **Módulo psicométrico completo** con alfa de Cronbach, media de aciertos e issues [00:35:23].

---

## 8. Pruebas realmente ejecutadas en esta auditoría

No modifiqué ningún archivo del proyecto. Lo que corrí:

| Comando | Resultado |
|---|---|
| `dotnet build BancoReactivos.slnx -v minimal` | **Compilación correcta.** 0 advertencias, 0 errores, 13.73 s |
| `dotnet test BancoReactivos.slnx --no-build -v minimal` | `Cifrado.Tests`: 26 superadas, 3 omitidas, 29 total · `Api.Tests`: 27 superadas, 111 omitidas, 138 total · **0 con error** |
| `GET /health` | `{"estado":"ok"}` |
| `POST /api/auth/login` (capturista) + `GET /api/auth/yo` | `{"usuarioId":2,"nombreUsuario":"capturista","rol":"CAPT","debeCambiarPassword":false}` |
| `GET /api/catalogos/dificultades` | 5 grados numéricos — evidencia del riesgo R2 |
| `GET /api/catalogos/areas` | `Ciencias naturales`, `Español`, `General`, `Matemáticas` — evidencia de cobertura parcial de «disciplina» |
| `GET /api/catalogos/estatus` | 4 estatus de reactivo, 4 de asignación, 4 de examen |

**Las 114 pruebas omitidas no se ejecutaron.** Requieren `SBR_TEST_CONNECTION` y, por el aviso de `ApiFixture.cs:17`, dejarían datos permanentes en la base. No afirmo nada sobre lo que esas pruebas verifican.

**Archivos que no pude leer como código:** `docs/flujo-del-sistema.pdf`, `docs/que-hace-cada-rol.mp4`, `docs/reactivos_de_prueba.xlsx` y `docs/~$reactivos_de_prueba.xlsx` (binarios). No los usé como evidencia. El ejemplo de psicométricos que el área mencionó haber enviado no está en el repositorio.

---

## 9. Conclusión sobre el estado real

El SBR resuelve bien, y con una ingeniería de buena calidad, **la etapa 5 y la etapa 6** del proceso de ocho etapas que el área describió: capturar un reactivo con su argumentación y someterlo a jueceo. Todo lo demás del ciclo RIMA está por construir.

El riesgo mayor no es ninguno de los módulos faltantes, porque todos son conocidos y acotables. El riesgo mayor es **R1**: el script que se le entrega al DBA para montar la base real está desalineado con el código, y eso rompe el sistema en una instalación nueva. Se arregla en minutos y debe arreglarse antes de cualquier otra cosa.

El segundo riesgo en importancia es **R3**, porque es estructural: mientras `Reactivo` no tenga grado, campo formativo, contenido y PDA, el producto que el área usuaria considera el resultado del proceso —la tabla de especificaciones— no se puede generar, y ninguno de los módulos posteriores (pilotaje, psicométrico, ensamble) tiene dónde apoyarse.
