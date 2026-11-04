import { Link } from 'react-router-dom'
import { useAuth } from '../../auth'
import { inicioSbr } from '../inicio'

/** Enlace para reportar incidencias: pendiente de que DIS indique el canal vigente (igual que en el login). */
const URL_INCIDENCIAS = '#'

const ICO = { width: 18, height: 18, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 2.2, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true } as const

const btn = { display: 'inline-flex', alignItems: 'center', gap: '8px', minHeight: '44px', padding: '0 18px', borderRadius: '4px', fontSize: '15px', fontWeight: 700, textDecoration: 'none', boxSizing: 'border-box' } as const
const primario = { ...btn, background: 'var(--sbr-prim)', color: '#fff', border: '1px solid var(--sbr-prim)' }
const secundario = { ...btn, background: 'var(--sbr-sup)', color: 'var(--sbr-acento)', border: '1px solid var(--sbr-acento)' }

function Contenedor({ grafico, children }: { grafico: React.ReactNode; children: React.ReactNode }) {
  return (
    <main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0 auto', padding: '72px 40px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: '22px', textAlign: 'center' }}>
      {grafico}
      {children}
    </main>
  )
}

const Reportar = () => (
  <a href={URL_INCIDENCIAS} style={secundario}><svg {...ICO}><path d="M5 21V4h11l-2 4 2 4H5" /></svg>Reportar incidencia</a>
)

/**
 * Pantalla de error (lineamientos SEG 2024, diap. 23): gráfico, código y descripción, y cómo continuar.
 * Se usa para rutas inexistentes del diseño nuevo.
 */
export function NoEncontrado() {
  const { sesion } = useAuth()
  const inicio = sesion ? inicioSbr[sesion.rol] : '/sbr/login'
  return (
    <>
      <title>Página no encontrada · Banco de Reactivos</title>
      <Contenedor grafico={
        <svg width="200" height="160" viewBox="0 0 200 160" role="img" aria-label="Hoja de reactivo extraviada">
          <rect x="46" y="18" width="92" height="118" rx="6" fill="var(--sbr-tinte)" stroke="#004B87" strokeWidth="4" />
          <circle cx="68" cy="52" r="6" fill="none" stroke="#69B3E7" strokeWidth="4" /><rect x="82" y="48" width="40" height="8" rx="4" fill="#B7C3E4" />
          <circle cx="68" cy="76" r="6" fill="none" stroke="#69B3E7" strokeWidth="4" /><rect x="82" y="72" width="32" height="8" rx="4" fill="#B7C3E4" />
          <circle cx="68" cy="100" r="6" fill="none" stroke="#69B3E7" strokeWidth="4" /><rect x="82" y="96" width="36" height="8" rx="4" fill="#B7C3E4" />
          <circle cx="140" cy="112" r="26" fill="var(--sbr-sup)" stroke="#1065C6" strokeWidth="6" />
          <path d="M159 131 178 150" stroke="#1065C6" strokeWidth="8" strokeLinecap="round" />
          <path d="M133 105l14 14M147 105l-14 14" stroke="#DE5139" strokeWidth="5" strokeLinecap="round" />
        </svg>
      }>
        <p style={{ margin: 0, fontSize: '16px', fontWeight: 700, color: 'var(--sbr-suave)' }}>Error 404</p>
        <h2 style={{ margin: 0, fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>No encontramos la página que buscas</h2>
        <p style={{ margin: 0, maxWidth: '520px', fontSize: '16px', lineHeight: 1.6, color: 'var(--sbr-t2)' }}>Es posible que el enlace haya cambiado o que la información ya no esté disponible para tu rol. Regresa al inicio para continuar.</p>
        <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap', justifyContent: 'center' }}>
          <Link to={inicio} style={primario}><svg {...ICO}><path d="M3 11 12 4l9 7" /><path d="M5 10v10h14V10" /></svg>Ir al inicio</Link>
          <Reportar />
        </div>
      </Contenedor>
    </>
  )
}

/** Pantalla de mantenimiento (lineamientos SEG, complemento 2022). Ruta /sbr/mantenimiento para publicarla durante una ventana. */
export function Mantenimiento() {
  return (
    <>
      <title>Mantenimiento · Banco de Reactivos</title>
      <Contenedor grafico={
        <svg width="200" height="160" viewBox="0 0 200 160" role="img" aria-label="Sistema en mantenimiento">
          <rect x="30" y="30" width="140" height="96" rx="6" fill="var(--sbr-tinte)" stroke="#004B87" strokeWidth="4" />
          <rect x="30" y="30" width="140" height="18" rx="6" fill="#004B87" />
          <rect x="74" y="126" width="52" height="10" fill="#004B87" /><rect x="60" y="136" width="80" height="6" rx="3" fill="#004B87" />
          <path d="M88 66a14 14 0 0 0 18 18l14 14 8-8-14-14a14 14 0 0 0-18-18l9 9-3 6-6 3Z" fill="#69B3E7" stroke="#1065C6" strokeWidth="3" strokeLinejoin="round" />
        </svg>
      }>
        <h2 style={{ margin: 0, fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Banco de Reactivos en mantenimiento</h2>
        <p style={{ margin: 0, maxWidth: '540px', fontSize: '16px', lineHeight: 1.6, color: 'var(--sbr-t2)' }}>Estamos actualizando el sistema. Tus reactivos y evaluaciones guardados no se modifican. Vuelve a intentarlo en unos minutos.</p>
        <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap', justifyContent: 'center' }}>
          <a href="/sbr" style={primario}><svg {...ICO}><path d="M21 12a9 9 0 1 1-2.6-6.4L21 8" /><path d="M21 3v5h-5" /></svg>Recargar página</a>
          <Reportar />
        </div>
      </Contenedor>
    </>
  )
}
