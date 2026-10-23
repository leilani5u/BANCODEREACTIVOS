import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { fechaCorta } from '../../fechas'
import { urlImagen, type ImagenCargada } from '../../imagenes'
import type { EvaluacionJuezDetalle, EvaluacionJuezEntrada, GradoDificultad } from '../../tipos'
import SelectorImagen from '../reactivos/SelectorImagen'

/** Evaluar un reactivo desde una sola pantalla (RF-12 a RF-15, CU-03 y CU-04). */
export default function Evaluar() {
  const { id } = useParams()
  const navegar = useNavigate()

  const [datos, setDatos] = useState<EvaluacionJuezDetalle | null>(null)
  const [grados, setGrados] = useState<GradoDificultad[]>([])

  const [descripcion, setDescripcion] = useState('')
  const [imagen, setImagen] = useState<ImagenCargada | null>(null)
  const [gradoId, setGradoId] = useState('')
  const [puntuacion, setPuntuacion] = useState('')
  const [observacion, setObservacion] = useState('')

  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [aviso, setAviso] = useState('')
  const [conflicto, setConflicto] = useState(false)
  const [enviando, setEnviando] = useState(false)

  const cargar = useCallback((d: EvaluacionJuezDetalle) => {
    setDatos(d)
    setDescripcion(d.reactivo.descripcion)
    setImagen(d.reactivo.imagen)
    setGradoId(d.evaluacion.gradoDificultadId?.toString() ?? '')
    setPuntuacion(d.evaluacion.puntuacion?.toString() ?? '')
    setObservacion(d.evaluacion.observacion ?? '')
  }, [])

  useEffect(() => {
    let vigente = true
    api.get<GradoDificultad[]>('/api/catalogos/dificultades').then((g) => vigente && setGrados(g)).catch(() => {})
    api
      .get<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`)
      .then((d) => vigente && cargar(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la evaluación.'))
    return () => {
      vigente = false
    }
  }, [id, cargar])

  /** Solo se envía el contenido que el juez cambió: la API exige rowVer únicamente cuando hay contenido. */
  function armarCuerpo(): EvaluacionJuezEntrada {
    const original = datos!.reactivo
    const c: EvaluacionJuezEntrada = {}
    if (descripcion !== original.descripcion) c.descripcion = descripcion
    if (imagen?.contenido !== original.imagen?.contenido) {
      if (imagen) c.imagen = imagen.contenido
      else c.quitarImagen = true
    }
    if (c.descripcion !== undefined || c.imagen !== undefined || c.quitarImagen) c.rowVer = original.rowVer

    if (gradoId) c.gradoDificultadId = Number(gradoId)
    if (puntuacion.trim() !== '') c.puntuacion = Number(puntuacion)
    c.observacion = observacion
    return c
  }

  function validarLocal(concluir: boolean): Record<string, string[]> {
    const e: Record<string, string[]> = {}
    if (!descripcion.trim()) e.descripcion = ['La descripción no puede quedar vacía.']
    if (puntuacion.trim() !== '') {
      const n = Number(puntuacion)
      if (Number.isNaN(n) || n < 0 || n > 10) e.puntuacion = ['La puntuación debe estar entre 0 y 10.']
    }
    if (concluir) {
      if (!gradoId) e.gradoDificultadId = ['El grado de dificultad es obligatorio para concluir.']
      if (puntuacion.trim() === '') e.puntuacion = ['La puntuación es obligatoria para concluir.']
    }
    return e
  }

  async function enviar(concluir: boolean) {
    setError('')
    setAviso('')
    setConflicto(false)
    const locales = validarLocal(concluir)
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    if (concluir && !window.confirm('Al concluir enviará la evaluación y ya no podrá modificarla. ¿Continuar?')) return

    setEnviando(true)
    try {
      const cuerpo = armarCuerpo()
      const r = concluir
        ? await api.post<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}/concluir`, cuerpo)
        : await api.put<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`, cuerpo)
      cargar(r)
      setAviso(concluir ? 'Evaluación concluida y enviada.' : 'Avance guardado.')
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setErrores(err.errores ?? {})
        setConflicto(err.status === 409)
      } else setError('No se pudo guardar la evaluación.')
    } finally {
      setEnviando(false)
    }
  }

  if (error && !datos) return <p className="error" role="alert">{error}</p>
  if (!datos) return <p className="suave">Cargando…</p>

  const { reactivo, editable } = datos
  const msg = (campo: string) => errores[campo]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)

  function alEnviar(ev: FormEvent) {
    ev.preventDefault()
    enviar(false)
  }

  return (
    <section>
      <div className="encabezado">
        <h1>Evaluar {reactivo.clave}</h1>
        <button type="button" className="secundario" onClick={() => navegar('/juez')}>Volver a mis reactivos</button>
      </div>

      <dl className="datos">
        <div><dt>Área</dt><dd>{reactivo.area}</dd></div>
        <div><dt>Estatus de mi evaluación</dt><dd><span className={`insignia asignacion-${datos.estatusAsignacionId}`}>{datos.estatusAsignacion}</span></dd></div>
        <div><dt>Fecha límite</dt><dd>{fechaCorta(datos.fechaLimite)}</dd></div>
      </dl>

      {datos.indicaciones && (
        <p className="aviso" role="note"><strong>Indicaciones del administrador:</strong> {datos.indicaciones}</p>
      )}

      {!editable && <p className="aviso">Esta evaluación ya no es editable.</p>}

      <form className="formulario-ancho" onSubmit={alEnviar} noValidate>
        <h2>Reactivo</h2>
        <label>Descripción
          <textarea value={descripcion} onChange={(e) => setDescripcion(e.target.value)} rows={5} readOnly={!editable} />
          {msg('descripcion')}
        </label>

        {editable
          ? <SelectorImagen etiqueta="Imagen del reactivo" valor={imagen} onChange={setImagen} />
          : imagen && <img src={urlImagen(imagen)} alt="Imagen del reactivo" className="imagen-reactivo" />}
        {msg('imagen')}

        <h2>Respuestas</h2>
        <ol className="respuestas">
          {reactivo.respuestas.map((r) => (
            <li key={r.orden} className={`tarjeta${r.esCorrecta ? ' correcta' : ''}`}>
              {r.texto && <p className="texto-reactivo">{r.texto}</p>}
              {r.imagen && <img src={urlImagen(r.imagen)} alt={`Imagen de la respuesta ${r.orden}`} className="imagen-reactivo" />}
              {r.esCorrecta && <span className="insignia estatus-3">Correcta</span>}
            </li>
          ))}
        </ol>

        <h2>Mi evaluación</h2>
        <div className="fila">
          <label>Grado de dificultad
            <select value={gradoId} onChange={(e) => setGradoId(e.target.value)} disabled={!editable}>
              <option value="">Seleccione…</option>
              {grados.map((g) => <option key={g.gradoDificultadId} value={g.gradoDificultadId}>{g.valor} · {g.nombre}</option>)}
            </select>
            {msg('gradoDificultadId')}
          </label>
          <label>Puntuación (0 a 10)
            <input type="number" min={0} max={10} step={0.01} value={puntuacion} onChange={(e) => setPuntuacion(e.target.value)} readOnly={!editable} />
            {msg('puntuacion')}
          </label>
        </div>
        <label>Observación (opcional)
          <textarea value={observacion} onChange={(e) => setObservacion(e.target.value)} rows={3} maxLength={2000} readOnly={!editable} />
          {msg('observacion')}
        </label>

        {msg('rowVer')}
        {error && <p className="error" role="alert">{error}</p>}
        {conflicto && (
          <p className="aviso">
            El reactivo cambió mientras lo editaba. <button type="button" className="secundario" onClick={() => window.location.reload()}>Recargar</button>
          </p>
        )}
        {aviso && <p className="exito" role="status">{aviso}</p>}

        {editable && (
          <div className="acciones">
            <button type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Guardar avance'}</button>
            <button type="button" className="peligro" disabled={enviando} onClick={() => enviar(true)}>Concluir y enviar</button>
          </div>
        )}
      </form>
    </section>
  )
}
