import { Fragment, useEffect, useState, type FormEvent } from 'react'
import { api, ApiError, descargar } from '../../api'
import type { BitacoraEntrada, Pagina, UsuarioResumen } from '../../tipos'
import Plegable from '../../Plegable'

const TAMANO = 50

interface Filtros {
  reactivoClave: string
  usuarioId: string
  accion: string
  entidad: string
  campo: string
  desde: string
  hasta: string
  descifrar: boolean
}

const vacios: Filtros = { reactivoClave: '', usuarioId: '', accion: '', entidad: '', campo: '', desde: '', hasta: '', descifrar: false }

const ACCIONES = ['INSERT', 'UPDATE', 'DELETE', 'ASIGNACION', 'ESTATUS', 'SELECCION_EXAMEN', 'QUITAR_EXAMEN', 'ORDEN_EXAMEN', 'ROTACION_LLAVE', 'DESCIFRAR_BITACORA', 'EXPORTAR_BITACORA']
const ENTIDADES = ['Reactivo', 'ReactivoRespuesta', 'ReactivoAsignacion', 'ReactivoEvaluacion', 'Examen', 'ExamenReactivo', 'Usuario', 'Bitacora']

function consulta(f: Filtros, extra: Record<string, string>) {
  const q = new URLSearchParams(extra)
  for (const k of ['reactivoClave', 'usuarioId', 'accion', 'entidad', 'campo', 'desde', 'hasta'] as const) {
    if (f[k].trim()) q.set(k, f[k].trim())
  }
  if (f.descifrar) q.set('descifrar', 'true')
  return q.toString()
}

const fechaHora = (iso: string) => new Date(iso).toLocaleString('es-MX', { dateStyle: 'short', timeStyle: 'medium' })

/** Los valores cifrados llegan en hexadecimal: se acortan para la tabla y se pueden expandir. */
function Valor({ crudo, descifrado, estado }: { crudo: string | null; descifrado: string | null; estado: string | null }) {
  if (descifrado !== null) return <span className="valor-descifrado">{descifrado}</span>
  if (crudo === null) return <span className="suave">—</span>
  if (estado && estado !== 'Descifrado') return <span className="suave" title={crudo}>({estado})</span>
  return <span className="valor-hex" title={crudo}>{crudo.length > 40 ? `${crudo.slice(0, 40)}…` : crudo}</span>
}

