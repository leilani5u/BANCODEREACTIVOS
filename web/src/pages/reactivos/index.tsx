import { Route, Routes } from 'react-router-dom'
import Detalle from './Detalle'
import Formulario from './Formulario'
import Listado from './Listado'

export default function Reactivos() {
  return (
    <Routes>
      <Route index element={<Listado />} />
      <Route path="nuevo" element={<Formulario />} />
      <Route path=":id" element={<Detalle />} />
      <Route path=":id/editar" element={<Formulario />} />
    </Routes>
  )
}
