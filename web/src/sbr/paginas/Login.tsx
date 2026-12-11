import { useState, type FormEvent, type MouseEvent } from 'react'
import { Navigate, useLocation } from 'react-router-dom'
import { useAuth } from '../../auth'
import css from '../estilos/Main.css?inline'
import CampoPassword from '../CampoPassword'
import IconoSistema from '../IconoSistema'
import { inicioSbr } from '../inicio'

const CLAVE_RECORDAR = 'sbr.correo'
const ROJO = 'var(--sbr-err)'
/** Enlaces del login (lineamientos SEG): pendientes de que DIS indique el canal de incidencias y el manual vigente. */
const URL_INCIDENCIAS = '#'
const URL_MANUAL = '#'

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
  const { state } = useLocation() as { state: { desde?: string; usuarioId?: number } | null }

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
    // Volver a la pantalla anterior solo si entra la misma cuenta que la dejó (expiró o cambió su contraseña).
    const desde = state?.usuarioId === sesion.usuarioId ? state.desde : undefined
    // Primero la carta de confidencialidad; ella regresa a la pantalla de origen.
    if (sesion.debeAceptarCarta) return <Navigate to="/sbr/carta" replace state={{ desde, usuarioId: sesion.usuarioId }} />
    return <Navigate to={desde && desde.startsWith('/sbr') && desde !== '/sbr/login' ? desde : inicioSbr[sesion.rol]} replace />
  }
  const cambiando = sesion?.debeCambiarPassword === true

  async function entrar(e: FormEvent) {
    e.preventDefault()
    setError('')
    if (!usuario.trim() || !password) {
      setError('Escribe tu correo y tu contraseña.')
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
<main className="sbr-login-main" style={{ flex: '1 1 0%', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '64px 16px' }}>
<div style={{ width: '100%', maxWidth: '1040px', display: 'flex', flexWrap: 'wrap', background: 'var(--sbr-sup)', border: '1px solid var(--sbr-borde)', borderRadius: '4px', overflow: 'hidden', boxShadow: 'none' }}>
<section className="sbr-login-panel" style={{ flex: '1 1 420px', background: '#004B87', color: '#FFFFFF', padding: '48px', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', textAlign: 'center', gap: '20px', boxSizing: 'border-box' }}><span className="sbr-login-logo" style={{ width: '90px', height: '80px', background: 'rgba(255,255,255,.12)', borderRadius: '4px', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><IconoSistema /></span><p style={{ margin: '0px', fontSize: '13px', color: '#D7E3F4', fontWeight: '700' }}>SEG · Dirección de Ingeniería de Software</p><h2 style={{ margin: '0px', fontSize: '24px', lineHeight: '1.15' }}>Banco de Reactivos</h2></section>
{cambiando ? (
<section className="sbr-login-form" style={{ flex: '1 1 420px', padding: '48px', display: 'flex', flexDirection: 'column', gap: '22px', boxSizing: 'border-box' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Cambiar contraseña</h2><p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Tu contraseña es temporal, {sesion!.nombreUsuario}. Elige una nueva para continuar.</p></div>
<form noValidate onSubmit={cambiar} style={{ display: 'flex', flexDirection: 'column', gap: '18px' }}>
<label className="sbr-fld">Contraseña temporal<CampoPassword autoComplete="current-password" name="actual" value={password} onChange={(e) => setPassword(e.target.value)} /></label>
<label className="sbr-fld">Nueva contraseña<CampoPassword autoComplete="new-password" name="nueva" value={nueva} onChange={(e) => setNueva(e.target.value)} /></label>
<label className="sbr-fld">Confirmar nueva contraseña<CampoPassword autoComplete="new-password" name="confirmacion" value={confirmacion} onChange={(e) => setConfirmacion(e.target.value)} /></label>
{error && <MensajeError m={error} />}
<button className="sbr-btn sbr-btn-p sbr-ico-entrar" type="submit" disabled={enviando} style={{ width: '100%', minHeight: '48px', fontSize: '16px' }}>{enviando ? 'Guardando…' : 'Cambiar contraseña'}</button></form>
<p style={{ margin: '0px', padding: '12px 14px', background: 'var(--sbr-tinte)', borderRadius: '4px', fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}>¿No eres tú? <a href="#" onClick={(e) => { e.preventDefault(); cerrarSesion() }}>Cerrar sesión</a></p></section>
) : (
<section className="sbr-login-form" style={{ flex: '1 1 420px', padding: '48px', display: 'flex', flexDirection: 'column', gap: '22px', boxSizing: 'border-box' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Iniciar sesión</h2><p style={{ margin: '0px', color: 'var(--sbr-suave)', fontSize: '15px' }}>Ingresa con tu cuenta institucional. Los campos con * son obligatorios.</p></div>
{sesionExpirada && <p role="status" style={{ margin: '0px', padding: '12px 14px', background: 'var(--sbr-av-f)', borderRadius: '4px', fontSize: '14px', color: 'var(--sbr-av)', lineHeight: '1.5' }}>Tu sesión expiró o se cerró. Inicia sesión de nuevo para continuar.</p>}
<form noValidate onSubmit={entrar} style={{ display: 'flex', flexDirection: 'column', gap: '18px' }}>
<label className="sbr-fld">Correo institucional *<input aria-required="true" autoComplete="username" name="correo" placeholder="nombre@seg.guanajuato.gob.mx" type="email" inputMode="email" value={usuario} onChange={(e) => setUsuario(e.target.value)} autoFocus={!usuario} /></label>
<label className="sbr-fld">Contraseña *<CampoPassword aria-required="true" autoComplete="current-password" name="password" placeholder="••••••••" value={password} onChange={(e) => setPassword(e.target.value)} autoFocus={!!usuario} /></label>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap', fontSize: '14px' }}>
<label style={{ display: 'flex', gap: '8px', alignItems: 'center', color: 'var(--sbr-t2)' }}><input style={{ width: '18px', height: '18px' }} type="checkbox" checked={recordar} onChange={(e) => setRecordar(e.target.checked)} />Recordar correo</label>
<a href="#" onClick={olvido} aria-expanded={ayuda}>¿Olvidaste tu contraseña?</a></div>
{ayuda && <p role="note" style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-t2)', lineHeight: '1.5' }}>Pide al administrador del sistema que restablezca tu contraseña. Recibirás una temporal y la cambiarás al entrar.</p>}
{error && <MensajeError m={error} />}
<button className="sbr-btn sbr-btn-p sbr-ico-entrar" type="submit" disabled={enviando} style={{ width: '100%', minHeight: '48px', fontSize: '16px' }}>{enviando ? 'Entrando…' : 'Entrar'}</button>
<div style={{ display: 'flex', justifyContent: 'space-between', gap: '12px', flexWrap: 'wrap', fontSize: '14px' }}><a href={URL_INCIDENCIAS}>Reportar incidencia</a><a href={URL_MANUAL}>Manual de uso</a></div></form>
<p style={{ margin: '0px', padding: '12px 14px', background: 'var(--sbr-tinte)', borderRadius: '4px', fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}>La cuenta se bloquea temporalmente tras varios intentos fallidos. La sesión expira por inactividad.</p></section>
)}
</div>
</main>
    </>
  )
}
