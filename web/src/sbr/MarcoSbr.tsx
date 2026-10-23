import type { MouseEvent } from 'react'
import { Link, Navigate, Outlet, useLocation, useNavigate } from 'react-router-dom'
import { useAuth } from '../auth'
import type { Rol } from '../roles'
import { nombreRol } from '../roles'
import { inicioSbr } from './inicio'
import css from './estilos/sbr.css?inline'

/** Opción de la sub-navegación. `prefijo` marca la opción activa (clase "on"); sin `ruta` el enlace queda en "#". */
interface Opcion { texto: string; ruta?: string; prefijo?: string; exacta?: boolean }

const opciones: Record<Rol, Opcion[]> = {
  ADMIN: [
    { texto: 'Inicio', ruta: '/sbr', exacta: true },
    { texto: 'Reactivos', ruta: '/sbr/reactivos' },
    { texto: 'Asignaciones', ruta: '/sbr/asignaciones' },
    { texto: 'Evaluaciones', ruta: '/sbr/evaluaciones/seleccion', prefijo: '/sbr/evaluaciones' },
    { texto: 'Usuarios y roles' },
    { texto: 'Catálogos' },
    { texto: 'Bitácora', ruta: '/sbr/bitacora' },
  ],
  CAPT: [{ texto: 'Reactivos', ruta: '/sbr/reactivos' }],
  JUEZ: [{ texto: 'Mis reactivos', ruta: '/sbr/juez' }],
  // La selección siempre es de una evaluación: desde el menú se elige primero en el listado de evaluaciones.
  DISEÑADOR: [
    { texto: 'Evaluaciones', ruta: '/examenes', prefijo: '/examenes' },
    { texto: 'Selección de reactivos', ruta: '/examenes', prefijo: '/sbr/evaluaciones' },
    { texto: 'Reactivos utilizados', ruta: '/utilizados' },
    { texto: 'Resultados' },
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
  return o.exacta ? ruta === p : ruta === p || ruta.startsWith(p + '/')
}

/**
 * Marco del diseño (design/static): header, sub-navegación por rol y footer con el marcado exacto.
 * Cada pantalla trae su propio <main> y su CSS. Sin `rol` (inicio de sesión) no hay sub-navegación.
 * sbr.css va en un <style> que se monta y desmonta con el marco, para no mezclarse con el index.css del front anterior.
 */
export default function MarcoSbr({ rol, usuario, alCerrarSesion }: { rol?: Rol; usuario?: string; alCerrarSesion?: () => Promise<void> }) {
  const { pathname } = useLocation()
  const navegar = useNavigate()
  const cerrar = alCerrarSesion && (async (e: MouseEvent) => {
    e.preventDefault()
    await alCerrarSesion()
    navegar('/sbr/login', { replace: true })
  })
  return (
    <div style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column' }}>
<style>{css}</style>
<header className="sbr-hdr"><img alt="Educación · Secretaría de Educación de Guanajuato" src="/img/logo-seg.png" style={{ height: '74px', width: 'auto', display: 'block' }} /><h1 className="sbr-hdr-title">Información <strong>Educativa de Guanajuato</strong></h1><button aria-label="Cuenta de usuario" className="sbr-hdr-user" type="button"><svg aria-hidden="true" fill="#3A4DB8" height="36" viewBox="0 0 24 24" width="36"><path d="M12 12c2.21 0 4-1.79 4-4s-1.79-4-4-4-4 1.79-4 4 1.79 4 4 4zm0 2c-2.67 0-8 1.34-8 4v2h16v-2c0-2.66-5.33-4-8-4z" /></svg></button></header>
{rol && (
<div className="sbr-sub">
<nav aria-label="Menú principal" className="sbr-nav">{opciones[rol].map((o) => o.ruta
  ? <Link key={o.texto} className={activa(o, pathname) ? 'on' : undefined} to={o.ruta}>{o.texto}</Link>
  : <a key={o.texto} href="#">{o.texto}</a>)}</nav>
<div style={{ display: 'flex', alignItems: 'center', gap: '10px', fontSize: '14px', color: 'rgb(58, 54, 72)', padding: '8px 0px' }}><span><strong>{usuario}</strong> · {nombreRol[rol]}</span><Link to="/sbr/login" onClick={cerrar} style={{ fontWeight: '700' }}>Cerrar sesión</Link></div>
</div>
)}
<Outlet />
<footer className="sbr-ftr">
<div>© {ANIO} Secretaría de Educación de Guanajuato, Derechos Reservados.</div>
<a href="#">Aviso de Privacidad.</a></footer>
    </div>
  )
}
