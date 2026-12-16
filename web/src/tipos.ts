/** Imagen como la devuelve la API: el contenido viaja en Base64. */
export interface Imagen {
  tipoMime: string
  contenido: string
}

export interface Respuesta {
  orden: number
  texto: string | null
  imagen: Imagen | null
  esCorrecta: boolean
}

export interface ReactivoDetalle {
  reactivoId: number
  clave: string
  /** Disciplina: español, matemáticas o ciencias. */
  areaId: number
  area: string
  /** Se deriva de la disciplina, no se captura. Nulo si la disciplina aún no lo tiene definido. */
  campoFormativo: string | null
  /** Clasificación académica (script 019). Nula en los reactivos capturados antes de ese script. */
  gradoId: number | null
  grado: string | null
  contenidoId: number | null
  contenido: string | null
  pdaId: number | null
  pda: string | null
  pdaDescriptor: string | null
  estatusId: number
  cicloActual: number
  vecesUtilizado: number
  creadoPorUsuarioId: number
  descripcion: string
  /** Sustento de por qué la respuesta marcada es la correcta. Vacía en los reactivos anteriores al script 017. */
  argumentacion: string
  /** Dificultad que propuso quien capturó. La del juez va en sus resultados. */
  gradoDificultadPropuestoId: number | null
  imagen: Imagen | null
  respuestas: Respuesta[]
  rowVer: string
}

export interface ReactivoResumen {
  reactivoId: number
  clave: string
  areaId: number
  area: string
  estatusId: number
  estatus: string
  cicloActual: number
  vecesUtilizado: number
  enExamenVigente: boolean
  puntuacionPromedio: number | null
  dificultadPromedio: number | null
  numRespuestas: number
  numCorrectas: number
  tieneImagen: boolean
  /** Nombre de quien lo capturó. */
  registro: string
  /** ISO, hora local del servidor. */
  fechaCreacion: string
  /** Grado escolar; nulo en los reactivos capturados antes del script 019. */
  grado: string | null
}

export interface Pagina<T> {
  items: T[]
  total: number
  numeroPagina: number
  tamano: number
  truncado: boolean
}

export interface Area {
  areaId: number
  nombre: string
}

/**
 * Catálogo fijo de estatus del reactivo (script 026): Registrado → Revisado (revisión par) → Piloteado → En jueceo →
 * Validado / No validado (lo decide el ADMIN). Los ids 2 y 3 son los de "En evaluación" y "Evaluado" anteriores.
 */
export const ESTATUS = { REGISTRADO: 1, EN_JUECEO: 2, VALIDADO: 3, INACTIVO: 4, REVISADO: 5, PILOTEADO: 6, NO_VALIDADO: 7 } as const

/** En el orden del flujo, para filtros y listas. */
export const estatusReactivo: { id: number; nombre: string }[] = [
  { id: 1, nombre: 'Registrado' },
  { id: 5, nombre: 'Revisado' },
  { id: 6, nombre: 'Piloteado' },
  { id: 2, nombre: 'En jueceo' },
  { id: 3, nombre: 'Validado' },
  { id: 7, nombre: 'No validado' },
  { id: 4, nombre: 'Inactivo' },
]

/** Cuerpo de POST/PUT /api/reactivos. */
export interface ReactivoEntrada {
  clave: string
  areaId: number
  /** Obligatorios desde el script 019: todo reactivo se identifica con grado, contenido y PDA. */
  gradoId: number
  contenidoId: number
  pdaId: number
  descripcion: string
  argumentacion: string
  gradoDificultadPropuestoId: number | null
  imagen: string | null
  respuestas: { texto: string | null; imagen: string | null; esCorrecta: boolean }[]
  rowVer?: string
  /** Solo en el alta: reactivo del que este es variante (linaje, script 025). */
  reactivoOrigenId?: number | null
}

// ---------- Linaje (script 025) ----------

/** Contenido completo de una versión del reactivo, como quedó en ese momento. */
export interface ContenidoVersion {
  clave: string
  areaId: number
  area: string | null
  gradoId: number | null
  grado: string | null
  contenidoId: number | null
  contenido: string | null
  pdaId: number | null
  pda: string | null
  gradoDificultadPropuestoId: number | null
  dificultadPropuesta: string | null
  descripcion: string
  argumentacion: string
  imagen: Imagen | null
  respuestas: Respuesta[]
}

/** ALTA, VARIANTE, EDICION, JUEZ o INICIAL (foto del reactivo anterior al linaje). */
export interface VersionReactivo {
  numeroVersion: number
  ciclo: number
  motivo: string
  resumen: string | null
  usuario: string
  fecha: string
}

