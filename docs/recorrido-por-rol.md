# Recorrido de revisión por rol

Lista para revisar el front en el navegador. Está ordenada como el flujo real del sistema: cada paso deja los datos que necesita el siguiente, así que conviene seguirla en orden.

Lo que se probó hasta ahora fue la API con scripts. **Nadie ha visto las pantallas**, así que aquí se busca sobre todo lo visual y la usabilidad: textos poco claros, botones que no se ven, pantallas que se rompen en el móvil o en modo oscuro, mensajes de error confusos.

## Preparación

Use la base de pruebas, no la de trabajo. Desde la raíz del proyecto, en PowerShell:

```powershell
# 1. Compilar el front
cd web; npm install; npm run build; cd ..

# 2. Arrancar la API contra la base de pruebas
$env:ConnectionStrings__BancoReactivos = "Server=(localdb)\MSSQLLocalDB;Database=BancoReactivos_Test;Trusted_Connection=True;TrustServerCertificate=True"
dotnet run --project src\BancoReactivos.Api --launch-profile http
```

Abra `http://localhost:5235`. Para que los cambios de código se vean al guardar, deje la API corriendo y, en otra terminal, ejecute `cd web; npm run dev` y abra `http://localhost:5173`.

| Usuario | Contraseña | Rol |
|---|---|---|
| `admin` | `Cambiar-123!` | Administrador |
| `capturista` | `Cambiar-123!` | Capturista |
| `juez` | `Cambiar-123!` | Juez |
| `diseñador` | `Cambiar-123!` | Diseñador |

La base de pruebas tiene 4 usuarios, ningún reactivo y una sola área ("General"). Si algo queda a medias y quiere empezar de cero, avise y se recrea.

Para cada punto, marque `[x]` si se ve y funciona como se espera. Si no, anote qué pasó en la sección **Hallazgos** del final.

---

## 0. Antes de empezar (cualquier usuario)

- [ ] Abrir `http://localhost:5235` sin sesión lleva a la pantalla de inicio de sesión.
- [ ] Escribir una contraseña incorrecta muestra "Usuario o contraseña incorrectos." y no borra el usuario.
- [ ] Abrir directamente `http://localhost:5235/reactivos` sin sesión lleva al inicio de sesión.
- [ ] Tras entrar, se ve el nombre del usuario y su rol en la barra superior, y solo las opciones de menú de ese rol.
- [ ] Una dirección que no existe (por ejemplo `/algo-raro`) regresa al inicio sin pantalla en blanco.

## 1. Capturista (`capturista`)

Menú esperado: **Reactivos**.

**Alta de reactivos**
- [ ] "Nuevo reactivo" abre el formulario con 2 respuestas vacías.
- [ ] Guardar vacío muestra errores bajo cada campo (clave, área, descripción, respuesta correcta, respuestas sin contenido).
- [ ] Crear `CAP-001`, área General, con descripción, **una imagen** (PNG o JPG pequeña) y 3 respuestas: una solo con texto, una solo con imagen y una con ambos; marcar una como correcta.
- [ ] La vista previa de cada imagen se ve bien antes de guardar y el botón "Quitar" la elimina.
- [ ] Un archivo que no es imagen (por ejemplo un PDF) muestra "La imagen debe ser PNG, JPG o GIF."
- [ ] Una imagen de más de 5 MB muestra el aviso de tamaño.
- [ ] Al guardar se abre el detalle; las imágenes y la respuesta correcta (marcada en verde) se ven bien.
- [ ] Crear `CAP-002` y `CAP-003` más sencillos (solo texto, 2 respuestas) para los pasos siguientes.
- [ ] Intentar crear otro reactivo con la clave `CAP-001` muestra el mensaje de clave duplicada.

**Listado y búsqueda**
- [ ] El listado muestra los 3 reactivos con estatus "Registrado".
- [ ] El filtro por clave (`CAP`) y el de texto funcionan; "Limpiar" restablece todo.
- [ ] Un filtro sin resultados muestra "No hay reactivos con esos filtros."

**Edición y baja**
- [ ] En `CAP-002`, "Editar" carga el formulario con los datos y las imágenes que ya tenía.
- [ ] Cambiar la descripción y guardar actualiza el detalle. **Verificar que las imágenes de `CAP-001` siguen ahí tras editarlo** (la API borra lo que no se reenvía).
- [ ] En `CAP-003`, "Dar de baja" pide confirmación y deja el reactivo "Inactivo"; ya no ofrece editar.
- [ ] El capturista **no** ve las opciones de Enviar a jueces, Evaluaciones, Bitácora ni Administración. Si escribe `/admin` en la barra, regresa al inicio.

