# REACTIVOS BU — Diagnóstico y plan de continuidad

## 1. Resumen ejecutivo

**El proyecto cuenta con una implementación reportada y documentación funcional, técnica y operativa. El siguiente paso útil es verificarla de forma reproducible, no reiniciar el desarrollo.**

Los documentos describen el flujo completo: captura de reactivos → asignación a jueces → evaluación → selección por el Diseñador → uso en exámenes, con cifrado y auditoría.

**No hay evidencia suficiente para declarar el sistema validado o listo para producción.** En lo recibido:

- Se reportan cambios en base de datos, API e interfaz, pero no se aportan sus archivos de implementación ni resultados de compilación.
- Las pruebas de integración y los scripts `006`, `008` y `009` figuran como no ejecutados.
- La revisión visual y de usabilidad figura como pendiente.
- Existe un incidente documentado de pérdida de llaves en `BancoReactivos_Test`.
- El recorrido de pruebas y el archivo de reactivos no incorporan todos los cambios posteriores.
- No se aportan evidencias de configuración ni pruebas de recuperación de producción.

**Prioridad propuesta:** habilitar un ambiente de pruebas aislado con llaves disponibles, reconciliar los documentos y ejecutar un recorrido integral con evidencia.

No se proporcionaron responsables, calendario, versión del repositorio ni ambiente vigente. Por ello, este plan establece secuencia y prioridades, **sin atribuir compromisos ni fechas**.

---

## 2. Estado respaldado por fuentes

“Reportado” significa que aparece en los documentos; no equivale a verificación independiente.

| Frente | Hecho documentado | Pendiente o límite de evidencia | Fuente |
|---|---|---|---|
| Modelo de datos | Diccionario v2.2: cuatro roles, contenido cifrado, asignaciones por ciclo, exámenes y bitácora | Contrastar con esquema instalado y migraciones ejecutadas | `diccionario-de-datos.md` |
| Reglas funcionales | Flujo, permisos y transiciones descritos de principio a fin | Probarlos en una versión identificada | `flujo-del-sistema.pdf` |
| Base de datos | Se reportan el cambio a `DISEÑADOR` y el parámetro de cancelación de aplicados en `0` | Confirmar ambos en bases existentes | `cambios-solicitados.md`, §§1 y pendientes |
| API | Se reportan guía configurable y consulta de asignaciones vigentes para evitar pares repetidos | Verificar endpoints, autorización y comportamiento | `cambios-solicitados.md`, §2 |
| Interfaz | Se reportan tema oscuro, ajustes institucionales y marco unificado al 28 de octubre de 2026 | No se aporta revisión en navegador | `cambios-solicitados.md`, §§3, 5 y 6 |
| Pruebas | El recorrido indica que se probó la API con scripts | No se adjuntan resultados; integración SQL pendiente | `recorrido-por-rol.md`; `cambios-solicitados.md` |
| Datos de prueba | Hay 30 reactivos ficticios y 18 casos de validación | Actualizar captura para argumentación y confirmar catálogos disponibles | `reactivos_de_prueba.xlsx`; diccionario v2.2 |
| Llaves de pruebas | Se reporta contenido irrecuperable en `BancoReactivos_Test` por llaves inexistentes | Determinar alcance actual y preparar datos nuevos recuperables | `cambios-solicitados.md`, pendientes |
| Producción | Existe guía de permisos, TLS, TDE, respaldos, Key Vault y despliegue | Son instrucciones y plantillas, no evidencia de implementación | `operacion.md` |
| Trazabilidad | Se menciona una verificación de requerimientos | El HTML recibido está truncado; no permite revisar sus estados | `verificacion-requerimientos.html` |

### Conclusión del estado

- **Documentado:** arquitectura de datos, reglas, flujo y operación esperada.
- **Implementación reportada:** cambios de interfaz, API y base.
- **No acreditado:** ejecución satisfactoria del flujo completo, pruebas SQL pendientes, recuperación y preparación de producción.
- **Porcentajes de avance:** no calculables con la evidencia disponible.

