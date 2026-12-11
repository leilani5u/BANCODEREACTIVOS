import { ESTATUS } from '../tipos'

/** Formatos de las pantallas del diseño. */

export const num = (n: number) => n.toLocaleString('es-MX')

/** dd/mm/aaaa a partir de la fecha ISO, sin conversión de zona. */
export const fecha = (iso: string) => iso.slice(0, 10).split('-').reverse().join('/')

/** Páginas visibles: primera, última y las vecinas de la actual; null marca un salto ("…"). */
export function paginasVisibles(actual: number, total: number): (number | null)[] {
  const set = new Set([1, total, actual - 1, actual, actual + 1].filter((p) => p >= 1 && p <= total))
  const orden = [...set].sort((a, b) => a - b)
  return orden.flatMap((p, i) => (i > 0 && p - orden[i - 1] > 1 ? [null, p] : [p]))
}

/** Fecha de hoy como aaaa-mm-dd (para <input type="date">). */
export function hoyIso() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

/** Colores de las etiquetas de estatus del diseño (HANDOFF §4). */
export const CHIP = {
  azul: { background: 'var(--sbr-az-f)', color: 'var(--sbr-az)' },      // Registrado / Asignado
  ambar: { background: 'var(--sbr-av-f)', color: 'var(--sbr-av)' },      // En evaluación / fecha próxima
  verde: { background: 'var(--sbr-ok-f)', color: 'var(--sbr-ok)' },     // Evaluado / Concluido
  gris: { background: 'var(--sbr-gris-f)', color: 'var(--sbr-gris-t)' },       // Inactivo / Borrador
  rojo: { background: 'var(--sbr-err-f)', color: 'var(--sbr-err)' },      // Cancelado / Vencido
  morado: { background: 'var(--sbr-mor-f)', color: 'var(--sbr-mor)' },    // Utilizado
} as const

/** Etiqueta de estatus del reactivo. */
export const CHIP_ESTATUS: Record<number, { background: string; color: string }> = {
  [ESTATUS.REGISTRADO]: CHIP.azul,
  [ESTATUS.REVISADO]: CHIP.azul,
  [ESTATUS.PILOTEADO]: CHIP.morado,
  [ESTATUS.EN_JUECEO]: CHIP.ambar,
  [ESTATUS.VALIDADO]: CHIP.verde,
  [ESTATUS.NO_VALIDADO]: CHIP.rojo,
  [ESTATUS.INACTIVO]: CHIP.gris,
}

/** Etiqueta de estatus de la evaluación (examen); el nombre viene de la API. */
export const CHIP_EXAMEN: Record<number, { background: string; color: string }> = {
  1: CHIP.gris,     // Borrador
  2: CHIP.azul,     // Programado
  3: CHIP.verde,    // Aplicado
  4: CHIP.rojo,     // Cancelado
}

/** Etiqueta de estatus de la asignación (el nombre viene de la API). */
export const CHIP_ASIGNACION: Record<number, { background: string; color: string }> = {
  1: CHIP.azul,
  2: CHIP.ambar,
  3: CHIP.verde,
  4: CHIP.rojo,
}

/** Etiqueta de estatus de la revisión par (el nombre viene de la API). */
export const CHIP_REVISION: Record<number, { background: string; color: string }> = {
  1: CHIP.azul,     // Asignada
  2: CHIP.verde,    // Aprobada
  3: CHIP.ambar,    // Devuelta con observaciones
  4: CHIP.gris,     // Cancelada
}

/** Etiqueta de la acción de bitácora. */
export const CHIP_ACCION: Record<string, { background: string; color: string }> = {
  INSERT: CHIP.gris,
  UPDATE: CHIP.ambar,
  DELETE: CHIP.rojo,
  ASIGNACION: CHIP.azul,
  ESTATUS: CHIP.verde,
  SELECCION_EXAMEN: CHIP.morado,
  QUITAR_EXAMEN: CHIP.rojo,
  ORDEN_EXAMEN: CHIP.morado,
}

/** dd/mm/aaaa hh:mm (con :ss si se pide) en hora local, a partir de un ISO. */
export function fechaHora(iso: string, segundos = false) {
  const d = new Date(iso)
  const dos = (n: number) => String(n).padStart(2, '0')
  return `${dos(d.getDate())}/${dos(d.getMonth() + 1)}/${d.getFullYear()} ${dos(d.getHours())}:${dos(d.getMinutes())}${segundos ? `:${dos(d.getSeconds())}` : ''}`
}
