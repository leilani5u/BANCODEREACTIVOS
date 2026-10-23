import { Navigate, Route, Routes } from 'react-router-dom'
import { useAuth } from '../../auth'
import Detalle from './Detalle'
import Formulario from './Formulario'
import Listado from './Listado'
import Seleccionar from './Seleccionar'

/** Altas, ediciones y selección son del Diseñador; el Administrador solo consulta (RN-09). */
function SoloDiseñador({ children }: { children: React.ReactNode }) {
  const { sesion } = useAuth()
  return sesion?.rol === 'DISEÑADOR' ? <>{children}</> : <Navigate to="/examenes" replace />
}

export default function Examenes() {
  return (
    <Routes>
      <Route index element={<Listado />} />
      <Route path="nueva" element={<SoloDiseñador><Formulario /></SoloDiseñador>} />
      <Route path=":id" element={<Detalle />} />
      <Route path=":id/editar" element={<SoloDiseñador><Formulario /></SoloDiseñador>} />
      <Route path=":id/seleccionar" element={<SoloDiseñador><Seleccionar /></SoloDiseñador>} />
    </Routes>
  )
}