export interface VersionDetalle { version: VersionReactivo; contenido: ContenidoVersion }

export interface EventoLinaje {
  fecha: string
  tipo: string
  titulo: string
  detalle: string | null
  usuario: string | null
  numeroVersion: number | null
  examenId: number | null
  reactivoRelacionadoId: number | null
}

export interface MiembroFamilia {
  reactivoId: number
  clave: string
  estatus: string
  reactivoOrigenId: number | null
  nivel: number
  esActual: boolean
  puedeVer: boolean
}

export interface LinajeReactivo {
  reactivoId: number
  clave: string
  reactivoOrigenId: number | null
  origenClave: string | null
  familia: MiembroFamilia[]
  versiones: VersionReactivo[]
  eventos: EventoLinaje[]
}

// ---------- Catálogos académicos ----------

export interface GradoEscolar {
  gradoId: number
  clave: string
  nombre: string
  nivel: 'PRIMARIA' | 'SECUNDARIA'
  orden: number
}

/** Contenido o PDA del plan analítico. El área los identifica por su texto; la clave es interna. */
export interface ElementoPlan {
  id: number
  clave: string
  texto: string
  descriptor: string | null
}

// ---------- Juez ----------

export interface MiReactivo {
  asignacionId: number
  reactivoId: number
  clave: string
  area: string
  estatusAsignacionId: number
  estatusAsignacion: string
  fechaAsignacion: string
  fechaLimite: string | null
  vencida: boolean
  gradoDificultadId: number | null
  puntuacion: number | null
  /** Inicio de la descripción; null si no se pudo descifrar. */
  extracto: string | null
}

export interface GradoDificultad {
  gradoDificultadId: number
  valor: number
  nombre: string
  /** Letra con la que el área trabaja el grado (F, M, D). Nula en los grados retirados. */
  clave: string | null
  /** Falso en los grados retirados de la escala anterior: se conservan para poder mostrar el nombre
   *  de los dictámenes ya emitidos, pero no se ofrecen para elegir. */
  activo: boolean
}

export interface DatosEvaluacion {
  gradoDificultadId: number | null
  puntuacion: number | null
  observacion: string | null
  /** ISO; null si el juez aún no guarda nada. */
  ultimoGuardado: string | null
}

export interface EvaluacionJuezDetalle {
  asignacionId: number
  estatusAsignacionId: number
  estatusAsignacion: string
  fechaLimite: string | null
  /** Indicaciones del administrador para este juez. */
  indicaciones: string | null
  /** Otros jueces con este reactivo en el ciclo vigente. */
  otrosJueces: number
  editable: boolean
  evaluacion: DatosEvaluacion
  reactivo: ReactivoDetalle
}

/** Cuerpo de PUT/POST concluir de /api/juez/asignaciones/{id}. Los campos omitidos conservan su valor. */
export interface EvaluacionJuezEntrada {
  descripcion?: string
  imagen?: string
  quitarImagen?: boolean
  rowVer?: string
  gradoDificultadId?: number
  puntuacion?: number
  observacion?: string
}

// ---------- Asignaciones (ADMIN) ----------

export interface UsuarioResumen {
  usuarioId: number
  nombreUsuario: string
  nombre: string
  apellidoPaterno: string
  apellidoMaterno: string | null
  rol: string
  activo: boolean
}

export interface RolResumen {
  rolId: number
  clave: string
  nombre: string
}

export interface ResultadoAsignacion {
  reactivoId: number
  juezId: number
  exito: boolean
  error: string | null
}

export interface ResumenAsignaciones {
  exitosas: number
  fallidas: number
  resultados: ResultadoAsignacion[]
}

export interface AsignacionResumen {
  asignacionId: number
  reactivoId: number
  clave: string
  ciclo: number
  juezUsuarioId: number
  juez: string
  estatusAsignacionId: number
  estatusAsignacion: string
  dificultadValor: number | null
  dificultad: string | null
  puntuacion: number | null
  fechaAsignacion: string
  fechaLimite: string | null
  fechaConclusion: string | null
  vencida: boolean
}

export const estatusAsignacion: { id: number; nombre: string }[] = [
  { id: 1, nombre: 'Asignado' },
  { id: 2, nombre: 'En evaluación' },
  { id: 3, nombre: 'Evaluado' },
  { id: 4, nombre: 'Cancelado' },
]

// ---------- Evaluaciones / exámenes (DISEÑADOR) ----------

