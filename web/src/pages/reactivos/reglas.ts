import { ESTATUS, type ReactivoDetalle } from '../../tipos'

/** Un rol o la lista de roles de la sesión (script 029). */
type Roles = string | readonly string[]
const esAdmin = (r: Roles) => (typeof r === 'string' ? r === 'ADMIN' : r.includes('ADMIN'))

type Datos = Pick<ReactivoDetalle, 'estatusId' | 'vecesUtilizado'>

/**
 * Se muestra la acción; la API vuelve a validar rol, pertenencia y estatus (RN-12, RN-13). El elaborador edita sus
 * Registrados; el ADMIN además los Revisados, Validados y No validados sin uso (vuelven a Registrado).
 */
export function puedeEditar(r: Datos, rol: Roles) {
  if (r.estatusId === ESTATUS.REGISTRADO) return true
  return esAdmin(rol) && r.vecesUtilizado === 0
    && (r.estatusId === ESTATUS.REVISADO || r.estatusId === ESTATUS.VALIDADO || r.estatusId === ESTATUS.NO_VALIDADO)
}

export function puedeDarDeBaja(r: Datos, rol: Roles) {
  if (r.vecesUtilizado > 0) return false
  if (!esAdmin(rol)) return r.estatusId === ESTATUS.REGISTRADO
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
