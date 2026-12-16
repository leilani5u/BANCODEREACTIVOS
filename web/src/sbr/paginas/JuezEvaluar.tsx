import { useCallback, useEffect, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { urlImagen } from '../../imagenes'
import type { EvaluacionJuezDetalle, EvaluacionJuezEntrada, GradoDificultad } from '../../tipos'
import css from '../estilos/JuezEvaluar.css?inline'
import { CHIP, CHIP_ASIGNACION, fecha } from '../formato'

const MAX_OBSERVACION = 2000
const ROJO = 'var(--sbr-err)'

/** Botón de dificultad: el elegido va relleno, los demás en blanco (§3). */
const SEG_ACTIVO = { background: 'var(--sbr-prim)', color: '#fff', borderColor: 'var(--sbr-acento)' }
const SEG_INACTIVO = { background: 'var(--sbr-sup)', color: 'var(--sbr-texto)' }

/** Aviso con el marcado del diseño (el recuadro azul de "role=status"); `ambar` para el de concurrencia. */
const AVISO_AZUL = { background: 'var(--sbr-tinte)', border: '1px solid var(--sbr-borde)', color: 'var(--sbr-az)' }
const AVISO_AMBAR = { background: 'var(--sbr-av-f)', border: '1px solid var(--sbr-av-b)', color: 'var(--sbr-av)' }

const MensajeError = ({ m }: { m?: string[] }) => m?.length ? <span role="alert" style={{ fontWeight: 400, color: ROJO, fontSize: '12px' }}>{m.join(' ')}</span> : null

function Aviso({ colores, children }: { colores: typeof AVISO_AZUL; children: React.ReactNode }) {
  return (
<div role="status" style={{ display: 'flex', gap: '12px', alignItems: 'flex-start', padding: '14px 16px', borderRadius: '4px', fontSize: '14px', lineHeight: '1.5', ...colores }}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeWidth="2" style={{ flex: '0 0 auto', marginTop: '1px' }} viewBox="0 0 24 24" width="20"><circle cx="12" cy="12" r="10" /><path d="M12 16v-4M12 8h.01" /></svg><span>{children}</span></div>
  )
}

/** "hoy a las 10:32" o "el 21/10/2026 a las 10:32". */
function cuando(iso: string) {
  const d = new Date(iso)
  const hora = d.toLocaleTimeString('es-MX', { hour: '2-digit', minute: '2-digit', hour12: false })
  return d.toDateString() === new Date().toDateString() ? `hoy a las ${hora}` : `el ${fecha(iso)} a las ${hora}`
}

/**
 * Pantalla del diseño: design/static/JuezEvaluar.html. Valoración del juez (RF-13 a RF-15) con GET/PUT
 * /api/juez/asignaciones/{id} y POST .../concluir. Cambios del 11/12/2026: para el juez los reactivos se llaman
 * "instrumentos"; el contenido se edita completo (también las respuestas) en «Editar instrumento», donde está la IA;
 * la puntuación ya no se captura (solo se muestra si una valoración anterior la trae).
 */
export default function JuezEvaluar() {
  const { id } = useParams()
  const navegar = useNavigate()
  const { state } = useLocation() as { state: { estatus?: string; aviso?: string } | null }
  const volver = `/sbr/juez${state?.estatus ? `?estatus=${state.estatus}` : ''}`

  const [datos, setDatos] = useState<EvaluacionJuezDetalle | null>(null)
  const [grados, setGrados] = useState<GradoDificultad[]>([])
  const [gradoId, setGradoId] = useState<number | null>(null)
  const [observacion, setObservacion] = useState('')

  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [aviso, setAviso] = useState(state?.aviso ?? '')
  const [enviando, setEnviando] = useState(false)

  // Mientras el juez no guarde su propia dificultad, se muestra marcada la que propuso el elaborador (solo si sigue
  // vigente: F, M o D). El juez puede cambiarla; al guardar o concluir se envía la que esté marcada.
  const propuesto = datos?.reactivo.gradoDificultadPropuestoId ?? null
  const propuestoVigente = datos?.editable && propuesto !== null && grados.some((g) => g.gradoDificultadId === propuesto && g.activo) ? propuesto : null
  const grado = gradoId ?? propuestoVigente
  const desdePropuesta = gradoId === null && grado !== null

  const aplicar = useCallback((d: EvaluacionJuezDetalle) => {
    setDatos(d)
    setGradoId(d.evaluacion.gradoDificultadId)
    setObservacion(d.evaluacion.observacion ?? '')
  }, [])

  useEffect(() => {
    let vigente = true
    api.get<GradoDificultad[]>('/api/catalogos/dificultades').then((g) => vigente && setGrados([...g].sort((a, b) => a.valor - b.valor))).catch(() => {})
    api.get<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`)
      .then((d) => vigente && aplicar(d))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la valoración.'))
    return () => { vigente = false }
  }, [id, aplicar])

  function armarCuerpo(): EvaluacionJuezEntrada {
    const c: EvaluacionJuezEntrada = { observacion }
    if (grado !== null) c.gradoDificultadId = grado
    return c
  }

  async function enviar(concluir: boolean) {
    setError('')
    setAviso('')
    const locales: Record<string, string[]> = {}
    if (concluir && grado === null) locales.gradoDificultadId = ['El grado de dificultad es obligatorio para concluir.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return
    if (concluir && !window.confirm('Al concluir enviarás tu valoración y ya no podrás modificarla. ¿Continuar?')) return

    setEnviando(true)
    try {
      const cuerpo = armarCuerpo()
      const r = concluir
        ? await api.post<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}/concluir`, cuerpo)
        : await api.put<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`, cuerpo)
      aplicar(r)
      if (concluir) navegar('/sbr/juez?estatus=concluidos')
      else setAviso('Avance guardado.')
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setErrores(err.errores ?? {})
      } else setError('No se pudo guardar la valoración.')
    } finally {
      setEnviando(false)
    }
  }

  if (!datos) return (
    <>
      <title>Valorar instrumento · Banco de Reactivos</title>
      <main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box' }}>{error ? <p role="alert" style={{ margin: '0px', color: ROJO }}>{error}</p> : 'Cargando…'}</main>
    </>
  )

  const { reactivo, editable } = datos
  const puntuacionAnterior = datos.evaluacion.puntuacion
  const puedeConcluir = editable && !enviando && grado !== null
  const ayuda = !editable ? 'La valoración está concluida y ya no puede modificarse.'
    : grado === null ? 'Selecciona el grado de dificultad para poder concluir.'
      : 'Todo listo: al concluir ya no podrás modificar tu valoración.'

  return (
    <>
      <title>{`Valorar ${reactivo.clave} · Banco de Reactivos`}</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to={volver}>Mis instrumentos</Link> / {reactivo.clave}</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Valorar instrumento {reactivo.clave}</h2></div>
<div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center' }}><span className="sbr-chip" style={{ ...(CHIP_ASIGNACION[datos.estatusAsignacionId] ?? CHIP.gris), fontSize: '13px', padding: '6px 12px' }}><span className="sc-interp">{datos.estatusAsignacion}</span></span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Límite: <strong style={{ color: 'var(--sbr-t2)' }}>{datos.fechaLimite ? fecha(datos.fechaLimite) : 'Sin fecha'}</strong> · Ciclo {reactivo.cicloActual}</span></div>
</div>
{datos.indicaciones && <Aviso colores={AVISO_AZUL}><strong>Indicaciones del administrador:</strong> {datos.indicaciones}</Aviso>}
{editable && datos.otrosJueces > 0 && <Aviso colores={AVISO_AMBAR}>Este instrumento también está asignado a {datos.otrosJueces === 1 ? 'otro juez' : `${datos.otrosJueces} jueces más`}. Si alguien guarda cambios antes que tú, al editar el sistema te pedirá cargar la versión más reciente.</Aviso>}
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '18px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Contenido del instrumento</h3>
<div style={{ display: 'flex', gap: '12px', alignItems: 'center', flexWrap: 'wrap' }}><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>{[reactivo.area, reactivo.grado].filter(Boolean).join(' · ')}</span>{editable && <Link className="sbr-btn sbr-btn-p" style={{ minHeight: '40px' }} to={`/sbr/juez/evaluar/${id}/instrumento`}>Editar instrumento</Link>}</div></div>
{editable && <p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-t2)' }}>Puedes editar todo el instrumento, también las respuestas. Si está habilitada, la IA te propone mejoras dentro de «Editar instrumento».</p>}
<div><span style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Enunciado</span><p style={{ margin: '6px 0 0', whiteSpace: 'pre-wrap', lineHeight: '1.55' }}>{reactivo.descripcion}</p></div>
{reactivo.imagen && <div style={{ width: '260px', height: '170px', borderRadius: '4px', background: 'var(--sbr-chip)', display: 'flex', alignItems: 'center', justifyContent: 'center', border: '1px solid var(--sbr-borde)', overflow: 'hidden' }}><img alt={`Imagen del instrumento ${reactivo.clave}`} src={urlImagen(reactivo.imagen)} style={{ maxWidth: '100%', maxHeight: '100%', display: 'block' }} /></div>}
{reactivo.argumentacion && <div><span style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Argumentación de la respuesta correcta</span><p style={{ margin: '6px 0 0', whiteSpace: 'pre-wrap', lineHeight: '1.55', color: 'var(--sbr-t2)' }}>{reactivo.argumentacion}</p></div>}
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '12px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Respuestas</h3>
{reactivo.respuestas.map((r, i) => {
  const letra = String.fromCharCode(65 + i)
  const contenido = (
<>{r.texto && <span style={{ flex: '1 1 0%' }}>{r.texto}</span>}{r.imagen && <div style={{ width: '120px', height: '70px', borderRadius: '4px', background: 'var(--sbr-chip)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--sbr-suave)', fontSize: '12px', border: '1px solid var(--sbr-borde)', overflow: 'hidden' }}><img alt={`Imagen de la respuesta ${letra}`} src={urlImagen(r.imagen)} style={{ maxWidth: '100%', maxHeight: '100%', display: 'block' }} /></div>}</>
  )
  return r.esCorrecta
    ? <div key={r.orden} style={{ display: 'flex', gap: '14px', alignItems: 'center', padding: '12px 14px', border: '2px solid #95B625', borderRadius: '4px', background: 'var(--sbr-ok-f)' }}><span style={{ width: '32px', height: '32px', borderRadius: '16px', background: '#95B625', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto' }}>{letra}</span>{contenido}<span className="sbr-chip" style={{ background: 'var(--sbr-ok-f)', color: 'var(--sbr-ok)' }}>Correcta</span></div>
    : <div key={r.orden} style={{ display: 'flex', gap: '14px', alignItems: 'center', padding: '12px 14px', border: '1px solid var(--sbr-borde)', borderRadius: '4px' }}><span style={{ width: '32px', height: '32px', borderRadius: '16px', background: 'var(--sbr-chip)', color: 'var(--sbr-acento)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto' }}>{letra}</span>{contenido}</div>
})}
</section>
</div>
<aside style={{ flex: '1 1 360px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '22px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Tu valoración</h3>
<fieldset style={{ border: '0px', padding: '0px', margin: '0px', display: 'flex', flexDirection: 'column', gap: '10px' }}><legend style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)', padding: '0px', marginBottom: '10px' }}>Grado de dificultad *</legend>
<div role="radiogroup" aria-label="Grado de dificultad" style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>{grados.filter((g) => g.activo || g.gradoDificultadId === grado).map((g) => (
<button key={g.gradoDificultadId} aria-pressed={grado === g.gradoDificultadId} className="sbr-seg" style={{ minWidth: '84px', ...(grado === g.gradoDificultadId ? SEG_ACTIVO : SEG_INACTIVO) }} type="button" disabled={!editable} onClick={() => setGradoId(g.gradoDificultadId)}><strong style={{ fontSize: '18px' }}><span className="sc-interp">{g.clave ?? g.valor}</span></strong><span style={{ fontSize: '12px' }}><span className="sc-interp">{g.nombre}</span></span></button>
))}</div>
{desdePropuesta && <p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)' }}>Marcada según la propuesta del elaborador. Puedes cambiarla.</p>}
<MensajeError m={errores.gradoDificultadId} />
</fieldset>
{puntuacionAnterior !== null && <p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-t2)' }}>Puntuación registrada anteriormente: <strong>{puntuacionAnterior.toFixed(2)}</strong> <span style={{ color: 'var(--sbr-suave)' }}>(solo consulta; ya no se captura)</span></p>}
<label className="sbr-fld">Tu opinión (opcional)<textarea placeholder="Comentarios sobre redacción, pertinencia o distractores" rows={5} maxLength={MAX_OBSERVACION} value={observacion} disabled={!editable} onChange={(e) => setObservacion(e.target.value)} /><MensajeError m={errores.observacion} /></label>
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}><button className="sbr-btn sbr-btn-s sbr-ico-ok" type="button" disabled={!editable || enviando} onClick={() => enviar(false)}>{enviando ? 'Guardando…' : 'Guardar avance'}</button><button className="sbr-btn sbr-btn-p sbr-ico-ok" disabled={!puedeConcluir} type="button" onClick={() => enviar(true)}>Concluir valoración</button><span style={{ fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}><span className="sc-interp">{ayuda}</span></span></div>
{error && <span role="alert" style={{ fontSize: '14px', color: ROJO }}>{error}</span>}
{aviso && <span role="status" style={{ fontSize: '14px', color: 'var(--sbr-ok)', fontWeight: '700' }}>{aviso}</span>}
</section>
<p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)' }}>{datos.evaluacion.ultimoGuardado ? `Último avance guardado ${cuando(datos.evaluacion.ultimoGuardado)}.` : 'Aún no has guardado avances.'}</p></aside>
</div>
</main>
    </>
  )
}
