export type Rol = 'ADMIN' | 'CAPT' | 'JUEZ' | 'DISEÑADOR'

export const nombreRol: Record<Rol, string> = {
  ADMIN: 'Administrador',
  CAPT: 'Capturista',
  JUEZ: 'Juez',
  DISEÑADOR: 'Diseñador de instrumentos',
}

export interface OpcionMenu {
  ruta: string
  texto: string
  roles: Rol[]
}

/** Menú según la sección 4.2 del EDT. La autorización real la hace la API; esto solo oculta lo que no aplica. */
export const menu: OpcionMenu[] = [
  { ruta: '/reactivos', texto: 'Reactivos', roles: ['ADMIN', 'CAPT'] },
  { ruta: '/asignaciones', texto: 'Enviar a jueces', roles: ['ADMIN'] },
  { ruta: '/juez', texto: 'Mis reactivos', roles: ['JUEZ'] },
  { ruta: '/examenes', texto: 'Evaluaciones', roles: ['DISEÑADOR', 'ADMIN'] },
  { ruta: '/utilizados', texto: 'Reactivos utilizados', roles: ['DISEÑADOR', 'ADMIN'] },
  { ruta: '/resultados', texto: 'Resultados', roles: ['DISEÑADOR'] },
  { ruta: '/reportes', texto: 'Reportes', roles: ['ADMIN', 'DISEÑADOR'] },
  { ruta: '/bitacora', texto: 'Bitácora', roles: ['ADMIN'] },
  { ruta: '/admin', texto: 'Administración', roles: ['ADMIN'] },
]

export const opcionesDe = (rol: Rol) => menu.filter((o) => o.roles.includes(rol))
