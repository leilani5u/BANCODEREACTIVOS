import type { Rol } from '../roles'

export interface PasoGuia {
  titulo: string
  texto: string
  /** Pantalla donde se hace el paso; si falta, el paso es solo informativo. */
  ruta?: string
  /** Texto del botón que lleva a la pantalla. */
  accion?: string
}

/**
 * Guía paso a paso de cada rol, en el orden del flujo real (EDT 2.2). Para cambiar un texto o agregar un paso
 * basta editar esta lista: la guía se arma sola.
 */
export const PASOS_GUIA: Record<Rol, PasoGuia[]> = {
  CAPT: [
    {
      titulo: 'Qué hace el capturista',
      texto: 'Usted redacta los reactivos (preguntas) y sus respuestas. Después los revisan los jueces. Solo ve y edita los reactivos que usted capturó.',
    },
    {
      titulo: '1. Abra el banco de reactivos',
      texto: 'En el listado puede buscar por clave, área, estatus o texto. Un reactivo recién capturado queda en estatus «Registrado».',
      ruta: '/reactivos',
      accion: 'Ir a Reactivos',
    },
    {
      titulo: '2. Cree un reactivo nuevo',
      texto: 'Escriba la clave (el sistema sugiere la siguiente), elija el área y redacte la descripción. Puede agregar una imagen (PNG, JPG o GIF, máximo 5 MB).',
      ruta: '/reactivos/nuevo',
      accion: 'Ir a Nuevo reactivo',
    },
    {
      titulo: '3. Capture las respuestas',
      texto: 'Mínimo 2 respuestas. Cada una lleva texto, una imagen o ambos, y debe marcar al menos una como correcta. Al guardar, el contenido se cifra.',
    },
    {
      titulo: '4. Corrija o dé de baja',
      texto: 'Mientras el reactivo esté «Registrado» puede editarlo con «Editar» o darlo de baja. Cuando un administrador lo envía a evaluación, ya no puede modificarlo.',
      ruta: '/reactivos',
      accion: 'Ir a Reactivos',
    },
  ],

  ADMIN: [
    {
      titulo: 'Qué hace el administrador',
      texto: 'Administra usuarios y catálogos, registra reactivos, los envía a los jueces, da seguimiento a las evaluaciones y consulta la bitácora.',
    },
    {
      titulo: '1. Prepare usuarios y catálogos',
      texto: 'Dé de alta a los usuarios (capturistas, jueces y diseñadores) y asígneles su rol. Revise las áreas y la escala de dificultad. La contraseña temporal se muestra una sola vez: cópiela.',
      ruta: '/admin/usuarios',
      accion: 'Ir a Administración',
    },
    {
      titulo: '2. Registre o revise reactivos',
      texto: 'Aquí ve los reactivos de todos. Un reactivo necesita al menos 2 respuestas y 1 correcta para poder enviarse a jueces.',
      ruta: '/reactivos',
      accion: 'Ir a Reactivos',
    },
    {
      titulo: '3. Envíe reactivos a los jueces',
      texto: 'Marque uno o varios reactivos «Registrado», elija uno o varios jueces y, si quiere, una fecha límite. El reactivo pasa a «En evaluación».',
      ruta: '/asignaciones',
      accion: 'Ir a Enviar a jueces',
    },
    {
      titulo: '4. Dé seguimiento',
      texto: 'En Seguimiento ve el avance de cada juez, las asignaciones vencidas y puede cancelar o reasignar las pendientes. Cuando todos los jueces concluyen, el reactivo pasa a «Evaluado».',
      ruta: '/asignaciones/seguimiento',
      accion: 'Ir a Seguimiento',
    },
    {
      titulo: '5. Consulte resultados y reportes',
      texto: 'En el detalle de cada reactivo verá la dificultad y puntuación de cada juez. Las evaluaciones (exámenes) las crea el Diseñador; usted solo las consulta.',
      ruta: '/reportes',
      accion: 'Ir a Reportes',
    },
    {
      titulo: '6. Audite la bitácora',
      texto: 'Cada cambio queda registrado con usuario, fecha, campo, valor anterior y nuevo. Puede filtrar, descifrar contenido (queda registrado) y exportar a CSV o Excel.',
      ruta: '/bitacora',
      accion: 'Ir a Bitácora',
    },
    {
      titulo: '7. Rote las llaves de cifrado',
      texto: 'Cuando corresponda, rote la llave maestra y reenvuelva las llaves de datos. No borre la llave anterior del almacén hasta que no queden pendientes.',
      ruta: '/admin/llaves',
      accion: 'Ir a Llaves',
    },
  ],

  JUEZ: [
    {
      titulo: 'Qué hace el juez',
      texto: 'Usted evalúa los reactivos que le asignan. Solo ve esos reactivos, y una vez que concluye una evaluación ya no puede modificarla.',
    },
    {
      titulo: '1. Abra su bandeja',
      texto: 'Aquí aparecen sus reactivos en tres pestañas: Pendientes, En proceso y Concluidos. Fíjese en la fecha límite: las vencidas se marcan.',
      ruta: '/juez',
      accion: 'Ir a Mis reactivos',
    },
    {
      titulo: '2. Abra un reactivo',
      texto: 'Verá la descripción, la imagen y las respuestas (la correcta aparece marcada). Todo está en una sola pantalla.',
      ruta: '/juez',
      accion: 'Ir a Mis reactivos',
    },
    {
      titulo: '3. Corrija el contenido si hace falta',
      texto: 'Puede modificar la descripción y la imagen del reactivo. Si otra persona lo cambió mientras usted editaba, el sistema se lo avisa y debe recargar.',
    },
    {
      titulo: '4. Capture su evaluación',
      texto: 'Elija el grado de dificultad, escriba la puntuación de 0 a 10 y, si lo desea, una observación. Use «Guardar avance» para seguir después.',
    },
    {
      titulo: '5. Concluya y envíe',
      texto: 'Con dificultad y puntuación capturadas, pulse «Concluir y enviar». Pide confirmación porque después ya no podrá editar. Si es el último juez, el reactivo pasa a «Evaluado».',
    },
  ],

  DISEÑADOR: [
    {
      titulo: 'Qué hace el diseñador',
      texto: 'Usted arma las evaluaciones (exámenes) con reactivos ya evaluados. Un reactivo solo puede estar en una evaluación vigente a la vez.',
    },
    {
      titulo: '1. Cree una evaluación',
      texto: 'Capture una clave única, el nombre y, opcionalmente, descripción y fecha de aplicación. Nace en estatus «Borrador».',
      ruta: '/examenes/nueva',
      accion: 'Ir a Nueva evaluación',
    },
    {
      titulo: '2. Elija los reactivos',
      texto: 'La pantalla de selección muestra solo reactivos «Evaluados» que no se han usado. Puede filtrar y ordenar por puntuación y dificultad promedio, y ver el detalle de cada juez. Al agregarlos, el contador de uso sube.',
      ruta: '/examenes',
      accion: 'Ir a Evaluaciones',
    },
    {
      titulo: '3. Ordene o quite reactivos',
      texto: 'En el detalle de la evaluación cambie el orden con las flechas o quite un reactivo (vuelve a quedar disponible).',
      ruta: '/examenes',
      accion: 'Ir a Evaluaciones',
    },
    {
      titulo: '4. Programe y aplique',
      texto: 'Una evaluación necesita al menos un reactivo para programarse. Estatus: Borrador → Programado → Aplicado. Puede regresar de Programado a Borrador.',
    },
    {
      titulo: '5. Cancele si es necesario',
      texto: 'Una evaluación cancelada libera sus reactivos y no puede reactivarse. Las evaluaciones ya aplicadas no se cancelan.',
    },
    {
      titulo: '6. Consulte lo ya utilizado',
      texto: 'Esta pantalla muestra en qué evaluación está cada reactivo usado. Los reportes resumen cuántos hay disponibles y utilizados.',
      ruta: '/utilizados',
      accion: 'Ir a Reactivos utilizados',
    },
  ],
}
