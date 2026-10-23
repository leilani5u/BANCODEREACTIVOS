import { NavLink, Navigate, Route, Routes } from 'react-router-dom'
import { Areas, Dificultades, Estatus } from './Catalogos'
import Llaves from './Llaves'
import Roles from './Roles'
import Usuarios from './Usuarios'

const pestanas = [
  { ruta: 'usuarios', texto: 'Usuarios' },
  { ruta: 'roles', texto: 'Roles' },
  { ruta: 'areas', texto: 'Áreas' },
  { ruta: 'dificultades', texto: 'Dificultad' },
  { ruta: 'estatus', texto: 'Estatus' },
  { ruta: 'llaves', texto: 'Llaves de cifrado' },
]

export default function Administracion() {
  return (
    <section>
      <h1>Administración</h1>
      <nav className="pestanas">
        {pestanas.map((p) => <NavLink key={p.ruta} to={`/admin/${p.ruta}`} className="boton-pestana">{p.texto}</NavLink>)}
      </nav>
      <Routes>
        <Route index element={<Navigate to="usuarios" replace />} />
        <Route path="usuarios" element={<Usuarios />} />
        <Route path="roles" element={<Roles />} />
        <Route path="areas" element={<Areas />} />
        <Route path="dificultades" element={<Dificultades />} />
        <Route path="estatus" element={<Estatus />} />
        <Route path="llaves" element={<Llaves />} />
      </Routes>
    </section>
  )
}
