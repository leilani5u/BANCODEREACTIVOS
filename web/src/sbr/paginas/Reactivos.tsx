import { useEffect, useState, type MouseEvent } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import { puedeEditar, puedeEnviarAJueces, puedeEnviarARevision } from '../../pages/reactivos/reglas'
import { estatusReactivo, type Area, type Pagina, type ReactivoResumen } from '../../tipos'
import css from '../estilos/Reactivos.css?inline'
import { descargarCsvReactivos } from '../exportarReactivos'
import { CHIP_ESTATUS, fecha, num, paginasVisibles } from '../formato'

const TAMANO = 20
type Destino = 'revision' | 'jueceo'

/** `revision`: 'porRevisar' muestra solo los que faltan por enviar a revisión par (ADMIN; llega desde los avisos con ?porRevisar=1). */
interface Filtros { clave: string; areaId: string; estatusId: string; usado: string; texto: string; revision: string }
const vacios: Filtros = { clave: '', areaId: '', estatusId: '', usado: '', texto: '', revision: '' }
const POR_REVISAR: Filtros = { ...vacios, revision: 'porRevisar' }

const MAX_EXPORTAR = 5000   // filas por exportación

function consulta(f: Filtros, pagina: number, tamano = TAMANO) {
  const p = new URLSearchParams({ pagina: String(pagina), tamano: String(tamano) })
  if (f.clave.trim()) p.set('clave', f.clave.trim())
  if (f.areaId) p.set('areaId', f.areaId)
  if (f.estatusId) p.set('estatusId', f.estatusId)
  if (f.usado) p.set('usado', f.usado)
  if (f.texto.trim()) p.set('texto', f.texto.trim())
  if (f.revision === 'porRevisar') p.set('porRevisar', 'true')
  return p.toString()
}


