# 04 · Cambios y requerimientos nuevos de la reunión

Lo que la reunión del 19 de noviembre de 2026 **agrega o modifica** respecto de lo que el proyecto tenía contemplado. Las marcas de tiempo son las de la transcripción.

Para separar lo nuevo de lo ya contemplado usé como línea base `docs/verificacion-requerimientos.html`, que es el inventario de requerimientos del propio proyecto (EDT con RF-01 a RF-26, RN-01 a RN-16, CU-01 a CU-07 y CA-01 a CA-15), más el estado real del código.

> **Advertencia de numeración.** El proyecto ya tiene un catálogo RF-01…RF-26 y existe además un borrador anterior con RF-01…RF-23 que usa **los mismos códigos para cosas distintas**. Para no agravar la colisión, en esta auditoría uso el prefijo propio **RT-** (requerimiento de transcripción). Antes de llevar esto a un documento formal hay que unificar la numeración.

---

## 1. Funcionalidades nuevas

Nueve funcionalidades que no estaban contempladas en ningún documento previo del proyecto.

### N1 · Rol «Validador de los entes» — [00:30:22]
El área necesita un rol que acepte o rechace los perfiles de los docentes. Nació en la reunión misma: el analista preguntó cómo llamarlo y la respuesta fue *«Validador de los entes»*, seguida de *«Sí, yo creo que así ya lo vamos pensando»*.

Son seis personas, cada una asociada a un grado. El volumen de rechazo es bajo —*«no rechazamos perfiles, creo que han sido un par y ha sido básicamente por documentación»*— pero la función debe existir: *«sí es necesario que el sistema tenga esa opción»*.

**Impacto técnico:** no es configuración. La autorización está en código contra cuatro constantes y un rol nuevo entra sin permisos.

### N2 · Dos tablas de especificaciones distintas — [00:12:32]
No es una tabla, son dos, y el área pidió expresamente no confundirlas:

> *«Nosotros generamos dos tablas, una para el pilotaje y una ya para la aplicación. La que nos importa es la de la aplicación. La del pilotaje esa se mueve constantemente. No es un producto final, pero la de la aplicación sí.»*

La de aplicación se publica en el micrositio y los docentes la consultan después de RIMA para ver en qué reactivos salió bajo su grupo.

### N3 · Catálogo de temario de 3.º de secundaria — [00:26:51]
Un catálogo **separado** de contenidos y PDA, porque el examen de 3.º lo proporcionó el Politécnico Nacional y sus reactivos están asociados a temas, no a contenidos del plan analítico.

> *«Entonces este tendría que ser un insumo distinto a los contenidos y los PDFs, porque también se utiliza para los reactivos de tercero de secundaria.»*

*(La transcripción dice «PDFs»; por el contexto se refiere a los PDA. No lo corrijo en la cita.)*

Es de uso público —se sube al sitio de registro de bachilleratos— y abarca más disciplinas que contenidos y PDA: además de matemáticas y español incluye geografía y otras.

### N4 · Carta de confidencialidad con firma en línea — [00:23:30]
Que la carta se genere, se llene y se firme en el sistema, en lugar de imprimirse. Es paso previo obligatorio a la elaboración: cuando el analista lo propuso así, la respuesta fue *«Sí, sí, muy paso previo»* [00:30:22].

La firma en línea quedó como propuesta favorable pero sin decisión: ver sección 5.

### N5 · Enlace a CONALITEG — [00:28:35]
Para que el docente haga la referencia bibliográfica con los libros de texto. Surgió como duda del área y se cerró con un sí:

> *— ¿Sería como que permitirle un enlace?*
> *— Sí.*
> *— Sí, más que de consulta sería para poder hacer la referencia con los libros.*

### N6 · Módulo de análisis psicométrico — [00:33:43, 00:35:23]
Alfa de Cronbach por grado, media de aciertos por reactivo y conteo de issues, con las reglas de decisión del área. Hoy lo hacen en una herramienta aparte.

