import { useEffect, useRef, useState, type FormEvent, type MouseEvent } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api, ApiError } from '../../api'
import { useAuth } from '../../auth'
import { leerImagen, urlImagen, type ImagenCargada } from '../../imagenes'
import type { Area, ReactivoDetalle, ReactivoEntrada } from '../../tipos'
import css from '../estilos/ReactivoForm.css?inline'

const MIN_RESPUESTAS = 2
const MAX_RESPUESTAS = 20
const MAX_CLAVE = 30
const MAX_TEXTO_RESPUESTA = 1000

/** Imagen en el formulario. `nombre` solo existe para las recién elegidas: la API no guarda el nombre del archivo. */
interface ImagenForm extends ImagenCargada { nombre?: string }

/** `llave` identifica la tarjeta en React aunque se eliminen respuestas de en medio (las letras sí se recorren). */
interface RespuestaForm { llave: number; texto: string; imagen: ImagenForm | null; esCorrecta: boolean }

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
<div style={{ display: 'flex', gap: '16px', alignItems: 'flex-start', padding: '16px', border: '1px solid var(--sbr-borde)', borderRadius: '4px', background: 'var(--sbr-cab)', flexWrap: 'wrap' }}>
<div style={{ width: '40px', height: '40px', borderRadius: '20px', background: 'var(--sbr-prim)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: '700', flex: '0 0 auto' }}><span className="sc-interp">{letra(i)}</span></div>
<div style={{ flex: '1 1 320px', display: 'flex', flexDirection: 'column', gap: '10px', minWidth: '0px' }}>
<label style={{ display: 'flex', flexDirection: 'column', gap: '6px', fontSize: '13px', fontWeight: '700', color: 'var(--sbr-t2)' }}>Texto de la respuesta <span className="sc-interp">{letra(i)}</span><textarea className="sbr-ta" placeholder="Escribe la respuesta (opcional si lleva imagen)" rows={2} maxLength={MAX_TEXTO_RESPUESTA} value={r.texto} onChange={(e) => cambiar({ texto: e.target.value })} /><MensajeError m={errorImagen ? [...(errores ?? []), errorImagen] : errores} /></label>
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
 */
export default function ReactivoFormulario() {
  const { id } = useParams()
  const edicion = id !== undefined
  const navegar = useNavigate()
  const { sesion } = useAuth()

  const [areas, setAreas] = useState<Area[]>([])
  const [clave, setClave] = useState('')
  const [claveOriginal, setClaveOriginal] = useState<string | null>(null)
  const [verificada, setVerificada] = useState<{ clave: string; estado: 'disponible' | 'ocupada' | 'sin-verificar' } | null>(null)
  const [areaId, setAreaId] = useState('')
  const [descripcion, setDescripcion] = useState('')
  const [imagen, setImagen] = useState<ImagenForm | null>(null)
  const [respuestas, setRespuestas] = useState<RespuestaForm[]>([respuestaVacia(), respuestaVacia()])
  const [rowVer, setRowVer] = useState<string | undefined>()

  const [cargando, setCargando] = useState(edicion)
  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState('')
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [conflicto, setConflicto] = useState(false)

  const selectorReactivo = useSelectorImagen(
    (img) => { setErrores((e) => ({ ...e, imagen: [] })); setImagen(img) },
    (m) => setErrores((e) => ({ ...e, imagen: [m] })),
  )

  useEffect(() => {
    api.get<Area[]>('/api/catalogos/areas').then((a) => {
      setAreas(a)
      setAreaId((actual) => actual || (a[0] ? String(a[0].areaId) : ''))   // como el diseño: la primera área viene elegida
    }).catch(() => setAreas([]))
  }, [])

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
    api.get<ReactivoDetalle>(`/api/reactivos/${id}`)
      .then((r) => {
        if (!vigente) return
        setClave(r.clave)
        setClaveOriginal(r.clave)
        setAreaId(String(r.areaId))
        setDescripcion(r.descripcion)
        setImagen(r.imagen)
        setRespuestas(r.respuestas.map((x) => ({ llave: siguienteLlave++, texto: x.texto ?? '', imagen: x.imagen, esCorrecta: x.esCorrecta })))
        setRowVer(r.rowVer)
      })
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el reactivo.'))
      .finally(() => vigente && setCargando(false))
    return () => { vigente = false }
  }, [edicion, id])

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
  const reglaRespuestas = respuestas.length >= MIN_RESPUESTAS
  const reglaCorrectas = correctas >= 1

  function validar(): Record<string, string[]> {
    const e: Record<string, string[]> = {}
    const agregar = (campo: string, mensaje: string) => (e[campo] = [...(e[campo] ?? []), mensaje])
    if (!clave.trim()) agregar('clave', 'La clave es obligatoria.')
    else if (clave.trim().length > MAX_CLAVE) agregar('clave', `La clave admite hasta ${MAX_CLAVE} caracteres.`)
    else if (estadoClave === 'ocupada') agregar('clave', 'Esta clave ya la usa otro reactivo.')
    if (!areaId) agregar('areaId', 'El área es obligatoria.')
    if (!descripcion.trim()) agregar('descripcion', 'La descripción es obligatoria.')
    if (!reglaRespuestas) agregar('respuestas', `Se requieren al menos ${MIN_RESPUESTAS} respuestas.`)
    if (!reglaCorrectas) agregar('respuestas', 'Marque al menos una respuesta correcta.')
    respuestas.forEach((r, i) => {
      if (!r.texto.trim() && !r.imagen) agregar(`respuestas[${i}]`, 'La respuesta debe tener texto, imagen o ambos.')
    })
    return e
  }

  /** Guarda y devuelve el reactivo guardado, o null si hubo errores (ya mostrados). */
  async function guardar(): Promise<ReactivoDetalle | null> {
    setError('')
    setConflicto(false)
    const locales = validar()
    setErrores(locales)
    if (Object.keys(locales).length > 0) {
      setError('Revise los campos marcados.')
      return null
    }
    const cuerpo: ReactivoEntrada = {
      clave: clave.trim(),
      areaId: Number(areaId),
      descripcion,
      // Al actualizar, la API reemplaza el contenido: lo que no se reenvía se borra.
      imagen: imagen?.contenido ?? null,
      respuestas: respuestas.map((r) => ({ texto: r.texto.trim() || null, imagen: r.imagen?.contenido ?? null, esCorrecta: r.esCorrecta })),
      ...(edicion ? { rowVer } : {}),
    }
    setEnviando(true)
    try {
      return edicion
        ? await api.put<ReactivoDetalle>(`/api/reactivos/${id}`, cuerpo)
        : await api.post<ReactivoDetalle>('/api/reactivos', cuerpo)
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
    if (await guardar()) navegar('/sbr/reactivos')
  }

  async function guardarYEnviar(e: MouseEvent) {
    e.preventDefault()
    if (enviando) return
    const r = await guardar()
    if (r) navegar('/sbr/asignaciones', { state: { reactivos: [[r.reactivoId, r.clave]] } })
  }

  const textoClave: Record<EstadoClave, string> = {
    vacia: 'Clave obligatoria',
    verificando: 'Verificando clave…',
    disponible: 'Clave disponible',
    ocupada: 'Clave ocupada por otro reactivo',
    'sin-verificar': 'No se pudo verificar la clave',
  }
  const okClave = estadoClave === 'disponible' ? true : estadoClave === 'verificando' || estadoClave === 'sin-verificar' ? null : false

  if (cargando) return <><title>Editar reactivo · Banco de Reactivos</title><main style={{ flex: '1 1 0%', padding: '32px 40px' }}>Cargando…</main></>

  return (
    <>
      <title>{`${edicion ? 'Editar reactivo' : 'Alta de reactivo'} · Banco de Reactivos`}</title>
      <style>{css}</style>
<main style={{ flex: '1 1 0%', width: '100%', maxWidth: '1280px', margin: '0px auto', padding: '32px 40px 56px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-end', gap: '16px' }}>
<div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}><p style={{ margin: '0px', fontSize: '14px', color: 'var(--sbr-suave)' }}><Link to="/sbr">Inicio</Link> / <Link to="/sbr/reactivos">Reactivos</Link> / {edicion ? 'Editar' : 'Nuevo'}</p><h2 style={{ margin: '0px', fontSize: '24px', color: 'var(--sbr-titulo, #004B87)' }}>{edicion ? `Editar reactivo ${claveOriginal ?? ''}` : 'Registrar reactivo'}</h2></div>
<span className="sbr-chip" style={{ background: 'var(--sbr-az-f)', color: 'var(--sbr-az)', fontSize: '13px', padding: '6px 12px' }}>Estatus al guardar: Registrado</span></div>
<form noValidate onSubmit={enviar}>
<div style={{ display: 'flex', flexWrap: 'wrap', gap: '24px', alignItems: 'flex-start' }}>
<div style={{ flex: '999 1 600px', minWidth: '0px', display: 'flex', flexDirection: 'column', gap: '24px' }}>
<section className="sbr-card" style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '20px' }}><h3 style={{ margin: '0px', fontSize: '18px', color: 'var(--sbr-titulo, #004B87)' }}>1. Datos del reactivo</h3>
<div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '16px' }}>
<label className="sbr-fld">Clave del reactivo *<input type="text" maxLength={MAX_CLAVE} value={clave} onChange={(e) => setClave(e.target.value)} /><span style={{ fontWeight: '400', color: 'var(--sbr-suave)', fontSize: '12px' }}>Única en todo el banco.</span><MensajeError m={errores.clave} /></label>
<label className="sbr-fld">Área de conocimiento *<select value={areaId} onChange={(e) => setAreaId(e.target.value)}>{areas.map((a) => <option key={a.areaId} value={a.areaId}>{a.nombre}</option>)}</select><MensajeError m={errores.areaId} /></label>
</div>
<label className="sbr-fld">Descripción (enunciado) *<textarea rows={5} style={{ resize: 'vertical' }} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} /><MensajeError m={errores.descripcion} /></label>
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
<MensajeError m={errores.respuestas} />
{respuestas.map((r, i) => (
  <TarjetaRespuesta key={r.llave} i={i} r={r} errores={errores[`respuestas[${i}]`]}
    cambiar={(p) => cambiarRespuesta(i, p)}
    eliminar={() => {
      setRespuestas((rs) => rs.filter((_, j) => j !== i))
      // Los errores por respuesta van por índice: al recorrerse las letras ya no corresponden.
      setErrores((e) => Object.fromEntries(Object.entries(e).filter(([k]) => !k.startsWith('respuestas['))))
    }} />
))}
{respuestas.length < MAX_RESPUESTAS && <div><button className="sbr-btn sbr-btn-s" type="button" onClick={() => setRespuestas((rs) => [...rs, respuestaVacia()])}><svg aria-hidden="true" fill="none" height="18" stroke="currentColor" strokeLinecap="round" strokeWidth="2.4" viewBox="0 0 24 24" width="18"><path d="M12 5v14M5 12h14" /></svg>Agregar respuesta</button></div>}
</section>
</div>
<aside style={{ flex: '1 1 300px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '14px' }}><h3 style={{ margin: '0px', fontSize: '16px', color: 'var(--sbr-titulo, #004B87)' }}>Validación</h3>
<ul style={{ margin: '0px', padding: '0px', listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '10px', fontSize: '14px' }}>
<Regla ok={okClave}>{textoClave[estadoClave]}</Regla>
<Regla ok={reglaRespuestas}>{`${respuestas.length} ${respuestas.length === 1 ? 'respuesta capturada' : 'respuestas capturadas'} (mínimo 2)`}</Regla>
<Regla ok={reglaCorrectas}>{`${correctas} ${correctas === 1 ? 'respuesta correcta' : 'respuestas correctas'} (mínimo 1)`}</Regla>
<Regla ok={true}>Máximo una imagen por reactivo y por respuesta</Regla>
</ul>
</section>
<section className="sbr-card" style={{ padding: '20px', display: 'flex', flexDirection: 'column', gap: '10px', background: 'var(--sbr-tinte)' }}>
<div style={{ display: 'flex', gap: '10px', alignItems: 'center', color: 'var(--sbr-acento)' }}><svg aria-hidden="true" fill="none" height="20" stroke="currentColor" strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" viewBox="0 0 24 24" width="20"><rect height="10" rx="2" width="16" x="4" y="11" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></svg><strong style={{ fontSize: '15px' }}>Contenido cifrado</strong></div>
<p style={{ margin: '0px', fontSize: '13px', lineHeight: '1.55', color: 'var(--sbr-t2)' }}>La descripción, el texto de las respuestas y las imágenes se cifran (AES-256-GCM) antes de guardarse. Clave, área y respuesta correcta se guardan como metadatos.</p></section>
{error && <p role="alert" style={{ margin: '0px', fontSize: '14px', color: ROJO }}>{error}</p>}
{conflicto && <p style={{ margin: '0px', padding: '12px 14px', background: 'var(--sbr-av-f)', color: 'var(--sbr-av)', borderRadius: '4px', fontSize: '14px' }}>Otra persona modificó este reactivo mientras lo editabas. <a href="#" onClick={(e) => { e.preventDefault(); window.location.reload() }} style={{ fontWeight: '700' }}>Recargar</a></p>}
<div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}><button className="sbr-btn sbr-btn-p sbr-ico-ok" type="submit" disabled={enviando}>{enviando ? 'Guardando…' : 'Guardar reactivo'}</button>{sesion?.rol === 'ADMIN' && <Link className="sbr-btn sbr-btn-s sbr-ico-ok" to="/sbr/asignaciones" onClick={guardarYEnviar}>Asignar jueces</Link>}<Link className="sbr-btn sbr-btn-g sbr-ico-cerrar" to="/sbr/reactivos">Cancelar</Link></div>
</aside>
</div>
</form>
</main>
    </>
  )
}
