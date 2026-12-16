import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { api, descargar } from '../../api'
import { fechaCorta } from '../../fechas'
import type { ExamenDetalle, Imagen, ReactivoDetalle } from '../../tipos'

const LETRAS = 'ABCDEFGHIJKLMNOPQRST'
const letra = (i: number) => LETRAS[i] ?? String(i + 1)
const src = (img: Imagen) => `data:${img.tipoMime};base64,${img.contenido}`

/** Al imprimir solo sale el cuadernillo: se ocultan encabezado, menú, pie y los controles de esta pantalla. */
const CSS_IMPRESION = `
.cuad-hoja{background:#fff;color:#111;border:1px solid #d6dbe3;border-radius:4px;padding:40px 48px;max-width:820px;margin:0 auto;font-family:Arial,Helvetica,sans-serif}
.cuad-portada{border-bottom:2px solid #111;padding-bottom:20px;margin-bottom:28px}
.cuad-portada h2{margin:0 0 6px;font-size:26px;color:#111}
.cuad-datos{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:10px 24px;margin:16px 0 0;font-size:14px}
.cuad-datos dt{color:#555;font-size:12px}.cuad-datos dd{margin:0;font-weight:700}
.cuad-instr{margin:18px 0 0;padding:12px 16px;background:#f3f5f8;font-size:14px;line-height:1.5}
.cuad-reactivo{display:grid;grid-template-columns:36px minmax(0,1fr);gap:0 12px;padding:18px 0;border-bottom:1px solid #e3e6eb;break-inside:avoid}
.cuad-num{font-weight:700;font-size:17px}
.cuad-enun{margin:0 0 10px;font-size:16px;line-height:1.55;white-space:pre-line}
.cuad-img{max-width:100%;max-height:320px;margin:0 0 10px;display:block}
.cuad-ops{list-style:none;margin:0;padding:0;display:grid;gap:6px}
.cuad-ops li{display:grid;grid-template-columns:28px minmax(0,1fr);font-size:15px;line-height:1.5}
.cuad-ops img{max-height:140px;max-width:100%;display:block}
.cuad-clave{break-before:page;padding-top:12px}
.cuad-clave table{border-collapse:collapse;width:100%;font-size:14px}
.cuad-clave th,.cuad-clave td{border:1px solid #c9ced6;padding:6px 10px;text-align:left}
.cuad-pie{margin-top:24px;font-size:12px;color:#555;text-align:center}
@media print{
  body *{visibility:hidden}
  .cuad-hoja,.cuad-hoja *{visibility:visible}
  .cuad-hoja{position:absolute;left:0;top:0;width:100%;max-width:none;border:0;padding:0}
  .no-imprimir{display:none!important}
  @page{margin:18mm 16mm}
}`

/**
 * Cuadernillo de una evaluación (reunión del 03/12/2026, roles Administrador y Diseñador): los reactivos en el orden
 * de la evaluación con su enunciado, imagen y opciones, listo para imprimir o guardar como PDF desde el navegador.
 * La hoja de clave de respuestas es opcional y va en una página aparte. El contenido se descifra con los mismos
 * permisos de /api/reactivos/{id}: el Diseñador ve los reactivos Revisados y Validados y los que ya están en una evaluación vigente.
 */
