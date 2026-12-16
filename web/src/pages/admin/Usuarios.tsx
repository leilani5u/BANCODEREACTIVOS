import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { api, detalleError } from '../../api'
import { fechaCorta } from '../../fechas'
import type { Pagina, RolAdmin, UsuarioAdmin, UsuarioConPassword } from '../../tipos'
import Plegable from '../../Plegable'

const TAMANO = 20

interface Formulario {
  nombreUsuario: string
  nombre: string
  apellidoPaterno: string
  apellidoMaterno: string
  correo: string
  rolId: string
  /** Roles adicionales (script 029): el mismo usuario puede, p. ej., elaborar y juecear. */
  adicionales: number[]
  generar: boolean
  password: string
}

const vacio: Formulario = { nombreUsuario: '', nombre: '', apellidoPaterno: '', apellidoMaterno: '', correo: '', rolId: '', adicionales: [], generar: true, password: '' }

const nombreCompleto = (u: UsuarioAdmin) => [u.nombre, u.apellidoPaterno, u.apellidoMaterno].filter(Boolean).join(' ')

/** Catálogo de usuarios (RF-02): alta, edición, baja lógica, cambio de rol, restablecer contraseña y desbloqueo. */
export default function Usuarios() {
  const [roles, setRoles] = useState<RolAdmin[]>([])
  const [texto, setTexto] = useState('')
  const [rolFiltro, setRolFiltro] = useState('')
  const [activoFiltro, setActivoFiltro] = useState('')
  const [aplicados, setAplicados] = useState({ texto: '', rol: '', activo: '' })
  const [pagina, setPagina] = useState(1)
  const [datos, setDatos] = useState<Pagina<UsuarioAdmin> | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')
  const [recarga, setRecarga] = useState(0)

  /** null = sin formulario; 'nuevo' o el usuario en edición. */
  const [editando, setEditando] = useState<'nuevo' | UsuarioAdmin | null>(null)
  const [form, setForm] = useState<Formulario>(vacio)
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [errorForm, setErrorForm] = useState('')
  const [enviando, setEnviando] = useState(false)
  const [temporal, setTemporal] = useState<{ usuario: string; password: string } | null>(null)

  useEffect(() => {
    api.get<RolAdmin[]>('/api/admin/roles').then(setRoles).catch(() => setRoles([]))
  }, [])

  useEffect(() => {
    let vigente = true
    setCargando(true)
    const q = new URLSearchParams({ pagina: String(pagina), tamano: String(TAMANO) })
    if (aplicados.texto) q.set('texto', aplicados.texto)
    if (aplicados.rol) q.set('rolId', aplicados.rol)
    if (aplicados.activo) q.set('activo', aplicados.activo)
    api
      .get<Pagina<UsuarioAdmin>>(`/api/admin/usuarios?${q}`)
      .then((d) => vigente && setDatos(d))
      .catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar los usuarios.').mensaje))
      .finally(() => vigente && setCargando(false))
    return () => {
      vigente = false
    }
  }, [aplicados, pagina, recarga])

  const recargar = useCallback(() => setRecarga((n) => n + 1), [])

  function abrirNuevo() {
    setForm({ ...vacio, rolId: roles.find((r) => r.activo)?.rolId.toString() ?? '' })
    setErrores({})
    setErrorForm('')
    setEditando('nuevo')
  }

  function abrirEdicion(u: UsuarioAdmin) {
    setForm({ ...vacio, nombreUsuario: u.nombreUsuario, nombre: u.nombre, apellidoPaterno: u.apellidoPaterno, apellidoMaterno: u.apellidoMaterno ?? '', correo: u.correo, rolId: String(u.rolId), adicionales: u.rolesAdicionales ?? [] })
    setErrores({})
    setErrorForm('')
    setEditando(u)
  }

  async function guardar(ev: FormEvent) {
    ev.preventDefault()
    setErrorForm('')
    const nuevo = editando === 'nuevo'
    const locales: Record<string, string[]> = {}
    if (nuevo && !form.nombreUsuario.trim()) locales.nombreUsuario = ['El usuario es obligatorio.']
    if (!form.nombre.trim()) locales.nombre = ['El nombre es obligatorio.']
    if (!form.apellidoPaterno.trim()) locales.apellidoPaterno = ['El apellido paterno es obligatorio.']
    if (!form.correo.trim()) locales.correo = ['El correo es obligatorio.']
    if (!form.rolId) locales.rolId = ['Seleccione un rol.']
    if (nuevo && !form.generar && !form.password) locales.password = ['Indique la contraseña o genere una temporal.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    const base = {
      nombre: form.nombre.trim(), apellidoPaterno: form.apellidoPaterno.trim(),
      apellidoMaterno: form.apellidoMaterno.trim() || null, correo: form.correo.trim(), rolId: Number(form.rolId),
      rolesAdicionales: form.adicionales.filter((r) => String(r) !== form.rolId),
    }
    setEnviando(true)
    try {
      if (nuevo) {
        const r = await api.post<UsuarioConPassword>('/api/admin/usuarios', {
          nombreUsuario: form.nombreUsuario.trim(), ...base,
          generarPassword: form.generar, password: form.generar ? null : form.password,
        })
        if (r.passwordTemporal) setTemporal({ usuario: r.usuario.nombreUsuario, password: r.passwordTemporal })
      } else {
        await api.put(`/api/admin/usuarios/${(editando as UsuarioAdmin).usuarioId}`, base)
      }
      setEditando(null)
      recargar()
    } catch (e) {
      const d = detalleError(e, 'No se pudo guardar el usuario.')
      setErrorForm(d.mensaje)
      setErrores(d.errores)
    } finally {
      setEnviando(false)
    }
  }

  async function accion(u: UsuarioAdmin, ruta: string, confirmacion?: string) {
    if (confirmacion && !window.confirm(confirmacion)) return
    setError('')
    try {
      const r = await api.post<UsuarioConPassword | UsuarioAdmin>(`/api/admin/usuarios/${u.usuarioId}/${ruta}`, ruta === 'restablecer-password' ? { generarPassword: true } : undefined)
      if ('passwordTemporal' in r && r.passwordTemporal) setTemporal({ usuario: u.nombreUsuario, password: r.passwordTemporal })
      recargar()
    } catch (e) {
      setError(detalleError(e, 'No se pudo completar la operación.').mensaje)
    }
  }

  const alternarAdicional = (rolId: number) => setForm({
    ...form,
    adicionales: form.adicionales.includes(rolId) ? form.adicionales.filter((r) => r !== rolId) : [...form.adicionales, rolId],
  })
  const campo = (k: keyof Formulario) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value })
  const msg = (c: string) => errores[c]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)
  const totalPaginas = datos ? Math.max(1, Math.ceil(datos.total / datos.tamano)) : 1
  const nuevo = editando === 'nuevo'

  return (
    <div>
      <div className="encabezado">
        <Plegable>
        <form className="acciones" onSubmit={(e) => { e.preventDefault(); setPagina(1); setAplicados({ texto: texto.trim(), rol: rolFiltro, activo: activoFiltro }) }}>
          <input placeholder="Buscar usuario, correo o nombre" value={texto} onChange={(e) => setTexto(e.target.value)} className="entrada-corta" />
          <select value={rolFiltro} onChange={(e) => setRolFiltro(e.target.value)} className="entrada-corta" aria-label="Rol">
            <option value="">Todos los roles</option>
            {roles.map((r) => <option key={r.rolId} value={r.rolId}>{r.nombre}</option>)}
          </select>
          <select value={activoFiltro} onChange={(e) => setActivoFiltro(e.target.value)} className="entrada-corta" aria-label="Estado">
            <option value="">Activos e inactivos</option>
            <option value="true">Activos</option>
            <option value="false">De baja</option>
          </select>
          <button type="submit">Buscar</button>
        </form>
        </Plegable>
        <button type="button" onClick={abrirNuevo}>Nuevo usuario</button>
      </div>

      {temporal && (
        <div className="tarjeta aviso-temporal" role="status">
          <p>Contraseña temporal de <strong>{temporal.usuario}</strong>. Se muestra una sola vez; entréguela al usuario por un canal seguro.</p>
          <p><code className="contrasena">{temporal.password}</code></p>
          <div className="acciones">
            <button type="button" className="secundario" onClick={() => navigator.clipboard?.writeText(temporal.password)}>Copiar</button>
            <button type="button" onClick={() => setTemporal(null)}>Ya la anoté</button>
          </div>
        </div>
      )}

      {editando && (
        <form className="tarjeta formulario-ancho" onSubmit={guardar} noValidate>
          <h2>{nuevo ? 'Nuevo usuario' : `Editar ${(editando as UsuarioAdmin).nombreUsuario}`}</h2>
          <div className="fila">
            <label>Usuario<input value={form.nombreUsuario} onChange={campo('nombreUsuario')} readOnly={!nuevo} />{msg('nombreUsuario')}</label>
            <label>Correo<input type="email" value={form.correo} onChange={campo('correo')} />{msg('correo')}</label>
          </div>
          <div className="fila">
            <label>Nombre<input value={form.nombre} onChange={campo('nombre')} />{msg('nombre')}</label>
            <label>Apellido paterno<input value={form.apellidoPaterno} onChange={campo('apellidoPaterno')} />{msg('apellidoPaterno')}</label>
            <label>Apellido materno<input value={form.apellidoMaterno} onChange={campo('apellidoMaterno')} />{msg('apellidoMaterno')}</label>
          </div>
          <label>Rol principal
            <select value={form.rolId} onChange={campo('rolId')}>
              <option value="">Seleccione…</option>
              {roles.filter((r) => r.activo || String(r.rolId) === form.rolId).map((r) => <option key={r.rolId} value={r.rolId}>{r.nombre}</option>)}
            </select>
            {msg('rolId')}
            <span className="suave">Decide la pantalla de inicio.</span>
          </label>
          <fieldset className="grupo">
            <legend>Roles adicionales</legend>
            <p className="suave" style={{ margin: '0 0 6px' }}>
              El usuario verá en su menú las secciones de todos sus roles. Un elaborador puede ser también revisor par o juez,
              pero nunca revisa ni juecea lo que él mismo elaboró.
            </p>
            {roles.filter((r) => String(r.rolId) !== form.rolId && (r.activo || form.adicionales.includes(r.rolId))).map((r) => (
              <label key={r.rolId} className="casilla">
                <input type="checkbox" checked={form.adicionales.includes(r.rolId)} onChange={() => alternarAdicional(r.rolId)} />
                {r.nombre}
              </label>
            ))}
            {msg('rolesAdicionales')}
          </fieldset>
          {nuevo && (
            <fieldset className="grupo">
              <legend>Contraseña inicial</legend>
              <label className="casilla"><input type="radio" checked={form.generar} onChange={() => setForm({ ...form, generar: true })} />Generar una contraseña temporal</label>
              <label className="casilla"><input type="radio" checked={!form.generar} onChange={() => setForm({ ...form, generar: false })} />Indicarla yo</label>
              {!form.generar && <label>Contraseña<input type="password" value={form.password} onChange={campo('password')} autoComplete="new-password" /></label>}
              {msg('password')}
            </fieldset>
          )}
          {errorForm && <p className="error" role="alert">{errorForm}</p>}
          <div className="acciones">
            <button type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Guardar'}</button>
            <button type="button" className="secundario" onClick={() => setEditando(null)}>Cancelar</button>
          </div>
        </form>
      )}

      {error && <p className="error" role="alert">{error}</p>}

      <div className="tabla-contenedor">
        <table className="tabla">
          <thead><tr><th>Usuario</th><th>Nombre</th><th>Rol</th><th>Estado</th><th>Último acceso</th><th></th></tr></thead>
          <tbody>
            {datos?.items.map((u) => (
              <tr key={u.usuarioId}>
                <td>{u.nombreUsuario}<br /><span className="suave">{u.correo}</span></td>
                <td>{nombreCompleto(u)}</td>
                <td>{u.rolNombre}{u.rolesAdicionalesNombres && <><br /><span className="suave">También: {u.rolesAdicionalesNombres}</span></>}</td>
                <td>
                  <span className={`insignia ${u.activo ? 'estatus-1' : 'estatus-4'}`}>{u.activo ? 'Activo' : 'De baja'}</span>
                  {u.bloqueado && <span className="insignia vencida">Bloqueado</span>}
                  {u.debeCambiarPassword && <span className="insignia estatus-2">Contraseña temporal</span>}
                </td>
                <td>{fechaCorta(u.ultimoAcceso)}</td>
                <td className="acciones">
                  <button type="button" className="secundario" onClick={() => abrirEdicion(u)}>Editar</button>
                  <button type="button" className="secundario" onClick={() => accion(u, 'restablecer-password', `¿Restablecer la contraseña de ${u.nombreUsuario}? Se generará una temporal y se cerrarán sus sesiones.`)}>Restablecer contraseña</button>
                  {u.bloqueado && <button type="button" className="secundario" onClick={() => accion(u, 'desbloquear')}>Desbloquear</button>}
                  {u.activo
                    ? <button type="button" className="secundario" onClick={() => accion(u, 'baja', `¿Dar de baja a ${u.nombreUsuario}? Ya no podrá iniciar sesión.`)}>Dar de baja</button>
                    : <button type="button" className="secundario" onClick={() => accion(u, 'alta')}>Reactivar</button>}
                </td>
              </tr>
            ))}
            {datos && datos.items.length === 0 && <tr><td colSpan={6} className="suave">No hay usuarios con esos filtros.</td></tr>}
          </tbody>
        </table>
      </div>
      {cargando && <p className="suave">Cargando…</p>}

      {datos && datos.total > 0 && (
        <div className="paginacion">
          <button type="button" className="secundario" disabled={pagina <= 1 || cargando} onClick={() => setPagina(pagina - 1)}>Anterior</button>
          <span>Página {pagina} de {totalPaginas} · {datos.total} usuarios</span>
          <button type="button" className="secundario" disabled={pagina >= totalPaginas || cargando} onClick={() => setPagina(pagina + 1)}>Siguiente</button>
        </div>
      )}
    </div>
  )
}
