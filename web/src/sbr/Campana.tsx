import { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import type { Rol } from '../roles'
import type { Aviso, MisAvisos } from '../tipos'
import { destinoAviso, resumenAvisos, RUTA_POR_REVISAR, textoPendientes, totalAvisos } from './avisos'
import { fechaHora } from './formato'

interface Props {
  roles: readonly Rol[]
  datos: MisAvisos | null
  abierto: boolean
  alCambiar: (abierto: boolean) => void
  marcarLeido: (a: Aviso) => Promise<void>
  marcarTodos: () => Promise<void>
}

/**
 * Campana del encabezado (solicitud del 14/12/2026): número de avisos sin leer y, al abrirla, la lista. Cada aviso
 * lleva a su pantalla y queda leído al abrirlo. Mismo comportamiento que la tarjeta de la cuenta (Esc y clic fuera cierran).
 */
export default function Campana({ roles, datos, abierto, alCambiar, marcarLeido, marcarTodos }: Props) {
  const contenedor = useRef<HTMLDivElement>(null)
  const boton = useRef<HTMLButtonElement>(null)
  const navegar = useNavigate()
  const noLeidos = datos?.noLeidos ?? 0
  const total = totalAvisos(datos)
  const pendientes = datos?.pendientes && datos.pendientes.porRevisar > 0 ? datos.pendientes : null

  useEffect(() => {
    if (!abierto) return
    const fuera = (e: MouseEvent) => { if (!contenedor.current?.contains(e.target as Node)) alCambiar(false) }
    const tecla = (e: KeyboardEvent) => { if (e.key === 'Escape') { alCambiar(false); boton.current?.focus() } }
    document.addEventListener('mousedown', fuera)
    document.addEventListener('keydown', tecla)
    return () => { document.removeEventListener('mousedown', fuera); document.removeEventListener('keydown', tecla) }
  }, [abierto, alCambiar])

  async function abrir(a: Aviso) {
    const destino = destinoAviso(a, roles)
    await marcarLeido(a)
    if (destino) { alCambiar(false); navegar(destino) }
  }

  const etiqueta = total === 0 ? 'Avisos, ninguno pendiente' : `Avisos, ${total} pendientes`

  return (
    <div className="sbr-avisos" ref={contenedor}>
      <button ref={boton} type="button" className="sbr-hdr-user sbr-campana" aria-label={etiqueta} title={etiqueta}
        aria-haspopup="true" aria-expanded={abierto} onClick={() => alCambiar(!abierto)}>
        <svg aria-hidden="true" fill="currentColor" height="30" viewBox="0 0 24 24" width="30"><path d="M12 22a2.5 2.5 0 0 0 2.45-2h-4.9A2.5 2.5 0 0 0 12 22zm7-6V11a7 7 0 0 0-5.5-6.84V3.5a1.5 1.5 0 0 0-3 0v.66A7 7 0 0 0 5 11v5l-2 2v1h18v-1l-2-2z" /></svg>
        {total > 0 && <span className="sbr-campana-num" aria-hidden="true">{total > 99 ? '99+' : total}</span>}
      </button>

      {abierto && (
        <div className="sbr-avisos-panel" role="group" aria-label="Avisos">
          <div className="sbr-avisos-cab">
            <strong>Avisos</strong>
            {noLeidos > 0 && <button type="button" className="sbr-linkbtn" onClick={() => void marcarTodos()}>Marcar todos como leídos</button>}
          </div>
          {noLeidos > 0 && <p className="sbr-avisos-resumen">{resumenAvisos(datos!)}</p>}
          {pendientes && (
            <button type="button" className="sbr-aviso nuevo sbr-aviso-fijo" onClick={() => { alCambiar(false); navegar(RUTA_POR_REVISAR) }}>
              <span className="sbr-aviso-punto" aria-hidden="true" />
              <span className="sbr-aviso-texto">{textoPendientes(pendientes)}.</span>
              <span className="sbr-aviso-fecha">Ver y enviar a revisión par</span>
            </button>
          )}
          {!datos && <p className="sbr-avisos-vacio">Cargando…</p>}
          {datos && datos.items.length === 0 && !pendientes && <p className="sbr-avisos-vacio">No tienes avisos.</p>}
          {datos && datos.items.length > 0 && (
            <ul className="sbr-avisos-lista">
              {datos.items.map((a) => {
                const destino = destinoAviso(a, roles)
                return (
                  <li key={a.avisoId}>
                    <button type="button" className={`sbr-aviso${a.leido ? '' : ' nuevo'}`} onClick={() => void abrir(a)}
                      disabled={a.leido && !destino}>
                      {!a.leido && <span className="sbr-aviso-punto" aria-label="Sin leer" />}
                      <span className="sbr-aviso-texto">{a.mensaje}</span>
                      <span className="sbr-aviso-fecha">{fechaHora(a.fechaCreacion)}</span>
                    </button>
                  </li>
                )
              })}
            </ul>
          )}
        </div>
      )}
    </div>
  )
}

/** Aviso al entrar (pantalla de inicio del rol) cuando hay avisos sin leer. Se puede cerrar; vuelve si llegan más. */
export function AvisoInicio({ datos, alVer }: { datos: MisAvisos | null; alVer: () => void }) {
  const [cerradoCon, setCerradoCon] = useState(0)
  const n = totalAvisos(datos)
  if (!datos || n === 0 || n <= cerradoCon) return null
  const pendientes = datos.pendientes && datos.pendientes.porRevisar > 0 ? datos.pendientes : null
  const partes = [datos.noLeidos > 0 && resumenAvisos(datos), pendientes && textoPendientes(pendientes).replace(/^Hay/, 'hay')].filter(Boolean)
  return (
    <div className="sbr-aviso-inicio" role="status">
      <svg aria-hidden="true" fill="currentColor" height="24" viewBox="0 0 24 24" width="24"><path d="M12 22a2.5 2.5 0 0 0 2.45-2h-4.9A2.5 2.5 0 0 0 12 22zm7-6V11a7 7 0 0 0-5.5-6.84V3.5a1.5 1.5 0 0 0-3 0v.66A7 7 0 0 0 5 11v5l-2 2v1h18v-1l-2-2z" /></svg>
      <p><strong>{n === 1 ? 'Tienes 1 aviso' : `Tienes ${n} avisos`}:</strong> {partes.join(' · ')}.</p>
      <button type="button" className="sbr-aviso-ver" onClick={alVer}>Ver avisos</button>
      <button type="button" className="sbr-aviso-cerrar" aria-label="Cerrar aviso" onClick={() => setCerradoCon(n)}>
        <svg aria-hidden="true" viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"><path d="M6 6l12 12M18 6L6 18" /></svg>
      </button>
    </div>
  )
}
