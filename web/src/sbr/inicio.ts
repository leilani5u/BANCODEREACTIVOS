import type { Rol } from '../roles'

/**
 * Pantalla de entrada de cada rol en el diseño nuevo. El Diseñador no tiene una propia (la selección es de una
 * evaluación concreta), así que entra al listado de evaluaciones.
 */
export const inicioSbr: Record<Rol, string> = {
  ADMIN: '/sbr',
  CAPT: '/sbr/reactivos',
  ELAB: '/sbr/reactivos',
  REVPAR: '/sbr/revision',
  JUEZ: '/sbr/juez',
  DISEÑADOR: '/examenes',
}
