import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { api } from '../../api'
import type { MiReactivo } from '../../tipos'
import css from '../estilos/JuezBandeja.css?inline'
import { CHIP, CHIP_ASIGNACION, fecha } from '../formato'

/** Pestañas de la bandeja (§3): van en la URL (?estatus=) para que el regreso desde Evaluar conserve la pestaña. */
const PESTANAS = [
  { valor: 'pendientes', texto: 'Pendientes', estatus: 1, accion: 'Valorar' },
  { valor: 'enProceso', texto: 'En proceso', estatus: 2, accion: 'Continuar' },
  { valor: 'concluidos', texto: 'Concluidos', estatus: 3, accion: 'Ver valoración' },
] as const

const ACTIVA = { background: 'var(--sbr-prim)', color: '#FFFFFF', borderColor: 'var(--sbr-acento)' }
const INACTIVA = { background: 'var(--sbr-sup)', color: 'var(--sbr-t2)' }

/** Pantalla del diseño: design/static/JuezBandeja.html, con GET /api/juez/reactivos (RF-11). Para el juez los reactivos se llaman «instrumentos» (11/12/2026). */
export default function JuezBandeja() {
  const [params, setParams] = useSearchParams()
  const pestana = PESTANAS.find((p) => p.valor === params.get('estatus')) ?? PESTANAS[0]
  const [filas, setFilas] = useState<MiReactivo[] | null>(null)
  const [error, setError] = useState('')

  // Se piden todas una vez: los contadores de las tres pestañas salen de la misma lista.
  useEffect(() => {
    let vigente = true
    api.get<MiReactivo[]>('/api/juez/reactivos')
      .then((d) => vigente && setFilas(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la bandeja.'))
    return () => { vigente = false }
  }, [])

  const cuantas = (estatus: number) => filas?.filter((f) => f.estatusAsignacionId === estatus).length ?? 0
  const visibles = filas?.filter((f) => f.estatusAsignacionId === pestana.estatus) ?? []

  return (
    <>
      <title>Mis instrumentos asignados · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Juez evaluador</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Mis instrumentos asignados</h2><p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Solo ves los instrumentos que te fueron asignados. Puedes editarlos completos mientras tu valoración esté pendiente; una valoración concluida ya no puede modificarse.</p></div>
<div aria-label="Estatus de asignación" role="tablist" style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>{PESTANAS.map((p) => (
<button key={p.valor} aria-selected={p === pestana} className="sbr-tab" role="tab" style={{ display: 'inline-flex', ...(p === pestana ? ACTIVA : INACTIVA) }} type="button" onClick={() => setParams({ estatus: p.valor }, { replace: true })}><span className="sc-interp">{p.texto}</span>{' '}<span style={{ fontSize: '13px', padding: '2px 8px', borderRadius: '4px', background: 'var(--sbr-chip)', color: 'var(--sbr-acento)' }}><span className="sc-interp">{cuantas(p.estatus)}</span></span></button>
))}</div>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</p>}
{!filas && !error && <p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Cargando…</p>}
{filas && visibles.length === 0 && <p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>No tienes instrumentos en esta pestaña.</p>}
<div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(340px, 1fr))', gap: '16px' }}>
{visibles.map((f) => {
  return (
<article key={f.asignacionId} className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '12px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}><strong style={{ fontSize: '18px', color: 'var(--sbr-texto)' }}><span className="sc-interp">{f.clave}</span></strong><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}><span className="sc-interp">{f.area}</span></span></div>
<span className="sbr-chip" style={{ padding: '4px 10px', ...(CHIP_ASIGNACION[f.estatusAsignacionId] ?? CHIP.gris) }}><span className="sc-interp">{f.estatusAsignacion}</span></span></div>
<p style={{ margin: '0px', fontSize: '14px', lineHeight: '1.5', color: 'var(--sbr-t2)' }}><span className="sc-interp">{f.extracto ?? 'Contenido no disponible por el momento.'}</span></p>
<div style={{ display: 'flex', gap: '16px', flexWrap: 'wrap', fontSize: '13px', color: 'var(--sbr-suave)' }}><span>Asignado: <strong style={{ color: 'var(--sbr-t2)' }}><span className="sc-interp">{fecha(f.fechaAsignacion)}</span></strong></span><span>Límite: <strong style={{ fontWeight: '700', color: f.vencida ? 'var(--sbr-err)' : 'var(--sbr-t2)' }}><span className="sc-interp">{f.fechaLimite ? fecha(f.fechaLimite) : 'Sin fecha'}</span></strong></span></div>
<div style={{ display: 'flex', justifyContent: 'flex-end', paddingTop: '12px', borderTop: '1px solid var(--sbr-borde-s)' }}><Link className="sbr-btn sbr-btn-p" to={`/sbr/juez/evaluar/${f.asignacionId}`} state={{ estatus: pestana.valor }}><span className="sc-interp">{pestana.accion}</span></Link></div>
</article>
  )
})}
</div>
</main>
    </>
  )
}
