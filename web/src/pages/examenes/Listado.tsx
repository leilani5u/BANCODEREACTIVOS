import { useEffect, useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import { fechaCorta } from '../../fechas'
import { estatusExamen, type ExamenResumen, type Pagina } from '../../tipos'
import Plegable from '../../Plegable'

const TAMANO = 20

/** Listado de evaluaciones. Solo el Diseñador crea; el Administrador consulta (RF-19). */
export default function Listado() {
  const { sesion } = useAuth()
  const [clave, setClave] = useState('')
  const [estatusId, setEstatusId] = useState('')
  const [aplicados, setAplicados] = useState({ clave: '', estatusId: '' })
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ExamenResumen> | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    setCargando(true)
    setError('')
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (aplicados.clave) q.set('clave', aplicados.clave)
    if (aplicados.estatusId) q.set('estatusId', aplicados.estatusId)
    api
      .get<Pagina<ExamenResumen>>(`/api/examenes?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el listado.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [aplicados, pagina])

  function buscar(e: FormEvent) {
    e.preventDefault()
    setPagina(1)
    setAplicados({ clave: clave.trim(), estatusId })
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1

  return (
    <section>
      <div className="encabezado">
        <h1>Evaluaciones</h1>
        {sesion?.rol === 'DISEÑADOR' && <Link to="nueva" className="boton">Nueva evaluación</Link>}
      </div>

      <Plegable>
      <form className="filtros tarjeta" onSubmit={buscar}>
        <label>Clave (prefijo)<input value={clave} onChange={(e) => setClave(e.target.value)} /></label>
        <label>Estatus
          <select value={estatusId} onChange={(e) => setEstatusId(e.target.value)}>
            <option value="">Todos</option>
            {estatusExamen.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}
          </select>
        </label>
        <div className="acciones"><button type="submit">Buscar</button></div>
      </form>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Clave</th><th>Nombre</th><th>Estatus</th><th>Aplicación</th><th>Reactivos</th><th>Creada por</th></tr>
          </thead>
          <tbody>
            {datos?.items.map((x) => (
              <tr key={x.examenId}>
                <td><Link to={String(x.examenId)}>{x.clave}</Link></td>
                <td>{x.nombre}</td>
                <td><span className={`insignia examen-${x.estatusExamenId}`}>{x.estatus}</span></td>
                <td>{fechaCorta(x.fechaAplicacion)}</td>
                <td>{x.numReactivos}</td>
                <td>{x.creadoPor}</td>
              </tr>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={6} className="suave">No hay evaluaciones con esos filtros.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total} evaluaciones</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
        </div>
      )}
    </section>
  )
}
