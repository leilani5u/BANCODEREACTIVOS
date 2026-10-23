import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '../api'
import { useAuth } from '../auth'
import { nombreRol } from '../roles'
import { PASOS_GUIA } from './pasos'

/** Valor "Interfaz:GuiaActiva" de appsettings.json de la API. Si no se puede consultar, la guía no se muestra. */
function useGuiaActiva(): boolean {
  const [activa, setActiva] = useState(false)
  useEffect(() => {
    let vigente = true
    api
      .get<{ guiaActiva: boolean }>('/api/configuracion')
      .then((c) => vigente && setActiva(c.guiaActiva === true))
      .catch(() => vigente && setActiva(false))
    return () => {
      vigente = false
    }
  }, [])
  return activa
}

const clave = (usuarioId: number) => `sbr:guia-vista:${usuarioId}`

function yaVista(usuarioId: number): boolean {
  try {
    return localStorage.getItem(clave(usuarioId)) === '1'
  } catch {
    return true   // sin almacenamiento no se abre sola en cada visita
  }
}

function marcarVista(usuarioId: number) {
  try {
    localStorage.setItem(clave(usuarioId), '1')
  } catch {
    /* sin almacenamiento: la guía sigue disponible con el botón */
  }
}

/** Guía paso a paso del rol de la sesión. Se prende o apaga con Interfaz:GuiaActiva en appsettings.json. */
export default function Guia() {
  const { sesion } = useAuth()
  const activa = useGuiaActiva()
  const navegar = useNavigate()
  const [abierta, setAbierta] = useState(false)
  const [paso, setPaso] = useState(0)

  const usuarioId = sesion?.usuarioId
  useEffect(() => {
    if (activa && usuarioId !== undefined && !yaVista(usuarioId)) setAbierta(true)
  }, [activa, usuarioId])

  useEffect(() => {
    if (!abierta) return
    const tecla = (e: KeyboardEvent) => {
      if (e.key === 'Escape') cerrar()
    }
    document.addEventListener('keydown', tecla)
    return () => document.removeEventListener('keydown', tecla)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [abierta, usuarioId])

  if (!activa || !sesion) return null

  const pasos = PASOS_GUIA[sesion.rol] ?? []
  if (pasos.length === 0) return null
  const actual = pasos[Math.min(paso, pasos.length - 1)]
  const ultimo = paso >= pasos.length - 1

  function cerrar() {
    if (usuarioId !== undefined) marcarVista(usuarioId)
    setAbierta(false)
  }

  function abrir() {
    setPaso(0)
    setAbierta(true)
  }

  return (
    <>
      {!abierta && (
        <button type="button" className="guia-boton" onClick={abrir} aria-label="Abrir la guía paso a paso">
          ? Guía
        </button>
      )}

      {abierta && (
        <aside className="guia-panel" role="dialog" aria-label={`Guía del rol ${nombreRol[sesion.rol]}`}>
          <div className="guia-cabecera">
            <span className="suave">Guía · {nombreRol[sesion.rol]}</span>
            <button type="button" className="guia-cerrar" onClick={cerrar} aria-label="Cerrar la guía">×</button>
          </div>

          <p className="suave guia-contador">Paso {paso + 1} de {pasos.length}</p>
          <progress className="guia-progreso" value={paso + 1} max={pasos.length} aria-hidden="true" />

          <h2>{actual.titulo}</h2>
          <p>{actual.texto}</p>

          {actual.ruta && (
            <button type="button" className="secundario" onClick={() => navegar(actual.ruta!)}>
              {actual.accion ?? 'Ir a la pantalla'}
            </button>
          )}

          <div className="acciones">
            <button type="button" className="secundario" disabled={paso === 0} onClick={() => setPaso(paso - 1)}>Anterior</button>
            {ultimo
              ? <button type="button" onClick={cerrar}>Terminar</button>
              : <button type="button" onClick={() => setPaso(paso + 1)}>Siguiente</button>}
          </div>
        </aside>
      )}
    </>
  )
}
