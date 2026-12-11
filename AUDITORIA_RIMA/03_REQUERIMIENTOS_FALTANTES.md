# 03 · Requerimientos faltantes y parciales

Los **65 requerimientos** que no están resueltos: 48 FALTANTE, 14 PARCIAL, 2 EN CONFLICTO, 3 POR CONFIRMAR y 1 NO VERIFICABLE. Agrupados por el bloque funcional al que pertenecen, porque casi ninguno se puede hacer solo.

Cada bloque dice qué se necesita, por qué, qué hay hoy, qué falta, qué módulos se tocan, de qué depende y cómo comprobar que quedó.

---

## Bloque 1 · Dimensiones académicas del reactivo

**Requerimientos:** RT-D01, RT-D02 (parcial), RT-D03, RT-D04, RT-D05, RT-D06, RT-D09, RT-E06, RT-E07 (parcial), RT-E08, RT-E09, RT-E10, RT-E14

### Qué se necesita
Que un reactivo quede clasificado por **grado, disciplina, campo formativo, contenido y PDA**, con los contenidos y PDA tomados del plan analítico y identificados por su texto completo.

### Por qué
Porque el área lo puso como condición, no como mejora: *«Todos los reactivos tienen que tener identificado un contenido y un PDA»* [00:02:xx]. Y porque sin esas cinco dimensiones la tabla de especificaciones —el producto final del proceso— no se puede generar, y los módulos de pilotaje, psicométrico y ensamble no tienen por dónde agrupar.

