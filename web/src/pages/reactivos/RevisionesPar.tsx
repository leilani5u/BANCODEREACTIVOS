import { useEffect, useState } from 'react'
import { api } from '../../api'
import { fechaCorta } from '../../fechas'
import type { RevisionDeReactivo } from '../../tipos'

/**
 * Historial de revisión par de un reactivo (cambios del 11/12/2026). Lo ven el ADMIN y el elaborador dueño; el nombre
 * del revisor solo lo recibe el ADMIN (la API lo manda en null al elaborador).
 */
export default function RevisionesPar({ reactivoId }: { reactivoId: number }) {
  const [datos, setDatos] = useState<RevisionDeReactivo[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    api
      .get<RevisionDeReactivo[]>(`/api/reactivos/${reactivoId}/revisiones-par`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la revisión par.'))
    return () => {
      vigente = false
    }
  }, [reactivoId])

  if (error) return <><h2>Revisión par</h2><p className="error" role="alert">{error}</p></>
  if (!datos) return null
  const conRevisor = datos.some((r) => r.revisor !== null)

  return (
    <>
      <h2>Revisión par</h2>
      {datos.length === 0
        ? <p className="suave">Aún no se ha enviado a revisión par.</p>
        : (
          <div className="tabla-contenedor">
            <table className="tabla">
              <thead>
                <tr><th>Ciclo</th>{conRevisor && <th>Revisor</th>}<th>Estatus</th><th>Asignada</th><th>Concluida</th><th>Observaciones</th></tr>
              </thead>
              <tbody>
                {datos.map((r) => (
                  <tr key={r.revisionParId}>
                    <td>{r.ciclo}</td>
                    {conRevisor && <td>{r.revisor ?? '—'}</td>}
                    <td>{r.estatus}</td>
                    <td>{fechaCorta(r.fechaAsignacion)}</td>
                    <td>{fechaCorta(r.fechaConclusion)}</td>
                    <td className="celda-ancha">{r.observaciones || '—'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
    </>
  )
}
