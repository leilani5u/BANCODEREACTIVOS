import { useCallback, useEffect, useRef, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { leerImagen, urlImagen, type ImagenCargada } from '../../imagenes'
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
 * Pantalla del diseño: design/static/JuezEvaluar.html (marcado y estilos sin cambios).
 * Evaluación del juez (RF-12 a RF-15, CU-03 y CU-04) con GET/PUT /api/juez/asignaciones/{id} y POST .../concluir.
 */
export default function JuezEvaluar() {
  const { id } = useParams()
  const navegar = useNavigate()
  const { state } = useLocation() as { state: { estatus?: string } | null }
  const volver = `/sbr/juez${state?.estatus ? `?estatus=${state.estatus}` : ''}`

  const [datos, setDatos] = useState<EvaluacionJuezDetalle | null>(null)
  const [grados, setGrados] = useState<GradoDificultad[]>([])
  const [descripcion, setDescripcion] = useState('')
  const [imagen, setImagen] = useState<(ImagenCargada & { nombre?: string }) | null>(null)
  const [gradoId, setGradoId] = useState<number | null>(null)
  const [puntuacion, setPuntuacion] = useState<number | null>(null)
  const [observacion, setObservacion] = useState('')

  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [aviso, setAviso] = useState('')
  const [conflicto, setConflicto] = useState(false)
  const [enviando, setEnviando] = useState(false)
  const entrada = useRef<HTMLInputElement>(null)

  /** Carga el contenido del reactivo; con `todo` también la evaluación (al recargar por concurrencia se conserva lo capturado). */
  const aplicar = useCallback((d: EvaluacionJuezDetalle, todo: boolean) => {
    setDatos(d)
    setDescripcion(d.reactivo.descripcion)
    setImagen(d.reactivo.imagen)
    if (todo) {
      setGradoId(d.evaluacion.gradoDificultadId)
      setPuntuacion(d.evaluacion.puntuacion)
      setObservacion(d.evaluacion.observacion ?? '')
    }
  }, [])

  useEffect(() => {
    let vigente = true
    api.get<GradoDificultad[]>('/api/catalogos/dificultades').then((g) => vigente && setGrados([...g].sort((a, b) => a.valor - b.valor))).catch(() => {})
    api.get<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`)
      .then((d) => vigente && aplicar(d, true))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar la evaluación.'))
    return () => { vigente = false }
  }, [id, aplicar])

  async function recargarContenido() {
    try {
      aplicar(await api.get<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`), false)
      setConflicto(false)
      setAviso('Se cargó la versión más reciente del reactivo. Tu evaluación se conservó.')
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo recargar el reactivo.')
    }
  }

  async function elegirImagen(archivo: File | undefined) {
    if (!archivo) return
    try {
      setImagen({ ...(await leerImagen(archivo)), nombre: archivo.name })
      setErrores((e) => ({ ...e, imagen: [] }))
    } catch (err) {
      setErrores((e) => ({ ...e, imagen: [err instanceof Error ? err.message : 'No se pudo cargar la imagen.'] }))
    }
  }

  /** Solo se envía el contenido que el juez cambió: la API exige rowVer únicamente cuando hay contenido. */
  function armarCuerpo(): EvaluacionJuezEntrada {
    const original = datos!.reactivo
    const c: EvaluacionJuezEntrada = {}
    if (descripcion !== original.descripcion) c.descripcion = descripcion
    if (imagen?.contenido !== original.imagen?.contenido) {
      if (imagen) c.imagen = imagen.contenido
      else c.quitarImagen = true
    }
    if (c.descripcion !== undefined || c.imagen !== undefined || c.quitarImagen) c.rowVer = original.rowVer
    if (gradoId !== null) c.gradoDificultadId = gradoId
    if (puntuacion !== null) c.puntuacion = puntuacion
    c.observacion = observacion
    return c
  }

  async function enviar(concluir: boolean) {
    setError('')
    setAviso('')
    setConflicto(false)
    const locales: Record<string, string[]> = {}
    if (!descripcion.trim()) locales.descripcion = ['La descripción no puede quedar vacía.']
    if (concluir && gradoId === null) locales.gradoDificultadId = ['El grado de dificultad es obligatorio para concluir.']
    if (concluir && puntuacion === null) locales.puntuacion = ['La puntuación es obligatoria para concluir.']
    setErrores(locales)
    if (Object.keys(locales).length > 0) return
    if (concluir && !window.confirm('Al concluir enviarás la evaluación y ya no podrás modificarla. ¿Continuar?')) return

    setEnviando(true)
    try {
      const cuerpo = armarCuerpo()
      const r = concluir
        ? await api.post<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}/concluir`, cuerpo)
        : await api.put<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${id}`, cuerpo)
      aplicar(r, true)
      if (concluir) navegar('/sbr/juez?estatus=concluidos')
      else setAviso('Avance guardado.')
    } catch (err) {
      if (err instanceof ApiError) {
        // Concurrencia (RowVer distinto): otro juez guardó el contenido primero. Basta el aviso con "Recargar".
        setConflicto(err.status === 409)
        setError(err.status === 409 ? '' : err.message)
        setErrores(err.errores ?? {})
      } else setError('No se pudo guardar la evaluación.')
    } finally {
      setEnviando(false)
    }
  }

  if (!datos) return (
    <>
      <title>Evaluar reactivo · Banco de Reactivos</title>
      <main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box' }}>{error ? <p role="alert" style={{ margin: '0px', color: ROJO }}>{error}</p> : 'Cargando…'}</main>
    </>
  )

  const { reactivo, editable } = datos
  const puedeConcluir = editable && !enviando && gradoId !== null && puntuacion !== null
  const ayuda = !editable ? 'La evaluación está concluida y ya no puede modificarse.'
    : gradoId === null && puntuacion === null ? 'Selecciona el grado de dificultad y la puntuación para poder concluir.'
      : gradoId === null ? 'Selecciona el grado de dificultad para poder concluir.'
        : puntuacion === null ? 'Asigna la puntuación para poder concluir.'
          : 'Todo listo: al concluir ya no podrás modificar la evaluación.'

  return (
    <>
      <title>{`Evaluar ${reactivo.clave} · Banco de Reactivos`}</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to={volver}>Mis reactivos</Link> / {reactivo.clave}</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>Evaluar reactivo {reactivo.clave}</h2></div>
<div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center' }}><span className="sbr-chip" style={{ ...(CHIP_ASIGNACION[datos.estatusAsignacionId] ?? CHIP.gris), fontSize: '13px', padding: '6px 12px' }}><span className="sc-interp">{datos.estatusAsignacion}</span></span><span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Límite: <strong style={{ color: 'var(--sbr-t2)' }}>{datos.fechaLimite ? fecha(datos.fechaLimite) : 'Sin fecha'}</strong> · Ciclo {reactivo.cicloActual}</span></div>
</div>
{datos.indicaciones && <Aviso colores={AVISO_AZUL}><strong>Indicaciones del administrador:</strong> {datos.indicaciones}</Aviso>}
{editable && datos.otrosJueces > 0 && <Aviso colores={AVISO_AZUL}>Este reactivo también está asignado a {datos.otrosJueces === 1 ? 'otro juez' : `${datos.otrosJueces} jueces más`}. Si alguien guarda cambios antes que tú, el sistema te avisará para que revises la versión más reciente.</Aviso>}
{conflicto && <Aviso colores={AVISO_AMBAR}>Otro juez guardó cambios en el contenido de este reactivo mientras lo revisabas, así que tu cambio no se aplicó. Tu dificultad, puntuación y observaciones siguen aquí. <a href="#" style={{ fontWeight: '700', color: 'inherit' }} onClick={(e) => { e.preventDefault(); recargarContenido() }}>Cargar la versión más reciente</a></Aviso>}
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '18px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Contenido del reactivo</h3><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>{reactivo.area}</span></div>
<label className="sbr-fld">Descripción (puedes modificarla)<textarea rows={4} style={{ resize: 'vertical' }} value={descripcion} disabled={!editable} onChange={(e) => setDescripcion(e.target.value)} /><MensajeError m={errores.descripcion} /></label>
<input ref={entrada} type="file" accept="image/png,image/jpeg,image/gif" hidden onChange={(e) => { elegirImagen(e.target.files?.[0]); e.target.value = '' }} />
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '16px', alignItems: 'center' }}>
<div style={{ width: '260px', height: '170px', borderRadius: '4px', background: 'var(--sbr-chip)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--sbr-suave)', fontSize: '13px', border: '1px solid var(--sbr-borde)', overflow: 'hidden' }}>{imagen ? <img alt={`Imagen del reactivo ${reactivo.clave}`} src={urlImagen(imagen)} style={{ maxWidth: '100%', maxHeight: '100%', display: 'block' }} /> : 'Sin imagen'}</div>
{editable && <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}><button className="sbr-btn sbr-btn-s sbr-ico-mas" style={{ minHeight: '40px' }} type="button" onClick={() => entrada.current?.click()}>{imagen ? 'Reemplazar imagen' : 'Agregar imagen'}</button>{imagen && <button className="sbr-btn sbr-btn-g sbr-ico-borrar" style={{ minHeight: '40px' }} type="button" onClick={() => setImagen(null)}>Quitar imagen</button>}<span style={{ fontSize: '12px', color: 'var(--sbr-suave)' }}>PNG, JPG o GIF · máx. 5 MB</span><MensajeError m={errores.imagen} /></div>}
</div>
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
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '22px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>Tu evaluación</h3>
<fieldset style={{ border: '0px', padding: '0px', margin: '0px', display: 'flex', flexDirection: 'column', gap: '10px' }}><legend style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)', padding: '0px', marginBottom: '10px' }}>Grado de dificultad *</legend>
<div role="radiogroup" aria-label="Grado de dificultad" style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>{grados.map((g) => (
<button key={g.gradoDificultadId} aria-pressed={gradoId === g.gradoDificultadId} className="sbr-seg" style={{ minWidth: '84px', ...(gradoId === g.gradoDificultadId ? SEG_ACTIVO : SEG_INACTIVO) }} type="button" disabled={!editable} onClick={() => setGradoId(g.gradoDificultadId)}><strong style={{ fontSize: '18px' }}><span className="sc-interp">{g.valor}</span></strong><span style={{ fontSize: '12px' }}><span className="sc-interp">{g.nombre}</span></span></button>
))}</div>
<MensajeError m={errores.gradoDificultadId} />
</fieldset>
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
<label htmlFor="punt" style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Puntuación (0.00 a 10.00) *</label>
<div style={{ display: 'flex', gap: '12px', alignItems: 'center' }}><input id="punt" max="10" min="0" step="0.5" style={{ flex: '1 1 0%', accentColor: '#004B87', minHeight: '44px' }} type="range" value={puntuacion ?? 5} disabled={!editable} onChange={(e) => setPuntuacion(Number(e.target.value))} /><output htmlFor="punt" style={{ minWidth: '72px', textAlign: 'center', fontSize: '22px', fontWeight: '700', color: 'var(--sbr-acento)', padding: '6px 0px', border: '1px solid var(--sbr-borde)', borderRadius: '4px' }}><span className="sc-interp">{puntuacion === null ? '—' : puntuacion.toFixed(2)}</span></output></div>
<MensajeError m={errores.puntuacion} />
</div>
<label className="sbr-fld">Observaciones (opcional)<textarea placeholder="Comentarios sobre redacción, pertinencia o distractores" rows={5} maxLength={MAX_OBSERVACION} value={observacion} disabled={!editable} onChange={(e) => setObservacion(e.target.value)} /><MensajeError m={errores.observacion} /></label>
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}><button className="sbr-btn sbr-btn-s sbr-ico-ok" type="button" disabled={!editable || enviando} onClick={() => enviar(false)}>{enviando ? 'Guardando…' : 'Guardar avance'}</button><button className="sbr-btn sbr-btn-p sbr-ico-ok" disabled={!puedeConcluir} type="button" onClick={() => enviar(true)}>Concluir evaluación</button><span style={{ fontSize: '13px', color: 'var(--sbr-suave)', lineHeight: '1.5' }}><span className="sc-interp">{ayuda}</span></span></div>
{error && <span role="alert" style={{ fontSize: '14px', color: ROJO }}>{error}</span>}
{aviso && <span role="status" style={{ fontSize: '14px', color: 'var(--sbr-ok)', fontWeight: '700' }}>{aviso}</span>}
</section>
<p style={{ margin: '0px', fontSize: '13px', color: 'var(--sbr-suave)' }}>{datos.evaluacion.ultimoGuardado ? `Último avance guardado ${cuando(datos.evaluacion.ultimoGuardado)}.` : 'Aún no has guardado avances.'}</p></aside>
</div>
</main>
    </>
  )
}
