import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../api'
import { fechaCorta } from '../../fechas'
import type { MiReactivo } from '../../tipos'

const pestanas = [
  { valor: '', texto: 'Todos' },
  { valor: 'pendientes', texto: 'Pendientes' },
  { valor: 'enProceso', texto: 'En proceso' },
  { valor: 'concluidos', texto: 'Concluidos' },
]

/** Bandeja del juez (RF-11): solo los reactivos que le fueron asignados en el ciclo vigente. */
export default function Bandeja() {
  const [estado, setEstado] = useState('')
  const [filas, setFilas] = useState<MiReactivo[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    setFilas(null)
    setError('')
    api
      .get<MiReactivo[]>(`/api/juez/reactivos${estado ? `?estado=${estado}` : ''}`)
      .then((d) => vigente && setFilas(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la bandeja.'))
    return () => {
      vigente = false
    }
  }, [estado])

  return (
    <section>
      <h1>Mis reactivos</h1>

      <div className="pestanas" role="tablist">
        {pestanas.map((p) => (
          <button
            key={p.valor}
            type="button"
            role="tab"
            aria-selected={estado === p.valor}
            className={estado === p.valor ? '' : 'secundario'}
            onClick={() => setEstado(p.valor)}
          >
            {p.texto}
          </button>
        ))}
      </div>

      {error && <p className="error" role="alert">{error}</p>}
      {!filas && !error && <p className="suave">Cargando…</p>}

      {filas && (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead>
              <tr><th>Clave</th><th>Área</th><th>Estatus</th><th>Fecha límite</th><th>Dificultad</th><th>Puntuación</th></tr>
            </thead>
            <tbody>
              {filas.map((f) => (
                <tr key={f.asignacionId}>
                  <td><Link to={String(f.asignacionId)}>{f.clave}</Link></td>
                  <td>{f.area}</td>
                  <td><span className={`insignia asignacion-${f.estatusAsignacionId}`}>{f.estatusAsignacion}</span></td>
                  <td>
                    {fechaCorta(f.fechaLimite)}
                    {f.vencida && <span className="insignia vencida">Vencida</span>}
                  </td>
                  <td>{f.gradoDificultadId ?? '—'}</td>
                  <td>{f.puntuacion?.toFixed(2) ?? '—'}</td>
                </tr>
              ))}
              {filas.length === 0 && <tr><td colSpan={6} className="suave">No tiene reactivos en esta categoría.</td></tr>}
            </tbody>
          </table>
        </div>
      )}
    </section>
  )
}
