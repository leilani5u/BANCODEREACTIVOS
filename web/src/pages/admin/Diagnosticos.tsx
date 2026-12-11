import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { api, descargar, detalleError } from '../../api'
import { fechaCorta } from '../../fechas'
import type { ExamenResumen, GradoEscolar, Pagina } from '../../tipos'

interface DiagnosticoResumen {
  diagnosticoId: number
  nombre: string
  ciclo: string
  fechaCarga: string
  items: number
  gradosConItems: number
  revisar: number
  descartar: number
}

interface ResultadoCarga {
  diagnosticoId: number
  alumnos: number
  items: number
  alfaGrado: number | null
  revisar: number
  descartar: number
  avisos: string[]
}

/** Contenido del archivo en base64, sin el prefijo data:. */
function leerBase64(archivo: File): Promise<string> {
  return new Promise((resolver, rechazar) => {
    const lector = new FileReader()
    lector.onload = () => resolver(String(lector.result).split(',')[1] ?? '')
    lector.onerror = () => rechazar(new Error('No se pudo leer el archivo.'))
    lector.readAsDataURL(archivo)
  })
}

/**
 * Diagnóstico de pilotaje. Reunión 19/11/2026: descargar el archivo del área "ya llenado" (reactivo, contenido, PDA,
 * elaborador, dificultad y dictamen). Reunión 03/12/2026: además, cargar la base de respuestas del pilotaje y que el
 * sistema calcule los indicadores que hoy salen de SPSS y R (la parte IRT queda pendiente del script del área).
 */
