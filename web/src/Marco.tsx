import { useEffect, useRef, useState } from 'react'
import { Link, Outlet } from 'react-router-dom'
import { useAuth } from './auth'
import css from './index.css?inline'
import { nombreRol } from './roles'
import { TEMAS, useTema } from './tema'

/** Aviso de privacidad de la Secretaría. Se puede cambiar al compilar con VITE_AVISO_PRIVACIDAD_URL. */
const URL_AVISO_PRIVACIDAD =
  (import.meta.env.VITE_AVISO_PRIVACIDAD_URL as string | undefined)?.trim() ||
  'https://www.seg.guanajuato.gob.mx/SitePages/Aviso_privacidad.aspx'

const ANIO = new Date().getFullYear()

function IconoUsuario() {
  return (
    <svg viewBox="0 0 24 24" width="28" height="28" aria-hidden="true" focusable="false">
      <circle cx="12" cy="7.5" r="4.5" fill="currentColor" />
      <path d="M3 21c0-4.6 4-7.5 9-7.5s9 2.9 9 7.5v.5H3z" fill="currentColor" />
    </svg>
  )
}

/** Icono de persona con menú: datos de la sesión, tema (claro, oscuro o sistema), cambio de contraseña y salida. */
function MenuUsuario() {
  const { sesion, cerrarSesion } = useAuth()
  const { tema, cambiarTema } = useTema()
  const [abierto, setAbierto] = useState(false)
  const contenedor = useRef<HTMLDivElement>(null)
  const boton = useRef<HTMLButtonElement>(null)

  useEffect(() => {
    if (!abierto) return
    const fuera = (e: MouseEvent) => {
      if (!contenedor.current?.contains(e.target as Node)) setAbierto(false)
    }
    const tecla = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setAbierto(false)
        boton.current?.focus()
      }
    }
    document.addEventListener('mousedown', fuera)
    document.addEventListener('keydown', tecla)
    return () => {
      document.removeEventListener('mousedown', fuera)
      document.removeEventListener('keydown', tecla)
    }
  }, [abierto])

  const etiqueta = sesion ? `Menú de ${sesion.nombreUsuario}` : 'Menú: tema de la pantalla'

  return (
    <div className="menu-usuario" ref={contenedor}>
      <button
        ref={boton}
        type="button"
        className="boton-icono"
        aria-label={etiqueta}
        aria-haspopup="true"
        aria-expanded={abierto}
        onClick={() => setAbierto(!abierto)}
      >
        <IconoUsuario />
      </button>

      {abierto && (
        <div className="menu-panel" role="group" aria-label={etiqueta}>
          {sesion && (
            <div className="menu-quien">
              <strong>{sesion.nombreUsuario}</strong>
              <span>{nombreRol[sesion.rol]}</span>
            </div>
          )}

          <fieldset className="segmentos">
            <legend>Tema</legend>
            {TEMAS.map((t) => (
              <label key={t.valor}>
                <input type="radio" name="tema" value={t.valor} checked={tema === t.valor} onChange={() => cambiarTema(t.valor)} />
                <span>{t.texto}</span>
              </label>
            ))}
          </fieldset>

          {sesion && (
            <div className="menu-acciones">
              <Link to="/cambiar-password" onClick={() => setAbierto(false)}>Cambiar contraseña</Link>
              <button type="button" onClick={() => { setAbierto(false); cerrarSesion() }}>Cerrar sesión</button>
            </div>
          )}
        </div>
      )}
    </div>
  )
}

function Encabezado() {
  return (
    <header className="encabezado-sitio">
      <Link to="/" className="logo" aria-label="Secretaría de Educación de Guanajuato: ir al inicio">
        <img src="/logo-educacion.png" alt="Educación, Secretaría de Educación de Guanajuato" width={208} height={66} />
      </Link>
      <p className="titulo-sitio">Información <strong>Educativa de Guanajuato</strong></p>
      <MenuUsuario />
    </header>
  )
}

function Pie() {
  return (
    <footer className="pie-sitio">
      <p>© {ANIO} Secretaría de Educación de Guanajuato, Derechos Reservados.</p>
      <p>
        <a href={URL_AVISO_PRIVACIDAD} target="_blank" rel="noopener noreferrer">Aviso de Privacidad.</a>
      </p>
    </footer>
  )
}

/**
 * Marco de todas las pantallas: encabezado y pie de la Secretaría, con el contenido en medio.
 * index.css va en un <style> que se monta y desmonta con el marco: así no se aplica a las pantallas /sbr del diseño nuevo.
 */
export default function Marco() {
  return (
    <div className="pagina">
      <style>{css}</style>
      <Encabezado />
      <div className="cuerpo">
        <Outlet />
      </div>
      <Pie />
    </div>
  )
}
