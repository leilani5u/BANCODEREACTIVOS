using System.Text;
using System.Text.Json;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using BancoReactivos.Cifrado;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Reactivos;

// =====================================================================
// Linaje de reactivos (script 025, decisión del área del 10/12/2026):
// de dónde viene un reactivo (variantes), por qué versiones pasó y qué le
// ocurrió (asignaciones, valoraciones, evaluaciones, pilotaje, bajas).
// Lo ven el ADMIN y el capturista dueño. El juez NO: no debe saber quién
// escribió el reactivo. Para el capturista los jueces aparecen como
// "Juez 1", "Juez 2"… (en el orden en que se les asignó).
// =====================================================================

// ---------- Salida ----------

/// <summary>
/// Copia completa del contenido de un reactivo en una versión. Guarda los NOMBRES de la clasificación tal como
/// eran en ese momento (un catálogo renombrado después no cambia la historia). Se guarda cifrada.
/// </summary>
public sealed record ContenidoVersion
{
    public string Clave { get; init; } = "";
    public int AreaId { get; init; }
    public string? Area { get; init; }
    public int? GradoId { get; init; }
    public string? Grado { get; init; }
    public int? ContenidoId { get; init; }
    public string? Contenido { get; init; }
    public int? PdaId { get; init; }
    public string? Pda { get; init; }
    public byte? GradoDificultadPropuestoId { get; init; }
    public string? DificultadPropuesta { get; init; }
    public string Descripcion { get; init; } = "";
    public string Argumentacion { get; init; } = "";
    public ImagenSalida? Imagen { get; init; }
    public List<RespuestaSalida> Respuestas { get; init; } = [];
}

public sealed class VersionReactivo
{
    public int NumeroVersion { get; set; }
    public short Ciclo { get; set; }
    /// <summary>ALTA, VARIANTE, EDICION, JUEZ o INICIAL.</summary>
    public string Motivo { get; set; } = "";
    /// <summary>Campos que cambiaron respecto a la versión anterior (sin contenido).</summary>
    public string? Resumen { get; set; }
    public string Usuario { get; set; } = "";
    public DateTime Fecha { get; set; }
}

public sealed class VersionDetalle
{
    public VersionReactivo Version { get; set; } = new();
    public ContenidoVersion Contenido { get; set; } = new();
}

public sealed class EventoLinaje
{
    public DateTime Fecha { get; set; }
    /// <summary>VERSION, ALTA, VARIANTE, ASIGNACION, CANCELACION, VALORACION, EVALUACION, EVALUACION_CANCELADA,
    /// QUITADO, PILOTAJE, BAJA, REAPERTURA, IA.</summary>
    public string Tipo { get; set; } = "";
    public string Titulo { get; set; } = "";
    public string? Detalle { get; set; }
    public string? Usuario { get; set; }
    public int? NumeroVersion { get; set; }
    public int? ExamenId { get; set; }
    public int? ReactivoRelacionadoId { get; set; }
}

public sealed class MiembroFamilia
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public string Estatus { get; set; } = "";
    public int? ReactivoOrigenId { get; set; }
    public int Nivel { get; set; }
    public bool EsActual { get; set; }
    /// <summary>Si el usuario puede abrir ese reactivo (el capturista solo abre los suyos).</summary>
    public bool PuedeVer { get; set; }
}

public sealed class LinajeReactivo
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public int? ReactivoOrigenId { get; set; }
    public string? OrigenClave { get; set; }
    public List<MiembroFamilia> Familia { get; set; } = [];
    public List<VersionReactivo> Versiones { get; set; } = [];
    public List<EventoLinaje> Eventos { get; set; } = [];
}

// ---------- Versiones: armar, cifrar, comparar ----------

/// <summary>Nombres de la clasificación en el momento de guardar una versión.</summary>
internal sealed class NombresClasificacion
{
    public string? Area { get; set; }
    public string? Grado { get; set; }
    public string? Contenido { get; set; }
    public string? Pda { get; set; }
    public string? Dificultad { get; set; }
}

internal sealed class VersionFila
{
    public int NumeroVersion { get; set; }
    public byte[] ContenidoCifrado { get; set; } = [];
    public byte[] ContenidoHmac { get; set; } = [];
}

