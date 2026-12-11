import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { api } from '../../api'
import type { MiRevision } from '../../tipos'
import css from '../estilos/JuezBandeja.css?inline'
import { CHIP, CHIP_REVISION, fecha } from '../formato'

const PESTANAS = [
  { valor: 'pendientes', texto: 'Pendientes', incluye: [1], accion: 'Revisar' },
  { valor: 'concluidas', texto: 'Concluidas', incluye: [2, 3], accion: 'Ver revisión' },
] as const

const ACTIVA = { background: 'var(--sbr-prim)', color: '#FFFFFF', borderColor: 'var(--sbr-acento)' }
const INACTIVA = { background: 'var(--sbr-sup)', color: 'var(--sbr-t2)' }

/**
 * Bandeja del revisor par (cambios del 11/12/2026): los reactivos que el administrador general le asignó para revisar.
 * Nunca son suyos y no se muestra quién los elaboró. Mismo diseño que la bandeja del juez.
 */
export default function RevisionBandeja() {
  const [params, setParams] = useSearchParams()
  const pestana = PESTANAS.find((p) => p.valor === params.get('estatus')) ?? PESTANAS[0]
  const [filas, setFilas] = useState<MiRevision[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<MiRevision[]>('/api/revision-par/mias')
      .then((d) => vigente && setFilas(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la bandeja.'))
    return () => { vigente = false }
  }, [])

  const de = (p: (typeof PESTANAS)[number]) => filas?.filter((f) => (p.incluye as readonly number[]).includes(f.estatusRevisionParId)) ?? []
  const visibles = de(pestana)

  return (
    <>
      <title>Revisión par · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Revisor par</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Reactivos por revisar</h2><p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Revisas reactivos que elaboraron otras personas; nunca los tuyos. Apruébalos o devuélvelos con observaciones: no se editan aquí.</p></div>
<div aria-label="Estatus de la revisión" role="tablist" style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>{PESTANAS.map((p) => (
<button key={p.valor} aria-selected={p === pestana} className="sbr-tab" role="tab" style={{ display: 'inline-flex', ...(p === pestana ? ACTIVA : INACTIVA) }} type="button" onClick={() => setParams({ estatus: p.valor }, { replace: true })}>{p.texto}{' '}<span style={{ fontSize: '13px', padding: '2px 8px', borderRadius: '4px', background: 'var(--sbr-chip)', color: 'var(--sbr-acento)' }}>{de(p).length}</span></button>
))}</div>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</p>}
{!filas && !error && <p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Cargando…</p>}
{filas && visibles.length === 0 && <p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>No tienes reactivos en esta pestaña.</p>}
<div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(340px, 1fr))', gap: '16px' }}>
{visibles.map((f) => (
<article key={f.revisionParId} className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '12px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}><strong style={{ fontSize: '18px', color: 'var(--sbr-texto)' }}>{f.clave}</strong><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>{f.area}</span></div>
<span className="sbr-chip" style={{ padding: '4px 10px', ...(CHIP_REVISION[f.estatusRevisionParId] ?? CHIP.gris) }}>{f.estatus}</span></div>
<p style={{ margin: '0px', fontSize: '14px', lineHeight: '1.5', color: 'var(--sbr-t2)' }}>{f.extracto ?? 'Contenido no disponible por el momento.'}</p>
<div style={{ display: 'flex', gap: '16px', flexWrap: 'wrap', fontSize: '13px', color: 'var(--sbr-suave)' }}><span>Asignado: <strong style={{ color: 'var(--sbr-t2)' }}>{fecha(f.fechaAsignacion)}</strong></span><span>Límite: <strong style={{ fontWeight: '700', color: f.vencida ? 'var(--sbr-err)' : 'var(--sbr-t2)' }}>{f.fechaLimite ? fecha(f.fechaLimite) : 'Sin fecha'}</strong></span></div>
<div style={{ display: 'flex', justifyContent: 'flex-end', paddingTop: '12px', borderTop: '1px solid var(--sbr-borde-s)' }}><Link className="sbr-btn sbr-btn-p" to={`/sbr/revision/${f.revisionParId}`} state={{ estatus: pestana.valor }}>{pestana.accion}</Link></div>
</article>
))}
</div>
</main>
    </>
  )
}