> *«Entonces, si a través del sistema podemos lograr como todos estos parámetros, a nosotros también nos facilitaría mucho el ejercicio.»*

### N7 · Detección de contenido y PDA repetidos — [00:08:57]
Que el sistema detecte cuando varios reactivos comparten contenido y PDA, para poder descartar:

> *«Incluso va a haber reactivos que vamos a decir, no, se puede eliminar porque vienen tres reactivos con el mismo contenido y el mismo PDA, y esta tabla nos da el insumo de información.»*

### N8 · Base histórica de docentes participantes — [00:23:30]
Conservar la base de todos los docentes que han participado, para convocarlos a otros procesos. El área la usa hoy para armar comités —mencionó uno de física— y para atender pedidos de básica (*«requerimos 10 ATPs»*).

> *«Esta base de docentes que participan en el IMBA nos acerca mucho a la comunidad docente. Nos permite identificar a quién tiene estas habilidades.»*

*(«IMBA» parece error de transcripción por «RIMA». Se conserva.)*

### N9 · Observaciones de campo por reactivo — [00:08:57]
Las observaciones que surgen durante la aplicación en campo, distintas de las del juez:

> *«empiezan a preguntar, a este reactivo no lo entiendo, ¿me lo puede explicar? Pues nosotros ya tenemos que hacer esa observación.»*

---

## 2. Cambios de alcance

Cosas que el proyecto ya contemplaba, pero que la reunión redefine.

### C1 · El sistema deja de ser el soporte de un formato y pasa a ser el proceso — [00:32:02]
El cambio de alcance más grande, y el área lo dijo ella misma:

> *«No sé si el sistema ya pudiera funcionar sin el formato de elaboración de reactivos, porque el formato es para nosotros, pero tal vez para la elaboración de reactivos ya no sería necesario un formato como tal… no sé si sea necesario como mantener el nombre de formato de elaboración de reactivos, sino que más bien ya sea el sistema de la margen de reactivos.»*

*(La última frase está confusa en la transcripción; se conserva tal cual. Por el contexto se entiende «el sistema de banco de reactivos».)*

Lo que implica: el docente ya no llena un documento que luego se captura. Captura directo en el sistema, y el sistema produce los documentos que el área necesita. Esto confirma la dirección del SBR actual, pero amplía su alcance a todo el ciclo.

### C2 · El registro del docente entra al sistema — [00:03:40]
Antes: el docente manda correo con documentos más un formulario externo, y el área cruza la información a mano. La reunión lo mueve al sistema:

> *— ¿Consideras que sería bueno tenerlo en el sistema? ¿Que puedan registrarse en el sistema?*
> *— A mí se me haría como más apropiado a través del sistema porque entonces ya estaríamos hablando de que ya hay como un antecedente de esos docentes.*

### C3 · La dificultad pasa de escala numérica a letra — [00:17:59]
Decisión tomada en la reunión. El sistema tiene cinco grados numéricos; el área trabaja con tres letras:

> *— Ahí le podemos poner, si lo hacemos con número, es 1, 2 o 3. Si lo hacemos con letra, es F, M o D. Fácil, medio o difícil.*
> *— A nosotros nos funciona en los comités con letra… Nosotros sí nos acomodamos con la letra.*

**Es un cambio, no un requerimiento nuevo:** la dificultad ya existe en el sistema, con la escala equivocada. Ver el conflicto RT-E05 en el entregable 03.

### C4 · El elaborador se identifica por la sesión, no por un campo — [00:05:26]
El formato impreso llevaba el nombre del elaborador escrito a mano. Ya no hace falta:

> *«es importante que tenga el nombre del elaborador, que en este caso ya no sería necesario porque ya tendría la identificación.»*

El sistema **ya lo resuelve así** (`dbo.Reactivo.CreadoPorUsuarioId`). Es una confirmación de que la decisión de diseño fue la correcta.

### C5 · El campo formativo se agrega como columna — [00:12:32]
Durante la reunión el área notó que faltaba y pidió agregarlo:

