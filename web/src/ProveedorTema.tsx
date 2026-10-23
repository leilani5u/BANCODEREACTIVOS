import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react'
import { aplicarTema, ContextoTema, guardarTema, leerTema, type Tema } from './tema'

export default function ProveedorTema({ children }: { children: ReactNode }) {
  const [tema, setTema] = useState<Tema>(leerTema)

  useEffect(() => {
    aplicarTema(tema)
  }, [tema])

  const cambiarTema = useCallback((nuevo: Tema) => {
    guardarTema(nuevo)
    setTema(nuevo)
  }, [])

  const valor = useMemo(() => ({ tema, cambiarTema }), [tema, cambiarTema])
  return <ContextoTema.Provider value={valor}>{children}</ContextoTema.Provider>
}
