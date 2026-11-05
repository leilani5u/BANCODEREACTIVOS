import { useState, type MouseEvent } from 'react'
import { Link, Navigate, Outlet, useLocation, useNavigate } from 'react-router-dom'
import { useAuth } from '../auth'
import type { Rol } from '../roles'
import { nombreRol } from '../roles'
import { inicioSbr } from './inicio'
import MenuCuenta from './MenuCuenta'
import css from './estilos/sbr.css?inline'

/**
 * Opción de la sub-navegación. `prefijo` marca la opción activa (clase "on"); `otros` agrega rutas del front anterior
 * que pertenecen a la misma sección. Sin `ruta` el enlace queda en "#".
 */
interface Opcion { texto: string; ruta?: string; prefijo?: string; otros?: string[]; exacta?: boolean }

const opciones: Record<Rol, Opcion[]> = {
  // Lineamientos: máximo 6 opciones de hasta 2 palabras. Reportes se abren desde el Inicio (que ya muestra los
  // indicadores); usuarios, roles, catálogos y llaves van juntos en Administración.
  ADMIN: [
    { texto: 'Inicio', ruta: '/sbr', exacta: true, otros: ['/reportes'] },
    { texto: 'Reactivos', ruta: '/sbr/reactivos', otros: ['/reactivos'] },
    { texto: 'Asignaciones', ruta: '/sbr/asignaciones', otros: ['/asignaciones'] },
    { texto: 'Evaluaciones', ruta: '/examenes', prefijo: '/examenes', otros: ['/sbr/evaluaciones', '/utilizados'] },
    { texto: 'Bitácora', ruta: '/sbr/bitacora', otros: ['/bitacora'] },
    { texto: 'Administración', ruta: '/admin', prefijo: '/admin' },
  ],
  CAPT: [{ texto: 'Reactivos', ruta: '/sbr/reactivos', otros: ['/reactivos'] }],
  JUEZ: [{ texto: 'Mis reactivos', ruta: '/sbr/juez', otros: ['/juez'] }],
  // La selección siempre es de una evaluación: se abre desde el detalle de cada una ("Agregar reactivos"), por eso
  // "Evaluaciones" también marca como activa la pantalla de selección.
  DISEÑADOR: [
    { texto: 'Evaluaciones', ruta: '/examenes', prefijo: '/examenes', otros: ['/sbr/evaluaciones'] },
    { texto: 'Utilizados', ruta: '/utilizados' },
    { texto: 'Resultados', ruta: '/resultados' },
    { texto: 'Reportes', ruta: '/reportes' },
  ],
}

const ANIO = new Date().getFullYear()

/** Marco para pantallas ya conectadas a la API: exige sesión, contraseña definitiva y uno de `roles`; usuario y rol salen de la sesión. */
export function MarcoConSesion({ roles }: { roles: Rol[] }) {
  const { sesion, cerrarSesion } = useAuth()
  const { pathname } = useLocation()
  if (sesion === undefined) return null
  // Sin sesión o con contraseña temporal se va al login, que después regresa a esta pantalla.
  if (sesion === null || sesion.debeCambiarPassword) return <Navigate to="/sbr/login" replace state={{ desde: pathname }} />
  if (!roles.includes(sesion.rol)) return <Navigate to={inicioSbr[sesion.rol]} replace />
  return <MarcoSbr rol={sesion.rol} usuario={sesion.nombreUsuario} alCerrarSesion={cerrarSesion} />
}

function activa(o: Opcion, ruta: string) {
  const p = o.prefijo ?? o.ruta
  if (!p) return false
  const coincide = (x: string) => ruta === x || ruta.startsWith(x + '/')
  return (o.exacta ? ruta === p : coincide(p)) || (o.otros ?? []).some(coincide)
}

/** Aviso de privacidad de la Secretaría. Se puede cambiar al compilar con VITE_AVISO_PRIVACIDAD_URL. */
const URL_AVISO_PRIVACIDAD =
  (import.meta.env.VITE_AVISO_PRIVACIDAD_URL as string | undefined)?.trim() ||
  'https://www.seg.guanajuato.gob.mx/SitePages/Aviso_privacidad.aspx'

/**
 * Marco del diseño: header institucional con el nombre del sistema, menú por rol en una banda azul claro
 * (mismo estilo que las pantallas anteriores) y footer.
 * Cada pantalla trae su propio <main> y su CSS. Sin `rol` (inicio de sesión) no hay sub-navegación.
 * sbr.css va en un <style> que se monta y desmonta con el marco, para no mezclarse con el index.css del front anterior.
 */
export default function MarcoSbr({ rol, usuario, alCerrarSesion, cssAdicional }: { rol?: Rol; usuario?: string; alCerrarSesion?: () => Promise<void>; cssAdicional?: string }) {
  const { pathname } = useLocation()
  const navegar = useNavigate()
  const [abierto, setAbierto] = useState(false)
  const [rutaAnterior, setRutaAnterior] = useState(pathname)
  if (rutaAnterior !== pathname) { setRutaAnterior(pathname); setAbierto(false) }
  const cerrar = alCerrarSesion && (async (e: MouseEvent) => {
    e.preventDefault()
    await alCerrarSesion()
    navegar('/sbr/login', { replace: true })
  })
  return (
    <div style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column' }}>
{cssAdicional && <style>{cssAdicional}</style>}
<style>{css}</style>
<header className="sbr-hdr"><img alt="Educación · Secretaría de Educación de Guanajuato" src="/img/logo-seg.png" style={{ height: '74px', width: 'auto', display: 'block' }} /><h1 className="sbr-hdr-title">{rol ? <Link to={inicioSbr[rol]} title="Ir al inicio"><strong>Banco de Reactivos</strong></Link> : <strong>Banco de Reactivos</strong>}</h1><MenuCuenta alCerrarSesion={alCerrarSesion} rol={rol} usuario={usuario} /></header>
{rol && (
<div className={`sbr-sub${abierto ? ' abierto' : ''}`}>
<button type="button" className="sbr-menu-btn" aria-expanded={abierto} aria-controls="sbr-menu" onClick={() => setAbierto(!abierto)}>
<svg aria-hidden="true" viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round">{abierto ? <path d="M6 6l12 12M18 6L6 18" /> : <path d="M4 7h16M4 12h16M4 17h16" />}</svg>
Menú</button>
<nav aria-label="Menú principal" className="sbr-nav" id="sbr-menu">{opciones[rol].map((o) => o.ruta
  ? <Link key={o.texto} className={activa(o, pathname) ? 'on' : undefined} to={o.ruta}>{o.texto}</Link>
  : <a key={o.texto} href="#">{o.texto}</a>)}</nav>
<div className="sbr-sesion" style={{ display: 'flex', alignItems: 'center', gap: '10px', fontSize: '14px', color: 'var(--sbr-t2)', padding: '8px 0px' }}><span><strong>{usuario}</strong> · {nombreRol[rol]}</span><Link to="/sbr/login" onClick={cerrar} style={{ fontWeight: '700' }}>Cerrar sesión</Link></div>
</div>
)}
<Outlet />
<footer className="sbr-ftr">
<div>© {ANIO} Secretaría de Educación de Guanajuato, Derechos Reservados.</div>
<a href={URL_AVISO_PRIVACIDAD} target="_blank" rel="noopener noreferrer">Aviso de Privacidad.</a></footer>
    </div>
  )
}
