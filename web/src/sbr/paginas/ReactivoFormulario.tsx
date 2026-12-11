import { useEffect, useRef, useState, type FormEvent, type MouseEvent } from 'react'
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { useAuth } from '../../auth'
import { leerImagen, urlImagen, type ImagenCargada } from '../../imagenes'
import type { Area, ElementoPlan, EvaluacionJuezDetalle, GradoDificultad, GradoEscolar, ReactivoDetalle, ReactivoEntrada } from '../../tipos'
import css from '../estilos/ReactivoForm.css?inline'
import cssIa from '../estilos/AsistenteIa.css?inline'
import { iaApi, resultadoPieza, type EstadoIa, type PiezaIa, type PlanElegido, type ResultadoPieza, type SugerenciaReactivo } from '../ia'
import RevisionIaJuez from './RevisionIaJuez'

const MIN_RESPUESTAS = 2
const MAX_RESPUESTAS = 20
const MAX_CLAVE = 30
const MAX_TEXTO_RESPUESTA = 1000
const MAX_ARGUMENTACION = 2000

/** Imagen en el formulario. `nombre` solo existe para las recién elegidas: la API no guarda el nombre del archivo. */
interface ImagenForm extends ImagenCargada { nombre?: string }

/** `llave` identifica la tarjeta en React aunque se eliminen respuestas de en medio (las letras sí se recorren). */
interface RespuestaForm { llave: number; texto: string; imagen: ImagenForm | null; esCorrecta: boolean; ia?: PiezaIa }

let siguienteLlave = 0
const respuestaVacia = (): RespuestaForm => ({ llave: siguienteLlave++, texto: '', imagen: null, esCorrecta: false })

type EstadoClave = 'vacia' | 'verificando' | 'disponible' | 'ocupada' | 'sin-verificar'

const letra = (i: number) => String.fromCharCode(65 + i)
const kb = (img: ImagenCargada) => `${Math.max(1, Math.round((img.contenido.length * 3) / 4 / 1024))} KB`

const ROJO = 'var(--sbr-err)'

/** Mensaje de validación dentro del <label class="sbr-fld">, como pide el handoff (§2.5). */
const MensajeError = ({ m }: { m?: string[] }) => m?.length ? <span role="alert" style={{ fontWeight: 400, color: ROJO, fontSize: '12px' }}>{m.join(' ')}</span> : null

/** Elige una imagen con un <input type="file"> oculto; valida tipo y tamaño (PNG/JPG/GIF ≤ 5 MB, RN-16). */
function useSelectorImagen(alElegir: (img: ImagenForm) => void, alFallar: (mensaje: string) => void) {
  const entrada = useRef<HTMLInputElement>(null)
  const input = (
    <input ref={entrada} type="file" accept="image/png,image/jpeg,image/gif" hidden
      onChange={async (e) => {
        const archivo = e.target.files?.[0]
        e.target.value = ''
        if (!archivo) return
        try {
          alElegir({ ...(await leerImagen(archivo)), nombre: archivo.name })
        } catch (err) {
          alFallar(err instanceof Error ? err.message : 'No se pudo cargar la imagen.')
        }
      }} />
  )
  return { input, abrir: () => entrada.current?.click() }
}

// ---------- Asistente de IA ----------

const svgIco = { 'aria-hidden': true, width: 16, height: 16, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 2.4, strokeLinecap: 'round', strokeLinejoin: 'round' } as const
const IcoIa = ({ t = 16 }: { t?: number }) => <svg aria-hidden="true" width={t} height={t} viewBox="0 0 24 24" fill="currentColor"><path d="M12 2l1.8 5.2L19 9l-5.2 1.8L12 16l-1.8-5.2L5 9l5.2-1.8z" /><path d="M19 14l.9 2.6 2.6.9-2.6.9L19 21l-.9-2.6-2.6-.9 2.6-.9z" opacity=".7" /></svg>
const IcoOk = () => <svg {...svgIco}><path d="M5 12l5 5L20 7" /></svg>
const IcoEditar = () => <svg {...svgIco}><path d="M4 20h4L19 9l-4-4L4 16zM13 7l4 4" /></svg>
const IcoNo = () => <svg {...svgIco}><path d="M6 6l12 12M18 6L6 18" /></svg>
const IcoOtra = ({ girando }: { girando?: boolean }) => <svg {...svgIco} className={girando ? 'ia-girando' : undefined}><path d="M4 12a8 8 0 0113.7-5.6L20 8M20 4v4h-4M20 12a8 8 0 01-13.7 5.6L4 16M4 20v-4h4" /></svg>
const IcoDeshacer = () => <svg {...svgIco}><path d="M9 14L4 9l5-5M4 9h10a6 6 0 010 12h-3" /></svg>

/** Etiqueta del estado de una sugerencia (texto + icono, no solo color). */
function ChipIa({ estado }: { estado: ResultadoPieza | 'pendiente' }) {
  if (estado === 'pendiente') return <span className="ia-chip ia-chip-sug"><IcoIa t={13} />Sugerencia de IA · pendiente</span>
  if (estado === 'aceptada') return <span className="ia-chip ia-chip-ok"><IcoOk />Sugerencia aceptada</span>
  if (estado === 'editada') return <span className="ia-chip ia-chip-ed"><IcoEditar />Sugerencia editada</span>
  return <span className="ia-chip ia-chip-no"><IcoNo />Sugerencia descartada</span>
}

/** Botones de una sugerencia pendiente. `ocupado` deshabilita todo mientras se pide otra. */
function BarraSugerencia({ ocupado, girando, aceptar, editar, descartar, otra, etiqueta }: {
  ocupado: boolean; girando: boolean; aceptar: () => void; editar: () => void; descartar: () => void; otra?: () => void; etiqueta: string
}) {
  return (
<div className="ia-bar">
<button type="button" className="sbr-btn ia-btn-ok ia-sm" disabled={ocupado} onClick={aceptar} aria-label={`Aceptar ${etiqueta}`}><IcoOk />Aceptar</button>
<button type="button" className="sbr-btn sbr-btn-s ia-sm" disabled={ocupado} onClick={editar} aria-label={`Editar ${etiqueta}`}><IcoEditar />Editar</button>
<button type="button" className="sbr-btn sbr-btn-d ia-sm" disabled={ocupado} onClick={descartar} aria-label={`Descartar ${etiqueta}`}><IcoNo />Descartar</button>
<span className="ia-sep" />
{otra && <button type="button" className="sbr-btn sbr-btn-g ia-sm" style={{ color: 'var(--ia-t)' }} disabled={ocupado} onClick={otra}><IcoOtra girando={girando} />{girando ? 'Pidiendo…' : 'Otra sugerencia'}</button>}
</div>
  )
}

