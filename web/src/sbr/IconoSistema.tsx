/**
 * Ícono del Banco de Reactivos (lineamientos SEG 2024, diap. 12–13): libro abierto con palomita.
 * Va dentro de un contenedor de 90 × 80 px en azul institucional; el ícono mide 50 × 50 px.
 * `sobreClaro` lo dibuja azul para fondos blancos. A tamaños muy chicos (favicon) se usa /favicon.svg.
 */
export default function IconoSistema({ tamano = 50, sobreClaro = false }: { tamano?: number; sobreClaro?: boolean }) {
  const hojas = sobreClaro ? '#004B87' : '#FFFFFF'
  const contorno = sobreClaro ? '#FFFFFF' : '#004B87'
  return (
    <svg aria-hidden="true" width={tamano} height={tamano} viewBox="0 0 100 100">
      <path d="M50 28 C40 20 22 20 10 25 V80 C22 75 40 75 50 84 Z" fill={hojas} />
      <path d="M50 28 C60 20 78 20 90 25 V80 C78 75 60 75 50 84 Z" fill={hojas} />
      <path d="M30 52 L44 66 L76 30" fill="none" stroke={contorno} strokeWidth="16" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M30 52 L44 66 L76 30" fill="none" stroke="#69B3E7" strokeWidth="9" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  )
}
