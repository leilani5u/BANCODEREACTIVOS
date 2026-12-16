import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import type { AvanceJuez, BitacoraEntrada, MisAvisos, Pagina, PendientesRevision, ReactivosPorArea, ReactivosPorEstatus, ResumenUso, UsuarioResumen } from '../../tipos'
import { RUTA_POR_REVISAR } from '../avisos'
import css from '../estilos/Inicio.css?inline'
import IconoSistema from '../IconoSistema'
import { CHIP, CHIP_ACCION, fecha, fechaHora, hoyIso, num } from '../formato'
import { valorLegible, nombreAccion } from '../valoresBitacora'

const DIAS_PROXIMO = 2
const ACTIVIDAD = 4

function saludo() {
  const h = new Date().getHours()
  return h < 12 ? 'Buenos días' : h < 19 ? 'Buenas tardes' : 'Buenas noches'
}

/** Celda "Próximo vencimiento": vencida en rojo, por vencer (≤ 2 días) en ámbar, si no la fecha sola. */
function Vencimiento({ a }: { a: AvanceJuez }) {
  if (a.vencidoDesde) return <span className="sbr-chip" style={CHIP.rojo}>Vencido {fecha(a.vencidoDesde).slice(0, 5)}</span>
  if (!a.proximoVencimiento) return <>—</>
  const dias = (new Date(a.proximoVencimiento.slice(0, 10)).getTime() - new Date(hoyIso()).getTime()) / 86_400_000
  return dias <= DIAS_PROXIMO ? <span className="sbr-chip" style={CHIP.ambar}>{fecha(a.proximoVencimiento)}</span> : <>{fecha(a.proximoVencimiento)}</>
}

/** Pantalla del diseño: design/static/Inicio.html (marcado y estilos sin cambios), con los reportes (RF-17, RF-23) y la bitácora. */
export default function Inicio() {
  const { sesion } = useAuth()
  const [porEstatus, setPorEstatus] = useState<ReactivosPorEstatus[] | null>(null)
  const [uso, setUso] = useState<ResumenUso | null>(null)
  const [avance, setAvance] = useState<AvanceJuez[] | null>(null)
  const [porArea, setPorArea] = useState<ReactivosPorArea[] | null>(null)
  const [actividad, setActividad] = useState<BitacoraEntrada[] | null>(null)
  const [usuarios, setUsuarios] = useState<Map<number, UsuarioResumen>>(new Map())
  const [pendientes, setPendientes] = useState<PendientesRevision | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    const fallo = (e: unknown) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el resumen.')
    api.get<ReactivosPorEstatus[]>('/api/reportes/reactivos-por-estatus').then((d) => vigente && setPorEstatus(d)).catch(fallo)
    api.get<ResumenUso>('/api/reportes/uso').then((d) => vigente && setUso(d)).catch(fallo)
    api.get<AvanceJuez[]>('/api/reportes/avance-jueces').then((d) => vigente && setAvance(d)).catch(fallo)
    api.get<ReactivosPorArea[]>('/api/reportes/reactivos-por-area').then((d) => vigente && setPorArea(d)).catch(fallo)
    api.get<Pagina<BitacoraEntrada>>(`/api/bitacora?pagina=1&tamano=${ACTIVIDAD}`).then((d) => vigente && setActividad(d.items)).catch(fallo)
    api.get<MisAvisos>('/api/avisos?limite=1').then((d) => vigente && setPendientes(d.pendientes)).catch(() => {})
    api.get<Pagina<UsuarioResumen>>('/api/admin/usuarios?tamano=100')
      .then((p) => vigente && setUsuarios(new Map(p.items.map((u) => [u.usuarioId, u])))).catch(() => {})
    return () => { vigente = false }
  }, [])

  const estatus = (id: number) => porEstatus?.find((e) => e.estatusReactivoId === id)?.total
  const cifra = (n: number | undefined) => (n === undefined ? '…' : num(n))
  // Avance: concluidas entre las asignaciones que siguen vigentes (las canceladas no cuentan).
  const jueces = (avance ?? []).filter((a) => a.asignados - a.cancelados > 0)
  const areas = [...(porArea ?? [])].sort((a, b) => b.total - a.total)
  const maxArea = Math.max(1, ...areas.map((a) => a.total))
  const nombre = (sesion?.nombreUsuario ?? '')

  return (
    <>
      <title>Inicio · Banco de Reactivos</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '28px' }}>
