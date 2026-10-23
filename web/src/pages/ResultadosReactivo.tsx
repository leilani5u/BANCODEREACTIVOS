import { useEffect, useState } from 'react'
import { api } from '../api'
import { fechaCorta } from '../fechas'
import type { ResultadoReactivo } from '../tipos'

/** Resultado de la evaluación de un reactivo: detalle por juez, puntuación y dificultad promedio (RF-17). */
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

  return (
    <div className="resultados">
      <p>
        Jueces que concluyeron: <strong>{datos.juecesConcluidos}</strong> · Puntuación promedio:{' '}
        <strong>{datos.puntuacionPromedio?.toFixed(2) ?? '—'}</strong> · Dificultad promedio:{' '}
        <strong>{datos.dificultadPromedio?.toFixed(2) ?? '—'}</strong>
      </p>
      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Juez</th><th>Estatus</th><th>Dificultad</th><th>Puntuación</th><th>Observación</th><th>Concluyó</th></tr>
          </thead>
          <tbody>
            {datos.jueces.map((j) => (
              <tr key={j.asignacionId}>
                <td>{j.juez}</td>
                <td><span className={`insignia asignacion-${j.estatusAsignacionId}`}>{j.estatusAsignacion}</span></td>
                <td>{j.dificultad ?? '—'}</td>
                <td>{j.puntuacion?.toFixed(2) ?? '—'}</td>
                <td className="celda-ancha">{j.observacion || '—'}</td>
                <td>{fechaCorta(j.fechaConclusion)}</td>
              </tr>
            ))}
            {datos.jueces.length === 0 && <tr><td colSpan={6} className="suave">Sin evaluaciones en el ciclo vigente.</td></tr>}
          </tbody>
        </table>
      </div>
    </div>
  )
}
