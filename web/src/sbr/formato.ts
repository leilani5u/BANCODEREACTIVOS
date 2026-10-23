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
  azul: { background: 'rgb(232, 234, 246)', color: 'rgb(43, 58, 143)' },      // Registrado / Asignado
  ambar: { background: 'rgb(255, 241, 214)', color: 'rgb(138, 75, 0)' },      // En evaluación / fecha próxima
  verde: { background: 'rgb(221, 243, 228)', color: 'rgb(27, 107, 58)' },     // Evaluado / Concluido
  gris: { background: 'rgb(236, 235, 239)', color: 'rgb(69, 66, 79)' },       // Inactivo / Borrador
  rojo: { background: 'rgb(253, 231, 231)', color: 'rgb(160, 27, 27)' },      // Cancelado / Vencido
  morado: { background: 'rgb(241, 230, 250)', color: 'rgb(91, 31, 134)' },    // Utilizado
} as const

/** Etiqueta de estatus del reactivo. */
export const CHIP_ESTATUS: Record<number, { background: string; color: string }> = {
  [ESTATUS.REGISTRADO]: CHIP.azul,
  [ESTATUS.EN_EVALUACION]: CHIP.ambar,
  [ESTATUS.EVALUADO]: CHIP.verde,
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
