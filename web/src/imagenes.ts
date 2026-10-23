/** Reglas de RF-06 / EDT 4.7: PNG, JPG o GIF, hasta 5 MB. La API vuelve a validar el tipo real por contenido. */
export const TAMANO_MAXIMO = 5 * 1024 * 1024
const TIPOS = ['image/png', 'image/jpeg', 'image/gif']

export interface ImagenCargada {
  /** Contenido en Base64, sin prefijo data:. */
  contenido: string
  tipoMime: string
}

export function leerImagen(archivo: File): Promise<ImagenCargada> {
  if (!TIPOS.includes(archivo.type)) return Promise.reject(new Error('La imagen debe ser PNG, JPG o GIF.'))
  if (archivo.size > TAMANO_MAXIMO) return Promise.reject(new Error('La imagen excede el tamaño máximo de 5 MB.'))

  return new Promise((resolver, rechazar) => {
    const lector = new FileReader()
    lector.onerror = () => rechazar(new Error('No se pudo leer el archivo.'))
    lector.onload = () => {
      const url = String(lector.result)
      resolver({ contenido: url.slice(url.indexOf(',') + 1), tipoMime: archivo.type })
    }
    lector.readAsDataURL(archivo)
  })
}

export const urlImagen = (i: { tipoMime: string; contenido: string }) => `data:${i.tipoMime};base64,${i.contenido}`