export default function Diagnosticos() {
  const [lista, setLista] = useState<DiagnosticoResumen[] | null>(null)
  const [error, setError] = useState('')
  const [bajando, setBajando] = useState<number | null>(null)

  const [abierto, setAbierto] = useState(false)
  const [grados, setGrados] = useState<GradoEscolar[]>([])
  const [examenes, setExamenes] = useState<ExamenResumen[]>([])
  const [nombre, setNombre] = useState('')
  const [ciclo, setCiclo] = useState(String(new Date().getFullYear()))
  const [gradoId, setGradoId] = useState('')
  const [examenId, setExamenId] = useState('')
  const [archivo, setArchivo] = useState<File | null>(null)
  const [errores, setErrores] = useState<Record<string, string[]>>({})
  const [errorForm, setErrorForm] = useState('')
  const [calculando, setCalculando] = useState(false)
  const [resultado, setResultado] = useState<ResultadoCarga | null>(null)

  const cargar = useCallback(() => api.get<DiagnosticoResumen[]>('/api/admin/diagnosticos').then(setLista), [])

  useEffect(() => {
    cargar().catch((e) => setError(detalleError(e, 'No se pudo cargar los diagnósticos.').mensaje))
  }, [cargar])

  useEffect(() => {
    if (!abierto) return
    api.get<GradoEscolar[]>('/api/catalogos/grados').then((g) => setGrados([...g].sort((a, b) => a.orden - b.orden))).catch(() => setGrados([]))
    api.get<Pagina<ExamenResumen>>('/api/examenes?tamano=100').then((p) => setExamenes(p.items)).catch(() => setExamenes([]))
  }, [abierto])

  async function bajar(d: { diagnosticoId: number; ciclo: string }) {
    setError('')
    setBajando(d.diagnosticoId)
    try {
      await descargar(`/api/admin/diagnosticos/${d.diagnosticoId}/exportar`, `Diagnostico_Pilotaje_${d.ciclo}.xlsx`)
    } catch (e) {
      setError(detalleError(e, 'No se pudo descargar el diagnóstico.').mensaje)
    } finally {
      setBajando(null)
    }
  }

  async function calcular(e: FormEvent) {
    e.preventDefault()
    setErrores({})
    setErrorForm('')
    setResultado(null)
    const faltan: Record<string, string[]> = {}
    if (!nombre.trim()) faltan.nombre = ['El nombre es obligatorio.']
    if (!ciclo.trim()) faltan.ciclo = ['El ciclo es obligatorio.']
    if (!gradoId) faltan.gradoId = ['Elija el grado.']
    if (!archivo) faltan.archivo = ['Adjunte la base de respuestas.']
    if (Object.keys(faltan).length) { setErrores(faltan); return }
    setCalculando(true)
    try {
      const r = await api.post<ResultadoCarga>('/api/admin/diagnosticos/calcular', {
        nombre: nombre.trim(), ciclo: ciclo.trim(), gradoId: Number(gradoId),
        examenId: examenId ? Number(examenId) : null, nombreArchivo: archivo!.name, archivo: await leerBase64(archivo!),
      })
      setResultado(r)
      setNombre('')
      setArchivo(null)
      await cargar()
    } catch (err) {
      const d = detalleError(err, 'No se pudo calcular el diagnóstico.')
      setErrores(Object.fromEntries(Object.entries(d.errores).map(([k, v]) => [k.charAt(0).toLowerCase() + k.slice(1), v])))
      setErrorForm(d.mensaje)
    } finally {
      setCalculando(false)
    }
  }

  const msg = (c: string) => errores[c]?.map((m) => <p key={m} className="error" role="alert">{m}</p>)

  return (
    <div>
      <div className="encabezado">
        <p className="suave">
          Cargue la base de respuestas del pilotaje y el sistema calcula los indicadores por ítem y el alfa de Cronbach. El
          Excel trae una hoja por grado con las columnas del archivo del área y, en verde, las que agrega el sistema:
          reactivo, contenido, PDA, dificultad y dictamen. La hoja «Criterios» explica cada regla.
        </p>
        {!abierto && <button type="button" onClick={() => { setAbierto(true); setResultado(null) }}>Cargar respuestas</button>}
      </div>

      {abierto && (
        <form className="tarjeta formulario-ancho" onSubmit={calcular} noValidate>
          <h2>Calcular diagnóstico desde la base de respuestas</h2>
          <div className="fila">
            <label>Nombre del diagnóstico<input id="diag-nombre" value={nombre} maxLength={150} placeholder="Pilotaje RIMA 2027 · 6.º primaria" onChange={(e) => setNombre(e.target.value)} />{msg('nombre')}</label>
            <label>Ciclo<input id="diag-ciclo" value={ciclo} maxLength={20} onChange={(e) => setCiclo(e.target.value)} />{msg('ciclo')}</label>
          </div>
          <div className="fila">
            <label>Grado<select id="diag-grado" value={gradoId} onChange={(e) => setGradoId(e.target.value)}><option value="">Elija el grado</option>{grados.map((g) => <option key={g.gradoId} value={g.gradoId}>{g.nombre}</option>)}</select>{msg('gradoId')}</label>
            <label>Cuadernillo aplicado (opcional)<select id="diag-examen" value={examenId} onChange={(e) => setExamenId(e.target.value)}><option value="">Sin ligar a una evaluación</option>{examenes.map((x) => <option key={x.examenId} value={x.examenId}>{x.clave} · {x.nombre}</option>)}</select>{msg('examenId')}</label>
          </div>
          <label>Base de respuestas (.xlsx o .csv)<input id="diag-archivo" type="file" accept=".xlsx,.csv" onChange={(e) => setArchivo(e.target.files?.[0] ?? null)} />{msg('archivo')}</label>
          <div className="suave" style={{ fontSize: '14px', lineHeight: 1.55 }}>
            <strong>Formato:</strong> una fila por alumno y una columna por ítem con el nombre del archivo del área (MAT_21, ESP_10, CIE_3).
            Las celdas llevan la opción marcada (A, B, C, D) o ya calificada (1 / 0); 9 o vacío es «sin respuesta» y no cuenta en ese ítem.
            Una fila con <code>CLAVE</code> en la primera columna trae la respuesta correcta; si no viene, se toma del cuadernillo elegido.
            Las demás columnas (folio, escuela) se ignoran. La parte IRT (irt_dif, irt_disc) queda pendiente del script de R del área.
          </div>
          {errorForm && <p className="error" role="alert">{errorForm}</p>}
          <div className="acciones">
            <button type="submit" disabled={calculando}>{calculando ? 'Calculando…' : 'Calcular diagnóstico'}</button>
            <button type="button" className="secundario" onClick={() => { setAbierto(false); setErrores({}); setErrorForm('') }}>Cerrar</button>
          </div>
        </form>
      )}

      {resultado && (
        <div className="tarjeta" role="status" style={{ borderLeft: '4px solid #2e7d4f' }}>
          <h2 style={{ marginTop: 0 }}>Diagnóstico calculado</h2>
          <p>
            {resultado.alumnos} alumnos · {resultado.items} ítems · alfa de Cronbach del grado{' '}
            <strong>{resultado.alfaGrado === null ? 'no calculable' : resultado.alfaGrado.toFixed(3)}</strong> ·{' '}
            {resultado.revisar} a revisar · {resultado.descartar} a descartar.
          </p>
          <ul className="suave">{resultado.avisos.map((a) => <li key={a}>{a}</li>)}</ul>
          <button type="button" disabled={bajando !== null} onClick={() => bajar({ diagnosticoId: resultado.diagnosticoId, ciclo })}>Descargar Excel</button>
        </div>
      )}

      {error && <p className="error" role="alert">{error}</p>}
      {!lista && !error && <p className="suave">Cargando…</p>}
      {lista && lista.length === 0 && <p className="suave">Aún no hay diagnósticos de pilotaje cargados.</p>}
      {lista && lista.length > 0 && (
        <div className="tabla-contenedor">
          <table className="tabla">
            <thead>
              <tr><th>Diagnóstico</th><th>Ciclo</th><th>Cargado</th><th>Grados</th><th>Ítems</th><th>Revisar</th><th>Descartar</th><th></th></tr>
            </thead>
            <tbody>
              {lista.map((d) => (
                <tr key={d.diagnosticoId}>
                  <td>{d.nombre}</td>
                  <td>{d.ciclo}</td>
                  <td>{fechaCorta(d.fechaCarga)}</td>
                  <td>{d.gradosConItems}</td>
                  <td>{d.items}</td>
                  <td>{d.revisar}</td>
                  <td>{d.descartar}</td>
                  <td>
                    <button type="button" disabled={bajando !== null} onClick={() => bajar(d)}>
                      {bajando === d.diagnosticoId ? 'Descargando…' : 'Descargar Excel'}
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}
