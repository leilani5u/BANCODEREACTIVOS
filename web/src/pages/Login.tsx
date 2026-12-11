import { useState, type FormEvent } from 'react'
import { Navigate } from 'react-router-dom'
import { useAuth } from '../auth'

export default function Login() {
  const { sesion, sesionExpirada, iniciarSesion } = useAuth()
  const [usuario, setUsuario] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  if (sesion) return <Navigate to="/" replace />

  async function enviar(e: FormEvent) {
    e.preventDefault()
    setError('')
    setEnviando(true)
    try {
      await iniciarSesion(usuario.trim(), password)
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo iniciar sesión.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <main className="centrado">
      <form className="tarjeta formulario" onSubmit={enviar}>
        <h1 className="logo-acceso">
          <img src="/logo-banco-reactivos.png" alt="Banco de Reactivos Guanajuato" width={160} height={146} />
        </h1>
        {sesionExpirada && <p className="aviso" role="status">Su sesión expiró o se cerró. Inicie sesión de nuevo para continuar.</p>}

        <label>
          Correo institucional
          <input type="email" value={usuario} onChange={(e) => setUsuario(e.target.value)} autoComplete="username" placeholder="nombre@seg.guanajuato.gob.mx" autoFocus required />
        </label>
        <label>
          Contraseña
          <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" required />
        </label>

        {error && <p className="error" role="alert">{error}</p>}
        <button type="submit" disabled={enviando}>{enviando ? 'Entrando…' : 'Entrar'}</button>
      </form>
    </main>
  )
}
