import { useRef, useState } from 'react'
import { leerImagen, urlImagen, type ImagenCargada } from '../../imagenes'

interface Props {
  etiqueta: string
  valor: ImagenCargada | null
  onChange: (imagen: ImagenCargada | null) => void
}

/** Una imagen opcional con vista previa (RF-06). */
export default function SelectorImagen({ etiqueta, valor, onChange }: Props) {
  const entrada = useRef<HTMLInputElement>(null)
  const [error, setError] = useState('')

  async function elegir(archivo: File | undefined) {
    if (!archivo) return
    setError('')
    try {
      onChange(await leerImagen(archivo))
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo cargar la imagen.')
    }
    if (entrada.current) entrada.current.value = ''
  }

  return (
    <div className="selector-imagen">
      <span className="etiqueta">{etiqueta}</span>
      {valor && <img src={urlImagen(valor)} alt="Vista previa" className="vista-previa" />}
      <div className="acciones">
        <input
          ref={entrada}
          type="file"
          accept="image/png,image/jpeg,image/gif"
          onChange={(e) => elegir(e.target.files?.[0])}
          aria-label={etiqueta}
        />
        {valor && <button type="button" className="secundario" onClick={() => onChange(null)}>Quitar</button>}
      </div>
      {error && <p className="error" role="alert">{error}</p>}
    </div>
  )
}
