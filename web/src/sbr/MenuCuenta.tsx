import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import type { Rol } from '../roles'
import { nombreRol } from '../roles'
import { TEMAS, useTema } from '../tema'

/** Botón del icono de usuario del encabezado: abre el menú de la cuenta (nombre y rol, cambiar contraseña y cerrar sesión). */
export default function MenuCuenta({ rol, usuario, alCerrarSesion }: { rol?: Rol; usuario?: string; alCerrarSesion?: () => Promise<void> }) {
  const [abierto, setAbierto] = useState(false)
  const contenedor = useRef<HTMLDivElement>(null)
  const boton = useRef<HTMLButtonElement>(null)
  const navegar = useNavigate()
  const { tema, cambiarTema } = useTema()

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

  async function salir() {
    setAbierto(false)
    if (alCerrarSesion) await alCerrarSesion()
    navegar('/sbr/login', { replace: true })
  }

  return (
    <div className="sbr-cuenta" ref={contenedor}>
      <button aria-label="Cuenta de usuario" aria-haspopup="true" aria-expanded={abierto} className="sbr-hdr-user" type="button"
        ref={boton} onClick={() => setAbierto(!abierto)}>
        <svg aria-hidden="true" fill="#3A4DB8" height="36" viewBox="0 0 24 24" width="36"><path d="M12 12c2.21 0 4-1.79 4-4s-1.79-4-4-4-4 1.79-4 4 1.79 4 4 4zm0 2c-2.67 0-8 1.34-8 4v2h16v-2c0-2.66-5.33-4-8-4z" /></svg>
      </button>

      {abierto && (
        <div className="sbr-cuenta-panel" role="group" aria-label="Menú de la cuenta">
          <fieldset className="sbr-cuenta-tema">
            <legend>Tema</legend>
            {TEMAS.map((t) => (
              <label key={t.valor}>
                <input type="radio" name="sbr-tema" value={t.valor} checked={tema === t.valor} onChange={() => cambiarTema(t.valor)} />
                {t.texto}
              </label>
            ))}
          </fieldset>
          {rol && usuario ? (
            <>
              <div className="sbr-cuenta-quien"><strong>{usuario}</strong><span>{nombreRol[rol]}</span></div>
              <Link to="/cambiar-password" onClick={() => setAbierto(false)}>Cambiar contraseña</Link>
              <button type="button" className="sbr-linkbtn" onClick={salir}>Cerrar sesión</button>
            </>
          ) : (
            <p className="sbr-cuenta-vacio">No ha iniciado sesión.</p>
          )}
        </div>
      )}
    </div>
  )
}
