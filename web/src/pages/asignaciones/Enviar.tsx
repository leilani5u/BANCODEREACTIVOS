import { useEffect, useState, type FormEvent } from 'react'
import { useLocation } from 'react-router-dom'
import { api, ApiError } from '../../api'
import type { Pagina, ReactivoResumen, ResumenAsignaciones, RolResumen, UsuarioResumen } from '../../tipos'
import Plegable from '../../Plegable'

const TAMANO = 20
const MAX_REACTIVOS = 200
const MAX_JUECES = 50

const hoy = () => {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

const nombreJuez = (u: UsuarioResumen) => [u.nombre, u.apellidoPaterno, u.apellidoMaterno].filter(Boolean).join(' ')

/** Envío de reactivos a jueces (RF-10, CU-02): RN-03 solo admite Registrado o En evaluación. */
export default function Enviar() {
  const [estatusId, setEstatusId] = useState('1')
  const [clave, setClave] = useState('')
  const [claveAplicada, setClaveAplicada] = useState('')
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoResumen> | null>(null)
  const [cargando, setCargando] = useState(true)

  const [jueces, setJueces] = useState<UsuarioResumen[]>([])
  /** Los reactivos elegidos se conservan al cambiar de página o de filtro. Pueden llegar ya elegidos desde el listado de reactivos. */
  const { state } = useLocation() as { state: { reactivos?: [number, string][] } | null }
  const [reactivos, setReactivos] = useState<Map<number, string>>(() => new Map(state?.reactivos ?? []))
  const [juecesSel, setJuecesSel] = useState<Set<number>>(new Set())
  const [fechaLimite, setFechaLimite] = useState('')

  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [resumen, setResumen] = useState<ResumenAsignaciones | null>(null)
  const [recarga, setRecarga] = useState(0)
  /** Pares "reactivoId:juezId" que ya existen en el ciclo vigente (RN-04): no se ofrecen para evitar el rechazo. */
  const [vigentes, setVigentes] = useState<Set<string>>(new Set())

  useEffect(() => {
    let vigente = true
    api
      .get<RolResumen[]>('/api/admin/roles')
      .then((roles) => {
        const juez = roles.find((r) => r.clave === 'JUEZ')
        if (!juez) throw new Error('No existe el rol JUEZ.')
        return api.get<Pagina<UsuarioResumen>>(`/api/admin/usuarios?rolId=${juez.rolId}&activo=true&tamano=100`)
      })
      .then((p) => vigente && setJueces(p.items))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la lista de jueces.'))
    return () => {
      vigente = false
    }
  }, [])

  useEffect(() => {
    let vigente = true
    setCargando(true)
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO), estatusId })
    if (claveAplicada) q.set('clave', claveAplicada)
    api
      .get<Pagina<ReactivoResumen>>(`/api/reactivos?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar los reactivos.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [estatusId, claveAplicada, pagina, recarga])

  const idsSeleccionados = [...reactivos.keys()]
  const clavesIds = idsSeleccionados.join(',')
  useEffect(() => {
    if (!clavesIds) return
    let vigente = true
    const q = clavesIds.split(',').map((id) => `reactivoIds=${id}`).join('&')
    api
      .get<{ reactivoId: number; juezId: number }[]>(`/api/asignaciones/vigentes?${q}`)
      .then((filas) => vigente && setVigentes(new Set(filas.map((f) => `${f.reactivoId}:${f.juezId}`))))
      .catch(() => vigente && setVigentes(new Set()))   // sin el dato se ofrecen todos; la API sigue rechazando los repetidos
    return () => {
      vigente = false
    }
  }, [clavesIds, recarga])

  /** Cuántos de los reactivos elegidos ya tiene este juez. */
  const yaTiene = (juezId: number) =>
    reactivos.size === 0 ? 0 : idsSeleccionados.filter((id) => vigentes.has(`${id}:${juezId}`)).length
  const tieneTodos = (juezId: number) => reactivos.size > 0 && yaTiene(juezId) === reactivos.size
  const juecesEfectivos = [...juecesSel].filter((id) => !tieneTodos(id))
  const asignacionesNuevas = juecesEfectivos.reduce((n, id) => n + reactivos.size - yaTiene(id), 0)

  function alternarReactivo(r: ReactivoResumen) {
    const nuevo = new Map(reactivos)
    if (nuevo.has(r.reactivoId)) nuevo.delete(r.reactivoId)
    else nuevo.set(r.reactivoId, r.clave)
    setReactivos(nuevo)
  }

  function alternarJuez(id: number) {
    const nuevo = new Set(juecesSel)
    if (nuevo.has(id)) nuevo.delete(id)
    else nuevo.add(id)
    setJuecesSel(nuevo)
  }

  function buscar(e: FormEvent) {
    e.preventDefault()
    setPagina(1)
    setClaveAplicada(clave.trim())
  }

  async function enviar() {
    setError('')
    setErrores({})
    setResumen(null)
    const locales: Record<string, string[]> = {}
    if (reactivos.size === 0) locales.reactivoIds = ['Seleccione al menos un reactivo.']
    if (reactivos.size > MAX_REACTIVOS) locales.reactivoIds = [`Se admiten hasta ${MAX_REACTIVOS} reactivos por envío.`]
    if (juecesSel.size === 0) locales.juezIds = ['Seleccione al menos un juez.']
    else if (juecesEfectivos.length === 0) locales.juezIds = ['Los jueces elegidos ya tienen asignados esos reactivos.']
    if (juecesSel.size > MAX_JUECES) locales.juezIds = [`Se admiten hasta ${MAX_JUECES} jueces por envío.`]
    if (fechaLimite && fechaLimite < hoy()) locales.fechaLimite = ['La fecha límite no puede ser anterior a hoy.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    setEnviando(true)
    try {
      // Cada juez recibe solo los reactivos que aún no tiene: así no se piden pares que la regla RN-04 rechazaría.
      const r: ResumenAsignaciones = { exitosas: 0, fallidas: 0, resultados: [] }
      for (const juezId of juecesEfectivos) {
        const faltan = idsSeleccionados.filter((id) => !vigentes.has(`${id}:${juezId}`))
        const parcial = await api.post<ResumenAsignaciones>('/api/asignaciones', {
          reactivoIds: faltan,
          juezIds: [juezId],
          fechaLimite: fechaLimite || null,
        })
        r.exitosas += parcial.exitosas
        r.fallidas += parcial.fallidas
        r.resultados.push(...parcial.resultados)
      }
      setResumen(r)
      // Lo asignado con éxito sale de la selección; lo fallido queda para corregirlo y reintentar.
      const fallidos = new Set(r.resultados.filter((x) => !x.exito).map((x) => x.reactivoId))
      setReactivos(new Map([...reactivos].filter(([id]) => fallidos.has(id))))
      setRecarga((n) => n + 1)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setErrores(err.errores ?? {})
      } else setError('No se pudo enviar a los jueces.')
    } finally {
      setEnviando(false)
    }
  }

  const msg = (campo: string) => errores[campo]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const claveDe = (id: number) => reactivos.get(id) ?? datos?.items.find((r) => r.reactivoId === id)?.clave ?? `#${id}`
  const juezDe = (id: number) => { const j = jueces.find((x) => x.usuarioId === id); return j ? nombreJuez(j) : `#${id}` }

  return (
    <div className="dos-columnas">
      <div>
        <h2>1. Reactivos</h2>
        <Plegable>
        <form className="filtros tarjeta" onSubmit={buscar}>
          <label>Estatus
            <select value={estatusId} onChange={(e) => { setPagina(1); setEstatusId(e.target.value) }}>
              <option value="1">Registrado (nuevo ciclo)</option>
              <option value="2">En evaluación (agregar jueces)</option>
            </select>
          </label>
          <label>Clave (prefijo)<input value={clave} onChange={(e) => setClave(e.target.value)} /></label>
          <div className="acciones"><button type="submit">Buscar</button></div>
        </form>
        </Plegable>

        <div className="tabla-contenedor">
          <table className="tabla">
            <thead><tr><th></th><th>Clave</th><th>Área</th><th>Estatus</th></tr></thead>
            <tbody>
              {datos?.items.map((r) => (
                <tr key={r.reactivoId}>
                  <td>
                    <input type="checkbox" className="casilla-tabla" checked={reactivos.has(r.reactivoId)}
                      onChange={() => alternarReactivo(r)} aria-label={`Seleccionar ${r.clave}`} />
                  </td>
                  <td>{r.clave}</td><td>{r.area}</td>
                  <td><span className={`insignia estatus-${r.estatusId}`}>{r.estatus}</span></td>
                </tr>
              ))}
              {datos && datos.items.length === 0 && <tr><td colSpan={4} className="suave">No hay reactivos disponibles para enviar.</td></tr>}
            </tbody>
          </table>
        </div>
        {cargando && <p className="suave">Cargando…</p>}
        {datos && datos.total > 0 && (
          <div className="paginacion">
            <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
            <span>Página {pagina} de {totalPaginas}</span>
            <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
          </div>
        )}
        {msg('reactivoIds')}
      </div>

      <div>
        <h2>2. Jueces</h2>
        <div className="tarjeta lista-jueces">
          {jueces.length === 0 && <p className="suave">No hay jueces activos.</p>}
          {jueces.map((j) => (
            <label key={j.usuarioId} className="casilla">
              <input type="checkbox" checked={juecesSel.has(j.usuarioId) && !tieneTodos(j.usuarioId)}
                disabled={tieneTodos(j.usuarioId)} onChange={() => alternarJuez(j.usuarioId)} />
              {nombreJuez(j)} <span className="suave">({j.nombreUsuario})</span>
              {tieneTodos(j.usuarioId) && <span className="suave"> · ya tiene {reactivos.size === 1 ? 'este reactivo' : 'todos los reactivos elegidos'}</span>}
              {!tieneTodos(j.usuarioId) && yaTiene(j.usuarioId) > 0 &&
                <span className="suave"> · ya tiene {yaTiene(j.usuarioId)} de {reactivos.size}; se le enviarán los demás</span>}
            </label>
          ))}
        </div>
        {msg('juezIds')}

        <h2>3. Fecha límite (opcional)</h2>
        <label>
          <input type="date" min={hoy()} value={fechaLimite} onChange={(e) => setFechaLimite(e.target.value)} />
        </label>
        {msg('fechaLimite')}

        <div className="tarjeta resumen-envio">
          <p><strong>{reactivos.size}</strong> reactivo(s) × <strong>{juecesEfectivos.length}</strong> juez(ces) = <strong>{asignacionesNuevas}</strong> asignación(es) nueva(s)</p>
          {error && <p className="error" role="alert">{error}</p>}
          <button type="button" disabled={enviando} onClick={enviar}>{enviando ? 'Enviando…' : 'Enviar a jueces'}</button>
        </div>

        {resumen && (
          <div className="tarjeta" role="status">
            <p><strong>{resumen.exitosas}</strong> asignación(es) creada(s)
              {resumen.fallidas > 0 && <>, <strong className="error">{resumen.fallidas}</strong> con error</>}.</p>
            {resumen.fallidas > 0 && (
              <ul className="errores-envio">
                {resumen.resultados.filter((x) => !x.exito).map((x) => (
                  <li key={`${x.reactivoId}-${x.juezId}`}>{claveDe(x.reactivoId)} → {juezDe(x.juezId)}: {x.error}</li>
                ))}
              </ul>
            )}
          </div>
        )}
      </div>
    </div>
  )
}
