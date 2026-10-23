import { Route, Routes } from 'react-router-dom'
import Bandeja from './Bandeja'
import Evaluar from './Evaluar'

export default function Juez() {
  return (
    <Routes>
      <Route index element={<Bandeja />} />
      <Route path=":id" element={<Evaluar />} />
    </Routes>
  )
}
