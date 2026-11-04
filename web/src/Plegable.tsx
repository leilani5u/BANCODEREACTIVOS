import { useId, useState, type ReactNode } from 'react'

/** En móvil, oculta los filtros detrás del botón "Filtros"; en escritorio no cambia nada. Se pliega al enviar el formulario. */
export default function Plegable({ children }: { children: ReactNode }) {
  const [abierto, setAbierto] = useState(false)
  const id = useId()
  return (
    <div className={`plegable${abierto ? ' abierto' : ''}`} onSubmit={() => setAbierto(false)}>
      <button type="button" className="secundario boton-filtros" aria-expanded={abierto} aria-controls={id} onClick={() => setAbierto(!abierto)}>
        <svg aria-hidden="true" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M3 5h18l-7 8v6l-4-2v-4z" /></svg>
        {abierto ? 'Ocultar filtros' : 'Filtros'}
      </button>
      <div id={id} className="plegable-cuerpo">{children}</div>
    </div>
  )
}
