import { createContext, useContext } from 'react'

export type Tema = 'claro' | 'oscuro' | 'sistema'

export const TEMAS: { valor: Tema; texto: string }[] = [
  { valor: 'claro', texto: 'Claro' },
  { valor: 'oscuro', texto: 'Oscuro' },
  { valor: 'sistema', texto: 'Sistema' },
]

const CLAVE = 'sbr.tema'

/** Tema guardado en este navegador. El almacenamiento puede no estar disponible (modo privado, bloqueado): se ignora. */
export function leerTema(): Tema {
  try {
    const t = localStorage.getItem(CLAVE)
    if (t === 'claro' || t === 'oscuro') return t
  } catch {
    /* sin almacenamiento */
  }
  return 'sistema'
}

export function guardarTema(tema: Tema) {
  try {
    if (tema === 'sistema') localStorage.removeItem(CLAVE)
    else localStorage.setItem(CLAVE, tema)
  } catch {
    /* sin almacenamiento: el tema vale solo para esta visita */
  }
}

/** "sistema" quita el atributo para que mande prefers-color-scheme; "claro" y "oscuro" lo fuerzan. */
export function aplicarTema(tema: Tema) {
  const raiz = document.documentElement
  if (tema === 'sistema') raiz.removeAttribute('data-tema')
  else raiz.setAttribute('data-tema', tema)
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
