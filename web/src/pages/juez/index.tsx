import { Navigate, Route, Routes, useParams } from 'react-router-dom'

/** La bandeja y la evaluación del juez están en el diseño nuevo (/sbr/juez). */
function AEvaluarNueva() {
  const { id } = useParams()
  return <Navigate to={`/sbr/juez/evaluar/${id}`} replace />
}

export default function Juez() {
  return (
    <Routes>
      <Route index element={<Navigate to="/sbr/juez" replace />} />
      <Route path=":id" element={<AEvaluarNueva />} />
    </Routes>
  )
}
