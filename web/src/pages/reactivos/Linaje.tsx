import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../api'
import { urlImagen } from '../../imagenes'
import type { ContenidoVersion, EventoLinaje, LinajeReactivo, VersionDetalle } from '../../tipos'

const fechaHora = (iso: string) => new Date(iso).toLocaleString('es-MX', { dateStyle: 'medium', timeStyle: 'short' })

const MOTIVOS: Record<string, string> = {
  ALTA: 'Alta', VARIANTE: 'Variante', EDICION: 'Edición', JUEZ: 'Ajuste del juez', INICIAL: 'Versión inicial',
}

const ICONOS: Record<string, string> = {
  ALTA: '✚', VARIANTE: '⑂', VERSION: '✎', ASIGNACION: '→', VALORACION: '✔', CANCELACION: '✖', BAJA: '⏻',
  REAPERTURA: '↺', QUITADO: '−', IA: '✦', EVALUACION: '▤', EVALUACION_CANCELADA: '▢', PILOTAJE: '◔',
}

const letra = (orden: number) => String.fromCharCode(64 + orden)

/** Campos comparables de una versión, como texto, para mostrar lado a lado solo lo que cambió. */
function campos(c: ContenidoVersion): [string, string][] {
  return [
    ['Clave', c.clave],
    ['Disciplina', c.area ?? ''],
    ['Grado', c.grado ?? ''],
    ['Contenido', c.contenido ?? ''],
    ['PDA', c.pda ?? ''],
    ['Dificultad propuesta', c.dificultadPropuesta ?? ''],
    ['Enunciado', c.descripcion],
    ['Imagen', c.imagen ? c.imagen.contenido.slice(0, 64) : ''],
    ...c.respuestas.map((r): [string, string] => [`Respuesta ${letra(r.orden)}`,
      `${r.texto ?? ''}${r.imagen ? ' [imagen]' : ''}${r.esCorrecta ? '  ✔ correcta' : ''}`]),
    ['Argumentación', c.argumentacion],
  ]
}

function VistaContenido({ c }: { c: ContenidoVersion }) {
  return (
    <div className="linaje-contenido">
      <dl className="datos">
        <div><dt>Clave</dt><dd>{c.clave}</dd></div>
        <div><dt>Disciplina</dt><dd>{c.area ?? '—'}</dd></div>
        <div><dt>Grado</dt><dd>{c.grado ?? '—'}</dd></div>
        <div><dt>Dificultad propuesta</dt><dd>{c.dificultadPropuesta ?? '—'}</dd></div>
      </dl>
      {c.contenido && <p><strong>Contenido:</strong> {c.contenido}</p>}
      {c.pda && <p><strong>PDA:</strong> {c.pda}</p>}
      <p className="texto-reactivo">{c.descripcion}</p>
      {c.imagen && <img src={urlImagen(c.imagen)} alt="Imagen del reactivo en esta versión" className="imagen-reactivo" />}
      <ol className="linaje-respuestas" type="A">
        {c.respuestas.map((r) => (
          <li key={r.orden} className={r.esCorrecta ? 'correcta' : undefined}>
            {r.texto}
            {r.imagen && <img src={urlImagen(r.imagen)} alt={`Imagen de la respuesta ${letra(r.orden)}`} className="imagen-reactivo" />}
            {r.esCorrecta && <span className="insignia estatus-3">Correcta</span>}
          </li>
        ))}
      </ol>
      {c.argumentacion && <p><strong>Argumentación:</strong> {c.argumentacion}</p>}
    </div>
  )
}

