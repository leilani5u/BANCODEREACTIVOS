import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import { estatusReactivo, type Area, type Pagina, type ReactivoResumen } from '../../tipos'
import { puedeEditar, puedeEnviarAJueces } from './reglas'
import Plegable from '../../Plegable'

const TAMANO = 20

interface Filtros {
  clave: string
  areaId: string
  estatusId: string
  usado: string
  texto: string
}

const vacios: Filtros = { clave: '', areaId: '', estatusId: '', usado: '', texto: '' }

const num = (n: number) => n.toLocaleString('es-MX')

function consulta(f: Filtros, pagina: number) {
  const p = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
  if (f.clave.trim()) p.set('clave', f.clave.trim())
  if (f.areaId) p.set('areaId', f.areaId)
  if (f.estatusId) p.set('estatusId', f.estatusId)
  if (f.usado) p.set('usado', f.usado)
  if (f.texto.trim()) p.set('texto', f.texto.trim())
  return p.toString()
}

/** Páginas visibles: primera, última y las vecinas de la actual; null marca un salto ("…"). */
function paginasVisibles(actual: number, total: number): (number | null)[] {
  const set = new Set([1, total, actual - 1, actual, actual + 1].filter((p) => p >= 1 && p <= total))
  const orden = [...set].sort((a, b) => a - b)
  return orden.flatMap((p, i) => (i > 0 && p - orden[i - 1] > 1 ? [null, p] : [p]))
}

const Icono = ({ d }: { d: ReactNode }) => (
  <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{d}</svg>
)
const ICONO_VER = <><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z" /><circle cx="12" cy="12" r="3" /></>
const ICONO_EDITAR = <><path d="M12 20h9" /><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z" /></>
const ICONO_ENVIAR = <><path d="m22 2-7 20-4-9-9-4Z" /><path d="M22 2 11 13" /></>
const ICONO_CANDADO = <><rect x="4" y="11" width="16" height="10" rx="2" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></>