<section style={{ background: '#004B87', color: '#FFFFFF', borderRadius: '4px', padding: '24px 32px', display: 'flex', alignItems: 'center', gap: '24px', flexWrap: 'wrap' }}><span style={{ width: '90px', height: '80px', background: 'rgba(255,255,255,.12)', borderRadius: '4px', display: 'flex', alignItems: 'center', justifyContent: 'center', flex: '0 0 auto' }}><IconoSistema /></span><div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '13px', fontWeight: '700' }}>Banco de Reactivos</p><h2 style={{ margin: '0px', fontSize: '24px' }}>{saludo()}, {nombre}</h2></div></section>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'flex-end', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}><Link className="sbr-btn sbr-btn-s sbr-ico-enviar" to="/sbr/asignaciones">Asignar jueces</Link><Link className="sbr-btn sbr-btn-p" to="/sbr/reactivos/nuevo"><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeWidth="2.4" viewBox="0 0 24 24" width="18"><path d="M12 5v14M5 12h14" /></svg>Registrar reactivo</Link></div>
</div>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</p>}
<section aria-label="Reactivos por estatus" style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '16px' }}><Link className="sbr-card" to="/sbr/reactivos" style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid var(--sbr-acento2)' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Registrados</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(estatus(1))}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Pendientes de revisión par</span></Link><Link className="sbr-card" to={RUTA_POR_REVISAR} style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid #C42B1C' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Por enviar a revisión par</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(pendientes?.porRevisar)}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>{pendientes && pendientes.corregidos > 0 ? `${num(pendientes.corregidos)} ${pendientes.corregidos === 1 ? 'corregido' : 'corregidos'} después de una devolución` : 'Sin asignar a un revisor'}</span></Link><Link className="sbr-card" to="/sbr/reactivos" style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid #4A90C2' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Revisados</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(estatus(5))}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Listos para el Ensamble 0</span></Link><Link className="sbr-card" to="/sbr/reactivos" style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid #7A5BA6' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Piloteados</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(estatus(6))}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Listos para jueceo</span></Link><Link className="sbr-card" to="/sbr/reactivos" style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid #DF9400' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>En jueceo</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(estatus(2))}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Esperan valoración o dictamen</span></Link><Link className="sbr-card" to="/sbr/reactivos" style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid #95B625' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Validados disponibles</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(uso?.disponibles)}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Listos para el Ensamble 1</span></Link><Link className="sbr-card" to="/utilizados" style={{ padding: '20px', textDecoration: 'none', color: 'inherit', display: 'flex', flexDirection: 'column', gap: '10px', borderTop: '4px solid #6D7B93' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)', fontWeight: '700' }}>Utilizados en evaluación</span><span style={{ fontSize: '28px', fontWeight: '700', color: 'var(--sbr-texto)' }}>{cifra(uso?.utilizados)}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Solo lectura</span></Link></section>
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<section className="sbr-card" style={{ flex: '999 1 560px', minWidth: '0px', overflow: 'hidden' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '18px 20px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Avance del jueceo por juez</h3><Link to="/sbr/asignaciones" style={{ fontSize: '14px', fontWeight: '700' }}>Ver seguimiento</Link></div>
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead>
<tr><th>Juez</th><th>Asignados</th><th>Concluidos</th><th style={{ minWidth: '180px' }}>Avance</th><th>Próximo vencimiento</th></tr>
</thead>
<tbody>
{jueces.map((a) => {
  const vigentes = a.asignados - a.cancelados
  const pct = Math.round((100 * a.concluidos) / vigentes)
  return (
<tr key={a.juezUsuarioId}><td><strong>{a.nombreCompleto || a.juez}</strong></td><td>{vigentes}</td><td>{a.concluidos}</td><td>
<div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
<div style={{ flex: '1 1 0%', height: '8px', background: 'var(--sbr-chip)', borderRadius: '4px' }}>
<div style={{ width: `${pct}%`, height: '8px', background: pct === 100 ? '#95B625' : '#004B87', borderRadius: '4px' }} />
</div>
<span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>{pct}%</span></div>
</td><td><Vencimiento a={a} /></td></tr>
  )
})}
{avance && jueces.length === 0 && <tr><td colSpan={5} style={{ color: 'var(--sbr-suave)' }}>Ningún juez tiene asignaciones vigentes.</td></tr>}
</tbody>
</table>
</div>
</section>
<section className="sbr-card" style={{ flex: '1 1 320px', padding: '20px', display: 'flex', flexDirection: 'column', gap: '16px' }}><div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Reactivos por área</h3><Link to="/reportes" style={{ fontSize: '14px', fontWeight: '700' }}>Ver reportes</Link></div>
<div style={{ display: 'flex', flexDirection: 'column', gap: '14px', fontSize: '14px' }}>
{areas.map((a) => (
<div key={a.areaId} style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between' }}><span>{a.area}</span><strong>{num(a.total)}</strong></div>
<div style={{ height: '8px', background: 'var(--sbr-chip)', borderRadius: '4px' }}>
<div style={{ width: `${Math.round((100 * a.total) / maxArea)}%`, height: '8px', background: 'var(--sbr-acento2)', borderRadius: '4px' }} />
</div>
</div>
))}
</div>
</section>
</div>
<section className="sbr-card" style={{ overflow: 'hidden' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', padding: '18px 20px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Actividad reciente</h3><Link to="/sbr/bitacora" style={{ fontSize: '14px', fontWeight: '700' }}>Ver bitácora completa</Link></div>
<div style={{ overflowX: 'auto' }}>
<table className="sbr-tbl">
<thead>
<tr><th>Fecha y hora</th><th>Usuario</th><th>Acción</th><th>Reactivo</th><th>Detalle</th></tr>
</thead>
<tbody>
{actividad?.map((b) => {
  const ant = valorLegible(b.campo, b.valorAnterior, usuarios)
  const nuevo = valorLegible(b.campo, b.valorNuevo, usuarios)
  const usuario = b.usuarioId !== null && usuarios.get(b.usuarioId)
  return (
<tr key={b.bitacoraId}><td>{fechaHora(b.fechaHora)}</td><td>{usuario ? [usuario.nombre, usuario.apellidoPaterno].join(' ') : b.usuario ?? '—'}</td><td><span className="sbr-chip" style={CHIP_ACCION[b.accion] ?? CHIP.gris}>{nombreAccion(b.accion)}</span></td><td>{b.reactivoClave ?? '—'}</td><td>{b.entidad} · {b.campo ?? '—'}: {ant.texto} → {nuevo.texto}</td></tr>
  )
})}
{actividad && actividad.length === 0 && <tr><td colSpan={5} style={{ color: 'var(--sbr-suave)' }}>Sin actividad registrada.</td></tr>}
</tbody>
</table>
</div>
</section>
</main>
    </>
  )
}