> *— Y falta una, pero bueno, para los fines no es tan relevante, que es el campo formativo… Agregó una columna que diga ciencias.*
> *— Sí, sin problema.*

### C6 · El identificador del reactivo lo genera el sistema — [00:10:40]
> *«Con el sistema creo que se esperaría que cuando un docente agregue un reactivo va generando un identificador. Entonces, el docente ya no va a poder terminar el formato del reactivo, más bien ya tendría que llenar los datos de identificación en el sistema.»*

El sistema hoy **sugiere** la siguiente clave pero deja que el usuario la escriba y la cambie. Es un ajuste menor, no un módulo nuevo.

---

## 3. Reglas de negocio nuevas

Reglas que la reunión establece y que no estaban en ningún documento del proyecto.

| # | Regla | Cita | Momento |
|---|---|---|---|
| RN-N1 | Todo reactivo debe tener identificado un contenido y un PDA | *«Todos los reactivos tienen que tener identificado un contenido y un PDA»* | 00:02:xx |
| RN-N2 | El docente no elige libremente: se le asigna contenido y PDA | *«no podemos arriesgarnos a decirles, hagan reactivos de lo que quieran… Les asignamos un contenido y un PDA»* | 00:16:04 |
| RN-N3 | Contenido y PDA se identifican por su texto, no por número ni letra | *«Nosotros siempre tomamos el texto. Porque oficialmente en el plano analítico no están enumerados»* | 00:16:04 |
| RN-N4 | La carta de confidencialidad es paso previo a la elaboración | *«Sí, sí, muy paso previo»* | 00:30:22 |
| RN-N5 | Un formato incompleto se descarta | *«Si hay algún formato que no llega completo por cualquier razón, nosotros lo descartamos»* | 00:05:26 |
| RN-N6 | Alfa de Cronbach: < 0.7 exige análisis profundo; ≥ 0.8 es el indicado | *«Si el alfa es bajito, menos de 7, tiene que ser un análisis más profundo. Si es 8, o arribita de 8, es el indicado»* | 00:35:23 |
| RN-N7 | Media de aciertos cercana al 90 % → se descarta el reactivo | *«si es el 90%, casi casi regalaste la pregunta y descartamos el reactivo»* | 00:35:23 |
| RN-N8 | Media de aciertos muy baja → revisión obligatoria | *«Tenemos obligatoriamente que revisar el reactivo»* | 00:35:23 |
| RN-N9 | 1 o 2 issues → se revisa; 3 o 4 issues → se descarta | *«Si tiene un issue o dos, se revisa el reactivo. Pero si tenemos tres o cuatro issues, se descarta»* | 00:35:23 |
| RN-N10 | Los indicadores se calculan por grado, nunca de forma global | *«la verdad es que si se hace siempre por el lado, no es general»* | 00:35:23 |
| RN-N11 | El resultado se confronta con el nivel de dificultad asignado | *«lo tenemos que confrontar con el nivel de dificultad»* | 00:35:23 |
| RN-N12 | El campo formativo se deriva de la disciplina | *«Español corresponde a lenguajes. Y matemáticas y ciencias corresponden a pensamiento científico»* | 00:12:32 |
| RN-N13 | Un docente puede participar en más de un grado | *«Hay pocos docentes que participan en más de un grado. Este año fueron siete»* | 00:01:55 |
| RN-N14 | Los datos sensibles del docente son el correo y el teléfono | *«creo que el único dato sensible es el correo y el teléfono»* | 00:30:22 |
| RN-N15 | No hay restricción de perfil: participan supervisores, ATP, directores, maestros y jefes de sector | *«Aunque no hay una restricción en el perfil, en la convocatoria»* | 00:21:43 |
| RN-N16 | La aceptación depende más de la suficiencia que del perfil | *«generalmente tiene que ver más con la suficiencia»* | 00:21:43 |
| RN-N17 | La tabla de pilotaje no es producto final; la de aplicación sí | *«La del pilotaje esa se mueve constantemente. No es un producto final, pero la de la aplicación sí»* | 00:12:32 |
| RN-N18 | En la revisión final se puede cambiar desde una coma hasta la respuesta correcta | *«Se puede hacer desde una coma hasta la respuesta correcta»* | 00:37:08 |
| RN-N19 | El número de reactivo de la tabla es del acomodo nuevo, no del orden de entrega | *«entendemos el número de reactivo a un acomodo nuevo, no ya al que nos lo entregaron»* | 00:10:40 |
| RN-N20 | El descriptor del PDA debe ser corto y específico | *«que no sea tan grande, que sea muy específico de lo que queremos lograr con ese reactivo»* | 00:14:17 |

