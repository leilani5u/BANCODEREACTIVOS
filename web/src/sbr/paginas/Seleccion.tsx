import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { ETAPA, EXAMEN, type Area, type ExamenDetalle, type GradoDificultad, type Pagina, type ReactivoDisponible, type ResumenSeleccion } from '../../tipos'
import css from '../estilos/Seleccion.css?inline'
import { CHIP, CHIP_EXAMEN, fecha, num } from '../formato'

const TAMANO = 20
const ROJO = 'var(--sbr-err)'

/** Reactivo en la lista "En la evaluación" (viene del detalle de la evaluación o de los disponibles). */
interface Elegido { reactivoId: number; clave: string; dificultadPromedio: number | null }

// Sin filtro de puntuación: desde el 11/12/2026 el juez ya no la captura.
interface Filtros { areaId: string; grado: string; clave: string }
const vacios: Filtros = { areaId: '', grado: '', clave: '' }

const mismaLista = (a: number[], b: number[]) => a.length === b.length && a.every((x, i) => x === b[i])

/**
 * Pantalla del diseño: design/static/Seleccion.html (marcado y estilos sin cambios).
 * Selección de reactivos del Diseñador (RF-18 a RF-20, CU-05). "Agregar", ↑ y ✕ arman un borrador de la lista; "Guardar
 * selección" lo aplica: quita (DELETE), agrega (POST: ExamenReactivo + trg_ExamenReactivo_Uso) y fija el orden (PUT).
 * Por etapas (11/12/2026): en Ensamble 0 se ofrecen reactivos Revisados y en Ensamble 1 solo Validados (la API filtra
 * por la etapa con `examenId`); en Pilotaje y Jueceo la lista no admite cambios.
 */
