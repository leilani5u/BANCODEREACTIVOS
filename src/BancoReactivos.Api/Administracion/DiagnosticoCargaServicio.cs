using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Administracion;

public sealed class DiagnosticoCargaEntrada
{
    public string? Nombre { get; set; }
    public string? Ciclo { get; set; }
    public int GradoId { get; set; }
    /// <summary>Evaluación que fue el cuadernillo del pilotaje: liga cada ítem con su reactivo y puede dar la clave.</summary>
    public int? ExamenId { get; set; }
    public string? NombreArchivo { get; set; }
    /// <summary>Contenido del archivo (xlsx o csv) en base64.</summary>
    public string? Archivo { get; set; }
}

public sealed class DiagnosticoCargaResultado
{
    public int DiagnosticoId { get; set; }
    public int Alumnos { get; set; }
    public int Items { get; set; }
    public double? AlfaGrado { get; set; }
    public int Revisar { get; set; }
    public int Descartar { get; set; }
    public List<string> Avisos { get; set; } = [];
}

/// <summary>
/// Carga de la base de respuestas de un pilotaje y cálculo del diagnóstico en el sistema (reunión del 03/12/2026).
/// Guarda en las mismas tablas del script 021, así que el dictamen (vw_DiagnosticoItem) y la descarga en Excel
/// funcionan igual que con un diagnóstico importado. Solo ADMIN (lo exige el grupo /api/admin).
/// </summary>
public sealed class DiagnosticoCargaServicio(FabricaConexiones fabrica, IUsuarioActual usuario, ILogger<DiagnosticoCargaServicio> log)
{
    private const int MaxBytes = 20 * 1024 * 1024;

    private sealed record ClaveCuadernillo(short Orden, string Letra);