---

## 4. Procesos que deben modificarse

### P1 · El flujo completo que el analista recapituló y el área validó — [00:30:22]
Al final de la reunión el analista leyó el proceso y el área lo corrigió sobre la marcha. Este es el flujo acordado, con las dos correcciones que el área introdujo:

```
1. Lanzar la convocatoria para elaboradores de reactivos RIMA
2. El docente ingresa a la plataforma y se registra
3. Captura su información general, su CBE y documentos probatorios
4. El área acepta o rechaza el perfil                    ← rol Validador (N1)
5. Si es aceptado, se le permite el ingreso
6. Descarga el temario de uso público
7. Genera y acepta la carta de confidencialidad          ← CORRECCIÓN del área:
                                                            va aquí, es paso previo
8. Elabora los reactivos en la plataforma                ← CORRECCIÓN del área:
                                                            ya no es un "formato",
                                                            es el sistema mismo
9. Se genera la tabla de especificaciones
```

La etapa de revisión de la tabla en campo quedó sin resolver en esa recapitulación: el analista preguntó si seguía aplicando y la respuesta derivó hacia el pilotaje y la versión 0, sin cerrar el punto.

### P2 · El proceso de 8 etapas que describe el área completa
Lo que la reunión describe en su conjunto, más allá de la recapitulación:

```
1. Convocatoria y registro          →  3. Carta         →  4. Asignación de contenido/PDA
                                                                      ↓
8. Ensamble y publicación  ←  7. Pilotaje y psicométrico  ←  5-6. Elaboración y jueceo
```

El sistema actual cubre las etapas **5 y 6**.

### P3 · El pilotaje se formaliza con una versión 0 — [00:32:02]
Hoy: el área se lleva la tabla a campo, pilotea y hace los psicométricos a mano. La reunión pide que el sistema arroje el conjunto de reactivos a pilotear y que exista una versión explícita para eso.

### P4 · El análisis cualitativo se alimenta del psicométrico — [00:35:23]
Hoy el área señala a mano qué reactivos tuvieron más de dos issues y convoca figuras para analizarlos. Con el módulo psicométrico, esa lista de trabajo la produciría el sistema.

---

## 5. Solicitudes que quedaron como propuestas

Tres puntos se discutieron sin que hubiera decisión. **No deben programarse hasta que el área confirme.**

### PC1 · Firma en línea de la carta de confidencialidad — [00:23:30]
> *— ¿Y sería necesario que se imprimiera? O desde ahí puede quedar, en lugar de imprimirse una hoja, que con un link del profe también ya firme.*
> *— Yo creo que sería más fácil. De hecho, nosotros lo pedimos en electrónico.*

Favorable pero sin cerrar. Hoy los grupos presenciales la entregan en disco y el virtual por correo. Falta decidir qué tipo de firma y si tiene validez suficiente para el área.

### PC2 · Descarga de formatos desde el sistema — [00:26:51]
> *— Entonces tienes que estos datos los puedan descargar del sistema, ¿no? Estos formatos. O listas descargables.*
> *— Algunos los podría generar el sistema y que este apareciera solo en tercer grado, porque en los otros grados no tendría sentido.*

Queda claro el temario, no el resto de la carpeta. Falta la lista concreta de qué se descarga y qué genera el sistema.

### PC3 · Alcance de la integración con CONALITEG — [00:28:35]
Se acordó *«permitir un enlace»*, pero no si es solo un enlace o una integración que traiga datos del libro. La diferencia de costo es de horas contra semanas.

