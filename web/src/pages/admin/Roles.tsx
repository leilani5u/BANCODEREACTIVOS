import { useEffect, useState, type FormEvent } from 'react'
import { api, detalleError } from '../../api'
import type { RolAdmin } from '../../tipos'

interface Form {
  clave: string
  nombre: string
  descripcion: string
  activo: boolean
}

const vacio: Form = { clave: '', nombre: '', descripcion: '', activo: true }

/** Catálogo de roles (RF-03). Los cuatro roles del sistema no se pueden desactivar: sus permisos viven en el código. */
export default function Roles() {
  const [roles, setRoles] = useState<RolAdmin[] | null>(null)
  const [error, setError] = useState('')
  const [recarga, setRecarga] = useState(0)
  const [editando, setEditando] = useState<'nuevo' | RolAdmin | null>(null)
  const [form, setForm] = useState<Form>(vacio)
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [errorForm, setErrorForm] = useState('')
  const [enviando, setEnviando] = useState(false)

  useEffect(() => {
    let vigente = true
    api.get<RolAdmin[]>('/api/admin/roles').then((r) => vigente && setRoles(r)).catch((e) => vigente && setError(detalleError(e, 'No se pudo cargar los roles.').mensaje))
    return () => {
      vigente = false
    }
  }, [recarga])

  function abrir(r: RolAdmin | 'nuevo') {
    setForm(r === 'nuevo' ? vacio : { clave: r.clave, nombre: r.nombre, descripcion: r.descripcion ?? '', activo: r.activo })
    setErrores({})
    setErrorForm('')
    setEditando(r)
  }

  async function guardar(ev: FormEvent) {
    ev.preventDefault()
    const nuevo = editando === 'nuevo'
    const locales: Record<string, string[]> = {}
    if (nuevo && !form.clave.trim()) locales.clave = ['La clave es obligatoria.']
    if (!form.nombre.trim()) locales.nombre = ['El nombre es obligatorio.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return

    setEnviando(true)
    setErrorForm('')
    try {
      if (nuevo) await api.post('/api/admin/roles', { clave: form.clave.trim().toUpperCase(), nombre: form.nombre.trim(), descripcion: form.descripcion.trim() || null })
      else await api.put(`/api/admin/roles/${(editando as RolAdmin).rolId}`, { nombre: form.nombre.trim(), descripcion: form.descripcion.trim() || null, activo: form.activo })
      setEditando(null)
      setRecarga((n) => n + 1)
    } catch (e) {
      const d = detalleError(e, 'No se pudo guardar el rol.')
      setErrorForm(d.mensaje)
      setErrores(d.errores)
    } finally {
      setEnviando(false)
    }
  }

  const msg = (c: string) => errores[c]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)
  const nuevo = editando === 'nuevo'
  const sistema = editando && editando !== 'nuevo' && editando.esDelSistema

  return (
    <div>
      <div className="encabezado">
        <p className="suave">Los roles ADMIN, CAPT, JUEZ y DISEÑADOR son del sistema. Un rol nuevo no otorga permisos por sí solo.</p>
        <button type="button" onClick={() => abrir('nuevo')}>Nuevo rol</button>
      </div>

      {editando && (
        <form className="tarjeta formulario-ancho" onSubmit={guardar} noValidate>
          <h2>{nuevo ? 'Nuevo rol' : `Editar ${(editando as RolAdmin).clave}`}</h2>
          <div className="fila">
            <label>Clave<input value={form.clave} onChange={(e) => setForm({ ...form, clave: e.target.value })} readOnly={!nuevo} maxLength={20} />{msg('clave')}</label>
            <label>Nombre<input value={form.nombre} onChange={(e) => setForm({ ...form, nombre: e.target.value })} maxLength={60} />{msg('nombre')}</label>
          </div>
          <label>Descripción<textarea value={form.descripcion} onChange={(e) => setForm({ ...form, descripcion: e.target.value })} rows={2} maxLength={250} />{msg('descripcion')}</label>
          {!nuevo && (
            <label className="casilla">
              <input type="checkbox" checked={form.activo} disabled={!!sistema} onChange={(e) => setForm({ ...form, activo: e.target.checked })} />
              Activo{sistema && <span className="suave"> (los roles del sistema no se desactivan)</span>}
            </label>
          )}
          {errorForm && <p className="error" role="alert">{errorForm}</p>}
          <div className="acciones">
            <button type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Guardar'}</button>
            <button type="button" className="secundario" onClick={() => setEditando(null)}>Cancelar</button>
          </div>
        </form>
      )}

      {error && <p className="error" role="alert">{error}</p>}
      {!roles && !error && <p className="suave">Cargando…</p>}

      {roles && (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead><tr><th>Clave</th><th>Nombre</th><th>Descripción</th><th>Usuarios</th><th>Estado</th><th></th></tr></thead>
            <tbody>
              {roles.map((r) => (
                <tr key={r.rolId}>
                  <td>{r.clave}{r.esDelSistema && <span className="insignia estatus-3">Sistema</span>}</td>
                  <td>{r.nombre}</td>
                  <td className="celda-ancha">{r.descripcion ?? '—'}</td>
                  <td>{r.numUsuarios}</td>
                  <td><span className={`insignia ${r.activo ? 'estatus-1' : 'estatus-4'}`}>{r.activo ? 'Activo' : 'Inactivo'}</span></td>
                  <td><button type="button" className="secundario" onClick={() => abrir(r)}>Editar</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}
