import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import { api, EVENTO_SESION_EXPIRADA } from './api'
import type { Rol } from './roles'

export interface Sesion {
  usuarioId: number
  nombreUsuario: string
  /** Rol principal: decide la pantalla de inicio. */
  rol: Rol
  /** Todos los roles del usuario, el principal primero (script 029). Los permisos y el menú usan todos. */
  roles: Rol[]
  debeCambiarPassword: boolean
  /** Carta de confidencialidad vigente aún sin aceptar (reunión del 03/12/2026). */
  debeAceptarCarta: boolean
}

interface RespuestaLogin extends Sesion {
  nombre: string
}

interface ContextoAuth {
  /** undefined mientras se consulta /api/auth/yo; null si no hay sesión. */
  sesion: Sesion | null | undefined
  /** Verdadero si se perdió una sesión que estaba abierta (expiró o se cerró en otro lugar): el login lo avisa. */
  sesionExpirada: boolean
  /** De quién era la sesión que expiró: solo esa misma cuenta puede volver a la pantalla donde se quedó. */
  usuarioExpirado: number | null
  iniciarSesion: (usuario: string, password: string) => Promise<void>
  cambiarPassword: (actual: string, nueva: string) => Promise<void>
  /** Registra la aceptación de la carta vigente y libera el resto del sistema. */
  aceptarCarta: (cartaId: number) => Promise<void>
  cerrarSesion: () => Promise<void>
}

const Auth = createContext<ContextoAuth | null>(null)

/** Una respuesta sin `roles` (servidor anterior) se toma como de un solo rol. */
function normalizar<T extends Sesion>(s: T): T {
  return { ...s, roles: s.roles?.length ? s.roles : [s.rol] }
}

export function ProveedorAuth({ children }: { children: ReactNode }) {
  const [sesion, setSesion] = useState<Sesion | null | undefined>(undefined)
  const [sesionExpirada, setSesionExpirada] = useState(false)
  const [usuarioExpirado, setUsuarioExpirado] = useState<number | null>(null)
  const sesionActual = useRef(sesion)

  useEffect(() => {
    sesionActual.current = sesion
  }, [sesion])

  useEffect(() => {
    api
      .get<Sesion>('/api/auth/yo')
      .then((s) => setSesion(normalizar(s)))
      .catch(() => setSesion(null))
  }, [])

  // Una petición con la sesión abierta recibió 401: se vuelve al inicio de sesión (Diseno redirige al quedar sesion = null).
  useEffect(() => {
    const alExpirar = () => {
      if (!sesionActual.current) return          // sin sesión previa no hay nada que avisar
      setUsuarioExpirado(sesionActual.current.usuarioId)
      setSesion(null)
      setSesionExpirada(true)
    }
    window.addEventListener(EVENTO_SESION_EXPIRADA, alExpirar)
    return () => window.removeEventListener(EVENTO_SESION_EXPIRADA, alExpirar)
  }, [])

  const iniciarSesion = useCallback(async (usuario: string, password: string) => {
    const r = await api.post<RespuestaLogin>('/api/auth/login', { usuario, password })
    setSesionExpirada(false)
    setSesion(normalizar(r))
  }, [])

  const cambiarPassword = useCallback(async (actual: string, nueva: string) => {
    const r = await api.post<RespuestaLogin>('/api/auth/cambiar-password', { actual, nueva })
    setSesion(normalizar(r))
  }, [])

  const aceptarCarta = useCallback(async (cartaId: number) => {
    await api.post('/api/auth/carta/aceptar', { cartaId })
    setSesion((s) => (s ? { ...s, debeAceptarCarta: false } : s))
  }, [])

  const cerrarSesion = useCallback(async () => {
    try {
      await api.post('/api/auth/logout')
    } catch {
      /* si ya había expirado, de todos modos se sale */
    } finally {
      // Cierre voluntario: no se recuerda la pantalla; quien entre después empieza en su inicio.
      setUsuarioExpirado(null)
      setSesionExpirada(false)
      setSesion(null)
    }
  }, [])

  const valor = useMemo(
    () => ({ sesion, sesionExpirada, usuarioExpirado, iniciarSesion, cambiarPassword, aceptarCarta, cerrarSesion }),
    [sesion, sesionExpirada, usuarioExpirado, iniciarSesion, cambiarPassword, aceptarCarta, cerrarSesion],
  )
  return <Auth.Provider value={valor}>{children}</Auth.Provider>
}

export function useAuth() {
  const c = useContext(Auth)
  if (!c) throw new Error('useAuth debe usarse dentro de ProveedorAuth')
  return c
}
