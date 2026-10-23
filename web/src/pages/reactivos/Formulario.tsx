import { useEffect, useState, type FormEvent } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import type { ImagenCargada } from '../../imagenes'
import type { Area, ReactivoDetalle, ReactivoEntrada } from '../../tipos'
import SelectorImagen from './SelectorImagen'

const MIN_RESPUESTAS = 2
const MAX_RESPUESTAS = 20
const MAX_CLAVE = 30
const MAX_TEXTO_RESPUESTA = 1000

interface RespuestaForm {
  texto: string
  imagen: ImagenCargada | null
  esCorrecta: boolean
}

const respuestaVacia = (): RespuestaForm => ({ texto: '', imagen: null, esCorrecta: false })

/** Clave que sigue a la del reactivo más reciente, o null si no hay secuencia o no se pudo consultar (la sugerencia es opcional). */
const pedirClaveSugerida = () =>
  api.get<{ clave: string | null }>('/api/reactivos/siguiente-clave').then((r) => r.clave).catch(() => null)

/** Alta (CU-01) y edición de reactivos. Las reglas de captura se repiten aquí solo para avisar antes; la API es la que decide. */
export default function Formulario() {
  const { id } = useParams()
  const edicion = id !== undefined
  const navegar = useNavigate()

  const [areas, setAreas] = useState<Area[]>([])
  const [clave, setClave] = useState('')
  const [areaId, setAreaId] = useState('')
  const [descripcion, setDescripcion] = useState('')
  const [imagen, setImagen] = useState<ImagenCargada | null>(null)
  const [respuestas, setRespuestas] = useState<RespuestaForm[]>([respuestaVacia(), respuestaVacia()])
  const [rowVer, setRowVer] = useState<string | undefined>()

  const [cargando, setCargando] = useState(edicion)
  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [conflicto, setConflicto] = useState(false)

  /** Clave que el sistema propuso y que sigue en el campo sin haberse editado (para avisarlo). */
  const [sugerida, setSugerida] = useState<string | null>(null)

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then(setAreas).catch(() => setAreas([]))
  }, [])

  // Alta: se precarga la clave que sigue a la del reactivo más reciente del banco. Si falla o no hay secuencia, el campo queda vacío.
  useEffect(() => {
    if (edicion) return
    let vigente = true
    pedirClaveSugerida().then((c) => {
      if (!vigente || !c) return
      setClave((actual) => (actual === '' ? c : actual))        // no pisa lo que la persona ya haya escrito
      setSugerida(c)
    })
    return () => {
      vigente = false
    }
  }, [edicion])

  useEffect(() => {
    if (!edicion) return
    let vigente = true
    setCargando(true)
    api
      .get<ReactivoDetalle>(`/api/reactivos/${id}`)
      .then((r) => {
        if (!vigente) return
        setClave(r.clave)
        setAreaId(String(r.areaId))
        setDescripcion(r.descripcion)
        setImagen(r.imagen)
        setRespuestas(r.respuestas.map((x) => ({ texto: x.texto ?? '', imagen: x.imagen, esCorrecta: x.esCorrecta })))
        setRowVer(r.rowVer)
        setConflicto(false)
      })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el reactivo.'))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [edicion, id])

  const cambiarRespuesta = (i: number, parcial: Partial<RespuestaForm>) =>
    setRespuestas(respuestas.map((r, j) => (j === i ? { ...r, ...parcial } : r)))

  function validar(): Record<string, string[]> {
    const e: Record<string, string[]> = {}
    const agregar = (campo: string, mensaje: string) => (e[campo] = [...(e[campo] ?? []), mensaje])

    if (!clave.trim()) agregar('clave', 'La clave es obligatoria.')
    else if (clave.trim().length > MAX_CLAVE) agregar('clave', `La clave admite hasta ${MAX_CLAVE} caracteres.`)
    if (!areaId) agregar('areaId', 'El área es obligatoria.')
    if (!descripcion.trim()) agregar('descripcion', 'La descripción es obligatoria.')
    if (!respuestas.some((r) => r.esCorrecta)) agregar('respuestas', 'Marque al menos una respuesta correcta.')
    respuestas.forEach((r, i) => {
      if (!r.texto.trim() && !r.imagen) agregar(`respuestas[${i}]`, 'La respuesta debe tener texto, imagen o ambos.')
    })
    return e
  }

  async function enviar(ev: FormEvent) {
    ev.preventDefault()
    setError('')
    setConflicto(false)
    const locales = validar()
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    const cuerpo: ReactivoEntrada = {
      clave: clave.trim(),
      areaId: Number(areaId),
      descripcion,
      // Al actualizar, la API reemplaza el contenido: lo que no se reenvía se borra.
      imagen: imagen?.contenido ?? null,
      respuestas: respuestas.map((r) => ({ texto: r.texto.trim() || null, imagen: r.imagen?.contenido ?? null, esCorrecta: r.esCorrecta })),
      ...(edicion ? { rowVer } : {}),
    }

    setEnviando(true)
    try {
      const guardado = edicion
        ? await api.put<ReactivoDetalle>(`/api/reactivos/${id}`, cuerpo)
        : await api.post<ReactivoDetalle>('/api/reactivos', cuerpo)
      navegar(`/reactivos/${guardado.reactivoId}`, { replace: true })
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setErrores(err.errores ?? {})
        setConflicto(err.status === 409 && edicion)
        if (err.status === 409 && !edicion) {
          // Clave repetida: alguien más pudo haber usado la sugerida mientras se capturaba. Se propone la siguiente libre.
          const nueva = await pedirClaveSugerida()
          if (nueva && nueva !== cuerpo.clave) {
            setClave(nueva)
            setSugerida(nueva)
            // El aviso va debajo del campo que cambió, no al final del formulario, donde podría no verse.
            setError('')
            setErrores({ clave: [`La clave ${cuerpo.clave} ya está en uso. Se sugiere ${nueva}; revísela y guarde de nuevo.`] })
          }
        }
      } else setError('No se pudo guardar el reactivo.')
    } finally {
      setEnviando(false)
    }
  }

  const msg = (campo: string) => errores[campo]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)

  if (cargando) return <p className="suave">Cargando…</p>

  return (
    <section>
      <h1>{edicion ? `Editar reactivo ${clave}` : 'Nuevo reactivo'}</h1>

      <form className="formulario-ancho" onSubmit={enviar} noValidate>
        <div className="fila">
          <label>Clave
            <input value={clave} onChange={(e) => setClave(e.target.value)} maxLength={MAX_CLAVE} />
            {!edicion && sugerida !== null && clave === sugerida && (
              <span className="suave ayuda">Clave sugerida: la que sigue en el banco. Puede cambiarla.</span>
            )}
            {msg('clave')}
          </label>
          <label>Área
            <select value={areaId} onChange={(e) => setAreaId(e.target.value)}>
              <option value="">Seleccione…</option>
              {areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}
            </select>
            {msg('areaId')}
          </label>
        </div>

        <label>Descripción
          <textarea value={descripcion} onChange={(e) => setDescripcion(e.target.value)} rows={5} />
          {msg('descripcion')}
        </label>

        <SelectorImagen etiqueta="Imagen del reactivo (opcional)" valor={imagen} onChange={setImagen} />
        {msg('imagen')}

        <h2>Respuestas</h2>
        <p className="suave">Mínimo {MIN_RESPUESTAS}, máximo {MAX_RESPUESTAS}. Cada una lleva texto, una imagen o ambos. Marque la o las correctas.</p>
        {msg('respuestas')}

        <ol className="respuestas">
          {respuestas.map((r, i) => (
            <li key={i} className="tarjeta">
              <label>Respuesta {i + 1}
                <textarea value={r.texto} onChange={(e) => cambiarRespuesta(i, { texto: e.target.value })} rows={2} maxLength={MAX_TEXTO_RESPUESTA} />
              </label>
              <SelectorImagen etiqueta="Imagen (opcional)" valor={r.imagen} onChange={(img) => cambiarRespuesta(i, { imagen: img })} />
              <label className="casilla">
                <input type="checkbox" checked={r.esCorrecta} onChange={(e) => cambiarRespuesta(i, { esCorrecta: e.target.checked })} />
                Es correcta
              </label>
              {respuestas.length > MIN_RESPUESTAS && (
                <button type="button" className="secundario" onClick={() => setRespuestas(respuestas.filter((_, j) => j !== i))}>
                  Quitar respuesta
                </button>
              )}
              {msg(`respuestas[${i}]`)}
            </li>
          ))}
        </ol>

        {respuestas.length < MAX_RESPUESTAS && (
          <button type="button" className="secundario" onClick={() => setRespuestas([...respuestas, respuestaVacia()])}>
            Agregar respuesta
          </button>
        )}

        {error && <p className="error" role="alert">{error}</p>}
        {conflicto && (
          <p className="aviso">
            Otra persona modificó este reactivo. <button type="button" className="secundario" onClick={() => window.location.reload()}>Recargar</button>
          </p>
        )}

        <div className="acciones">
          <button type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Guardar'}</button>
          <button type="button" className="secundario" onClick={() => navegar(edicion ? `/reactivos/${id}` : '/reactivos')}>Cancelar</button>
        </div>
      </form>
    </section>
  )
}
