import { opcionesDe } from '../roles'
import { useAuth } from '../auth'
import { useLocation } from 'react-router-dom'

/** Marcador de las pantallas que aún no se construyen. */
export default function Pendiente() {
  const { sesion } = useAuth()
  const { pathname } = useLocation()
  const texto = sesion ? opcionesDe(sesion.roles).find((o) => pathname.startsWith(o.ruta))?.texto : undefined

  return (
    <section>
      <h1>{texto ?? 'Pantalla'}</h1>
      <p className="suave">Esta pantalla aún no está construida.</p>
    </section>
  )
}