## 2. Administrador (`admin`)

Menú esperado: Reactivos, Enviar a jueces, Evaluaciones, Reactivos utilizados, Reportes, Bitácora, Administración.

**Administración → Usuarios**
- [ ] Se listan los 4 usuarios con su rol y estado.
- [ ] "Nuevo usuario" con la opción "Generar una contraseña temporal": al guardar aparece un recuadro con la contraseña, el botón "Copiar" y "Ya la anoté". **Copiarla antes de cerrar el recuadro.**
- [ ] Un usuario con datos vacíos muestra los errores por campo; un usuario repetido muestra el mensaje de duplicado.
- [ ] Una contraseña débil (por ejemplo `123`) muestra los requisitos que faltan.
- [ ] "Editar" un usuario cambia nombre o correo; el usuario no se puede cambiar.
- [ ] "Dar de baja" y "Reactivar" funcionan y el estado de la fila cambia.
- [ ] "Restablecer contraseña" muestra otra contraseña temporal.

**Administración → Roles, Áreas, Dificultad, Estatus, Llaves**
- [ ] Roles: aparecen los 4 con la etiqueta "Sistema"; al editar uno de ellos, la casilla "Activo" está bloqueada.
- [ ] Crear un rol nuevo (por ejemplo `AUDIT`) y editarlo; este sí se puede desactivar.
- [ ] Áreas: crear `MAT - Matemáticas`; al desactivarla, deja de aparecer en el formulario de reactivos del capturista.
- [ ] Dificultad: crear el grado 6 y renombrarlo; el valor no se puede cambiar; repetir el valor muestra un error.
- [ ] Estatus: se ven las tres listas y no hay botones de edición.
- [ ] Llaves: se ve la llave activa y cuántas llaves de datos usan. **No rotar todavía**; se prueba al final (sección 6).

**Reactivos (como administrador)**
- [ ] Ve los reactivos de todos, no solo los suyos.

**Enviar a jueces**
- [ ] Pestaña "Enviar": la lista muestra los reactivos "Registrado" y solo el juez aparece como opción.
- [ ] Marcar `CAP-001` y `CAP-002`, marcar al juez, dejar sin fecha: el resumen dice "2 reactivo(s) × 1 juez(ces) = 2 asignación(es)". Enviar muestra "2 asignación(es) creada(s)".
- [ ] Los dos reactivos desaparecen de la lista "Registrado". Cambiar el filtro a "En evaluación" los muestra.
- [ ] Reenviar `CAP-001` al mismo juez muestra el error "El juez ya tiene una asignación…" sin romper la pantalla.
- [ ] Una fecha límite anterior a hoy se rechaza.
- [ ] Pestaña "Seguimiento": se ven las asignaciones; "Cancelar" funciona solo en las pendientes y pide confirmación.
- [ ] "Reasignar" en una asignación pendiente abre un selector con los demás jueces activos; al confirmar, la fila original queda "Cancelado", aparece una nueva "Asignado" con el juez elegido y el reactivo sigue "En evaluación".

## 3. Juez (`juez`)

Menú esperado: **Mis reactivos**.

- [ ] La bandeja muestra los reactivos asignados; las pestañas Pendientes / En proceso / Concluidos filtran bien.
- [ ] Abrir `CAP-001`: se ven la descripción, la imagen, las respuestas (la correcta marcada) y el formulario de evaluación.
- [ ] Modificar la descripción y "Guardar avance": muestra "Avance guardado." y el estatus pasa a "En evaluación".
- [ ] "Concluir y enviar" sin dificultad o puntuación muestra el error y no envía.
- [ ] Puntuación 11 o -1 se rechaza; 8.5 es válida.
- [ ] Elegir dificultad y puntuación y concluir: pide confirmación; luego el formulario queda de solo lectura y aparece "Esta evaluación ya no es editable."
- [ ] Concluir `CAP-002` también (dificultad distinta, otra puntuación).
- [ ] La pestaña "Concluidos" muestra los dos. El juez no ve ningún otro reactivo del banco.

## 4. Administrador otra vez (resultados)

