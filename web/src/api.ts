/** Error devuelto por la API (ProblemDetails). */
export class ApiError extends Error {
  status: number
  errores?: Record<string, string[]>

  constructor(status: number, mensaje: string, errores?: Record<string, string[]>) {
    super(mensaje)
    this.status = status
    this.errores = errores
  }
}

type Cuerpo = unknown

const SIN_CONEXION = 'No se pudo conectar con el servidor. Revise su conexión e intente de nuevo; si el problema continúa, avise al administrador.'
const NO_DISPONIBLE = 'El servicio no está disponible en este momento. Intente de nuevo en unos minutos; si el problema continúa, avise al administrador.'

/** Mensaje para una respuesta de error. Si la API envió un ProblemDetails se usa su texto; si no (p. ej. un 502 del proxy), uno genérico. */
async function errorDeRespuesta(r: Response): Promise<ApiError> {
  try {
    const p = await r.json()
    const mensaje = p.detail || p.title
    if (mensaje) return new ApiError(r.status, mensaje, p.errors)
  } catch {
    /* la respuesta no era JSON */
  }
  if (r.status === 401) return new ApiError(r.status, 'Su sesión expiró. Inicie sesión de nuevo.')
  if (r.status === 502 || r.status === 503 || r.status === 504) return new ApiError(r.status, NO_DISPONIBLE)
  if (r.status >= 500) return new ApiError(r.status, `El servidor tuvo un problema inesperado (código ${r.status}). Intente de nuevo.`)
  return new ApiError(r.status, `No se pudo completar la operación (código ${r.status}).`)
}

/** Se emite cuando la API responde 401 a una petición hecha con la sesión abierta (expiró o se cerró en otro lugar). */
export const EVENTO_SESION_EXPIRADA = 'sbr:sesion-expirada'

/** Un 401 de estas rutas es normal (credenciales incorrectas, o simplemente no hay sesión aún): no significa que expiró. */
const RUTAS_DE_ACCESO = ['/api/auth/login', '/api/auth/yo']

/** fetch que convierte los fallos de red y las respuestas de error en ApiError con un mensaje legible. */
async function peticion(ruta: string, init: RequestInit): Promise<Response> {
  let r: Response
  try {
    r = await fetch(ruta, { credentials: 'same-origin', ...init })
  } catch {
    throw new ApiError(0, SIN_CONEXION)
  }
  if (!r.ok) {
    if (r.status === 401 && !RUTAS_DE_ACCESO.some((p) => ruta.startsWith(p))) window.dispatchEvent(new Event(EVENTO_SESION_EXPIRADA))
    throw await errorDeRespuesta(r)
  }
  return r
}

async function solicitar<T>(metodo: string, ruta: string, cuerpo?: Cuerpo): Promise<T> {
  const r = await peticion(ruta, {
    method: metodo,
    headers: cuerpo === undefined ? undefined : { 'Content-Type': 'application/json' },
    body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo),
  })
  if (r.status === 204) return undefined as T
  return (await r.json()) as T
}

export const api = {
  get: <T>(ruta: string) => solicitar<T>('GET', ruta),
  post: <T>(ruta: string, cuerpo?: Cuerpo) => solicitar<T>('POST', ruta, cuerpo ?? {}),
  put: <T>(ruta: string, cuerpo: Cuerpo) => solicitar<T>('PUT', ruta, cuerpo),
  del: <T>(ruta: string) => solicitar<T>('DELETE', ruta),
}

/** Descarga un archivo (CSV/XLSX) con la sesión actual y lo entrega al navegador. */
export async function descargar(ruta: string, nombrePorOmision: string): Promise<void> {
  const r = await peticion(ruta, {})
  const disposicion = r.headers.get('Content-Disposition') ?? ''
  const nombre = /filename\*?=(?:UTF-8'')?"?([^";]+)"?/i.exec(disposicion)?.[1] ?? nombrePorOmision
  const url = URL.createObjectURL(await r.blob())
  const enlace = document.createElement('a')
  enlace.href = url
  enlace.download = decodeURIComponent(nombre)
  document.body.appendChild(enlace)
  enlace.click()
  enlace.remove()
  // Liberar el blob de inmediato puede cortar la descarga en Edge/Chrome y dejar un archivo de 0 bytes.
  setTimeout(() => URL.revokeObjectURL(url), 60_000)
}

/** Mensaje y errores por campo de cualquier excepción, para mostrarlos en formularios. */
export function detalleError(e: unknown, respaldo: string): { mensaje: string; errores: Record<string, string[]> } {
  if (e instanceof ApiError) return { mensaje: e.message, errores: e.errores ?? {} }
  return { mensaje: e instanceof Error ? e.message : respaldo, errores: {} }
}