### Advertencia general de alcance
Todo lo levantado en esta reunión está sujeto a una condición que el líder del proyecto puso explícitamente al principio [00:03:40]:

> *«La intención es tomar las notas de todo lo que se pueda llegar a requerir. Después lo vamos a analizar y hacemos una estimación para ver si nos alcanza el tiempo para hacer todo lo que se requiere. O a lo mejor después hacemos algún pequeño ajuste para tratar de salir del tiempo.»*

Es decir: **nada de este levantamiento es compromiso de entrega todavía.** Es el insumo para estimar y recortar.

---

## 6. Decisiones que necesitan confirmación

Diez decisiones que el área usuaria debe cerrar antes de que valga la pena programar. Siete salen de la reunión; tres surgen al confrontar la reunión con el código.

| # | Decisión | Por qué no se puede avanzar sin ella | Origen |
|---|---|---|---|
| D1 | Qué pasa con los dictámenes de dificultad ya emitidos en la escala de 5 al migrar a F/M/D | ¿Se remapean? ¿Se conservan como históricos? Hay reactivos ya dictaminados con 4 de los 5 valores | Código + [00:17:59] |
| D2 | Qué cuenta como «issue» | La regla de 1–2 revisar / 3–4 descartar es clara, pero sin la definición habría que inventarla | [00:35:23] |
| D3 | Formato del archivo de ceros y unos de los lectores | Sin él no se puede construir la carga de resultados | [00:33:43] |
| D4 | Dónde está el ejemplo de psicométricos que el área dijo haber enviado | Resolvería D2 y D3 de un golpe. No está en el repositorio | [00:33:43] |
| D5 | El docente elaborador: ¿rol `CAPT` extendido o rol nuevo? | Cambia el diseño del módulo de docentes y el riesgo sobre un rol ya probado | Código |
| D6 | ¿`CatArea` se renombra a Disciplina o se agrega Disciplina aparte? | Renombrar es más limpio y toca 5 vistas, 3 procedimientos y el front | Código + [00:12:32] |
| D7 | Columnas exactas de cada tabla de especificaciones | La transcripción nombra ocho; hace falta un archivo real para fijar el resto | [00:12:32] |
| D8 | Tipo de firma de la carta y su validez | Es PC1 | [00:23:30] |
| D9 | Alcance de CONALITEG: enlace o integración | Es PC3. Horas contra semanas | [00:28:35] |
| D10 | ¿El sistema publica en el micrositio o solo genera el archivo? | Lo segundo es mucho más barato y probablemente suficiente | [00:08:57] |

---

## 7. Lo que la reunión confirma del sistema actual

Para equilibrio: la reunión también valida decisiones de diseño que ya están tomadas y construidas.

| Lo que el área describió | Lo que el sistema ya hace |
|---|---|
| El elaborador se identifica por su sesión, ya no se escribe su nombre [00:05:26] | `dbo.Reactivo.CreadoPorUsuarioId`, con prueba de que el capturista solo ve lo suyo |
| La argumentación es respaldo técnico indispensable [00:05:26] | `ArgumentacionCifrada`, obligatoria al guardar, cifrada como contenido |
| El número de reactivo es del acomodo nuevo [00:10:40] | `ExamenReactivo.Orden` con reordenamiento auditado |
| Confidencialidad: *«que no se desborde la información»* [00:23:30] | Cifrado AES-256-GCM por registro, bitácora inmutable, descifrado auditado |
| En cada revisión se puede ajustar el reactivo [00:37:08] | El juez edita descripción e imagen con control de concurrencia (parcial: no las respuestas) |
| El área autoriza a los docentes [00:22:xx] | Alta de usuarios exclusiva del ADMIN, con contraseña temporal obligatoria |

Esto importa para la conversación con el área: el sistema no está mal construido ni mal orientado. Está incompleto respecto de un proceso que, hasta esta reunión, no estaba levantado por completo.
