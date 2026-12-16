import { Link } from 'react-router-dom'
import { useAuth } from '../auth'
import { nombreRol, opcionesDe } from '../roles'

export default function Inicio() {
  const { sesion } = useAuth()
  if (!sesion) return null

  return (
    <section>
      <h1>Bienvenido, {sesion.nombreUsuario}</h1>
      <p className="suave">{sesion.roles.length > 1 ? 'Roles' : 'Rol'}: {sesion.roles.map((r) => nombreRol[r]).join(', ')}</p>

      <h2>Accesos</h2>
      <ul className="accesos">
        {opcionesDe(sesion.roles).map((o) => (
          <li key={o.ruta}><Link to={o.ruta}>{o.texto}</Link></li>
        ))}
      </ul>
    </section>
  )
}
