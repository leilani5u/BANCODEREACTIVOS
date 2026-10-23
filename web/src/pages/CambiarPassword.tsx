import { useState, type FormEvent } from 'react'
import { Navigate, useNavigate } from 'react-router-dom'
import { useAuth } from '../auth'

/** Pantalla obligatoria cuando la sesión tiene contraseña temporal; también sirve para cambiarla voluntariamente. */
export default function CambiarPassword() {
  const { sesion, cambiarPassword, cerrarSesion } = useAuth()
  const navegar = useNavigate()
  const [actual, setActual] = useState('')
  const [nueva, setNueva] = useState('')
  const [confirmacion, setConfirmacion] = useState('')
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  if (!sesion) return <Navigate to="/login" replace />
  const obligatorio = sesion.debeCambiarPassword

  async function enviar(e: FormEvent) {
    e.preventDefault()
    setError('')
    if (nueva !== confirmacion) {
      setError('La confirmación no coincide con la nueva contraseña.')
      return
    }
    setEnviando(true)
    try {
      await cambiarPassword(actual, nueva)
      navegar('/', { replace: true })
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo cambiar la contraseña.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <main className="centrado">
      <form className="tarjeta formulario" onSubmit={enviar}>
        <h1>Cambiar contraseña</h1>
        {obligatorio && <p className="aviso">Su contraseña es temporal. Debe cambiarla antes de continuar.</p>}

        <label>
          Contraseña actual
          <input type="password" value={actual} onChange={(e) => setActual(e.target.value)} autoComplete="current-password" required />
        </label>
        <label>
          Nueva contraseña
          <input type="password" value={nueva} onChange={(e) => setNueva(e.target.value)} autoComplete="new-password" required />
        </label>
        <label>
          Confirmar nueva contraseña
          <input type="password" value={confirmacion} onChange={(e) => setConfirmacion(e.target.value)} autoComplete="new-password" required />
        </label>

        {error && <p className="error" role="alert">{error}</p>}
        <button type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Cambiar contraseña'}</button>
        <button type="button" className="secundario" onClick={() => (obligatorio ? cerrarSesion() : navegar(-1))}>
          {obligatorio ? 'Cerrar sesión' : 'Cancelar'}
        </button>
      </form>
    </main>
  )
}