/** Consulta de la bitácora con filtros y exportación (RF-22, CU-07). Solo ADMIN. */
export default function Bitacora() {
  const [usuarios, setUsuarios] = useState<UsuarioResumen[]>([])
  const [borrador, setBorrador] = useState<Filtros>(vacios)
  const [aplicados, setAplicados] = useState<Filtros>(vacios)
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<BitacoraEntrada> | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [exportando, setExportando] = useState(false)
  const [abierta, setAbierta] = useState<number | null>(null)

  useEffect(() => {
    api.get<Pagina<UsuarioResumen>>('/api/admin/usuarios?tamano=100').then((p) => setUsuarios(p.items)).catch(() => setUsuarios([]))
  }, [])

  useEffect(() => {
    let vigente = true
    setCargando(true)
    setError('')
    setErrores({})
    api
      .get<Pagina<BitacoraEntrada>>(`/api/bitacora?${consulta(aplicados, { pagina: String(pagina), tamano: String(TAMANO) })}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => {
        if (!vigente) return
        setError(e instanceof Error ? e.message : 'No se pudo cargar la bitácora.')
        if (e instanceof ApiError) setErrores(e.errores ?? {})
      })
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [aplicados, pagina])

  const campo = (k: keyof Filtros) => (e: { target: { value: string } }) => setBorrador({ ...borrador, [k]: e.target.value })

  function buscar(e: FormEvent) {
    e.preventDefault()
    if (borrador.descifrar && !window.confirm('Descifrar muestra contenido de reactivos y deja constancia del acceso en la bitácora. ¿Continuar?')) return
    setPagina(1)
    setAplicados(borrador)
  }

  async function exportar(formato: 'csv' | 'xlsx') {
    if (aplicados.descifrar && !window.confirm('La exportación incluirá contenido descifrado y quedará registrada en la bitácora. ¿Continuar?')) return
    setExportando(true)
    setError('')
    try {
      await descargar(`/api/bitacora/exportar?${consulta(aplicados, { formato })}`, `bitacora.${formato}`)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo exportar la bitácora.')
    } finally {
      setExportando(false)
    }
  }

  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const hayDescifrado = aplicados.descifrar

  return (
    <section>
      <div className="encabezado">
        <h1>Bitácora</h1>
        <div className="acciones">
          <button type="button" className="secundario" disabled={exportando} onClick={() => exportar('csv')}>Exportar CSV</button>
          <button type="button" className="secundario" disabled={exportando} onClick={() => exportar('xlsx')}>Exportar Excel</button>
        </div>
      </div>
      <p className="suave">La exportación usa los filtros aplicados. Los valores cifrados se muestran en hexadecimal; las imágenes, por su huella (HMAC).</p>

      <Plegable>
      <form className="filtros tarjeta" onSubmit={buscar}>
        <label>Clave de reactivo (prefijo)<input value={borrador.reactivoClave} onChange={campo('reactivoClave')} /></label>
        <label>Usuario
          <select value={borrador.usuarioId} onChange={campo('usuarioId')}>
            <option value="">Todos</option>
            {usuarios.map((u) => <option key={u.usuarioId} value={u.usuarioId}>{u.nombreUsuario}</option>)}
          </select>
        </label>
        <label>Acción
          <input list="acciones" value={borrador.accion} onChange={campo('accion')} />
          <datalist id="acciones">{ACCIONES.map((a) => <option key={a} value={a} />)}</datalist>
        </label>
        <label>Entidad
          <input list="entidades" value={borrador.entidad} onChange={campo('entidad')} />
          <datalist id="entidades">{ENTIDADES.map((a) => <option key={a} value={a} />)}</datalist>
        </label>
        <label>Campo<input value={borrador.campo} onChange={campo('campo')} /></label>
        <label>Desde<input type="date" value={borrador.desde} onChange={campo('desde')} /></label>
        <label>Hasta<input type="date" value={borrador.hasta} onChange={campo('hasta')} /></label>
        <label className="casilla">
          <input type="checkbox" checked={borrador.descifrar} onChange={(e) => setBorrador({ ...borrador, descifrar: e.target.checked })} />
          Descifrar contenido
        </label>
        <div className="acciones">
          <button type="submit">Buscar</button>
          <button type="button" className="secundario" onClick={() => { setBorrador(vacios); setPagina(1); setAplicados(vacios) }}>Limpiar</button>
        </div>
      </form>
      </Plegable>

      {error && <p className="error" role="alert">{error}</p>}
      {Object.entries(errores).map(([k, ms]) => ms.map((m) => <p key={k + m} className="error" role="alert">{m}</p>))}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead>
            <tr><th>Fecha</th><th>Usuario</th><th>Reactivo</th><th>Entidad</th><th>Acción</th><th>Campo</th><th>Valor anterior</th><th>Valor nuevo</th></tr>
          </thead>
          <tbody>
            {datos?.items.map((b) => (
              <Fragment key={b.bitacoraId}>
                <tr className="fila-clic" onClick={() => setAbierta(abierta === b.bitacoraId ? null : b.bitacoraId)}>
                  <td>{fechaHora(b.fechaHora)}</td>
                  <td>{b.usuario ?? '—'}</td>
                  <td>{b.reactivoClave ?? '—'}</td>
                  <td>{b.entidad} #{b.entidadId}</td>
                  <td>{b.accion}</td>
                  <td>{b.campo ?? '—'}</td>
                  <td><Valor crudo={b.valorAnterior} descifrado={hayDescifrado ? b.valorAnteriorDescifrado : null} estado={hayDescifrado ? b.estadoDescifrado : null} /></td>
                  <td><Valor crudo={b.valorNuevo} descifrado={hayDescifrado ? b.valorNuevoDescifrado : null} estado={hayDescifrado ? b.estadoDescifrado : null} /></td>
                </tr>
                {abierta === b.bitacoraId && (
                  <tr>
                    <td colSpan={8}>
                      <dl className="datos">
                        <div><dt>Equipo</dt><dd>{b.equipo ?? '—'}</dd></div>
                        <div><dt>Id de bitácora</dt><dd>{b.bitacoraId}</dd></div>
                      </dl>
                      <p className="valor-completo"><strong>Anterior:</strong> {(hayDescifrado ? b.valorAnteriorDescifrado : null) ?? b.valorAnterior ?? '—'}</p>
                      <p className="valor-completo"><strong>Nuevo:</strong> {(hayDescifrado ? b.valorNuevoDescifrado : null) ?? b.valorNuevo ?? '—'}</p>
                    </td>
                  </tr>
                )}
              </Fragment>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={8} className="suave">No hay registros con esos filtros.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total.toLocaleString('es-MX')} registros</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
        </div>
      )}
    </section>
  )
}
