# 06 · Plan de trabajo priorizado

Actividades necesarias para cerrar la brecha entre el sistema actual y el proceso que describió el área usuaria.

**Sin fechas ni duraciones.** No tengo base para estimarlas y el propio líder del proyecto dijo en la reunión que la estimación viene después del levantamiento [00:03:40]. El orden sí está justificado: responde a dependencias técnicas reales, no a preferencia.

**Criterio de prioridad**
- **ALTA** — indispensable para que el proceso principal funcione de punta a punta.
- **MEDIA** — necesaria para completar una funcionalidad ya iniciada o un módulo del proceso.
- **BAJA** — mejora o complemento.

---

## Fase 0 · Antes de programar nada

Dos actividades que no son desarrollo pero bloquean todo lo demás.

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 0.1 | Corregir el script de despliegue de RIMA | `database/` | Regenerar `rima_crear_objetos.sql` incluyendo el script 017, y quitar o parametrizar el `USE BancoReactivos` de los scripts de migración | Ninguna | **ALTA** | Crear una base vacía, correr solo `rima_crear_objetos.sql` + `rima_datos_iniciales.sql`, apuntar la API ahí y dar de alta un reactivo con argumentación. Funciona sin ningún paso manual |
| 0.2 | Resolver el respaldo del código | Infraestructura | Autenticar `git push` y subir la migración 017 y los 7 archivos modificados, que hoy existen solo en un disco | Ninguna | **ALTA** | `git log origin/main` muestra la migración 017 |

> **0.1 es el punto más urgente de todo este plan.** Hoy una instalación nueva de RIMA produce una API que falla al listar y al dar de alta reactivos. Se arregla en minutos.

---

## Fase 1 · Decisiones del área usuaria

Nada de lo que sigue debe programarse antes de cerrar estas diez decisiones. Las tres primeras son bloqueantes de módulos completos.

| # | Decisión | Bloquea | Prioridad |
|---|---|---|---|
| 1.1 | Qué pasa con los dictámenes de dificultad ya emitidos en la escala de 5 al migrar a F/M/D | Fase 2.6 y toda la tabla de especificaciones | **ALTA** |
| 1.2 | Qué cuenta como «issue» | Fase 6 completa | **ALTA** |
| 1.3 | Formato del archivo de ceros y unos de los lectores | Fases 5.2 y 6 | **ALTA** |
| 1.4 | Conseguir el ejemplo de psicométricos que el área dijo haber enviado | Resuelve 1.2 y 1.3 de un golpe | **ALTA** |
| 1.5 | Conseguir un archivo real de tabla de especificaciones, de las dos clases | Fase 4 | **ALTA** |
| 1.6 | El docente elaborador: ¿rol `CAPT` extendido o rol nuevo? | Fase 3 | **ALTA** |
| 1.7 | ¿`CatArea` se renombra a Disciplina o se agrega Disciplina aparte? | Fase 2 | **ALTA** |
| 1.8 | Tipo de firma de la carta de confidencialidad y su validez | Fase 3.5 | MEDIA |
| 1.9 | Alcance de CONALITEG: ¿enlace o integración? | Fase 7.2 | BAJA |
| 1.10 | ¿El sistema publica en el micrositio o solo genera el archivo? | Fase 7.1 | MEDIA |

---

## Fase 2 · Dimensiones académicas del reactivo

