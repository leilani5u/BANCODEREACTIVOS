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
  areaId: number
  area: string
  estatusId: number
  cicloActual: number
  vecesUtilizado: number
  creadoPorUsuarioId: number
  descripcion: string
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

/** Catálogo fijo de estatus del reactivo (diccionario de datos, 10.2). */
export const ESTATUS = { REGISTRADO: 1, EN_EVALUACION: 2, EVALUADO: 3, INACTIVO: 4 } as const

export const estatusReactivo: { id: number; nombre: string }[] = [
  { id: 1, nombre: 'Registrado' },
  { id: 2, nombre: 'En evaluación' },
  { id: 3, nombre: 'Evaluado' },
  { id: 4, nombre: 'Inactivo' },
]

/** Cuerpo de POST/PUT /api/reactivos. */
export interface ReactivoEntrada {
  clave: string
  areaId: number
  descripcion: string
  imagen: string | null
  respuestas: { texto: string | null; imagen: string | null; esCorrecta: boolean }[]
  rowVer?: string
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