---

## 3. Inconsistencias y decisiones de continuidad

| Hallazgo | Impacto | Tratamiento propuesto |
|---|---|---|
| El recorrido pide usar `BancoReactivos_Test`, pero cambios solicitados advierte que contiene datos sin llaves y sugiere `-Trabajo` | Pruebas fallidas o modificación accidental de datos de trabajo | **No ejecutar el recorrido destructivo en la base de trabajo.** Preparar una base aislada con llaves propias y datos ficticios |
| El recorrido describe una base vacía con área General; el Excel presupone más áreas y ejemplos | Casos imposibles de reproducir tal como están | Definir y registrar una única preparación de datos para la ejecución |
| El diccionario exige argumentación al guardar, pero el Excel y el recorrido no la incluyen | Altas supuestamente válidas podrían rechazarse | Incorporar argumentación a los 30 casos y al recorrido; cubrir su ausencia como caso negativo |
| El menú y algunos botones del recorrido/PDF son anteriores al marco unificado | Falsos defectos por comparar con textos antiguos | Usar los cambios del 28 de octubre como referencia documental más reciente de navegación, pendiente de cotejo con código |
| El recorrido espera un error al reenviar al mismo juez; los cambios describen prevención y envío parcial | Prueba insuficiente del comportamiento nuevo | Cubrir juez con todos los seleccionados, con algunos y sin asignaciones; comprobar ausencia de duplicados |
| El recorrido propone crear dificultad 6, mientras flujo y diccionario describen escala 1–5 | Ambigüedad funcional | Confirmar la regla autorizada antes de aprobar ese caso; no ampliar ni restringir por inferencia |
| El PDF dice que cada envío inicia un ciclo; el diccionario indica incremento al volver de Evaluado a Registrado | Confusión sobre unicidad de asignaciones | Precisar que agregar jueces al ciclo vigente no implica necesariamente uno nuevo; verificar la transición en pruebas |
| El cifrado se describe en términos generales, pero el diccionario deja observaciones, indicaciones y metadatos en claro | Expectativas de seguridad incorrectas | Documentar qué campos se cifran y revisar que los campos libres en claro no reciban contenido sensible del reactivo |
| URLs de manual e incidencias pendientes; privacidad usa una variable de entorno | Enlaces incompletos en entrega | Confirmar destinos y probarlos en el despliegue |

---

## 4. Objetivo y alcance

### Objetivo

**Obtener una versión identificada, verificable y recuperable del Banco de Reactivos**, con el flujo completo por rol validado, documentación coherente y evidencia suficiente para decidir su liberación.

### Alcance de continuidad

1. Inventario de versión, configuración, migraciones y llaves.
2. Ambiente de pruebas aislado y datos reproducibles.
3. Validación de base de datos, API e interfaz.
4. Pruebas de permisos, concurrencia, auditoría y cifrado.
5. Corrección de defectos encontrados y pruebas de regresión.
6. Actualización de documentación y datos de prueba.
7. Verificación operativa de despliegue, respaldo y restauración.

### Fuera de alcance sin autorización adicional

- Nuevos módulos, roles funcionales o cambios de reglas de negocio.
- Rediseño integral de la interfaz.
- Recuperación de contenido cifrado cuando no exista una copia válida de su llave.
- Eliminación o recreación de bases con datos útiles sin autorización.
- Fijar plazos de retención, dominio, infraestructura o fechas de liberación no definidos.

---

## 5. Plan priorizado por fases

**P0:** bloquea una validación segura o compromete integridad/confidencialidad.  
**P1:** necesario para completar y aceptar el flujo.  
**P2:** consolidación documental o mejora no bloqueante.

Las prioridades son propuestas de este plan.

