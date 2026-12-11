import { useEffect, useState } from 'react'
import { api } from '../../api'
import type { AvanceJuez, ReactivosPorArea, ReactivosPorEstatus, ResumenUso } from '../../tipos'

interface Datos {
  uso: ResumenUso
  porEstatus: ReactivosPorEstatus[]
  porArea: ReactivosPorArea[]
  avance: AvanceJuez[]
}

const num = (n: number) => n.toLocaleString('es-MX')

/** Reportes de RF-23: reactivos por estatus y por área, utilizados y disponibles, y avance de evaluación por juez. */
export default function Reportes() {
  const [datos, setDatos] = useState<Datos | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    Promise.all([
      api.get<ResumenUso>('/api/reportes/uso'),
      api.get<ReactivosPorEstatus[]>('/api/reportes/reactivos-por-estatus'),
      api.get<ReactivosPorArea[]>('/api/reportes/reactivos-por-area'),
      api.get<AvanceJuez[]>('/api/reportes/avance-jueces'),
    ])
      .then(([uso, porEstatus, porArea, avance]) => vigente && setDatos({ uso, porEstatus, porArea, avance }))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudieron cargar los reportes.'))
    return () => {
      vigente = false
    }
  }, [])

  if (error) return <p className="error" role="alert">{error}</p>
  if (!datos) return <p className="suave">Cargando…</p>

  const { uso, porEstatus, porArea, avance } = datos
  const maximo = Math.max(1, ...porEstatus.map((e) => e.total))

  return (
    <section>
      <h1>Reportes</h1>

      <h2>Uso del banco</h2>
      <div className="rejilla indicadores">
        <div className="tarjeta indicador"><span className="cifra">{num(uso.total)}</span><span className="suave">Reactivos en total</span></div>
        <div className="tarjeta indicador"><span className="cifra">{num(uso.evaluados)}</span><span className="suave">Validados</span></div>
        <div className="tarjeta indicador"><span className="cifra">{num(uso.utilizados)}</span><span className="suave">Utilizados</span></div>
        <div className="tarjeta indicador"><span className="cifra">{num(uso.disponibles)}</span><span className="suave">Disponibles</span></div>
        <div className="tarjeta indicador"><span className="cifra">{uso.porcentajeUtilizado.toFixed(1)}%</span><span className="suave">Utilizado</span></div>
      </div>

      <h2>Reactivos por estatus</h2>
      <div className="tarjeta">
        {porEstatus.map((e) => (
          <div key={e.estatusReactivoId} className="barra-fila">
            <span className="barra-etiqueta">{e.estatus}</span>
            <span className="barra-pista">
              <span className={`barra-relleno estatus-${e.estatusReactivoId}`} style={{ width: `${(e.total / maximo) * 100}%` }} />
            </span>
            <span className="barra-valor">{num(e.total)}</span>
          </div>
        ))}
        {porEstatus.length === 0 && <p className="suave">Sin datos.</p>}
      </div>

      <h2>Reactivos por área</h2>
      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr>
              <th>Área</th><th>Total</th><th>Registrados</th><th>En jueceo</th><th>Validados</th>
              <th>Inactivos</th><th>Utilizados</th><th>Disponibles</th>
            </tr>
          </thead>
          <tbody>
            {porArea.map((a) => (
              <tr key={a.areaId}>
                <td>{a.area}</td><td>{num(a.total)}</td><td>{num(a.registrados)}</td><td>{num(a.enEvaluacion)}</td>
                <td>{num(a.evaluados)}</td><td>{num(a.inactivos)}</td><td>{num(a.utilizados)}</td><td>{num(a.disponibles)}</td>
              </tr>
            ))}
            {porArea.length === 0 && <tr><td colSpan={8} className="suave">Sin datos.</td></tr>}
          </tbody>
        </table>
      </div>

      <h2>Avance de evaluación por juez</h2>
      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Juez</th><th>Asignados</th><th>Sin iniciar</th><th>En proceso</th><th>Concluidos</th><th>Cancelados</th><th>Vencidos</th></tr>
          </thead>
          <tbody>
            {avance.map((j) => (
              <tr key={j.juezUsuarioId}>
                <td>{j.juez}</td><td>{num(j.asignados)}</td><td>{num(j.sinIniciar)}</td><td>{num(j.enProceso)}</td>
                <td>{num(j.concluidos)}</td><td>{num(j.cancelados)}</td>
                <td>{j.vencidos > 0 ? <span className="insignia vencida">{num(j.vencidos)}</span> : 0}</td>
              </tr>
            ))}
            {avance.length === 0 && <tr><td colSpan={7} className="suave">Sin asignaciones.</td></tr>}
          </tbody>
        </table>
      </div>
    </section>
  )
}
