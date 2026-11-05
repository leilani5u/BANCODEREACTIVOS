import { Navigate, Route, Routes } from 'react-router-dom'
import { useAuth } from './auth'
import Diseno from './Diseno'
import Marco from './Marco'
import { menu, type Rol } from './roles'
import CambiarPassword from './pages/CambiarPassword'
import Pendiente from './pages/Pendiente'
import Resultados from './pages/Resultados'
import Utilizados from './pages/Utilizados'
import Administracion from './pages/admin'
import Asignaciones from './pages/asignaciones'
import Examenes from './pages/examenes'
import Juez from './pages/juez'
import Reactivos from './pages/reactivos'
import Reportes from './pages/reportes/Reportes'
import RutasSbr from './sbr/RutasSbr'
import { inicioSbr } from './sbr/inicio'

/** El inicio de cada rol está en el diseño nuevo. */
function InicioRol() {
  const { sesion } = useAuth()
  return sesion ? <Navigate to={inicioSbr[sesion.rol]} replace /> : null
}

function SoloRoles({ roles, children }: { roles: Rol[]; children: React.ReactNode }) {
  const { sesion } = useAuth()
  return sesion && roles.includes(sesion.rol) ? <>{children}</> : <Navigate to="/" replace />
}

export default function App() {
  return (
    <Routes>
      {/* Diseño nuevo (design/static): su propio marco y CSS, sin index.css */}
      <Route path="sbr/*" element={<RutasSbr />} />
      <Route element={<Marco />}>
      {/* El inicio de sesión es el del diseño nuevo; la ruta anterior se conserva por los marcadores guardados. */}
      <Route path="/login" element={<Navigate to="/sbr/login" replace />} />
      <Route path="/cambiar-password" element={<CambiarPassword />} />
      <Route element={<Diseno />}>
        <Route index element={<InicioRol />} />
        <Route
          path="reactivos/*"
          element={<SoloRoles roles={['ADMIN', 'CAPT']}><Reactivos /></SoloRoles>}
        />
        <Route
          path="asignaciones/*"
          element={<SoloRoles roles={['ADMIN']}><Asignaciones /></SoloRoles>}
        />
        <Route
          path="examenes/*"
          element={<SoloRoles roles={['DISEÑADOR', 'ADMIN']}><Examenes /></SoloRoles>}
        />
        <Route
          path="utilizados"
          element={<SoloRoles roles={['DISEÑADOR', 'ADMIN']}><Utilizados /></SoloRoles>}
        />
        <Route
          path="resultados"
          element={<SoloRoles roles={['DISEÑADOR']}><Resultados /></SoloRoles>}
        />
        <Route
          path="bitacora"
          element={<Navigate to="/sbr/bitacora" replace />}
        />
        <Route
          path="reportes"
          element={<SoloRoles roles={['ADMIN', 'DISEÑADOR']}><Reportes /></SoloRoles>}
        />
        <Route
          path="admin/*"
          element={<SoloRoles roles={['ADMIN']}><Administracion /></SoloRoles>}
        />
        <Route
          path="juez/*"
          element={<SoloRoles roles={['JUEZ']}><Juez /></SoloRoles>}
        />
        {menu.filter((o) => !['/reactivos', '/juez', '/asignaciones', '/examenes', '/utilizados', '/resultados', '/bitacora', '/reportes', '/admin'].includes(o.ruta)).map((o) => (
          <Route
            key={o.ruta}
            path={`${o.ruta}/*`}
            element={<SoloRoles roles={o.roles}><Pendiente /></SoloRoles>}
          />
        ))}
        <Route path="*" element={<Navigate to="/" replace />} />
      </Route>
      </Route>
    </Routes>
  )
}
