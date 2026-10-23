import { useState, type FormEvent, type MouseEvent } from 'react'
import { Navigate, useLocation } from 'react-router-dom'
import { useAuth } from '../../auth'
import css from '../estilos/Main.css?inline'
import { inicioSbr } from '../inicio'

const CLAVE_RECORDAR = 'sbr.usuario'
const ROJO = '#A01B1B'

/** Usuario recordado en este navegador (el almacenamiento puede no estar disponible: se ignora). */
function leerRecordado() {
  try { return localStorage.getItem(CLAVE_RECORDAR) ?? '' } catch { return '' }
}
function guardarRecordado(usuario: string | null) {
  try {
    if (usuario) localStorage.setItem(CLAVE_RECORDAR, usuario)
    else localStorage.removeItem(CLAVE_RECORDAR)
  } catch { /* sin almacenamiento: no se recuerda */ }
}

const MensajeError = ({ m }: { m: string }) => <p role="alert" style={{ margin: '0px', fontSize: '14px', color: ROJO }}>{m}</p>

/**
 * Pantalla del diseño: design/static/Main.html (marcado y estilos sin cambios). Inicio de sesión (RF-01) con
 * POST /api/auth/login. Con contraseña temporal, la columna derecha pasa a "Cambiar contraseña" con los mismos campos
 * del diseño. Al entrar lleva a la pantalla de origen o a la de inicio del rol.
 */
export default function Login() {
  const { sesion, sesionExpirada, iniciarSesion, cambiarPassword, cerrarSesion } = useAuth()
  const { state } = useLocation() as { state: { desde?: string } | null }

  const [usuario, setUsuario] = useState(leerRecordado)
  const [recordar, setRecordar] = useState(() => leerRecordado() !== '')
  const [password, setPassword] = useState('')
  const [nueva, setNueva] = useState('')
  const [confirmacion, setConfirmacion] = useState('')
  const [error, setError] = useState('')
  const [ayuda, setAyuda] = useState(false)
  const [enviando, setEnviando] = useState(false)

  if (sesion === undefined) return null
  if (sesion && !sesion.debeCambiarPassword) {
    const desde = state?.desde
    return <Navigate to={desde && desde.startsWith('/sbr') && desde !== '/sbr/login' ? desde : inicioSbr[sesion.rol]} replace />
  }
  const cambiando = sesion?.debeCambiarPassword === true

  async function entrar(e: FormEvent) {
    e.preventDefault()
    setError('')
    if (!usuario.trim() || !password) {
      setError('Escribe tu usuario y tu contraseña.')
      return
    }
    setEnviando(true)
    try {
      await iniciarSesion(usuario.trim(), password)
      guardarRecordado(recordar ? usuario.trim() : null)
      setPassword('')        // si la contraseña es temporal, se pide de nuevo como "actual"
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo iniciar sesión.')
    } finally {
      setEnviando(false)
    }
  }

  async function cambiar(e: FormEvent) {
    e.preventDefault()
    setError('')
    if (nueva !== confirmacion) {
      setError('La confirmación no coincide con la nueva contraseña.')
      return
    }
    setEnviando(true)
    try {
      await cambiarPassword(password, nueva)          // al quedar sin contraseña temporal, la pantalla redirige sola
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo cambiar la contraseña.')
    } finally {
      setEnviando(false)
    }
  }

  function olvido(e: MouseEvent) {
    e.preventDefault()
    setAyuda(!ayuda)
  }

  return (
    <>
      <title>{cambiando ? 'Cambiar contraseña · Banco de Reactivos' : 'Inicio de sesión · Banco de Reactivos'}</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '64px 16px' }}>
