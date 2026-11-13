import { useEffect, useState, type FormEvent } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import type { ExamenDetalle } from '../../tipos'

const MAX_CLAVE = 30
const MAX_NOMBRE = 150
const MAX_DESCRIPCION = 500

/** Alta y edición de una evaluación. La clave no cambia después del alta; solo se edita en Borrador o Programado. */
export default function Formulario() {
  const { id } = useParams()
  const edicion = id !== undefined
  const navegar = useNavigate()

  const [clave, setClave] = useState('')
  const [nombre, setNombre] = useState('')
  const [descripcion, setDescripcion] = useState('')
  const [fecha, setFecha] = useState('')
  const [cargando, setCargando] = useState(edicion)
  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})

  useEffect(() => {
    if (!edicion) return
    let vigente = true
    api
      .get<ExamenDetalle>(`/api/examenes/${id}`)
      .then((x) => {
        if (!vigente) return
        setClave(x.clave)
        setNombre(x.nombre)
        setDescripcion(x.descripcion ?? '')
        setFecha(x.fechaAplicacion?.slice(0, 10) ?? '')
      })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la evaluación.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [edicion, id])

  async function enviar(ev: FormEvent) {
    ev.preventDefault()
    setError('')
    const locales: Record<string, string[]> = {}
    if (!edicion && !clave.trim()) locales.clave = ['La clave es obligatoria.']
    if (!nombre.trim()) locales.nombre = ['El nombre es obligatorio.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    setEnviando(true)
    try {
      const cuerpo = { nombre: nombre.trim(), descripcion: descripcion.trim() || null, fechaAplicacion: fecha || null }
      const guardado = edicion
        ? await api.put<ExamenDetalle>(`/api/examenes/${id}`, cuerpo)
        : await api.post<ExamenDetalle>('/api/examenes', { clave: clave.trim(), ...cuerpo })
      // Alta: al detalle, para agregar reactivos. Edición: de regreso al listado, con esta evaluación primero.
      if (edicion) navegar('/examenes', { replace: true, state: { guardada: guardado.examenId } })
      else navegar(`/examenes/${guardado.examenId}`, { replace: true })
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setErrores(err.errores ?? {})
      } else setError('No se pudo guardar la evaluación.')
    } finally {
      setEnviando(false)
    }
  }

  const msg = (campo: string) => errores[campo]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)
  if (cargando) return <p className="suave">Cargando…</p>

  return (
    <section>
      <h1>{edicion ? `Editar evaluación ${clave}` : 'Nueva evaluación'}</h1>
      <form className="formulario-ancho" onSubmit={enviar} noValidate>
        <label>Clave
          <input value={clave} onChange={(e) => setClave(e.target.value)} maxLength={MAX_CLAVE} readOnly={edicion} />
          {msg('clave')}
        </label>
        <label>Nombre
          <input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={MAX_NOMBRE} />
          {msg('nombre')}
        </label>
        <label>Descripción (opcional)
          <textarea value={descripcion} onChange={(e) => setDescripcion(e.target.value)} rows={3} maxLength={MAX_DESCRIPCION} />
          {msg('descripcion')}
        </label>
        <label>Fecha de aplicación (opcional)
          <input type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} />
          {msg('fechaAplicacion')}
        </label>

        {error && <p className="error" role="alert">{error}</p>}
        <div className="acciones">
          <button type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Guardar'}</button>
          <button type="button" className="secundario" onClick={() => navegar(edicion ? `/examenes/${id}` : '/examenes')}>Cancelar</button>
        </div>
      </form>
    </section>
  )
}
