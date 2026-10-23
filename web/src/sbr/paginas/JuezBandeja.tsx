import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { api } from '../../api'
import type { MiReactivo } from '../../tipos'
import css from '../estilos/JuezBandeja.css?inline'
import { CHIP, CHIP_ASIGNACION, fecha } from '../formato'

/** Pestañas de la bandeja (§3): van en la URL (?estatus=) para que el regreso desde Evaluar conserve la pestaña. */
const PESTANAS = [
  { valor: 'pendientes', texto: 'Pendientes', estatus: 1, accion: 'Evaluar' },
  { valor: 'enProceso', texto: 'En proceso', estatus: 2, accion: 'Continuar' },
  { valor: 'concluidos', texto: 'Concluidos', estatus: 3, accion: 'Ver evaluación' },
] as const

const ACTIVA = { background: 'rgb(36, 0, 138)', color: 'rgb(255, 255, 255)', borderColor: 'rgb(36, 0, 138)' }
const INACTIVA = { background: 'rgb(255, 255, 255)', color: 'rgb(58, 54, 72)' }

/** Pantalla del diseño: design/static/JuezBandeja.html (marcado y estilos sin cambios), con GET /api/juez/reactivos (RF-11). */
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
      <title>Mis reactivos asignados · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '13px', color: 'rgb(94, 90, 110)', fontWeight: '700', letterSpacing: '0.08em', textTransform: 'uppercase' }}>Juez evaluador</p><h2 style={{ margin: '0px', fontSize: '30px', color: 'rgb(36, 0, 138)' }}>Mis reactivos asignados</h2><p style={{ margin: '0px', color: 'rgb(94, 90, 110)', fontSize: '15px' }}>Solo ves los reactivos que te fueron asignados. Una evaluación concluida ya no puede modificarse.</p></div>
<div aria-label="Estatus de asignación" role="tablist" style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>{PESTANAS.map((p) => (
<button key={p.valor} aria-selected={p === pestana} className="sbr-tab" role="tab" style={{ display: 'inline-flex', ...(p === pestana ? ACTIVA : INACTIVA) }} type="button" onClick={() => setParams({ estatus: p.valor }, { replace: true })}><span className="sc-interp">{p.texto}</span>{' '}<span style={{ fontSize: '13px', padding: '2px 8px', borderRadius: '999px', background: 'rgb(236, 233, 244)', color: 'rgb(36, 0, 138)' }}><span className="sc-interp">{cuantas(p.estatus)}</span></span></button>
))}</div>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: '#A01B1B' }}>{error}</p>}
{!filas && !error && <p style={{ margin: '0px', color: 'rgb(94, 90, 110)', fontSize: '15px' }}>Cargando…</p>}
{filas && visibles.length === 0 && <p style={{ margin: '0px', color: 'rgb(94, 90, 110)', fontSize: '15px' }}>No tienes reactivos en esta pestaña.</p>}
<div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(340px, 1fr))', gap: '16px' }}>
{visibles.map((f) => {
  return (
<article key={f.asignacionId} className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '12px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}><strong style={{ fontSize: '18px', color: 'rgb(29, 27, 38)' }}><span className="sc-interp">{f.clave}</span></strong><span style={{ fontSize: '14px', color: 'rgb(94, 90, 110)' }}><span className="sc-interp">{f.area}</span></span></div>
<span className="sbr-chip" style={{ padding: '4px 10px', ...(CHIP_ASIGNACION[f.estatusAsignacionId] ?? CHIP.gris) }}><span className="sc-interp">{f.estatusAsignacion}</span></span></div>
<p style={{ margin: '0px', fontSize: '14px', lineHeight: '1.5', color: 'rgb(58, 54, 72)' }}><span className="sc-interp">{f.extracto ?? 'Contenido no disponible por el momento.'}</span></p>
<div style={{ display: 'flex', gap: '16px', flexWrap: 'wrap', fontSize: '13px', color: 'rgb(94, 90, 110)' }}><span>Asignado: <strong style={{ color: 'rgb(58, 54, 72)' }}><span className="sc-interp">{fecha(f.fechaAsignacion)}</span></strong></span><span>Límite: <strong style={{ fontWeight: '700', color: f.vencida ? 'rgb(160, 27, 27)' : 'rgb(58, 54, 72)' }}><span className="sc-interp">{f.fechaLimite ? fecha(f.fechaLimite) : 'Sin fecha'}</span></strong></span></div>
<div style={{ display: 'flex', justifyContent: 'flex-end', paddingTop: '12px', borderTop: '1px solid rgb(238, 236, 243)' }}><Link className="sbr-btn sbr-btn-p" to={`/sbr/juez/evaluar/${f.asignacionId}`} state={{ estatus: pestana.valor }}><span className="sc-interp">{pestana.accion}</span></Link></div>
</article>
  )
})}
</div>
</main>
    </>
  )
}