/** Tarjeta de una respuesta que la IA propuso y el docente aún no revisa. */
function TarjetaSugerida({ i, ia, ocupado, girando, aceptar, editar, descartar, otra }: {
  i: number; ia: PiezaIa; ocupado: boolean; girando: boolean; aceptar: () => void; editar: () => void; descartar: () => void; otra?: () => void
}) {
  return (
<div className="ia-resp-sug" style={{ display: 'flex', gap: '16px', alignItems: 'flex-start', padding: '16px', borderRadius: '4px', flexWrap: 'wrap' }}>
<div style={{ width: '40px', height: '40px', borderRadius: '20px', background: 'var(--ia)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto' }}>{letra(i)}</div>
<div style={{ flex: '1 1 320px', display: 'flex', flexDirection: 'column', gap: '8px', minWidth: '0px' }}>
<div className="ia-lbl"><span style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Respuesta {letra(i)} sugerida</span><ChipIa estado="pendiente" /></div>
<div className="ia-sug-txt" style={{ fontSize: '16px' }}>“{ia.sugerido}”{ia.esCorrecta && <span className="ia-chip ia-chip-ok" style={{ fontStyle: 'normal', marginLeft: '8px' }}>Propuesta como correcta</span>}</div>
{ia.motivo && <div className="ia-motivo"><IcoIa t={12} /> {ia.motivo}</div>}
<BarraSugerencia etiqueta={`la respuesta ${letra(i)}`} ocupado={ocupado} girando={girando} aceptar={aceptar} editar={editar} descartar={descartar} otra={otra} />
</div>
</div>
  )
}

/** Tarjeta de una respuesta sugerida que el docente descartó. Al guardar, estas tarjetas no se envían. */
function TarjetaDescartada({ i, ia, ocupado, girando, otra, escribir, deshacer, quitar }: {
  i: number; ia: PiezaIa; ocupado: boolean; girando: boolean; otra?: () => void; escribir: () => void; deshacer: () => void; quitar: () => void
}) {
  return (
<div className="ia-resp-no" style={{ display: 'flex', gap: '16px', alignItems: 'flex-start', padding: '16px', borderRadius: '4px', flexWrap: 'wrap' }}>
<div style={{ width: '40px', height: '40px', borderRadius: '20px', background: 'var(--sbr-suave2)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto' }}>{letra(i)}</div>
<div style={{ flex: '1 1 320px', display: 'flex', flexDirection: 'column', gap: '10px', minWidth: '0px' }}>
<div className="ia-lbl"><span style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Respuesta {letra(i)}</span><ChipIa estado="descartada" /></div>
<div style={{ fontSize: '14px', color: 'var(--sbr-gris-t)' }}>Descartó <s>“{ia.sugerido}”</s>. Esta tarjeta no se guardará.</div>
<div className="ia-bar">
{otra && <button type="button" className="sbr-btn ia-btn-s ia-sm" disabled={ocupado} onClick={otra}><IcoOtra girando={girando} />{girando ? 'Pidiendo…' : 'Pedir otra sugerencia'}</button>}
<button type="button" className="sbr-btn sbr-btn-s ia-sm" onClick={escribir}><IcoEditar />Escribirla yo</button>
<button type="button" className="sbr-btn sbr-btn-g ia-sm" onClick={deshacer}><IcoDeshacer />Deshacer</button>
<span className="ia-sep" />
<button type="button" className="sbr-btn sbr-btn-d sbr-ico-borrar ia-sm" onClick={quitar} aria-label={`Quitar la respuesta ${letra(i)}`}>Quitar tarjeta</button>
</div>
</div>
</div>
  )
}

