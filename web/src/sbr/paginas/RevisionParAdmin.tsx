import { useEffect, useMemo, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { ESTATUS_REVISION, type Pagina, type ReactivoResumen, type ResumenAsignacionRevision, type RevisionResumen, type RevisorPar } from '../../tipos'
import css from '../estilos/Asignar.css?inline'
import { CHIP, CHIP_ESTATUS, CHIP_REVISION, fecha, hoyIso, num } from '../formato'

const TAMANO = 20
const MAX_REACTIVOS = 200
const ROJO = 'var(--sbr-err)'
const TITULO = { margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }

const MensajeError = ({ m }: { m?: string[] }) => m?.length ? <span role="alert" style={{ fontWeight: 400, color: ROJO, fontSize: '12px' }}>{m.join(' ')}</span> : null
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

const ESTATUS_FILTRO = [
  { id: ESTATUS_REVISION.ASIGNADA, nombre: 'Asignada' },
  { id: ESTATUS_REVISION.APROBADA, nombre: 'Aprobada' },
  { id: ESTATUS_REVISION.DEVUELTA, nombre: 'Devuelta con observaciones' },
  { id: ESTATUS_REVISION.CANCELADA, nombre: 'Cancelada' },
]

/** Pestañas de Asignaciones: jueceo y revisión par comparten la opción del menú. */
export function PestanasAsignaciones({ activa }: { activa: 'jueceo' | 'revision' }) {
  const estilo = (on: boolean) => on
    ? { background: 'var(--sbr-prim)', color: '#FFFFFF', borderColor: 'var(--sbr-acento)' }
    : { background: 'var(--sbr-sup)', color: 'var(--sbr-t2)' }
  return (
<nav aria-label="Tipo de asignación" style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
<Link className="sbr-tab" style={{ display: 'inline-flex', ...estilo(activa === 'revision') }} to="/sbr/asignaciones/revision-par" aria-current={activa === 'revision' ? 'page' : undefined}>Revisión par</Link>
<Link className="sbr-tab" style={{ display: 'inline-flex', ...estilo(activa === 'jueceo') }} to="/sbr/asignaciones" aria-current={activa === 'jueceo' ? 'page' : undefined}>Jueceo</Link>
</nav>
  )
}

/**
 * Revisión par para el administrador general (cambios del 11/12/2026): envía reactivos Registrados a un revisor par y
 * da seguimiento. El sistema impide asignar a un revisor sus propios reactivos. Recibe la selección del listado en
 * `location.state.reactivos` como pares [reactivoId, clave].
 */
export default function RevisionParAdmin() {
  const { state } = useLocation() as { state: { reactivos?: [number, string][] } | null }
  const [seleccion, setSeleccion] = useState<[number, string][]>(() => state?.reactivos ?? [])
  const [resumenes, setResumenes] = useState<Map<number, ReactivoResumen>>(new Map())
  const [revisores, setRevisores] = useState<RevisorPar[]>([])
  const [buscar, setBuscar] = useState('')
  const [revisorId, setRevisorId] = useState<number | null>(null)
  const [fechaLimite, setFechaLimite] = useState('')

  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [resultado, setResultado] = useState<ResumenAsignacionRevision | null>(null)
  const [recarga, setRecarga] = useState(0)

  const [estatusId, setEstatusId] = useState('')
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<RevisionResumen> | null>(null)
  const [errorSeg, setErrorSeg] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<RevisorPar[]>('/api/revision-par/revisores')
      .then((r) => vigente && setRevisores(r))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la lista de revisores.'))
    return () => { vigente = false }
  }, [recarga])

  useEffect(() => {
    if (seleccion.length === 0) return
    let vigente = true
    Promise.all(seleccion.map(([id, clave]) =>
      api.get<Pagina<ReactivoResumen>>(`/api/reactivos?clave=${encodeURIComponent(clave)}&tamano=100`)
        .then((p) => p.items.find((r) => r.reactivoId === id))
        .catch(() => undefined)))
      .then((rs) => vigente && setResumenes(new Map(rs.filter((r): r is ReactivoResumen => !!r).map((r) => [r.reactivoId, r]))))
    return () => { vigente = false }
  }, [seleccion])

  useEffect(() => {
    let vigente = true
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (estatusId) q.set('estatusId', estatusId)
    api.get<Pagina<RevisionResumen>>(`/api/revision-par/asignaciones?${q}`)
      .then((d) => { if (vigente) { setDatos(d); setErrorSeg('') } })
      .catch((e) => vigente && setErrorSeg(e instanceof Error ? e.message : 'No se pudo cargar el seguimiento.'))
    return () => { vigente = false }
  }, [estatusId, pagina, recarga])

  const visibles = useMemo(() => {
    const t = buscar.trim().toLocaleLowerCase('es')
    return t ? revisores.filter((r) => r.nombre.toLocaleLowerCase('es').includes(t)) : revisores
  }, [revisores, buscar])

  async function confirmar() {
    setError('')
    setResultado(null)
    const locales: Record<string, string[]> = {}
    if (seleccion.length === 0) locales.reactivoIds = ['Agregue al menos un reactivo desde el listado.']
    if (seleccion.length > MAX_REACTIVOS) locales.reactivoIds = [`Se admiten hasta ${MAX_REACTIVOS} reactivos por envío.`]
    if (revisorId === null) locales.revisorId = ['Elija el revisor par.']
    if (fechaLimite && fechaLimite < hoyIso()) locales.fechaLimite = ['La fecha no puede ser anterior a hoy.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    setEnviando(true)
    try {
      const r = await api.post<ResumenAsignacionRevision>('/api/revision-par/asignaciones', {
        reactivoIds: seleccion.map(([id]) => id), revisorId, fechaLimite: fechaLimite || null,
      })
      setResultado(r)
      const fallidos = new Set(r.resultados.filter((x) => !x.exito).map((x) => x.reactivoId))
      setSeleccion((s) => s.filter(([id]) => fallidos.has(id)))
      if (fallidos.size === 0) setRevisorId(null)
      setRecarga((n) => n + 1)
    } catch (err) {
      if (err instanceof ApiError) { setError(err.message); setErrores(err.errores ?? {}) }
      else setError('No se pudo enviar a revisión par.')
    } finally {
      setEnviando(false)
    }
  }

  async function cancelar(r: RevisionResumen) {
    if (!window.confirm(`¿Cancelar la revisión par de ${r.clave} con ${r.revisor}?`)) return
    setErrorSeg('')
    try {
      await api.post(`/api/revision-par/asignaciones/${r.revisionParId}/cancelar`)
      setRecarga((n) => n + 1)
    } catch (e) {
      setErrorSeg(e instanceof Error ? e.message : 'No se pudo cancelar la revisión.')
    }
  }

  const claveDe = (id: number) => seleccion.find(([x]) => x === id)?.[1] ?? `#${id}`
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const desde = datos && datos.total > 0 ? (pagina - 1) * datos.tamano + 1 : 0
  const hasta = datos ? desde + datos.items.length - (datos.items.length ? 1 : 0) : 0

  return (
    <>
      <title>Revisión par · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to="/sbr">Inicio</Link> / Asignaciones / Revisión par</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Enviar reactivos a revisión par</h2></div>
<PestanasAsignaciones activa="revision" />
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={TITULO}>1. Reactivos a revisar</h3><Link to="/sbr/reactivos" state={{ reactivos: seleccion, destino: 'revision' }} style={{ fontSize: '14px', fontWeight: '700' }}>Agregar desde el listado</Link></div>
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
{seleccion.map(([id, clave]) => {
  const r = resumenes.get(id)
  return (
<div key={id} style={{ display: 'flex', alignItems: 'center', gap: '12px', padding: '12px 14px', border: '1px solid var(--sbr-borde)', borderRadius: '4px', flexWrap: 'wrap' }}><strong style={{ minWidth: '90px' }}>{clave}</strong><span style={{ color: 'var(--sbr-suave)', fontSize: '14px', flex: '1 1 0%' }}>{r ? `${r.area} · elaboró ${r.registro}` : 'Cargando…'}</span>{r && <span className="sbr-chip" style={CHIP_ESTATUS[r.estatusId]}>{r.estatus}</span>}<button aria-label={`Quitar ${clave}`} className="sbr-btn sbr-btn-d sbr-ico-borrar" style={{ minHeight: '40px' }} type="button" onClick={() => setSeleccion((s) => s.filter(([x]) => x !== id))}>Quitar</button></div>
  )
})}
{seleccion.length === 0 && <span style={{ color: 'var(--sbr-suave)', fontSize: '14px' }}>No hay reactivos seleccionados. Elige reactivos «Registrados» en el listado.</span>}
<MensajeError m={errores.reactivoIds} />
</div>
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={TITULO}>2. Revisor par</h3>
<label className="sbr-fld" style={{ flex: '0 1 280px' }}><span style={{ position: 'absolute', left: '-9999px' }}>Buscar revisor</span><input placeholder="Buscar revisor por nombre" type="search" value={buscar} onChange={(e) => setBuscar(e.target.value)} /></label></div>
<div role="radiogroup" aria-label="Revisor par" style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '10px' }}>
{visibles.map((r) => (
<label key={r.usuarioId} className="sbr-judge"><input style={{ width: '20px', height: '20px', accentColor: '#004B87' }} type="radio" name="revisor" checked={revisorId === r.usuarioId} onChange={() => setRevisorId(r.usuarioId)} />
<div style={{ display: 'flex', flexDirection: 'column', gap: '2px', minWidth: '0px' }}><strong style={{ fontSize: '15px' }}>{r.nombre}</strong><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>{plural(r.pendientes, 'revisión pendiente', 'revisiones pendientes')}</span></div>
</label>
))}
</div>
{revisores.length === 0 && <span style={{ color: 'var(--sbr-suave)', fontSize: '14px' }}>No hay usuarios con la función de revisor par. Asígnela en Administración › Usuarios.</span>}
<MensajeError m={errores.revisorId} />
<p style={{ margin: 0, fontSize: '13px', color: 'var(--sbr-suave)' }}>Nadie revisa sus propios reactivos: si el revisor elegido elaboró alguno, ese reactivo se rechaza y se queda en la lista.</p>
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(240px, 1fr))', gap: '16px', alignItems: 'end' }}><h3 style={{ ...TITULO, gridColumn: '1 / -1' }}>3. Fecha límite</h3>
<label className="sbr-fld">Fecha compromiso (opcional)<input type="date" min={hoyIso()} value={fechaLimite} onChange={(e) => setFechaLimite(e.target.value)} /><MensajeError m={errores.fechaLimite} /></label>
</section>
</div>
<aside style={{ flex: '1 1 300px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}><h3 style={{ margin: '0px', fontSize: '16px', color: 'var(--sbr-titulo, #004B87)' }}>Resumen</h3>
<div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '15px' }}><span>Reactivos</span><strong>{seleccion.length}</strong></div>
<div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '15px' }}><span>Revisor</span><strong>{revisores.find((r) => r.usuarioId === revisorId)?.nombre ?? '—'}</strong></div>
<p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}>El revisor no sabrá quién elaboró cada reactivo. Si lo aprueba, pasa a <strong>Revisado</strong>; si lo devuelve, el elaborador ve sus observaciones.</p></section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: ROJO }}>{error}</p>}
{resultado && (
<div role="status" style={{ display: 'flex', flexDirection: 'column', gap: '6px', fontSize: '14px' }}><span style={{ color: 'var(--sbr-ok)', fontWeight: '700' }}>{plural(resultado.exitosas, 'reactivo enviado', 'reactivos enviados')} a revisión par</span>{resultado.resultados.filter((x) => !x.exito).map((x) => <span key={x.reactivoId} style={{ color: ROJO }}>{claveDe(x.reactivoId)}: {x.error}</span>)}</div>
)}
<button className="sbr-btn sbr-btn-p sbr-ico-ok" type="button" disabled={enviando} onClick={confirmar}>{enviando ? 'Enviando…' : 'Enviar a revisión par'}</button><Link className="sbr-btn sbr-btn-g sbr-ico-cerrar" to="/sbr/reactivos">Cancelar</Link></aside>
</div>
<section className="sbr-card" style={{ overflow: 'hidden' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '18px 20px', flexWrap: 'wrap' }}><h3 style={TITULO}>Seguimiento de revisiones par</h3>
<label className="sbr-fld" style={{ flexDirection: 'row', alignItems: 'center', gap: '8px' }}>Estatus<select style={{ width: 'auto' }} value={estatusId} onChange={(e) => { setPagina(1); setEstatusId(e.target.value) }}><option value="">Todos</option>{ESTATUS_FILTRO.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}</select></label>
</div>
{errorSeg && <p role="alert" style={{ margin: '0px', padding: '0px 20px 12px', fontSize: '14px', color: ROJO }}>{errorSeg}</p>}
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead><tr><th>Reactivo</th><th>Elaboró</th><th>Revisor</th><th>Ciclo</th><th>Asignado</th><th>Fecha límite</th><th>Estatus</th><th>Observaciones</th><th style={{ textAlign: 'right' }}>Acciones</th></tr></thead>
<tbody>
{datos?.items.map((r) => (
<tr key={r.revisionParId}><td><Link to={`/reactivos/${r.reactivoId}`}><strong>{r.clave}</strong></Link></td><td>{r.autor}</td><td>{r.revisor}</td><td>{r.ciclo}</td><td>{fecha(r.fechaAsignacion)}</td><td>{r.fechaLimite ? fecha(r.fechaLimite) : '—'}</td><td><span className="sbr-chip" style={CHIP_REVISION[r.estatusRevisionParId] ?? CHIP.gris}>{r.estatus}</span></td><td style={{ maxWidth: '320px', fontSize: '13px' }}>{r.observaciones ?? '—'}</td>
<td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>{r.estatusRevisionParId === ESTATUS_REVISION.ASIGNADA
  ? <button className="sbr-btn sbr-btn-d sbr-ico-cerrar" style={{ minHeight: '40px' }} type="button" onClick={() => cancelar(r)}>Cancelar</button>
  : <span style={{ color: 'var(--sbr-suave)', fontSize: '13px' }}>{r.fechaConclusion ? `Concluida ${fecha(r.fechaConclusion)}` : ''}</span>}</td></tr>
))}
{datos && datos.items.length === 0 && <tr><td colSpan={9} style={{ color: 'var(--sbr-suave)' }}>No hay revisiones con ese estatus.</td></tr>}
</tbody>
</table>
</div>
{datos && datos.total > TAMANO && (
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '14px 16px' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>Mostrando {num(desde)}–{num(hasta)} de {num(datos.total)}</span>
<div style={{ display: 'flex', gap: '6px' }}><button className="sbr-btn sbr-btn-g" style={{ minHeight: '40px' }} type="button" disabled={pagina <= 1} onClick={() => setPagina(pagina - 1)}>‹ Anterior</button><button className="sbr-btn sbr-btn-g" style={{ minHeight: '40px' }} type="button" disabled={pagina >= totalPaginas} onClick={() => setPagina(pagina + 1)}>Siguiente ›</button></div>
</div>
)}
</section>
</main>
    </>
  )
}
