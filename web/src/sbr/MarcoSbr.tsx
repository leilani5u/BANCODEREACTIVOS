import { useState } from 'react'
import { Link, Navigate, Outlet, useLocation } from 'react-router-dom'
import { useAuth } from '../auth'
import type { Rol } from '../roles'
import { ROLES_CON_AVISOS, useAvisos } from './avisos'
import Campana, { AvisoInicio } from './Campana'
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
    // Asignaciones agrupa el envío a jueces y la revisión par (pestañas dentro de la pantalla).
    { texto: 'Asignaciones', ruta: '/sbr/asignaciones', otros: ['/asignaciones'] },
    { texto: 'Evaluaciones', ruta: '/examenes', prefijo: '/examenes', otros: ['/sbr/evaluaciones', '/utilizados'] },
    { texto: 'Bitácora', ruta: '/sbr/bitacora', otros: ['/bitacora'] },
    { texto: 'Administración', ruta: '/admin', prefijo: '/admin' },
  ],
  CAPT: [
    { texto: 'Mis reactivos', ruta: '/sbr/reactivos', otros: ['/reactivos'] },
    { texto: 'Revisión par', ruta: '/sbr/revision' },
  ],
  ELAB: [{ texto: 'Mis reactivos', ruta: '/sbr/reactivos', otros: ['/reactivos'] }],
  REVPAR: [{ texto: 'Revisión par', ruta: '/sbr/revision' }],
  // Para el juez los reactivos se llaman "instrumentos" (11/12/2026).
  JUEZ: [{ texto: 'Mis instrumentos', ruta: '/sbr/juez', otros: ['/juez'] }],
  // La selección siempre es de una evaluación: se abre desde el detalle de cada una ("Agregar reactivos"), por eso
  // "Evaluaciones" también marca como activa la pantalla de selección.
  DISEÑADOR: [
    { texto: 'Evaluaciones', ruta: '/examenes', prefijo: '/examenes', otros: ['/sbr/evaluaciones'] },
    { texto: 'Utilizados', ruta: '/utilizados' },
    { texto: 'Resultados', ruta: '/resultados' },
    { texto: 'Reportes', ruta: '/reportes' },
  ],
}

/**
 * Menú de un usuario con varios roles (script 029): las opciones de todos sus roles en una sola barra, primero las
 * del rol principal y sin repetir pantallas (p. ej. "Reactivos" del ADMIN y "Mis reactivos" del elaborador).
 */
function menuDe(roles: readonly Rol[]): Opcion[] {
  const vistas = new Set<string>()
  const textos = new Set<string>()
  const resultado: Opcion[] = []
  for (const r of roles)
    for (const o of opciones[r] ?? []) {
      const clave = o.ruta ?? o.texto
      if (vistas.has(clave) || textos.has(o.texto)) continue
      vistas.add(clave)
      textos.add(o.texto)
      resultado.push(o)
    }
  return resultado
}

const ANIO = new Date().getFullYear()

/** Marco para pantallas ya conectadas a la API: exige sesión, contraseña definitiva y uno de `roles`; usuario y rol salen de la sesión. */
export function MarcoConSesion({ roles }: { roles: Rol[] }) {
  const { sesion, usuarioExpirado, cerrarSesion } = useAuth()
  const { pathname } = useLocation()
  if (sesion === undefined) return null
  // Contraseña temporal o sesión expirada: el login regresa a esta pantalla, pero solo a la MISMA cuenta.
  // Tras "Cerrar sesión" no se recuerda nada: quien entre después empieza en el inicio de su rol.
  if (sesion?.debeCambiarPassword) return <Navigate to="/sbr/login" replace state={{ desde: pathname, usuarioId: sesion.usuarioId }} />
  if (sesion === null)
    return <Navigate to="/sbr/login" replace state={usuarioExpirado !== null ? { desde: pathname, usuarioId: usuarioExpirado } : null} />
  if (sesion.debeAceptarCarta) return <Navigate to="/sbr/carta" replace state={{ desde: pathname, usuarioId: sesion.usuarioId }} />
  if (!roles.some((r) => sesion.roles.includes(r))) return <Navigate to={inicioSbr[sesion.rol]} replace />
  return <MarcoSbr rol={sesion.rol} roles={sesion.roles} usuario={sesion.nombreUsuario} alCerrarSesion={cerrarSesion} />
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
export default function MarcoSbr({ rol, roles, usuario, alCerrarSesion, cssAdicional }: { rol?: Rol; roles?: readonly Rol[]; usuario?: string; alCerrarSesion?: () => Promise<void>; cssAdicional?: string }) {
  const todos: readonly Rol[] = roles?.length ? roles : rol ? [rol] : []
  const { pathname } = useLocation()
  const [abierto, setAbierto] = useState(false)
  const [rutaAnterior, setRutaAnterior] = useState(pathname)
  const [avisosAbierto, setAvisosAbierto] = useState(false)
  if (rutaAnterior !== pathname) { setRutaAnterior(pathname); setAbierto(false); setAvisosAbierto(false) }
  // Avisos (revisión par): campana en el encabezado y aviso al entrar en la pantalla de inicio del rol.
  const conAvisos = !!rol && !!usuario && todos.some((r) => ROLES_CON_AVISOS.includes(r))
  const avisos = useAvisos(conAvisos, pathname)
  return (
    <div style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column' }}>
{cssAdicional && <style>{cssAdicional}</style>}
<style>{css}</style>
<header className="sbr-hdr"><img alt="Educación · Secretaría de Educación de Guanajuato" src="/img/logo-seg.png" style={{ height: '74px', width: 'auto', display: 'block' }} /><h1 className="sbr-hdr-title">{rol ? <Link to={inicioSbr[rol]} title="Ir al inicio"><strong>Banco de Reactivos</strong></Link> : <strong>Banco de Reactivos</strong>}</h1><div className="sbr-hdr-acciones">{conAvisos && <Campana roles={todos} datos={avisos.datos} abierto={avisosAbierto} alCambiar={setAvisosAbierto} marcarLeido={avisos.marcarLeido} marcarTodos={avisos.marcarTodos} />}<MenuCuenta alCerrarSesion={alCerrarSesion} rol={rol} roles={todos} usuario={usuario} /></div></header>
{rol && (
<div className={`sbr-sub${abierto ? ' abierto' : ''}`}>
<button type="button" className="sbr-menu-btn" aria-expanded={abierto} aria-controls="sbr-menu" onClick={() => setAbierto(!abierto)}>
<svg aria-hidden="true" viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round">{abierto ? <path d="M6 6l12 12M18 6L6 18" /> : <path d="M4 7h16M4 12h16M4 17h16" />}</svg>
Menú</button>
<nav aria-label="Menú principal" className="sbr-nav" id="sbr-menu">{menuDe(todos).map((o) => o.ruta
  ? <Link key={o.texto} className={activa(o, pathname) ? 'on' : undefined} to={o.ruta}>{o.texto}</Link>
  : <a key={o.texto} href="#">{o.texto}</a>)}</nav></div>
)}
{conAvisos && pathname === inicioSbr[rol!] && <AvisoInicio datos={avisos.datos} alVer={() => { window.scrollTo({ top: 0 }); setAvisosAbierto(true) }} />}
<Outlet />
<footer className="sbr-ftr">
<div>© {ANIO} Secretaría de Educación de Guanajuato, Derechos Reservados.</div>
<a href={URL_AVISO_PRIVACIDAD} target="_blank" rel="noopener noreferrer">Aviso de Privacidad.</a></footer>
    </div>
  )
}