| ID | Prioridad | Tarea concreta | Dependencia | Entregable y criterio de aceptación |
|---|---|---|---|---|
| **F1.1** | P0 | Identificar repositorio, revisión, configuración y bases utilizadas | Acceso al código y al ambiente | **Ficha de versión:** revisión identificada, componentes, bases y comandos de arranque; sin secretos |
| **F1.2** | P0 | Inventariar llaves disponibles y registros afectados en pruebas | Acceso autorizado a base y almacén | **Diagnóstico de llaves:** alcance del incidente registrado; contenido no recuperable distinguido del utilizable |
| **F1.3** | P0 | Preparar base y llaves exclusivas de prueba | F1.1–F1.2 | **Ambiente reproducible:** permite crear y abrir un reactivo sin modificar la base de trabajo |
| **F1.4** | P0 | Contrastar esquema instalado y migraciones, incluidas 015, 016 y 017 | Código SQL y F1.3 | **Inventario de migraciones:** columnas, restricciones, rol y parámetro coinciden con la referencia aprobada |
| **F2.1** | P1 | Reconciliar navegación, asignaciones, ciclos, dificultad y campos de captura | Código y confirmación de ambigüedades | **Matriz de referencia:** cada discrepancia queda resuelta o expresamente pendiente |
| **F2.2** | P1 | Actualizar datos ficticios y preparación de catálogos | F2.1 | **Paquete de prueba:** 30 reactivos con argumentación y áreas disponibles; casos negativos independientes |
| **F2.3** | P1 | Actualizar el recorrido por rol y su orden | F2.1–F2.2 | **Guion ejecutable:** no depende de asignaciones previamente canceladas ni de datos inexistentes |
| **F3.1** | P0 | Compilar API y front; ejecutar integración y scripts `006`, `008`, `009` en aislamiento | F1.3–F1.4 | **Informe técnico:** versión, comando, resultado y fallos conservados; ninguna prueba pendiente se presenta como aprobada |
| **F3.2** | P0 | Probar permisos y reglas directamente contra API | F3.1 | **Evidencia de seguridad funcional:** no hay lectura o modificación fuera del rol y pertenencia autorizados |
| **F3.3** | P1 | Ejecutar flujo completo de captura, juicio y examen | F2.3 y F3.1 | **Expediente funcional:** estados, selección, bloqueo por uso y liberación coinciden con las reglas |
| **F3.4** | P0 | Validar cifrado, bitácora, concurrencia, rotación y reenvoltura | F3.1; llaves respaldadas | **Informe de integridad:** contenido legible tras operaciones válidas, alteración detectada y auditoría protegida |
| **F4.1** | P1 | Revisar navegador, móvil, teclado, tema oscuro y marco común | Versión funcional disponible | **Registro visual:** evidencia por pantalla y defectos clasificados |
| **F4.2** | P1 | Corregir defectos y repetir casos afectados y flujo principal | F3 y F4.1 | **Informe de regresión:** cada corrección enlazada a una prueba; bloqueos resueltos |
| **F5.1** | P0 | Verificar permisos SQL, TLS, HTTPS, proveedor de llaves y secretos del destino | Ambiente de despliegue definido | **Lista de operación comprobada:** no usa cuenta SQL privilegiada ni proveedor Local en producción |
| **F5.2** | P0 | Ejecutar restauración de base y material criptográfico en entorno separado | Respaldos disponibles; F5.1 | **Acta de recuperación:** restauración real y apertura de contenido representativo; `VERIFYONLY` no basta |
| **F5.3** | P1 | Cerrar URLs, retención, registro persistente y documentación | Definiciones institucionales | **Paquete de entrega:** configuraciones verificadas y decisiones operativas registradas |
| **F5.4** | P1 | Consolidar evaluación de liberación | F3–F5 | **Dictamen:** apto/no apto, evidencia, excepciones y pendientes explícitos |

**Responsables y fechas de todas las tareas:** no proporcionados; pendientes de asignación.

---

## 6. Criterios de aceptación del sistema

Los siguientes criterios derivan de los documentos; su comprobación sigue pendiente.