**Por qué va primero:** es la dependencia de las fases 4, 5, 6 y 7. Sin grado, campo formativo, contenido y PDA no hay tabla de especificaciones, no hay agrupación por grado para el psicométrico y no hay asignación de temas.

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 2.1 | Catálogo de grados | `database/`, Administración | Tabla `CatGrado` con 3.º a 6.º de primaria y 1.º a 3.º de secundaria, con su pantalla de administración | 0.1 | **ALTA** | El catálogo contiene los 7 grados que el área maneja y se administra desde la pantalla de catálogos |
| 2.2 | Catálogo de campos formativos | `database/`, Administración | Tabla `CatCampoFormativo` con Lenguajes y Saberes y pensamiento científico | 0.1 | **ALTA** | El catálogo existe y se administra |
| 2.3 | Resolver disciplina | `database/`, Reactivos | Según 1.7: renombrar `CatArea` a Disciplina o agregar Disciplina aparte. Ligarla a campo formativo con la regla de derivación (Español → Lenguajes; Matemáticas y Ciencias → Saberes y pensamiento científico) y revisar el valor sembrado `General` | 1.7, 2.2 | **ALTA** | El campo formativo no se captura y sale correcto según la disciplina. Las 5 vistas y 3 procedimientos que tocan área siguen funcionando |
| 2.4 | Catálogos de contenido y PDA | `database/`, Administración | Tablas `CatContenido` y `CatPda` con clave interna **más el texto oficial completo**, ligadas a grado y disciplina, con la relación contenido → PDA | 2.1, 2.3 | **ALTA** | Un `SELECT` muestra el texto oficial completo sin truncar. Un contenido lista sus PDA |
| 2.5 | Carga inicial de contenidos y PDA | `database/` | Importar desde las tablas del plan analítico que el área ya tiene | 2.4, archivos del área | **ALTA** | El número de contenidos y PDA por grado y disciplina coincide con lo que el área espera |
| 2.6 | Migrar la escala de dificultad a F/M/D | `database/`, Evaluación | Agregar columna `Activo` a `CatGradoDificultad`, migrar el catálogo a tres letras y aplicar lo decidido en 1.1 sobre los dictámenes existentes. Actualizar la prueba `El_catalogo_de_dificultades_tiene_la_escala_de_1_a_5` | 1.1 | **ALTA** | Los dos selectores (capturista y juez) ofrecen tres opciones en letra. Ningún dictamen queda sin dificultad. Los reactivos dictaminados antes muestran algo coherente |
| 2.7 | Agregar las dimensiones al reactivo | Reactivos, front | Columnas `GradoId`, `ContenidoId`, `PdaId` en `dbo.Reactivo`, obligatorias para nuevos y nulas para existentes. Extender modelos, validador, repositorio, servicio, formulario, detalle y listado | 2.1–2.5 | **ALTA** | `POST /api/reactivos` sin grado, contenido o PDA devuelve `422` nombrando el campo. Un reactivo con los cinco datos los devuelve íntegros en `GET /api/reactivos/{id}` |
| 2.8 | Descriptor del PDA | Reactivos | Campo descriptor breve, con límite de longitud | 2.4 | BAJA | El descriptor se captura y rechaza textos largos |
| 2.9 | Prueba automatizada de la argumentación | `tests/` | Cubrir el campo más nuevo del sistema, hoy verificado solo a mano | 0.1 | MEDIA | Hay prueba de que el alta sin argumentación da `422` y que con argumentación el contenido vuelve descifrado e íntegro |

---

## Fase 3 · Docentes: registro, validación y confidencialidad

**Por qué va aquí:** es la puerta de entrada del proceso y la fase 4 depende de tener docentes con grado.

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 3.1 | Rol `VALIDADOR` | Seguridad | Constante de rol, reglas de autorización y política. **No es configuración:** la autorización está escrita contra 4 constantes con 33 referencias en el código, y todo cae en `_ => false` | 1.6 | **ALTA** | Un usuario con el rol nuevo entra al sistema y ve solo la bandeja de solicitudes |
| 3.2 | Entidad de docente | Módulo nuevo | Tabla `Docente` (o extensión de `Usuario`, según 1.6) con los datos de la cédula: adscripción, función, teléfono, grado académico | 1.6 | **ALTA** | Los datos de la cédula se capturan y se recuperan |
| 3.3 | Almacén de documentos | Módulo nuevo | **Construir uno nuevo:** el único almacén existente (`ImagenValidador`) solo admite PNG, JPG y GIF de hasta 5 MB, y el CBE y las constancias llegan en PDF | 3.2 | **ALTA** | El docente sube un PDF de más de 5 MB y queda almacenado y descargable |
| 3.4 | Convocatoria y flujo de solicitud | Módulo nuevo | Entidad `Convocatoria` con año y vigencia. Flujo registro → documentos → revisión → dictamen con motivo → alta de usuario | 3.1–3.3 | **ALTA** | Un docente se registra sin sesión previa y su solicitud queda pendiente. El validador la rechaza con motivo y el docente no puede entrar. Acepta otra y el docente entra con contraseña temporal |
| 3.5 | Carta de confidencialidad | Módulo nuevo | Plantilla versionada (el área ya la cambió una vez y cambia por comité), generación con los datos del docente, registro de aceptación, copia descargable y bloqueo de la captura sin carta vigente | 3.4, 1.8 | **ALTA** | Un docente sin carta que intenta capturar es enviado a la carta. Tras aceptarla puede capturar. El área ve quién tiene carta y de qué versión |
| 3.6 | Participación por grado | Seguridad, Reactivos | Relación Docente–Grado de cardinalidad n a n y filtro por grado en lo que el docente ve y captura | 2.1, 3.2 | **ALTA** | Un docente de 2.º de secundaria no ve reactivos ni contenidos de 5.º de primaria. Uno dado de alta en dos grados ve los dos |
| 3.7 | Consentimiento de aviso de privacidad | Módulo nuevo | Consentimiento registrado por docente. El área identificó como sensibles solo el correo y el teléfono | 3.2 | MEDIA | Queda registro con fecha de que el docente aceptó el aviso |
| 3.8 | Historial de participación | Módulo nuevo | Base histórica por docente, comité y año, que el área usa para integrar otros comités | 3.2 | MEDIA | Se consulta qué docentes participaron en qué comité y año |
| 3.9 | Correo institucional como credencial | Seguridad | Iniciar sesión con el correo en lugar del nombre de usuario, validar el dominio y verificar el correo | 3.2 | MEDIA | El docente entra con su correo institucional. Un correo de dominio ajeno se rechaza en el registro |

