import { estatusAsignacion, estatusReactivo, type UsuarioResumen } from '../tipos'

/** Cómo se muestra un valor de bitácora: texto normal, huella (HMAC) o contenido cifrado (ambos en hexadecimal). */
export interface ValorLegible { texto: string; tipo: 'texto' | 'huella' | 'cifrado' }

const corto = (hex: string) => (hex.length > 12 ? `${hex.slice(0, 4)}…${hex.slice(-4)}` : hex).toLowerCase()

export const nombreUsuario = (u: UsuarioResumen) => [u.nombre, u.apellidoPaterno, u.apellidoMaterno].filter(Boolean).join(' ')

/**
 * Valor de un campo de bitácora para leerlo en pantalla: los identificadores de estatus y de usuario se cambian por su
 * nombre; las huellas y el contenido cifrado se acortan (se guardan completos, en hexadecimal).
 */
export function valorLegible(campo: string | null, valor: string | null, usuarios: Map<number, UsuarioResumen>): ValorLegible {
  if (valor === null) return { texto: '—', tipo: 'texto' }
  const c = campo ?? ''
  if (c.endsWith('Hmac')) return { texto: corto(valor), tipo: 'huella' }
  if (c.includes('Cifrad')) return { texto: corto(valor), tipo: 'cifrado' }
  const id = Number(valor)
  if (c === 'EstatusAsignacionId') return { texto: estatusAsignacion.find((s) => s.id === id)?.nombre ?? valor, tipo: 'texto' }
  if (c === 'EstatusReactivoId') return { texto: estatusReactivo.find((s) => s.id === id)?.nombre ?? valor, tipo: 'texto' }
  if (c.endsWith('UsuarioId')) {
    const u = usuarios.get(id)
    return { texto: u ? nombreUsuario(u) : valor, tipo: 'texto' }
  }
  return { texto: valor, tipo: 'texto' }
}

/** Nombre de la acción para mostrar (lineamientos SEG: sin textos en mayúsculas). El filtro sigue enviando la clave. */
export const NOMBRE_ACCION: Record<string, string> = {
  INSERT: 'Alta',
  UPDATE: 'Modificación',
  DELETE: 'Baja',
  ASIGNACION: 'Asignación',
  ESTATUS: 'Cambio de estatus',
  SELECCION_EXAMEN: 'Selección en examen',
  QUITAR_EXAMEN: 'Retiro de examen',
  ORDEN_EXAMEN: 'Orden en examen',
  ACEPTAR_CARTA: 'Aceptación de carta',
  CARGA_DIAGNOSTICO: 'Carga de diagnóstico',
}
export const nombreAccion = (a: string) => NOMBRE_ACCION[a] ?? a