/** Tarjeta de una respuesta, con su propio selector de imagen. */
function TarjetaRespuesta({ i, r, errores, cambiar, eliminar }: {
  i: number
  r: RespuestaForm
  errores?: string[]
  cambiar: (parcial: Partial<RespuestaForm>) => void
  eliminar: () => void
}) {
  const [errorImagen, setErrorImagen] = useState('')
  const selector = useSelectorImagen((img) => { setErrorImagen(''); cambiar({ imagen: img }) }, setErrorImagen)
  return (
<div className={r.ia ? (resultadoPieza(r.ia, r.texto) === 'aceptada' ? 'ia-acep' : 'ia-edit') : undefined} style={{ display: 'flex', gap: '16px', alignItems: 'flex-start', padding: '16px', border: '1px solid var(--sbr-borde)', borderRadius: '4px', background: 'var(--sbr-cab)', flexWrap: 'wrap' }}>
<div style={{ width: '40px', height: '40px', borderRadius: '20px', background: 'var(--sbr-prim)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto' }}><span className="sc-interp">{letra(i)}</span></div>
<div style={{ flex: '1 1 320px', display: 'flex', flexDirection: 'column', gap: '10px', minWidth: '0px' }}>
<label style={{ display: 'flex', flexDirection: 'column', gap: '6px', fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}><span className="ia-lbl"><span>Texto de la respuesta <span className="sc-interp">{letra(i)}</span></span>{r.ia && <ChipIa estado={resultadoPieza(r.ia, r.texto) ?? 'pendiente'} />}</span><textarea id={`respuesta-${r.llave}`} className="sbr-ta" placeholder="Escribe la respuesta (opcional si lleva imagen)" rows={2} maxLength={MAX_TEXTO_RESPUESTA} value={r.texto} onChange={(e) => cambiar({ texto: e.target.value })} />{r.ia && r.texto.trim() !== r.ia.sugerido.trim() && <span style={{ fontWeight: 400, color: 'var(--sbr-suave)', fontSize: '12px' }}>Sugerencia original: <s>“{r.ia.sugerido}”</s></span>}<MensajeError m={errorImagen ? [...(errores ?? []), errorImagen] : errores} /></label>
{selector.input}
{r.imagen
  ? <div style={{ display: 'flex', gap: '12px', alignItems: 'center', flexWrap: 'wrap' }}>
<div style={{ width: '120px', height: '80px', borderRadius: '4px', background: 'var(--sbr-chip)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--sbr-suave)', fontSize: '12px', border: '1px solid var(--sbr-borde)', overflow: 'hidden' }}><img alt={`Imagen de la respuesta ${letra(i)}`} src={urlImagen(r.imagen)} style={{ maxWidth: '100%', maxHeight: '100%', display: 'block' }} /></div>
<button className="sbr-btn sbr-btn-d sbr-ico-borrar" style={{ minHeight: '40px' }} type="button" onClick={() => cambiar({ imagen: null })}>Quitar imagen</button></div>
  : <div><button className="sbr-btn sbr-btn-g" style={{ minHeight: '40px' }} type="button" onClick={selector.abrir}><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="18"><rect height="18" rx="2" width="18" x="3" y="3" /><circle cx="9" cy="9" r="2" /><path d="m21 15-5-5L5 21" /></svg>Agregar imagen</button></div>}
</div>
<div style={{ display: 'flex', flexDirection: 'column', gap: '8px', alignItems: 'flex-end', flex: '0 0 auto' }}>
<label style={{ display: 'flex', gap: '8px', alignItems: 'center', fontSize: '14px', fontWeight: '700', color: 'var(--sbr-ok)', minHeight: '44px', cursor: 'pointer' }}><input style={{ width: '20px', height: '20px', accentColor: '#95B625' }} type="checkbox" checked={r.esCorrecta} onChange={(e) => cambiar({ esCorrecta: e.target.checked })} />Correcta</label>
<button aria-label={`Eliminar respuesta ${letra(i)}`} className="sbr-btn sbr-btn-d sbr-ico-borrar" style={{ minHeight: '40px' }} type="button" onClick={eliminar}>Eliminar</button></div>
</div>
  )
}

/** Renglón del panel de validación: ✓ verde si se cumple, ✗ roja si no. */
const Regla = ({ ok, children }: { ok: boolean | null; children: string }) => (
<li style={{ display: 'flex', gap: '10px', alignItems: 'center' }}><span style={{ color: ok === false ? ROJO : ok ? 'var(--sbr-ok)' : 'var(--sbr-suave)', fontWeight: '700' }}><span className="sc-interp">{ok === false ? '✗' : ok ? '✓' : '…'}</span></span><span className="sc-interp">{children}</span></li>
)

/**
 * Pantalla del diseño: design/static/ReactivoForm.html (marcado y estilos sin cambios).
 * Alta (CU-01, POST /api/reactivos) y edición (PUT /api/reactivos/{id}). Las reglas RN-01, RN-02 y RN-16 se revisan
 * aquí solo para avisar antes; la API las vuelve a validar y es la que decide.
 * Con `juez` es la edición del instrumento por el juez (11/12/2026): edita todo menos la clave, con la información
 * actual ya cargada, y guarda con PUT /api/juez/asignaciones/{asignacion}/instrumento. La IA del juez propone mejoras
 * que él aplica con «Aplicar».
 */
export default function ReactivoFormulario({ juez = false }: { juez?: boolean } = {}) {
  const parametros = useParams()
  const asignacionId = juez ? parametros.id : undefined
  // En modo juez la ruta trae la asignación; el reactivo se obtiene de ella.
  const id = juez ? asignacionId : parametros.id
  const edicion = id !== undefined
  const volverA = juez ? `/sbr/juez/evaluar/${asignacionId}` : '/sbr/reactivos'
  const nombre = juez ? 'instrumento' : 'reactivo' 
  // Variante (linaje): alta que parte de otro reactivo. Se copia todo menos la clave y queda ligada a su origen.
  const [busqueda] = useSearchParams()
  const origenId = !edicion && busqueda.get('origen') ? Number(busqueda.get('origen')) || null : null
  const [origenClave, setOrigenClave] = useState<string | null>(null)
  const navegar = useNavigate()
  const { sesion } = useAuth()

  const [areas, setAreas] = useState<Area[]>([])
  const [grados, setGrados] = useState<GradoDificultad[]>([])
  const [clave, setClave] = useState('')
  const [claveOriginal, setClaveOriginal] = useState<string | null>(null)
  const [verificada, setVerificada] = useState<{ clave: string; estado: 'disponible' | 'ocupada' | 'sin-verificar' } | null>(null)
  const [areaId, setAreaId] = useState('')
  // Clasificación académica: contenido depende de grado + disciplina, y PDA depende de contenido.
  const [escolares, setEscolares] = useState<GradoEscolar[]>([])
  const [contenidos, setContenidos] = useState<ElementoPlan[]>([])
  const [pdas, setPdas] = useState<ElementoPlan[]>([])
  const [gradoId, setGradoId] = useState('')
  const [contenidoId, setContenidoId] = useState('')
  const [pdaId, setPdaId] = useState('')
  const [descripcion, setDescripcion] = useState('')
  const [argumentacion, setArgumentacion] = useState('')
  const [dificultad, setDificultad] = useState('')
  const [imagen, setImagen] = useState<ImagenForm | null>(null)
  const [respuestas, setRespuestas] = useState<RespuestaForm[]>([respuestaVacia(), respuestaVacia()])
  const [rowVer, setRowVer] = useState<string | undefined>()

  // Asistente de IA (solo en el alta). Ver ia.ts: cada pieza guarda lo que sugirió la IA y lo que decidió el docente.
  const [iaEstado, setIaEstado] = useState<EstadoIa | null>(null)
  const [sugerenciaId, setSugerenciaId] = useState<string | null>(null)
  const [enunIa, setEnunIa] = useState<PiezaIa | null>(null)
  const [argIa, setArgIa] = useState<PiezaIa | null>(null)
  const [pidiendo, setPidiendo] = useState<string | null>(null)   // 'todo' | 'argumentacion' | 'respuesta-<llave>'
  const [errorIa, setErrorIa] = useState('')
  const refDescripcion = useRef<HTMLTextAreaElement>(null)
  const refArgumentacion = useRef<HTMLTextAreaElement>(null)

  const [cargando, setCargando] = useState(edicion)
  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [conflicto, setConflicto] = useState(false)

  const selectorReactivo = useSelectorImagen(
    (img) => { setErrores((e) => ({ ...e, imagen: [] })); setImagen(img) },
    (m) => setErrores((e) => ({ ...e, imagen: [m] })),
  )

  // El asistente solo se ofrece si el servidor lo tiene encendido y configurado, y el rol lo permite.
  useEffect(() => {
    if (edicion) return
    let vigente = true
    iaApi.estado().then((e) => vigente && setIaEstado(e)).catch(() => {})
    return () => { vigente = false }
  }, [edicion])

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then((a) => {
      setAreas(a)
      setAreaId((actual) => actual || (a[0] ? String(a[0].areaId) : ''))   // como el diseño: la primera área viene elegida
    }).catch(() => setAreas([]))
    // La dificultad propuesta es opcional: si el catálogo no carga, el campo queda vacío y el reactivo se guarda igual.
    // Solo se ofrecen los grados vigentes: los retirados existen únicamente por los dictámenes ya emitidos.
    api.get<GradoDificultad[]>('/api/catalogos/dificultades')
      .then((g) => setGrados(g.filter((x) => x.activo).sort((a, b) => a.valor - b.valor))).catch(() => setGrados([]))
    api.get<GradoEscolar[]>('/api/catalogos/grados')
      .then((g) => setEscolares([...g].sort((a, b) => a.orden - b.orden))).catch(() => setEscolares([]))
  }, [])

  // Contenidos del grado y la disciplina elegidos. Al cambiar cualquiera de los dos, el contenido
  // anterior deja de ser válido: se limpia en lugar de quedarse con una combinación incoherente.
  useEffect(() => {
    if (!gradoId || !areaId) { setContenidos([]); return }
    let vigente = true
    api.get<ElementoPlan[]>(`/api/catalogos/contenidos?gradoId=${gradoId}&areaId=${areaId}`)
      .then((c) => {
        if (!vigente) return
        setContenidos(c)
        setContenidoId((actual) => (c.some((x) => String(x.id) === actual) ? actual : ''))
      })
      .catch(() => vigente && setContenidos([]))
    return () => { vigente = false }
  }, [gradoId, areaId])

  useEffect(() => {
    if (!contenidoId) { setPdas([]); setPdaId(''); return }
    let vigente = true
    api.get<ElementoPlan[]>(`/api/catalogos/pdas?contenidoId=${contenidoId}`)
      .then((p) => {
        if (!vigente) return
        setPdas(p)
        setPdaId((actual) => (p.some((x) => String(x.id) === actual) ? actual : ''))
      })
      .catch(() => vigente && setPdas([]))
    return () => { vigente = false }
  }, [contenidoId])

  // Alta: se precarga la clave que sigue a la del reactivo más reciente del banco (opcional: si falla, el campo queda vacío).
  useEffect(() => {
    if (edicion) return
    let vigente = true
    api.get<{ clave: string | null }>('/api/reactivos/siguiente-clave')
      .then((r) => { if (vigente && r.clave) setClave((actual) => actual || r.clave!) })
      .catch(() => {})
    return () => { vigente = false }
  }, [edicion])

  useEffect(() => {
    if (!edicion) return
    let vigente = true
    const carga = juez
      ? api.get<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${asignacionId}`).then((d) => {
          if (!d.editable) throw new Error('La valoración ya está concluida: el instrumento ya no puede editarse.')
          return d.reactivo
        })
      : api.get<ReactivoDetalle>(`/api/reactivos/${id}`)
    carga
      .then((r) => {
        if (!vigente) return
        setClave(r.clave)
        setClaveOriginal(r.clave)
        setAreaId(String(r.areaId))
        // Nulos en los reactivos capturados antes del script 019: el formulario los pedirá al guardar.
        setGradoId(r.gradoId === null ? '' : String(r.gradoId))
        setContenidoId(r.contenidoId === null ? '' : String(r.contenidoId))
        setPdaId(r.pdaId === null ? '' : String(r.pdaId))
        setDescripcion(r.descripcion)
        setArgumentacion(r.argumentacion)
        setDificultad(r.gradoDificultadPropuestoId === null ? '' : String(r.gradoDificultadPropuestoId))
        setImagen(r.imagen)
        setRespuestas(r.respuestas.map((x) => ({ llave: siguienteLlave++, texto: x.texto ?? '', imagen: x.imagen, esCorrecta: x.esCorrecta })))
        setRowVer(r.rowVer)
      })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el reactivo.'))
      .finally(() => vigente && setCargando(false))
    return () => { vigente = false }
  }, [edicion, id, juez, asignacionId])

  useEffect(() => {
    if (!origenId) return
    let vigente = true
    api.get<ReactivoDetalle>(`/api/reactivos/${origenId}`)
      .then((r) => {
        if (!vigente) return
        setOrigenClave(r.clave)
        setAreaId(String(r.areaId))
        setGradoId(r.gradoId === null ? '' : String(r.gradoId))
        setContenidoId(r.contenidoId === null ? '' : String(r.contenidoId))
        setPdaId(r.pdaId === null ? '' : String(r.pdaId))
        setDescripcion(r.descripcion)
        setArgumentacion(r.argumentacion)
        setDificultad(r.gradoDificultadPropuestoId === null ? '' : String(r.gradoDificultadPropuestoId))
        setImagen(r.imagen)
        setRespuestas(r.respuestas.map((x) => ({ llave: siguienteLlave++, texto: x.texto ?? '', imagen: x.imagen, esCorrecta: x.esCorrecta })))
      })
      .catch((e) => vigente && setError(e instanceof Error ? `No se pudo cargar el reactivo de origen: ${e.message}` : 'No se pudo cargar el reactivo de origen.'))
    return () => { vigente = false }
  }, [origenId])

  // RN-01 en vivo: se consulta si la clave está libre medio segundo después de dejar de escribir.
  // El estado se deriva: mientras la respuesta no corresponda a la clave escrita, se muestra "verificando".
  const claveLimpia = clave.trim()
  const estadoClave: EstadoClave =
    !claveLimpia ? 'vacia'
      : claveLimpia === claveOriginal ? 'disponible'
        : verificada?.clave === claveLimpia ? verificada.estado : 'verificando'
  useEffect(() => {
    if (!claveLimpia || claveLimpia === claveOriginal) return
    let vigente = true
    const t = setTimeout(() => {
      api.get<{ disponible: boolean }>(`/api/reactivos/clave-disponible?clave=${encodeURIComponent(claveLimpia)}`)
        .then((r) => vigente && setVerificada({ clave: claveLimpia, estado: r.disponible ? 'disponible' : 'ocupada' }))
        .catch(() => vigente && setVerificada({ clave: claveLimpia, estado: 'sin-verificar' }))
    }, 500)
    return () => { vigente = false; clearTimeout(t) }
  }, [claveLimpia, claveOriginal])

  const cambiarRespuesta = (i: number, parcial: Partial<RespuestaForm>) =>
    setRespuestas((rs) => rs.map((r, j) => (j === i ? { ...r, ...parcial } : r)))

  const correctas = respuestas.filter((r) => r.esCorrecta).length
  // Solo cuentan las respuestas con texto o imagen: dos renglones vacíos no son «2 respuestas capturadas».
  const capturadas = respuestas.filter((x) => x.texto.trim() !== '' || x.imagen).length
  const reglaRespuestas = capturadas >= MIN_RESPUESTAS
  const reglaCorrectas = correctas >= 1

  // ---------- Asistente de IA ----------

  const plan: PlanElegido | null = areaId && gradoId && contenidoId && pdaId
    ? { areaId: Number(areaId), gradoId: Number(gradoId), contenidoId: Number(contenidoId), pdaId: Number(pdaId) }
    : null
  const iaVisible = !edicion && !!iaEstado?.disponible
  const agotadas = !!iaEstado && iaEstado.usadasHoy >= iaEstado.limiteDiario
  const ocupadoIa = pidiendo !== null

  async function pedirIa(clave: string, peticion: () => Promise<SugerenciaReactivo>, aplicar: (s: SugerenciaReactivo) => void) {
    if (ocupadoIa) return
    setPidiendo(clave)
    setErrorIa('')
    try {
      const s = await peticion()
      aplicar(s)
      setIaEstado((e) => (e ? { ...e, usadasHoy: s.usadasHoy, limiteDiario: s.limiteDiario } : e))
    } catch (e) {
      setErrorIa(e instanceof Error ? e.message : 'No se pudo obtener la sugerencia.')
      if (e instanceof ApiError && e.status === 429) setIaEstado((x) => (x ? { ...x, usadasHoy: x.limiteDiario } : x))
    } finally {
      setPidiendo(null)
    }
  }

  /**
   * Sugerencia completa. Lo que el docente ya aceptó, editó o escribió a mano se respeta; solo se reemplazan
   * las piezas pendientes, descartadas o vacías.
   */
  function sugerirTodo() {
    if (!plan) return
    pedirIa('todo', () => iaApi.todo(plan), (s) => {
      setSugerenciaId(s.sugerenciaId)
      if (s.enunciado && enunIa?.estado !== 'aplicada') setEnunIa({ estado: 'pendiente', sugerido: s.enunciado })
      if (s.argumentacion && argIa?.estado !== 'aplicada') setArgIa({ estado: 'pendiente', sugerido: s.argumentacion })
      setRespuestas((rs) => {
        const conservadas = rs.filter((r) => r.ia?.estado === 'aplicada' || (!r.ia && (r.texto.trim() || r.imagen)))
        const yaHayCorrecta = conservadas.some((r) => r.esCorrecta)
        const nuevas = s.respuestas
          .map((x, indice) => ({ x, indice }))
          .filter(({ x }) => !(yaHayCorrecta && x.esCorrecta))
          .slice(0, Math.max(0, Math.max(s.respuestas.length, MIN_RESPUESTAS) - conservadas.length))
          .map(({ x, indice }): RespuestaForm => ({
            ...respuestaVacia(), ia: { estado: 'pendiente', sugerido: x.texto, motivo: x.motivo, esCorrecta: x.esCorrecta, indice },
          }))
        return [...conservadas, ...nuevas].slice(0, MAX_RESPUESTAS)
      })
    })
  }

  function otraArgumentacion() {
    if (!plan || !sugerenciaId) return
    pedirIa('argumentacion', () => iaApi.argumentacion(plan, sugerenciaId), (s) => {
      if (s.argumentacion) setArgIa({ estado: 'pendiente', sugerido: s.argumentacion })
    })
  }

  function otraRespuesta(llave: number) {
    const r = respuestas.find((x) => x.llave === llave)
    if (!plan || !sugerenciaId || r?.ia?.indice === undefined) return
    const indice = r.ia.indice
    pedirIa(`respuesta-${llave}`, () => iaApi.respuesta(plan, sugerenciaId, indice), (s) => {
      if (!s.respuesta) return
      const n = s.respuesta
      setRespuestas((rs) => rs.map((x) => (x.llave === llave
        ? { ...x, texto: '', esCorrecta: false, ia: { estado: 'pendiente', sugerido: n.texto, motivo: n.motivo, esCorrecta: n.esCorrecta, indice } }
        : x)))
    })
  }

  // El campo aún no existe cuando se pulsa «Editar» (se muestra el recuadro de la sugerencia): se busca después de pintar.
  const enfocar = (campo: () => HTMLTextAreaElement | null, intentos = 5) => setTimeout(() => {
    const el = campo()
    if (!el) { if (intentos > 0) enfocar(campo, intentos - 1); return }
    el.focus()
    el.setSelectionRange(el.value.length, el.value.length)
  }, 30)

  /** Al decidir sobre una sugerencia se quitan los avisos de validación que ya no aplican (se recalculan al guardar). */
  const limpiarErrores = (...prefijos: string[]) => { setErrores((e) => Object.fromEntries(Object.entries(e).filter(([k]) => k !== 'ia' && !prefijos.some((p) => k.startsWith(p))))); setError('') }

  function aplicarEnunciado(editar: boolean) {
    if (!enunIa) return
    limpiarErrores('descripcion')
    setDescripcion(enunIa.sugerido)
    setEnunIa({ ...enunIa, estado: 'aplicada' })
    if (editar) enfocar(() => refDescripcion.current)
  }
  function aplicarArgumentacion(editar: boolean) {
    if (!argIa) return
    limpiarErrores('argumentacion')
    setArgumentacion(argIa.sugerido)
    setArgIa({ ...argIa, estado: 'aplicada' })
    if (editar) enfocar(() => refArgumentacion.current)
  }
  function aplicarRespuesta(llave: number, editar: boolean) {
    limpiarErrores('respuestas')
    setRespuestas((rs) => rs.map((x) => (x.llave === llave && x.ia
      ? { ...x, texto: x.ia.sugerido, esCorrecta: !!x.ia.esCorrecta, ia: { ...x.ia, estado: 'aplicada' } }
      : x)))
    if (editar) enfocar(() => document.getElementById(`respuesta-${llave}`) as HTMLTextAreaElement | null)
  }
  const estadoRespuesta = (llave: number, estado: PiezaIa['estado'], limpiar = false) =>
    setRespuestas((rs) => rs.map((x) => (x.llave === llave && x.ia
      ? { ...x, ...(limpiar ? { texto: '', esCorrecta: false } : {}), ia: { ...x.ia, estado } }
      : x)))
  const escribirRespuesta = (llave: number) =>
    setRespuestas((rs) => rs.map((x) => (x.llave === llave ? { ...x, texto: '', esCorrecta: false, ia: undefined } : x)))

  const pendientesRespuestas = respuestas.filter((r) => r.ia?.estado === 'pendiente')
  function decidirPendientes(aceptar: boolean) {
    limpiarErrores('respuestas')
    setRespuestas((rs) => rs.map((x) => (x.ia?.estado === 'pendiente'
      ? aceptar ? { ...x, texto: x.ia.sugerido, esCorrecta: !!x.ia.esCorrecta, ia: { ...x.ia, estado: 'aplicada' } } : { ...x, ia: { ...x.ia, estado: 'descartada' } }
      : x)))
  }

  /** Conteo para el panel lateral y para la Bitácora. */
  const piezasIa: { pieza: string; estado: ResultadoPieza | null }[] = [
    ...(enunIa ? [{ pieza: 'enunciado', estado: resultadoPieza(enunIa, descripcion) }] : []),
    ...(argIa ? [{ pieza: 'argumentacion', estado: resultadoPieza(argIa, argumentacion) }] : []),
    ...respuestas.flatMap((r, i) => (r.ia ? [{ pieza: `respuesta-${letra(i)}`, estado: resultadoPieza(r.ia, r.texto) }] : [])),
  ]
  const conteoIa = (e: ResultadoPieza | null) => piezasIa.filter((p) => p.estado === e).length
  const pendientesIa = conteoIa(null)

  function validar(rs: RespuestaForm[] = respuestas): Record<string, string[]> {
    const e: Record<string, string[]> = {}
    const agregar = (campo: string, mensaje: string) => (e[campo] = [...(e[campo] ?? []), mensaje])
    if (!clave.trim()) agregar('clave', 'La clave es obligatoria.')
    else if (clave.trim().length > MAX_CLAVE) agregar('clave', `La clave admite hasta ${MAX_CLAVE} caracteres.`)
    else if (estadoClave === 'ocupada') agregar('clave', 'Esta clave ya la usa otro reactivo.')
    if (!areaId) agregar('areaId', 'La disciplina es obligatoria.')
    if (!gradoId) agregar('gradoId', 'El grado es obligatorio.')
    if (!contenidoId) agregar('contenidoId', 'El contenido es obligatorio.')
    if (!pdaId) agregar('pdaId', 'El PDA es obligatorio.')
    if (!descripcion.trim()) agregar('descripcion', 'La descripción es obligatoria.')
    if (!argumentacion.trim()) agregar('argumentacion', 'La argumentación es obligatoria.')
    else if (argumentacion.length > MAX_ARGUMENTACION) agregar('argumentacion', `La argumentación admite hasta ${MAX_ARGUMENTACION} caracteres.`)
    if (pendientesIa > 0) agregar('ia', `Revise ${pendientesIa === 1 ? 'la sugerencia pendiente' : `las ${pendientesIa} sugerencias pendientes`} de la IA: acepte, edite o descarte cada una.`)
    if (!reglaRespuestas) agregar('respuestas', `Se requieren al menos ${MIN_RESPUESTAS} respuestas.`)
    if (!reglaCorrectas) agregar('respuestas', 'Marque al menos una respuesta correcta.')
    rs.forEach((r, i) => {
      if (!r.texto.trim() && !r.imagen) agregar(`respuestas[${i}]`, 'La respuesta debe tener texto, imagen o ambos.')
    })
    return e
  }

  /** Guarda y devuelve el reactivo guardado, o null si hubo errores (ya mostrados). */
  async function guardar(): Promise<ReactivoDetalle | null> {
    setError('')
    setConflicto(false)
    // Las tarjetas de respuestas sugeridas que el docente descartó no se envían.
    const efectivas = respuestas.filter((r) => r.ia?.estado !== 'descartada')
    const piezasUsadas = piezasIa.filter((p): p is { pieza: string; estado: ResultadoPieza } => p.estado !== null)
    const locales = validar(efectivas)
    setErrores(locales)
    if (Object.keys(locales).length > 0) {
      setError('Revise los campos marcados.')
      return null
    }
    const cuerpo: ReactivoEntrada = {
      clave: clave.trim(),
      areaId: Number(areaId),
      gradoId: Number(gradoId),
      contenidoId: Number(contenidoId),
      pdaId: Number(pdaId),
      descripcion,
      argumentacion,
      gradoDificultadPropuestoId: dificultad ? Number(dificultad) : null,
      // Al actualizar, la API reemplaza el contenido: lo que no se reenvía se borra.
      imagen: imagen?.contenido ?? null,
      respuestas: efectivas.map((r) => ({ texto: r.texto.trim() || null, imagen: r.imagen?.contenido ?? null, esCorrecta: r.esCorrecta })),
      ...(edicion ? { rowVer } : {}),
      ...(!edicion && origenId && origenClave ? { reactivoOrigenId: origenId } : {}),
    }
    if (efectivas.length !== respuestas.length) setRespuestas(efectivas)
    setEnviando(true)
    try {
      if (juez) return (await api.put<EvaluacionJuezDetalle>(`/api/juez/asignaciones/${asignacionId}/instrumento`, cuerpo)).reactivo
      if (edicion) return await api.put<ReactivoDetalle>(`/api/reactivos/${id}`, cuerpo)
      const creado = await api.post<ReactivoDetalle>('/api/reactivos', cuerpo)
      // Bitácora del uso de IA: qué se aceptó, editó o descartó. Si falla, el reactivo ya quedó guardado.
      if (piezasUsadas.length > 0) await iaApi.resumen(creado.reactivoId, sugerenciaId, piezasUsadas).catch(() => {})
      return creado
    } catch (err) {
      if (err instanceof ApiError) {
        // Concurrencia (RowVer distinto): basta el aviso con "Recargar"; el mensaje de la API diría lo mismo.
        const concurrencia = err.status === 409 && edicion && !(err.errores && 'clave' in err.errores)
        setError(concurrencia ? '' : err.message)
        setErrores(err.errores ?? {})
        setConflicto(concurrencia)
        if (err.status === 409 && !edicion) setVerificada({ clave: cuerpo.clave, estado: 'ocupada' })
      } else setError('No se pudo guardar el reactivo.')
      return null
    } finally {
      setEnviando(false)
    }
  }

  async function enviar(e: FormEvent) {
    e.preventDefault()
    if (await guardar()) navegar(volverA, juez ? { state: { aviso: 'Se guardaron los cambios del instrumento.' } } : undefined)
  }

  async function guardarYEnviar(e: MouseEvent) {
    e.preventDefault()
    if (enviando) return
    const r = await guardar()
    // Un reactivo nuevo o editado queda Registrado: su siguiente paso es la revisión par.
    if (r) navegar('/sbr/asignaciones/revision-par', { state: { reactivos: [[r.reactivoId, r.clave]] } })
  }

  const textoClave: Record<EstadoClave, string> = {
    vacia: 'Clave obligatoria',
    verificando: 'Verificando clave…',
    disponible: 'Clave disponible',
    ocupada: 'Clave ocupada por otro reactivo',
    'sin-verificar': 'No se pudo verificar la clave',
  }
  const okClave = estadoClave === 'disponible' ? true : estadoClave === 'verificando' || estadoClave === 'sin-verificar' ? null : false

  if (cargando) return <><title>{`Editar ${nombre} · Banco de Reactivos`}</title><main style={{ flex: '1 1 0%', padding: '32px 40px' }}>Cargando…</main></>
  if (juez && !rowVer) return <><title>Editar instrumento · Banco de Reactivos</title><main style={{ flex: '1 1 0%', padding: '32px 40px' }}><p role="alert" style={{ color: ROJO }}>{error || 'No se pudo cargar el instrumento.'}</p><Link to={volverA}>Volver a la valoración</Link></main></>

  /** La IA del juez escribe en el formulario; él puede seguir editando antes de guardar. */
  const aplicarIaJuez = {
    enunciado: (t: string) => { limpiarErrores('descripcion'); setDescripcion(t) },
    argumentacion: (t: string) => { limpiarErrores('argumentacion'); setArgumentacion(t) },
    respuesta: (i: number, t: string) => { limpiarErrores('respuestas'); setRespuestas((rs) => rs.map((x, j) => (j === i ? { ...x, texto: t } : x))) },
  }

  return (
    <>
      <title>{`${edicion ? `Editar ${nombre}` : 'Alta de reactivo'} · Banco de Reactivos`}</title>
      <style>{css}</style>
      {iaVisible && <style>{cssIa}</style>}
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}>{juez
  ? <><Link to="/sbr/juez">Mis instrumentos</Link> / <Link to={volverA}>{claveOriginal}</Link> / Editar</>
  : <><Link to="/sbr">Inicio</Link> / <Link to="/sbr/reactivos">Reactivos</Link> / {edicion ? 'Editar' : 'Nuevo'}</>}</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>{edicion ? `Editar ${nombre} ${claveOriginal ?? ''}` : origenId ? 'Registrar variante' : 'Registrar reactivo'}</h2>{origenClave && <p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-az)' }}>Variante de <strong>{origenClave}</strong>: se copió su contenido para que lo modifiques. Quedará ligada en el linaje de ambos.</p>}{juez && <p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-az)' }}>Puedes editar todo el instrumento, también las respuestas. Ya aparece la información actual; la clave no cambia.</p>}</div>
{!juez && <span className="sbr-chip" style={{ background: 'var(--sbr-az-f)', color: 'var(--sbr-az)', fontSize: '13px', padding: '6px 12px' }}>Estatus al guardar: Registrado</span>}</div>
<form noValidate onSubmit={enviar}>
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '20px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>{`1. Datos del ${nombre}`}</h3>
<div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '16px' }}>
<label className="sbr-fld">{`Clave del ${nombre} *`}<input type="text" maxLength={MAX_CLAVE} value={clave} readOnly={juez} disabled={juez} onChange={(e) => setClave(e.target.value)} /><span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>{juez ? 'La clave no cambia.' : 'Única en todo el banco.'}</span><MensajeError m={errores.clave} /></label>
<label className="sbr-fld">Disciplina *<select value={areaId} onChange={(e) => setAreaId(e.target.value)}>{areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}</select><MensajeError m={errores.areaId} /></label>
<label className="sbr-fld">Grado *<select value={gradoId} onChange={(e) => setGradoId(e.target.value)}><option value="">Elija el grado</option>{escolares.map((g) => <option key={g.gradoId} value={g.gradoId}>{g.nombre}</option>)}</select><MensajeError m={errores.gradoId} /></label>
<label className="sbr-fld">Dificultad propuesta<select value={dificultad} onChange={(e) => setDificultad(e.target.value)}><option value="">Sin proponer</option>{grados.map((g) => <option key={g.gradoDificultadId} value={g.gradoDificultadId}>{g.clave ? `${g.clave} · ${g.nombre}` : g.nombre}</option>)}</select><span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>Opcional. Cada juez dictamina la suya al evaluar.</span><MensajeError m={errores.gradoDificultadPropuestoId} /></label>
</div>
<label className="sbr-fld">Contenido del plan analítico *<select value={contenidoId} disabled={!gradoId || !areaId} onChange={(e) => setContenidoId(e.target.value)}><option value="">{!gradoId ? 'Elija primero el grado' : contenidos.length === 0 ? 'No hay contenidos cargados para este grado y disciplina' : 'Elija el contenido'}</option>{contenidos.map((c) => <option key={c.id} value={c.id}>{c.texto}</option>)}</select><span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>Se muestra el texto oficial del plan analítico.</span><MensajeError m={errores.contenidoId} /></label>
<label className="sbr-fld">PDA *<select value={pdaId} disabled={!contenidoId} onChange={(e) => setPdaId(e.target.value)}><option value="">{!contenidoId ? 'Elija primero el contenido' : pdas.length === 0 ? 'Este contenido no tiene PDA cargados' : 'Elija el PDA'}</option>{pdas.map((p) => <option key={p.id} value={p.id}>{p.texto}</option>)}</select>{pdas.find((p) => String(p.id) === pdaId)?.descriptor && <span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>Descriptor: <span className="sc-interp">{pdas.find((p) => String(p.id) === pdaId)!.descriptor}</span></span>}<MensajeError m={errores.pdaId} /></label>
{iaVisible && (
<div className="ia-panel">
<div className="ia-panel-ico"><IcoIa t={22} /></div>
<div style={{ flex: '1 1 300px', fontWeight: 400 }}><strong style={{ color: 'var(--ia-t)', fontSize: '15px' }}>Asistente IA</strong>
<div style={{ fontSize: '13px', color: 'var(--sbr-t2)', marginTop: '2px', lineHeight: 1.45 }}>{plan ? 'Sugiere el enunciado, las respuestas y la argumentación a partir del contenido y el PDA elegidos. Usted decide qué se queda.' : 'Elija grado, contenido y PDA y la IA le sugerirá el enunciado, las respuestas y la argumentación. Usted decide qué se queda.'}</div>
{iaEstado && <div style={{ fontSize: '12px', color: 'var(--sbr-suave)', marginTop: '4px' }}>{agotadas ? `Ya usó las ${iaEstado.limiteDiario} sugerencias de hoy; mañana se renuevan.` : `Le quedan ${iaEstado.limiteDiario - iaEstado.usadasHoy} de ${iaEstado.limiteDiario} sugerencias hoy.`}</div>}</div>
<button type="button" className={`sbr-btn ${sugerenciaId ? 'ia-btn-s' : 'ia-btn'}`} disabled={!plan || ocupadoIa || agotadas} onClick={sugerirTodo}>{pidiendo === 'todo' ? <IcoOtra girando /> : sugerenciaId ? <IcoOtra /> : <IcoIa />}{pidiendo === 'todo' ? 'Generando…' : sugerenciaId ? 'Volver a sugerir' : 'Sugerir con IA'}</button>
{errorIa && <p role="alert" style={{ margin: '0px', flexBasis: '100%', fontSize: '14px', fontWeight: 400, color: ROJO }}>{errorIa}</p>}
</div>)}
{enunIa?.estado === 'pendiente'
  ? <div className="sbr-fld"><span className="ia-lbl"><span>Descripción (enunciado) *</span><ChipIa estado="pendiente" /></span>
<div className="ia-sug"><div className="ia-sug-txt">“{enunIa.sugerido}”</div>
{descripcion.trim() && <span className="ia-motivo">Si la acepta, reemplaza el texto que ya había escrito.</span>}
<BarraSugerencia etiqueta="el enunciado" ocupado={ocupadoIa} girando={pidiendo === 'todo'} aceptar={() => aplicarEnunciado(false)} editar={() => aplicarEnunciado(true)} descartar={() => setEnunIa({ ...enunIa, estado: 'descartada' })} otra={agotadas ? undefined : sugerirTodo} /></div>
<MensajeError m={errores.descripcion} /></div>
  : <label className="sbr-fld"><span className="ia-lbl"><span>Descripción (enunciado) *</span>{enunIa && <ChipIa estado={resultadoPieza(enunIa, descripcion) ?? 'pendiente'} />}</span>
{enunIa?.estado === 'descartada' && <span className="ia-desc">Descartó la sugerencia de la IA: escriba el enunciado aquí. <button type="button" className="sbr-linkbtn" onClick={() => setEnunIa({ ...enunIa, estado: 'pendiente' })}>Deshacer</button></span>}
<textarea ref={refDescripcion} className={enunIa?.estado === 'aplicada' ? (resultadoPieza(enunIa, descripcion) === 'aceptada' ? 'ia-acep' : 'ia-edit') : undefined} rows={5} style={{ resize: 'vertical' }} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} />
{enunIa?.estado === 'aplicada' && <span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>{resultadoPieza(enunIa, descripcion) === 'aceptada' ? 'Aceptó el texto sugerido; puede seguir modificándolo aquí.' : 'Partió de la sugerencia de la IA y la modificó.'} <button type="button" className="sbr-linkbtn" style={{ fontSize: '12px' }} onClick={() => { setDescripcion(''); setEnunIa({ ...enunIa, estado: 'pendiente' }) }}>Volver a la sugerencia</button></span>}
<MensajeError m={errores.descripcion} /></label>}
{argIa?.estado === 'pendiente'
  ? <div className="sbr-fld"><span className="ia-lbl"><span>Argumentación de la respuesta correcta *</span><ChipIa estado="pendiente" /></span>
<div className="ia-sug"><div className="ia-sug-txt">“{argIa.sugerido}”</div>
<BarraSugerencia etiqueta="la argumentación" ocupado={ocupadoIa} girando={pidiendo === 'argumentacion'} aceptar={() => aplicarArgumentacion(false)} editar={() => aplicarArgumentacion(true)} descartar={() => setArgIa({ ...argIa, estado: 'descartada' })} otra={sugerenciaId && !agotadas ? otraArgumentacion : undefined} /></div>
<MensajeError m={errores.argumentacion} /></div>
  : <label className="sbr-fld"><span className="ia-lbl"><span>Argumentación de la respuesta correcta *</span>{argIa && <ChipIa estado={resultadoPieza(argIa, argumentacion) ?? 'pendiente'} />}</span>
{argIa?.estado === 'descartada' && <span className="ia-desc">Descartó la sugerencia de la IA: escriba la argumentación aquí. <button type="button" className="sbr-linkbtn" onClick={() => setArgIa({ ...argIa, estado: 'pendiente' })}>Deshacer</button></span>}
<textarea ref={refArgumentacion} className={argIa?.estado === 'aplicada' ? (resultadoPieza(argIa, argumentacion) === 'aceptada' ? 'ia-acep' : 'ia-edit') : undefined} rows={4} maxLength={MAX_ARGUMENTACION} style={{ resize: 'vertical' }} value={argumentacion} onChange={(e) => setArgumentacion(e.target.value)} /><span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>Por qué la opción marcada es la correcta. Se cifra igual que el enunciado · <span className="sc-interp">{`${argumentacion.length} / ${MAX_ARGUMENTACION}`}</span></span><MensajeError m={errores.argumentacion} /></label>}
<div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}><span style={{ fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Imagen del reactivo (opcional · una por reactivo)</span>
{selectorReactivo.input}
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '16px', alignItems: 'stretch' }}>
<div style={{ width: '220px', height: '150px', borderRadius: '4px', background: 'var(--sbr-chip)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--sbr-suave)', fontSize: '13px', border: '1px solid var(--sbr-borde)', overflow: 'hidden' }}>{imagen ? <img alt="Vista previa de la imagen del reactivo" src={urlImagen(imagen)} style={{ maxWidth: '100%', maxHeight: '100%', display: 'block' }} /> : 'Sin imagen'}</div>
<div style={{ flex: '1 1 240px', display: 'flex', flexDirection: 'column', justifyContent: 'center', gap: '10px' }}>{imagen && <span style={{ fontSize: '14px' }}><strong>{imagen.nombre ?? 'Imagen actual'}</strong> · {kb(imagen)} · {imagen.tipoMime}</span>}
<div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}><button className="sbr-btn sbr-btn-s sbr-ico-mas" style={{ minHeight: '40px' }} type="button" onClick={selectorReactivo.abrir}>{imagen ? 'Reemplazar' : 'Agregar imagen'}</button>{imagen && <button className="sbr-btn sbr-btn-d sbr-ico-borrar" style={{ minHeight: '40px' }} type="button" onClick={() => setImagen(null)}>Quitar imagen</button>}</div>
<span style={{ fontSize: '12px', color: 'var(--sbr-suave)' }}>PNG, JPG o GIF · máximo 5 MB</span><MensajeError m={errores.imagen} /></div>
</div>
</div>
</section>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '18px' }}>
<div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>2. Respuestas</h3><span style={{ fontSize: '14px', color: 'var(--sbr-suave)' }}>Mínimo 2 respuestas y al menos 1 correcta. Cada una lleva texto, imagen o ambos.</span></div>
{pendientesRespuestas.length > 0 && <div className="ia-bar"><button type="button" className="sbr-btn ia-btn-ok ia-sm" disabled={ocupadoIa} onClick={() => decidirPendientes(true)}><IcoOk />{pendientesRespuestas.length === 1 ? 'Aceptar la respuesta pendiente' : `Aceptar las ${pendientesRespuestas.length} respuestas pendientes`}</button><button type="button" className="sbr-btn sbr-btn-d ia-sm" disabled={ocupadoIa} onClick={() => decidirPendientes(false)}><IcoNo />Descartar pendientes</button></div>}
<MensajeError m={errores.respuestas} />
{respuestas.map((r, i) => {
  const eliminar = () => {
    setRespuestas((rs) => rs.filter((_, j) => j !== i))
    // Los errores por respuesta van por índice: al recorrerse las letras ya no corresponden.
    setErrores((e) => Object.fromEntries(Object.entries(e).filter(([k]) => !k.startsWith('respuestas['))))
  }
  const otra = sugerenciaId && !agotadas && r.ia?.indice !== undefined ? () => otraRespuesta(r.llave) : undefined
  if (r.ia?.estado === 'pendiente')
    return <TarjetaSugerida key={r.llave} i={i} ia={r.ia} ocupado={ocupadoIa} girando={pidiendo === `respuesta-${r.llave}`} otra={otra}
      aceptar={() => aplicarRespuesta(r.llave, false)} editar={() => aplicarRespuesta(r.llave, true)} descartar={() => estadoRespuesta(r.llave, 'descartada')} />
  if (r.ia?.estado === 'descartada')
    return <TarjetaDescartada key={r.llave} i={i} ia={r.ia} ocupado={ocupadoIa} girando={pidiendo === `respuesta-${r.llave}`} otra={otra}
      escribir={() => escribirRespuesta(r.llave)} deshacer={() => estadoRespuesta(r.llave, 'pendiente')} quitar={eliminar} />
  return <TarjetaRespuesta key={r.llave} i={i} r={r} errores={errores[`respuestas[${i}]`]} cambiar={(p) => cambiarRespuesta(i, p)} eliminar={eliminar} />
})}
{respuestas.length < MAX_RESPUESTAS && <div><button className="sbr-btn sbr-btn-s" type="button" onClick={() => setRespuestas((rs) => [...rs, respuestaVacia()])}><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeWidth="2.4" viewBox="0 0 24 24" width="18"><path d="M12 5v14M5 12h14" /></svg>Agregar respuesta</button></div>}
</section>
{juez && asignacionId && <RevisionIaJuez asignacionId={Number(asignacionId)} aplicar={aplicarIaJuez} />}
</div>
<aside style={{ flex: '1 1 300px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
{iaVisible && piezasIa.length > 0 && (
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '12px', borderColor: 'var(--ia-b)' }}><h3 style={{ margin: '0px', fontSize: '16px', color: 'var(--ia-t)', display: 'flex', gap: '8px', alignItems: 'center' }}><IcoIa />Sugerencias de IA</h3>
<ul className="ia-cuenta">
<li className="ia-chip-sug">Pendientes <b>{pendientesIa}</b></li>
<li className="ia-chip-ok">Aceptadas <b>{conteoIa('aceptada')}</b></li>
<li className="ia-chip-ed">Editadas <b>{conteoIa('editada')}</b></li>
<li className="ia-chip-no">Descartadas <b>{conteoIa('descartada')}</b></li>
</ul>
<MensajeError m={errores.ia} />
<p style={{ margin: '0px', fontSize: '12px', lineHeight: '1.5', color: 'var(--sbr-t2)' }}>Las sugerencias son un punto de partida: usted es responsable del contenido del reactivo, y los jueces lo evalúan igual que cualquier otro.</p>
</section>)}
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}><h3 style={{ margin: '0px', fontSize: '16px', color: 'var(--sbr-titulo, #004B87)' }}>Validación</h3>
<ul style={{ margin: '0px', padding: '0px', listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '10px', fontSize: '14px' }}>
<Regla ok={okClave}>{textoClave[estadoClave]}</Regla>
{piezasIa.length > 0 && <Regla ok={pendientesIa === 0}>{pendientesIa === 0 ? 'Sugerencias de IA revisadas' : `${pendientesIa} ${pendientesIa === 1 ? 'sugerencia de IA por revisar' : 'sugerencias de IA por revisar'}`}</Regla>}
<Regla ok={reglaRespuestas}>{`${capturadas} ${capturadas === 1 ? 'respuesta capturada' : 'respuestas capturadas'} (mínimo ${MIN_RESPUESTAS})`}</Regla>
<Regla ok={reglaCorrectas}>{`${correctas} ${correctas === 1 ? 'respuesta correcta' : 'respuestas correctas'} (mínimo 1)`}</Regla>
<Regla ok={argumentacion.trim().length > 0}>{argumentacion.trim() ? 'Argumentación capturada' : 'Falta la argumentación'}</Regla>
<Regla ok={!!gradoId && !!contenidoId && !!pdaId}>{!gradoId ? 'Falta el grado' : !contenidoId ? 'Falta el contenido' : !pdaId ? 'Falta el PDA' : 'Grado, contenido y PDA identificados'}</Regla>
<Regla ok={true}>Máximo una imagen por reactivo y por respuesta</Regla>
</ul>
</section>
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '10px', background: 'var(--sbr-tinte)' }}>
<div style={{ display: 'flex', gap: '10px', alignItems: 'center', color: 'var(--sbr-acento)' }}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><rect height="10" rx="2" width="16" x="4" y="11" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></svg><strong style={{ fontSize: '15px' }}>Contenido cifrado</strong></div>
<p style={{ margin: '0px', fontSize: '13px', lineHeight: '1.55', color: 'var(--sbr-t2)' }}>La descripción, la argumentación, el texto de las respuestas y las imágenes se cifran (AES-256-GCM) antes de guardarse. Clave, disciplina, grado, contenido, PDA, dificultad propuesta y respuesta correcta se guardan como metadatos.</p></section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: ROJO }}>{error}</p>}
{conflicto && <p style={{ margin: '0px', padding: '12px 14px', background: 'var(--sbr-av-f)', color: 'var(--sbr-av)', borderRadius: '4px', fontSize: '14px' }}>{`Otra persona modificó este ${nombre} mientras lo editabas.`} <a href="#" onClick={(e) => { e.preventDefault(); window.location.reload() }} style={{ fontWeight: '700' }}>Recargar</a></p>}
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}><button className="sbr-btn sbr-btn-p sbr-ico-ok" type="submit" disabled={enviando}>{enviando ? 'Guardando…' : `Guardar ${nombre}`}</button>{sesion?.rol === 'ADMIN' && <Link className="sbr-btn sbr-btn-s sbr-ico-ok" to="/sbr/asignaciones/revision-par" onClick={guardarYEnviar}>Enviar a revisión par</Link>}<Link className="sbr-btn sbr-btn-g sbr-ico-cerrar" to={volverA}>Cancelar</Link></div>
</aside>
</div>
</form>
</main>
    </>
  )
}
