import { Navigate } from 'react-router-dom'

/** Enviar a jueces y el seguimiento están en el diseño nuevo (/sbr/asignaciones). */
export default function Asignaciones() {
  return <Navigate to="/sbr/asignaciones" replace />
}
