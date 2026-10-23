import { Fragment, useCallback, useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api } from '../../api'
import { useAuth } from '../../auth'
import { fechaCorta } from '../../fechas'
import { EXAMEN, type ExamenDetalle } from '../../tipos'
import ResultadosReactivo from '../ResultadosReactivo'

/** Evaluación con sus reactivos: cambiar estatus, ordenar, quitar y cancelar (RF-19, CU-06). El Administrador solo consulta. */
export default function Detalle() {
  const { id } = useParams()
  const { sesion } = useAuth()
  const navegar = useNavigate()
  const [examen, setExamen] = useState<ExamenDetalle | null>(null)
  const [error, setError] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [verResultados, setVerResultados] = useState<number | null>(null)

  const cargar = useCallback(async () => {
    setExamen(await api.get<ExamenDetalle>(`/api/examenes/${id}`))
  }, [id])

  useEffect(() => {
    cargar().catch((e) => setError(e instanceof Error ? e.message : 'No se pudo cargar la evaluación.'))
  }, [cargar])

  /** Ejecuta una acción de escritura y recarga; los errores de reglas de negocio se muestran tal como los devuelve la API. */
  async function ejecutar(accion: () => Promise<unknown>) {
    setOcupado(true)
    setError('')
    try {
      await accion()
      await cargar()
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo completar la operación.')
    } finally {
      setOcupado(false)
    }
  }

  const cambiarEstatus = (estatusId: number) => ejecutar(() => api.post(`/api/examenes/${id}/estatus`, { estatusId }))

  function cancelar() {
    if (!window.confirm('¿Cancelar esta evaluación? No podrá reactivarse y sus reactivos volverán a estar disponibles.')) return
    return ejecutar(() => api.post(`/api/examenes/${id}/cancelar`))
  }

  function quitar(reactivoId: number, clave: string) {
    if (!window.confirm(`¿Quitar el reactivo ${clave} de la evaluación?`)) return
    return ejecutar(() => api.del(`/api/examenes/${id}/reactivos/${reactivoId}`))
  }

  function mover(indice: number, delta: -1 | 1) {
    if (!examen) return
    const ids = examen.reactivos.map((r) => r.reactivoId)
    const destino = indice + delta
    if (destino < 0 || destino >= ids.length) return
    ;[ids[indice], ids[destino]] = [ids[destino], ids[indice]]
    return ejecutar(() => api.put(`/api/examenes/${id}/orden`, { reactivoIds: ids }))
  }

  if (error && !examen) return <p className="error" role="alert">{error}</p>
  if (!examen || !sesion) return <p className="suave">Cargando…</p>

  const esDiseñador = sesion.rol === 'DISEÑADOR'
  const abierta = examen.estatusExamenId === EXAMEN.BORRADOR || examen.estatusExamenId === EXAMEN.PROGRAMADO
  const puedeModificar = esDiseñador && abierta

  return (
    <section>
      <div className="encabezado">
        <h1>{examen.clave} · {examen.nombre}</h1>
        <div className="acciones">
          <button type="button" className="secundario" onClick={() => navegar('/examenes')}>Volver</button>
          {puedeModificar && <Link to="editar" className="boton">Editar</Link>}
          {puedeModificar && <button type="button" className="peligro" disabled={ocupado} onClick={cancelar}>Cancelar evaluación</button>}
        </div>
      </div>

      <dl className="datos">
        <div><dt>Estatus</dt><dd><span className={`insignia examen-${examen.estatusExamenId}`}>{examen.estatus}</span></dd></div>
        <div><dt>Aplicación</dt><dd>{fechaCorta(examen.fechaAplicacion)}</dd></div>
        <div><dt>Reactivos</dt><dd>{examen.numReactivos}</dd></div>
        <div><dt>Creada por</dt><dd>{examen.creadoPor}</dd></div>
        {examen.fechaCancelacion && <div><dt>Cancelada</dt><dd>{fechaCorta(examen.fechaCancelacion)}</dd></div>}
      </dl>
      {examen.descripcion && <p className="texto-reactivo">{examen.descripcion}</p>}

      {error && <p className="error" role="alert">{error}</p>}

      {esDiseñador && (
        <div className="acciones">
          {examen.estatusExamenId === EXAMEN.BORRADOR && (
            <button type="button" disabled={ocupado} onClick={() => cambiarEstatus(EXAMEN.PROGRAMADO)}>Programar</button>
          )}
          {examen.estatusExamenId === EXAMEN.PROGRAMADO && (
            <>
              <button type="button" disabled={ocupado} onClick={() => cambiarEstatus(EXAMEN.APLICADO)}>Marcar como aplicada</button>
              <button type="button" className="secundario" disabled={ocupado} onClick={() => cambiarEstatus(EXAMEN.BORRADOR)}>Regresar a borrador</button>
            </>
          )}
        </div>
      )}

      <div className="encabezado">
        <h2>Reactivos</h2>
        {puedeModificar && <Link to={`/sbr/evaluaciones/${examen.examenId}/seleccion`} className="boton">Agregar reactivos</Link>}
      </div>

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>#</th><th>Clave</th><th>Área</th><th>Puntuación</th><th>Dificultad</th><th>Seleccionado por</th><th></th></tr>
          </thead>
          <tbody>
            {examen.reactivos.map((r, i) => (
              <Fragment key={r.reactivoId}>
                <tr>
                  <td>{i + 1}</td>
                  <td>{r.clave}</td>
                  <td>{r.area}</td>
                  <td>{r.puntuacionPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{r.dificultadPromedio?.toFixed(2) ?? '—'}</td>
                  <td>{r.seleccionadoPor}</td>
                  <td className="acciones">
                    <button type="button" className="secundario" onClick={() => setVerResultados(verResultados === r.reactivoId ? null : r.reactivoId)}>
                      {verResultados === r.reactivoId ? 'Ocultar resultados' : 'Resultados'}
                    </button>
                    {puedeModificar && (
                      <>
                        <button type="button" className="secundario" disabled={ocupado || i === 0} onClick={() => mover(i, -1)} aria-label={`Subir ${r.clave}`}>↑</button>
                        <button type="button" className="secundario" disabled={ocupado || i === examen.reactivos.length - 1} onClick={() => mover(i, 1)} aria-label={`Bajar ${r.clave}`}>↓</button>
                        <button type="button" className="secundario" disabled={ocupado} onClick={() => quitar(r.reactivoId, r.clave)}>Quitar</button>
                      </>
                    )}
                  </td>
                </tr>
                {verResultados === r.reactivoId && (
                  <tr><td colSpan={7}><ResultadosReactivo reactivoId={r.reactivoId} /></td></tr>
                )}
              </Fragment>
            ))}
            {examen.reactivos.length === 0 && <tr><td colSpan={7} className="suave">Aún no hay reactivos en esta evaluación.</td></tr>}
          </tbody>
        </table>
      </div>
    </section>
  )
}
