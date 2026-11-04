import { useEffect, useState, type MouseEvent } from 'react'
import { Link } from 'react-router-dom'
import { api, ApiError, descargar } from '../../api'
import type { BitacoraEntrada, Pagina, UsuarioResumen } from '../../tipos'
import css from '../estilos/Bitacora.css?inline'
import { CHIP, CHIP_ACCION, fechaHora, num, paginasVisibles } from '../formato'
import { nombreUsuario, valorLegible, nombreAccion } from '../valoresBitacora'

const TAMANO = 50
const ACCIONES = ['INSERT', 'UPDATE', 'DELETE', 'ASIGNACION', 'ESTATUS', 'SELECCION_EXAMEN', 'QUITAR_EXAMEN', 'ORDEN_EXAMEN', 'ROTACION_LLAVE', 'DESCIFRAR_BITACORA', 'EXPORTAR_BITACORA']

interface Filtros { reactivoClave: string; usuarioId: string; accion: string; desde: string; hasta: string }
const vacios: Filtros = { reactivoClave: '', usuarioId: '', accion: '', desde: '', hasta: '' }

function consulta(f: Filtros, descifrar: boolean, extra: Record<string, string>) {
  const q = new URLSearchParams(extra)
  for (const k of Object.keys(vacios) as (keyof Filtros)[]) if (f[k].trim()) q.set(k, f[k].trim())
  if (descifrar) q.set('descifrar', 'true')
  return q.toString()
}

