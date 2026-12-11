import { createContext, useContext } from 'react'

/**
 * El sistema usa solo el tema claro. data-tema="claro" se fija siempre para que no apliquen las reglas oscuras de los
 * CSS (ni las de data-tema="oscuro" ni las de prefers-color-scheme: dark sin atributo).
 */
export type Tema = 'claro'

const CLAVE = 'sbr.tema'

export function leerTema(): Tema {
  return 'claro'
}

/** Borra la preferencia que guardaban versiones anteriores, cuando se podía elegir tema. */
export function guardarTema(_tema: Tema) {
  try {
    localStorage.removeItem(CLAVE)
  } catch {
    /* sin almacenamiento */
  }
}

export function aplicarTema(_tema: Tema) {
  document.documentElement.setAttribute('data-tema', 'claro')
}

interface ContextoTema {
  tema: Tema
  cambiarTema: (tema: Tema) => void
}

export const ContextoTema = createContext<ContextoTema | null>(null)

export function useTema() {
  const c = useContext(ContextoTema)
  if (!c) throw new Error('useTema debe usarse dentro de ProveedorTema')
  return c
}
