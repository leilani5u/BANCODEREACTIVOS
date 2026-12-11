import { useEffect, useState, type FormEvent } from 'react'
import { api, detalleError } from '../../api'

interface ConfiguracionIa {
  habilitada: boolean
  /** Revisión del reactivo para el juez (script 025). Envía el contenido del reactivo al proveedor. */
  habilitadaJuez: boolean
  limiteDiario: number
  configurada: boolean
  endpoint: string
  deployment: string
  origenLlave: string
  sugerenciasHoy: number
  usuariosHoy: number
}

/**
 * Asistente de IA del alta de reactivos (script 024): encenderlo o apagarlo y fijar cuántas sugerencias puede pedir
 * cada usuario al día. La conexión con Azure OpenAI (endpoint, despliegue y llave) se configura en el servidor.
 */
export default function AsistenteIa() {
  const [config, setConfig] = useState<ConfiguracionIa | null>(null)
  const [habilitada, setHabilitada] = useState(false)
  const [juez, setJuez] = useState(false)
  const [limite, setLimite] = useState('50')
  const [error, setError] = useState('')
  const [aviso, setAviso] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [ocupado, setOcupado] = useState(false)

  const cargar = (c: ConfiguracionIa) => {
    setConfig(c)
    setHabilitada(c.habilitada)
    setJuez(c.habilitadaJuez)
    setLimite(String(c.limiteDiario))
  }

  useEffect(() => {
    let vigente = true
    api.get<ConfiguracionIa>('/api/admin/ia').then((c) => vigente && cargar(c))
      .catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar la configuración del asistente.').mensaje))
    return () => { vigente = false }
  }, [])

  async function guardar(ev: FormEvent) {
    ev.preventDefault()
    setError('')
    setAviso('')
    setErrores({})
    const n = Number(limite)
    if (!Number.isInteger(n) || n < 1 || n > 1000) {
      setErrores({ limiteDiario: ['Escriba un número entero entre 1 y 1000.'] })
      return
    }
    if (juez && !config?.habilitadaJuez && !window.confirm(
      'La revisión para jueces envía el contenido del reactivo (enunciado, respuestas y argumentación) a Azure OpenAI. '
      + '¿Cuenta con la autorización del área para encenderla?')) return
    setOcupado(true)
    try {
      cargar(await api.put<ConfiguracionIa>('/api/admin/ia', { habilitada, habilitadaJuez: juez, limiteDiario: n }))
      setAviso(habilitada ? 'Asistente de IA encendido. El cambio aplica de inmediato.' : 'Asistente de IA apagado. Ya no se ofrece en el alta de reactivos.')
    } catch (e) {
      const d = detalleError(e, 'No se pudo guardar la configuración.')
      setError(d.mensaje)
      setErrores(d.errores)
    } finally {
      setOcupado(false)
    }
  }

  return (
    <div>
      <p className="suave">
        En el alta de reactivos, la IA (Azure OpenAI) sugiere enunciado, respuestas y argumentación a partir de la disciplina, el grado,
        el contenido y el PDA. Solo se envían esos textos del plan analítico: nunca datos de usuarios ni reactivos del banco.
        Lo usan el Administrador general y los elaboradores de reactivos; cada sugerencia y lo que el docente hizo con ella queda en la Bitácora.
      </p>

      {error && <p className="error" role="alert">{error}</p>}
      {aviso && <p className="exito" role="status">{aviso}</p>}
      {!config && !error && <p className="suave">Cargando…</p>}

      {config && (
        <>
          {!config.configurada && (
            <p className="error" role="alert">
              El servidor no tiene configurada la conexión con Azure OpenAI (sección «IA» del web.config o appsettings). Aunque lo encienda,
              no se ofrecerá hasta configurarla.
            </p>
          )}

          <form className="tarjeta formulario-ancho" onSubmit={guardar} noValidate>
            <label className="casilla"><input type="checkbox" checked={habilitada} onChange={(e) => setHabilitada(e.target.checked)} />Asistente de IA encendido</label>
            <label className="casilla"><input type="checkbox" checked={juez} disabled={!habilitada} onChange={(e) => setJuez(e.target.checked)} />Mejora con IA para jueces (opcional)</label>
            <p className="suave" style={{ marginTop: 0 }}>
              El juez puede pedir a la IA, si quiere, una revisión del instrumento que valora: claridad, alineación al PDA, distractores
              y una redacción alternativa del enunciado, las respuestas y la argumentación. Puede aplicar las sugerencias en el
              formulario y decide si guarda; queda en el linaje como edición del juez. <strong>A diferencia del alta, sí envía el contenido del reactivo
              a Azure OpenAI</strong> (sin datos de personas), por eso requiere autorización del área. Usa el mismo límite diario.
            </p>
            <label>Sugerencias por usuario al día
              <input type="number" min={1} max={1000} value={limite} onChange={(e) => setLimite(e.target.value)} />
              {errores.limiteDiario?.map((m) => <p key={m} className="error" role="alert">{m}</p>)}
            </label>
            <div className="acciones"><button type="submit" disabled={ocupado}>{ocupado ? 'Guardando…' : 'Guardar'}</button></div>
          </form>

          <h2>Uso de hoy</h2>
          <p><strong>{config.sugerenciasHoy.toLocaleString('es-MX')}</strong> sugerencias pedidas por <strong>{config.usuariosHoy}</strong> {config.usuariosHoy === 1 ? 'usuario' : 'usuarios'}. El detalle está en la Bitácora (acciones IA_SUGERENCIA e IA_RESULTADO).</p>

          <h2>Conexión</h2>
          <div className="tabla-contenedor">
            <table className="tabla">
              <tbody>
                <tr><th scope="row">Estado</th><td><span className={`insignia ${config.configurada ? 'estatus-1' : 'estatus-4'}`}>{config.configurada ? 'Configurada' : 'Sin configurar'}</span></td></tr>
                <tr><th scope="row">Endpoint</th><td>{config.endpoint || '—'}</td></tr>
                <tr><th scope="row">Despliegue (modelo)</th><td>{config.deployment || '—'}</td></tr>
                <tr><th scope="row">Llave de API</th><td>{config.origenLlave}</td></tr>
              </tbody>
            </table>
          </div>
        </>
      )}
    </div>
  )
}
