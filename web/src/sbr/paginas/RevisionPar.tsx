import { useEffect, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { urlImagen } from '../../imagenes'
import type { RevisionDetalle } from '../../tipos'
import css from '../estilos/JuezEvaluar.css?inline'
import { CHIP, CHIP_REVISION, fecha } from '../formato'

const MAX_OBSERVACIONES = 2000
const ROJO = 'var(--sbr-err)'
const TITULO = { margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }

/**
 * Revisión par de un reactivo (cambios del 11/12/2026). El revisor ve el reactivo completo, sin saber quién lo elaboró,
 * y lo aprueba (pasa a Revisado) o lo devuelve con observaciones para el elaborador. No edita nada.
 */
export default function RevisionPar() {
  const { id } = useParams()
  const navegar = useNavigate()
  const { state } = useLocation() as { state: { estatus?: string } | null }
  const volver = `/sbr/revision${state?.estatus ? `?estatus=${state.estatus}` : ''}`

  const [datos, setDatos] = useState<RevisionDetalle | null>(null)
  const [observaciones, setObservaciones] = useState('')
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [enviando, setEnviando] = useState(false)

  useEffect(() => {
    let vigente = true
    api.get<RevisionDetalle>(`/api/revision-par/mias/${id}`)
      .then((d) => { if (vigente) { setDatos(d); setObservaciones(d.observaciones ?? '') } })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la revisión.'))
    return () => { vigente = false }
  }, [id])

  async function concluir(aprobada: boolean) {
    setError('')
    if (!aprobada && !observaciones.trim()) {
      setErrores({ observaciones: ['Para devolver el reactivo escribe las observaciones para el elaborador.'] })
      return
    }
    setErrores({})
    const pregunta = aprobada
      ? 'El reactivo quedará «Revisado» y pasará a la siguiente etapa. ¿Aprobarlo?'
      : 'El reactivo regresará al elaborador con tus observaciones. ¿Devolverlo?'
    if (!window.confirm(pregunta)) return
    setEnviando(true)
    try {
      await api.post<RevisionDetalle>(`/api/revision-par/mias/${id}/concluir`, { aprobada, observaciones: observaciones.trim() || null })
      navegar('/sbr/revision?estatus=concluidas')
    } catch (e) {
      if (e instanceof ApiError) { setError(e.message); setErrores(e.errores ?? {}) }
      else setError('No se pudo guardar la revisión.')
    } finally {
      setEnviando(false)
    }
  }

  if (!datos) return (
    <>
      <title>Revisión par · Banco de Reactivos</title>
      <main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box' }}>{error ? <p role="alert" style={{ margin: '0px', color: ROJO }}>{error}</p> : 'Cargando…'}</main>
    </>
  )

  const { reactivo, editable } = datos
  return (
    <>
      <title>{`Revisión par ${reactivo.clave} · Banco de Reactivos`}</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to={volver}>Revisión par</Link> / {reactivo.clave}</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Revisar reactivo {reactivo.clave}</h2></div>
<div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center' }}><span className="sbr-chip" style={{ ...(CHIP_REVISION[datos.estatusRevisionParId] ?? CHIP.gris), fontSize: '13px', padding: '6px 12px' }}>{datos.estatus}</span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Límite: <strong style={{ color: 'var(--sbr-t2)' }}>{datos.fechaLimite ? fecha(datos.fechaLimite) : 'Sin fecha'}</strong></span></div>
</div>
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<h3 style={TITULO}>Clasificación</h3>
<dl style={{ margin: 0, display: 'grid', gridTemplateColumns: 'max-content 1fr', gap: '6px 16px', fontSize: '14px' }}>
<dt style={{ fontWeight: 700 }}>Disciplina</dt><dd style={{ margin: 0 }}>{reactivo.area}</dd>
<dt style={{ fontWeight: 700 }}>Grado</dt><dd style={{ margin: 0 }}>{reactivo.grado ?? '—'}</dd>
<dt style={{ fontWeight: 700 }}>Contenido</dt><dd style={{ margin: 0 }}>{reactivo.contenido ?? '—'}</dd>
<dt style={{ fontWeight: 700 }}>PDA</dt><dd style={{ margin: 0 }}>{reactivo.pda ?? '—'}</dd>
</dl>
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<h3 style={TITULO}>Enunciado</h3>
<p style={{ margin: 0, whiteSpace: 'pre-wrap', lineHeight: '1.55' }}>{reactivo.descripcion}</p>
{reactivo.imagen && <div style={{ width: '260px', height: '170px', borderRadius: '4px', background: 'var(--sbr-chip)', display: 'flex', alignItems: 'center', justifyContent: 'center', border: '1px solid var(--sbr-borde)', overflow: 'hidden' }}><img alt={`Imagen del reactivo ${reactivo.clave}`} src={urlImagen(reactivo.imagen)} style={{ maxWidth: '100%', maxHeight: '100%', display: 'block' }} /></div>}
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '12px' }}><h3 style={TITULO}>Respuestas</h3>
{reactivo.respuestas.map((r, i) => {
  const letra = String.fromCharCode(65 + i)
  return (
<div key={r.orden} style={{ display: 'flex', gap: '14px', alignItems: 'center', padding: '12px 14px', borderRadius: '4px', ...(r.esCorrecta ? { border: '2px solid #95B625', background: 'var(--sbr-ok-f)' } : { border: '1px solid var(--sbr-borde)' }) }}>
<span style={{ width: '32px', height: '32px', borderRadius: '16px', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto', ...(r.esCorrecta ? { background: '#95B625', color: '#fff' } : { background: 'var(--sbr-chip)', color: 'var(--sbr-acento)' }) }}>{letra}</span>
{r.texto && <span style={{ flex: '1 1 0%' }}>{r.texto}</span>}
{r.imagen && <img alt={`Imagen de la respuesta ${letra}`} src={urlImagen(r.imagen)} style={{ maxWidth: '120px', maxHeight: '70px' }} />}
{r.esCorrecta && <span className="sbr-chip" style={{ background: 'var(--sbr-ok-f)', color: 'var(--sbr-ok)' }}>Correcta</span>}
</div>
  )
})}
</section>
{reactivo.argumentacion && <section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '12px' }}><h3 style={TITULO}>Argumentación de la respuesta correcta</h3><p style={{ margin: 0, whiteSpace: 'pre-wrap', lineHeight: '1.55' }}>{reactivo.argumentacion}</p></section>}
</div>
<aside style={{ flex: '1 1 360px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '18px' }}><h3 style={TITULO}>Tu revisión</h3>
<label className="sbr-fld">Observaciones para el elaborador{editable ? ' (obligatorias para devolver)' : ''}<textarea rows={7} maxLength={MAX_OBSERVACIONES} value={observaciones} disabled={!editable} placeholder="Qué debe corregir: redacción, alineación al PDA, respuesta correcta, distractores…" onChange={(e) => setObservaciones(e.target.value)} />{errores.observaciones && <span role="alert" style={{ fontWeight: 400, color: ROJO, fontSize: '12px' }}>{errores.observaciones.join(' ')}</span>}</label>
{editable
  ? <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
<button className="sbr-btn sbr-btn-p sbr-ico-ok" type="button" disabled={enviando} onClick={() => concluir(true)}>Aprobar (Revisado)</button>
<button className="sbr-btn sbr-btn-d" type="button" disabled={enviando} onClick={() => concluir(false)}>Devolver con observaciones</button>
<span style={{ fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}>Al concluir ya no podrás cambiar tu revisión.</span></div>
  : <p style={{ margin: 0, fontSize: '14px', color: 'var(--sbr-t2)' }}>Esta revisión ya está concluida.</p>}
{error && <span role="alert" style={{ fontSize: '14px', color: ROJO }}>{error}</span>}
</section>
</aside>
</div>
</main>
    </>
  )
}