/** Pantalla del diseño: design/static/Reactivos.html (marcado y estilos sin cambios), con datos de GET /api/reactivos (RF-08). */
export default function Reactivos() {
  const [filtrosAbiertos, setFiltrosAbiertos] = useState(false)
  const { sesion } = useAuth()
  const esAdmin = !!sesion?.roles.includes('ADMIN')
  const [areas, setAreas] = useState<Area[]>([])
  const { state, search } = useLocation() as { state: { reactivos?: [number, string][]; destino?: Destino } | null; search: string }
  const porRevisarUrl = esAdmin && new URLSearchParams(search).get('porRevisar') === '1'
  const [borrador, setBorrador] = useState<Filtros>(porRevisarUrl ? POR_REVISAR : vacios)
  const [aplicados, setAplicados] = useState<Filtros>(porRevisarUrl ? POR_REVISAR : vacios)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoResumen> | null>(null)
  const [error, setError] = useState('')
  const [exportando, setExportando] = useState(false)
  /** Reactivos marcados para enviar a jueces (solo el administrador asigna). Se conservan al cambiar de página. */
  // Puede llegar ya armada desde Asignaciones ("Agregar desde el listado").
  // Desde el 11/12/2026 hay dos destinos: revisión par (Registrados) y jueceo (Piloteados o En jueceo).
  const [seleccion, setSeleccion] = useState<Map<number, string>>(() => new Map(state?.reactivos ?? []))
  const [destino, setDestinoEstado] = useState<Destino>(state?.destino ?? 'revision')
  const elegible = destino === 'revision' ? puedeEnviarARevision : puedeEnviarAJueces
  const rutaDestino = destino === 'revision' ? '/sbr/asignaciones/revision-par' : '/sbr/asignaciones'
  // Si ya estaba en el listado y abre el aviso de pendientes, la ruta cambia sin volver a montar la pantalla.
  const [busquedaAnterior, setBusquedaAnterior] = useState(search)
  if (search !== busquedaAnterior) {
    setBusquedaAnterior(search)
    if (porRevisarUrl) { setBorrador(POR_REVISAR); setAplicados(POR_REVISAR); setPagina(1); setDestinoEstado('revision') }
  }
  function setDestino(d: Destino) {
    if (d === destino) return
    setDestinoEstado(d)
    setSeleccion(new Map())
  }

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then(setAreas).catch(() => setAreas([]))
  }, [])

  useEffect(() => {
    let vigente = true
    api
      .get<Pagina<ReactivoResumen>>(`/api/reactivos?${consulta(aplicados, pagina)}`)
      .then((d) => { if (vigente) { setDatos(d); setError('') } })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el listado.'))
    return () => {
      vigente = false
    }
  }, [aplicados, pagina])

  /** Exporta a CSV todo lo que cumple los filtros aplicados (no solo la página visible). */
  async function exportar() {
    setExportando(true)
    setError('')
    try {
      const filas: ReactivoResumen[] = []
      for (let pag = 1; ; pag++) {
        const d = await api.get<Pagina<ReactivoResumen>>(`/api/reactivos?${consulta(aplicados, pag, 100)}`)
        filas.push(...d.items)
        if (d.items.length === 0 || filas.length >= d.total || filas.length >= MAX_EXPORTAR) break
      }
      if (filas.length === 0) setError('No hay reactivos que exportar con esos filtros.')
      else descargarCsvReactivos(filas.slice(0, MAX_EXPORTAR))
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo exportar el listado.')
    } finally {
      setExportando(false)
    }
  }

  function filtrar() {
    setPagina(1)
    setAplicados(borrador)
  }

  function limpiar() {
    setBorrador(vacios)
    setPagina(1)
    setAplicados(vacios)
  }

  function marcar(r: ReactivoResumen, si: boolean) {
    const m = new Map(seleccion)
    if (si) m.set(r.reactivoId, r.clave)
    else m.delete(r.reactivoId)
    setSeleccion(m)
  }

  const elegibles = datos?.items.filter(elegible) ?? []
  const todosMarcados = elegibles.length > 0 && elegibles.every((r) => seleccion.has(r.reactivoId))
  function marcarTodos(si: boolean) {
    const m = new Map(seleccion)
    for (const r of elegibles) {
      if (si) m.set(r.reactivoId, r.clave)
      else m.delete(r.reactivoId)
    }
    setSeleccion(m)
  }

  const campo = (k: keyof Filtros) => (e: { target: { value: string } }) => setBorrador({ ...borrador, [k]: e.target.value })
  const irA = (p: number) => (e: MouseEvent) => {
    e.preventDefault()
    if (datos && p >= 1 && p <= totalPaginas && p !== pagina) setPagina(p)
  }
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const desde = datos && datos.total > 0 ? (pagina - 1) * datos.tamano + 1 : 0
  const hasta = datos ? desde + datos.items.length - (datos.items.length ? 1 : 0) : 0

  return (
    <>
      <title>Reactivos · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to="/sbr">Inicio</Link> / Reactivos</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Banco de reactivos</h2></div>
<Link className="sbr-btn sbr-btn-p" to="/sbr/reactivos/nuevo"><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeWidth="2.4" viewBox="0 0 24 24" width="18"><path d="M12 5v14M5 12h14" /></svg>Registrar reactivo</Link></div>
<button className="sbr-btn sbr-btn-s sbr-ico-filtro sbr-filtro-btn" type="button" aria-expanded={filtrosAbiertos} aria-controls="sbr-filtros" onClick={() => setFiltrosAbiertos(!filtrosAbiertos)}>{filtrosAbiertos ? 'Ocultar filtros' : 'Filtros'}</button>
<section aria-label="Filtros" id="sbr-filtros" className={`sbr-card sbr-filtros${filtrosAbiertos ? ' abierto' : ''}`} style={{ padding: '20px', display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(190px, 1fr))', gap: '16px', alignItems: 'end' }}>
<label className="sbr-fld">Clave<input placeholder="Ej. MAT-0142" type="text" value={borrador.clave} onChange={campo('clave')} /></label>
<label className="sbr-fld">Disciplina<select value={borrador.areaId} onChange={campo('areaId')}><option value="">Todas</option>{areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}</select></label>
<label className="sbr-fld">Estatus<select value={borrador.estatusId} onChange={campo('estatusId')}><option value="">Todos</option>{estatusReactivo.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}</select></label>
<label className="sbr-fld">Uso<select value={borrador.usado} onChange={campo('usado')}><option value="">Todos</option><option value="false">No utilizados</option><option value="true">Utilizados</option></select></label>
{esAdmin && <label className="sbr-fld">Revisión par<select value={borrador.revision} onChange={campo('revision')}><option value="">Todos</option><option value="porRevisar">Por enviar a revisión par</option></select></label>}
<label className="sbr-fld">Texto del reactivo<input placeholder="Buscar en contenido" type="search" value={borrador.texto} onChange={campo('texto')} /></label>
<div style={{ display: 'flex', gap: '8px' }}><button className="sbr-btn sbr-btn-p sbr-ico-buscar" style={{ flex: '1 1 0%' }} type="button" onClick={() => { filtrar(); setFiltrosAbiertos(false) }}>Filtrar</button><button className="sbr-btn sbr-btn-g sbr-ico-limpiar" type="button" onClick={limpiar}>Limpiar</button></div>
</section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</p>}
<section className="sbr-card" style={{ overflow: 'hidden' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '12px 16px', background: 'var(--sbr-tinte)', borderBottom: '1px solid var(--sbr-borde)' }}><span style={{ fontSize: '14px', color: 'var(--sbr-t2)' }}>{esAdmin && <><strong>{seleccion.size === 1 ? '1 reactivo seleccionado' : `${num(seleccion.size)} reactivos seleccionados`}</strong> · </>}{datos ? `${num(datos.total)} en total` : 'Cargando…'}</span>
<div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>{esAdmin && <><label className="sbr-fld" style={{ flexDirection: 'row', alignItems: 'center', gap: '8px', fontSize: '14px' }}>Seleccionar para<select style={{ width: 'auto', minHeight: '40px' }} value={destino} onChange={(e) => setDestino(e.target.value as Destino)}><option value="revision">Revisión par (Registrados)</option><option value="jueceo">Jueceo (Piloteados)</option></select></label><Link className="sbr-btn sbr-btn-s sbr-ico-enviar" to={rutaDestino} state={{ reactivos: [...seleccion] }} style={{ minHeight: '40px' }}>{destino === 'revision' ? 'Enviar a revisión par' : 'Enviar a jueceo'}</Link></>}<button className="sbr-btn sbr-btn-g sbr-ico-bajar" style={{ minHeight: '40px' }} type="button" disabled={exportando || !datos || datos.total === 0} onClick={exportar}>{exportando ? 'Exportando…' : 'Exportar'}</button></div>
</div>
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead>
<tr>{esAdmin && <th style={{ width: '40px' }}><input aria-label="Seleccionar todos" style={{ width: '18px', height: '18px' }} type="checkbox" checked={todosMarcados} disabled={elegibles.length === 0} onChange={(e) => marcarTodos(e.target.checked)} /></th>}<th>Clave</th><th>Disciplina</th><th>Grado</th><th>Estatus</th><th>Respuestas</th><th>Imagen</th><th>Veces utilizado</th><th>Registró</th><th>Fecha de alta</th><th style={{ textAlign: 'right' }}>Acciones</th></tr>
</thead>
<tbody>
{datos?.items.map((r) => (
<tr key={r.reactivoId}>{esAdmin && <td><input aria-label={`Seleccionar ${r.clave}`} style={{ width: '18px', height: '18px' }} type="checkbox" checked={seleccion.has(r.reactivoId)} disabled={!elegible(r)} onChange={(e) => marcar(r, e.target.checked)} /></td>}<td><strong>{r.clave}</strong></td><td>{r.area}</td><td>{r.grado ?? <span style={{ color: 'var(--sbr-suave)' }}>Sin grado</span>}</td><td><span className="sbr-chip" style={CHIP_ESTATUS[r.estatusId]}>{r.estatus}</span>{r.vecesUtilizado > 0 && <>{' '}<span className="sbr-chip" style={{ background: 'var(--sbr-mor-f)', color: 'var(--sbr-mor)' }}>Utilizado</span></>}</td><td>{r.numRespuestas} · {r.numCorrectas} {r.numCorrectas === 1 ? 'correcta' : 'correctas'}</td><td>{r.tieneImagen ? 'Sí' : 'No'}</td><td>{r.vecesUtilizado}</td><td>{r.registro}</td><td>{fecha(r.fechaCreacion)}</td><td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>{<Link aria-label={`Ver detalle de ${r.clave}`} className="sbr-act" to={`/reactivos/${r.reactivoId}`}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z" /><circle cx="12" cy="12" r="3" /></svg>Ver</Link>}{r.enExamenVigente
  ? <span className="sbr-act sbr-act-quieto" title="Utilizado en una evaluación vigente"><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><rect height="10" rx="2" width="16" x="4" y="11" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></svg>Solo lectura</span>
  : sesion && puedeEditar(r, sesion.roles) && <Link aria-label={`Editar ${r.clave}`} className="sbr-act" to={`/sbr/reactivos/${r.reactivoId}/editar`}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><path d="M12 20h9" /><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z" /></svg>Editar</Link>}{esAdmin && puedeEnviarARevision(r) && <Link aria-label={`Enviar ${r.clave} a revisión par`} className="sbr-act" to="/sbr/asignaciones/revision-par" state={{ reactivos: [[r.reactivoId, r.clave]] }}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><path d="m22 2-7 20-4-9-9-4Z" /><path d="M22 2 11 13" /></svg>Revisión par</Link>}{esAdmin && puedeEnviarAJueces(r) && <Link aria-label={`Enviar ${r.clave} a jueceo`} className="sbr-act" to="/sbr/asignaciones" state={{ reactivos: [[r.reactivoId, r.clave]] }}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><path d="m22 2-7 20-4-9-9-4Z" /><path d="M22 2 11 13" /></svg>Jueceo</Link>}</td></tr>
))}
{datos && datos.items.length === 0 && <tr><td colSpan={esAdmin ? 11 : 10} style={{ color: 'var(--sbr-suave)' }}>No hay reactivos con esos filtros.</td></tr>}
</tbody>
</table>
</div>
{datos && datos.total > 0 && (
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '14px 16px' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>Mostrando {num(desde)}–{num(hasta)} de {num(datos.total)}</span>
<nav aria-label="Paginación" style={{ display: 'flex', gap: '6px' }}><a aria-label="Página anterior" className="sbr-pg" href="#" onClick={irA(pagina - 1)}>‹</a>{paginasVisibles(pagina, totalPaginas).map((p, i) => p === null
  ? <span key={`salto-${i}`} className="sbr-pg" style={{ border: '0px', background: 'transparent' }}>…</span>
  : p === pagina
    ? <a key={p} aria-current="page" className="sbr-pg" href="#" onClick={irA(p)} style={{ background: 'var(--sbr-prim)', color: '#FFFFFF', borderColor: 'var(--sbr-prim)' }}>{p}</a>
    : <a key={p} className="sbr-pg" href="#" onClick={irA(p)}>{p}</a>)}<a aria-label="Página siguiente" className="sbr-pg" href="#" onClick={irA(pagina + 1)}>›</a></nav>
</div>
)}
</section>
{datos?.truncado && <p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-av)' }}>La búsqueda por texto se limitó a los primeros candidatos. Refine los filtros para ver todos los resultados.</p>}
<p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)' }}>La búsqueda por texto se realiza sobre el contenido descifrado de los reactivos que tu rol puede consultar.</p></main>
    </>
  )
}