<div style={{ width: '100%', maxWidth: '1040px', display: 'flex', flexWrap: 'wrap', background: 'rgb(255, 255, 255)', border: '1px solid rgb(226, 223, 234)', borderRadius: '14px', overflow: 'hidden', boxShadow: 'rgba(36, 0, 138, 0.08) 0px 10px 30px' }}>
<section style={{ flex: '1 1 420px', background: 'rgb(36, 0, 138)', color: 'rgb(255, 255, 255)', padding: '48px', display: 'flex', flexDirection: 'column', gap: '20px', boxSizing: 'border-box' }}><p style={{ margin: '0px', fontSize: '13px', letterSpacing: '0.12em', textTransform: 'uppercase', color: 'rgb(207, 203, 217)', fontWeight: '700' }}>SIEG · Dirección de Ingeniería de Software</p><h2 style={{ margin: '0px', fontSize: '36px', lineHeight: '1.15' }}>Sistema de Banco de Reactivos</h2><p style={{ margin: '0px', fontSize: '16px', lineHeight: '1.6', color: 'rgb(228, 225, 238)' }}>Registro, evaluación por jueces y selección de reactivos para los instrumentos de evaluación. El contenido de cada reactivo se almacena cifrado.</p>
<ul style={{ margin: '8px 0px 0px', padding: '0px', listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '12px', fontSize: '15px' }}>
<li style={{ display: 'flex', gap: '12px', alignItems: 'baseline' }}><strong style={{ minWidth: '96px', color: 'rgb(255, 255, 255)' }}>Administrador</strong><span style={{ color: 'rgb(228, 225, 238)' }}>Usuarios, catálogos, asignación y bitácora</span></li>
<li style={{ display: 'flex', gap: '12px', alignItems: 'baseline' }}><strong style={{ minWidth: '96px', color: 'rgb(255, 255, 255)' }}>Capturista</strong><span style={{ color: 'rgb(228, 225, 238)' }}>Registro de reactivos y respuestas</span></li>
<li style={{ display: 'flex', gap: '12px', alignItems: 'baseline' }}><strong style={{ minWidth: '96px', color: 'rgb(255, 255, 255)' }}>Juez</strong><span style={{ color: 'rgb(228, 225, 238)' }}>Evaluación de reactivos asignados</span></li>
<li style={{ display: 'flex', gap: '12px', alignItems: 'baseline' }}><strong style={{ minWidth: '96px', color: 'rgb(255, 255, 255)' }}>Diseñador</strong><span style={{ color: 'rgb(228, 225, 238)' }}>Construcción de evaluaciones</span></li>
</ul>
</section>
{cambiando ? (
<section style={{ flex: '1 1 420px', padding: '48px', display: 'flex', flexDirection: 'column', gap: '22px', boxSizing: 'border-box' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><h2 style={{ margin: '0px', fontSize: '26px', color: 'rgb(36, 0, 138)' }}>Cambiar contraseña</h2><p style={{ margin: '0px', color: 'rgb(94, 90, 110)', fontSize: '15px' }}>Tu contraseña es temporal, {sesion!.nombreUsuario}. Elige una nueva para continuar.</p></div>
<form noValidate onSubmit={cambiar} style={{ display: 'flex', flexDirection: 'column', gap: '18px' }}>
<label className="sbr-fld">Contraseña temporal<input autoComplete="current-password" name="actual" type="password" value={password} onChange={(e) => setPassword(e.target.value)} /></label>
<label className="sbr-fld">Nueva contraseña<input autoComplete="new-password" name="nueva" type="password" value={nueva} onChange={(e) => setNueva(e.target.value)} /></label>
<label className="sbr-fld">Confirmar nueva contraseña<input autoComplete="new-password" name="confirmacion" type="password" value={confirmacion} onChange={(e) => setConfirmacion(e.target.value)} /></label>
{error && <MensajeError m={error} />}
<button className="sbr-btn sbr-btn-p" type="submit" disabled={enviando} style={{ width: '100%', minHeight: '48px', fontSize: '16px' }}>{enviando ? 'Guardando…' : 'Cambiar contraseña'}</button></form>
<p style={{ margin: '0px', padding: '12px 14px', background: 'rgb(243, 241, 248)', borderRadius: '8px', fontSize: '13px', color: 'rgb(94, 90, 110)', lineHeight: '1.5' }}>¿No eres tú? <a href="#" onClick={(e) => { e.preventDefault(); cerrarSesion() }}>Cerrar sesión</a></p></section>
) : (
<section style={{ flex: '1 1 420px', padding: '48px', display: 'flex', flexDirection: 'column', gap: '22px', boxSizing: 'border-box' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><h2 style={{ margin: '0px', fontSize: '26px', color: 'rgb(36, 0, 138)' }}>Iniciar sesión</h2><p style={{ margin: '0px', color: 'rgb(94, 90, 110)', fontSize: '15px' }}>Ingresa con tu cuenta institucional.</p></div>
{sesionExpirada && <p role="status" style={{ margin: '0px', padding: '12px 14px', background: 'rgb(255, 241, 214)', borderRadius: '8px', fontSize: '14px', color: 'rgb(138, 75, 0)', lineHeight: '1.5' }}>Tu sesión expiró o se cerró. Inicia sesión de nuevo para continuar.</p>}
<form noValidate onSubmit={entrar} style={{ display: 'flex', flexDirection: 'column', gap: '18px' }}>
<label className="sbr-fld">Usuario<input autoComplete="username" name="usuario" placeholder="nombre.usuario" type="text" value={usuario} onChange={(e) => setUsuario(e.target.value)} autoFocus={!usuario} /></label>
<label className="sbr-fld">Contraseña<input autoComplete="current-password" name="password" placeholder="••••••••" type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoFocus={!!usuario} /></label>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap', fontSize: '14px' }}>
<label style={{ display: 'flex', gap: '8px', alignItems: 'center', color: 'rgb(58, 54, 72)' }}><input style={{ width: '18px', height: '18px' }} type="checkbox" checked={recordar} onChange={(e) => setRecordar(e.target.checked)} />Recordar usuario</label>
<a href="#" onClick={olvido} aria-expanded={ayuda}>¿Olvidaste tu contraseña?</a></div>
{ayuda && <p role="note" style={{ margin: '0px', fontSize: '14px', color: 'rgb(58, 54, 72)', lineHeight: '1.5' }}>Pide al administrador del sistema que restablezca tu contraseña. Recibirás una temporal y la cambiarás al entrar.</p>}
{error && <MensajeError m={error} />}
<button className="sbr-btn sbr-btn-p" type="submit" disabled={enviando} style={{ width: '100%', minHeight: '48px', fontSize: '16px' }}>{enviando ? 'Ingresando…' : 'Ingresar'}</button></form>
<p style={{ margin: '0px', padding: '12px 14px', background: 'rgb(243, 241, 248)', borderRadius: '8px', fontSize: '13px', color: 'rgb(94, 90, 110)', lineHeight: '1.5' }}>La cuenta se bloquea temporalmente tras varios intentos fallidos. La sesión expira por inactividad.</p></section>
)}
</div>
</main>
    </>
  )
}
