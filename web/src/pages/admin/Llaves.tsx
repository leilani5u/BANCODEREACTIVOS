import { useEffect, useState, type FormEvent } from 'react'
import { api, detalleError } from '../../api'
import { fechaCorta } from '../../fechas'
import type { LlaveAdmin, ResultadoReenvuelto } from '../../tipos'

/** Llaves de cifrado (RF-04, RF-26): consulta de metadatos, rotación de la llave maestra y reenvuelto de llaves de datos. */
export default function Llaves() {
  const [llaves, setLlaves] = useState<LlaveAdmin[] | null>(null)
  const [error, setError] = useState('')
  const [recarga, setRecarga] = useState(0)
  const [alias, setAlias] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [ocupado, setOcupado] = useState(false)
  const [lote, setLote] = useState('200')
  const [resultado, setResultado] = useState<ResultadoReenvuelto | null>(null)
  const [aviso, setAviso] = useState('')

  useEffect(() => {
    let vigente = true
    api.get<LlaveAdmin[]>('/api/admin/llaves').then((d) => vigente && setLlaves(d)).catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar las llaves.').mensaje))
    return () => {
      vigente = false
    }
  }, [recarga])

  async function rotar(ev: FormEvent) {
    ev.preventDefault()
    setError('')
    setAviso('')
    setErrores({})
    if (!alias.trim()) {
      setErrores({ alias: ['El alias de la nueva llave es obligatorio.'] })
      return
    }
    if (!window.confirm(`Se creará la llave "${alias.trim()}" como la llave activa y la actual se retirará. Los datos existentes se reenvuelven después. ¿Continuar?`)) return
    setOcupado(true)
    try {
      await api.post('/api/admin/llaves/rotar', { alias: alias.trim() })
      setAlias('')
      setAviso('Rotación registrada. Ahora reenvuelva las llaves de datos hasta que no queden pendientes.')
      setRecarga((n) => n + 1)
    } catch (e) {
      const d = detalleError(e, 'No se pudo rotar la llave.')
      setError(d.mensaje)
      setErrores(d.errores)
    } finally {
      setOcupado(false)
    }
  }

  async function reenvolver() {
    const n = Number(lote)
    if (!Number.isInteger(n) || n < 1) {
      setError('El tamaño del lote debe ser un entero positivo.')
      return
    }
    setOcupado(true)
    setError('')
    setAviso('')
    try {
      setResultado(await api.post<ResultadoReenvuelto>(`/api/admin/llaves/reenvolver?lote=${n}`))
      setRecarga((x) => x + 1)
    } catch (e) {
      setError(detalleError(e, 'No se pudo reenvolver las llaves de datos.').mensaje)
    } finally {
      setOcupado(false)
    }
  }

  const pendientes = llaves?.filter((l) => !l.activa).reduce((s, l) => s + l.dekEnUso, 0) ?? 0

  return (
    <div>
      <p className="suave">
        Aquí solo se ven metadatos: las llaves nunca se guardan en la base de datos. Sin la llave maestra el contenido es irrecuperable;
        conserve su respaldo en el almacén de llaves.
      </p>

      {error && <p className="error" role="alert">{error}</p>}
      {aviso && <p className="exito" role="status">{aviso}</p>}

      {!llaves && !error && <p className="suave">Cargando…</p>}
      {llaves && (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead><tr><th>Alias</th><th>Algoritmo</th><th>Estado</th><th>Creada</th><th>Retirada</th><th>Llaves de datos en uso</th></tr></thead>
            <tbody>
              {llaves.map((l) => (
                <tr key={l.llaveCifradoId}>
                  <td>{l.alias}</td><td>{l.algoritmo}</td>
                  <td><span className={`insignia ${l.activa ? 'estatus-1' : 'estatus-4'}`}>{l.activa ? 'Activa' : 'Retirada'}</span></td>
                  <td>{fechaCorta(l.fechaCreacion)}</td><td>{fechaCorta(l.fechaRetiro)}</td><td>{l.dekEnUso.toLocaleString('es-MX')}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      <h2>Rotar llave maestra</h2>
      <form className="tarjeta formulario-ancho" onSubmit={rotar} noValidate>
        <label>Alias de la nueva llave
          <input value={alias} onChange={(e) => setAlias(e.target.value)} maxLength={150} />
          {errores.alias?.map((m) => <p key={m} className="error" role="alert">{m}</p>)}
        </label>
        <div className="acciones"><button type="submit" disabled={ocupado}>Rotar llave</button></div>
      </form>

      <h2>Reenvolver llaves de datos</h2>
      <div className="tarjeta formulario-ancho">
        <p>
          Tras una rotación, las llaves de datos siguen envueltas con la llave retirada.{' '}
          Pendientes: <strong>{pendientes.toLocaleString('es-MX')}</strong>.
          {pendientes === 0 && ' La llave retirada ya puede darse de baja del almacén.'}
        </p>
        <label>Tamaño del lote<input type="number" min={1} value={lote} onChange={(e) => setLote(e.target.value)} /></label>
        <div className="acciones"><button type="button" disabled={ocupado} onClick={reenvolver}>{ocupado ? 'Procesando…' : 'Reenvolver lote'}</button></div>

        {resultado && (
          <div role="status">
            <p>Procesados: <strong>{resultado.procesados}</strong> · Fallidos: <strong>{resultado.fallidos}</strong> · Pendientes: <strong>{resultado.pendientes}</strong></p>
            {resultado.errores.length > 0 && (
              <ul className="errores-envio">{resultado.errores.map((e) => <li key={`${e.entidad}-${e.id}`}>{e.entidad} #{e.id}: {e.error}</li>)}</ul>
            )}
          </div>
        )}
      </div>
    </div>
  )
}
