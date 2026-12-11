import { Navigate, Route, Routes } from 'react-router-dom'
import MarcoSbr, { MarcoConSesion } from './MarcoSbr'
import Asignaciones from './paginas/Asignaciones'
import Bitacora from './paginas/Bitacora'
import Carta from './paginas/Carta'
import { Mantenimiento, NoEncontrado } from './paginas/Estado'
import Inicio from './paginas/Inicio'
import JuezBandeja from './paginas/JuezBandeja'
import JuezEvaluar from './paginas/JuezEvaluar'
import Login from './paginas/Login'
import ReactivoFormulario from './paginas/ReactivoFormulario'
import Reactivos from './paginas/Reactivos'
import RevisionBandeja from './paginas/RevisionBandeja'
import RevisionPar from './paginas/RevisionPar'
import RevisionParAdmin from './paginas/RevisionParAdmin'
import Seleccion from './paginas/Seleccion'

/**
 * Pantallas del diseño nuevo bajo /sbr. Las conectadas a la API toman usuario y rol de la sesión; las demás
 * siguen con los datos de ejemplo y el usuario y rol de design/static.
 */
export default function RutasSbr() {
  return (
    <Routes>
      {/* Conectadas a la API */}
      <Route element={<MarcoConSesion roles={['ADMIN', 'CAPT', 'ELAB']} />}>
        <Route path="reactivos" element={<Reactivos />} />
        <Route path="reactivos/nuevo" element={<ReactivoFormulario />} />
        <Route path="reactivos/:id/editar" element={<ReactivoFormulario />} />
      </Route>
      <Route element={<MarcoConSesion roles={['ADMIN']} />}>
        <Route index element={<Inicio />} />
        <Route path="asignaciones" element={<Asignaciones />} />
        <Route path="asignaciones/revision-par" element={<RevisionParAdmin />} />
        <Route path="bitacora" element={<Bitacora />} />
      </Route>
      {/* Revisión par: CAPT (tiene las dos funciones) y REVPAR */}
      <Route element={<MarcoConSesion roles={['CAPT', 'REVPAR']} />}>
        <Route path="revision" element={<RevisionBandeja />} />
        <Route path="revision/:id" element={<RevisionPar />} />
      </Route>
      <Route element={<MarcoConSesion roles={['JUEZ']} />}>
        <Route path="juez" element={<JuezBandeja />} />
        <Route path="juez/evaluar/:id" element={<JuezEvaluar />} />
        <Route path="juez/evaluar/:id/instrumento" element={<ReactivoFormulario juez />} />
      </Route>
      <Route element={<MarcoConSesion roles={['DISEÑADOR']} />}>
        <Route path="evaluaciones/:id/seleccion" element={<Seleccion />} />
      </Route>
      {/* La selección es de una evaluación concreta: sin id se elige primero en el listado. */}
      <Route path="evaluaciones/seleccion" element={<Navigate to="/examenes" replace />} />
      {/* Aún con datos de ejemplo */}
      <Route element={<MarcoSbr />}>
        <Route path="login" element={<Login />} />
        <Route path="carta" element={<Carta />} />
        {/* Pantallas de estado (lineamientos SEG): mantenimiento y error 404 para rutas inexistentes */}
        <Route path="mantenimiento" element={<Mantenimiento />} />
        <Route path="*" element={<NoEncontrado />} />
      </Route>
    </Routes>
  )
}
