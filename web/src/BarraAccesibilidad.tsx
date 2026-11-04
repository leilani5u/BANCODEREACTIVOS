import { useEffect, useState } from 'react'

const CLAVE = 'sbr.zoom'
const PASOS = [0.9, 1, 1.15, 1.3]

function leer() {
  try { return Math.min(Math.max(Number(localStorage.getItem(CLAVE)) || 1, PASOS[0]), PASOS[PASOS.length - 1]) } catch { return 1 }
}

/**
 * Barra de accesibilidad de los lineamientos SEG 2024 (diap. 21): aumentar, disminuir y restablecer el tamaño del texto,
 * y recargar la pantalla. El control de sonido de los lineamientos no aplica: el sistema no reproduce audio.
 */
export default function BarraAccesibilidad() {
  const [zoom, setZoom] = useState(leer)

  useEffect(() => {
    document.documentElement.style.setProperty('zoom', String(zoom))
    try { localStorage.setItem(CLAVE, String(zoom)) } catch { /* sin almacenamiento: no se recuerda */ }
    return () => { document.documentElement.style.removeProperty('zoom') }
  }, [zoom])

  const i = PASOS.indexOf(zoom) < 0 ? 1 : PASOS.indexOf(zoom)
  return (
    <div className="barra-acc" role="group" aria-label="Opciones de accesibilidad">
      <style>{`
.barra-acc{background:#004B87;color:#fff;display:flex;justify-content:flex-end;align-items:center;gap:8px;padding:4px 40px;font-size:13px}
.barra-acc button{display:inline-flex;align-items:center;gap:6px;min-height:28px;min-width:32px;padding:0 8px;border:1px solid #fff;border-radius:4px;background:transparent;color:#fff;font:inherit;font-weight:700;cursor:pointer}
.barra-acc button:hover:not(:disabled){background:#fff;color:#004B87}
.barra-acc button:disabled{opacity:.5;cursor:not-allowed}
.barra-acc button:focus-visible{outline:3px solid #69B3E7;outline-offset:2px}
@media (max-width:720px){.barra-acc{padding:4px 8px;gap:6px}.barra-acc>span{display:none}.barra-acc button{min-height:36px;min-width:40px}}`}</style>
      <span>Tamaño del texto</span>
      <button type="button" aria-label="Disminuir tamaño del texto" disabled={i === 0} onClick={() => setZoom(PASOS[i - 1])}>A−</button>
      <button type="button" aria-label="Tamaño de texto normal" onClick={() => setZoom(1)}>A</button>
      <button type="button" aria-label="Aumentar tamaño del texto" disabled={i === PASOS.length - 1} onClick={() => setZoom(PASOS[i + 1])}>A+</button>
      <button type="button" onClick={() => window.location.reload()}>
        <svg aria-hidden="true" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 12a9 9 0 1 1-2.6-6.4L21 8" /><path d="M21 3v5h-5" /></svg>
        Recargar
      </button>
    </div>
  )
}
