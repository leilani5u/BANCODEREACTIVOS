import { useEffect, useMemo, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { estatusAsignacion, type AsignacionResumen, type AvanceJuez, type Pagina, type ReactivoResumen, type ResumenAsignaciones, type RolResumen, type UsuarioResumen } from '../../tipos'
import css from '../estilos/Asignar.css?inline'
import { CHIP, CHIP_ASIGNACION, CHIP_ESTATUS, fecha, hoyIso, num } from '../formato'
import { PestanasAsignaciones } from './RevisionParAdmin'

const TAMANO = 20
const MAX_REACTIVOS = 200
const MAX_JUECES = 50
const DIAS_PROXIMA = 2
const MAX_INDICACIONES = 500
const ROJO = 'var(--sbr-err)'

/** Mensaje de validación con el estilo del handoff (§2.5). */
const MensajeError = ({ m }: { m?: string[] }) => m?.length ? <span role="alert" style={{ fontWeight: 400, color: ROJO, fontSize: '12px' }}>{m.join(' ')}</span> : null

const nombreJuez = (u: UsuarioResumen) => [u.nombre, u.apellidoPaterno, u.apellidoMaterno].filter(Boolean).join(' ')
const iniciales = (u: UsuarioResumen) => `${u.nombre[0] ?? ''}${u.apellidoPaterno[0] ?? ''}`.toUpperCase()
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

/** Fecha límite: roja si venció, ámbar si vence en DIAS_PROXIMA días o menos (solo asignaciones abiertas). */
function chipFecha(a: AsignacionResumen) {
  if (!a.fechaLimite || a.estatusAsignacionId > 2) return null
  if (a.vencida) return CHIP.rojo
  const dias = (new Date(a.fechaLimite.slice(0, 10)).getTime() - new Date(hoyIso()).getTime()) / 86_400_000
  return dias <= DIAS_PROXIMA ? CHIP.ambar : null
}

/**
 * Pantalla del diseño: design/static/Asignar.html (marcado y estilos sin cambios).
 * Envío a jueceo (RF-10, CU-02; RN-03 y RN-04 los valida la API) y seguimiento de asignaciones. Desde el 11/12/2026
 * solo se envían reactivos Piloteados (o En jueceo, para agregar jueces).
 * Recibe la selección del listado en `location.state.reactivos` como pares [reactivoId, clave].
 */
export default function Asignaciones() {
  const { state } = useLocation() as { state: { reactivos?: [number, string][] } | null }
  const [seleccion, setSeleccion] = useState<[number, string][]>(() => state?.reactivos ?? [])
  const [resumenes, setResumenes] = useState<Map<number, ReactivoResumen>>(new Map())

  const [jueces, setJueces] = useState<UsuarioResumen[]>([])
  const [pendientes, setPendientes] = useState<Map<number, number>>(new Map())
  const [buscarJuez, setBuscarJuez] = useState('')
  const [juecesSel, setJuecesSel] = useState<Set<number>>(new Set())
  const [fechaLimite, setFechaLimite] = useState('')
  const [indicaciones, setIndicaciones] = useState('')
  /** Pares "reactivoId:juezId" ya asignados en el ciclo vigente (RN-04): no cuentan como asignaciones nuevas. */
  const [vigentes, setVigentes] = useState<Set<string>>(new Set())

  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [resultado, setResultado] = useState<ResumenAsignaciones | null>(null)
  const [recarga, setRecarga] = useState(0)

  // Seguimiento
  const [estatusId, setEstatusId] = useState('')
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<AsignacionResumen> | null>(null)
  const [errorSeg, setErrorSeg] = useState('')
  const [reasignando, setReasignando] = useState<number | null>(null)
  const [nuevoJuez, setNuevoJuez] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<RolResumen[]>('/api/admin/roles')
      .then((roles) => {
        const juez = roles.find((r) => r.clave === 'JUEZ')
        if (!juez) throw new Error('No existe el rol JUEZ.')
        return api.get<Pagina<UsuarioResumen>>(`/api/admin/usuarios?rolId=${juez.rolId}&activo=true&tamano=100`)
      })
      .then((p) => vigente && setJueces(p.items))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la lista de jueces.'))
    return () => { vigente = false }
  }, [])

  // Carga de trabajo de cada juez: sin iniciar + en proceso.
  useEffect(() => {
    let vigente = true
    api.get<AvanceJuez[]>('/api/reportes/avance-jueces')
      .then((a) => vigente && setPendientes(new Map(a.map((x) => [x.juezUsuarioId, x.sinIniciar + x.enProceso]))))
      .catch(() => vigente && setPendientes(new Map()))
    return () => { vigente = false }
  }, [recarga])

  // Datos de cada reactivo elegido (área, respuestas, estatus, ciclo). Se piden por clave al listado: no descifra contenido.
  useEffect(() => {
    if (seleccion.length === 0) return
    let vigente = true
    Promise.all(seleccion.map(([id, clave]) =>
      api.get<Pagina<ReactivoResumen>>(`/api/reactivos?clave=${encodeURIComponent(clave)}&tamano=100`)
        .then((p) => p.items.find((r) => r.reactivoId === id))
        .catch(() => undefined)))
      .then((rs) => vigente && setResumenes(new Map(rs.filter((r): r is ReactivoResumen => !!r).map((r) => [r.reactivoId, r]))))
    const q = seleccion.map(([id]) => `reactivoIds=${id}`).join('&')
    api.get<{ reactivoId: number; juezId: number }[]>(`/api/asignaciones/vigentes?${q}`)
      .then((filas) => vigente && setVigentes(new Set(filas.map((f) => `${f.reactivoId}:${f.juezId}`))))
      .catch(() => vigente && setVigentes(new Set()))   // sin el dato se cuentan todos; la API sigue rechazando los repetidos
    return () => { vigente = false }
  }, [seleccion, recarga])

  useEffect(() => {
    let vigente = true
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (estatusId) q.set('estatusId', estatusId)
    api.get<Pagina<AsignacionResumen>>(`/api/asignaciones?${q}`)
      .then((d) => { if (vigente) { setDatos(d); setErrorSeg('') } })
      .catch((e) => vigente && setErrorSeg(e instanceof Error ? e.message : 'No se pudo cargar el seguimiento.'))
    return () => { vigente = false }
  }, [estatusId, pagina, recarga])

  // Recálculo (§3): asignaciones a crear = reactivos × jueces, sin contar los pares que ya existen en el ciclo.
  const reactivoIds = seleccion.map(([id]) => id)
  const yaTiene = (juezId: number) => reactivoIds.filter((id) => vigentes.has(`${id}:${juezId}`)).length
  const tieneTodos = (juezId: number) => reactivoIds.length > 0 && yaTiene(juezId) === reactivoIds.length
  const juecesEfectivos = [...juecesSel].filter((id) => !tieneTodos(id))
  const asignacionesNuevas = juecesEfectivos.reduce((n, id) => n + reactivoIds.length - yaTiene(id), 0)

  const juecesVisibles = useMemo(() => {
    const t = buscarJuez.trim().toLocaleLowerCase('es')
    return t ? jueces.filter((j) => `${nombreJuez(j)} ${j.nombreUsuario}`.toLocaleLowerCase('es').includes(t)) : jueces
  }, [jueces, buscarJuez])

  function alternarJuez(id: number) {
    const nuevo = new Set(juecesSel)
    if (nuevo.has(id)) nuevo.delete(id)
    else nuevo.add(id)
    setJuecesSel(nuevo)
  }

  async function confirmar() {
    setError('')
    setResultado(null)
    const locales: Record<string, string[]> = {}
    if (seleccion.length === 0) locales.reactivoIds = ['Agregue al menos un reactivo desde el listado.']
    if (seleccion.length > MAX_REACTIVOS) locales.reactivoIds = [`Se admiten hasta ${MAX_REACTIVOS} reactivos por envío.`]
    if (juecesSel.size === 0) locales.juezIds = ['Seleccione al menos un juez.']
    else if (juecesEfectivos.length === 0) locales.juezIds = ['Los jueces elegidos ya tienen asignados esos reactivos.']
    if (juecesSel.size > MAX_JUECES) locales.juezIds = [`Se admiten hasta ${MAX_JUECES} jueces por envío.`]
    if (fechaLimite && fechaLimite < hoyIso()) locales.fechaLimite = ['La fecha no puede ser anterior a hoy.']
    if (indicaciones.trim().length > MAX_INDICACIONES) locales.indicaciones = [`Las indicaciones admiten hasta ${MAX_INDICACIONES} caracteres.`]
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    setEnviando(true)
    try {
      // Cada juez recibe solo los reactivos que aún no tiene, para no pedir pares que RN-04 rechazaría.
      const r: ResumenAsignaciones = { exitosas: 0, fallidas: 0, resultados: [] }
      for (const juezId of juecesEfectivos) {
        const faltan = reactivoIds.filter((id) => !vigentes.has(`${id}:${juezId}`))
        const parcial = await api.post<ResumenAsignaciones>('/api/asignaciones', { reactivoIds: faltan, juezIds: [juezId], fechaLimite: fechaLimite || null, indicaciones: indicaciones.trim() || null })
        r.exitosas += parcial.exitosas
        r.fallidas += parcial.fallidas
        r.resultados.push(...parcial.resultados)
      }
      setResultado(r)
      // Lo asignado sale de la selección; lo que falló se queda para corregirlo y reintentar.
      const fallidos = new Set(r.resultados.filter((x) => !x.exito).map((x) => x.reactivoId))
      setSeleccion((s) => s.filter(([id]) => fallidos.has(id)))
      if (fallidos.size === 0) { setJuecesSel(new Set()); setIndicaciones('') }
      setRecarga((n) => n + 1)
    } catch (err) {
      if (err instanceof ApiError) { setError(err.message); setErrores(err.errores ?? {}) }
      else setError('No se pudo enviar a los jueces.')
    } finally {
      setEnviando(false)
    }
  }

  async function cancelar(a: AsignacionResumen) {
    if (!window.confirm(`¿Cancelar la asignación de ${a.clave} a ${a.juez}?`)) return
    setErrorSeg('')
    try {
      await api.post(`/api/asignaciones/${a.asignacionId}/cancelar`)
      setRecarga((n) => n + 1)
    } catch (e) {
      setErrorSeg(e instanceof Error ? e.message : 'No se pudo cancelar la asignación.')
    }
  }

  async function reasignar(a: AsignacionResumen) {
    if (!nuevoJuez) return
    setErrorSeg('')
    try {
      await api.post(`/api/asignaciones/${a.asignacionId}/reasignar`, { juezId: Number(nuevoJuez) })
      setReasignando(null)
      setRecarga((n) => n + 1)
    } catch (e) {
      setErrorSeg(e instanceof Error ? e.message : 'No se pudo reasignar la asignación.')
    }
  }

  const claveDe = (id: number) => seleccion.find(([x]) => x === id)?.[1] ?? `#${id}`
  const juezDe = (id: number) => { const j = jueces.find((x) => x.usuarioId === id); return j ? nombreJuez(j) : `#${id}` }
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const desde = datos && datos.total > 0 ? (pagina - 1) * datos.tamano + 1 : 0
  const hasta = datos ? desde + datos.items.length - (datos.items.length ? 1 : 0) : 0

  return (
    <>
      <title>Jueceo · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to="/sbr">Inicio</Link> / Asignaciones / Jueceo</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Enviar reactivos a jueceo</h2></div>
<PestanasAsignaciones activa="jueceo" />
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>1. Reactivos a enviar</h3><Link to="/sbr/reactivos" state={{ reactivos: seleccion, destino: 'jueceo' }} style={{ fontSize: '14px', fontWeight: '700' }}>Agregar desde el listado</Link></div>
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
{seleccion.map(([id, clave]) => {
  const r = resumenes.get(id)
  return (
<div key={id} style={{ display: 'flex', alignItems: 'center', gap: '12px', padding: '12px 14px', border: '1px solid var(--sbr-borde)', borderRadius: '4px', flexWrap: 'wrap' }}><strong style={{ minWidth: '90px' }}>{clave}</strong><span style={{ color: 'var(--sbr-suave)', fontSize: '14px', flex: '1 1 0%' }}>{r ? `${r.area} · ${plural(r.numRespuestas, 'respuesta', 'respuestas')} · ${plural(r.numCorrectas, 'correcta', 'correctas')}` : 'Cargando…'}</span>{r && <span className="sbr-chip" style={CHIP_ESTATUS[r.estatusId]}>{r.estatus} · ciclo {r.cicloActual}</span>}<button aria-label={`Quitar ${clave}`} className="sbr-btn sbr-btn-d sbr-ico-borrar" style={{ minHeight: '40px' }} type="button" onClick={() => setSeleccion((s) => s.filter(([x]) => x !== id))}>Quitar</button></div>
  )
})}
{seleccion.length === 0 && <span style={{ color: 'var(--sbr-suave)', fontSize: '14px' }}>No hay reactivos seleccionados. Elige reactivos «Piloteados» en el listado de reactivos.</span>}
<MensajeError m={errores.reactivoIds} />
</div>
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>2. Jueces evaluadores</h3>
<label className="sbr-fld" style={{ flex: '0 1 280px' }}><span style={{ position: 'absolute', left: '-9999px' }}>Buscar juez</span><input placeholder="Buscar juez por nombre" type="search" value={buscarJuez} onChange={(e) => setBuscarJuez(e.target.value)} /></label>
</div>
<div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '10px' }}>
{juecesVisibles.map((j) => {
  const completo = tieneTodos(j.usuarioId)
  return (
<label key={j.usuarioId} className="sbr-judge" title={completo ? 'Ya tiene asignados todos los reactivos elegidos en este ciclo' : undefined}><input style={{ width: '20px', height: '20px', accentColor: '#004B87' }} type="checkbox" checked={juecesSel.has(j.usuarioId) && !completo} disabled={completo} onChange={() => alternarJuez(j.usuarioId)} />
<div style={{ width: '40px', height: '40px', borderRadius: '20px', background: 'var(--sbr-chip)', color: 'var(--sbr-acento)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', fontSize: '14px', flex: '0 0 auto' }}><span className="sc-interp">{iniciales(j)}</span></div>
<div style={{ display: 'flex', flexDirection: 'column', gap: '2px', minWidth: '0px' }}><strong style={{ fontSize: '15px' }}><span className="sc-interp">{nombreJuez(j)}</span></strong><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}><span className="sc-interp">{completo ? 'Ya los tiene asignados' : j.nombreUsuario}</span> · <span className="sc-interp">{pendientes.get(j.usuarioId) ?? 0}</span> pendientes</span></div>
</label>
  )
})}
</div>
{jueces.length > 0 && juecesVisibles.length === 0 && <span style={{ color: 'var(--sbr-suave)', fontSize: '14px' }}>Ningún juez coincide con la búsqueda.</span>}
<MensajeError m={errores.juezIds} />
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(240px, 1fr))', gap: '16px', alignItems: 'end' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)', gridColumn: '1 / -1' }}>3. Fecha límite</h3>
<label className="sbr-fld">Fecha compromiso (opcional)<input type="date" min={hoyIso()} value={fechaLimite} onChange={(e) => setFechaLimite(e.target.value)} /><MensajeError m={errores.fechaLimite} /></label>
<label className="sbr-fld">Indicaciones para el juez (opcional)<input placeholder="Ej. revisar redacción del enunciado" type="text" maxLength={MAX_INDICACIONES} value={indicaciones} onChange={(e) => setIndicaciones(e.target.value)} /><MensajeError m={errores.indicaciones} /></label>
</section>
</div>
<aside style={{ flex: '1 1 300px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}><h3 style={{ margin: '0px', fontSize: '16px', color: 'var(--sbr-titulo, #004B87)' }}>Resumen</h3>
<div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '15px' }}><span>Reactivos</span><strong>{seleccion.length}</strong></div>
<div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '15px' }}><span>Jueces</span><strong><span className="sc-interp">{juecesEfectivos.length}</span></strong></div>
<div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '15px', paddingTop: '12px', borderTop: '1px solid var(--sbr-borde)' }}><span>Asignaciones a crear</span><strong style={{ fontSize: '22px', color: 'var(--sbr-acento)' }}><span className="sc-interp">{asignacionesNuevas}</span></strong></div>
<p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}>Los reactivos pasarán a <strong>En jueceo</strong>. Cuando los jueces concluyan, decide en el detalle de cada uno si queda Validado o No validado. Un juez solo puede tener una asignación por reactivo en cada ciclo.</p></section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: ROJO }}>{error}</p>}
{resultado && (
<div role="status" style={{ display: 'flex', flexDirection: 'column', gap: '6px', fontSize: '14px' }}><span style={{ color: 'var(--sbr-ok)', fontWeight: '700' }}>{plural(resultado.exitosas, 'asignación creada', 'asignaciones creadas')}</span>{resultado.resultados.filter((x) => !x.exito).map((x) => <span key={`${x.reactivoId}-${x.juezId}`} style={{ color: ROJO }}>{claveDe(x.reactivoId)} → {juezDe(x.juezId)}: {x.error}</span>)}</div>
)}
<button className="sbr-btn sbr-btn-p sbr-ico-ok" type="button" disabled={enviando} onClick={confirmar}>{enviando ? 'Enviando…' : 'Confirmar asignación'}</button><Link className="sbr-btn sbr-btn-g sbr-ico-cerrar" to="/sbr/reactivos">Cancelar</Link></aside>
</div>
<section className="sbr-card" style={{ overflow: 'hidden' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '18px 20px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Seguimiento de asignaciones</h3>
<div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
<label className="sbr-fld" style={{ flexDirection: 'row', alignItems: 'center', gap: '8px' }}>Estatus<select style={{ width: 'auto' }} value={estatusId} onChange={(e) => { setPagina(1); setEstatusId(e.target.value) }}><option value="">Todos</option>{estatusAsignacion.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}</select></label>
</div>
</div>
{errorSeg && <p role="alert" style={{ margin: '0px', padding: '0px 20px 12px', fontSize: '14px', color: ROJO }}>{errorSeg}</p>}
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead>
<tr><th>Reactivo</th><th>Juez</th><th>Ciclo</th><th>Asignado</th><th>Fecha límite</th><th>Estatus</th><th style={{ textAlign: 'right' }}>Acciones</th></tr>
</thead>
<tbody>
{datos?.items.map((a) => {
  const chip = chipFecha(a)
  const abierta = a.estatusAsignacionId === 1 || a.estatusAsignacionId === 2
  return (
<tr key={a.asignacionId}><td><strong>{a.clave}</strong></td><td>{jueces.some((j) => j.usuarioId === a.juezUsuarioId) ? juezDe(a.juezUsuarioId) : a.juez}</td><td>{a.ciclo}</td><td>{fecha(a.fechaAsignacion)}</td><td>{a.fechaLimite ? chip ? <span className="sbr-chip" style={chip}>{fecha(a.fechaLimite)}</span> : fecha(a.fechaLimite) : '—'}</td><td><span className="sbr-chip" style={CHIP_ASIGNACION[a.estatusAsignacionId] ?? CHIP.gris}>{a.estatusAsignacion}</span></td>{abierta
  ? <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>{reasignando === a.asignacionId
      ? <><label className="sbr-fld" style={{ display: 'inline-flex', verticalAlign: 'middle', marginRight: '8px' }}><span style={{ position: 'absolute', left: '-9999px' }}>Nuevo juez para {a.clave}</span><select style={{ width: 'auto', minHeight: '40px', padding: '6px 10px' }} value={nuevoJuez} onChange={(e) => setNuevoJuez(e.target.value)}><option value="">Elige un juez</option>{jueces.filter((j) => j.usuarioId !== a.juezUsuarioId).map((j) => <option key={j.usuarioId} value={j.usuarioId}>{nombreJuez(j)}</option>)}</select></label><button className="sbr-btn sbr-btn-s sbr-ico-enviar" style={{ minHeight: '40px' }} type="button" disabled={!nuevoJuez} onClick={() => reasignar(a)}>Reasignar</button><button className="sbr-btn sbr-btn-g sbr-ico-cerrar" style={{ minHeight: '40px' }} type="button" onClick={() => setReasignando(null)}>Cerrar</button></>
      : <><button className="sbr-btn sbr-btn-g sbr-ico-enviar" style={{ minHeight: '40px' }} type="button" onClick={() => { setNuevoJuez(''); setReasignando(a.asignacionId) }}>Reasignar</button><button className="sbr-btn sbr-btn-d sbr-ico-cerrar" style={{ minHeight: '40px' }} type="button" onClick={() => cancelar(a)}>Cancelar</button></>}</td>
  : <td style={{ textAlign: 'right', color: 'var(--sbr-suave)', fontSize: '13px' }}>{a.estatusAsignacionId === 3 && a.fechaConclusion ? `Concluida ${fecha(a.fechaConclusion)}` : a.estatusAsignacionId === 4 ? 'Cancelada' : ''}</td>}</tr>
  )
})}
{datos && datos.items.length === 0 && <tr><td colSpan={7} style={{ color: 'var(--sbr-suave)' }}>No hay asignaciones con ese estatus.</td></tr>}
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