function Comparacion({ antes, despues }: { antes: VersionDetalle; despues: VersionDetalle }) {
  const a = new Map(campos(antes.contenido))
  const d = new Map(campos(despues.contenido))
  const nombres = [...new Set([...a.keys(), ...d.keys()])]
  const cambios = nombres.filter((n) => (a.get(n) ?? '') !== (d.get(n) ?? ''))
  if (cambios.length === 0) return <p className="suave">Sin diferencias de contenido.</p>
  return (
    <div className="tabla-contenedor">
      <table className="tabla linaje-comparacion">
        <thead>
          <tr><th>Campo</th><th>Versión {antes.version.numeroVersion}</th><th>Versión {despues.version.numeroVersion}</th></tr>
        </thead>
        <tbody>
          {cambios.map((n) => (
            <tr key={n}>
              <th scope="row">{n}</th>
              <td className="antes">{n === 'Imagen' ? (antes.contenido.imagen ? 'Con imagen' : 'Sin imagen') : (a.get(n) || <span className="suave">(no existía)</span>)}</td>
              <td className="despues">{n === 'Imagen' ? (despues.contenido.imagen ? 'Con imagen (otra)' : 'Sin imagen') : (d.get(n) || <span className="suave">(se quitó)</span>)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

function Evento({ e }: { e: EventoLinaje }) {
  return (
    <li className={`linaje-evento tipo-${e.tipo.toLowerCase()}`}>
      <span className="linaje-icono" aria-hidden="true">{ICONOS[e.tipo] ?? '•'}</span>
      <div>
        <div className="linaje-evento-titulo">
          <strong>{e.titulo}</strong>
          {e.examenId && <> · <Link to={`/examenes/${e.examenId}`}>ver evaluación</Link></>}
          {e.reactivoRelacionadoId && <> · <Link to={`/reactivos/${e.reactivoRelacionadoId}`}>ver reactivo</Link></>}
        </div>
        {e.detalle && <div className="linaje-evento-detalle">{e.detalle}</div>}
        <div className="suave linaje-evento-pie">{fechaHora(e.fecha)}{e.usuario && <> · {e.usuario}</>}</div>
      </div>
    </li>
  )
}

/**
 * Linaje del reactivo (script 025): de dónde viene, sus variantes, cada versión completa y lo que le ha pasado.
 * Lo ven el ADMIN y el capturista dueño; el servidor anonimiza a los jueces para el capturista.
 */
export default function Linaje({ reactivoId }: { reactivoId: number }) {
  const [linaje, setLinaje] = useState<LinajeReactivo | null>(null)
  const [error, setError] = useState('')
  const [versiones, setVersiones] = useState<Record<number, VersionDetalle>>({})
  const [abierta, setAbierta] = useState<{ numero: number; modo: 'ver' | 'comparar' } | null>(null)
  const [cargando, setCargando] = useState(false)

  useEffect(() => {
    let vigente = true
    setLinaje(null)
    setVersiones({})
    setAbierta(null)
    api
      .get<LinajeReactivo>(`/api/reactivos/${reactivoId}/linaje`)
      .then((l) => vigente && setLinaje(l))
      .catch((e) => vigente && setError(e instanceof Error ? e.message : 'No se pudo cargar el linaje.'))
    return () => {
      vigente = false
    }
  }, [reactivoId])

  async function version(n: number) {
    if (versiones[n]) return versiones[n]
    const v = await api.get<VersionDetalle>(`/api/reactivos/${reactivoId}/versiones/${n}`)
    setVersiones((x) => ({ ...x, [n]: v }))
    return v
  }

  async function abrir(numero: number, modo: 'ver' | 'comparar') {
    if (abierta?.numero === numero && abierta.modo === modo) return setAbierta(null)
    setCargando(true)
    setError('')
    try {
      await version(numero)
      if (modo === 'comparar') await version(numero - 1)
      setAbierta({ numero, modo })
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo cargar la versión.')
    } finally {
      setCargando(false)
    }
  }

  if (error && !linaje) return <><h2>Linaje del reactivo</h2><p className="error" role="alert">{error}</p></>
  if (!linaje) return <><h2>Linaje del reactivo</h2><p className="suave">Cargando linaje…</p></>

  const eventos = [...linaje.eventos].reverse()   // lo más reciente arriba

  return (
    <>
      <h2>Linaje del reactivo</h2>
      {error && <p className="error" role="alert">{error}</p>}

      <div className="tarjeta linaje-origen">
        {linaje.reactivoOrigenId
          ? <p>Es variante de <Link to={`/reactivos/${linaje.reactivoOrigenId}`}>{linaje.origenClave ?? `reactivo ${linaje.reactivoOrigenId}`}</Link>.</p>
          : <p>Reactivo original (no deriva de otro).</p>}
        {linaje.familia.length > 1 && (
          <>
            <h3>Familia</h3>
            <ul className="linaje-familia">
              {linaje.familia.map((m) => (
                <li key={m.reactivoId} style={{ paddingLeft: `${m.nivel * 1.5}rem` }} className={m.esActual ? 'actual' : undefined}>
                  {m.nivel > 0 && <span aria-hidden="true" className="suave">└ </span>}
                  {m.esActual ? <strong>{m.clave}</strong> : !m.puedeVer ? <span>{m.clave}</span> : <Link to={`/reactivos/${m.reactivoId}`}>{m.clave}</Link>}
                  {' '}<span className="suave">· {m.estatus}{m.esActual ? ' · este reactivo' : ''}</span>
                </li>
              ))}
            </ul>
          </>
        )}
      </div>

      <h3>Versiones</h3>
      {linaje.versiones.length === 0 ? (
        <p className="suave">Aún no tiene versiones guardadas. Se capturó antes de que existiera el linaje: la primera edición guardará la versión inicial.</p>
      ) : (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead>
              <tr><th>Versión</th><th>Motivo</th><th>Ciclo</th><th>Qué cambió</th><th>Quién</th><th>Fecha</th><th></th></tr>
            </thead>
            <tbody>
              {linaje.versiones.map((v) => (
                <tr key={v.numeroVersion}>
                  <td>v{v.numeroVersion}</td>
                  <td><span className="insignia">{MOTIVOS[v.motivo] ?? v.motivo}</span></td>
                  <td>{v.ciclo}</td>
                  <td>{v.resumen ?? <span className="suave">—</span>}</td>
                  <td>{v.usuario}</td>
                  <td>{fechaHora(v.fecha)}</td>
                  <td className="acciones-fila">
                    <button type="button" className="secundario" disabled={cargando} onClick={() => abrir(v.numeroVersion, 'ver')}>Ver</button>
                    {v.numeroVersion > 1 && (
                      <button type="button" className="secundario" disabled={cargando} onClick={() => abrir(v.numeroVersion, 'comparar')}>Comparar con la anterior</button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {abierta && versiones[abierta.numero] && (
        <div className="tarjeta linaje-detalle">
          <div className="encabezado">
            <h3>
              {abierta.modo === 'ver' ? `Versión ${abierta.numero}` : `Cambios de la versión ${abierta.numero - 1} a la ${abierta.numero}`}
            </h3>
            <button type="button" className="secundario" onClick={() => setAbierta(null)}>Cerrar</button>
          </div>
          {abierta.modo === 'ver'
            ? <VistaContenido c={versiones[abierta.numero].contenido} />
            : versiones[abierta.numero - 1] && <Comparacion antes={versiones[abierta.numero - 1]} despues={versiones[abierta.numero]} />}
        </div>
      )}

      <h3>Eventos</h3>
      {eventos.length === 0
        ? <p className="suave">Sin eventos registrados.</p>
        : <ol className="linaje-eventos">{eventos.map((e, i) => <Evento key={i} e={e} />)}</ol>}
    </>
  )
}