---

## Fase 4 · Asignación de temas y tabla de especificaciones

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 4.0 | Fijar la nomenclatura | — | Decidir cómo se llama la asignación de contenido a docente. **«Asignación» ya significa reactivo → juez** en el código. Proponer «encomienda» o «asignación de temas» y fijarlo antes de la primera línea | — | **ALTA** | El término está escrito y acordado |
| 4.1 | Asignación de contenido y PDA por docente | Módulo nuevo | Tabla Docente–Grado–Disciplina–Contenido–PDA con estado de avance, y la pantalla que sustituye la hoja de cálculo del área | 2.4, 3.6, 4.0 | **ALTA** | El área asigna tres contenidos a un docente y el selector de su formulario ofrece exactamente esos tres. La vista de avance muestra 1 de 3 cuando capturó el primero |
| 4.2 | Exclusión de contenidos y PDA | Módulo nuevo | Marca de exclusión por cuadernillo, resultado de la primera mesa de colegiado | 4.1 | MEDIA | Un contenido marcado como excluido no aparece en ningún selector |
| 4.3 | Tipo y versión del instrumento | Exámenes | Columnas `Tipo` (pilotaje / aplicación) y `Version` en `dbo.Examen` | 0.1 | **ALTA** | Se crea un instrumento de tipo pilotaje versión 0 |
| 4.4 | Generador de la tabla de especificaciones | Módulo nuevo | Armado automático desde los reactivos del instrumento, con las columnas que fije 1.5. **Pasa por el servicio de descifrado y debe quedar en bitácora**, como ya hace la exportación descifrada de la bitácora | 2.7, 4.3, 1.5 | **ALTA** | Con cinco reactivos de cinco docentes la tabla sale con los cinco renglones y sus datos sin captura manual. El número de reactivo respeta el orden del instrumento. La generación deja renglón en la bitácora |
| 4.5 | Las dos clases de tabla | Módulo nuevo | La de pilotaje se regenera cuantas veces se quiera; la de aplicación se congela al publicarse | 4.4 | **ALTA** | La de aplicación, una vez publicada, no cambia |
| 4.6 | Exportación de la tabla | Módulo nuevo | En el formato que el área publica. Reutilizar la infraestructura de ClosedXML que ya usa la bitácora | 4.4 | **ALTA** | El archivo exportado abre en Excel con los acentos correctos y sin riesgo de inyección de fórmulas |
| 4.7 | Detección de contenido y PDA repetidos | Módulo nuevo | Consulta de duplicados, para poder descartar los reactivos sobrantes | 2.7 | MEDIA | Detecta dos reactivos con el mismo contenido y PDA |

---

