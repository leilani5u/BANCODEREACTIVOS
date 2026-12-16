using System.Globalization;
using System.Text;
using System.Text.Json;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using BancoReactivos.Cifrado;
using ClosedXML.Excel;
using Dapper;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Api.Auditoria;

/// <summary>
/// Consulta y exportación de la bitácora (RF-22). Solo el ADMIN. La base de datos entrega los valores cifrados tal
/// cual; la aplicación los descifra únicamente si se pide y deja constancia de ese acceso y de cada exportación.
/// </summary>
internal sealed class BitacoraServicio(
    FabricaConexiones fabrica,
    IServicioCifrado cifrado,
    IUsuarioActual usuario,
    IOptions<AuditoriaOptions> opciones,
    ILogger<BitacoraServicio> log)
{
    private const int MaxTamanoPagina = 200;

    /// <summary>Campos de la bitácora que guardan texto cifrado y el campo de cifrado que les corresponde.</summary>
    private static readonly Dictionary<(string Entidad, string Campo), CampoCifrado> Descifrables = new()
    {
        [("Reactivo", "DescripcionCifrada")] = CampoCifrado.ReactivoDescripcion,
        [("ReactivoRespuesta", "TextoCifrado")] = CampoCifrado.RespuestaTexto,
    };

    private sealed record Apertura(ClaveDatos? Clave, string Estado);

    private sealed class FilaDek
    {
        public int Id { get; set; }
        public byte[] DekCifrada { get; set; } = [];
        public short LlaveCifradoId { get; set; }
    }

    private const string Desde = "FROM dbo.vw_Bitacora b";
    private const string Filtros = @"WHERE (@reactivoId IS NULL OR b.ReactivoId = @reactivoId)
          AND (@reactivoClave IS NULL OR b.ReactivoClave LIKE @reactivoClave ESCAPE '\')
          AND (@usuarioId IS NULL OR b.UsuarioId = @usuarioId)
          AND (@accion IS NULL OR b.Accion = @accion)
          AND (@entidad IS NULL OR b.Entidad = @entidad)
          AND (@campo IS NULL OR b.Campo = @campo)
          AND (@desde IS NULL OR b.FechaHora >= @desde)
          AND (@hastaExclusivo IS NULL OR b.FechaHora < @hastaExclusivo)";

    // ---------- Consulta ----------

    public async Task<Pagina<BitacoraEntrada>> ConsultarAsync(FiltroBitacora f, CancellationToken ct)
    {
        ExigirAdmin();
        Validar(f);
        var pagina = Math.Max(1, f.Pagina ?? 1);
        var tamano = Math.Clamp(f.Tamano ?? 50, 1, MaxTamanoPagina);

        await using var cn = await fabrica.AbrirAsync(ct);
        var p = Parametros(f, (pagina - 1) * tamano, tamano);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {Desde} {Filtros} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<BitacoraEntrada>(new CommandDefinition(
            $"{Seleccion} {Desde} {Filtros} ORDER BY b.FechaHora DESC, b.BitacoraId DESC OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)",
            p, cancellationToken: ct))).ToList();

        if (f.Descifrar == true)
        {
            await DescifrarAsync(cn, filas, ct);
            await RegistrarAccesoAsync(cn, "DESCIFRAR_BITACORA", "consulta", f, filas.Count, ct);
        }
        return new Pagina<BitacoraEntrada> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    // ---------- Exportación ----------

    public async Task<ArchivoExportado> ExportarAsync(FiltroBitacora f, string? formato, CancellationToken ct)
    {
        ExigirAdmin();
        Validar(f);
        var fmt = (formato ?? "csv").Trim().ToLowerInvariant();
        if (fmt is not ("csv" or "xlsx")) throw new ValidacionException("formato", "Use csv o xlsx.");

        var descifrar = f.Descifrar == true;
        var tope = descifrar ? opciones.Value.MaxFilasExportacionDescifrada : opciones.Value.MaxFilasExportacion;

        await using var cn = await fabrica.AbrirAsync(ct);
        var p = Parametros(f, 0, tope);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {Desde} {Filtros} OPTION (RECOMPILE)", p, cancellationToken: ct));
        if (total > tope)
            throw new ValidacionException("filtros", $"La exportación{(descifrar ? " descifrada" : "")} admite hasta {tope} filas y el filtro devuelve {total}. Refine los filtros.");

        var filas = (await cn.QueryAsync<BitacoraEntrada>(new CommandDefinition(
            $"{Seleccion} {Desde} {Filtros} ORDER BY b.FechaHora DESC, b.BitacoraId DESC OPTION (RECOMPILE)", p, cancellationToken: ct))).ToList();

        if (descifrar)
        {
            await DescifrarAsync(cn, filas, ct);
            await RegistrarAccesoAsync(cn, "DESCIFRAR_BITACORA", "exportacion", f, filas.Count, ct);
        }
        await RegistrarAccesoAsync(cn, "EXPORTAR_BITACORA", fmt, f, filas.Count, ct);

        var nombre = $"bitacora_{DateTime.Now:yyyyMMdd_HHmmss}.{fmt}";
        return fmt == "csv"
            ? new ArchivoExportado(GenerarCsv(filas, descifrar), "text/csv; charset=utf-8", nombre)
            : new ArchivoExportado(GenerarXlsx(filas, descifrar), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", nombre);
    }

    // ---------- Descifrado autorizado ----------

    private async Task DescifrarAsync(SqlConnection cn, List<BitacoraEntrada> filas, CancellationToken ct)
    {
        var objetivos = filas.Where(f => f.Campo is not null && Descifrables.ContainsKey((f.Entidad, f.Campo))).ToList();
        if (objetivos.Count == 0) return;

        var aperturas = new Dictionary<(string Entidad, int Id), Apertura>();
        try
        {
            foreach (var (entidad, tabla, columna) in new[] { ("Reactivo", "dbo.Reactivo", "ReactivoId"), ("ReactivoRespuesta", "dbo.ReactivoRespuesta", "RespuestaId") })
            {
                var ids = objetivos.Where(o => o.Entidad == entidad).Select(o => o.EntidadId).Distinct().ToList();
                if (ids.Count == 0) continue;

                var deks = await cn.QueryAsync<FilaDek>(new CommandDefinition(
                    $"SELECT {columna} AS Id, DekCifrada, LlaveCifradoId FROM {tabla} WHERE {columna} IN @ids",   // tabla y columna: lista cerrada
                    new { ids }, cancellationToken: ct));
                foreach (var d in deks)
                {
                    try { aperturas[(entidad, d.Id)] = new Apertura(await cifrado.AbrirClaveDatosAsync(d.DekCifrada, d.LlaveCifradoId, ct), "Descifrado"); }
                    catch (ContenidoAlteradoException) { aperturas[(entidad, d.Id)] = new Apertura(null, "Alterado"); }
                    catch (LlaveNoDisponibleException ex)
                    {
                        log.LogWarning(ex, "Llave no disponible para descifrar {Entidad} {Id}", entidad, d.Id);
                        aperturas[(entidad, d.Id)] = new Apertura(null, "NoDisponible");
                    }
                }
            }

            foreach (var fila in objetivos)
            {
                var campo = Descifrables[(fila.Entidad, fila.Campo!)];
                if (!aperturas.TryGetValue((fila.Entidad, fila.EntidadId), out var a))
                {
                    fila.EstadoDescifrado = "NoDisponible";     // el registro se eliminó y con él su llave de datos (RN-13)
                    continue;
                }
                if (a.Clave is null) { fila.EstadoDescifrado = a.Estado; continue; }

                try
                {
                    fila.ValorAnteriorDescifrado = DescifrarHex(a.Clave, fila.ValorAnterior, campo);
                    fila.ValorNuevoDescifrado = DescifrarHex(a.Clave, fila.ValorNuevo, campo);
                    fila.EstadoDescifrado = "Descifrado";
                }
                catch (Exception ex) when (ex is ContenidoAlteradoException or FormatException)
                {
                    fila.EstadoDescifrado = "Alterado";
                }
            }
        }
        finally
        {
            foreach (var a in aperturas.Values) a.Clave?.Dispose();
        }
    }

    private string? DescifrarHex(ClaveDatos clave, string? hex, CampoCifrado campo)
    {
        if (hex is null || !hex.StartsWith("0x", StringComparison.Ordinal)) return null;
        return cifrado.DescifrarTexto(clave, Convert.FromHexString(hex.AsSpan(2)), campo);
    }

    // ---------- Constancia de accesos sensibles ----------

    /// <summary>La bitácora es de solo inserción: consultar descifrado y exportar también quedan registrados.</summary>
    private async Task RegistrarAccesoAsync(SqlConnection cn, string accion, string detalle, FiltroBitacora f, int filas, CancellationToken ct)
    {
        var resumen = JsonSerializer.Serialize(new
        {
            f.ReactivoId, f.ReactivoClave, f.UsuarioId, f.Accion, f.Entidad, f.Campo,
            Desde = f.Desde?.ToString("yyyy-MM-dd"), Hasta = f.Hasta?.ToString("yyyy-MM-dd"), Filas = filas,
        });
        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
              VALUES (@u, 'Bitacora', 0, NULL, @accion, @detalle, @resumen)",
            new { u = usuario.Id, accion, detalle, resumen }, cancellationToken: ct));
    }

    // ---------- Formatos ----------

    private static readonly string[] EncabezadosBase =
        ["Id", "FechaHora", "Usuario", "Entidad", "EntidadId", "ReactivoClave", "Accion", "Campo", "ValorAnterior", "ValorNuevo", "Equipo"];
    private static readonly string[] EncabezadosDescifrado = ["ValorAnteriorDescifrado", "ValorNuevoDescifrado", "EstadoDescifrado"];

    private static string[] Celdas(BitacoraEntrada f, bool descifrado)
    {
        var celdas = new List<string>
        {
            f.BitacoraId.ToString(CultureInfo.InvariantCulture), f.FechaHora.ToString("yyyy-MM-dd HH:mm:ss.fff", CultureInfo.InvariantCulture),
            f.Usuario ?? "", f.Entidad, f.EntidadId.ToString(CultureInfo.InvariantCulture), f.ReactivoClave ?? "", f.Accion,
            f.Campo ?? "", f.ValorAnterior ?? "", f.ValorNuevo ?? "", f.Equipo ?? "",
        };
        if (descifrado)
            celdas.AddRange([f.ValorAnteriorDescifrado ?? "", f.ValorNuevoDescifrado ?? "", f.EstadoDescifrado ?? ""]);
        return celdas.ToArray();
    }

    /// <summary>
    /// Evita la inyección de fórmulas al abrir en Excel: un texto que empieza por = + - @ (o tabulador) se antepone con
    /// apóstrofo. El contenido de reactivos y los nombres vienen de usuarios y no son de confianza.
    /// </summary>
    internal static string Neutralizar(string s) =>
        s.Length > 0 && s[0] is '=' or '+' or '-' or '@' or '\t' or '\r' ? "'" + s : s;

    private static byte[] GenerarCsv(List<BitacoraEntrada> filas, bool descifrado)
    {
        var sb = new StringBuilder();
        void Linea(IEnumerable<string> celdas) =>
            sb.Append(string.Join(',', celdas.Select(Escapar))).Append("\r\n");

        Linea(descifrado ? EncabezadosBase.Concat(EncabezadosDescifrado) : EncabezadosBase);
        foreach (var f in filas) Linea(Celdas(f, descifrado).Select(Neutralizar));

        var utf8 = new UTF8Encoding(encoderShouldEmitUTF8Identifier: true);   // BOM: Excel reconoce los acentos
        return [.. utf8.GetPreamble(), .. utf8.GetBytes(sb.ToString())];
    }

    private static string Escapar(string s) =>
        s.AsSpan().IndexOfAny(",\"\r\n") >= 0 ? "\"" + s.Replace("\"", "\"\"") + "\"" : s;

    private static byte[] GenerarXlsx(List<BitacoraEntrada> filas, bool descifrado)
    {
        const int MaxCelda = 32_000;     // Excel admite 32,767 caracteres por celda
        using var libro = new XLWorkbook();
        var hoja = libro.Worksheets.Add("Bitacora");
        var encabezados = descifrado ? EncabezadosBase.Concat(EncabezadosDescifrado).ToArray() : EncabezadosBase;
        for (var c = 0; c < encabezados.Length; c++) hoja.Cell(1, c + 1).Value = encabezados[c];
        hoja.Row(1).Style.Font.Bold = true;

        for (var r = 0; r < filas.Count; r++)
        {
            var celdas = Celdas(filas[r], descifrado);
            for (var c = 0; c < celdas.Length; c++)
            {
                var texto = Neutralizar(celdas[c]);
                if (texto.Length > MaxCelda) texto = texto[..MaxCelda] + "…[truncado]";
                var celda = hoja.Cell(r + 2, c + 1);
                celda.Value = texto;                       // siempre como texto
                celda.Style.NumberFormat.Format = "@";
            }
        }

        hoja.SheetView.FreezeRows(1);
        for (var c = 1; c <= encabezados.Length; c++) hoja.Column(c).Width = c <= 7 ? 18 : 40;
        using var ms = new MemoryStream();
        libro.SaveAs(ms);
        return ms.ToArray();
    }

    // ---------- Apoyo ----------

    private const string Seleccion = @"SELECT b.BitacoraId, b.FechaHora, b.UsuarioId, b.Usuario, b.Entidad, b.EntidadId, b.ReactivoId,
            b.ReactivoClave, b.Accion, b.Campo, b.ValorAnterior, b.ValorNuevo, b.Equipo";

    private static object Parametros(FiltroBitacora f, int salto, int cantidad) => new
    {
        reactivoId = f.ReactivoId,
        reactivoClave = string.IsNullOrWhiteSpace(f.ReactivoClave) ? null : Sql.EscaparLike(f.ReactivoClave.Trim()) + "%",
        usuarioId = f.UsuarioId,
        accion = string.IsNullOrWhiteSpace(f.Accion) ? null : f.Accion.Trim(),
        entidad = string.IsNullOrWhiteSpace(f.Entidad) ? null : f.Entidad.Trim(),
        campo = string.IsNullOrWhiteSpace(f.Campo) ? null : f.Campo.Trim(),
        desde = f.Desde?.ToDateTime(TimeOnly.MinValue),
        hastaExclusivo = f.Hasta?.AddDays(1).ToDateTime(TimeOnly.MinValue),
        salto, cantidad,
    };

    private static void Validar(FiltroBitacora f)
    {
        if (f.Desde is { } d && f.Hasta is { } h && d > h)
            throw new ValidacionException("desde", "La fecha inicial no puede ser posterior a la final.");
        if (f.Accion is { Length: > 25 } || f.Entidad is { Length: > 40 } || f.Campo is { Length: > 100 })
            throw new ValidacionException("filtros", "Un filtro de texto excede la longitud permitida.");
    }

    private void ExigirAdmin()
    {
        if (!usuario.TieneRol(Roles.Admin)) throw new ProhibidoException("Solo el administrador consulta la bitácora.");
    }
}
