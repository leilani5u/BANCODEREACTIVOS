import { useAuth } from './auth'
import css from './index.css?inline'
import MarcoSbr from './sbr/MarcoSbr'

/**
 * Marco de las pantallas que aún usan el front anterior (Evaluaciones, Utilizados, Reportes, Administración, detalle
 * de reactivo, cambio de contraseña). Usa el mismo encabezado, menú y pie que el diseño nuevo (MarcoSbr) para que al
 * navegar entre pantallas no cambie la apariencia; index.css se monta solo mientras se muestran estas pantallas.
 */
export default function Marco() {
  const { sesion, cerrarSesion } = useAuth()
  const conMenu = sesion && !sesion.debeCambiarPassword
  return (
    <MarcoSbr
      rol={conMenu ? sesion.rol : undefined}
      roles={conMenu ? sesion.roles : undefined}
      usuario={conMenu ? sesion.nombreUsuario : undefined}
      alCerrarSesion={conMenu ? cerrarSesion : undefined}
      cssAdicional={css}
    />
  )
}
