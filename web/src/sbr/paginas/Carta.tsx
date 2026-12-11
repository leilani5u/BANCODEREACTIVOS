import { useEffect, useState, type FormEvent } from 'react'
import { Navigate, useLocation } from 'react-router-dom'
import { api, detalleError } from '../../api'
import { useAuth } from '../../auth'
import { inicioSbr } from '../inicio'

interface CartaVigente {
  cartaId: number
  version: number
  titulo: string
  texto: string
  fechaPublicacion: string
  fechaAceptacion: string | null
  aplica: boolean
}

const fechaLarga = (iso: string) =>
  new Date(iso).toLocaleDateString('es-MX', { day: 'numeric', month: 'long', year: 'numeric' })

/**
 * Carta de confidencialidad (reunión del 03/12/2026): la primera vez que el usuario entra, la lee y la acepta antes de
 * usar el sistema. Sustituye la carta en papel de la mesa. La API bloquea todo lo demás hasta aceptarla; esta pantalla
 * es la única salida, además de cerrar sesión. Al aceptar regresa a la pantalla de la que venía.
 */
export default function Carta() {
  const { sesion, aceptarCarta, cerrarSesion } = useAuth()
  const { state } = useLocation() as { state: { desde?: string; usuarioId?: number } | null }
  const [carta, setCarta] = useState<CartaVigente | null>(null)
  const [leida, setLeida] = useState(false)
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  const pendiente = !!sesion && !sesion.debeCambiarPassword && sesion.debeAceptarCarta
  useEffect(() => {
    if (!pendiente) return
    let vigente = true
    api.get<CartaVigente>('/api/auth/carta')
      .then((c) => vigente && setCarta(c))
      .catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar la carta de confidencialidad.').mensaje))
    return () => { vigente = false }
  }, [pendiente])

  if (sesion === undefined) return null
  if (sesion === null || sesion.debeCambiarPassword) return <Navigate to="/sbr/login" replace />
  if (!sesion.debeAceptarCarta) {
    const desde = state?.usuarioId === sesion.usuarioId ? state.desde : undefined
    return <Navigate to={desde && desde !== '/sbr/carta' && desde !== '/sbr/login' ? desde : inicioSbr[sesion.rol]} replace />
  }

  async function aceptar(e: FormEvent) {
    e.preventDefault()
    if (!carta || !leida) return
    setError('')
    setEnviando(true)
    try {
      await aceptarCarta(carta.cartaId)          // al quitar la marca de la sesión, la pantalla redirige sola
    } catch (err) {
      setError(detalleError(err, 'No se pudo registrar la aceptación.').mensaje)
      setEnviando(false)
    }
  }

  return (
    <>
      <title>Carta de confidencialidad · Banco de Reactivos</title>
      <main style={{ flex: '1 1 0%', width: '100%', maxWidth: '880px', margin: '0 auto', padding: '48px 24px 64px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '20px' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
          <h1 style={{ margin: '0px', fontSize: '28px', color: 'var(--sbr-titulo, #004B87)' }}>{carta?.titulo ?? 'Carta de confidencialidad'}</h1>
          <p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>
            Antes de continuar, {sesion.nombreUsuario}, lee y acepta la carta. Solo se pide una vez
            {carta ? <> (versión {carta.version}, publicada el {fechaLarga(carta.fechaPublicacion)})</> : null}.
          </p>
        </div>

        <section aria-label="Texto de la carta" tabIndex={0}
          style={{ background: 'var(--sbr-sup)', border: '1px solid var(--sbr-borde)', borderRadius: '4px', padding: '28px 32px', maxHeight: '52vh', overflowY: 'auto', fontSize: '16px', lineHeight: '1.65', color: 'var(--sbr-t1, inherit)', whiteSpace: 'pre-line' }}>
          {carta ? carta.texto : error ? '' : 'Cargando…'}
        </section>

        <form onSubmit={aceptar} style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
          <label style={{ display: 'flex', gap: '10px', alignItems: 'flex-start', fontSize: '15px', color: 'var(--sbr-t2)', lineHeight: '1.5' }}>
            <input id="carta-leida" type="checkbox" style={{ width: '20px', height: '20px', marginTop: '1px', flex: 'none' }}
              checked={leida} disabled={!carta} onChange={(e) => setLeida(e.target.checked)} />
            He leído la carta de confidencialidad y acepto cumplir los compromisos que contiene.
          </label>
          {error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</p>}
          <div style={{ display: 'flex', gap: '16px', alignItems: 'center', flexWrap: 'wrap' }}>
            <button className="sbr-btn sbr-btn-p" type="submit" disabled={!carta || !leida || enviando} style={{ minHeight: '48px', padding: '0 28px', fontSize: '16px' }}>
              {enviando ? 'Registrando…' : 'Aceptar y continuar'}
            </button>
            <a href="#" onClick={(e) => { e.preventDefault(); cerrarSesion() }}>No acepto, cerrar sesión</a>
          </div>
          <p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)' }}>
            Tu aceptación queda registrada con fecha, hora y equipo en la bitácora del sistema.
          </p>
        </form>
      </main>
    </>
  )
}