## Fase 5 · Pilotaje

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 5.1 | Selección para pilotaje | Exámenes | Que la selección de reactivos sepa si es para pilotaje o para aplicación | 4.3 | **ALTA** | El conjunto a pilotear se obtiene del sistema, no a mano |
| 5.2 | Carga de resultados de campo | Módulo nuevo | Lectura del archivo de ceros y unos y su vínculo con cada `ReactivoId` | 1.3, 5.1 | **ALTA** | Se carga un archivo y el sistema reporta cuántos casos y cuántos reactivos leyó, y rechaza con mensaje claro un archivo mal formado |
| 5.3 | Observaciones de campo | Módulo nuevo | Observaciones por reactivo recogidas durante la aplicación, distintas de las del juez | 5.1 | MEDIA | Un reactivo muestra sus observaciones de campo y las del juez, distinguidas |

---

## Fase 6 · Análisis psicométrico

**No empezar sin 1.2, 1.3 y 1.4.** Sin la definición de «issue» y el formato del archivo, construir este módulo significa inventar reglas de negocio.

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 6.1 | Cálculo de indicadores | Módulo nuevo | Alfa de Cronbach **por grado** y media de aciertos por reactivo. Nunca presentarlos de forma global | 5.2, 2.1 | **ALTA** | El alfa por grado coincide con el que el área obtiene en su herramienta, sobre el mismo archivo. **Esta es la prueba de aceptación que importa** |
| 6.2 | Umbrales configurables | Módulo nuevo | Alfa < 0.7 → análisis profundo; ≥ 0.8 → indicado. Media de aciertos cercana al 90 % → descartar; muy baja → revisar. Guardarlos en `dbo.Parametro`, que ya existe para eso | 6.1 | **ALTA** | Un reactivo con media de aciertos de 93.23 aparece marcado para descarte. Cambiar el umbral no requiere recompilar |
| 6.3 | Registro y conteo de issues | Módulo nuevo | Entidad `Issue` y la regla: 1–2 → revisar, 3–4 → descartar | 1.2, 6.1 | **ALTA** | Un reactivo con 3 issues se marca para descarte; con 2, para revisión |
| 6.4 | Confrontar dificultad con resultado | Módulo nuevo | Comparar la dificultad dictaminada con la dificultad empírica. Ya hay insumo parcial: la propuesta del capturista y la del juez | 6.1, 2.6 | MEDIA | El sistema señala los reactivos donde la dificultad dictaminada y la empírica no coinciden |
| 6.5 | Lista de análisis cualitativo | Módulo nuevo | La lista de trabajo que el área arma hoy a mano señalando los reactivos con más de dos issues | 6.3 | **ALTA** | La lista sale del sistema y permite dictaminar conservar o descartar |

---

## Fase 7 · Ensamble, publicación y complementos

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 7.1 | Ensamble con rondas de revisión | Módulo nuevo | Entidad `Ensamble` versionada, con revisión del **instrumento completo** por los tres comités. Es otro tipo de revisión que el jueceo actual, que va reactivo por reactivo | 6.5 | **ALTA** | Tres revisores registran su revisión sobre el ensamble completo y sus ajustes quedan en bitácora |
| 7.2 | El revisor puede cambiar la respuesta correcta | Evaluación | Extender `EvaluacionJuezEntrada` con las respuestas, con las mismas validaciones del alta y el control de concurrencia por `RowVer` que ya existe. El área lo describe como parte normal de la revisión: «desde una coma hasta la respuesta correcta» | 0.1 | **ALTA** | Un juez cambia la respuesta correcta de un reactivo asignado, el cambio queda en bitácora con el valor anterior y el nuevo, y un segundo juez recibe `409` si edita con una versión vencida |
| 7.3 | Versión a imprimir y cuadernillo | Módulo nuevo | Congelado de la versión final y generación del documento, con contenido descifrado y registro en bitácora | 7.1 | MEDIA | Se congela la versión y ya no admite cambios. El cuadernillo y su tabla de especificaciones coinciden en número y orden de reactivos |
| 7.4 | Publicación | Módulo nuevo | Según 1.10: publicar en el micrositio o solo generar el archivo. Lo segundo es mucho más barato y probablemente suficiente | 1.10, 7.3 | MEDIA | El producto final queda disponible como lo decidió el área |
| 7.5 | Catálogo de temario de 3.º de secundaria | `database/`, Reactivos | Tabla `CatTema` separada de contenidos y PDA, ligada a grado y disciplina, visible solo en 3.º de secundaria | 2.1, 2.3 | MEDIA | En 3.º de secundaria el formulario pide tema; en 5.º de primaria pide contenido y PDA |
| 7.6 | Descarga del temario | Módulo nuevo | El docente aceptado descarga el temario de uso público, que es lo ya acordado en la reunión | 3.4, 7.5 | MEDIA | Un docente aceptado lo descarga; uno no aceptado no puede |
| 7.7 | Enlace a CONALITEG | Reactivos, front | Según 1.9. Si es solo enlace, es trabajo de horas | 1.9 | BAJA | El docente lo abre desde el formulario sin perder lo capturado |
| 7.8 | Publicación de la convocatoria | Módulo nuevo | Pantalla pública de la convocatoria vigente | 3.4 | MEDIA | La convocatoria vigente se consulta sin sesión |
| 7.9 | Identificador automático del reactivo | Reactivos | Generación automática no editable de la clave, con su regla de formato. Hoy el sistema la sugiere y el usuario puede cambiarla | 2.7 | BAJA | La clave se genera sola y el usuario no la escribe |

