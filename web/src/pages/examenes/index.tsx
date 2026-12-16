import { Navigate, Route, Routes, useParams } from 'react-router-dom'
import { useAuth } from '../../auth'
import Cuadernillo from './Cuadernillo'
import Detalle from './Detalle'
import Formulario from './Formulario'
import Listado from './Listado'

/** Altas, ediciones y selección son del Diseñador; el Administrador solo consulta (RN-09). */
function SoloDiseñador({ children }: { children: React.ReactNode }) {
  const { sesion } = useAuth()
  return sesion?.roles.includes('DISEÑADOR') ? <>{children}</> : <Navigate to="/examenes" replace />
}

export default function Examenes() {
  return (
    <Routes>
      <Route index element={<Listado />} />
      <Route path="nueva" element={<SoloDiseñador><Formulario /></SoloDiseñador>} />
      <Route path=":id" element={<Detalle />} />
      <Route path=":id/cuadernillo" element={<Cuadernillo />} />
      <Route path=":id/editar" element={<SoloDiseñador><Formulario /></SoloDiseñador>} />
      {/* La selección vive en el diseño nuevo, que filtra por la etapa (Ensamble 0 / Ensamble 1). */}
      <Route path=":id/seleccionar" element={<ASeleccionNueva />} />
    </Routes>
  )
}

function ASeleccionNueva() {
  const { id } = useParams()
  return <Navigate to={`/sbr/evaluaciones/${id}/seleccion`} replace />
}
