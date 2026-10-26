import type { ReactivoResumen } from '../tipos'
import { fecha } from './formato'

const ENCABEZADOS = [
  'Clave', 'Área', 'Estatus', 'Respuestas', 'Correctas', 'Imagen', 'Veces utilizado', 'En evaluación vigente',
  'Puntuación promedio', 'Dificultad promedio', 'Registró', 'Fecha de alta',
]

const sino = (b: boolean) => (b ? 'Sí' : 'No')

function celdas(r: ReactivoResumen): string[] {
  return [
    r.clave, r.area, r.estatus, String(r.numRespuestas), String(r.numCorrectas), sino(r.tieneImagen), String(r.vecesUtilizado),
    sino(r.enExamenVigente), r.puntuacionPromedio?.toFixed(2) ?? '', r.dificultadPromedio?.toFixed(2) ?? '', r.registro, fecha(r.fechaCreacion),
  ]
}

/** Evita la inyección de fórmulas al abrir en Excel: un texto que empieza por = + - @ se antepone con apóstrofo. */
const neutralizar = (s: string) => (/^[=+\-@\t\r]/.test(s) ? `'${s}` : s)
const escapar = (s: string) => (/[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s)

/** CSV con BOM (Excel reconoce los acentos). Solo metadatos del listado: el contenido cifrado de los reactivos no se exporta. */
export function descargarCsvReactivos(filas: ReactivoResumen[]) {
  const lineas = [ENCABEZADOS, ...filas.map(celdas)].map((l) => l.map((c) => escapar(neutralizar(c))).join(','))
  const blob = new Blob(['\uFEFF', lineas.join('\r\n'), '\r\n'], { type: 'text/csv;charset=utf-8' })
  const d = new Date()
  const p = (n: number) => String(n).padStart(2, '0')
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = `reactivos_${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}_${p(d.getHours())}${p(d.getMinutes())}.csv`
  document.body.appendChild(a)
  a.click()
  a.remove()
  URL.revokeObjectURL(url)
}
