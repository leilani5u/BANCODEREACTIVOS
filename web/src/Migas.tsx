import { Fragment } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { menu } from './roles'

const ETIQUETAS: Record<string, string> = {
  nuevo: 'Nuevo', nueva: 'Nueva', editar: 'Editar', seleccionar: 'Seleccionar reactivos', seguimiento: 'Seguimiento',
  usuarios: 'Usuarios', roles: 'Roles', areas: 'Áreas', dificultades: 'Dificultad', estatus: 'Estatus', llaves: 'Llaves de cifrado', 'asistente-ia': 'Asistente IA',
}

/** "Inicio / Sección / …" a partir de la dirección. Un número en la dirección es el detalle de un registro (o la evaluación de un juez). */
export default function Migas() {
  const { pathname } = useLocation()
  const partes = pathname.split('/').filter(Boolean)
  if (partes.length === 0) return null

  const raiz = menu.find((o) => o.ruta === `/${partes[0]}`)
  const items = [
    { texto: 'Inicio', ruta: '/' },
    { texto: raiz?.texto ?? partes[0], ruta: `/${partes[0]}` },
    ...partes.slice(1).map((p, i) => ({
      texto: ETIQUETAS[p] ?? (/^\d+$/.test(p) ? (partes[0] === 'juez' ? 'Evaluar' : 'Detalle') : p),
      ruta: `/${partes.slice(0, i + 2).join('/')}`,
    })),
  ]

  return (
    <nav className="miga" aria-label="Ruta de navegación">
      <ol>
        {items.map((it, i) => (
          <Fragment key={it.ruta}>
            {i === items.length - 1
              ? <li aria-current="page">{it.texto}</li>
              : <li><Link to={it.ruta}>{it.texto}</Link></li>}
          </Fragment>
        ))}
      </ol>
    </nav>
  )
}
