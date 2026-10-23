import { ESTATUS, type ReactivoDetalle } from '../../tipos'

type Datos = Pick<ReactivoDetalle, 'estatusId' | 'vecesUtilizado'>

/** Se muestra la acción; la API vuelve a validar rol, pertenencia y estatus (RN-12, RN-13). */
export function puedeEditar(r: Datos, rol: string) {
  return r.estatusId === ESTATUS.REGISTRADO || (rol === 'ADMIN' && r.estatusId === ESTATUS.EVALUADO && r.vecesUtilizado === 0)
}

export function puedeDarDeBaja(r: Datos, rol: string) {
  if (r.estatusId === ESTATUS.INACTIVO || r.estatusId === ESTATUS.EN_EVALUACION || r.vecesUtilizado > 0) return false
  return rol === 'ADMIN' || r.estatusId === ESTATUS.REGISTRADO
}

/** RN-03: solo Registrado o En evaluación se pueden enviar a jueces. */
export function puedeEnviarAJueces(r: Pick<ReactivoDetalle, 'estatusId'>) {
  return r.estatusId === ESTATUS.REGISTRADO || r.estatusId === ESTATUS.EN_EVALUACION
}