internal static class VersionesReactivo
{
    public const string Alta = "ALTA", Variante = "VARIANTE", Edicion = "EDICION", Juez = "JUEZ", Inicial = "INICIAL";
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    public static ContenidoVersion Desde(ReactivoEntrada e, NombresClasificacion n) => new()
    {
        Clave = e.Clave.Trim(), AreaId = e.AreaId, Area = n.Area,
        GradoId = e.GradoId, Grado = n.Grado, ContenidoId = e.ContenidoId, Contenido = n.Contenido, PdaId = e.PdaId, Pda = n.Pda,
        GradoDificultadPropuestoId = e.GradoDificultadPropuestoId, DificultadPropuesta = n.Dificultad,
        Descripcion = e.Descripcion, Argumentacion = e.Argumentacion,
        Imagen = e.Imagen is { Length: > 0 } img ? new ImagenSalida { TipoMime = ImagenValidador.TipoMime(img) ?? "", Contenido = img } : null,
        Respuestas = e.Respuestas.Select((r, i) => new RespuestaSalida
        {
            Orden = i + 1,
            Texto = string.IsNullOrWhiteSpace(r.Texto) ? null : r.Texto,
            EsCorrecta = r.EsCorrecta,
            Imagen = r.Imagen is { Length: > 0 } ri ? new ImagenSalida { TipoMime = ImagenValidador.TipoMime(ri) ?? "", Contenido = ri } : null,
        }).ToList(),
    };

    public static ContenidoVersion Desde(ReactivoDetalle d, NombresClasificacion n) => new()
    {
        Clave = d.Clave, AreaId = d.AreaId, Area = d.Area,
        GradoId = d.GradoId, Grado = d.Grado, ContenidoId = d.ContenidoId, Contenido = d.Contenido, PdaId = d.PdaId, Pda = d.Pda,
        GradoDificultadPropuestoId = d.GradoDificultadPropuestoId, DificultadPropuesta = n.Dificultad,
        Descripcion = d.Descripcion, Argumentacion = d.Argumentacion, Imagen = d.Imagen, Respuestas = d.Respuestas,
    };

    public static async Task<(byte[] Cifrado, byte[] Hmac)> ProtegerAsync(IServicioCifrado cifrado, ClaveDatos clave,
        ContenidoVersion c, CancellationToken ct)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(c, Json);
        var hmac = await cifrado.CalcularHmacAsync(bytes, CampoCifrado.ReactivoVersion, ct);
        return (cifrado.Cifrar(clave, bytes, CampoCifrado.ReactivoVersion), hmac);
    }

    public static ContenidoVersion Leer(IServicioCifrado cifrado, ClaveDatos clave, byte[] contenidoCifrado) =>
        JsonSerializer.Deserialize<ContenidoVersion>(cifrado.Descifrar(clave, contenidoCifrado, CampoCifrado.ReactivoVersion), Json)
        ?? throw new ContenidoAlteradoException("La versión guardada no se pudo leer.");

    /// <summary>Nombres de los campos que cambiaron ("Enunciado, Respuesta B"). Nunca incluye contenido.</summary>
    public static string? Resumen(ContenidoVersion? antes, ContenidoVersion despues)
    {
        if (antes is null) return null;
        var cambios = new List<string>();
        if (antes.Clave != despues.Clave) cambios.Add("Clave");
        if (antes.AreaId != despues.AreaId || antes.GradoId != despues.GradoId
            || antes.ContenidoId != despues.ContenidoId || antes.PdaId != despues.PdaId) cambios.Add("Clasificación");
        if (antes.GradoDificultadPropuestoId != despues.GradoDificultadPropuestoId) cambios.Add("Dificultad propuesta");
        if (antes.Descripcion != despues.Descripcion) cambios.Add("Enunciado");
        if (!MismaImagen(antes.Imagen, despues.Imagen)) cambios.Add("Imagen");
        if (antes.Argumentacion != despues.Argumentacion) cambios.Add("Argumentación");

        var n = Math.Max(antes.Respuestas.Count, despues.Respuestas.Count);
        for (var i = 0; i < n; i++)
        {
            var a = antes.Respuestas.ElementAtOrDefault(i);
            var b = despues.Respuestas.ElementAtOrDefault(i);
            var letra = (char)('A' + i);
            if (a is null) cambios.Add($"Respuesta {letra} (nueva)");
            else if (b is null) cambios.Add($"Respuesta {letra} (quitada)");
            else if (a.Texto != b.Texto || !MismaImagen(a.Imagen, b.Imagen)) cambios.Add($"Respuesta {letra}");
        }
        var correctaAntes = string.Join(",", antes.Respuestas.Select((r, i) => r.EsCorrecta ? i : -1).Where(i => i >= 0));
        var correctaDespues = string.Join(",", despues.Respuestas.Select((r, i) => r.EsCorrecta ? i : -1).Where(i => i >= 0));
        if (correctaAntes != correctaDespues) cambios.Add("Respuesta correcta");

        if (cambios.Count == 0) return null;
        var texto = string.Join(", ", cambios);
        return texto.Length <= 400 ? texto : texto[..397] + "…";
    }

    private static bool MismaImagen(ImagenSalida? a, ImagenSalida? b) =>
        a is null ? b is null : b is not null && a.Contenido.AsSpan().SequenceEqual(b.Contenido);
}

