import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../api'
import { fechaCorta } from '../../fechas'
import type { BitacoraEntrada, Pagina, ReactivoUtilizado } from '../../tipos'

const fechaHora = (iso: string) => new Date(iso).toLocaleString('es-MX', { dateStyle: 'short', timeStyle: 'medium' })

/** El contenido cifrado y las huellas de imágenes llegan en hexadecimal: aquí no se muestran. */
const valor = (v: string | null) => (v === null ? '—' : v.startsWith('0x') ? '(cifrado)' : v)

const ULTIMOS = 20

/** Evaluación vigente en la que se usó el reactivo y su historial de bitácora (EDT 4.2, detalle del reactivo). Solo ADMIN. */
export default function UsoEHistorial({ reactivoId, clave }: { reactivoId: number; clave: string }) {
  const [uso, setUso] = useState<ReactivoUtilizado[] | null>(null)
  const [historial, setHistorial] = useState<Pagina<BitacoraEntrada> | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    Promise.all([
      api.get<Pagina<ReactivoUtilizado>>(`/api/reactivos/utilizados?clave=${encodeURIComponent(clave)}&tamano=100`),
      api.get<Pagina<BitacoraEntrada>>(`/api/bitacora?reactivoId=${reactivoId}&tamano=${ULTIMOS}`),
    ])
      .then(([u, h]) => {
        if (!vigente) return
        setUso(u.items.filter((x) => x.reactivoId === reactivoId))   // la clave es un prefijo: se descartan otros reactivos
        setHistorial(h)
      })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el historial.'))
    return () => {
      vigente = false
    }
  }, [reactivoId, clave])

  if (error) return <p className="error" role="alert">{error}</p>
  if (!uso || !historial) return <p className="suave">Cargando historial…</p>

  return (
    <>
      <h2>Evaluación donde se usó</h2>
      {uso.length === 0 ? (
        <p className="suave">No está en ninguna evaluación vigente.</p>
      ) : (
        <ul>
          {uso.map((x) => (
            <li key={x.examenId}>
              <Link to={`/examenes/${x.examenId}`}>{x.examenClave}</Link> · {x.examenNombre} ({x.estatusExamen}) · agregado por {x.seleccionadoPor} el {fechaCorta(x.fechaSeleccion)}
            </li>
          ))}
        </ul>
      )}

      <h2>Historial de cambios</h2>
      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Fecha</th><th>Usuario</th><th>Acción</th><th>Campo</th><th>Anterior</th><th>Nuevo</th></tr>
          </thead>
          <tbody>
            {historial.items.map((b) => (
              <tr key={b.bitacoraId}>
                <td>{fechaHora(b.fechaHora)}</td>
                <td>{b.usuario ?? '—'}</td>
                <td>{b.accion}</td>
                <td>{b.entidad === 'Reactivo' ? '' : `${b.entidad} #${b.entidadId} · `}{b.campo ?? '—'}</td>
                <td>{valor(b.valorAnterior)}</td>
                <td>{valor(b.valorNuevo)}</td>
              </tr>
            ))}
            {historial.items.length === 0 && <tr><td colSpan={6} className="suave">Sin movimientos.</td></tr>}
          </tbody>
        </table>
      </div>
      <p className="suave">
        {historial.total > ULTIMOS ? `Últimos ${ULTIMOS} de ${historial.total} movimientos. ` : ''}
        Para ver el contenido descifrado o exportar, use la <Link to="/bitacora">Bitácora</Link>.
      </p>
    </>
  )
}
