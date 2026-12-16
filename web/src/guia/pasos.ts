import type { Rol } from '../roles'

export interface PasoGuia {
  titulo: string
  texto: string
  /** Pantalla donde se hace el paso; si falta, el paso es solo informativo. */
  ruta?: string
  /** Texto del botón que lleva a la pantalla. */
  accion?: string
}

/** Pasos del elaborador: los comparten CAPT (elaborador y revisor par) y ELAB. */
const ELABORADOR: PasoGuia[] = [
  {
    titulo: 'Qué hace el elaborador',
    texto: 'Usted redacta los reactivos (preguntas) y sus respuestas. Primero los revisa un revisor par (otro elaborador) y después pasan a pilotaje y jueceo. Solo ve y edita los reactivos que usted elaboró.',
  },
  {
    titulo: '1. Abra sus reactivos',
    texto: 'En el listado puede buscar por clave, disciplina, estatus o texto. Un reactivo recién elaborado queda en estatus «Registrado».',
    ruta: '/sbr/reactivos',
    accion: 'Ir a Mis reactivos',
  },
  {
    titulo: '2. Elabore un reactivo nuevo',
    texto: 'Escriba la clave (el sistema sugiere la siguiente), elija la clasificación y redacte el enunciado. Puede agregar una imagen (PNG, JPG o GIF, máximo 5 MB).',
    ruta: '/sbr/reactivos/nuevo',
    accion: 'Ir a Nuevo reactivo',
  },
  {
    titulo: '3. Capture las respuestas',
    texto: 'Mínimo 2 respuestas y una marcada como correcta. Al guardar, el contenido se cifra.',
  },
  {
    titulo: '4. Atienda la revisión par',
    texto: 'Si el revisor par le devuelve el reactivo, verá sus observaciones en el detalle del reactivo. Corríjalo; el administrador general lo envía de nuevo a revisión. Si lo aprueba, queda «Revisado» y ya no puede modificarlo.',
    ruta: '/sbr/reactivos',
    accion: 'Ir a Mis reactivos',
  },
]

/** Pasos del revisor par: los comparten CAPT y REVPAR. */
const REVISOR: PasoGuia[] = [
  {
    titulo: 'Qué hace el revisor par',
    texto: 'Usted revisa reactivos que elaboraron otras personas; nunca los suyos y sin saber quién los elaboró. No los edita: los aprueba o los devuelve con observaciones.',
  },
  {
    titulo: '1. Abra su bandeja de revisión',
    texto: 'Aparecen los reactivos que el administrador general le asignó, con su fecha límite.',
    ruta: '/sbr/revision',
    accion: 'Ir a Revisión par',
  },
  {
    titulo: '2. Apruebe o devuelva',
    texto: 'Si el reactivo está bien, apruébelo y pasa a «Revisado». Si no, escriba sus observaciones y devuélvalo al elaborador.',
  },
]

/**
 * Guía paso a paso de cada rol, en el orden del flujo real (cambios del 11/12/2026). Para cambiar un texto o agregar
 * un paso basta editar esta lista: la guía se arma sola.
 */