/** Pantalla del diseño: design/static/Bitacora.html (marcado y estilos sin cambios), con GET /api/bitacora (RF-21, RF-22, CU-07). */
export default function Bitacora() {
  const [filtrosAbiertos, setFiltrosAbiertos] = useState(false)
  const [usuarios, setUsuarios] = useState<UsuarioResumen[]>([])
  const [borrador, setBorrador] = useState<Filtros>(vacios)
  const [aplicados, setAplicados] = useState<Filtros>(vacios)
  const [descifrar, setDescifrar] = useState(false)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<BitacoraEntrada> | null>(null)
  const [error, setError] = useState('')
  const [exportando, setExportando] = useState(false)

  useEffect(() => {
    api.get<Pagina<UsuarioResumen>>('/api/admin/usuarios?tamano=100').then((p) => setUsuarios(p.items)).catch(() => setUsuarios([]))
  }, [])

  useEffect(() => {
    let vigente = true
    api.get<Pagina<BitacoraEntrada>>(`/api/bitacora?${consulta(aplicados, descifrar, { pagina: String(pagina), tamano: String(TAMANO) })}`)
      .then((d) => { if (vigente) { setDatos(d); setError('') } })
      .catch((e) => {
        if (!vigente) return
        const campos = e instanceof ApiError && e.errores ? Object.values(e.errores).flat() : []
        setError([e instanceof Error ? e.message : 'No se pudo cargar la bitácora.', ...campos].join(' '))
      })
    return () => { vigente = false }
  }, [aplicados, descifrar, pagina])

  const porId = new Map(usuarios.map((u) => [u.usuarioId, u]))
  const campo = (k: keyof Filtros) => (e: { target: { value: string } }) => setBorrador({ ...borrador, [k]: e.target.value })
  const filtrar = () => { setPagina(1); setAplicados(borrador) }
  const limpiar = () => { setBorrador(vacios); setPagina(1); setAplicados(vacios) }

  function alternarDescifrado() {
    if (!descifrar && !window.confirm('Descifrar muestra contenido de reactivos y deja constancia del acceso en la bitácora. ¿Continuar?')) return
    setPagina(1)
    setDescifrar(!descifrar)
  }

  async function exportar(formato: 'csv' | 'xlsx') {
    if (descifrar && !window.confirm('La exportación incluirá contenido descifrado y quedará registrada en la bitácora. ¿Continuar?')) return
    setExportando(true)
    setError('')
    try {
      await descargar(`/api/bitacora/exportar?${consulta(aplicados, descifrar, { formato })}`, `bitacora.${formato}`)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo exportar la bitácora.')
    } finally {
      setExportando(false)
    }
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const desde = datos && datos.total > 0 ? (pagina - 1) * datos.tamano + 1 : 0
  const hasta = datos ? desde + datos.items.length - (datos.items.length ? 1 : 0) : 0
  const irA = (p: number) => (e: MouseEvent) => {
    e.preventDefault()
    if (p >= 1 && p <= totalPaginas && p !== pagina) setPagina(p)
  }

  return (
    <>
      <title>Bitácora · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to="/sbr">Inicio</Link> / Bitácora</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Consulta de bitácora</h2><p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Registro de solo inserción: una fila por campo modificado.</p></div>
<div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}><button className="sbr-btn sbr-btn-g sbr-ico-cerrar" type="button" onClick={alternarDescifrado}>{descifrar ? 'Ocultar contenido descifrado' : 'Mostrar contenido descifrado'}</button><button className="sbr-btn sbr-btn-s sbr-ico-bajar" type="button" disabled={exportando} onClick={() => exportar('csv')}>Exportar CSV</button><button className="sbr-btn sbr-btn-s sbr-ico-bajar" type="button" disabled={exportando} onClick={() => exportar('xlsx')}>Exportar Excel</button></div>
</div>
<button className="sbr-btn sbr-btn-s sbr-ico-filtro sbr-filtro-btn" type="button" aria-expanded={filtrosAbiertos} aria-controls="sbr-filtros" onClick={() => setFiltrosAbiertos(!filtrosAbiertos)}>{filtrosAbiertos ? 'Ocultar filtros' : 'Filtros'}</button>
<section aria-label="Filtros" id="sbr-filtros" className={`sbr-card sbr-filtros${filtrosAbiertos ? ' abierto' : ''}`} style={{ padding: '20px', display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))', gap: '16px', alignItems: 'end' }}>
<label className="sbr-fld">Reactivo<input placeholder="Clave" type="text" value={borrador.reactivoClave} onChange={campo('reactivoClave')} /></label>
<label className="sbr-fld">Usuario<select value={borrador.usuarioId} onChange={campo('usuarioId')}><option value="">Todos</option>{usuarios.map((u) => <option key={u.usuarioId} value={u.usuarioId}>{nombreUsuario(u)}</option>)}</select></label>
<label className="sbr-fld">Acción<select value={borrador.accion} onChange={campo('accion')}><option value="">Todas</option>{ACCIONES.map((a) => <option key={a} value={a}>{nombreAccion(a)}</option>)}</select></label>
<label className="sbr-fld">Desde<input type="date" value={borrador.desde} onChange={campo('desde')} /></label>
<label className="sbr-fld">Hasta<input type="date" value={borrador.hasta} onChange={campo('hasta')} /></label>
<div style={{ display: 'flex', gap: '8px' }}><button className="sbr-btn sbr-btn-p sbr-ico-buscar" style={{ flex: '1 1 0%' }} type="button" onClick={() => { filtrar(); setFiltrosAbiertos(false) }}>Filtrar</button><button className="sbr-btn sbr-btn-g sbr-ico-limpiar" type="button" onClick={limpiar}>Limpiar</button></div>
</section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</p>}
<section className="sbr-card" style={{ overflow: 'hidden' }}>
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead>
<tr><th>Fecha y hora</th><th>Usuario</th><th>Acción</th><th>Entidad</th><th>Reactivo</th><th>Campo</th><th style={{ minWidth: '260px' }}>Valor anterior → nuevo</th><th>Equipo</th></tr>
</thead>
<tbody>
{datos?.items.map((b) => {
  const ant = valorLegible(b.campo, b.valorAnterior, porId)
  const nuevo = valorLegible(b.campo, b.valorNuevo, porId)
  const usuario = b.usuarioId !== null ? porId.get(b.usuarioId) : undefined
  const descifrado = descifrar && (b.valorAnteriorDescifrado !== null || b.valorNuevoDescifrado !== null)
  return (
<tr key={b.bitacoraId}><td style={{ whiteSpace: 'nowrap' }}>{fechaHora(b.fechaHora, true)}</td><td>{usuario ? nombreUsuario(usuario) : b.usuario ?? '—'}</td><td><span className="sbr-chip" style={CHIP_ACCION[b.accion] ?? CHIP.gris}>{nombreAccion(b.accion)}</span></td><td>{b.entidad}</td><td>{b.reactivoClave ? <strong>{b.reactivoClave}</strong> : '—'}</td><td>{b.campo ?? '—'}</td>{descifrado
  ? <td style={{ lineHeight: '1.6' }}><span className="sbr-old">{b.valorAnteriorDescifrado ?? '—'}</span><br />→ <span className="sbr-new">{b.valorNuevoDescifrado ?? '—'}</span>
<div style={{ fontSize: '12px', color: 'var(--sbr-suave)', marginTop: '4px', display: 'flex', gap: '6px', alignItems: 'center' }}><svg aria-hidden="true" fill="none" height="14" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="14"><rect height="10" rx="2" width="16" x="4" y="11" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></svg>Descifrado para tu rol</div>
</td>
  : ant.tipo !== 'texto' || nuevo.tipo !== 'texto'
    ? <td><span className="sbr-mono" title={b.valorAnterior ?? undefined}>{ant.texto}</span> → <span className="sbr-mono" title={b.valorNuevo ?? undefined}>{nuevo.texto}</span>
<div style={{ fontSize: '12px', color: 'var(--sbr-suave)', marginTop: '4px' }}>{ant.tipo === 'huella' || nuevo.tipo === 'huella' ? (b.campo?.includes('Imagen') ? 'Imagen reemplazada (solo se registra la huella)' : 'Solo se registra la huella') : descifrar ? (b.estadoDescifrado ?? 'Cifrado') : 'Contenido cifrado'}</div>
</td>
    : <td><span className="sbr-old">{ant.texto}</span> → <span className="sbr-new">{nuevo.texto}</span></td>}<td className="sbr-mono">{b.equipo ?? '—'}</td></tr>
  )
})}
{datos && datos.items.length === 0 && <tr><td colSpan={8} style={{ color: 'var(--sbr-suave)' }}>No hay registros con esos filtros.</td></tr>}
</tbody>
</table>
</div>
{datos && datos.total > 0 && (
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '14px 16px' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>Mostrando {num(desde)}–{num(hasta)} de {num(datos.total)} registros</span>
<nav aria-label="Paginación" style={{ display: 'flex', gap: '6px' }}><a aria-label="Página anterior" className="sbr-pg" href="#" onClick={irA(pagina - 1)}>‹</a>{paginasVisibles(pagina, totalPaginas).map((p, i) => p === null
  ? <span key={`salto-${i}`} className="sbr-pg" style={{ border: '0px', background: 'transparent' }}>…</span>
  : p === pagina
    ? <a key={p} aria-current="page" className="sbr-pg" href="#" onClick={irA(p)} style={{ background: 'var(--sbr-prim)', color: '#FFFFFF', borderColor: 'var(--sbr-prim)' }}>{p}</a>
    : <a key={p} className="sbr-pg" href="#" onClick={irA(p)}>{p}</a>)}<a aria-label="Página siguiente" className="sbr-pg" href="#" onClick={irA(pagina + 1)}>›</a></nav>
</div>
)}
</section>
</main>
    </>
  )
}