/** Listado y búsqueda de reactivos (RF-08): filtros por metadatos, paginación en el servidor. */
export default function Listado() {
  const { sesion } = useAuth()
  const navegar = useNavigate()
  const esAdmin = sesion?.rol === 'ADMIN'
  const [areas, setAreas] = useState<Area[]>([])
  const [borrador, setBorrador] = useState<Filtros>(vacios)
  const [aplicados, setAplicados] = useState<Filtros>(vacios)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<ReactivoResumen> | null>(null)
  const [error, setError] = useState('')
  const [cargando, setCargando] = useState(true)
  /** Reactivos marcados para enviar a jueces (solo el administrador asigna). Se conservan al cambiar de página. */
  const [seleccion, setSeleccion] = useState<Map<number, string>>(new Map())

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then(setAreas).catch(() => setAreas([]))
  }, [])

  useEffect(() => {
    let vigente = true
    setCargando(true)
    setError('')
    api
      .get<Pagina<ReactivoResumen>>(`/api/reactivos?${consulta(aplicados, pagina)}`)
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

  const elegibles = datos?.items.filter(puedeEnviarAJueces) ?? []
  const todosMarcados = elegibles.length > 0 && elegibles.every((r) => seleccion.has(r.reactivoId))
  function marcarTodos(si: boolean) {
    const m = new Map(seleccion)
    for (const r of elegibles) {
      if (si) m.set(r.reactivoId, r.clave)
      else m.delete(r.reactivoId)
    }
    setSeleccion(m)
  }

  const enviarAJueces = (reactivos: [number, string][]) => navegar('/asignaciones', { state: { reactivos } })

  const campo = (k: keyof Filtros) => (e: { target: { value: string } }) => setBorrador({ ...borrador, [k]: e.target.value })
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const desde = datos && datos.total > 0 ? (pagina - 1) * datos.tamano + 1 : 0
  const hasta = datos ? desde + datos.items.length - (datos.items.length ? 1 : 0) : 0
  const columnas = esAdmin ? 8 : 7

  return (
    <section>
      <div className="encabezado">
        <h1>Banco de reactivos</h1>
        <Link to="nuevo" className="boton">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" aria-hidden="true"><path d="M12 5v14M5 12h14" /></svg>
          Registrar reactivo
        </Link>
      </div>

      <Plegable>
      <form className="filtros tarjeta" aria-label="Filtros" onSubmit={buscar}>
        <label>Clave<input value={borrador.clave} onChange={campo('clave')} placeholder="Ej. MAT-0142" /></label>
        <label>Área
          <select value={borrador.areaId} onChange={campo('areaId')}>
            <option value="">Todas</option>
            {areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}
          </select>
        </label>
        <label>Estatus
          <select value={borrador.estatusId} onChange={campo('estatusId')}>
            <option value="">Todos</option>
            {estatusReactivo.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}
          </select>
        </label>
        <label>Uso
          <select value={borrador.usado} onChange={campo('usado')}>
            <option value="">Todos</option>
            <option value="false">No utilizados</option>
            <option value="true">Utilizados</option>
          </select>
        </label>
        <label>Texto del reactivo<input type="search" value={borrador.texto} onChange={campo('texto')} placeholder="Buscar en contenido" /></label>
        <div className="acciones">
          <button type="submit">Filtrar</button>
          <button type="button" className="fantasma" onClick={limpiar}>Limpiar</button>
        </div>
      </form>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}
      {datos?.truncado && (
        <p className="aviso">La búsqueda por texto se limitó a los primeros candidatos. Refine los filtros para ver todos los resultados.</p>
      )}

      <div className="tarjeta tarjeta-tabla">
        <div className="barra-seleccion">
          <span>
            {esAdmin && <><strong>{seleccion.size === 1 ? '1 reactivo seleccionado' : `${num(seleccion.size)} reactivos seleccionados`}</strong> · </>}
            {datos ? `${num(datos.total)} en total` : 'Cargando…'}
          </span>
          {esAdmin && (
            <div className="acciones">
              <button type="button" className="secundario" disabled={seleccion.size === 0} onClick={() => enviarAJueces([...seleccion])}>
                Enviar a jueces
              </button>
              {seleccion.size > 0 && <button type="button" className="fantasma" onClick={() => setSeleccion(new Map())}>Quitar selección</button>}
            </div>
          )}
        </div>

        <div className="tabla-contenedor">
          <table className="tabla">
            <thead>
              <tr>
                {esAdmin && (
                  <th className="casilla-col">
                    <input type="checkbox" aria-label="Seleccionar todos los de esta página" checked={todosMarcados}
                      disabled={elegibles.length === 0} onChange={(e) => marcarTodos(e.target.checked)} />
                  </th>
                )}
                <th>Clave</th><th>Área</th><th>Estatus</th><th>Veces utilizado</th><th>Puntuación</th><th>Dificultad</th>
                <th className="iconos">Acciones</th>
              </tr>
            </thead>
            <tbody>
              {datos?.items.map((r) => (
                <tr key={r.reactivoId}>
                  {esAdmin && (
                    <td className="casilla-col">
                      {puedeEnviarAJueces(r) && (
                        <input type="checkbox" aria-label={`Seleccionar ${r.clave}`} checked={seleccion.has(r.reactivoId)}
                          onChange={(e) => marcar(r, e.target.checked)} />
                      )}
                    </td>
                  )}
                  <td><strong>{r.clave}</strong></td>
                  <td>{r.area}</td>
                  <td>
                    <span className={`insignia estatus-${r.estatusId}`}>{r.estatus}</span>
                    {r.vecesUtilizado > 0 && <span className="insignia utilizado">Utilizado</span>}
                  </td>
                  <td>{r.vecesUtilizado}</td>
                  <td>{r.puntuacionPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{r.dificultadPromedio?.toFixed(2) ?? '—'}</td>
                  <td className="iconos">
                    <Link className="icono-accion" to={String(r.reactivoId)} aria-label={`Ver detalle de ${r.clave}`} title="Ver detalle">
                      <Icono d={ICONO_VER} />
                    </Link>
                    {r.enExamenVigente ? (
                      <span className="icono-accion bloqueado" role="img" aria-label={`${r.clave}: solo lectura, se usa en una evaluación vigente`}
                        title="Solo lectura: utilizado en una evaluación vigente">
                        <Icono d={ICONO_CANDADO} />
                      </span>
                    ) : (
                      sesion && puedeEditar(r, sesion.rol) && (
                        <Link className="icono-accion" to={`${r.reactivoId}/editar`} aria-label={`Editar ${r.clave}`} title="Editar">
                          <Icono d={ICONO_EDITAR} />
                        </Link>
                      )
                    )}
                    {esAdmin && puedeEnviarAJueces(r) && (
                      <Link className="icono-accion" to="/asignaciones" state={{ reactivos: [[r.reactivoId, r.clave]] }}
                        aria-label={`Enviar ${r.clave} a jueces`} title="Enviar a jueces">
                        <Icono d={ICONO_ENVIAR} />
                      </Link>
                    )}
                  </td>
                </tr>
              ))}
              {datos && datos.items.length === 0 && (
                <tr><td colSpan={columnas} className="suave">No hay reactivos con esos filtros.</td></tr>
              )}
            </tbody>
          </table>
        </div>

        {datos && datos.total > 0 && (
          <div className="pie-tabla">
            <span>Mostrando {num(desde)}–{num(hasta)} de {num(datos.total)}</span>
            <nav className="paginas" aria-label="Paginación">
              <button type="button" aria-label="Página anterior" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>‹</button>
              {paginasVisibles(pagina, totalPaginas).map((p, i) =>
                p === null
                  ? <span key={`salto-${i}`} aria-hidden="true">…</span>
                  : (
                    <button key={p} type="button" aria-current={p === pagina ? 'page' : undefined} aria-label={`Página ${p}`}
                      disabled={cargando && p !== pagina} onClick={() => setPagina(p)}>{p}</button>
                  ),
              )}
              <button type="button" aria-label="Página siguiente" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>›</button>
            </nav>
          </div>
        )}
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      <p className="nota">La búsqueda por texto se realiza sobre el contenido descifrado de los reactivos que tu rol puede consultar.</p>
    </section>
  )
}