export const PASOS_GUIA: Record<Rol, PasoGuia[]> = {
  CAPT: [...ELABORADOR, ...REVISOR],
  ELAB: ELABORADOR,
  REVPAR: REVISOR,

  ADMIN: [
    {
      titulo: 'Qué hace el administrador general',
      texto: 'Administra usuarios y catálogos, envía reactivos a revisión par y a jueceo, avanza las etapas de las evaluaciones, decide si un reactivo queda Validado o No validado y consulta la bitácora.',
    },
    {
      titulo: '1. Prepare usuarios y catálogos',
      texto: 'Dé de alta a los usuarios y asígneles su rol principal (Elaborador y revisor par, solo Elaborador, solo Revisor par, Juez o Diseñador de evaluaciones) y, si hace falta, roles adicionales: por ejemplo, un elaborador que también es juez. La contraseña temporal se muestra una sola vez: cópiela.',
      ruta: '/admin/usuarios',
      accion: 'Ir a Administración',
    },
    {
      titulo: '2. Envíe a revisión par',
      texto: 'Elija reactivos «Registrados» y un revisor par que no sea su autor. Si lo aprueba, el reactivo queda «Revisado».',
      ruta: '/sbr/asignaciones/revision-par',
      accion: 'Ir a Revisión par',
    },
    {
      titulo: '3. Avance las etapas de cada evaluación',
      texto: 'El Diseñador arma el Ensamble 0 con reactivos Revisados. Usted avanza la evaluación: Ensamble 0 → Pilotaje → Jueceo (los reactivos quedan «Piloteados») → Ensamble 1.',
      ruta: '/examenes',
      accion: 'Ir a Evaluaciones',
    },
    {
      titulo: '4. Envíe a jueceo',
      texto: 'Marque reactivos «Piloteados», elija uno o varios jueces y, si quiere, una fecha límite. El reactivo pasa a «En jueceo».',
      ruta: '/sbr/asignaciones',
      accion: 'Ir a Asignaciones',
    },
    {
      titulo: '5. Valide o no valide',
      texto: 'Cuando los jueces concluyen, abra el reactivo y decida si queda «Validado» o «No validado». Al pasar la evaluación a Ensamble 1, los No validados salen del cuadernillo.',
      ruta: '/sbr/reactivos',
      accion: 'Ir a Reactivos',
    },
    {
      titulo: '6. Audite la bitácora',
      texto: 'Cada cambio queda registrado con usuario, fecha, campo, valor anterior y nuevo. Puede filtrar, descifrar contenido (queda registrado) y exportar a CSV o Excel.',
      ruta: '/sbr/bitacora',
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
      texto: 'Usted valora los instrumentos que le asignan. Solo ve esos instrumentos, y una vez que concluye una valoración ya no puede modificarla.',
    },
    {
      titulo: '1. Abra su bandeja',
      texto: 'Aquí aparecen sus instrumentos en tres pestañas: Pendientes, En proceso y Concluidos. Fíjese en la fecha límite: las vencidas se marcan.',
      ruta: '/sbr/juez',
      accion: 'Ir a Mis instrumentos',
    },
    {
      titulo: '2. Edite el instrumento si hace falta',
      texto: 'Puede editar todo: enunciado, imagen, argumentación y respuestas. El formulario ya trae cargada la información actual. Si está habilitada, la IA le propone mejoras y usted decide si las aplica.',
    },
    {
      titulo: '3. Capture su valoración',
      texto: 'Elija el grado de dificultad y, si lo desea, escriba su opinión. Use «Guardar avance» para seguir después.',
    },
    {
      titulo: '4. Concluya y envíe',
      texto: 'Con la dificultad capturada, pulse «Concluir y enviar». Pide confirmación porque después ya no podrá editar.',
    },
  ],

  DISEÑADOR: [
    {
      titulo: 'Qué hace el diseñador',
      texto: 'Usted crea las evaluaciones (no elabora reactivos: eso es del Elaborador) y las arma por etapas. Ensamble 0: el cuadernillo de pilotaje con reactivos Revisados. Ensamble 1: el cuadernillo final, solo con reactivos Validados. El administrador general avanza las etapas.',
    },
    {
      titulo: '1. Cree una evaluación',
      texto: 'Capture una clave única, el nombre y, opcionalmente, descripción y fecha de aplicación. Nace en Ensamble 0.',
      ruta: '/examenes/nueva',
      accion: 'Ir a Nueva evaluación',
    },
    {
      titulo: '2. Arme el Ensamble 0',
      texto: 'Agregue reactivos «Revisados» y genere el cuadernillo de pilotaje. Un reactivo solo puede estar en una evaluación vigente a la vez.',
      ruta: '/examenes',
      accion: 'Ir a Evaluaciones',
    },
    {
      titulo: '3. Arme el Ensamble 1',
      texto: 'Después del pilotaje y el jueceo, la evaluación pasa a Ensamble 1 con sus reactivos Validados. Puede agregar otros Validados, quitar y ordenar.',
      ruta: '/examenes',
      accion: 'Ir a Evaluaciones',
    },
    {
      titulo: '4. Programe y aplique',
      texto: 'Solo el cuadernillo final (Ensamble 1) se programa y se aplica. Estatus: Borrador → Programado → Aplicado. Puede regresar de Programado a Borrador.',
    },
    {
      titulo: '5. Cancele si es necesario',
      texto: 'Una evaluación cancelada libera sus reactivos y no puede reactivarse. Las evaluaciones ya aplicadas no se cancelan.',
    },
  ],
}
