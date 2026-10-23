import { Navigate, NavLink, Outlet } from 'react-router-dom'
import { useAuth } from './auth'
import Guia from './guia/Guia'
import Migas from './Migas'
import { nombreRol, opcionesDe } from './roles'

/** Pantallas autenticadas: exige sesión y contraseña definitiva, y muestra el menú del rol. El marco (encabezado y pie) lo pone Marco. */
export default function Diseno() {
  const { sesion, cerrarSesion } = useAuth()

  if (sesion === undefined) return <p className="centrado suave">Cargando…</p>
  if (sesion === null || sesion.debeCambiarPassword) return <Navigate to="/sbr/login" replace />

  return (
    <>
      <nav className="navegacion" aria-label="Menú principal">
        <ul>
          <li><NavLink to="/" end>Inicio</NavLink></li>
          {opcionesDe(sesion.rol).map((o) => (
            <li key={o.ruta}><NavLink to={o.ruta}>{o.texto}</NavLink></li>
          ))}
        </ul>
        <div className="sesion">
          <span><strong>{sesion.nombreUsuario}</strong> · {nombreRol[sesion.rol]}</span>
          <button type="button" className="fantasma" onClick={() => cerrarSesion()}>Cerrar sesión</button>
        </div>
      </nav>
      <main className="contenido">
        <Migas />
        <Outlet />
      </main>
      <Guia />
    </>
  )
}