    public async Task<DiagnosticoCargaResultado> CargarAsync(DiagnosticoCargaEntrada e, CancellationToken ct)
    {
        var nombre = e.Nombre?.Trim() ?? "";
        var ciclo = e.Ciclo?.Trim() ?? "";
        if (nombre.Length == 0) throw new ValidacionException("nombre", "El nombre del diagnóstico es obligatorio.");
        if (nombre.Length > 150) throw new ValidacionException("nombre", "El nombre admite hasta 150 caracteres.");
        if (ciclo.Length == 0 || ciclo.Length > 20) throw new ValidacionException("ciclo", "El ciclo es obligatorio (hasta 20 caracteres).");
        if (e.GradoId <= 0) throw new ValidacionException("gradoId", "El grado es obligatorio.");
        if (string.IsNullOrWhiteSpace(e.Archivo)) throw new ValidacionException("archivo", "Adjunte la base de respuestas.");

        byte[] contenido;
        try { contenido = Convert.FromBase64String(e.Archivo); }
        catch (FormatException) { throw new ValidacionException("archivo", "El archivo no llegó completo. Vuelva a adjuntarlo."); }
        if (contenido.Length > MaxBytes) throw new ValidacionException("archivo", "El archivo supera 20 MB.");
        var archivo = Path.GetFileName(e.NombreArchivo ?? "respuestas.xlsx");

        await using var cn = await fabrica.AbrirAsync(ct);

        BaseRespuestas b;
        try { b = DiagnosticoCalculo.Leer(contenido, archivo); }
        catch (Exception ex) when (ex is not OperationCanceledException)
        { throw new ValidacionException("archivo", ex is FormatException ? ex.Message : "No se pudo leer el archivo. Use Excel (.xlsx) o CSV."); }

        // Clave desde el cuadernillo para los ítems que no la traen en el archivo.
        if (e.ExamenId is { } examenId)
        {
            var existe = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
                "SELECT COUNT(*) FROM dbo.Examen WHERE ExamenId = @examenId", new { examenId }, cancellationToken: ct));
            if (existe == 0) throw new ValidacionException("examenId", "La evaluación elegida no existe.");
            var claves = (await cn.QueryAsync<ClaveCuadernillo>(new CommandDefinition(
                @"SELECT er.Orden, Letra = CHAR(64 + r.Posicion)
                  FROM dbo.ExamenReactivo er
                  CROSS APPLY (SELECT Posicion = x.Pos FROM (
                                   SELECT rr.EsCorrecta, Pos = ROW_NUMBER() OVER (ORDER BY rr.Orden)
                                   FROM dbo.ReactivoRespuesta rr WHERE rr.ReactivoId = er.ReactivoId) x
                               WHERE x.EsCorrecta = 1) r
                  WHERE er.ExamenId = @examenId AND er.Orden IS NOT NULL",
                new { examenId }, cancellationToken: ct))).GroupBy(c => c.Orden)
                .Where(g => g.Count() == 1)                          // con dos correctas no hay una sola letra
                .ToDictionary(g => g.Key, g => g.First().Letra);
            foreach (var item in b.Items.Where(i => !b.Clave.ContainsKey(i)))
                if (DiagnosticoCalculo.EsItem(item, out _, out var num) && claves.TryGetValue(num, out var letra))
                    b.Clave[item] = letra;
        }

        ResultadoCalculo r;
        try { r = DiagnosticoCalculo.Calcular(b); }
        catch (FormatException ex) { throw new ValidacionException("archivo", ex.Message); }

        // Asignaturas: el prefijo del ítem es la clave de la disciplina (CIE, ESP, MAT).
        // El archivo del área usa MAT, ESP y CIE; el catálogo puede tener MATE y CIEN (como en el script 022). Se busca la
        // clave exacta y, si no existe, la única disciplina cuya clave empieza con el prefijo.
        var catalogo = (await cn.QueryAsync<(int AreaId, string Clave)>(new CommandDefinition(
            "SELECT AreaId, UPPER(Clave) FROM dbo.CatArea WHERE Activo = 1", cancellationToken: ct))).ToList();
        var areas = new Dictionary<string, int>();
        foreach (var pre in r.Items.Select(i => i.Asignatura).Distinct())
        {
            var exacta = catalogo.Where(c => c.Clave == pre).ToList();
            var porPrefijo = catalogo.Where(c => c.Clave.StartsWith(pre, StringComparison.Ordinal)).ToList();
            if (exacta.Count == 1) areas[pre] = exacta[0].AreaId;
            else if (porPrefijo.Count == 1) areas[pre] = porPrefijo[0].AreaId;
        }
        var desconocidas = r.Items.Select(i => i.Asignatura).Distinct().Where(a => !areas.ContainsKey(a)).ToList();
        if (desconocidas.Count > 0)
            throw new ValidacionException("archivo",
                $"Prefijo de ítem sin disciplina en el catálogo: {string.Join(", ", desconocidas)}. Use las claves de Administración › Áreas.");

        await using var tx = (SqlTransaction)await cn.BeginTransactionAsync(ct);
        int id;
        try
        {
            id = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
                @"INSERT dbo.DiagnosticoPilotaje (Nombre, Ciclo, Origen, CargadoPorUsuarioId)
                  VALUES (@nombre, @ciclo, @origen, @u); SELECT CAST(SCOPE_IDENTITY() AS int);",
                new { nombre, ciclo, origen = $"{archivo} · calculado en el sistema (TCT, sin IRT)", u = usuario.Id }, tx, cancellationToken: ct));
        }
        catch (SqlException ex) when (ex.Number is 2627 or 2601)
        {
            throw new ConflictoException($"Ya existe un diagnóstico llamado «{nombre}». Use otro nombre.");
        }

        if (r.AlfaGrado is { } alfaGrado)
            await cn.ExecuteAsync(new CommandDefinition(
                "INSERT dbo.DiagnosticoAlfaGrado (DiagnosticoId, GradoId, Alfa, NElementos) VALUES (@id, @g, @alfa, @k)",
                new { id, g = e.GradoId, alfa = Math.Round((decimal)alfaGrado, 6), k = (short)r.NElementos }, tx, cancellationToken: ct));
        if (e.ExamenId is { } ex2)
            await cn.ExecuteAsync(new CommandDefinition(
                "INSERT dbo.DiagnosticoCuadernillo (DiagnosticoId, GradoId, ExamenId) VALUES (@id, @g, @ex2)",
                new { id, g = e.GradoId, ex2 }, tx, cancellationToken: ct));

        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.DiagnosticoItem (DiagnosticoId, GradoId, AreaId, Item, NumeroItem, N, MediaAciertos, DsAciertos, Pbis,
                     PbisSiElim, AlfaSiElim, AlfaAsignatura, XPbis, XAlfa, Issues)
              VALUES (@DiagnosticoId, @GradoId, @AreaId, @Item, @NumeroItem, @N, @Media, @Ds, @Pbis,
                     @PbisSiElim, @AlfaSiElim, @AlfaAsignatura, @XPbis, @XAlfa, @Issues)",
            r.Items.Select(i => new
            {
                DiagnosticoId = id, e.GradoId, AreaId = areas[i.Asignatura], i.Item, i.NumeroItem, i.N,
                Media = Redondo(i.Media), Ds = Redondo(i.Ds), Pbis = Redondo(i.Pbis), PbisSiElim = Redondo(i.PbisSiElim),
                AlfaSiElim = Redondo(i.AlfaSiElim), AlfaAsignatura = Redondo(i.AlfaAsignatura), i.XPbis, i.XAlfa,
                Issues = (byte)((i.XPbis ? 1 : 0) + (i.XAlfa ? 1 : 0)),
            }), tx, cancellationToken: ct));

        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
              VALUES (@u, 'DiagnosticoPilotaje', @id, NULL, 'CARGA_DIAGNOSTICO', 'Archivo', @detalle)",
            new { u = usuario.Id, id, detalle = $"{archivo} · {r.Alumnos} alumnos · {r.Items.Count} ítems" }, tx, cancellationToken: ct));
        await tx.CommitAsync(ct);

        var conteo = await cn.QuerySingleAsync<(int Revisar, int Descartar)>(new CommandDefinition(
            @"SELECT SUM(CASE WHEN DictamenFinal = 'Revisar' THEN 1 ELSE 0 END), SUM(CASE WHEN DictamenFinal = 'Descartar' THEN 1 ELSE 0 END)
              FROM dbo.vw_DiagnosticoItem WHERE DiagnosticoId = @id", new { id }, cancellationToken: ct));

        log.LogInformation("Diagnóstico {Id} calculado: {Alumnos} alumnos, {Items} ítems", id, r.Alumnos, r.Items.Count);
        var avisos = new List<string>(r.Avisos)
        {
            "Las columnas IRT (irt_dif, irt_disc) quedan vacías: se calcularán cuando el área comparta el script de R y su modelo.",
        };
        return new DiagnosticoCargaResultado
        {
            DiagnosticoId = id, Alumnos = r.Alumnos, Items = r.Items.Count, AlfaGrado = r.AlfaGrado,
            Revisar = conteo.Revisar, Descartar = conteo.Descartar, Avisos = avisos,
        };
    }

    private static double? Redondo(double? v) => v is null ? null : Math.Round(v.Value, 6);
}
