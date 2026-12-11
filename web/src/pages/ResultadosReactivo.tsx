import { useEffect, useState } from 'react'
import { api } from '../api'
import { fechaCorta } from '../fechas'
import type { ResultadoReactivo } from '../tipos'

/**
 * Resultado del jueceo de un reactivo: detalle por juez y dificultad promedio (RF-17). Desde el 11/12/2026 el juez ya
 * no captura puntuación; la columna solo aparece si alguna valoración anterior la trae.
 */
export default function ResultadosReactivo({ reactivoId }: { reactivoId: number }) {
  const [datos, setDatos] = useState<ResultadoReactivo | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    api
      .get<ResultadoReactivo>(`/api/reactivos/${reactivoId}/resultados`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudieron cargar los resultados.'))
    return () => {
      vigente = false
    }
  }, [reactivoId])

  if (error) return <p className="error" role="alert">{error}</p>
  if (!datos) return <p className="suave">Cargando resultados…</p>

  const conPuntuacion = datos.puntuacionPromedio !== null || datos.jueces.some((j) => j.puntuacion !== null)

  return (
    <div className="resultados">
      <p>
        Jueces que concluyeron: <strong>{datos.juecesConcluidos}</strong>
        {conPuntuacion && <> · Puntuación promedio (anterior): <strong>{datos.puntuacionPromedio?.toFixed(2) ?? '—'}</strong></>}
        {' '}· Dificultad promedio:{' '}
        <strong>{datos.dificultadPromedio?.toFixed(2) ?? '—'}</strong>
      </p>
      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Juez</th><th>Estatus</th><th>Dificultad</th>{conPuntuacion && <th>Puntuación</th>}<th>Observación</th><th>Concluyó</th></tr>
          </thead>
          <tbody>
            {datos.jueces.map((j) => (
              <tr key={j.asignacionId}>
                <td>{j.juez}</td>
                <td><span className={`insignia asignacion-${j.estatusAsignacionId}`}>{j.estatusAsignacion}</span></td>
                <td>{j.dificultad ?? '—'}</td>
                {conPuntuacion && <td>{j.puntuacion?.toFixed(2) ?? '—'}</td>}
                <td className="celda-ancha">{j.observacion || '—'}</td>
                <td>{fechaCorta(j.fechaConclusion)}</td>
              </tr>
            ))}
            {datos.jueces.length === 0 && <tr><td colSpan={conPuntuacion ? 6 : 5} className="suave">Sin evaluaciones en el ciclo vigente.</td></tr>}
          </tbody>
        </table>
      </div>
    </div>
  )
}
