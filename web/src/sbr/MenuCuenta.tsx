import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { api } from '../api'
import type { Rol } from '../roles'
import { nombreRol } from '../roles'

interface Perfil { nombreCompleto: string; correo: string | null }

/** Iniciales para el círculo de la tarjeta: primera letra del nombre y del primer apellido. */
function iniciales(texto: string) {
  const partes = texto.trim().split(/\s+/).filter(Boolean)
  return ((partes[0]?.[0] ?? '') + (partes[1]?.[0] ?? '')).toLocaleUpperCase('es') || '?'
}

/**
 * Botón del icono de usuario del encabezado: abre la tarjeta de la cuenta (institución, nombre, correo y rol,
 * cambiar contraseña y cerrar sesión). Nombre y correo se piden a la API la primera vez que se abre.
 */
export default function MenuCuenta({ rol, roles, usuario, alCerrarSesion }: { rol?: Rol; roles?: readonly Rol[]; usuario?: string; alCerrarSesion?: () => Promise<void> }) {
  const [abierto, setAbierto] = useState(false)
  const [perfil, setPerfil] = useState<Perfil | null>(null)
  const contenedor = useRef<HTMLDivElement>(null)
  const boton = useRef<HTMLButtonElement>(null)
  const navegar = useNavigate()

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

  // Si la consulta falla, la tarjeta se queda con el nombre de usuario de la sesión.
  useEffect(() => {
    if (!abierto || perfil || !usuario) return
    api.get<Perfil>('/api/auth/perfil').then(setPerfil).catch(() => {})
  }, [abierto, perfil, usuario])

  async function salir() {
    setAbierto(false)
    if (alCerrarSesion) await alCerrarSesion()
    navegar('/sbr/login', { replace: true })
  }

  const nombre = perfil?.nombreCompleto || usuario || ''

  return (
    <div className="sbr-cuenta" ref={contenedor}>
      <button aria-label="Cuenta de usuario" aria-haspopup="true" aria-expanded={abierto} className="sbr-hdr-user" type="button"
        ref={boton} onClick={() => setAbierto(!abierto)}>
        <svg aria-hidden="true" fill="currentColor" height="36" viewBox="0 0 24 24" width="36"><path d="M12 12c2.21 0 4-1.79 4-4s-1.79-4-4-4-4 1.79-4 4 1.79 4 4 4zm0 2c-2.67 0-8 1.34-8 4v2h16v-2c0-2.66-5.33-4-8-4z" /></svg>
      </button>

      {abierto && (
        <div className="sbr-cuenta-panel" role="group" aria-label="Menú de la cuenta">
          <div className="sbr-cuenta-inst">Secretaría de Educación de Guanajuato</div>
          {rol && usuario ? (
            <>
              <div className="sbr-cuenta-cuerpo">
                <div className="sbr-cuenta-avatar" aria-hidden="true">{iniciales(nombre)}</div>
                <div className="sbr-cuenta-datos">
                  <strong>{nombre}</strong>
                  {perfil?.correo && <span className="sbr-cuenta-correo">{perfil.correo}</span>}
                  <span>{(roles?.length ? roles : [rol]).map((r) => nombreRol[r]).join(', ')} · {usuario}</span>
                  <Link to="/cambiar-password" onClick={() => setAbierto(false)}>Cambiar contraseña</Link>
                </div>
              </div>
              <button type="button" className="sbr-cuenta-salir" onClick={salir}>Cerrar sesión</button>
            </>
          ) : (
            <p className="sbr-cuenta-vacio">No ha iniciado sesión.</p>
          )}
        </div>
      )}
    </div>
  )
}
