import { useEffect, useState, type FormEvent } from 'react'
import { api, detalleError } from '../../api'
import type { AreaAdmin, CatalogoEstatus, ElementoCatalogo, GradoDificultad } from '../../tipos'

/** Áreas (RF-04): alta, cambio de nombre y baja lógica. La clave no cambia. */
export function Areas() {
  const [areas, setAreas] = useState<AreaAdmin[] | null>(null)
  const [error, setError] = useState('')
  const [recarga, setRecarga] = useState(0)
  const [editando, setEditando] = useState<'nueva' | AreaAdmin | null>(null)
  const [clave, setClave] = useState('')
  const [nombre, setNombre] = useState('')
  const [activo, setActivo] = useState(true)
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [errorForm, setErrorForm] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<AreaAdmin[]>('/api/admin/areas').then((d) => vigente && setAreas(d)).catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar las áreas.').mensaje))
    return () => {
      vigente = false
    }
  }, [recarga])

  function abrir(a: AreaAdmin | 'nueva') {
    setClave(a === 'nueva' ? '' : a.clave)
    setNombre(a === 'nueva' ? '' : a.nombre)
    setActivo(a === 'nueva' ? true : a.activo)
    setErrores({})
    setErrorForm('')
    setEditando(a)
  }

  async function guardar(ev: FormEvent) {
    ev.preventDefault()
    const nueva = editando === 'nueva'
    const locales: Record<string, string[]> = {}
    if (nueva && !clave.trim()) locales.clave = ['La clave es obligatoria.']
    if (!nombre.trim()) locales.nombre = ['El nombre es obligatorio.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return
    setErrorForm('')
    try {
      if (nueva) await api.post('/api/admin/areas', { clave: clave.trim().toUpperCase(), nombre: nombre.trim() })
      else await api.put(`/api/admin/areas/${(editando as AreaAdmin).areaId}`, { nombre: nombre.trim(), activo })
      setEditando(null)
      setRecarga((n) => n + 1)
    } catch (e) {
      const d = detalleError(e, 'No se pudo guardar el área.')
      setErrorForm(d.mensaje)
      setErrores(d.errores)
    }
  }

  const msg = (c: string) => errores[c]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)
  const nueva = editando === 'nueva'

  return (
    <div>
      <div className="encabezado">
        <p className="suave">Un área inactiva no se ofrece para reactivos nuevos; los existentes la conservan.</p>
        <button type="button" onClick={() => abrir('nueva')}>Nueva área</button>
      </div>

      {editando && (
        <form className="tarjeta formulario-ancho" onSubmit={guardar} noValidate>
          <h2>{nueva ? 'Nueva área' : `Editar ${(editando as AreaAdmin).clave}`}</h2>
          <div className="fila">
            <label>Clave<input value={clave} onChange={(e) => setClave(e.target.value)} readOnly={!nueva} maxLength={20} />{msg('clave')}</label>
            <label>Nombre<input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={120} />{msg('nombre')}</label>
          </div>
          {!nueva && <label className="casilla"><input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} />Activa</label>}
          {errorForm && <p className="error" role="alert">{errorForm}</p>}
          <div className="acciones">
            <button type="submit">Guardar</button>
            <button type="button" className="secundario" onClick={() => setEditando(null)}>Cancelar</button>
          </div>
        </form>
      )}

      {error && <p className="error" role="alert">{error}</p>}
      {!areas && !error && <p className="suave">Cargando…</p>}
      {areas && (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead><tr><th>Clave</th><th>Nombre</th><th>Reactivos</th><th>Estado</th><th></th></tr></thead>
            <tbody>
              {areas.map((a) => (
                <tr key={a.areaId}>
                  <td>{a.clave}</td><td>{a.nombre}</td><td>{a.numReactivos}</td>
                  <td><span className={`insignia ${a.activo ? 'estatus-1' : 'estatus-4'}`}>{a.activo ? 'Activa' : 'Inactiva'}</span></td>
                  <td><button type="button" className="secundario" onClick={() => abrir(a)}>Editar</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}

/**
 * Grados de dificultad (RF-04). El área usuaria trabaja con letra: F, M, D (reunión 19/11/2026).
 * El valor numérico no se repite ni se modifica, porque ya forma parte de los promedios de las evaluaciones.
 * Un grado se retira con «Activo», nunca se borra: los dictámenes que lo usan se conservan y la API deja
 * de ofrecerlo para dictaminar.
 */
export function Dificultades() {
  const [grados, setGrados] = useState<GradoDificultad[] | null>(null)
  const [error, setError] = useState('')
  const [recarga, setRecarga] = useState(0)
  const [editando, setEditando] = useState<'nuevo' | GradoDificultad | null>(null)
  const [valor, setValor] = useState('')
  const [nombre, setNombre] = useState('')
  const [clave, setClave] = useState('')
  const [activo, setActivo] = useState(true)
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [errorForm, setErrorForm] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<GradoDificultad[]>('/api/catalogos/dificultades').then((d) => vigente && setGrados(d)).catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar las dificultades.').mensaje))
    return () => {
      vigente = false
    }
  }, [recarga])

  function abrir(g: GradoDificultad | 'nuevo') {
    setValor(g === 'nuevo' ? '' : String(g.valor))
    setNombre(g === 'nuevo' ? '' : g.nombre)
    setClave(g === 'nuevo' ? '' : (g.clave ?? ''))
    setActivo(g === 'nuevo' ? true : g.activo)
    setErrores({})
    setErrorForm('')
    setEditando(g)
  }

  async function guardar(ev: FormEvent) {
    ev.preventDefault()
    const nuevo = editando === 'nuevo'
    const locales: Record<string, string[]> = {}
    if (nuevo && (!valor || Number(valor) < 1 || Number(valor) > 10)) locales.valor = ['El valor debe estar entre 1 y 10.']
    if (!nombre.trim()) locales.nombre = ['El nombre es obligatorio.']
    if (!/^[A-Za-z]$/.test(clave.trim()) && (nuevo || activo)) locales.clave = ['La letra es una sola letra (F, M, D).']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return
    setErrorForm('')
    try {
      const letra = clave.trim().toUpperCase()
      if (nuevo) await api.post('/api/admin/dificultades', { valor: Number(valor), nombre: nombre.trim(), clave: letra })
      else await api.put(`/api/admin/dificultades/${(editando as GradoDificultad).gradoDificultadId}`, { nombre: nombre.trim(), clave: letra, activo })
      setEditando(null)
      setRecarga((n) => n + 1)
    } catch (e) {
      const d = detalleError(e, 'No se pudo guardar el grado.')
      setErrorForm(d.mensaje)
      setErrores(d.errores)
    }
  }

  const msg = (c: string) => errores[c]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)
  const nuevo = editando === 'nuevo'

  return (
    <div>
      <div className="encabezado">
        <p className="suave">Confirme con el área usuaria la escala de dificultad antes de agregar niveles.</p>
        <button type="button" onClick={() => abrir('nuevo')}>Nuevo grado</button>
      </div>

      {editando && (
        <form className="tarjeta formulario-ancho" onSubmit={guardar} noValidate>
          <h2>{nuevo ? 'Nuevo grado de dificultad' : `Editar grado ${(editando as GradoDificultad).valor}`}</h2>
          <div className="fila">
            <label>Letra<input value={clave} onChange={(e) => setClave(e.target.value)} maxLength={1} placeholder="F" />{msg('clave')}</label>
            <label>Nombre<input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={60} />{msg('nombre')}</label>
            <label>Valor (1 a 10)<input type="number" min={1} max={10} value={valor} onChange={(e) => setValor(e.target.value)} readOnly={!nuevo} />{msg('valor')}</label>
          </div>
          {!nuevo && (
            <label className="casilla">
              <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} />
              Vigente en el catálogo
              <span className="suave"> · al retirarlo deja de ofrecerse para dictaminar, y los dictámenes que ya lo usan se conservan</span>
            </label>
          )}
          {errorForm && <p className="error" role="alert">{errorForm}</p>}
          <div className="acciones">
            <button type="submit">Guardar</button>
            <button type="button" className="secundario" onClick={() => setEditando(null)}>Cancelar</button>
          </div>
        </form>
      )}

      {error && <p className="error" role="alert">{error}</p>}
      {!grados && !error && <p className="suave">Cargando…</p>}
      {grados && (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead><tr><th>Letra</th><th>Valor</th><th>Nombre</th><th>Estado</th><th></th></tr></thead>
            <tbody>
              {grados.map((g) => (
                <tr key={g.gradoDificultadId}>
                  <td>{g.clave ?? <span className="suave">—</span>}</td>
                  <td>{g.valor}</td><td>{g.nombre}</td>
                  <td>{g.activo ? <span className="insignia estatus-3">Vigente</span> : <span className="insignia estatus-4">Retirado</span>}</td>
                  <td><button type="button" className="secundario" onClick={() => abrir(g)}>Editar</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}

/** Estatus: solo consulta (RF-04), porque la lógica del sistema depende de ellos. */
export function Estatus() {
  const [datos, setDatos] = useState<CatalogoEstatus | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<CatalogoEstatus>('/api/catalogos/estatus').then((d) => vigente && setDatos(d)).catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar los estatus.').mensaje))
    return () => {
      vigente = false
    }
  }, [])

  if (error) return <p className="error" role="alert">{error}</p>
  if (!datos) return <p className="suave">Cargando…</p>

  const grupo = (titulo: string, items: ElementoCatalogo[]) => (
    <div className="tarjeta" key={titulo}>
      <h2>{titulo}</h2>
      <ul className="lista-simple">
        {items.map((i) => <li key={i.id}><span className="suave">{i.id}</span> {i.nombre} <code>{i.clave}</code></li>)}
      </ul>
    </div>
  )

  return (
    <div>
      <p className="suave">Los estatus son de solo consulta: los usa la lógica del sistema.</p>
      <div className="rejilla">
        {grupo('Reactivo', datos.reactivo)}
        {grupo('Asignación', datos.asignacion)}
        {grupo('Evaluación', datos.examen)}
      </div>
    </div>
  )
}