export interface ExamenResumen {
  examenId: number
  clave: string
  nombre: string
  descripcion: string | null
  fechaAplicacion: string | null
  estatusExamenId: number
  estatus: string
  /** Etapa (11/12/2026): 0 Ensamble 0, 1 Pilotaje, 2 Jueceo, 3 Ensamble 1. */
  etapaExamenId: number
  etapa: string
  numReactivos: number
  creadoPor: string
  fechaCreacion: string
  fechaCancelacion: string | null
}

export interface ExamenReactivoItem {
  reactivoId: number
  clave: string
  area: string
  orden: number | null
  estatusReactivoId: number
  estatusReactivo: string
  puntuacionPromedio: number | null
  dificultadPromedio: number | null
  fechaSeleccion: string
  seleccionadoPor: string
}

export interface ExamenDetalle extends ExamenResumen {
  reactivos: ExamenReactivoItem[]
}

/** Estatus de la evaluación: 1 Borrador, 2 Programado, 3 Aplicado, 4 Cancelado. */
export const EXAMEN = { BORRADOR: 1, PROGRAMADO: 2, APLICADO: 3, CANCELADO: 4 } as const

/**
 * Etapas de la evaluación (11/12/2026). El ADMIN la avanza: Ensamble 0 (cuadernillo con reactivos Revisados) → Pilotaje
 * → Jueceo (los reactivos pasan a Piloteado y se envían a jueces) → Ensamble 1 (cuadernillo final, solo Validados).
 */
export const ETAPA = { ENSAMBLE_0: 0, PILOTAJE: 1, JUECEO: 2, ENSAMBLE_1: 3 } as const

export const etapasExamen: { id: number; nombre: string }[] = [
  { id: 0, nombre: 'Ensamble 0' },
  { id: 1, nombre: 'Pilotaje' },
  { id: 2, nombre: 'Jueceo' },
  { id: 3, nombre: 'Ensamble 1' },
]

export const estatusExamen: { id: number; nombre: string }[] = [
  { id: 1, nombre: 'Borrador' },
  { id: 2, nombre: 'Programado' },
  { id: 3, nombre: 'Aplicado' },
  { id: 4, nombre: 'Cancelado' },
]

export interface ResumenSeleccion {
  exitosos: number
  fallidos: number
  resultados: { reactivoId: number; exito: boolean; error: string | null }[]
}

export interface ReactivoDisponible {
  reactivoId: number
  clave: string
  areaId: number
  area: string
  vecesUtilizado: number
  cicloActual: number
  juecesConcluidos: number
  puntuacionPromedio: number | null
  dificultadPromedio: number | null
  /** Inicio de la descripción para la vista previa; null si no se pudo descifrar. */
  extracto: string | null
}

export interface ReactivoUtilizado {
  reactivoId: number
  reactivoClave: string
  examenId: number
  examenClave: string
  examenNombre: string
  estatusExamen: string
  orden: number | null
  fechaSeleccion: string
  seleccionadoPor: string
}

export interface ResultadoJuez {
  asignacionId: number
  juezUsuarioId: number
  juez: string
  estatusAsignacionId: number
  estatusAsignacion: string
  dificultadValor: number | null
  dificultad: string | null
  puntuacion: number | null
  observacion: string | null
  fechaAsignacion: string
  fechaLimite: string | null
  fechaConclusion: string | null
}

export interface ResultadoReactivo {
  reactivoId: number
  clave: string
  estatusId: number
  estatus: string
  cicloActual: number
  juecesConcluidos: number
  puntuacionPromedio: number | null
  dificultadPromedio: number | null
  jueces: ResultadoJuez[]
}

// ---------- Bitácora y reportes (ADMIN) ----------

export interface BitacoraEntrada {
  bitacoraId: number
  fechaHora: string
  usuarioId: number | null
  usuario: string | null
  entidad: string
  entidadId: number
  reactivoId: number | null
  reactivoClave: string | null
  accion: string
  campo: string | null
  valorAnterior: string | null
  valorNuevo: string | null
  equipo: string | null
  valorAnteriorDescifrado: string | null
  valorNuevoDescifrado: string | null
  estadoDescifrado: string | null
}

export interface ReactivosPorEstatus {
  estatusReactivoId: number
  estatus: string
  total: number
}

export interface ReactivosPorArea {
  areaId: number
  area: string
  total: number
  registrados: number
  enEvaluacion: number
  evaluados: number
  inactivos: number
  utilizados: number
  disponibles: number
}

export interface ResumenUso {
  total: number
  evaluados: number
  utilizados: number
  disponibles: number
  porcentajeUtilizado: number
}

