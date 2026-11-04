import { Navigate, Route, Routes, useParams } from 'react-router-dom'
import Detalle from './Detalle'

/** Listado, alta y edición viven en el diseño nuevo (/sbr/reactivos); aquí queda el detalle de un reactivo. */
function AEdicionNueva() {
  const { id } = useParams()
  return <Navigate to={`/sbr/reactivos/${id}/editar`} replace />
}

export default function Reactivos() {
  return (
    <Routes>
      <Route index element={<Navigate to="/sbr/reactivos" replace />} />
      <Route path="nuevo" element={<Navigate to="/sbr/reactivos/nuevo" replace />} />
      <Route path=":id" element={<Detalle />} />
      <Route path=":id/editar" element={<AEdicionNueva />} />
    </Routes>
  )
}
