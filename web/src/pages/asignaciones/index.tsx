import { NavLink, Route, Routes } from 'react-router-dom'
import Enviar from './Enviar'
import Seguimiento from './Seguimiento'

export default function Asignaciones() {
  return (
    <section>
      <h1>Enviar a jueces</h1>
      <nav className="pestanas">
        <NavLink to="/asignaciones" end className="boton-pestana">Enviar</NavLink>
        <NavLink to="/asignaciones/seguimiento" className="boton-pestana">Seguimiento</NavLink>
      </nav>
      <Routes>
        <Route index element={<Enviar />} />
        <Route path="seguimiento" element={<Seguimiento />} />
      </Routes>
    </section>
  )
}