export default function Cuadernillo() {
  const { id } = useParams()
  const [examen, setExamen] = useState<ExamenDetalle | null>(null)
  const [reactivos, setReactivos] = useState<ReactivoDetalle[]>([])
  const [conClave, setConClave] = useState(false)
  const [error, setError] = useState('')

  useEffect(() => {
    let vigente = true
    ;(async () => {
      const ex = await api.get<ExamenDetalle>(`/api/examenes/${id}`)
      if (!vigente) return
      setExamen(ex)
      const detalle = await Promise.all(ex.reactivos.map((r) => api.get<ReactivoDetalle>(`/api/reactivos/${r.reactivoId}`)))
      if (vigente) setReactivos(detalle)
    })().catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo generar el cuadernillo.'))
    return () => { vigente = false }
  }, [id])

  const listo = !!examen && reactivos.length === examen.reactivos.length
  const [bajando, setBajando] = useState(false)

  async function bajarWord() {
    if (!examen) return
    setBajando(true)
    setError('')
    try {
      await descargar(`/api/examenes/${id}/cuadernillo.docx${conClave ? '?clave=true' : ''}`, `Cuadernillo_${examen.clave}.docx`)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo descargar el cuadernillo.')
    } finally {
      setBajando(false)
    }
  }

  return (
    <>
      <style>{CSS_IMPRESION}</style>
      <div className="encabezado-pagina no-imprimir">
        <h1>Cuadernillo{examen ? ` · ${examen.clave}` : ''}</h1>
        <div className="acciones">
          <Link to={`/examenes/${id}`} className="boton secundario">Volver</Link>
          <button type="button" disabled={!listo || reactivos.length === 0} onClick={() => window.print()}>Imprimir o guardar PDF</button>
          <button type="button" className="secundario" disabled={!listo || reactivos.length === 0 || bajando} onClick={bajarWord}>Descargar en Word</button>
        </div>
      </div>
      <div className="no-imprimir" style={{ display: 'flex', gap: '18px', alignItems: 'center', flexWrap: 'wrap', margin: '0 0 18px' }}>
        <label className="casilla">
          <input id="cuad-clave" type="checkbox" checked={conClave} onChange={(e) => setConClave(e.target.checked)} />
          Incluir hoja de clave de respuestas (página aparte)
        </label>
        <span className="suave">Contenido confidencial: imprímalo solo para la aplicación autorizada.</span>
      </div>
      {error && <p className="error no-imprimir" role="alert">{error}</p>}
      {!listo && !error && <p className="suave no-imprimir">Preparando el cuadernillo…</p>}

      {listo && (
        <article className="cuad-hoja">
          <header className="cuad-portada">
            <h2>{examen.nombre}</h2>
            {examen.descripcion && <p style={{ margin: 0, color: '#333' }}>{examen.descripcion}</p>}
            <dl className="cuad-datos">
              <div><dt>Clave</dt><dd>{examen.clave}</dd></div>
              <div><dt>Fecha de aplicación</dt><dd>{examen.fechaAplicacion ? fechaCorta(examen.fechaAplicacion) : 'Por definir'}</dd></div>
              <div><dt>Reactivos</dt><dd>{reactivos.length}</dd></div>
              <div><dt>Nombre del alumno</dt><dd style={{ borderBottom: '1px solid #111', minHeight: '20px' }}>&nbsp;</dd></div>
            </dl>
            <p className="cuad-instr">Lee con atención cada pregunta y elige una sola respuesta. Marca tu respuesta en la hoja de respuestas.</p>
          </header>

          {reactivos.length === 0 && <p>La evaluación aún no tiene reactivos.</p>}
          {reactivos.map((r, i) => (
            <section key={r.reactivoId} className="cuad-reactivo" aria-label={`Reactivo ${i + 1}`}>
              <span className="cuad-num">{i + 1}.</span>
              <div>
                <p className="cuad-enun">{r.descripcion}</p>
                {r.imagen && <img className="cuad-img" src={src(r.imagen)} alt={`Imagen del reactivo ${i + 1}`} />}
                <ol className="cuad-ops">
                  {[...r.respuestas].sort((a, b) => a.orden - b.orden).map((o, j) => (
                    <li key={o.orden}>
                      <strong>{letra(j)})</strong>
                      <span>{o.texto}{o.imagen && <img src={src(o.imagen)} alt={`Opción ${letra(j)}`} />}</span>
                    </li>
                  ))}
                </ol>
              </div>
            </section>
          ))}

          {conClave && reactivos.length > 0 && (
            <section className="cuad-clave">
              <h3 style={{ margin: '0 0 12px' }}>Clave de respuestas · {examen.clave}</h3>
              <table>
                <thead><tr><th>Núm.</th><th>Respuesta</th><th>Reactivo</th><th>Disciplina</th><th>Grado</th></tr></thead>
                <tbody>
                  {reactivos.map((r, i) => {
                    const ops = [...r.respuestas].sort((a, b) => a.orden - b.orden)
                    const correctas = ops.map((o, j) => (o.esCorrecta ? letra(j) : null)).filter(Boolean).join(', ')
                    return <tr key={r.reactivoId}><td>{i + 1}</td><td><strong>{correctas}</strong></td><td>{r.clave}</td><td>{r.area}</td><td>{r.grado ?? '—'}</td></tr>
                  })}
                </tbody>
              </table>
            </section>
          )}
          <p className="cuad-pie">Secretaría de Educación de Guanajuato · Material confidencial · Prohibida su reproducción</p>
        </article>
      )}
    </>
  )
}