| Área | Resultado que debe demostrarse |
|---|---|
| Captura | Clave única; argumentación exigida al guardar; respuestas con texto, imagen o ambos; validaciones de cantidad, correctas, formato y tamaño según reglas documentadas |
| Permisos | Capturista limitado a los propios y al estado permitido; Juez a sus asignaciones; Diseñador a funciones y contenido autorizados; Administrador sin facultad de crear o modificar exámenes |
| Asignaciones | No se repite el par reactivo–juez dentro del mismo ciclo; la selección parcial envía solo lo faltante |
| Evaluación del juez | No concluye sin dificultad y puntuación válidas; la evaluación concluida no se modifica |
| Estado del reactivo | Pasa a Evaluado cuando no hay asignaciones pendientes y existe al menos una concluida |
| Uso en exámenes | Solo se seleccionan Evaluados disponibles; no se repiten en otra evaluación vigente; el uso bloquea cambios y se libera al quitar o cancelar cuando corresponda |
| Exámenes aplicados | No se modifican; su cancelación se rechaza con `EXAMEN_CANCELAR_APLICADO = 0` |
| Concurrencia | Una edición obsoleta no sobrescribe silenciosamente otra |
| Cifrado y auditoría | Los campos definidos como cifrados llegan cifrados a SQL; la bitácora no admite actualización o eliminación; descifrado y exportación dejan registro |
| Interfaz | Marco consistente en pantallas nuevas y anteriores; controles utilizables en móvil, teclado y tema oscuro; errores sin pantallas en blanco |
| Recuperación | Después de restaurar base y llaves se puede abrir el contenido, no únicamente consultar tablas |

**Criterio de cierre propuesto:** no liberar con defectos abiertos que permitan acceso indebido, pérdida de contenido, alteración de bitácora, duplicación de uso o interrupción del flujo principal. Las excepciones menores deben quedar documentadas y aceptadas explícitamente.

---

## 7. Riesgos y dependencias críticas

| Riesgo | Consecuencia | Mitigación |
|---|---|---|
| Llaves ausentes o eliminadas prematuramente | Pérdida irreversible de contenido | Inventario, respaldo y restauración comprobada; no borrar llaves retiradas antes de verificar dependencias |
| Pruebas sobre datos de trabajo | Cambios o pérdida de información útil | Aislamiento obligatorio de base, llaves y credenciales |
| Migraciones incompletas | Fallos de captura, roles o estados | Contrastar esquema real y ejecutar migraciones controladas |
| Guion desactualizado | Falsos resultados y pruebas incompletas | Reconciliar documentos antes del recorrido |
| Diferencias entre interfaz y servidor | Restricciones eludibles | Probar API además de ocultamiento de botones |
| Rotación no comprobada | Reactivos o historia que dejan de abrir | Respaldar y validar contenido actual e histórico después de rotar |
| Respaldo solo documental | Recuperación fallida en incidente | Restauración real en otro entorno con lectura de reactivos |
| Retención y monitoreo indefinidos | Crecimiento sin control y eventos no atendidos | Resolver política institucional y destino persistente de registros |

### Información indispensable aún no recibida

- Repositorio o archivos de implementación y revisión a validar.
- Estado actual de bases, migraciones y llaves.
- Evidencias de pruebas anteriores.
- EDT completo y HTML de verificación sin truncar.
- Ambiente objetivo de despliegue.
- Responsables, disponibilidad y autoridad de aceptación.
- Definiciones institucionales pendientes: enlaces y retención.

---

## 8. Primer bloque de trabajo recomendado

**Iniciar con F1.1–F1.4 y F2.1.** Su resultado debe ser:

1. Una versión identificada.
2. Una base de pruebas aislada con contenido descifrable.
3. Un inventario real de migraciones y llaves.
4. Una referencia documental reconciliada.
5. Un registro explícito de lo que todavía no puede verificarse.

Este bloque evita repetir el incidente de llaves y convertir diferencias documentales en supuestos defectos. Después permite ejecutar pruebas con resultados confiables.

**Diagnóstico final:** continuidad orientada a **validación y preparación operativa**, con implementación reportada pero aceptación aún no demostrada. No corresponde declarar nuevos avances, recuperación de datos ni preparación para producción sin evidencia de ejecución.