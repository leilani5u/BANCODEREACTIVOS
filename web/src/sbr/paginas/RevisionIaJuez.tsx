import { useEffect, useState } from 'react'
import { ApiError } from '../../api'
import { etiquetaObservacion, iaApi, type EstadoIa, type RevisionIaJuez } from '../ia'

const TITULO = { margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }
const CAJA = { padding: '12px 14px', border: '1px solid var(--sbr-borde)', borderRadius: '4px', background: 'var(--sbr-tinte)' }
const BOTON = { minHeight: '36px', marginTop: '8px' }

/** Lo que el juez puede aplicar al formulario. Sin estas funciones la revisión es solo de consulta. */
export interface AplicarRevision {
  enunciado: (texto: string) => void
  argumentacion: (texto: string) => void
  /** `indice` es la posición de la respuesta (A = 0). */
  respuesta: (indice: number, texto: string) => void
}

/**
 * Revisión del instrumento con IA para el juez (opcional y limitada por día). La IA propone mejoras; el juez decide si
 * aplica cada una con «Aplicar» y puede seguir editándola antes de guardar. Nada se guarda solo.
 * Solo aparece si el administrador encendió la revisión para jueces (IA_JUEZ_HABILITADA). Revisa la versión GUARDADA.
 */
export default function RevisionIaJuez({ asignacionId, aplicar }: { asignacionId: number; aplicar?: AplicarRevision }) {
  const [estado, setEstado] = useState<EstadoIa | null>(null)
  const [revision, setRevision] = useState<RevisionIaJuez | null>(null)
  const [aplicadas, setAplicadas] = useState<Set<string>>(new Set())
  const [pidiendo, setPidiendo] = useState(false)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    iaApi.estado().then((e) => vigente && setEstado(e)).catch(() => {})
    return () => { vigente = false }
  }, [])

  if (!estado?.disponibleJuez) return null
  const agotadas = estado.usadasHoy >= estado.limiteDiario

  async function pedir() {
    setPidiendo(true)
    setError('')
    try {
      const r = await iaApi.revisionJuez(asignacionId)
      setRevision(r)
      setAplicadas(new Set())
      setEstado((e) => (e ? { ...e, usadasHoy: r.usadasHoy, limiteDiario: r.limiteDiario } : e))
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo obtener la revisión.')
      if (e instanceof ApiError && e.status === 429) setEstado((x) => (x ? { ...x, usadasHoy: x.limiteDiario } : x))
    } finally {
      setPidiendo(false)
    }
  }

  const marcar = (pieza: string, accion: () => void) => {
    accion()
    setAplicadas((s) => new Set(s).add(pieza))
  }
  const BotonAplicar = ({ pieza, accion }: { pieza: string; accion: () => void }) => aplicar
    ? <button className="sbr-btn sbr-btn-s sbr-ico-ok" style={BOTON} type="button" disabled={aplicadas.has(pieza)} onClick={() => marcar(pieza, accion)}>
        {aplicadas.has(pieza) ? 'Aplicado' : 'Aplicar'}
      </button>
    : null

  return (
    <section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '14px' }} aria-live="polite">
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}>
        <h3 style={TITULO}>Mejorar con IA <span style={{ fontSize: '13px', fontWeight: 400, color: 'var(--sbr-suave)' }}>(opcional)</span></h3>
        <span style={{ fontSize: '13px', color: 'var(--sbr-suave)' }}>Hoy: {estado.usadasHoy} de {estado.limiteDiario}</span>
      </div>
      <p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-t2)' }}>
        La IA revisa la versión guardada del instrumento y propone mejoras de claridad, alineación al PDA, argumentación y
        distractores. {aplicar ? 'Pulsa «Aplicar» en lo que quieras usar: se copia al formulario y puedes seguir editándolo. Nada se guarda hasta que pulses «Guardar».' : 'Para aplicar una propuesta, abre «Editar instrumento».'}
      </p>
      <div>
        <button className="sbr-btn sbr-btn-s" type="button" disabled={pidiendo || agotadas} onClick={pedir}>
          {pidiendo ? 'Revisando…' : revision ? 'Pedir otra revisión' : 'Pedir revisión a la IA'}
        </button>
        {agotadas && <span style={{ marginLeft: '12px', fontSize: '13px', color: 'var(--sbr-suave)' }}>Ya usaste las revisiones de hoy.</span>}
      </div>
      {error && <span role="alert" style={{ fontSize: '14px', color: 'var(--sbr-err)' }}>{error}</span>}

      {revision && (
        <>
          {revision.observaciones.length > 0 && (
            <ul style={{ margin: '0px', paddingLeft: '0px', listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '8px' }}>
              {revision.observaciones.map((o, i) => (
                <li key={i} style={CAJA}>
                  <strong style={{ fontSize: '13px', color: 'var(--sbr-az)' }}>{etiquetaObservacion[o.tipo] ?? o.tipo}</strong>
                  <div style={{ fontSize: '14px', marginTop: '4px' }}>{o.texto}</div>
                </li>
              ))}
            </ul>
          )}
          {revision.enunciadoSugerido && (
            <div style={CAJA}>
              <strong style={{ fontSize: '13px', color: 'var(--sbr-az)' }}>Enunciado sugerido</strong>
              <div style={{ fontSize: '14px', marginTop: '4px', whiteSpace: 'pre-wrap' }}>{revision.enunciadoSugerido}</div>
              <BotonAplicar pieza="enunciado" accion={() => aplicar?.enunciado(revision.enunciadoSugerido!)} />
            </div>
          )}
          {revision.argumentacionSugerida && (
            <div style={CAJA}>
              <strong style={{ fontSize: '13px', color: 'var(--sbr-az)' }}>Argumentación sugerida</strong>
              <div style={{ fontSize: '14px', marginTop: '4px', whiteSpace: 'pre-wrap' }}>{revision.argumentacionSugerida}</div>
              <BotonAplicar pieza="argumentacion" accion={() => aplicar?.argumentacion(revision.argumentacionSugerida!)} />
            </div>
          )}
          {revision.respuestasSugeridas.length > 0 && (
            <div style={CAJA}>
              <strong style={{ fontSize: '13px', color: 'var(--sbr-az)' }}>Respuestas sugeridas</strong>
              <ul style={{ margin: '6px 0 0', paddingLeft: '18px', fontSize: '14px', display: 'flex', flexDirection: 'column', gap: '10px' }}>
                {revision.respuestasSugeridas.map((r) => (
                  <li key={r.letra}><strong>{r.letra})</strong> {r.texto}{r.motivo && <div style={{ color: 'var(--sbr-suave)', fontSize: '13px' }}>{r.motivo}</div>}
                    <BotonAplicar pieza={`respuesta-${r.letra}`} accion={() => aplicar?.respuesta(r.letra.charCodeAt(0) - 65, r.texto)} /></li>
                ))}
              </ul>
            </div>
          )}
          <p style={{ margin: '0px', fontSize: '12px', color: 'var(--sbr-suave)' }}>
            Sugerencias generadas por IA: pueden equivocarse. Tú decides qué se queda.
          </p>
        </>
      )}
    </section>
  )
}