export interface AvanceJuez {
  juezUsuarioId: number
  juez: string
  asignados: number
  sinIniciar: number
  enProceso: number
  concluidos: number
  cancelados: number
  vencidos: number
  /** Nombre y apellidos (juez es el nombre de usuario). */
  nombreCompleto: string
  /** Fecha límite pendiente más antigua ya vencida (ISO); null si no hay. */
  vencidoDesde: string | null
  /** Siguiente fecha límite pendiente desde hoy (ISO); null si no hay. */
  proximoVencimiento: string | null
}

// ---------- Administración ----------

export interface UsuarioAdmin extends UsuarioResumen {
  correo: string
  rolId: number
  rolNombre: string
  /** Roles adicionales (script 029). */
  rolesAdicionales: number[]
  rolesAdicionalesNombres: string | null
  bloqueado: boolean
  debeCambiarPassword: boolean
  ultimoAcceso: string | null
  fechaCreacion: string
}

export interface UsuarioConPassword {
  usuario: UsuarioAdmin
  passwordTemporal: string | null
}

export interface RolAdmin extends RolResumen {
  descripcion: string | null
  activo: boolean
  numUsuarios: number
  esDelSistema: boolean
}

export interface AreaAdmin {
  areaId: number
  clave: string
  nombre: string
  activo: boolean
  numReactivos: number
}

export interface ElementoCatalogo {
  id: number
  clave: string
  nombre: string
}

export interface CatalogoEstatus {
  reactivo: ElementoCatalogo[]
  asignacion: ElementoCatalogo[]
  examen: ElementoCatalogo[]
}

export interface LlaveAdmin {
  llaveCifradoId: number
  alias: string
  algoritmo: string
  activa: boolean
  fechaCreacion: string
  fechaRetiro: string | null
  dekEnUso: number
}

export interface ResultadoReenvuelto {
  procesados: number
  fallidos: number
  pendientes: number
  errores: { entidad: string; id: number; error: string }[]
}

// ---------- Revisión par (script 026) ----------

export const ESTATUS_REVISION = { ASIGNADA: 1, APROBADA: 2, DEVUELTA: 3, CANCELADA: 4 } as const

/** Seguimiento del ADMIN: él sí ve al autor y al revisor. */
export interface RevisionResumen {
  revisionParId: number
  reactivoId: number
  clave: string
  autor: string
  revisorUsuarioId: number
  revisor: string
  ciclo: number
  estatusRevisionParId: number
  estatus: string
  fechaAsignacion: string
  fechaLimite: string | null
  fechaConclusion: string | null
  observaciones: string | null
}

export interface RevisorPar {
  usuarioId: number
  nombre: string
  pendientes: number
}

export interface ResumenAsignacionRevision {
  exitosas: number
  fallidas: number
  resultados: { reactivoId: number; exito: boolean; error: string | null }[]
}

/** Bandeja del revisor: sin autor. */
export interface MiRevision {
  revisionParId: number
  reactivoId: number
  clave: string
  area: string
  estatusRevisionParId: number
  estatus: string
  fechaAsignacion: string
  fechaLimite: string | null
  fechaConclusion: string | null
  vencida: boolean
  extracto: string | null
}

export interface RevisionDetalle {
  revisionParId: number
  estatusRevisionParId: number
  estatus: string
  fechaLimite: string | null
  observaciones: string | null
  editable: boolean
  reactivo: ReactivoDetalle
}

/** Revisiones de un reactivo, para su elaborador y el ADMIN. `revisor` solo llega al ADMIN. */
export interface RevisionDeReactivo {
  revisionParId: number
  ciclo: number
  estatusRevisionParId: number
  estatus: string
  fechaAsignacion: string
  fechaConclusion: string | null
  observaciones: string | null
  revisor: string | null
}


/** Avisos dentro del sistema (solicitud del 14/12/2026; script 027). */
export type TipoAviso = 'REVISION_ASIGNADA' | 'REVISION_CANCELADA' | 'REVISION_APROBADA' | 'REVISION_DEVUELTA' | 'REVISION_CORREGIDA'

export interface Aviso {
  avisoId: number
  tipo: TipoAviso
  reactivoId: number | null
  revisionParId: number | null
  mensaje: string
  fechaCreacion: string
  leido: boolean
}

export interface MisAvisos {
  noLeidos: number
  porTipo: { tipo: TipoAviso; total: number }[]
  items: Aviso[]
  /** Solo ADMIN: reactivos que faltan por enviar a revisión par (se calcula al consultar). */
  pendientes: PendientesRevision | null
}

export interface PendientesRevision {
  porRevisar: number
  nuevos: number
  corregidos: number
  editados: number
}
