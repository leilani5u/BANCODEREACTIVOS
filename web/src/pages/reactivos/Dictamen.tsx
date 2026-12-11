import { useState } from 'react'
import { api } from '../../api'
import type { ReactivoDetalle } from '../../tipos'

/**
 * Dictamen del ADMIN tras el jueceo (cambios del 11/12/2026): el reactivo En jueceo queda Validado o No validado.
 * La API exige que no haya jueces pendientes y que al menos uno haya concluido.
 */
export default function Dictamen({ reactivo, alDictaminar }: { reactivo: ReactivoDetalle; alDictaminar: () => Promise<void> }) {
  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')

  async function dictaminar(validado: boolean) {
    const texto = validado ? 'Validado' : 'No validado'
    if (!window.confirm(`¿Dictaminar el reactivo ${reactivo.clave} como «${texto}»?`)) return
    setEnviando(true)
    setError('')
    try {
      await api.post(`/api/reactivos/${reactivo.reactivoId}/dictamen`, { validado })
      await alDictaminar()
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo registrar el dictamen.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <>
      <h2>Dictamen</h2>
      <div className="tarjeta">
        <p>Con base en las valoraciones de los jueces, decide si el reactivo queda <strong>Validado</strong> (disponible para el Ensamble 1) o <strong>No validado</strong>.</p>
        {error && <p className="error" role="alert">{error}</p>}
        <div className="acciones">
          <button type="button" disabled={enviando} onClick={() => dictaminar(true)}>Validado</button>
          <button type="button" className="peligro" disabled={enviando} onClick={() => dictaminar(false)}>No validado</button>
        </div>
      </div>
    </>
  )
}
