import { useEffect, useState } from 'react'
import { api } from '../../api'
import { fechaCorta } from '../../fechas'
import { estatusAsignacion, type AsignacionResumen, type Pagina, type RolResumen, type UsuarioResumen } from '../../tipos'
import Plegable from '../../Plegable'

const TAMANO = 20

const nombreJuez = (u: UsuarioResumen) => [u.nombre, u.apellidoPaterno, u.apellidoMaterno].filter(Boolean).join(' ')

/** Seguimiento de las asignaciones: estatus, vencidas y cancelación (pantalla "Seguimiento" del EDT 4.2). */
export default function Seguimiento() {
  const [estatusId, setEstatusId] = useState('')
  const [vencidas, setVencidas] = useState(false)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<AsignacionResumen> | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')
  const [recarga, setRecarga] = useState(0)
  const [reasignando, setReasignando] = useState<AsignacionResumen | null>(null)
  const [jueces, setJueces] = useState<UsuarioResumen[] | null>(null)
  const [nuevoJuez, setNuevoJuez] = useState('')

  useEffect(() => {
    let vigente = true
    setCargando(true)
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (estatusId) q.set('estatusId', estatusId)
    if (vencidas) q.set('vencidas', 'true')
    api
      .get<Pagina<AsignacionResumen>>(`/api/asignaciones?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el seguimiento.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [estatusId, vencidas, pagina, recarga])

  async function cancelar(a: AsignacionResumen) {
    if (!window.confirm(`¿Cancelar la asignación de ${a.clave} a ${a.juez}?`)) return
    setError('')
    try {
      await api.post(`/api/asignaciones/${a.asignacionId}/cancelar`)
      setRecarga((n) => n + 1)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo cancelar la asignación.')
    }
  }

  async function abrirReasignar(a: AsignacionResumen) {
    setError('')
    setNuevoJuez('')
    setReasignando(a)
    if (jueces) return
    try {
      const roles = await api.get<RolResumen[]>('/api/admin/roles')
      const rol = roles.find((r) => r.clave === 'JUEZ')
      if (!rol) throw new Error('No existe el rol JUEZ.')
      setJueces((await api.get<Pagina<UsuarioResumen>>(`/api/admin/usuarios?rolId=${rol.rolId}&activo=true&tamano=100`)).items)
    } catch (e) {
      setReasignando(null)
      setError(e instanceof Error ? e.message : 'No se pudo cargar la lista de jueces.')
    }
  }

  async function reasignar() {
    if (!reasignando || !nuevoJuez) return
    setError('')
    try {
      await api.post(`/api/asignaciones/${reasignando.asignacionId}/reasignar`, { juezId: Number(nuevoJuez) })
      setReasignando(null)
      setRecarga((n) => n + 1)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo reasignar la asignación.')
    }
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1

  return (
    <div>
      <Plegable>
      <div className="filtros tarjeta">
        <label>Estatus
          <select value={estatusId} onChange={(e) => { setPagina(1); setEstatusId(e.target.value) }}>
            <option value="">Todos</option>
            {estatusAsignacion.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}
          </select>
        </label>
        <label className="casilla">
          <input type="checkbox" checked={vencidas} onChange={(e) => { setPagina(1); setVencidas(e.target.checked) }} />
          Solo vencidas
        </label>
      </div>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}

      {reasignando && (
        <div className="tarjeta filtros">
          <label>
            Reasignar {reasignando.clave} (hoy con {reasignando.juez}) a
            <select value={nuevoJuez} onChange={(e) => setNuevoJuez(e.target.value)}>
              <option value="">{jueces ? 'Elija un juez' : 'Cargando jueces…'}</option>
              {jueces?.filter((j) => j.usuarioId !== reasignando.juezUsuarioId).map((j) => (
                <option key={j.usuarioId} value={j.usuarioId}>{nombreJuez(j)} ({j.nombreUsuario})</option>
              ))}
            </select>
          </label>
          <button type="button" disabled={!nuevoJuez} onClick={reasignar}>Reasignar</button>
          <button type="button" className="secundario" onClick={() => setReasignando(null)}>Cerrar</button>
        </div>
      )}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Reactivo</th><th>Ciclo</th><th>Juez</th><th>Estatus</th><th>Asignado</th><th>Límite</th><th>Dificultad</th><th>Puntuación</th><th></th></tr>
          </thead>
          <tbody>
            {datos?.items.map((a) => (
              <tr key={a.asignacionId}>
                <td>{a.clave}</td>
                <td>{a.ciclo}</td>
                <td>{a.juez}</td>
                <td><span className={`insignia asignacion-${a.estatusAsignacionId}`}>{a.estatusAsignacion}</span></td>
                <td>{fechaCorta(a.fechaAsignacion)}</td>
                <td>{fechaCorta(a.fechaLimite)}{a.vencida && <span className="insignia vencida">Vencida</span>}</td>
                <td>{a.dificultad ?? '—'}</td>
                <td>{a.puntuacion?.toFixed(2) ?? '—'}</td>
                <td>
                  {(a.estatusAsignacionId === 1 || a.estatusAsignacionId === 2) && (
                    <>
                      <button type="button" className="secundario" onClick={() => abrirReasignar(a)}>Reasignar</button>{' '}
                      <button type="button" className="secundario" onClick={() => cancelar(a)}>Cancelar</button>
                    </>
                  )}
                </td>
              </tr>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={9} className="suave">No hay asignaciones con esos filtros.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total} asignaciones</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
        </div>
      )}
    </div>
  )
}
