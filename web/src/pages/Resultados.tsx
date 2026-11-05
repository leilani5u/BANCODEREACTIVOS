import { Fragment, useEffect, useState, type FormEvent } from 'react'
import { api } from '../api'
import type { Area, Pagina, ReactivoDisponible } from '../tipos'
import Plegable from '../Plegable'
import ResultadosReactivo from './ResultadosReactivo'

const TAMANO = 20

/**
 * Resultados de la evaluación de los reactivos (RF-17) para el Diseñador: reactivos evaluados con su puntuación y
 * dificultad promedio; "Ver resultados" abre el detalle por juez. Usa el listado de reactivos evaluados disponibles
 * (el Diseñador no tiene acceso al listado general de reactivos).
 */
export default function Resultados() {
  const [clave, setClave] = useState('')
  const [areaId, setAreaId] = useState('')
  const [aplicado, setAplicado] = useState({ clave: '', areaId: '' })
  const [areas, setAreas] = useState<Area[]>([])
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoDisponible> | null>(null)
  const [abierto, setAbierto] = useState<number | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then(setAreas).catch(() => setAreas([]))
  }, [])

  useEffect(() => {
    let vigente = true
    setCargando(true)
    setError('')
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (aplicado.clave) q.set('clave', aplicado.clave)
    if (aplicado.areaId) q.set('areaId', aplicado.areaId)
    api
      .get<Pagina<ReactivoDisponible>>(`/api/reactivos/disponibles?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el listado.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [aplicado, pagina])

  function buscar(e: FormEvent) {
    e.preventDefault()
    setPagina(1)
    setAbierto(null)
    setAplicado({ clave: clave.trim(), areaId })
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1

  return (
    <section>
      <h1>Resultados</h1>
      <p className="suave">Reactivos evaluados y libres (que no están en una evaluación vigente), con el resultado de cada juez.</p>

      <Plegable>
        <form className="filtros tarjeta" onSubmit={buscar}>
          <label>Clave del reactivo (prefijo)<input value={clave} onChange={(e) => setClave(e.target.value)} /></label>
          <label>Área
            <select value={areaId} onChange={(e) => setAreaId(e.target.value)}>
              <option value="">Todas</option>
              {areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}
            </select>
          </label>
          <div className="acciones"><button type="submit">Buscar</button></div>
        </form>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Reactivo</th><th>Área</th><th>Jueces</th><th>Puntuación</th><th>Dificultad</th><th>Usos</th><th><span className="solo-lector">Acciones</span></th></tr>
          </thead>
          <tbody>
            {datos?.items.map((x) => (
              <Fragment key={x.reactivoId}>
                <tr>
                  <td>{x.clave}{x.extracto && <div className="suave">{x.extracto}</div>}</td>
                  <td>{x.area}</td>
                  <td>{x.juecesConcluidos}</td>
                  <td>{x.puntuacionPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{x.dificultadPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{x.vecesUtilizado}</td>
                  <td>
                    <button type="button" className="secundario" aria-expanded={abierto === x.reactivoId}
                      onClick={() => setAbierto(abierto === x.reactivoId ? null : x.reactivoId)}>
                      {abierto === x.reactivoId ? 'Ocultar' : 'Ver resultados'}
                    </button>
                  </td>
                </tr>
                {abierto === x.reactivoId && (
                  <tr><td colSpan={7}><ResultadosReactivo reactivoId={x.reactivoId} /></td></tr>
                )}
              </Fragment>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={7} className="suave">No hay reactivos evaluados.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => { setAbierto(null); setPagina(pagina - 1) }}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total} reactivos</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => { setAbierto(null); setPagina(pagina + 1) }}>Siguiente</button>
        </div>
      )}
    </section>
  )
}
