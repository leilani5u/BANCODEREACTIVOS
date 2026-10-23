import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import { api, EVENTO_SESION_EXPIRADA } from './api'
import type { Rol } from './roles'

export interface Sesion {
  usuarioId: number
  nombreUsuario: string
  rol: Rol
  debeCambiarPassword: boolean
}

interface RespuestaLogin extends Sesion {
  nombre: string
}

interface ContextoAuth {
  /** undefined mientras se consulta /api/auth/yo; null si no hay sesión. */
  sesion: Sesion | null | undefined
  /** Verdadero si se perdió una sesión que estaba abierta (expiró o se cerró en otro lugar): el login lo avisa. */
  sesionExpirada: boolean
  iniciarSesion: (usuario: string, password: string) => Promise<void>
  cambiarPassword: (actual: string, nueva: string) => Promise<void>
  cerrarSesion: () => Promise<void>
}

const Auth = createContext<ContextoAuth | null>(null)

export function ProveedorAuth({ children }: { children: ReactNode }) {
  const [sesion, setSesion] = useState<Sesion | null | undefined>(undefined)
  const [sesionExpirada, setSesionExpirada] = useState(false)
  const sesionActual = useRef(sesion)

  useEffect(() => {
    sesionActual.current = sesion
  }, [sesion])

  useEffect(() => {
    api
      .get<Sesion>('/api/auth/yo')
      .then(setSesion)
      .catch(() => setSesion(null))
  }, [])

  // Una petición con la sesión abierta recibió 401: se vuelve al inicio de sesión (Diseno redirige al quedar sesion = null).
  useEffect(() => {
    const alExpirar = () => {
      if (!sesionActual.current) return          // sin sesión previa no hay nada que avisar
      setSesion(null)
      setSesionExpirada(true)
    }
    window.addEventListener(EVENTO_SESION_EXPIRADA, alExpirar)
    return () => window.removeEventListener(EVENTO_SESION_EXPIRADA, alExpirar)
  }, [])

  const iniciarSesion = useCallback(async (usuario: string, password: string) => {
    const r = await api.post<RespuestaLogin>('/api/auth/login', { usuario, password })
    setSesionExpirada(false)
    setSesion(r)
  }, [])

  const cambiarPassword = useCallback(async (actual: string, nueva: string) => {
    const r = await api.post<RespuestaLogin>('/api/auth/cambiar-password', { actual, nueva })
    setSesion(r)
  }, [])

  const cerrarSesion = useCallback(async () => {
    try {
      await api.post('/api/auth/logout')
    } catch {
      /* si ya había expirado, de todos modos se sale */
    } finally {
      setSesionExpirada(false)
      setSesion(null)
    }
  }, [])

  const valor = useMemo(
    () => ({ sesion, sesionExpirada, iniciarSesion, cambiarPassword, cerrarSesion }),
    [sesion, sesionExpirada, iniciarSesion, cambiarPassword, cerrarSesion],
  )
  return <Auth.Provider value={valor}>{children}</Auth.Provider>
}

export function useAuth() {
  const c = useContext(Auth)
  if (!c) throw new Error('useAuth debe usarse dentro de ProveedorAuth')
  return c
}
