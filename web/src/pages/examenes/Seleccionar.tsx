import { Fragment, useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import type { Area, Pagina, ReactivoDisponible, ResumenSeleccion } from '../../tipos'
import ResultadosReactivo from '../ResultadosReactivo'
import Plegable from '../../Plegable'

const TAMANO = 20

interface Filtros {
  clave: string
  areaId: string
  puntuacionMin: string
  puntuacionMax: string
  dificultadMin: string
  dificultadMax: string
  ordenarPor: string
  descendente: boolean
}

const iniciales: Filtros = {
  clave: '', areaId: '', puntuacionMin: '', puntuacionMax: '', dificultadMin: '', dificultadMax: '', ordenarPor: 'clave', descendente: false,
}

function consulta(f: Filtros, pagina: number) {
  const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO), ordenarPor: f.ordenarPor })
  if (f.descendente) q.set('descendente', 'true')
  for (const k of ['clave', 'areaId', 'puntuacionMin', 'puntuacionMax', 'dificultadMin', 'dificultadMax'] as const) {
    if (f[k].trim()) q.set(k, f[k].trim())
  }
  return q.toString()
}

/** Pantalla de selección del Diseñador (RF-18, CU-05): solo reactivos Evaluados que no están en otra evaluación vigente. */
export default function Seleccionar() {
  const { id } = useParams()
  const [areas, setAreas] = useState<Area[]>([])
  const [borrador, setBorrador] = useState<Filtros>(iniciales)
  const [aplicados, setAplicados] = useState<Filtros>(iniciales)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoDisponible> | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')

  const [seleccion, setSeleccion] = useState<Map<number, string>>(new Map())
  const [verResultados, setVerResultados] = useState<number | null>(null)
  const [enviando, setEnviando] = useState(false)
  const [resumen, setResumen] = useState<ResumenSeleccion | null>(null)
  const [recarga, setRecarga] = useState(0)

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then(setAreas).catch(() => setAreas([]))
  }, [])

  useEffect(() => {
    let vigente = true
    setCargando(true)
    api
      .get<Pagina<ReactivoDisponible>>(`/api/reactivos/disponibles?${consulta(aplicados, pagina)}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar los reactivos disponibles.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [aplicados, pagina, recarga])

  const campo = (k: keyof Filtros) => (e: { target: { value: string } }) => setBorrador({ ...borrador, [k]: e.target.value })

  function buscar(e: FormEvent) {
    e.preventDefault()
    setPagina(1)
    setAplicados(borrador)
  }

  function alternar(r: ReactivoDisponible) {
    const nuevo = new Map(seleccion)
    if (nuevo.has(r.reactivoId)) nuevo.delete(r.reactivoId)
    else nuevo.set(r.reactivoId, r.clave)
    setSeleccion(nuevo)
  }

  async function confirmar() {
    setError('')
    setResumen(null)
    if (seleccion.size === 0) {
      setError('Seleccione al menos un reactivo.')
      return
    }
    setEnviando(true)
    try {
      const r = await api.post<ResumenSeleccion>(`/api/examenes/${id}/reactivos`, { reactivoIds: [...seleccion.keys()] })
      setResumen(r)
      // Lo agregado sale de la selección (y de la lista, que ya no lo ofrece); lo rechazado queda a la vista.
      const fallidos = new Set(r.resultados.filter((x) => !x.exito).map((x) => x.reactivoId))
      setSeleccion(new Map([...seleccion].filter(([rid]) => fallidos.has(rid))))
      setRecarga((n) => n + 1)
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'No se pudieron agregar los reactivos.')
    } finally {
      setEnviando(false)
    }
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const claveDe = (rid: number) => seleccion.get(rid) ?? `#${rid}`

  return (
    <section>
      <div className="encabezado">
        <h1>Seleccionar reactivos</h1>
        <Link to={`/examenes/${id}`} className="boton secundario-enlace">Volver a la evaluación</Link>
      </div>
      <p className="suave">Solo aparecen reactivos Evaluados que no forman parte de otra evaluación vigente.</p>

      <Plegable>
      <form className="filtros tarjeta" onSubmit={buscar}>
        <label>Clave (prefijo)<input value={borrador.clave} onChange={campo('clave')} /></label>
        <label>Área
          <select value={borrador.areaId} onChange={campo('areaId')}>
            <option value="">Todas</option>
            {areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}
          </select>
        </label>
        <label>Puntuación mín.<input type="number" min={0} max={10} step={0.1} value={borrador.puntuacionMin} onChange={campo('puntuacionMin')} /></label>
        <label>Puntuación máx.<input type="number" min={0} max={10} step={0.1} value={borrador.puntuacionMax} onChange={campo('puntuacionMax')} /></label>
        <label>Dificultad mín.<input type="number" min={1} max={5} step={0.1} value={borrador.dificultadMin} onChange={campo('dificultadMin')} /></label>
        <label>Dificultad máx.<input type="number" min={1} max={5} step={0.1} value={borrador.dificultadMax} onChange={campo('dificultadMax')} /></label>
        <label>Ordenar por
          <select value={borrador.ordenarPor} onChange={campo('ordenarPor')}>
            <option value="clave">Clave</option>
            <option value="puntuacion">Puntuación</option>
            <option value="dificultad">Dificultad</option>
            <option value="usos">Veces utilizado</option>
          </select>
        </label>
        <label className="casilla">
          <input type="checkbox" checked={borrador.descendente} onChange={(e) => setBorrador({ ...borrador, descendente: e.target.checked })} />
          Descendente
        </label>
        <div className="acciones">
          <button type="submit">Buscar</button>
          <button type="button" className="secundario" onClick={() => { setBorrador(iniciales); setPagina(1); setAplicados(iniciales) }}>Limpiar</button>
        </div>
      </form>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th></th><th>Clave</th><th>Área</th><th>Puntuación</th><th>Dificultad</th><th>Jueces</th><th>Usos</th><th></th></tr>
          </thead>
          <tbody>
            {datos?.items.map((r) => (
              <Fragment key={r.reactivoId}>
                <tr>
                  <td>
                    <input type="checkbox" className="casilla-tabla" checked={seleccion.has(r.reactivoId)}
                      onChange={() => alternar(r)} aria-label={`Seleccionar ${r.clave}`} />
                  </td>
                  <td>{r.clave}</td>
                  <td>{r.area}</td>
                  <td>{r.puntuacionPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{r.dificultadPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{r.juecesConcluidos}</td>
                  <td>{r.vecesUtilizado}</td>
                  <td>
                    <button type="button" className="secundario" onClick={() => setVerResultados(verResultados === r.reactivoId ? null : r.reactivoId)}>
                      {verResultados === r.reactivoId ? 'Ocultar' : 'Resultados'}
                    </button>
                  </td>
                </tr>
                {verResultados === r.reactivoId && (
                  <tr><td colSpan={8}><ResultadosReactivo reactivoId={r.reactivoId} /></td></tr>
                )}
              </Fragment>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={8} className="suave">No hay reactivos disponibles con esos filtros.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total} disponibles</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
        </div>
      )}

      <div className="tarjeta resumen-envio">
        <p><strong>{seleccion.size}</strong> reactivo(s) seleccionado(s)</p>
        <button type="button" disabled={enviando || seleccion.size === 0} onClick={confirmar}>
          {enviando ? 'Agregando…' : 'Agregar a la evaluación'}
        </button>
      </div>

      {resumen && (
        <div className="tarjeta" role="status">
          <p><strong>{resumen.exitosos}</strong> agregado(s)
            {resumen.fallidos > 0 && <>, <strong className="error">{resumen.fallidos}</strong> rechazado(s)</>}.</p>
          {resumen.fallidos > 0 && (
            <ul className="errores-envio">
              {resumen.resultados.filter((x) => !x.exito).map((x) => <li key={x.reactivoId}>{claveDe(x.reactivoId)}: {x.error}</li>)}
            </ul>
          )}
        </div>
      )}
    </section>
  )
}