export default function Seleccion() {
  const [filtrosAbiertos, setFiltrosAbiertos] = useState(false)
  const { id } = useParams()
  const navegar = useNavigate()
  const [examen, setExamen] = useState<ExamenDetalle | null>(null)
  const [elegidos, setElegidos] = useState<Elegido[]>([])
  const [areas, setAreas] = useState<Area[]>([])
  const [grados, setGrados] = useState<GradoDificultad[]>([])

  const [filtros, setFiltros] = useState<Filtros>(vacios)
  const [aplicados, setAplicados] = useState<Filtros>(vacios)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoDisponible> | null>(null)

  const [error, setError] = useState('')
  const [resultado, setResultado] = useState<{ ok: string; errores: string[] } | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [recarga, setRecarga] = useState(0)

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then(setAreas).catch(() => setAreas([]))
    api.get<GradoDificultad[]>('/api/catalogos/dificultades').then((g) => setGrados([...g].sort((a, b) => a.valor - b.valor))).catch(() => {})
  }, [])

  useEffect(() => {
    let vigente = true
    api.get<ExamenDetalle>(`/api/examenes/${id}`)
      .then((e) => {
        if (!vigente) return
        setExamen(e)
        setElegidos([...e.reactivos].sort((a, b) => (a.orden ?? 0) - (b.orden ?? 0)))
      })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la evaluación.'))
    return () => { vigente = false }
  }, [id, recarga])

  // Los filtros se aplican solos: al cambiar un select de inmediato y al escribir medio segundo después.
  useEffect(() => {
    const t = setTimeout(() => { setPagina(1); setAplicados(filtros) }, 400)
    return () => clearTimeout(t)
  }, [filtros])

  useEffect(() => {
    let vigente = true
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (aplicados.areaId) q.set('areaId', aplicados.areaId)
    if (aplicados.clave.trim()) q.set('clave', aplicados.clave.trim())
    if (id) q.set('examenId', id)
    if (aplicados.grado) {
      // El promedio es decimal: un grado cubre de medio punto abajo a medio punto arriba de su valor.
      const v = Number(aplicados.grado)
      q.set('dificultadMin', String(v - 0.5))
      q.set('dificultadMax', String(v + 0.49))
    }
    api.get<Pagina<ReactivoDisponible>>(`/api/reactivos/disponibles?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudieron cargar los reactivos disponibles.'))
    return () => { vigente = false }
  }, [aplicados, pagina, recarga, id])

  /** Nombre del grado más cercano al promedio de dificultad. */
  const nombreGrado = (prom: number | null) => {
    if (prom === null || grados.length === 0) return '—'
    return grados.reduce((a, b) => (Math.abs(b.valor - prom) < Math.abs(a.valor - prom) ? b : a)).nombre
  }

  const enEnsamble = examen?.etapaExamenId === ETAPA.ENSAMBLE_0 || examen?.etapaExamenId === ETAPA.ENSAMBLE_1
  const abierta = examen?.estatusExamenId === EXAMEN.BORRADOR || examen?.estatusExamenId === EXAMEN.PROGRAMADO
  const modificable = abierta && enEnsamble
  const enE0 = examen?.etapaExamenId === ETAPA.ENSAMBLE_0
  const enLista = new Set(elegidos.map((e) => e.reactivoId))
  const originales = [...(examen?.reactivos ?? [])].sort((a, b) => (a.orden ?? 0) - (b.orden ?? 0)).map((r) => r.reactivoId)
  const cambios = !mismaLista(originales, elegidos.map((e) => e.reactivoId))

  const agregar = (r: ReactivoDisponible) => setElegidos((l) => [...l, r])
  const subir = (i: number) => setElegidos((l) => (i === 0 ? l : [...l.slice(0, i - 1), l[i], l[i - 1], ...l.slice(i + 1)]))
  const quitar = (rid: number) => setElegidos((l) => l.filter((e) => e.reactivoId !== rid))

  async function guardar() {
    if (!examen) return
    setError('')
    setResultado(null)
    setOcupado(true)
    const errores: string[] = []
    const claveDe = (rid: number) => elegidos.find((e) => e.reactivoId === rid)?.clave ?? examen.reactivos.find((e) => e.reactivoId === rid)?.clave ?? `#${rid}`
    try {
      const destino = elegidos.map((e) => e.reactivoId)
      const quitados = originales.filter((rid) => !destino.includes(rid))
      const nuevos = destino.filter((rid) => !originales.includes(rid))

      const fallidos = new Set<number>()
      for (const rid of quitados) {
        try { await api.del(`/api/examenes/${examen.examenId}/reactivos/${rid}`) }
        catch (e) { errores.push(`${claveDe(rid)}: ${e instanceof Error ? e.message : 'no se pudo quitar'}`) }
      }
      if (nuevos.length > 0) {
        const r = await api.post<ResumenSeleccion>(`/api/examenes/${examen.examenId}/reactivos`, { reactivoIds: nuevos })
        for (const x of r.resultados.filter((x) => !x.exito)) {
          fallidos.add(x.reactivoId)
          errores.push(`${claveDe(x.reactivoId)}: ${x.error}`)
        }
      }
      // El orden se fija con la lista completa que quedó en el servidor (sin los que no se pudieron agregar).
      const actual = await api.get<ExamenDetalle>(`/api/examenes/${examen.examenId}`)
      const enServidor = new Set(actual.reactivos.map((r) => r.reactivoId))
      const orden = [...destino.filter((rid) => enServidor.has(rid) && !fallidos.has(rid)),
        ...actual.reactivos.map((r) => r.reactivoId).filter((rid) => !destino.includes(rid))]
      const ordenServidor = [...actual.reactivos].sort((a, b) => (a.orden ?? 0) - (b.orden ?? 0)).map((r) => r.reactivoId)
      if (orden.length > 0 && !mismaLista(orden, ordenServidor)) await api.put(`/api/examenes/${examen.examenId}/orden`, { reactivoIds: orden })

      // Guardado sin errores: se sale al listado de evaluaciones, con esta primera. Con errores se queda para mostrarlos.
      if (errores.length === 0) {
        navegar('/examenes', { state: { guardada: examen.examenId } })
        return
      }
      setResultado({ ok: 'Se guardó lo demás; revisa los reactivos con error.', errores })
      setRecarga((n) => n + 1)
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'No se pudo guardar la selección.')
    } finally {
      setOcupado(false)
    }
  }

  async function cambiarEstatus(estatusId: number) {
    if (!examen) return
    setError('')
    try {
      setExamen(await api.post<ExamenDetalle>(`/api/examenes/${examen.examenId}/estatus`, { estatusId }))
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo cambiar el estatus.')
    }
  }

  async function cancelarEvaluacion() {
    if (!examen || !window.confirm(`¿Cancelar la evaluación ${examen.clave}? Sus reactivos volverán a estar disponibles.`)) return
    setError('')
    try {
      await api.post(`/api/examenes/${examen.examenId}/cancelar`)
      setRecarga((n) => n + 1)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo cancelar la evaluación.')
    }
  }

  const campo = (k: keyof Filtros) => (e: { target: { value: string } }) => setFiltros({ ...filtros, [k]: e.target.value })
  const visibles = datos?.items.filter((r) => !enLista.has(r.reactivoId)) ?? []
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1

  if (!examen) return (
    <>
      <title>Selección de reactivos · Banco de Reactivos</title>
      <main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box' }}>{error ? <p role="alert" style={{ margin: '0px', color: ROJO }}>{error}</p> : 'Cargando…'}</main>
    </>
  )

  return (
    <>
      <title>{`Selección de reactivos · ${examen.clave} · Banco de Reactivos`}</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to="/examenes">Evaluaciones</Link> / <Link to={`/examenes/${examen.examenId}`}>{examen.clave}</Link> / Selección de reactivos</p>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', gap: '20px', alignItems: 'center' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
<div style={{ display: 'flex', gap: '10px', alignItems: 'center', flexWrap: 'wrap' }}><span style={{ fontSize: '14px', fontWeight: '700', color: 'var(--sbr-suave)' }}>{examen.clave}</span><span className="sbr-chip" style={CHIP.azul}>{examen.etapa}</span><span className="sbr-chip" style={CHIP_EXAMEN[examen.estatusExamenId] ?? CHIP.gris}>{examen.estatus}</span></div>
<h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>{examen.nombre}</h2><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>{examen.fechaAplicacion ? `Aplicación prevista: ${fecha(examen.fechaAplicacion)}` : 'Sin fecha de aplicación'}</span></div>
{abierta && <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}><button className="sbr-btn sbr-btn-d sbr-ico-borrar" type="button" onClick={cancelarEvaluacion}>Cancelar evaluación</button><Link className="sbr-btn sbr-btn-s sbr-ico-editar" to={`/examenes/${examen.examenId}/editar`}>Editar datos</Link>{examen.etapaExamenId !== ETAPA.ENSAMBLE_1 ? null : examen.estatusExamenId === EXAMEN.BORRADOR
  ? <button className="sbr-btn sbr-btn-p sbr-ico-ok" type="button" onClick={() => cambiarEstatus(EXAMEN.PROGRAMADO)}>Programar evaluación</button>
  : <button className="sbr-btn sbr-btn-p sbr-ico-ok" type="button" onClick={() => cambiarEstatus(EXAMEN.APLICADO)}>Marcar aplicada</button>}</div>}
</section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: ROJO }}>{error}</p>}
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<section className="sbr-card" style={{ flex: '999 1 620px', minWidth: '0px', overflow: 'hidden' }}>
<div style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '16px', borderBottom: '1px solid var(--sbr-borde)' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', gap: '12px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Reactivos disponibles</h3><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>{enE0 ? 'Ensamble 0: reactivos Revisados por par' : 'Ensamble 1: solo reactivos Validados'} y no utilizados en otra evaluación vigente</span></div>
<button className="sbr-btn sbr-btn-s sbr-ico-filtro sbr-filtro-btn" type="button" aria-expanded={filtrosAbiertos} aria-controls="sbr-filtros" onClick={() => setFiltrosAbiertos(!filtrosAbiertos)}>{filtrosAbiertos ? 'Ocultar filtros' : 'Filtros'}</button>
<div id="sbr-filtros" className={`sbr-filtros${filtrosAbiertos ? ' abierto' : ''}`} style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))', gap: '12px' }}>
<label className="sbr-fld">Área<select value={filtros.areaId} onChange={campo('areaId')}><option value="">Todas</option>{areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}</select></label>
<label className="sbr-fld">Dificultad<select value={filtros.grado} onChange={campo('grado')}><option value="">Todas</option>{grados.map((g) => <option key={g.gradoDificultadId} value={g.valor}>{g.nombre}</option>)}</select></label>
<label className="sbr-fld">Clave<input placeholder="MAT-" type="text" value={filtros.clave} onChange={campo('clave')} /></label>
</div>
</div>
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead>
<tr><th>Clave</th><th>Vista previa</th><th>Dificultad prom.</th><th>Jueces</th><th style={{ textAlign: 'right' }}>Acción</th></tr>
</thead>
<tbody>
{visibles.map((r) => (
<tr key={r.reactivoId}><td><strong><span className="sc-interp">{r.clave}</span></strong></td><td style={{ maxWidth: '280px', color: 'var(--sbr-t2)' }}><span className="sc-interp">{r.extracto ?? 'Contenido no disponible por el momento.'}</span></td><td><span className="sc-interp">{nombreGrado(r.dificultadPromedio)}</span></td><td><span className="sc-interp">{r.juecesConcluidos}</span></td><td style={{ textAlign: 'right' }}><button aria-label={`Agregar ${r.clave}`} className="sbr-btn sbr-btn-s sbr-ico-mas" style={{ minHeight: '40px' }} type="button" disabled={!modificable} onClick={() => agregar(r)}>Agregar</button></td></tr>
))}
{datos && visibles.length === 0 && <tr><td colSpan={5} style={{ color: 'var(--sbr-suave)' }}>No hay reactivos disponibles con esos filtros.</td></tr>}
</tbody>
</table>
</div>
{datos && datos.total > TAMANO && (
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '14px 16px' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>Página {pagina} de {totalPaginas} · {num(datos.total)} disponibles</span>
<div style={{ display: 'flex', gap: '6px' }}><button className="sbr-btn sbr-btn-g" style={{ minHeight: '40px' }} type="button" disabled={pagina <= 1} onClick={() => setPagina(pagina - 1)}>‹ Anterior</button><button className="sbr-btn sbr-btn-g" style={{ minHeight: '40px' }} type="button" disabled={pagina >= totalPaginas} onClick={() => setPagina(pagina + 1)}>Siguiente ›</button></div>
</div>
)}
</section>
<aside className="sbr-card" style={{ flex: '1 1 340px', padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>En la evaluación</h3><span style={{ fontSize: '22px', fontWeight: '700', color: 'var(--sbr-acento)' }}><span className="sc-interp">{elegidos.length}</span></span></div>
<ol style={{ margin: '0px', padding: '0px', listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '8px' }}>
{elegidos.map((e, i) => (
<li key={e.reactivoId} style={{ display: 'flex', alignItems: 'center', gap: '10px', padding: '10px 12px', border: '1px solid var(--sbr-borde)', borderRadius: '4px' }}><span style={{ width: '28px', height: '28px', borderRadius: '4px', background: 'var(--sbr-prim)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '13px', fontWeight: '700', flex: '0 0 auto' }}><span className="sc-interp">{i + 1}</span></span>
<div style={{ flex: '1 1 0%', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '2px' }}><strong style={{ fontSize: '14px' }}><span className="sc-interp">{e.clave}</span></strong><span style={{ fontSize: '12px', color: 'var(--sbr-suave)' }}><span className="sc-interp">{nombreGrado(e.dificultadPromedio)}</span></span></div>
<button aria-label={`Subir ${e.clave}`} className="sbr-act" type="button" disabled={!modificable || i === 0} onClick={() => subir(i)}><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2.2" viewBox="0 0 24 24" width="18"><path d="m18 15-6-6-6 6" /></svg>Subir</button><button aria-label={`Quitar ${e.clave}`} className="sbr-act sbr-act-peligro" type="button" disabled={!modificable} onClick={() => quitar(e.reactivoId)}><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeWidth="2.2" viewBox="0 0 24 24" width="18"><path d="M18 6 6 18M6 6l12 12" /></svg>Quitar</button></li>
))}
</ol>
{elegidos.length === 0 && <span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>Aún no hay reactivos. Agrégalos desde la lista de disponibles.</span>}
<p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5', paddingTop: '12px', borderTop: '1px solid var(--sbr-borde)' }}>Cada reactivo agregado incrementa su contador <strong>Veces utilizado</strong> y deja de ofrecerse a otras evaluaciones. Si la evaluación se cancela, vuelven a estar disponibles.</p>
{!modificable && <span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>{abierta ? `La evaluación está en ${examen.etapa}: los reactivos solo cambian en Ensamble 0 y Ensamble 1.` : `La evaluación está ${examen.estatus.toLowerCase()}: ya no admite cambios de reactivos.`}</span>}
{resultado && <div role="status" style={{ display: 'flex', flexDirection: 'column', gap: '4px', fontSize: '14px' }}><span style={{ color: resultado.errores.length ? ROJO : 'var(--sbr-ok)', fontWeight: '700' }}>{resultado.ok}</span>{resultado.errores.map((m) => <span key={m} style={{ color: ROJO }}>{m}</span>)}</div>}
<button className="sbr-btn sbr-btn-p sbr-ico-ok" type="button" disabled={!modificable || !cambios || ocupado} onClick={guardar}>{ocupado ? 'Guardando…' : 'Guardar selección'}</button></aside>
</div>
</main>
    </>
  )
}