### Qué existe actualmente
- `dbo.Reactivo.AreaId` con FK a `dbo.CatArea` ([database/002_tablas.sql:138](../database/002_tablas.sql#L138)).
- `CatArea` en la base de desarrollo contiene `Español`, `Matemáticas`, `Ciencias naturales` y `General`. Verificado en vivo con `GET /api/catalogos/areas`. **De hecho cumple el papel de disciplina**, con dos salvedades: se llama Área y el valor `General` no es una disciplina.
- Pantalla de administración de áreas con alta, edición y baja lógica ([web/src/pages/admin/Catalogos.tsx](../web/src/pages/admin/Catalogos.tsx)), y una prueba que verifica que desactivar un área no afecta a los reactivos ya capturados.

### Qué falta desarrollar
1. Tablas `CatGrado`, `CatCampoFormativo`, `CatContenido` y `CatPda`. `CatContenido` y `CatPda` llevan clave interna **más** el texto oficial completo, porque el área toma el texto: *«Nosotros siempre tomamos el texto. Porque oficialmente en el plano analítico no están enumerados»* [00:16:04].
2. Relación `CatContenido → CatPda` (un contenido tiene varios PDA) y ambos ligados a grado y disciplina.
3. Regla de derivación Disciplina → Campo formativo (`Español → Lenguajes`; `Matemáticas` y `Ciencias → Saberes y pensamiento científico`), para no capturar dos veces lo mismo.
4. Columnas `GradoId`, `ContenidoId`, `PdaId` en `dbo.Reactivo`, obligatorias para reactivos nuevos y nulas para los existentes.
5. Decidir qué pasa con `CatArea`: renombrarla a Disciplina o dejarla y agregar Disciplina aparte. **Renombrar es más limpio y más riesgoso** (toca 5 vistas, 3 procedimientos y el front).
6. Carga inicial de contenidos y PDA desde las tablas del plan analítico que el área ya tiene en sus carpetas.
7. Campo descriptor del PDA, breve y con límite de longitud (RT-E14).

### Módulos a modificar
`database/` (script nuevo 018), `src/BancoReactivos.Api/Reactivos/` (Modelos, Validador, Repositorio, Servicio), `src/BancoReactivos.Api/Administracion/` (catálogos nuevos), `web/src/sbr/paginas/ReactivoFormulario.tsx`, `web/src/pages/reactivos/Detalle.tsx` y `Listado.tsx`, `web/src/tipos.ts`, `docs/diccionario-de-datos.md`.

### Dependencias
Ninguna previa. **Este bloque es la dependencia de los bloques 4, 5, 6 y 7.** Es el primer trabajo funcional que debe hacerse.

### Cómo comprobar que quedó
- `POST /api/reactivos` sin grado, contenido o PDA devuelve `422` nombrando el campo que falta.
- Un reactivo capturado con los cinco datos los devuelve íntegros en `GET /api/reactivos/{id}`.
- El campo formativo no se captura y sale correcto según la disciplina elegida.
- Un `SELECT` sobre `CatPda` muestra el texto oficial completo, no truncado.
- La carga inicial deja el número de contenidos y PDA que el área espera por grado y disciplina.

---

## Bloque 2 · Convocatoria, registro y validación de docentes

**Requerimientos:** RT-A01, RT-A02, RT-A03, RT-A04 (parcial), RT-A05, RT-A06, RT-A07, RT-A08, RT-A09 (parcial), RT-B01 (parcial), RT-B02, RT-B05, RT-B06

### Qué se necesita
Que el docente se registre él mismo en la plataforma con su información general, su CBE y sus documentos probatorios; que el área acepte o rechace el perfil; y que al aceptarlo quede con usuario y con los grados en que participa.

### Por qué
Porque hoy todo el proceso es manual por correo: *«El proceso es muy manual todavía. Todo es por correo electrónico»* [00:21:43]. El área fue explícita en querer el antecedente dentro del sistema y en que la aceptación o rechazo sea una función del sistema: *«sí es necesario que el sistema tenga esa opción, aceptar o rechazar ese perfil»* [00:30:22]. Este año hubo cerca de 60 registros y 50 aceptados.

### Qué existe actualmente
- `dbo.Usuario` con nombre, apellidos, correo único, hash de contraseña, bloqueo por intentos, baja lógica y versión de sesión ([database/002_tablas.sql:28-51](../database/002_tablas.sql#L28)).
- Alta de usuarios por el ADMIN con contraseña temporal obligatoria, restablecimiento, desbloqueo, baja y reactivación ([AdministracionEndpoints.cs](../src/BancoReactivos.Api/Administracion/AdministracionEndpoints.cs)), con 11 pruebas de integración.
- Rol `CAPT` que puede capturar reactivos y solo ve los suyos (`ReactivoTests.Un_capturista_solo_ve_los_reactivos_que_captura_y_el_admin_todos`).
- `POST /api/admin/roles` permite crear un rol nuevo **como fila de datos**.

### Qué falta desarrollar
1. Entidad `Convocatoria` con año, nombre, vigencia y estado.
2. Entidad `Docente` o extensión de `Usuario` con los datos de la cédula de identificación: adscripción, función (supervisor, ATP, director, maestro, jefe de sector), teléfono, grado académico.
3. Almacén de documentos del docente. **Nota técnica importante:** el único almacén de archivos del sistema es `ImagenValidador`, que solo admite PNG, JPG y GIF de hasta 5 MB ([ValidadorReactivo.cs:3-24](../src/BancoReactivos.Api/Reactivos/ValidadorReactivo.cs#L3)). El CBE y las constancias llegan en PDF, así que **hay que construir un almacén nuevo**, no adaptar el existente.
4. Flujo de solicitud: registro → documentos → revisión → dictamen con motivo y responsable → alta de usuario.
5. Rol `VALIDADOR` (el área lo llamó *«Validador de los entes»*). **No se puede hacer solo con datos:** la autorización está escrita contra cuatro constantes en [Seguridad/Usuario.cs:5-11](../src/BancoReactivos.Api/Seguridad/Usuario.cs#L5) y toda decisión cae en `_ => false` ([ReactivoServicio.cs:349](../src/BancoReactivos.Api/Reactivos/ReactivoServicio.cs#L349)). Hay 33 referencias a esas constantes en el código.
6. Relación Docente–Grado de cardinalidad n a n, y filtro por grado en lo que el docente ve y captura.
7. Decidir si el docente elaborador es el rol `CAPT` extendido o un rol nuevo. **Recomendación: rol nuevo.** `CAPT` es un capturista interno sin grado, sin documentos y sin carta; cargarle esas restricciones cambiaría el comportamiento de un rol que ya está probado.
8. Historial de participación por docente, comité y año (RT-A08), que el área usa para integrar otros comités.

### Módulos a modificar
`database/` (scripts nuevos), `src/BancoReactivos.Api/Seguridad/`, módulo nuevo `src/BancoReactivos.Api/Docentes/`, `src/BancoReactivos.Api/Administracion/`, `web/src/roles.ts`, `web/src/App.tsx`, `web/src/sbr/RutasSbr.tsx`, pantallas públicas nuevas.

### Dependencias
RT-B05 y RT-B06 dependen del Bloque 1 (catálogo de grados).

### Cómo comprobar que quedó
- Un docente se registra sin sesión previa, sube un PDF y su solicitud queda en estado pendiente.
- El validador ve la solicitud, la rechaza con motivo, y el docente no puede entrar.
- El validador acepta otra, y el docente entra con contraseña temporal y la cambia al primer ingreso.
- Un docente aceptado para 2.º de secundaria **no** ve reactivos ni contenidos de 5.º de primaria.
- Un docente dado de alta en dos grados ve los dos.
- La sesión del docente se cierra de inmediato si el validador revierte la aceptación (el mecanismo `VersionSesion` ya existe y hay prueba de ello).

---

## Bloque 3 · Carta de confidencialidad y aviso de privacidad

**Requerimientos:** RT-C01, RT-C02, RT-C03 (por confirmar), RT-C04, RT-C05 (parcial)

### Qué se necesita
Que el docente genere y acepte su carta de confidencialidad en el sistema **antes** de poder elaborar reactivos, y que quede evidencia consultable por el área y descargable por el docente.

### Por qué
Porque el área lo marcó como paso previo obligatorio: cuando el analista preguntó si la carta va antes de la elaboración, la respuesta fue *«Sí, sí, muy paso previo»* [00:30:22]. Y porque el propósito es acotado y claro: *«lo que necesitamos garantizar es que no se filtre información de la actividad»*.

### Qué existe actualmente
- Enlace al aviso de privacidad institucional de la SEG en el pie de todas las pantallas, configurable con `VITE_AVISO_PRIVACIDAD_URL` ([web/src/sbr/MarcoSbr.tsx:59-62, 100](../web/src/sbr/MarcoSbr.tsx#L59)).
- Nada más. No hay carta, ni cédula, ni consentimiento registrado.

### Qué falta desarrollar
1. Plantilla de la carta, versionada: el área ya la cambió una vez (*«la primera carta que tuvimos era muy extensa»* [00:25:10]) y el texto *«puede cambiar en cada comité»*.
2. Generación del documento con los datos del docente ya rellenados.
3. Registro de aceptación con fecha, versión de la plantilla y comité.
4. Copia descargable para el docente.
5. Bloqueo de la captura de reactivos mientras no haya carta aceptada del comité vigente.
6. Consentimiento de aviso de privacidad propio del sistema, por los datos del docente. El área identificó como sensibles únicamente **correo y teléfono** [00:30:22].
7. **Decisión pendiente (RT-C03):** si la firma es electrónica en el sistema o sigue siendo en PDF enviado por correo. Se discutió favorablemente —*«Yo creo que sería más fácil»*— pero no hubo decisión formal. Hoy se pide en electrónico: los grupos presenciales la entregan en disco y el virtual por correo.

### Módulos a modificar
`database/` (tablas `PlantillaCarta` y `CartaAceptada`), módulo nuevo `src/BancoReactivos.Api/Confidencialidad/`, pantalla del docente, pantalla de consulta del área.

### Dependencias
Bloque 2 (la carta es de un docente, y el bloqueo aplica al rol de docente elaborador).

### Cómo comprobar que quedó
- Un docente aceptado sin carta intenta capturar un reactivo y el sistema lo manda a la carta.
- Acepta la carta y entonces sí puede capturar.
- El área ve en una lista quién tiene carta y de qué versión.
- El docente descarga su propia carta con sus datos.
- Si se publica una versión nueva de la plantilla, los docentes del comité siguiente deben aceptar la nueva.

---

## Bloque 4 · Asignación de contenidos y PDA por docente

**Requerimientos:** RT-D07, RT-D08

### Qué se necesita
Que el área asigne a cada docente qué contenido y qué PDA le toca elaborar, y pueda marcar los contenidos y PDA que no se consideran para ese cuadernillo.

### Por qué
Porque el área no permite elaboración libre, y lo explicó así: *«como nosotros no podemos arriesgarnos a decirles, hagan reactivos de lo que quieran… Les asignamos un contenido y un PDA»* [00:16:04]. Esa asignación es hoy la columna «Maestra Elaboradora» de sus hojas de cálculo, y es el control interno del proceso.

### Qué existe actualmente
Nada. Lo más cercano es `dbo.ReactivoAsignacion`, pero eso asigna un **reactivo ya hecho** a un **juez**, que es el paso siguiente del proceso, no este.

### Qué falta desarrollar
1. Tabla de asignación Docente–Grado–Disciplina–Contenido–PDA, con el estado de avance.
2. Pantalla de control del área, que es la que sustituye a la hoja de cálculo.
3. Marca de exclusión por cuadernillo para contenidos y PDA que no se usarán, resultado de la primera mesa de colegiado.
4. Que el formulario de alta de reactivo del docente **solo ofrezca** los contenidos y PDA que le fueron asignados.
5. Vista de avance: qué asignaciones ya tienen reactivo y cuáles no.

### Módulos a modificar
`database/`, módulo nuevo `src/BancoReactivos.Api/Asignacion/` (ojo: no confundir con `Evaluacion/`, que ya usa la palabra asignación para otra cosa), `web/src/sbr/paginas/ReactivoFormulario.tsx`, pantalla nueva del área.

### Dependencias
Bloque 1 (catálogos de contenido y PDA) y Bloque 2 (docentes con grado).

### Cómo comprobar que quedó
- El área asigna tres contenidos a un docente y el selector del formulario del docente ofrece exactamente esos tres.
- Un contenido marcado como excluido no aparece en ningún selector.
- La vista de avance muestra 1 de 3 cuando el docente capturó el primero.

### Nota de nomenclatura
El sistema ya usa «asignación» para *reactivo → juez*. Agregar «asignación» para *contenido → docente* creará confusión en el código y en las conversaciones. Conviene nombrar esta nueva como **encomienda** o **asignación de temas** y fijar el término antes de escribir la primera línea.

---

## Bloque 5 · Tabla de especificaciones

**Requerimientos:** RT-F01, RT-F02, RT-F03, RT-F04 (parcial), RT-F05, RT-F06

### Qué se necesita
**Dos tablas distintas**: una para pilotaje, que se mueve constantemente y no es producto final; y una para aplicación, que es producto final y se publica.

### Por qué
Porque es el entregable que el área considera el resultado del proceso: *«sí es importante que el sistema contemple esta tabla como un producto final»* [00:08:57]. Los docentes la usan después de la aplicación de RIMA para consultar los reactivos en que su grupo salió bajo. Y porque el área pidió expresamente no confundirlas: *«Nosotros generamos dos tablas, una para el pilotaje y una ya para la aplicación. La que nos importa es la de la aplicación. La del pilotaje esa se mueve constantemente. No es un producto final, pero la de la aplicación sí»* [00:12:32].

### Qué existe actualmente
- Reordenamiento de reactivos dentro de una evaluación: `dbo.ExamenReactivo.Orden`, `usp_ReordenarReactivosExamen`, `PUT /api/examenes/{id}/orden`, con prueba (`Reordenar_exige_el_conjunto_completo_y_lo_registra_en_la_bitacora`). Esto cubre exactamente lo que el área describió en [00:10:40]: *«entendemos el número de reactivo a un acomodo nuevo, no ya al que nos lo entregaron»*.
- Exportación CSV del listado de reactivos, **solo metadatos**: clave, área, estatus, número de respuestas, veces utilizado, promedios, quién registró y fecha ([web/src/sbr/exportarReactivos.ts](../web/src/sbr/exportarReactivos.ts)). No tiene ninguna columna de la tabla de especificaciones real.
- Infraestructura de exportación a XLSX con ClosedXML, ya usada por la bitácora ([BitacoraServicio.cs:238](../src/BancoReactivos.Api/Auditoria/BitacoraServicio.cs#L238)). **Reutilizable.**

### Qué falta desarrollar
1. Definición de las columnas exactas de cada tabla. Las que la transcripción nombra: número de reactivo (del acomodo nuevo), grado, disciplina, campo formativo, contenido, PDA, nivel de dificultad, elaborador. **Hace falta el archivo real de una tabla de especificaciones del área para fijar el resto.**
2. Generador que arme la tabla a partir de los reactivos del instrumento, automáticamente: *«si participan cinco docentes de español, automáticamente esa tabla ya traiga toda la información de esos cinco docentes»* [00:11:xx].
3. Distinción pilotaje / aplicación, con la de aplicación congelada al publicarse.
4. Exportación en el formato que el área publica.
5. Consulta de contenido y PDA repetidos, para detectar los tres reactivos con el mismo contenido y PDA que el área quiere poder descartar (RT-F06).
6. **Cuidado con el cifrado:** la tabla incluye el texto del reactivo, que está cifrado. La generación debe pasar por el servicio de descifrado y quedar registrada en la bitácora, igual que hace hoy la exportación descifrada de la bitácora (`AuditoriaTests.Descifrar_y_exportar_dejan_constancia_en_la_bitacora`).

### Módulos a modificar
Módulo nuevo `src/BancoReactivos.Api/Especificaciones/`, `src/BancoReactivos.Api/Examenes/` (tipo de instrumento), `database/` (vista y tipo), pantalla nueva.

### Dependencias
**Bloque 1 es bloqueante absoluto.** Sin grado, campo formativo, contenido y PDA no hay tabla que generar. También depende de la decisión de RT-E05 (dificultad en letra).

### Cómo comprobar que quedó
- Con cinco reactivos de cinco docentes distintos, la tabla sale con los cinco renglones y los datos correctos de cada uno sin captura manual.
- El número de reactivo de la tabla respeta el orden del instrumento, no el de captura.
- La tabla de pilotaje se puede regenerar cuantas veces se quiera; la de aplicación, una vez publicada, no cambia.
- La consulta de duplicados detecta dos reactivos con el mismo contenido y PDA.
- La generación de una tabla con contenido descifrado deja renglón en la bitácora.

---

## Bloque 6 · Pilotaje

**Requerimientos:** RT-H01, RT-H02 (parcial), RT-H03 (parcial), RT-H04, RT-H05, RT-H06 (parcial)

### Qué se necesita
Una versión de pilotaje del instrumento (el área la llama **versión 0**), el conjunto de reactivos a pilotear, la carga de los resultados de campo y las observaciones que se recogen ahí.

### Por qué
Porque es el paso que conecta la elaboración con el análisis psicométrico: *«Tendría que haber una versión 1, bueno le llamamos versión 0, que cabe en pilotaje. El sistema nos tendría que arrojar un tipo de video con los reactivos a pilotear»* [00:32:02]. *(«un tipo de video» parece error de transcripción; se conserva tal cual.)*

### Qué existe actualmente
- `dbo.Examen` con clave, nombre, descripción, fecha de aplicación y estatus (`Borrador`, `Programado`, `Aplicado`, `Cancelado`), con pruebas de las transiciones.
- Selección de reactivos evaluados y no utilizados, con filtros y orden ([ExamenServicio.cs](../src/BancoReactivos.Api/Examenes/ExamenServicio.cs), vista `vw_ReactivosDisponibles`), con control de concurrencia probado (`Dos_sesiones_que_seleccionan_el_mismo_reactivo_a_la_vez_solo_una_lo_logra`).
- `dbo.Reactivo.CicloActual`, que se incrementa cuando se edita el contenido de un reactivo ya evaluado (RN-12), con prueba.
- Bitácora campo por campo de todos los cambios.

### Qué falta desarrollar
1. Columnas `Tipo` (pilotaje / aplicación) y `Version` en `dbo.Examen`.
2. Carga de la base de respuestas codificada en ceros y unos, con su vínculo a cada `ReactivoId`. **El formato del archivo que entregan los lectores no está especificado** — ver Bloque 7.
3. Observaciones de campo por reactivo, distintas de la observación del juez. Son las que surgen al aplicar: *«a este reactivo no lo entiendo, ¿me lo puede explicar? Pues nosotros ya tenemos que hacer esa observación»* [00:08:57].
4. Que la selección sepa si es para pilotaje o para aplicación.

### Módulos a modificar
`database/` (columnas en `Examen`, tabla de respuestas de campo, tabla de observaciones), `src/BancoReactivos.Api/Examenes/`, módulo nuevo de carga de resultados, `web/src/pages/examenes/`.

### Dependencias
Bloque 1 (para agrupar por grado) y la especificación del archivo de los lectores.

### Cómo comprobar que quedó
- Se crea un instrumento de tipo pilotaje versión 0 y se le agregan reactivos.
- Se carga un archivo de respuestas y el sistema reporta cuántos casos y cuántos reactivos leyó.
- Un reactivo con observación de campo la muestra junto con las del juez, distinguidas.

---

## Bloque 7 · Análisis psicométrico

**Requerimientos:** RT-I01, RT-I02, RT-I03, RT-I04, RT-I05, RT-I06, RT-I07 (no verificable), RT-J06

### Qué se necesita
Procesar la base de ceros y unos y calcular alfa de Cronbach por grado, media de aciertos por reactivo, conteo de issues, y derivar de ahí qué reactivos hay que revisar y cuáles descartar.

### Por qué
Porque es lo que decide si un reactivo sirve: *«Ese documento nos da los elementos para saber cómo funcionan los reactivos a nivel aplicación de examen»* [00:33:43]. Y porque el área lo pidió: *«si a través del sistema podemos lograr como todos estos parámetros, a nosotros también nos facilitaría mucho el ejercicio»* [00:35:23]. Hoy lo hacen en una herramienta aparte, a partir de la base que les entregan.

### Qué existe actualmente
**Nada de análisis psicométrico.** Hay que evitar una confusión importante: el sistema tiene una pantalla llamada **«Resultados»** y un endpoint `GET /api/reactivos/{id}/resultados`, pero eso **no es psicométrico**. Son los resultados del **jueceo**: qué dictaminó cada juez, con qué puntuación y qué observación, más los promedios ([Evaluacion/Modelos.cs](../src/BancoReactivos.Api/Evaluacion/Modelos.cs), clases `ResultadoJuez` y `ResultadoReactivo`). Es juicio de expertos antes de aplicar, no comportamiento estadístico después de aplicar. Nombrar bien esta diferencia evitará que alguien dé por hecho que el módulo ya existe.

### Reglas que el área sí especificó
| Indicador | Regla textual de la reunión |
|---|---|
| Alfa de Cronbach | Por grado. Menos de 0.7 → análisis más profundo. 0.8 o arriba → *«es el indicado»*. Valores típicos reportados: 8.5–8.7 |
| Media de aciertos | Muy baja → *«tenemos obligatoriamente que revisar»*. Cerca de 90 % → *«casi casi regalaste la pregunta y descartamos el reactivo»*. Ejemplo dado: 93.23 es muy alto |
| Issues | 1 o 2 → se revisa el reactivo. 3 o 4 → se descarta |
| Dificultad | El resultado *«lo tenemos que confrontar con el nivel de dificultad»* |
| Agrupación | *«siempre por el lado, no es general»* — por grado, nunca global |

*(La transcripción dice «alfa de Cronenberg»; se conserva textual, se entiende Cronbach.)*

### Qué falta — y qué información falta antes de poder construirlo
Este bloque **no se puede empezar** sin tres datos que el área tiene y el proyecto no:

1. **Qué es un «issue».** La regla de 1–2 revisar / 3–4 descartar es clara, pero nunca se dijo qué cuenta como issue. Sin eso, implementar el conteo sería inventar la regla de negocio.
2. **El formato del archivo de los lectores.** No se sabe si es CSV, fijo, por caso o por reactivo, ni cómo se identifica el reactivo dentro del archivo.
3. **El ejemplo de psicométricos.** El área dijo haberlo enviado durante la reunión [00:33:43 *«Ah, ya lo envió»*] y **no está en el repositorio**. Ese archivo resolvería los dos puntos anteriores.

Una vez con eso: carga del archivo, cálculo de los indicadores, umbrales configurables en `dbo.Parametro` (la tabla ya existe para eso), y la lista de trabajo de análisis cualitativo (RT-J06) que el área arma hoy a mano señalando *«estos fueron los reactivos que tuvieron más de dos issues»*.

### Módulos a modificar
Módulo nuevo `src/BancoReactivos.Api/Psicometria/`, `database/` (tablas de respuestas, indicadores e issues; parámetros de umbral), pantallas nuevas.

### Dependencias
Bloque 1 (grado), Bloque 6 (carga de resultados), y **la especificación que falta**.

### Cómo comprobar que quedó
- Se carga la base de un pilotaje y el alfa calculado por grado coincide con el que el área obtiene en su herramienta, sobre el mismo archivo. **Esta es la prueba de aceptación que importa.**
- Un reactivo con media de aciertos de 93.23 aparece marcado para descarte.
- Un reactivo con 3 issues aparece marcado para descarte; con 2, para revisión.
- Los indicadores nunca se presentan de forma global, solo por grado.

---

## Bloque 8 · Ensamble, cuadernillo y publicación

**Requerimientos:** RT-J07, RT-K01, RT-K02, RT-K03, RT-K04, RT-K05

### Qué se necesita
El ensamble 1 posterior al análisis, su revisión por los tres comités, la versión a imprimir, la generación del cuadernillo y la publicación de los productos en el micrositio.

### Por qué
Porque es el cierre del proceso: *«Después de ese análisis psicométrico y análisis cualitativo se hace el ensamble 1… Hay tres personajes y ya analizan todo el ensamble y van identificando algunos de los aspectos de la prueba de su conjunto y ya se hace la versión a imprimir»* [00:37:08].

### Qué existe actualmente
- `dbo.Examen` + `dbo.ExamenReactivo` con orden: la base de un cuadernillo.
- Estatus `Borrador → Programado → Aplicado`, con parámetro `EXAMEN_CANCELAR_APLICADO` que controla si una evaluación aplicada se puede cancelar.
- Revisión reactivo por reactivo (jueceo).

### Qué falta desarrollar
1. Versionado del ensamble, con rondas de revisión. **Diferencia clave con lo que existe:** el jueceo revisa reactivos uno por uno; el comité de revisión final revisa **el instrumento completo** y *«van identificando algunos de los aspectos de la prueba de su conjunto»*. Es otro tipo de revisión, no la misma con más gente.
2. Capacidad de ajustar en esa revisión *«desde una coma hasta la respuesta correcta»* — ver también el conflicto RT-J04 más abajo.
3. Congelado de la versión a imprimir.
4. Generación del documento del cuadernillo, con el contenido descifrado y registro en bitácora.
5. Publicación: **decidir si el sistema publica en el micrositio o solo genera el archivo que alguien sube.** Lo segundo es mucho más barato y probablemente suficiente.

### Módulos a modificar
`src/BancoReactivos.Api/Examenes/`, módulo nuevo de ensamble, generador de documentos, `database/`.

### Dependencias
Bloques 5, 6 y 7.

### Cómo comprobar que quedó
- Se crea un ensamble 1 a partir de los reactivos que sobrevivieron al psicométrico.
- Tres revisores registran su revisión sobre el ensamble completo y sus ajustes quedan en bitácora.
- Se congela la versión a imprimir y ya no admite cambios.
- Se genera el cuadernillo y su tabla de especificaciones, y ambos coinciden en número y orden de reactivos.

---

## Bloque 9 · Temarios

**Requerimientos:** RT-G01, RT-G02 (por confirmar)

### Qué se necesita
Un catálogo de temario para 3.º de secundaria, **separado** de contenidos y PDA, visible solo en ese grado, y de uso público.

### Por qué
Porque es un insumo distinto y el área explicó por qué no puede prescindir de él: el examen de 3.º de secundaria lo proporcionó el Politécnico Nacional y sus reactivos están asociados a esos temas, no a contenidos y PDA. *«Entonces este tendría que ser un insumo distinto a los contenidos y los PDAs»* [00:26:51]. Además es público: se sube al sitio de registro de bachilleratos para que los alumnos estudien.

### Qué existe actualmente
Nada.

### Qué falta desarrollar
1. Tabla `CatTema` ligada a grado y disciplina, con desglose de tema y contenido propio.
2. Que el formulario de alta ofrezca tema en lugar de contenido/PDA **solo** cuando el grado es 3.º de secundaria.
3. Descarga del temario para el docente aceptado, que es lo que el área ya acordó: *«si el docente es aceptado, se le va a permitir el ingreso a la plataforma para que pueda descargar el temario de uso público»* [00:30:22].
4. **Por confirmar (RT-G02):** qué otros formatos de la carpeta se descargan del sistema y cuáles los genera el sistema. Se planteó como posibilidad, sin decisión.

### Módulos a modificar
`database/`, `src/BancoReactivos.Api/Administracion/`, `web/src/sbr/paginas/ReactivoFormulario.tsx`.

### Dependencias
Bloques 1 y 2.

### Cómo comprobar que quedó
- En 3.º de secundaria el formulario pide tema; en 5.º de primaria pide contenido y PDA.
- Un docente aceptado descarga el temario; uno no aceptado no puede.

---

## Bloque 10 · Integración con CONALITEG

**Requerimiento:** RT-L01 (por confirmar)

### Qué se necesita
Un enlace a CONALITEG para que el docente pueda hacer la referencia con los libros de texto al elaborar un reactivo.

### Por qué
Porque es donde se concentran los libros de texto y, en palabras del área, *«es el sitio más recurrente para los docentes»* [00:28:35]. El uso es para **referencia**, no para consulta: *«más que de consulta sería para poder hacer la referencia con los libros»*.

### Qué existe actualmente
Nada.

### Qué falta
Definir el alcance. Hay dos lecturas posibles y la diferencia de costo es enorme:
- **Un enlace** en el formulario de captura, configurable. Cuesta horas.
- **Una integración** que traiga datos del libro (título, página, edición) y los guarde como referencia del reactivo. Cuesta semanas y depende de que CONALITEG ofrezca una API.

El área dijo *«Sí»* a *«¿Sería como que permitirle un enlace?»*, lo que apunta a la primera lectura, pero conviene confirmarlo antes de estimar.

### Cómo comprobar que quedó
Según la opción elegida. Si es enlace: el docente lo abre desde el formulario sin perder lo capturado.

---

## Los dos conflictos

Estos no son requerimientos faltantes: son casos donde **lo que existe contradice lo que el área pidió**. Se tratan aparte porque arreglarlos implica decidir qué hacer con los datos que ya hay.

### RT-E05 · Escala de dificultad — ALTA

| | |
|---|---|
| **El área decidió** | F, M o D. *«A nosotros nos funciona en los comités con letra»* [00:17:59] |
| **El sistema tiene** | 5 grados numéricos: Muy fácil, Fácil, Media, Difícil, Muy difícil |
| **Verificado** | `GET /api/catalogos/dificultades` en vivo devuelve los 5 |

Por qué no es un simple cambio de nombres:
1. `dbo.CatGradoDificultad` **no tiene columna `Activo`** ([database/002_tablas.sql:84-92](../database/002_tablas.sql#L84)), así que no hay forma de ocultar los dos grados que sobran.
2. Los jueces **ya dictaminaron** reactivos usando cuatro de los cinco valores. Hay que decidir qué pasa con esos dictámenes: ¿se remapean (Muy fácil + Fácil → F)? ¿se conservan como históricos?
3. Hay una prueba que **fija** la escala en 5: `AdministracionTests.El_catalogo_de_dificultades_tiene_la_escala_de_1_a_5`. Habrá que cambiarla, y eso es correcto, pero conviene saberlo.
4. `UQ_CatGradoDificultad_Valor` impide reusar valores sin liberarlos primero.

**Qué falta:** decisión del área sobre los dictámenes existentes, luego columna `Activo`, migración del catálogo y actualización de la prueba.

**Cómo comprobar:** el selector del formulario y el del juez ofrecen tres opciones en letra; los reactivos dictaminados antes siguen mostrando algo coherente; ningún dictamen queda sin dificultad.

### RT-J04 · El revisor no puede cambiar la respuesta correcta — ALTA

| | |
|---|---|
| **El área describió** | *«en cada una de esas revisiones se puede realizar un ajuste. Se puede hacer desde una coma hasta la respuesta correcta»* [00:37:08] |
| **El sistema permite** | Al juez: cambiar la descripción y la imagen del reactivo. **Nada de las respuestas.** |
| **Evidencia** | `EvaluacionJuezEntrada` solo tiene `Descripcion`, `Imagen`, `QuitarImagen`, `RowVer`, `GradoDificultadId`, `Puntuacion`, `Observacion` ([Evaluacion/Modelos.cs](../src/BancoReactivos.Api/Evaluacion/Modelos.cs)) |

Hoy, para cambiar la respuesta correcta hay que salir del flujo del juez y pedírselo al ADMIN o al capturista dueño del reactivo. Eso convierte en un trámite lo que el área describe como parte normal de la revisión.

**Qué falta:** extender `EvaluacionJuezEntrada` con las respuestas, aplicar las mismas reglas de validación del alta (al menos una correcta, texto o imagen por respuesta), respetar el control de concurrencia por `RowVer` que ya existe, y asegurar que la bitácora registre el cambio de `EsCorrecta`. El trigger `trg_Respuesta_Bitacora` ya existe y hay prueba de que funciona (`Editar_respuestas_agrega_modifica_y_elimina`), así que la base está puesta.

**Cómo comprobar:** un juez cambia la respuesta correcta de un reactivo asignado, el cambio queda en bitácora con el valor anterior y el nuevo, y un segundo juez con el mismo reactivo recibe `409` si edita con una versión vencida.

---

## Deficiencia técnica que debe atenderse antes de todo lo anterior

### El script de despliegue de RIMA está desalineado con el código — ALTO

Esto no viene de la reunión; lo encontré al inspeccionar el repositorio, y es lo más urgente del informe.

`database/rima_crear_objetos.sql` es el script que se entrega al DBA para crear los objetos en `ReactivosRIMA`. Su encabezado declara ser *«la concatenación de 002, 003, 004, 005, 007, 011, 012, 013, 015, 016»*. **No incluye 017.** Comprobado:

```
grep -c "Argumentacion|GradoDificultadPropuesto" database/rima_crear_objetos.sql  →  0
```

Pero la API lee y escribe esas columnas sin condición alguna: [ReactivoRepositorio.cs:14-15](../src/BancoReactivos.Api/Reactivos/ReactivoRepositorio.cs#L14) en `ColumnasFila`, :69-70 en el `INSERT` y :87-88 en el `UPDATE`.

**Consecuencia:** una instalación nueva de RIMA con ese script produce una API que falla al listar y al dar de alta reactivos.

**Agravante:** `017_argumentacion_dificultad.sql` empieza con `USE BancoReactivos;`, así que tal como está **no se puede ejecutar sobre `ReactivosRIMA`** sin editar esa línea a mano.

**Qué falta:** regenerar `rima_crear_objetos.sql` incluyendo 017, y parametrizar o quitar el `USE` de los scripts de migración. Es trabajo de minutos.

**Cómo comprobar:** crear una base vacía, correr solo `rima_crear_objetos.sql` y `rima_datos_iniciales.sql`, apuntar la API ahí y dar de alta un reactivo con argumentación. Debe funcionar sin pasos manuales.

---

## Deficiencias técnicas menores

| Deficiencia | Por qué es un riesgo | Evidencia |
|---|---|---|
| 111 de 167 pruebas no corren en el ciclo normal | El 66 % de la cobertura no se ejercita. Requieren `SBR_TEST_CONNECTION` y, como la bitácora es inmutable, dejan datos permanentes | [ApiFixture.cs:17](../tests/BancoReactivos.Api.Tests/ApiFixture.cs#L17) *«Los datos de prueba se conservan»* |
| La argumentación no tiene prueba automatizada | Es la función más nueva del sistema y la única verificada solo a mano | No hay método de prueba que la mencione |
| `web/src/pages/Pendiente.tsx` es inalcanzable | Código muerto que da la impresión de que hay pantallas por venir | [App.tsx](../web/src/App.tsx): el filtro del menú excluye las 9 rutas, así que `Pendiente` nunca se monta |
| El trabajo no tiene respaldo remoto | La migración 017 y 7 archivos modificados existen solo en un disco | `git push` sin resolver; el repositorio remoto responde 404 |
| Dos front coexistiendo (`pages/` y `sbr/paginas/`) | Dos pantallas para lo mismo, con riesgo de arreglar una y no la otra | `Reactivos.tsx` existe en los dos; `pages/reactivos/Formulario.tsx` ya se eliminó por estar muerto |

### Lo que revisé y está bien

Para que la lista anterior se lea en proporción, estas verificaciones no encontraron problema:

- **Ningún endpoint huérfano.** Las 39 rutas de la API son consumidas por el front.
- **Ningún procedimiento huérfano.** Los 14 `usp_*` definidos en `database/` son los 14 invocados desde C#. Uno a uno.
- **Ningún formulario sin persistencia.** Todas las pantallas de captura llegan a su endpoint y a su tabla.
- **Integridad referencial completa.** Las 16 tablas tienen sus FK declaradas; `Bitacora.ReactivoId` es deliberadamente sin FK para conservar la historia, y está comentado como tal.
- **Autorización por omisión denegada.** Toda decisión de permiso termina en `_ => false`. Un rol nuevo no hereda permisos por accidente.
- **Ningún secreto versionado.** `ConnectionStrings` y `VaultUri` están vacíos en `appsettings.json`; el `.gitignore` cubre `appsettings.Local.json`, `secrets.json`, `.env*` y `.llaves-dev/`.
- **Concurrencia resuelta.** `RowVer` con `rowversion`, y pruebas de dos jueces editando a la vez y dos diseñadores seleccionando el mismo reactivo.
- **Inyección de fórmulas en Excel neutralizada** en la exportación CSV ([exportarReactivos.ts](../web/src/sbr/exportarReactivos.ts)).

No propongo reescribir nada del sistema. Lo construido es sólido y debe conservarse: lo que falta se agrega alrededor.