---

## Fase 8 · Deuda técnica

Puede hacerse en paralelo. No bloquea nada, pero cada punto que quede sin atender encarece las fases anteriores.

| # | Actividad | Módulo | Descripción | Dependencias | Prioridad | Criterio de aceptación |
|---|---|---|---|---|---|---|
| 8.1 | Base de pruebas desechable | `tests/` | Que las 114 pruebas omitidas corran en el ciclo normal, con una base que se cree y se destruya. Hoy no corren porque dejarían datos permanentes: la bitácora es inmutable por diseño | 0.1 | **ALTA** | `dotnet test` corre las 167 pruebas sin variables de entorno y sin dejar rastro |
| 8.2 | Eliminar `Pendiente.tsx` | front | Código muerto: nunca se monta, porque el filtro del menú excluye las 9 rutas | — | BAJA | El archivo ya no existe y el front compila |
| 8.3 | Terminar la migración del front | front | Cerrar la coexistencia de `web/src/pages/` y `web/src/sbr/paginas/`, que ya provocó un error de compilación por código muerto duplicado | — | MEDIA | Queda una sola capa de pantallas. Las pantallas nuevas van en `sbr/paginas/` |
| 8.4 | Unificar la numeración de requerimientos | `docs/` | Hoy chocan tres catálogos: el EDT (RF-01…RF-26), un borrador anterior (RF-01…RF-23) con los mismos códigos para cosas distintas, y los 77 RT- de esta auditoría | — | MEDIA | Existe un catálogo único y las referencias cruzadas resuelven |
| 8.5 | Resolver el sitio de IIS del servidor de pruebas | Infraestructura | El sitio responde 404 con `Server: Microsoft-HTTPAPI/2.0`: el binding no existe o no apunta a la carpeta. DNS y archivos están bien. **Depende de infraestructura, no del código** | — | MEDIA | El sitio de pruebas responde la aplicación |

---

## Resumen del orden y su justificación

```
Fase 0  Script de RIMA + respaldo          ── minutos, y hoy el sistema no instala sin esto
  │
Fase 1  Diez decisiones del área           ── sin esto se programaría a ciegas
  │
Fase 2  Dimensiones académicas             ── dependencia de las fases 4, 5, 6 y 7
  │
  ├─ Fase 3  Docentes y confidencialidad   ── puede ir en paralelo con la 2
  │
Fase 4  Asignación de temas + tabla        ── necesita 2 y 3
  │
Fase 5  Pilotaje                           ── necesita 4
  │
Fase 6  Psicométrico                       ── necesita 5 y las decisiones 1.2-1.4
  │
Fase 7  Ensamble y publicación             ── necesita 6
  │
Fase 8  Deuda técnica                      ── en paralelo, en cualquier momento
```

**Si hubiera que recortar alcance**, el recorte menos dañino es la Fase 6 (psicométrico): es la que el área ya resuelve hoy con otra herramienta y la única que puede seguir viviendo fuera del sistema sin romper el resto del ciclo. Las fases 2 y 4 no son recortables: sin ellas el sistema no puede producir el entregable que el área considera el resultado del proceso.
