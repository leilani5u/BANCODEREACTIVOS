import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import { esElaborador } from '../../roles'
import { urlImagen } from '../../imagenes'
import { ESTATUS, estatusReactivo, type GradoDificultad, type ReactivoDetalle } from '../../tipos'
import ResultadosReactivo from '../ResultadosReactivo'
import Dictamen from './Dictamen'
import Linaje from './Linaje'
import RevisionesPar from './RevisionesPar'
import { puedeDarDeBaja, puedeEditar } from './reglas'
import UsoEHistorial from './UsoEHistorial'

export default function Detalle() {
  const { id } = useParams()
  const { sesion } = useAuth()
  const navegar = useNavigate()
  const [reactivo, setReactivo] = useState<ReactivoDetalle | null>(null)
  const [grados, setGrados] = useState<GradoDificultad[]>([])
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  useEffect(() => {
    api.get<GradoDificultad[]>('/api/catalogos/dificultades').then(setGrados).catch(() => setGrados([]))
  }, [])

  useEffect(() => {
    let vigente = true
    api
      .get<ReactivoDetalle>(`/api/reactivos/${id}`)
      .then((r) => vigente && setReactivo(r))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el reactivo.'))
    return () => {
      vigente = false
    }
  }, [id])

  async function darDeBaja() {
    if (!reactivo || !window.confirm(`¿Dar de baja el reactivo ${reactivo.clave}? Quedará inactivo y solo podrá consultarse.`)) return
    setEnviando(true)
    setError('')
    try {
      await api.post(`/api/reactivos/${reactivo.reactivoId}/baja`)
      setReactivo(await api.get<ReactivoDetalle>(`/api/reactivos/${reactivo.reactivoId}`))
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo dar de baja el reactivo.')
    } finally {
      setEnviando(false)
    }
  }

  if (error && !reactivo) return <p className="error" role="alert">{error}</p>
  if (!reactivo || !sesion) return <p className="suave">Cargando…</p>

  const estatus = estatusReactivo.find((s) => s.id === reactivo.estatusId)?.nombre
  const propuesta = grados.find((g) => g.gradoDificultadId === reactivo.gradoDificultadPropuestoId)
  // Linaje y revisión par: ADMIN y el elaborador dueño. Ni el juez ni el revisor par (no deben saber quién lo escribió).
  const veLinaje = sesion.rol === 'ADMIN' || (esElaborador(sesion.rol) && sesion.usuarioId === reactivo.creadoPorUsuarioId)
  const recargar = async () => setReactivo(await api.get<ReactivoDetalle>(`/api/reactivos/${reactivo.reactivoId}`))

  return (
    <section>
      <div className="encabezado">
        <h1>{reactivo.clave}</h1>
        <div className="acciones">
          <button type="button" className="secundario" onClick={() => navegar('/reactivos')}>Volver</button>
          {puedeEditar(reactivo, sesion.rol) && <Link to="editar" className="boton">Editar</Link>}
          {veLinaje && (
            <Link to={`/sbr/reactivos/nuevo?origen=${reactivo.reactivoId}`} className="boton secundario" title="Nuevo reactivo que parte de este; queda ligado en su linaje">
              Crear variante
            </Link>
          )}
          {puedeDarDeBaja(reactivo, sesion.rol) && (
            <button type="button" className="peligro" disabled={enviando} onClick={darDeBaja}>Dar de baja</button>
          )}
        </div>
      </div>

      {error && <p className="error" role="alert">{error}</p>}

      <dl className="datos">
        <div><dt>Disciplina</dt><dd>{reactivo.area}</dd></div>
        <div><dt>Campo formativo</dt><dd>{reactivo.campoFormativo ?? <span className="suave">Sin definir en la disciplina</span>}</dd></div>
        <div><dt>Grado</dt><dd>{reactivo.grado ?? <span className="suave">Sin identificar</span>}</dd></div>
        <div><dt>Estatus</dt><dd><span className={`insignia estatus-${reactivo.estatusId}`}>{estatus}</span></dd></div>
        <div><dt>Ciclo</dt><dd>{reactivo.cicloActual}</dd></div>
        <div><dt>Veces utilizado</dt><dd>{reactivo.vecesUtilizado}</dd></div>
        <div><dt>Dificultad propuesta</dt><dd>{propuesta ? (propuesta.clave ? `${propuesta.clave} · ${propuesta.nombre}` : propuesta.nombre) : <span className="suave">Sin proponer</span>}</dd></div>
      </dl>

      <h2>Contenido y PDA</h2>
      <div className="tarjeta">
        {reactivo.contenido
          ? (
            <dl className="datos">
              <div><dt>Contenido</dt><dd>{reactivo.contenido}</dd></div>
              <div><dt>PDA</dt><dd>{reactivo.pda}</dd></div>
              {reactivo.pdaDescriptor && <div><dt>Descriptor</dt><dd>{reactivo.pdaDescriptor}</dd></div>}
            </dl>
          )
          : <p className="suave">Este reactivo se capturó antes de que el sistema pidiera contenido y PDA. Al editarlo habrá que elegirlos.</p>}
      </div>

      <h2>Descripción</h2>
      <div className="tarjeta">
        <p className="texto-reactivo">{reactivo.descripcion}</p>
        {reactivo.imagen && <img src={urlImagen(reactivo.imagen)} alt="Imagen del reactivo" className="imagen-reactivo" />}
      </div>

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

      <h2>Argumentación</h2>
      <div className="tarjeta">
        {reactivo.argumentacion
          ? <p className="texto-reactivo">{reactivo.argumentacion}</p>
          : <p className="suave">Este reactivo se capturó antes de que el campo existiera. Al editarlo habrá que escribirla.</p>}
      </div>

      {veLinaje && <RevisionesPar reactivoId={reactivo.reactivoId} />}

      {sesion.rol === 'ADMIN' && ([ESTATUS.EN_JUECEO, ESTATUS.VALIDADO, ESTATUS.NO_VALIDADO, ESTATUS.INACTIVO] as number[]).includes(reactivo.estatusId) && (
        <>
          <h2>Resultados del jueceo</h2>
          <ResultadosReactivo reactivoId={reactivo.reactivoId} />
        </>
      )}

      {sesion.rol === 'ADMIN' && reactivo.estatusId === ESTATUS.EN_JUECEO && <Dictamen reactivo={reactivo} alDictaminar={recargar} />}

      {veLinaje && <Linaje reactivoId={reactivo.reactivoId} />}

      {sesion.rol === 'ADMIN' && <UsoEHistorial reactivoId={reactivo.reactivoId} clave={reactivo.clave} />}
    </section>
  )
}
