import { api } from '../api'

/** Estado del asistente para el usuario actual (GET /api/ia/estado). */
export interface EstadoIa { disponible: boolean; disponibleJuez: boolean; habilitada: boolean; configurada: boolean; usadasHoy: number; limiteDiario: number }

export interface RespuestaSugerida { texto: string; esCorrecta: boolean; motivo: string }

export interface SugerenciaReactivo {
  sugerenciaId: string
  enunciado?: string | null
  argumentacion?: string | null
  respuestas: RespuestaSugerida[]
  respuesta?: RespuestaSugerida | null
  usadasHoy: number
  limiteDiario: number
}

export interface PlanElegido { areaId: number; gradoId: number; contenidoId: number; pdaId: number }

/**
 * Sugerencia de una pieza del formulario. `pendiente`: la IA la propuso y el docente no ha decidido;
 * `aplicada`: se pasó al campo (aceptada si el texto sigue igual, editada si el docente lo cambió); `descartada`.
 * `indice` es la posición de la respuesta en la sugerencia del servidor (para pedir otra en su lugar).
 */
export interface PiezaIa { estado: 'pendiente' | 'aplicada' | 'descartada'; sugerido: string; motivo?: string; esCorrecta?: boolean; indice?: number }

export type ResultadoPieza = 'aceptada' | 'editada' | 'descartada'

export const resultadoPieza = (p: PiezaIa, textoActual: string): ResultadoPieza | null =>
  p.estado === 'pendiente' ? null : p.estado === 'descartada' ? 'descartada' : textoActual.trim() === p.sugerido.trim() ? 'aceptada' : 'editada'

/** Revisión de la IA para el juez: propone; el juez decide qué aplica al formulario. */
export interface ObservacionIa { tipo: 'claridad' | 'alineacion' | 'correcta' | 'distractores' | 'pistas' | 'grado' | 'otro'; texto: string }
export interface RespuestaRevisada { letra: string; texto: string; motivo: string }
export interface RevisionIaJuez {
  observaciones: ObservacionIa[]
  enunciadoSugerido?: string | null
  argumentacionSugerida?: string | null
  respuestasSugeridas: RespuestaRevisada[]
  usadasHoy: number
  limiteDiario: number
}

export const etiquetaObservacion: Record<ObservacionIa['tipo'], string> = {
  claridad: 'Claridad', alineacion: 'Alineación al PDA', correcta: 'Respuesta correcta', distractores: 'Distractores',
  pistas: 'Pistas', grado: 'Adecuación al grado', otro: 'Otro',
}

export const iaApi = {
  revisionJuez: (asignacionId: number) => api.post<RevisionIaJuez>(`/api/ia/revision-juez/${asignacionId}`),
  estado: () => api.get<EstadoIa>('/api/ia/estado'),
  todo: (plan: PlanElegido) => api.post<SugerenciaReactivo>('/api/ia/sugerencias', { ...plan, parte: 'todo', numRespuestas: 4 }),
  argumentacion: (plan: PlanElegido, sugerenciaId: string) =>
    api.post<SugerenciaReactivo>('/api/ia/sugerencias', { ...plan, parte: 'argumentacion', sugerenciaId }),
  respuesta: (plan: PlanElegido, sugerenciaId: string, indice: number) =>
    api.post<SugerenciaReactivo>('/api/ia/sugerencias', { ...plan, parte: 'respuesta', sugerenciaId, indice }),
  resumen: (reactivoId: number, sugerenciaId: string | null, piezas: { pieza: string; estado: ResultadoPieza }[]) =>
    api.post<void>('/api/ia/resumen', { reactivoId, sugerenciaId, piezas }),
}
