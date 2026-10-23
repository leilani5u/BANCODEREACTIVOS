/** Fecha corta local. Las fechas límite llegan como ISO sin zona; se leen como fecha de calendario. */
export function fechaCorta(iso: string | null | undefined): string {
  if (!iso) return '—'
  const [anio, mes, dia] = iso.slice(0, 10).split('-').map(Number)
  return new Date(anio, mes - 1, dia).toLocaleDateString('es-MX', { day: '2-digit', month: 'short', year: 'numeric' })
}
