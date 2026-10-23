import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import { urlImagen } from '../../imagenes'
import { ESTATUS, estatusReactivo, type ReactivoDetalle } from '../../tipos'
import ResultadosReactivo from '../ResultadosReactivo'
import { puedeDarDeBaja, puedeEditar } from './reglas'
import UsoEHistorial from './UsoEHistorial'

export default function Detalle() {
  const { id } = useParams()
  const { sesion } = useAuth()
  const navegar = useNavigate()
  const [reactivo, setReactivo] = useState<ReactivoDetalle | null>(null)
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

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

  return (
    <section>
      <div className="encabezado">
        <h1>{reactivo.clave}</h1>
        <div className="acciones">
          <button type="button" className="secundario" onClick={() => navegar('/reactivos')}>Volver</button>
          {puedeEditar(reactivo, sesion.rol) && <Link to="editar" className="boton">Editar</Link>}
          {puedeDarDeBaja(reactivo, sesion.rol) && (
            <button type="button" className="peligro" disabled={enviando} onClick={darDeBaja}>Dar de baja</button>
          )}
        </div>
      </div>

      {error && <p className="error" role="alert">{error}</p>}

      <dl className="datos">
        <div><dt>Área</dt><dd>{reactivo.area}</dd></div>
        <div><dt>Estatus</dt><dd><span className={`insignia estatus-${reactivo.estatusId}`}>{estatus}</span></dd></div>
        <div><dt>Ciclo</dt><dd>{reactivo.cicloActual}</dd></div>
        <div><dt>Veces utilizado</dt><dd>{reactivo.vecesUtilizado}</dd></div>
      </dl>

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

      {sesion.rol === 'ADMIN' && reactivo.estatusId !== ESTATUS.REGISTRADO && (
        <>
          <h2>Resultados de la evaluación</h2>
          <ResultadosReactivo reactivoId={reactivo.reactivoId} />
        </>
      )}

      {sesion.rol === 'ADMIN' && <UsoEHistorial reactivoId={reactivo.reactivoId} clave={reactivo.clave} />}
    </section>
  )
}
