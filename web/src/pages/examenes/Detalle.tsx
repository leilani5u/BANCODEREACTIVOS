import { Fragment, useCallback, useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api, descargar } from '../../api'
import { useAuth } from '../../auth'
import { fechaCorta } from '../../fechas'
import { estatusReactivo, ETAPA, etapasExamen, EXAMEN, type ExamenDetalle } from '../../tipos'
import ResultadosReactivo from '../ResultadosReactivo'

/**
 * Evaluación con sus reactivos: cambiar estatus, ordenar, quitar y cancelar (RF-19, CU-06). Desde el 11/12/2026 la
 * evaluación avanza por etapas (Ensamble 0 → Pilotaje → Jueceo → Ensamble 1): el Diseñador arma el cuadernillo en
 * Ensamble 0 y en Ensamble 1, y el Administrador general avanza la etapa.
 */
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

  /** Descarga un producto final (Word o Excel). Queda registrado en la bitácora. */
  async function bajar(archivo: string, nombre: string) {
    setOcupado(true)
    setError('')
    try {
      await descargar(`/api/examenes/${id}/${archivo}`, nombre)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo descargar el archivo.')
    } finally {
      setOcupado(false)
    }
  }

  const cambiarEstatus = (estatusId: number) => ejecutar(() => api.post(`/api/examenes/${id}/estatus`, { estatusId }))

  function avanzarEtapa() {
    if (!examen) return
    const siguiente = etapasExamen.find((e) => e.id === examen.etapaExamenId + 1)?.nombre
    const aviso = examen.etapaExamenId === ETAPA.PILOTAJE
      ? ' Los reactivos pasarán a Piloteado y podrás enviarlos a jueceo.'
      : examen.etapaExamenId === ETAPA.JUECEO
        ? ' Los reactivos No validados saldrán de la evaluación.'
        : ''
    if (!window.confirm(`¿Avanzar la evaluación a «${siguiente}»?${aviso}`)) return
    return ejecutar(() => api.post(`/api/examenes/${id}/avanzar-etapa`))
  }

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

  const esDiseñador = sesion.roles.includes('DISEÑADOR')
  const abierta = examen.estatusExamenId === EXAMEN.BORRADOR || examen.estatusExamenId === EXAMEN.PROGRAMADO
  const etapa = examen.etapaExamenId
  const ensamble = etapa === ETAPA.ENSAMBLE_0 || etapa === ETAPA.ENSAMBLE_1
  const puedeModificar = esDiseñador && abierta && ensamble
  const puedeAvanzar = sesion.roles.includes('ADMIN') && examen.estatusExamenId === EXAMEN.BORRADOR && etapa < ETAPA.ENSAMBLE_1

  return (
    <section>
      <div className="encabezado">
        <h1>{examen.clave} · {examen.nombre}</h1>
        <div className="acciones">
          <button type="button" className="secundario" onClick={() => navegar('/examenes')}>Volver</button>
          {examen.reactivos.length > 0 && (
            <>
              <Link to="cuadernillo" className="boton">Cuadernillo (imprimir o PDF)</Link>
              <button type="button" className="secundario" disabled={ocupado} onClick={() => bajar('cuadernillo.docx', `Cuadernillo_${examen.clave}.docx`)}>Cuadernillo en Word</button>
              <button type="button" className="secundario" disabled={ocupado} onClick={() => bajar('especificaciones.xlsx', `Tabla_especificaciones_${examen.clave}.xlsx`)}>Tabla de especificaciones (Excel)</button>
            </>
          )}
          {puedeModificar && <Link to="editar" className="boton">Editar</Link>}
          {puedeAvanzar && <button type="button" disabled={ocupado} onClick={avanzarEtapa}>Avanzar a {etapasExamen.find((e) => e.id === etapa + 1)?.nombre}</button>}
          {esDiseñador && abierta && <button type="button" className="peligro" disabled={ocupado} onClick={cancelar}>Cancelar evaluación</button>}
        </div>
      </div>

      <dl className="datos">
        <div><dt>Etapa</dt><dd><strong>{examen.etapa}</strong></dd></div>
        <div><dt>Estatus</dt><dd><span className={`insignia examen-${examen.estatusExamenId}`}>{examen.estatus}</span></dd></div>
        <div><dt>Aplicación</dt><dd>{fechaCorta(examen.fechaAplicacion)}</dd></div>
        <div><dt>Reactivos</dt><dd>{examen.numReactivos}</dd></div>
        <div><dt>Creada por</dt><dd>{examen.creadoPor}</dd></div>
        {examen.fechaCancelacion && <div><dt>Cancelada</dt><dd>{fechaCorta(examen.fechaCancelacion)}</dd></div>}
      </dl>
      {examen.descripcion && <p className="texto-reactivo">{examen.descripcion}</p>}

      {error && <p className="error" role="alert">{error}</p>}

      <p className="suave">
        {etapa === ETAPA.ENSAMBLE_0 && 'Ensamble 0: el Diseñador arma el cuadernillo con reactivos Revisados. Después el Administrador general lo pasa a Pilotaje.'}
        {etapa === ETAPA.PILOTAJE && 'Pilotaje: el cuadernillo se aplica como prueba piloto. Al pasar a Jueceo, sus reactivos quedan Piloteados.'}
        {etapa === ETAPA.JUECEO && 'Jueceo: el Administrador general envía los reactivos a jueces y dictamina cada uno como Validado o No validado.'}
        {etapa === ETAPA.ENSAMBLE_1 && 'Ensamble 1: cuadernillo final, solo con reactivos Validados. Aquí se programa y se marca como aplicada.'}
      </p>

      {esDiseñador && etapa === ETAPA.ENSAMBLE_1 && (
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
            <tr><th>#</th><th>Clave</th><th>Disciplina</th><th>Estatus</th><th>Dificultad</th><th>Seleccionado por</th><th></th></tr>
          </thead>
          <tbody>
            {examen.reactivos.map((r, i) => (
              <Fragment key={r.reactivoId}>
                <tr>
                  <td>{i + 1}</td>
                  <td>{r.clave}</td>
                  <td>{r.area}</td>
                  <td><span className={`insignia estatus-${r.estatusReactivoId}`}>{r.estatusReactivo ?? estatusReactivo.find((x) => x.id === r.estatusReactivoId)?.nombre}</span></td>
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
