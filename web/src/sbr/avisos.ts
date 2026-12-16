import { useCallback, useEffect, useState } from 'react'
import { api } from '../api'
import type { Rol } from '../roles'
import type { Aviso, MisAvisos, PendientesRevision, TipoAviso } from '../tipos'

/** Cada cuánto se vuelven a pedir los avisos mientras la pestaña está visible. */
const INTERVALO_MS = 60_000

/** Roles que reciben avisos (revisión par): el revisor y el elaborador; el ADMIN también, por los reactivos que registra. */
export const ROLES_CON_AVISOS: readonly Rol[] = ['ADMIN', 'CAPT', 'ELAB', 'REVPAR']

/**
 * Avisos del usuario de la sesión. Se piden al montar, al cambiar de pantalla (`clave`), cada minuto y al volver a la
 * pestaña. Si la consulta falla se conserva lo último que se tenía: los avisos no deben estorbar el trabajo.
 */
export function useAvisos(activo: boolean, clave: string) {
  const [datos, setDatos] = useState<MisAvisos | null>(null)

  const recargar = useCallback(() => {
    if (!activo) return Promise.resolve()
    return api.get<MisAvisos>('/api/avisos').then(setDatos).catch(() => {})
  }, [activo])

  useEffect(() => {
    void recargar()
  }, [activo, clave, recargar])

  useEffect(() => {
    if (!activo) return
    const id = window.setInterval(() => { if (document.visibilityState === 'visible') void recargar() }, INTERVALO_MS)
    const alVolver = () => { if (document.visibilityState === 'visible') void recargar() }
    document.addEventListener('visibilitychange', alVolver)
    return () => { window.clearInterval(id); document.removeEventListener('visibilitychange', alVolver) }
  }, [activo, recargar])

  const marcarLeido = useCallback(async (a: Aviso) => {
    if (a.leido) return
    setDatos((d) => d && quitarNoLeido(d, a))
    await api.post(`/api/avisos/${a.avisoId}/leido`).catch(() => {})
  }, [])

  const marcarTodos = useCallback(async () => {
    setDatos((d) => d && { ...d, noLeidos: 0, porTipo: [], items: d.items.map((x) => ({ ...x, leido: true })) })
    await api.post('/api/avisos/leidos').catch(() => {})
    void recargar()
  }, [recargar])

  // Sin sesión (o rol sin avisos) no se muestra lo que haya quedado de la sesión anterior.
  return { datos: activo ? datos : null, recargar, marcarLeido, marcarTodos }
}

function quitarNoLeido(d: MisAvisos, a: Aviso): MisAvisos {
  return {
    ...d,
    noLeidos: Math.max(0, d.noLeidos - 1),
    porTipo: d.porTipo.map((t) => (t.tipo === a.tipo ? { ...t, total: Math.max(0, t.total - 1) } : t)).filter((t) => t.total > 0),
    items: d.items.map((x) => (x.avisoId === a.avisoId ? { ...x, leido: true } : x)),
  }
}

/** Pantalla a la que lleva el aviso, según los roles actuales (si ya no tiene esa pantalla, el aviso no lleva a ningún lado). */
export function destinoAviso(a: Aviso, roles: readonly Rol[]): string | null {
  const revisa = roles.some((r) => r === 'CAPT' || r === 'REVPAR')
  const elabora = roles.some((r) => r === 'ADMIN' || r === 'CAPT' || r === 'ELAB')
  const admin = roles.includes('ADMIN')
  switch (a.tipo) {
    case 'REVISION_ASIGNADA': return revisa ? (a.revisionParId ? `/sbr/revision/${a.revisionParId}` : '/sbr/revision') : null
    case 'REVISION_CANCELADA': return revisa ? '/sbr/revision' : null
    case 'REVISION_APROBADA':
    case 'REVISION_DEVUELTA': return elabora && a.reactivoId ? `/reactivos/${a.reactivoId}` : null
    case 'REVISION_CORREGIDA': return admin && a.reactivoId ? `/reactivos/${a.reactivoId}` : null
  }
}

/** Listado de reactivos filtrado a los que faltan por enviar a revisión par (solo ADMIN). */
export const RUTA_POR_REVISAR = '/sbr/reactivos?porRevisar=1'

/** Cuenta de la campana: avisos sin leer más uno si el ADMIN tiene reactivos por enviar a revisión par. */
export function totalAvisos(d: MisAvisos | null): number {
  if (!d) return 0
  return d.noLeidos + (d.pendientes && d.pendientes.porRevisar > 0 ? 1 : 0)
}

const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

/** "Hay 12 reactivos por enviar a revisión par (3 corregidos después de una devolución)" */
export function textoPendientes(p: PendientesRevision): string {
  const detalle = [
    p.corregidos > 0 && plural(p.corregidos, 'corregido después de una devolución', 'corregidos después de una devolución'),
    p.editados > 0 && plural(p.editados, 'editado después de aprobarse', 'editados después de aprobarse'),
  ].filter(Boolean).join(', ')
  return `${p.porRevisar === 1 ? 'Hay 1 reactivo' : `Hay ${p.porRevisar} reactivos`} por enviar a revisión par${detalle ? ` (${detalle})` : ''}`
}

const RESUMEN: Record<TipoAviso, [string, string]> = {
  REVISION_ASIGNADA: ['reactivo nuevo por revisar', 'reactivos nuevos por revisar'],
  REVISION_DEVUELTA: ['reactivo con observaciones de la revisión par', 'reactivos con observaciones de la revisión par'],
  REVISION_CORREGIDA: ['reactivo corregido listo para volver a revisión par', 'reactivos corregidos listos para volver a revisión par'],
  REVISION_APROBADA: ['reactivo aprobado en la revisión par', 'reactivos aprobados en la revisión par'],
  REVISION_CANCELADA: ['revisión par cancelada', 'revisiones par canceladas'],
}
const ORDEN: TipoAviso[] = ['REVISION_ASIGNADA', 'REVISION_DEVUELTA', 'REVISION_CORREGIDA', 'REVISION_APROBADA', 'REVISION_CANCELADA']

/** "3 reactivos nuevos por revisar · 1 reactivo con observaciones de la revisión par" (solo avisos sin leer). */
export function resumenAvisos(d: MisAvisos): string {
  return ORDEN.map((t) => [t, d.porTipo.find((x) => x.tipo === t)?.total ?? 0] as const)
    .filter(([, n]) => n > 0)
    .map(([t, n]) => plural(n, RESUMEN[t][0], RESUMEN[t][1]))
    .join(' · ')
}
