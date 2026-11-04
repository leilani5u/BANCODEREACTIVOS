import { useEffect, useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../api'
import { fechaCorta } from '../fechas'
import type { Pagina, ReactivoUtilizado } from '../tipos'
import Plegable from '../Plegable'

const TAMANO = 20

/** Reactivos utilizados y la evaluación vigente en que se usaron (pantalla "Reactivos utilizados" del EDT 4.2). */
export default function Utilizados() {
  const [clave, setClave] = useState('')
  const [aplicada, setAplicada] = useState('')
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoUtilizado> | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    setCargando(true)
    setError('')
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (aplicada) q.set('clave', aplicada)
    api
      .get<Pagina<ReactivoUtilizado>>(`/api/reactivos/utilizados?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el listado.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [aplicada, pagina])

  function buscar(e: FormEvent) {
    e.preventDefault()
    setPagina(1)
    setAplicada(clave.trim())
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1

  return (
    <section>
      <h1>Reactivos utilizados</h1>

      <Plegable>
      <form className="filtros tarjeta" onSubmit={buscar}>
        <label>Clave del reactivo (prefijo)<input value={clave} onChange={(e) => setClave(e.target.value)} /></label>
        <div className="acciones"><button type="submit">Buscar</button></div>
      </form>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Reactivo</th><th>Evaluación</th><th>Estatus</th><th>#</th><th>Seleccionado</th><th>Por</th></tr>
          </thead>
          <tbody>
            {datos?.items.map((x) => (
              <tr key={`${x.examenId}-${x.reactivoId}`}>
                <td>{x.reactivoClave}</td>
                <td><Link to={`/examenes/${x.examenId}`}>{x.examenClave}</Link> · {x.examenNombre}</td>
                <td><span className="insignia">{x.estatusExamen}</span></td>
                <td>{x.orden ?? '—'}</td>
                <td>{fechaCorta(x.fechaSeleccion)}</td>
                <td>{x.seleccionadoPor}</td>
              </tr>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={6} className="suave">No hay reactivos utilizados.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total} registros</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
        </div>
      )}
    </section>
  )
}