- [ ] En Reactivos → `CAP-001`, aparece la sección "Resultados de la evaluación" con el juez, su dificultad, puntuación y observación.
- [ ] El reactivo ahora está "Evaluado".
- [ ] Al final del detalle del reactivo aparecen "Evaluación donde se usó" (vacío hasta que un Diseñador lo agregue; después, con enlace a la evaluación) e "Historial de cambios" con los últimos movimientos; el contenido cifrado se ve como "(cifrado)".
- [ ] Reportes: "Uso del banco" muestra 2 evaluados y 2 disponibles; la gráfica por estatus y las tablas por área y por juez cuadran con lo hecho.

## 5. Diseñador (`diseñador`)

Menú esperado: Evaluaciones, Reactivos utilizados, Reportes.

**Evaluaciones**
- [ ] "Nueva evaluación" con clave `EX-001`; la clave vacía se rechaza.
- [ ] En el detalle, "Programar" con la evaluación vacía muestra "…necesita al menos un reactivo para programarse."
- [ ] "Agregar reactivos" muestra `CAP-001` y `CAP-002` con puntuación y dificultad promedio.
- [ ] "Resultados" en una fila despliega el detalle por juez; "Ocultar" lo cierra.
- [ ] Los filtros de puntuación y dificultad, y el orden, cambian la lista.
- [ ] Seleccionar ambos y "Agregar a la evaluación": se informan 2 agregados y la lista de disponibles queda vacía.
- [ ] En el detalle, las flechas ↑ ↓ cambian el orden y "Quitar" saca un reactivo (con confirmación).
- [ ] "Programar" cambia a Programado; "Marcar como aplicada" y "Regresar a borrador" aparecen según el estado.
- [ ] "Cancelar evaluación" pide confirmación; los reactivos vuelven a aparecer en la pantalla de selección.
- [ ] Una evaluación cancelada no muestra Editar ni Agregar.

**Reactivos utilizados**
- [ ] Muestra cada reactivo y la evaluación en que está (con enlace a la evaluación); tras cancelar, ya no aparecen.

**Permisos**
- [ ] El diseñador no ve Reactivos, Bitácora ni Administración. Reportes sí.
- [ ] Entrar como `admin` a Evaluaciones: ve el listado y el detalle, pero **no** "Nueva evaluación" ni los botones de modificar.

## 6. Bitácora y llaves (administrador)

**Bitácora**
- [ ] Se listan los movimientos de todo lo anterior, del más reciente al más antiguo.
- [ ] Filtrar por clave `CAP`, por usuario y por acción `ASIGNACION` funciona; un rango de fechas invertido muestra el error.
- [ ] Hacer clic en una fila la despliega con el valor completo.
- [ ] Marcar "Descifrar contenido" y buscar: pide confirmación y muestra las descripciones en texto legible (no en hexadecimal).
- [ ] "Exportar CSV" y "Exportar Excel" descargan un archivo que abre correctamente en Excel, con acentos bien.
- [ ] Buscar por acción `DESCIFRAR_BITACORA` muestra el registro de lo que se acaba de hacer.

**Llaves de cifrado** (hacer al final)
- [ ] "Rotar llave" con un alias nuevo (por ejemplo `rotacion-1`) deja la llave anterior como "Retirada" y las llaves de datos en uso aparecen como pendientes.
- [ ] "Reenvolver lote" lleva los pendientes a 0.
- [ ] Después, abrir cualquier reactivo sigue mostrando su contenido.

## 7. Revisión transversal

Hacerla en 2 o 3 pantallas largas (listado de reactivos, formulario de reactivo, bitácora):

- [ ] **Móvil o ventana angosta:** el menú, las tablas y los formularios no se salen de la pantalla ni se pueden usar con el dedo.
- [ ] **Modo oscuro** (en el sistema operativo o en el navegador): el texto se lee, las insignias de estatus se distinguen, nada queda blanco sobre blanco.
- [ ] **Teclado:** se puede llegar a los campos con Tab y enviar un formulario con Enter.
- [ ] **Errores de red:** detener la API y pulsar un botón muestra un mensaje, no una pantalla en blanco.
- [ ] **Sesión expirada:** cerrar sesión en una pestaña y pulsar algo en otra no deja la pantalla rota.
- [ ] **Textos:** acentos, signos de interrogación y la ñ se ven bien en todas partes.

---

## Hallazgos

Copie esta plantilla por cada problema.

```
Pantalla / rol:
Qué hice:
Qué esperaba:
Qué pasó (o captura):
Gravedad: bloquea / molesta / detalle visual
```
