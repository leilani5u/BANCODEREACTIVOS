/**
 * Roles (cambios del área del 11/12/2026, script 026): CAPT es "Elaborador de reactivos y revisor par" (las dos
 * funciones); el ADMIN puede dar solo una con ELAB (Elaborador) o REVPAR (Revisor par).
 */
export type Rol = 'ADMIN' | 'CAPT' | 'ELAB' | 'REVPAR' | 'JUEZ' | 'DISEÑADOR'

export const nombreRol: Record<Rol, string> = {
  ADMIN: 'Administrador general',
  CAPT: 'Elaborador y revisor par',
  ELAB: 'Elaborador de reactivos',
  REVPAR: 'Revisor par',
  JUEZ: 'Juez',
  DISEÑADOR: 'Diseñador de instrumentos',
}

/** Roles que elaboran reactivos (los suyos). */
export const ROLES_ELABORADOR: Rol[] = ['CAPT', 'ELAB']
/** Roles que revisan como par reactivos de otros elaboradores. */
export const ROLES_REVISOR: Rol[] = ['CAPT', 'REVPAR']
export const esElaborador = (rol: Rol) => ROLES_ELABORADOR.includes(rol)
export const esRevisorPar = (rol: Rol) => ROLES_REVISOR.includes(rol)

export interface OpcionMenu {
  ruta: string
  texto: string
  roles: Rol[]
}

/** Menú según la sección 4.2 del EDT. La autorización real la hace la API; esto solo oculta lo que no aplica. */
export const menu: OpcionMenu[] = [
  { ruta: '/reactivos', texto: 'Reactivos', roles: ['ADMIN', 'CAPT', 'ELAB'] },
  { ruta: '/asignaciones', texto: 'Enviar a jueces', roles: ['ADMIN'] },
  { ruta: '/juez', texto: 'Mis instrumentos', roles: ['JUEZ'] },
  { ruta: '/examenes', texto: 'Evaluaciones', roles: ['DISEÑADOR', 'ADMIN'] },
  { ruta: '/utilizados', texto: 'Reactivos utilizados', roles: ['DISEÑADOR', 'ADMIN'] },
  { ruta: '/resultados', texto: 'Resultados', roles: ['DISEÑADOR'] },
  { ruta: '/reportes', texto: 'Reportes', roles: ['ADMIN', 'DISEÑADOR'] },
  { ruta: '/bitacora', texto: 'Bitácora', roles: ['ADMIN'] },
  { ruta: '/admin', texto: 'Administración', roles: ['ADMIN'] },
]

export const opcionesDe = (rol: Rol) => menu.filter((o) => o.roles.includes(rol))
