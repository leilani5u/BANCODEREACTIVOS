import { ESTATUS, type ReactivoDetalle } from '../../tipos'

type Datos = Pick<ReactivoDetalle, 'estatusId' | 'vecesUtilizado'>

/**
 * Se muestra la acción; la API vuelve a validar rol, pertenencia y estatus (RN-12, RN-13). El elaborador edita sus
 * Registrados; el ADMIN además los Revisados, Validados y No validados sin uso (vuelven a Registrado).
 */
export function puedeEditar(r: Datos, rol: string) {
  if (r.estatusId === ESTATUS.REGISTRADO) return true
  return rol === 'ADMIN' && r.vecesUtilizado === 0
    && (r.estatusId === ESTATUS.REVISADO || r.estatusId === ESTATUS.VALIDADO || r.estatusId === ESTATUS.NO_VALIDADO)
}

export function puedeDarDeBaja(r: Datos, rol: string) {
  if (r.vecesUtilizado > 0) return false
  if (rol !== 'ADMIN') return r.estatusId === ESTATUS.REGISTRADO
  return r.estatusId === ESTATUS.REGISTRADO || r.estatusId === ESTATUS.REVISADO
    || r.estatusId === ESTATUS.VALIDADO || r.estatusId === ESTATUS.NO_VALIDADO
}

/** Jueceo: solo Piloteados o En jueceo (para agregar jueces) se envían a jueces. */
export function puedeEnviarAJueces(r: Pick<ReactivoDetalle, 'estatusId'>) {
  return r.estatusId === ESTATUS.PILOTEADO || r.estatusId === ESTATUS.EN_JUECEO
}

/** Revisión par: solo Registrados. */
export function puedeEnviarARevision(r: Pick<ReactivoDetalle, 'estatusId'>) {
  return r.estatusId === ESTATUS.REGISTRADO
}