// ---------- Consulta del linaje ----------

internal sealed class LinajeServicio(FabricaConexiones fabrica, IServicioCifrado cifrado, IUsuarioActual usuario)
{
    private const int MaxFamilia = 200;

    private sealed class ReactivoBase
    {
        public int ReactivoId { get; set; }
        public string Clave { get; set; } = "";
        public int CreadoPorUsuarioId { get; set; }
        public string Creador { get; set; } = "";
        public int? ReactivoOrigenId { get; set; }
        public string? OrigenClave { get; set; }
        public DateTime FechaCreacion { get; set; }
        public byte[] DekCifrada { get; set; } = [];
        public short LlaveCifradoId { get; set; }
    }

    public async Task<LinajeReactivo> ObtenerAsync(int id, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var r = await CargarAsync(cn, id, ct);
        var esAdmin = usuario.TieneRol(Roles.Admin);

        // Jueces del reactivo en el orden en que se les asignó: para el capturista se muestran como "Juez N".
        var jueces = (await cn.QueryAsync<int>(new CommandDefinition(
            @"SELECT JuezUsuarioId FROM dbo.ReactivoAsignacion WHERE ReactivoId = @id
              GROUP BY JuezUsuarioId ORDER BY MIN(FechaAsignacion), JuezUsuarioId", new { id }, cancellationToken: ct)))
            .Select((juezId, i) => (juezId, i)).ToDictionary(x => x.juezId, x => $"Juez {x.i + 1}");
        string NombreJuez(int juezId, string nombre) => esAdmin ? nombre : jueces.GetValueOrDefault(juezId, "Juez");

        var linaje = new LinajeReactivo
        {
            ReactivoId = r.ReactivoId, Clave = r.Clave, ReactivoOrigenId = r.ReactivoOrigenId, OrigenClave = r.OrigenClave,
            Familia = await FamiliaAsync(cn, r, ct),
        };

        // Versiones
        var versiones = (await cn.QueryAsync<VersionConUsuario>(new CommandDefinition(
            @"SELECT v.NumeroVersion, v.Ciclo, v.Motivo, v.Resumen, v.UsuarioId, v.FechaVersion AS Fecha,
                     CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS Nombre
              FROM dbo.ReactivoVersion v JOIN dbo.Usuario u ON u.UsuarioId = v.UsuarioId
              WHERE v.ReactivoId = @id ORDER BY v.NumeroVersion", new { id }, cancellationToken: ct))).ToList();
        foreach (var v in versiones)
        {
            var quien = v.Motivo == VersionesReactivo.Juez ? NombreJuez(v.UsuarioId, v.Nombre) : v.Nombre;
            linaje.Versiones.Add(new VersionReactivo
            {
                NumeroVersion = v.NumeroVersion, Ciclo = v.Ciclo, Motivo = v.Motivo, Resumen = v.Resumen, Usuario = quien, Fecha = v.Fecha,
            });
            linaje.Eventos.Add(new EventoLinaje
            {
                Fecha = v.Fecha, Tipo = "VERSION", Usuario = quien, NumeroVersion = v.NumeroVersion,
                Titulo = v.Motivo switch
                {
                    VersionesReactivo.Alta => $"Alta del reactivo (v{v.NumeroVersion})",
                    VersionesReactivo.Variante => $"Alta como variante de {r.OrigenClave ?? "otro reactivo"} (v{v.NumeroVersion})",
                    VersionesReactivo.Juez => $"El juez modificó el contenido (v{v.NumeroVersion}, ciclo {v.Ciclo})",
                    VersionesReactivo.Inicial => $"Estado guardado al activar el linaje (v{v.NumeroVersion})",
                    _ => $"Edición del contenido (v{v.NumeroVersion}, ciclo {v.Ciclo})",
                },
                Detalle = v.Resumen is null ? null : $"Cambió: {v.Resumen}",
            });
        }
        // Reactivos anteriores al linaje: el alta sale de la fecha de creación.
        if (!versiones.Any(v => v.Motivo is VersionesReactivo.Alta or VersionesReactivo.Variante))
            linaje.Eventos.Add(new EventoLinaje { Fecha = r.FechaCreacion, Tipo = "ALTA", Titulo = "Alta del reactivo", Usuario = r.Creador });

        // Variantes creadas a partir de este reactivo
        foreach (var hija in await cn.QueryAsync<(int ReactivoId, string Clave, DateTime Fecha)>(new CommandDefinition(
            "SELECT ReactivoId, Clave, FechaCreacion FROM dbo.Reactivo WHERE ReactivoOrigenId = @id", new { id }, cancellationToken: ct)))
            linaje.Eventos.Add(new EventoLinaje
            {
                Fecha = hija.Fecha, Tipo = "VARIANTE", Titulo = $"Se creó la variante {hija.Clave}", ReactivoRelacionadoId = hija.ReactivoId,
            });

        // Asignaciones y valoraciones
        var asignaciones = await cn.QueryAsync<AsignacionLinaje>(new CommandDefinition(
            @"SELECT a.AsignacionId, a.JuezUsuarioId, CONCAT(j.Nombre, ' ', j.ApellidoPaterno) AS Juez,
                     CONCAT(p.Nombre, ' ', p.ApellidoPaterno) AS AsignadoPor, a.Ciclo, a.FechaAsignacion, a.FechaConclusion,
                     a.EstatusAsignacionId, gd.Clave AS DificultadClave, gd.Nombre AS Dificultad, e.Puntuacion, e.Observacion
              FROM dbo.ReactivoAsignacion a
              JOIN dbo.Usuario j ON j.UsuarioId = a.JuezUsuarioId
              JOIN dbo.Usuario p ON p.UsuarioId = a.AsignadoPorUsuarioId
              LEFT JOIN dbo.ReactivoEvaluacion e ON e.AsignacionId = a.AsignacionId
              LEFT JOIN dbo.CatGradoDificultad gd ON gd.GradoDificultadId = e.GradoDificultadId
              WHERE a.ReactivoId = @id", new { id }, cancellationToken: ct));
        foreach (var a in asignaciones)
        {
            var juez = NombreJuez(a.JuezUsuarioId, a.Juez);
            linaje.Eventos.Add(new EventoLinaje
            {
                Fecha = a.FechaAsignacion, Tipo = "ASIGNACION", Usuario = a.AsignadoPor,
                Titulo = $"Enviado a {juez} (ciclo {a.Ciclo})",
            });
            if (a.EstatusAsignacionId == 3 && a.FechaConclusion is { } fin)
                linaje.Eventos.Add(new EventoLinaje
                {
                    Fecha = fin, Tipo = "VALORACION", Usuario = juez,
                    // La puntuación ya no se captura (11/12/2026): solo aparece en las valoraciones que la traen.
                    Titulo = $"{juez} concluyó: dificultad {a.DificultadClave ?? a.Dificultad ?? "—"}"
                             + (a.Puntuacion is { } pts ? $", puntuación {pts:0.##}" : ""),
                    Detalle = string.IsNullOrWhiteSpace(a.Observacion) ? null : $"Opinión: {a.Observacion}",
                });
        }
        var juecesPorAsignacion = asignaciones.ToDictionary(a => a.AsignacionId, a => NombreJuez(a.JuezUsuarioId, a.Juez));

        // Bitácora: cancelaciones de asignaciones, salidas de evaluaciones, bajas, reaperturas y uso de IA
        var bitacora = await cn.QueryAsync<BitacoraLinaje>(new CommandDefinition(
            @"SELECT b.FechaHora, b.Entidad, b.EntidadId, b.Accion, b.Campo, b.ValorAnterior, b.ValorNuevo, b.UsuarioId,
                     CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS Usuario
              FROM dbo.Bitacora b LEFT JOIN dbo.Usuario u ON u.UsuarioId = b.UsuarioId
              WHERE b.ReactivoId = @id AND (
                    (b.Entidad = 'ReactivoAsignacion' AND b.Campo = 'EstatusAsignacionId' AND b.ValorNuevo = '4')
                 OR (b.Entidad = 'Reactivo' AND b.Accion = 'UPDATE' AND b.Campo = 'EstatusReactivoId' AND b.ValorNuevo IN ('1', '3', '4', '5', '6', '7'))
                 OR b.Accion IN ('QUITAR_EXAMEN', 'IA_RESULTADO')
                 OR (b.Accion = 'IA_SUGERENCIA' AND b.Campo = 'revision-juez'))",
            new { id }, cancellationToken: ct));
        foreach (var b in bitacora)
        {
            var ev = new EventoLinaje { Fecha = b.FechaHora, Usuario = b.Usuario };
            switch (b.Accion, b.Entidad, b.ValorNuevo)
            {
                case (_, "ReactivoAsignacion", _):
                    ev.Tipo = "CANCELACION";
                    ev.Titulo = $"Se canceló la asignación a {juecesPorAsignacion.GetValueOrDefault(b.EntidadId, "un juez")}";
                    break;
                case ("QUITAR_EXAMEN", _, _):
                    ev.Tipo = "QUITADO";
                    ev.Titulo = "Se quitó de una evaluación";
                    break;
                case ("IA_RESULTADO", _, _):
                    ev.Tipo = "IA";
                    ev.Titulo = "Se usaron sugerencias de la IA en el alta";
                    ev.Detalle = ResumenIa(b.ValorNuevo);
                    break;
                case ("IA_SUGERENCIA", _, _):
                    ev.Tipo = "IA";
                    ev.Usuario = b.UsuarioId is { } u ? NombreJuez(u, b.Usuario ?? "") : null;
                    ev.Titulo = "El juez pidió una revisión a la IA (solo consulta)";
                    break;
                case (_, _, "4"):
                    ev.Tipo = "BAJA";
                    ev.Titulo = "Dado de baja (Inactivo)";
                    break;
                // Cambios de estatus del flujo (script 026). Solo el ADMIN ve quién los hizo: el elaborador no debe
                // conocer a sus revisores ni a sus jueces.
                case (_, _, "5"):
                    ev.Tipo = "REVISADO";
                    ev.Titulo = "Aprobado por el revisor par (Revisado)";
                    ev.Usuario = usuario.TieneRol(Roles.Admin) ? b.Usuario : null;
                    break;
                case (_, _, "6"):
                    ev.Tipo = "PILOTEADO";
                    ev.Titulo = "Piloteado: la evaluación pasó a Jueceo";
                    break;
                case (_, _, "3"):
                    ev.Tipo = "DICTAMEN";
                    ev.Titulo = "Validado";
                    ev.Usuario = usuario.TieneRol(Roles.Admin) ? b.Usuario : null;
                    break;
                case (_, _, "7"):
                    ev.Tipo = "DICTAMEN";
                    ev.Titulo = "No validado";
                    ev.Usuario = usuario.TieneRol(Roles.Admin) ? b.Usuario : null;
                    break;
                default:
                    ev.Tipo = "REAPERTURA";
                    ev.Titulo = "Vuelve a Registrado (nuevo ciclo de evaluación)";
                    break;
            }
            linaje.Eventos.Add(ev);
        }

        // Revisiones par: el elaborador ve las observaciones, no quién las escribió.
        foreach (var rp in await cn.QueryAsync<RevisionParLinaje>(new CommandDefinition(
            @"SELECT rp.FechaAsignacion, rp.FechaConclusion, rp.EstatusRevisionParId, rp.Observaciones, rp.Ciclo,
                     CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS Revisor
              FROM dbo.RevisionPar rp JOIN dbo.Usuario u ON u.UsuarioId = rp.RevisorUsuarioId
              WHERE rp.ReactivoId = @id", new { id }, cancellationToken: ct)))
        {
            var revisor = usuario.TieneRol(Roles.Admin) ? rp.Revisor : "Revisor par";
            linaje.Eventos.Add(new EventoLinaje
            {
                Fecha = rp.FechaAsignacion, Tipo = "REVISION_PAR",
                Titulo = $"Enviado a revisión par{(usuario.TieneRol(Roles.Admin) ? $" ({rp.Revisor})" : "")}, ciclo {rp.Ciclo}",
            });
            if (rp.FechaConclusion is { } finRp && rp.EstatusRevisionParId is 2 or 3)
                linaje.Eventos.Add(new EventoLinaje
                {
                    Fecha = finRp, Tipo = "REVISION_PAR", Usuario = revisor,
                    Titulo = rp.EstatusRevisionParId == 2 ? "La revisión par lo aprobó" : "La revisión par lo devolvió con observaciones",
                    Detalle = string.IsNullOrWhiteSpace(rp.Observaciones) ? null : $"Observaciones: {rp.Observaciones}",
                });
        }

        // Evaluaciones en las que se usó
        foreach (var x in await cn.QueryAsync<ExamenLinaje>(new CommandDefinition(
            @"SELECT er.FechaSeleccion, x.ExamenId, x.Clave, x.Nombre, ee.Nombre AS Estatus, x.EstatusExamenId, x.FechaCancelacion,
                     CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS SeleccionadoPor
              FROM dbo.ExamenReactivo er
              JOIN dbo.Examen x ON x.ExamenId = er.ExamenId
              JOIN dbo.CatEstatusExamen ee ON ee.EstatusExamenId = x.EstatusExamenId
              JOIN dbo.Usuario u ON u.UsuarioId = er.SeleccionadoPorUsuarioId
              WHERE er.ReactivoId = @id", new { id }, cancellationToken: ct)))
        {
            linaje.Eventos.Add(new EventoLinaje
            {
                Fecha = x.FechaSeleccion, Tipo = "EVALUACION", Usuario = x.SeleccionadoPor, ExamenId = x.ExamenId,
                Titulo = $"Agregado a la evaluación {x.Clave} · {x.Nombre} ({x.Estatus})",
            });
            if (x.EstatusExamenId == 4 && x.FechaCancelacion is { } cancelada)
                linaje.Eventos.Add(new EventoLinaje
                {
                    Fecha = cancelada, Tipo = "EVALUACION_CANCELADA", ExamenId = x.ExamenId,
                    Titulo = $"Se canceló la evaluación {x.Clave}: el reactivo vuelve a estar disponible",
                });
        }

        // Resultados de pilotaje (script 021)
        foreach (var p in await cn.QueryAsync<PilotajeLinaje>(new CommandDefinition(
            @"SELECT d.FechaCarga, d.Nombre, d.Ciclo, v.MediaAciertos, v.Pbis, v.DictamenFinal, v.DificultadEmpirica
              FROM dbo.vw_DiagnosticoItem v JOIN dbo.DiagnosticoPilotaje d ON d.DiagnosticoId = v.DiagnosticoId
              WHERE v.ReactivoId = @id", new { id }, cancellationToken: ct)))
            linaje.Eventos.Add(new EventoLinaje
            {
                Fecha = p.FechaCarga, Tipo = "PILOTAJE",
                Titulo = $"Pilotaje {p.Nombre} ({p.Ciclo}): dictamen {p.DictamenFinal}",
                Detalle = $"Media de aciertos {p.MediaAciertos?.ToString("0.00") ?? "—"} · correlación punto biserial {p.Pbis?.ToString("0.00") ?? "—"}"
                          + (p.DificultadEmpirica is null ? "" : $" · dificultad empírica {p.DificultadEmpirica}"),
            });

        linaje.Eventos = linaje.Eventos.OrderBy(e => e.Fecha).ThenBy(e => e.NumeroVersion ?? 0).ToList();
        return linaje;
    }

    /// <summary>Contenido completo de una versión, descifrado con la llave de datos del reactivo.</summary>
    public async Task<VersionDetalle> VersionAsync(int id, int numero, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var r = await CargarAsync(cn, id, ct);
        var v = await cn.QuerySingleOrDefaultAsync<VersionConContenido>(new CommandDefinition(
            @"SELECT v.NumeroVersion, v.Ciclo, v.Motivo, v.Resumen, v.UsuarioId, v.FechaVersion AS Fecha, v.ContenidoCifrado,
                     CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS Nombre
              FROM dbo.ReactivoVersion v JOIN dbo.Usuario u ON u.UsuarioId = v.UsuarioId
              WHERE v.ReactivoId = @id AND v.NumeroVersion = @numero", new { id, numero }, cancellationToken: ct))
            ?? throw new NoEncontradoException("La versión no existe.");

        var quien = v.Nombre;
        if (v.Motivo == VersionesReactivo.Juez && !usuario.TieneRol(Roles.Admin))
        {
            var orden = (await cn.QueryAsync<int>(new CommandDefinition(
                @"SELECT JuezUsuarioId FROM dbo.ReactivoAsignacion WHERE ReactivoId = @id
                  GROUP BY JuezUsuarioId ORDER BY MIN(FechaAsignacion), JuezUsuarioId", new { id }, cancellationToken: ct))).ToList();
            quien = $"Juez {orden.IndexOf(v.UsuarioId) + 1}";
        }

        using var clave = await cifrado.AbrirClaveDatosAsync(r.DekCifrada, r.LlaveCifradoId, ct);
        return new VersionDetalle
        {
            Version = new VersionReactivo
            {
                NumeroVersion = v.NumeroVersion, Ciclo = v.Ciclo, Motivo = v.Motivo, Resumen = v.Resumen, Usuario = quien, Fecha = v.Fecha,
            },
            Contenido = VersionesReactivo.Leer(cifrado, clave, v.ContenidoCifrado),
        };
    }

    // ---------- Apoyo ----------

    /// <summary>Carga el reactivo y aplica el permiso: ADMIN, o el capturista que lo registró.</summary>
    private async Task<ReactivoBase> CargarAsync(SqlConnection cn, int id, CancellationToken ct)
    {
        if (!usuario.TieneRol(Roles.Admin) && !Roles.EsElaborador(usuario))
            throw new ProhibidoException("Su rol no permite consultar el linaje de los reactivos.");
        var r = await cn.QuerySingleOrDefaultAsync<ReactivoBase>(new CommandDefinition(
            @"SELECT r.ReactivoId, r.Clave, r.CreadoPorUsuarioId, CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS Creador,
                     r.ReactivoOrigenId, o.Clave AS OrigenClave, r.FechaCreacion, r.DekCifrada, r.LlaveCifradoId
              FROM dbo.Reactivo r
              JOIN dbo.Usuario u ON u.UsuarioId = r.CreadoPorUsuarioId
              LEFT JOIN dbo.Reactivo o ON o.ReactivoId = r.ReactivoOrigenId
              WHERE r.ReactivoId = @id", new { id }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El reactivo no existe.");
        if (!usuario.TieneRol(Roles.Admin) && r.CreadoPorUsuarioId != usuario.Id)
            throw new ProhibidoException("Solo puede consultar el linaje de los reactivos que usted capturó.");
        return r;
    }

    /// <summary>
    /// Toda la familia: se sube por los orígenes hasta el reactivo raíz y se baja por todas sus variantes.
    /// Solo metadatos (clave y estatus); el contenido de cada uno se abre con sus propios permisos.
    /// </summary>
    private async Task<List<MiembroFamilia>> FamiliaAsync(SqlConnection cn, ReactivoBase r, CancellationToken ct)
    {
        var filas = (await cn.QueryAsync<(int ReactivoId, string Clave, string Estatus, int? ReactivoOrigenId, int Nivel, int CreadoPor)>(
            new CommandDefinition(
                @"WITH arriba AS (
                      SELECT ReactivoId, ReactivoOrigenId, 0 AS Paso FROM dbo.Reactivo WHERE ReactivoId = @id
                      UNION ALL
                      SELECT p.ReactivoId, p.ReactivoOrigenId, a.Paso + 1
                      FROM dbo.Reactivo p JOIN arriba a ON p.ReactivoId = a.ReactivoOrigenId
                      WHERE a.Paso < 50
                  ), raiz AS (
                      SELECT TOP (1) ReactivoId FROM arriba ORDER BY Paso DESC
                  ), abajo AS (
                      SELECT r.ReactivoId, r.ReactivoOrigenId, 0 AS Nivel FROM dbo.Reactivo r JOIN raiz ON raiz.ReactivoId = r.ReactivoId
                      UNION ALL
                      SELECT h.ReactivoId, h.ReactivoOrigenId, b.Nivel + 1
                      FROM dbo.Reactivo h JOIN abajo b ON h.ReactivoOrigenId = b.ReactivoId
                      WHERE b.Nivel < 50
                  )
                  SELECT TOP (@max) x.ReactivoId, x.Clave, e.Nombre AS Estatus, x.ReactivoOrigenId, b.Nivel, x.CreadoPorUsuarioId
                  FROM abajo b
                  JOIN dbo.Reactivo x ON x.ReactivoId = b.ReactivoId
                  JOIN dbo.CatEstatusReactivo e ON e.EstatusReactivoId = x.EstatusReactivoId
                  ORDER BY b.Nivel, x.Clave
                  OPTION (MAXRECURSION 60)",
                new { id = r.ReactivoId, max = MaxFamilia }, cancellationToken: ct))).ToList();

        // Orden de árbol: cada variante debajo de su origen.
        var hijos = filas.ToLookup(f => f.ReactivoOrigenId);
        var resultado = new List<MiembroFamilia>();
        void Agregar(int? origen)
        {
            foreach (var f in hijos[origen].OrderBy(f => f.Clave))
            {
                resultado.Add(new MiembroFamilia
                {
                    ReactivoId = f.ReactivoId, Clave = f.Clave, Estatus = f.Estatus, ReactivoOrigenId = f.ReactivoOrigenId, Nivel = f.Nivel,
                    EsActual = f.ReactivoId == r.ReactivoId,
                    PuedeVer = usuario.TieneRol(Roles.Admin) || f.CreadoPor == usuario.Id,
                });
                Agregar(f.ReactivoId);
            }
        }
        var raiz = filas.FirstOrDefault(f => f.Nivel == 0);
        if (raiz.Clave is not null)
        {
            resultado.Add(new MiembroFamilia
            {
                ReactivoId = raiz.ReactivoId, Clave = raiz.Clave, Estatus = raiz.Estatus, Nivel = 0,
                EsActual = raiz.ReactivoId == r.ReactivoId, PuedeVer = usuario.TieneRol(Roles.Admin) || raiz.CreadoPor == usuario.Id,
            });
            Agregar(raiz.ReactivoId);
        }
        return resultado;
    }

    private static string? ResumenIa(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try
        {
            using var doc = JsonDocument.Parse(json);
            int Num(string p) => doc.RootElement.TryGetProperty(p, out var v) && v.TryGetInt32(out var n) ? n : 0;
            var sb = new StringBuilder();
            sb.Append($"{Num("aceptadas")} aceptadas, {Num("editadas")} editadas, {Num("descartadas")} descartadas");
            return sb.ToString();
        }
        catch (JsonException) { return null; }
    }

    private class VersionConUsuario
    {
        public int NumeroVersion { get; set; }
        public short Ciclo { get; set; }
        public string Motivo { get; set; } = "";
        public string? Resumen { get; set; }
        public int UsuarioId { get; set; }
        public DateTime Fecha { get; set; }
        public string Nombre { get; set; } = "";
    }

    private sealed class VersionConContenido : VersionConUsuario
    {
        public byte[] ContenidoCifrado { get; set; } = [];
    }

    private sealed class AsignacionLinaje
    {
        public int AsignacionId { get; set; }
        public int JuezUsuarioId { get; set; }
        public string Juez { get; set; } = "";
        public string AsignadoPor { get; set; } = "";
        public short Ciclo { get; set; }
        public DateTime FechaAsignacion { get; set; }
        public DateTime? FechaConclusion { get; set; }
        public byte EstatusAsignacionId { get; set; }
        public string? DificultadClave { get; set; }
        public string? Dificultad { get; set; }
        public decimal? Puntuacion { get; set; }
        public string? Observacion { get; set; }
    }

    private sealed class BitacoraLinaje
    {
        public DateTime FechaHora { get; set; }
        public string Entidad { get; set; } = "";
        public int EntidadId { get; set; }
        public string Accion { get; set; } = "";
        public string? Campo { get; set; }
        public string? ValorAnterior { get; set; }
        public string? ValorNuevo { get; set; }
        public int? UsuarioId { get; set; }
        public string? Usuario { get; set; }
    }

    private sealed class ExamenLinaje
    {
        public DateTime FechaSeleccion { get; set; }
        public int ExamenId { get; set; }
        public string Clave { get; set; } = "";
        public string Nombre { get; set; } = "";
        public string Estatus { get; set; } = "";
        public byte EstatusExamenId { get; set; }
        public DateTime? FechaCancelacion { get; set; }
        public string SeleccionadoPor { get; set; } = "";
    }

    private sealed class RevisionParLinaje
    {
        public DateTime FechaAsignacion { get; set; }
        public DateTime? FechaConclusion { get; set; }
        public byte EstatusRevisionParId { get; set; }
        public string? Observaciones { get; set; }
        public short Ciclo { get; set; }
        public string Revisor { get; set; } = "";
    }

    private sealed class PilotajeLinaje
    {
        public DateTime FechaCarga { get; set; }
        public string Nombre { get; set; } = "";
        public string Ciclo { get; set; } = "";
        public double? MediaAciertos { get; set; }
        public double? Pbis { get; set; }
        public string? DictamenFinal { get; set; }
        public string? DificultadEmpirica { get; set; }
    }
}
