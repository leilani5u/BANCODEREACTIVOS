import { Navigate, Outlet } from 'react-router-dom'
import { useAuth } from './auth'
import Migas from './Migas'

/**
 * Pantallas autenticadas del front anterior: exige sesión y contraseña definitiva. El encabezado, el menú del rol y el
 * pie los pone Marco (el mismo marco del diseño nuevo).
 */
export default function Diseno() {
  const { sesion } = useAuth()

  if (sesion === undefined) return <p className="centrado suave">Cargando…</p>
  if (sesion === null || sesion.debeCambiarPassword) return <Navigate to="/sbr/login" replace />
  if (sesion.debeAceptarCarta) return <Navigate to="/sbr/carta" replace />

  return (
    <main className="contenido">
      <Migas />
      <Outlet />
    </main>
  )
}
