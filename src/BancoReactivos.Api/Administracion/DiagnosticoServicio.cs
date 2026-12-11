using BancoReactivos.Api.Auditoria;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using ClosedXML.Excel;
using Dapper;

namespace BancoReactivos.Api.Administracion;

/// <summary>Un diagnóstico de pilotaje cargado, para el listado de descargas.</summary>
public sealed class DiagnosticoResumen
{
    public int DiagnosticoId { get; set; }
    public string Nombre { get; set; } = "";
    public string Ciclo { get; set; } = "";
    public DateTime FechaCarga { get; set; }
    public int Items { get; set; }
    public int GradosConItems { get; set; }
    public int Revisar { get; set; }
    public int Descartar { get; set; }
}

internal sealed class DiagnosticoAlfaFila
{
    public int GradoId { get; set; }
    public string GradoClave { get; set; } = "";
    public string Grado { get; set; } = "";
    public byte GradoOrden { get; set; }
    public decimal Alfa { get; set; }
    public short NElementos { get; set; }
    public string Interpretacion { get; set; } = "";
    public int ItemsCargados { get; set; }
}

internal sealed class DiagnosticoItemFila
{
    public int GradoId { get; set; }
    public string GradoClave { get; set; } = "";
    public string Item { get; set; } = "";
    public short NumeroItem { get; set; }
    public double? IrtDif { get; set; }
    public double? IrtDisc { get; set; }
    public int? N { get; set; }
    public double? MediaAciertos { get; set; }
    public double? DsAciertos { get; set; }
    public double? Pbis { get; set; }
    public double? PbisSiElim { get; set; }
    public double? AlfaSiElim { get; set; }
    public double? AlfaAsignatura { get; set; }
    public bool XIrtDisc { get; set; }
    public bool XIrtDif { get; set; }
    public bool XPbis { get; set; }
    public bool XDif { get; set; }
    public bool XAlfa { get; set; }
    public byte Issues { get; set; }
    public string? ReactivoClave { get; set; }
    public string? Contenido { get; set; }
    public string? Pda { get; set; }
    public string? Elaborador { get; set; }
    public string? DificultadJuez { get; set; }
    public string? DificultadPropuesta { get; set; }
    public string? DificultadEmpirica { get; set; }
    public string? CoincideDificultad { get; set; }
    public string DictamenIssues { get; set; } = "";
    public string DictamenMedia { get; set; } = "";
    public string DictamenFinal { get; set; } = "";
}

internal sealed class ParametroFila
{
    public string Clave { get; set; } = "";
    public string Valor { get; set; } = "";
    public string? Descripcion { get; set; }
}

/// <summary>
/// Diagnóstico de pilotaje (psicométricos). El área calcula los indicadores fuera del sistema y los importa;
/// el sistema devuelve el mismo archivo "ya llenado": cada ítem con su reactivo, contenido, PDA, elaborador y
/// dificultad dictaminada, más el dictamen según las reglas de la reunión del 19/11/2026. Las reglas viven en
/// la base (vw_DiagnosticoItem y parámetros PSICO_*) para que una sola definición alimente la descarga y
/// cualquier consulta. Solo lo usa el ADMIN (lo exige el grupo /api/admin).
/// </summary>
public sealed class DiagnosticoServicio(FabricaConexiones fabrica)
{
    private const string TipoXlsx = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    // Encabezados con los mismos nombres del archivo del área, para que lo reconozcan.
    private static readonly string[] ColumnasArea =
    [
        "grado", "asignatura", "item", "irt_dif", "irt_disc", "n", "media_aciertos", "ds_aciertos", "pbis",
        "pbis_si_elim", "alfa_si_elim", "alfa", "x_irt_disc", "x_irt_dif", "x_pbis", "x_dif", "x_alfa", "issues",
    ];

    private static readonly string[] ColumnasSistema =
    [
        "reactivo", "contenido", "pda", "elaborador", "dificultad_dictaminada", "dificultad_propuesta",
        "dificultad_empirica", "coincide_dificultad", "dictamen_issues", "dictamen_media", "dictamen_final",
    ];

    public async Task<List<DiagnosticoResumen>> ListarAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return (await cn.QueryAsync<DiagnosticoResumen>(new CommandDefinition(
            @"SELECT d.DiagnosticoId, d.Nombre, d.Ciclo, d.FechaCarga,
                     Items          = (SELECT COUNT(*) FROM dbo.DiagnosticoItem i WHERE i.DiagnosticoId = d.DiagnosticoId),
                     GradosConItems = (SELECT COUNT(DISTINCT i.GradoId) FROM dbo.DiagnosticoItem i WHERE i.DiagnosticoId = d.DiagnosticoId),
                     Revisar        = (SELECT COUNT(*) FROM dbo.vw_DiagnosticoItem v WHERE v.DiagnosticoId = d.DiagnosticoId AND v.DictamenFinal = 'Revisar'),
                     Descartar      = (SELECT COUNT(*) FROM dbo.vw_DiagnosticoItem v WHERE v.DiagnosticoId = d.DiagnosticoId AND v.DictamenFinal = 'Descartar')
              FROM dbo.DiagnosticoPilotaje d
              ORDER BY d.FechaCarga DESC, d.DiagnosticoId DESC", cancellationToken: ct))).ToList();
    }

    public async Task<ArchivoExportado> ExportarAsync(int diagnosticoId, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var nombre = await cn.ExecuteScalarAsync<string?>(new CommandDefinition(
            "SELECT Nombre FROM dbo.DiagnosticoPilotaje WHERE DiagnosticoId = @diagnosticoId",
            new { diagnosticoId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El diagnóstico no existe.");

        var alfas = (await cn.QueryAsync<DiagnosticoAlfaFila>(new CommandDefinition(
            @"SELECT GradoId, GradoClave, Grado, GradoOrden, Alfa, NElementos, Interpretacion, ItemsCargados
              FROM dbo.vw_DiagnosticoAlfa WHERE DiagnosticoId = @diagnosticoId ORDER BY GradoOrden",
            new { diagnosticoId }, cancellationToken: ct))).ToList();

        var items = (await cn.QueryAsync<DiagnosticoItemFila>(new CommandDefinition(
            @"SELECT GradoId, GradoClave, Item, NumeroItem, IrtDif, IrtDisc, N, MediaAciertos, DsAciertos, Pbis, PbisSiElim,
                     AlfaSiElim, AlfaAsignatura, XIrtDisc, XIrtDif, XPbis, XDif, XAlfa, Issues, ReactivoClave, Contenido,
                     Pda, Elaborador, DificultadJuez, DificultadPropuesta, DificultadEmpirica, CoincideDificultad,
                     DictamenIssues, DictamenMedia, DictamenFinal
              FROM dbo.vw_DiagnosticoItem WHERE DiagnosticoId = @diagnosticoId
              ORDER BY GradoOrden, NumeroItem",
            new { diagnosticoId }, cancellationToken: ct))).ToList();

        var parametros = (await cn.QueryAsync<ParametroFila>(new CommandDefinition(
            "SELECT Clave, Valor, Descripcion FROM dbo.Parametro WHERE Clave LIKE 'PSICO[_]%' ORDER BY Clave",
            cancellationToken: ct))).ToList();

        var contenido = GenerarXlsx(nombre, alfas, items, parametros);
        var archivo = $"Diagnostico_{NombreArchivo(nombre)}_{DateTime.Now:yyyyMMdd}.xlsx";
        return new ArchivoExportado(contenido, TipoXlsx, archivo);
    }

    // ---------- Libro ----------

    private static byte[] GenerarXlsx(string nombre, List<DiagnosticoAlfaFila> alfas, List<DiagnosticoItemFila> items,
        List<ParametroFila> parametros)
    {
        using var libro = new XLWorkbook();
        libro.Style.Font.FontName = "Aptos Narrow";   // fuente del archivo del área

        // Mismas hojas y mismo orden que el archivo del área: una "IRT" por grado (aunque no traiga ítems, como en
        // su plantilla), luego "Alfa de Cronbach". Las hojas que agrega el sistema van al final.
        var grados = alfas.Select(a => (a.GradoId, a.GradoClave, a.Grado))
            .Concat(items.Select(i => (i.GradoId, i.GradoClave, Grado: i.GradoClave)))
            .DistinctBy(g => g.GradoId)
            .OrderBy(g => OrdenArea(g.GradoClave))
            .ToList();
        foreach (var g in grados)
            HojaGrado(libro.Worksheets.Add(NombreHoja(HojaArea(g.GradoClave, g.Grado))), items.Where(i => i.GradoId == g.GradoId).ToList(),
                g.GradoClave == "P6");

        HojaAlfa(libro.Worksheets.Add("Alfa de Cronbach"), alfas.OrderBy(a => OrdenArea(a.GradoClave)).ToList());
        HojaResumen(libro.Worksheets.Add("Resumen"), nombre, alfas, items);
        HojaCriterios(libro.Worksheets.Add("Criterios"), parametros);

        using var ms = new MemoryStream();
        libro.SaveAs(ms);
        return ms.ToArray();
    }

    private static void HojaResumen(IXLWorksheet hoja, string nombre, List<DiagnosticoAlfaFila> alfas, List<DiagnosticoItemFila> items)
    {
        hoja.Cell(1, 1).Value = "Diagnóstico de pilotaje";
        hoja.Cell(1, 1).Style.Font.Bold = true;
        hoja.Cell(1, 1).Style.Font.FontSize = 14;
        hoja.Cell(2, 1).Value = nombre;
        hoja.Cell(3, 1).Value = $"Generado por el Banco de Reactivos el {DateTime.Now:dd/MM/yyyy HH:mm}";
        hoja.Cell(3, 1).Style.Font.Italic = true;

        string[] enc = ["Grado", "Alfa de Cronbach", "N de elementos", "Interpretación del alfa", "Ítems en el archivo",
                        "Conservar", "Revisar", "Descartar"];
        const int fila0 = 5;
        for (var c = 0; c < enc.Length; c++) hoja.Cell(fila0, c + 1).Value = enc[c];
        Encabezado(hoja.Range(fila0, 1, fila0, enc.Length), XLColor.FromHtml("#004A8A"));

        var r = fila0 + 1;
        foreach (var a in alfas)
        {
            var delGrado = items.Where(i => i.GradoId == a.GradoId).ToList();
            hoja.Cell(r, 1).Value = a.Grado;
            hoja.Cell(r, 2).Value = (double)a.Alfa;
            hoja.Cell(r, 2).Style.NumberFormat.Format = "0.000";
            hoja.Cell(r, 3).Value = a.NElementos;
            hoja.Cell(r, 4).Value = a.Interpretacion;
            hoja.Cell(r, 4).Style.Fill.BackgroundColor = a.Interpretacion switch
            {
                "Análisis más profundo" => XLColor.FromHtml("#F8D7DA"),
                "Indicado" => XLColor.FromHtml("#D4EDDA"),
                _ => XLColor.FromHtml("#FFF3CD"),
            };
            if (delGrado.Count == 0)
            {
                hoja.Cell(r, 5).Value = "Sin datos en el archivo";
                hoja.Cell(r, 5).Style.Font.Italic = true;
            }
            else
            {
                hoja.Cell(r, 5).Value = delGrado.Count;
                hoja.Cell(r, 6).Value = delGrado.Count(i => i.DictamenFinal == "Conservar");
                hoja.Cell(r, 7).Value = delGrado.Count(i => i.DictamenFinal == "Revisar");
                hoja.Cell(r, 8).Value = delGrado.Count(i => i.DictamenFinal == "Descartar");
            }
            r++;
        }

        // Advertencia cuando el archivo trae menos ítems que el cuadernillo: el diagnóstico de ese grado está incompleto.
        r++;
        foreach (var a in alfas.Where(a => a.ItemsCargados > 0 && a.ItemsCargados < a.NElementos))
        {
            hoja.Cell(r, 1).Value = $"Aviso: {a.Grado} tiene {a.ItemsCargados} de {a.NElementos} ítems en el archivo; su diagnóstico está incompleto.";
            hoja.Cell(r, 1).Style.Font.FontColor = XLColor.FromHtml("#9C2B2B");
            r++;
        }

        hoja.Column(1).Width = 24;
        for (var c = 2; c <= enc.Length; c++) hoja.Column(c).Width = 18;
        hoja.Column(4).Width = 26;
    }

    // Colores del encabezado de la hoja "IRT 6° PRIM" del área (paleta estándar de Office, medidos de su archivo).
    private static readonly Dictionary<string, string> ColoresEncabezadoArea = new()
    {
        ["grado"] = "#B7DEE8",
        ["asignatura"] = "#FCD5B4",
        ["item"] = "#CCC0DA",
        ["media_aciertos"] = "#E6B8B7",
        ["issues"] = "#00B0F0",
    };

    /// <param name="formatoResaltado">
    /// En el archivo del área solo la hoja de 6° de primaria trae encabezados de color, bordes en cada celda y la
    /// pestaña en azul; las demás van sin formato. Se respeta igual.
    /// </param>
    private static void HojaGrado(IXLWorksheet hoja, List<DiagnosticoItemFila> items, bool formatoResaltado)
    {
        var columnas = ColumnasArea.Concat(ColumnasSistema).ToArray();
        for (var c = 0; c < columnas.Length; c++) hoja.Cell(1, c + 1).Value = columnas[c];
        // Las del área quedan sin formato, como en su archivo; las columnas que agrega el sistema van en otro color para distinguirlas de las del área.
        Encabezado(hoja.Range(1, ColumnasArea.Length + 1, 1, columnas.Length), XLColor.FromHtml("#2E7D32"));

        var r = 2;
        foreach (var i in items)
        {
            var c = 1;
            Texto(hoja.Cell(r, c++), CodigoGradoArea(i.GradoClave));
            Texto(hoja.Cell(r, c++), i.Item.Split('_')[0]);
            Texto(hoja.Cell(r, c++), i.Item);
            Numero(hoja.Cell(r, c++), i.IrtDif);
            Numero(hoja.Cell(r, c++), i.IrtDisc);
            Numero(hoja.Cell(r, c++), i.N);
            Numero(hoja.Cell(r, c++), i.MediaAciertos);
            Numero(hoja.Cell(r, c++), i.DsAciertos);
            Numero(hoja.Cell(r, c++), i.Pbis);
            Numero(hoja.Cell(r, c++), i.PbisSiElim);
            Numero(hoja.Cell(r, c++), i.AlfaSiElim);
            Numero(hoja.Cell(r, c++), i.AlfaAsignatura);
            Marca(hoja.Cell(r, c++), i.XIrtDisc);
            Marca(hoja.Cell(r, c++), i.XIrtDif);
            Marca(hoja.Cell(r, c++), i.XPbis);
            Marca(hoja.Cell(r, c++), i.XDif);
            Marca(hoja.Cell(r, c++), i.XAlfa);
            hoja.Cell(r, c++).Value = i.Issues;
            Texto(hoja.Cell(r, c++), i.ReactivoClave);
            Texto(hoja.Cell(r, c++), i.Contenido);
            Texto(hoja.Cell(r, c++), i.Pda);
            Texto(hoja.Cell(r, c++), i.Elaborador);
            Texto(hoja.Cell(r, c++), i.DificultadJuez);
            Texto(hoja.Cell(r, c++), i.DificultadPropuesta);
            Texto(hoja.Cell(r, c++), i.DificultadEmpirica);
            Texto(hoja.Cell(r, c++), i.CoincideDificultad);
            Texto(hoja.Cell(r, c++), i.DictamenIssues);
            Texto(hoja.Cell(r, c++), i.DictamenMedia);
            var final = hoja.Cell(r, c++);
            Texto(final, i.DictamenFinal);
            final.Style.Font.Bold = true;
            final.Style.Fill.BackgroundColor = i.DictamenFinal switch
            {
                "Descartar" => XLColor.FromHtml("#F8D7DA"),
                "Revisar" => XLColor.FromHtml("#FFF3CD"),
                _ => XLColor.FromHtml("#D4EDDA"),
            };
            r++;
        }

        if (formatoResaltado)
        {
            hoja.SetTabColor(XLColor.FromHtml("#00B0F0"));
            for (var c = 0; c < ColumnasArea.Length; c++)
                if (ColoresEncabezadoArea.TryGetValue(ColumnasArea[c], out var color))
                    hoja.Cell(1, c + 1).Style.Fill.BackgroundColor = XLColor.FromHtml(color);
            var enc = hoja.Range(1, 1, 1, ColumnasArea.Length);
            enc.Style.Alignment.Horizontal = XLAlignmentHorizontalValues.Center;
            enc.Style.Alignment.Vertical = XLAlignmentVerticalValues.Center;
            enc.Style.Alignment.WrapText = true;
            hoja.Row(1).Height = 30;
            var tabla = hoja.Range(1, 1, Math.Max(r - 1, 1), ColumnasArea.Length);
            tabla.Style.Border.InsideBorder = XLBorderStyleValues.Thin;
            tabla.Style.Border.OutsideBorder = XLBorderStyleValues.Thin;
            tabla.Style.Border.InsideBorderColor = XLColor.Black;
            tabla.Style.Border.OutsideBorderColor = XLColor.Black;
        }

        hoja.Range(1, 1, Math.Max(r - 1, 1), columnas.Length).SetAutoFilter();
        hoja.SheetView.FreezeRows(1);
        for (var c = 1; c <= columnas.Length; c++) hoja.Column(c).Width = 13;
        hoja.Column(ColumnasArea.Length + 2).Width = 50;   // contenido
        hoja.Column(ColumnasArea.Length + 3).Width = 50;   // pda
        hoja.Column(ColumnasArea.Length + 4).Width = 24;   // elaborador
    }

    /// <summary>
    /// Igual que la hoja del área: un bloque por grado cada cuatro columnas con el título del grado, "Estadísticas de
    /// fiabilidad" y la tabla Alfa de Cronbach / N de elementos.
    /// </summary>
    private static void HojaAlfa(IXLWorksheet hoja, List<DiagnosticoAlfaFila> alfas)
    {
        var col = 1;
        foreach (var a in alfas)
        {
            var titulo = hoja.Range(1, col, 1, col + 1);
            titulo.Merge();
            titulo.FirstCell().Value = TituloAlfa(a.GradoClave, a.Grado);
            titulo.Style.Fill.BackgroundColor = XLColor.FromHtml(ColorAlfa(a.GradoClave));
            titulo.Style.Alignment.Horizontal = XLAlignmentHorizontalValues.Center;

            var sub = hoja.Range(2, col, 2, col + 1);
            sub.Merge();
            sub.FirstCell().Value = "Estadísticas de fiabilidad";
            sub.Style.Font.Bold = true;
            sub.Style.Font.FontColor = XLColor.FromHtml("#993300");
            sub.Style.Alignment.Horizontal = XLAlignmentHorizontalValues.Center;

            hoja.Cell(3, col).Value = "Alfa de Cronbach";
            hoja.Cell(3, col + 1).Value = "N de elementos";
            var enc = hoja.Range(3, col, 3, col + 1);
            enc.Style.Font.FontColor = XLColor.FromHtml("#333399");
            enc.Style.Alignment.Horizontal = XLAlignmentHorizontalValues.Center;
            enc.Style.Alignment.WrapText = true;
            enc.Style.Border.BottomBorder = XLBorderStyleValues.Thin;
            enc.Style.Border.BottomBorderColor = XLColor.FromHtml("#993366");

            hoja.Cell(4, col).Value = (double)a.Alfa;
            hoja.Cell(4, col).Style.NumberFormat.Format = "0.000";
            hoja.Cell(4, col).Style.Border.RightBorder = XLBorderStyleValues.Thin;
            hoja.Cell(4, col + 1).Value = a.NElementos;

            hoja.Column(col).Width = 12;
            hoja.Column(col + 1).Width = 12;
            col += 4;
        }
        hoja.Row(3).Height = 30;
    }

    private static void HojaCriterios(IXLWorksheet hoja, List<ParametroFila> parametros)
    {
        hoja.Cell(1, 1).Value = "Criterios con que se generó este archivo";
        hoja.Cell(1, 1).Style.Font.Bold = true;
        hoja.Cell(1, 1).Style.Font.FontSize = 13;

        string[][] reglas =
        [
            ["issues", "Número de columnas x_* marcadas con *", "Verificado en el archivo del área"],
            ["x_alfa", "Se marca si alfa_si_elim > alfa (quitar el ítem mejora el alfa)", "Verificado en el archivo del área"],
            ["x_pbis", "Se marca si pbis < 0.20", "Verificado en el archivo del área"],
            ["x_irt_dif", "Se marca si |irt_dif| > 3", "Verificado en el archivo del área"],
            ["x_irt_disc", "Se marca si irt_disc < 0.5", "Deducido del archivo del área: confirmar"],
            ["x_dif", "Se importa tal cual: en el archivo de ejemplo nunca se activa", "Por confirmar con el área"],
            ["dictamen_issues", "0 issues: Conservar · 1 y 2: Revisar · desde PSICO_ISSUES_DESCARTAR: Descartar", "Reunión del 19/11/2026"],
            ["dictamen_media", "Media ≥ PSICO_MEDIA_ALTA: Descartar · media ≤ PSICO_MEDIA_BAJA: Revisar", "Reunión del 19/11/2026; el umbral bajo es supuesto"],
            ["dictamen_final", "El más severo entre dictamen_issues y dictamen_media", "Reunión del 19/11/2026"],
            ["dificultad_empirica", "Media ≥ PSICO_DIF_F_MIN: F · ≤ PSICO_DIF_D_MAX: D · en medio: M", "Supuesto: confrontar con el nivel de dificultad (reunión)"],
            ["dificultad_dictaminada", "La letra que más eligieron los jueces en el ciclo vigente del reactivo", "Sistema"],
            ["reactivo, contenido, pda…", "Vacías si el grado no está ligado a su cuadernillo de pilotaje", "Sistema"],
        ];
        string[] enc = ["Columna", "Regla", "Origen"];
        for (var c = 0; c < enc.Length; c++) hoja.Cell(3, c + 1).Value = enc[c];
        Encabezado(hoja.Range(3, 1, 3, 3), XLColor.FromHtml("#004A8A"));
        var r = 4;
        foreach (var fila in reglas)
        {
            for (var c = 0; c < fila.Length; c++) Texto(hoja.Cell(r, c + 1), fila[c]);
            r++;
        }

        r += 1;
        string[] encP = ["Parámetro", "Valor", "Descripción"];
        for (var c = 0; c < encP.Length; c++) hoja.Cell(r, c + 1).Value = encP[c];
        Encabezado(hoja.Range(r, 1, r, 3), XLColor.FromHtml("#004A8A"));
        r++;
        foreach (var p in parametros)
        {
            Texto(hoja.Cell(r, 1), p.Clave);
            Texto(hoja.Cell(r, 2), p.Valor);
            Texto(hoja.Cell(r, 3), p.Descripcion);
            r++;
        }

        hoja.Column(1).Width = 26;
        hoja.Column(2).Width = 70;
        hoja.Column(3).Width = 60;
    }

    // ---------- Apoyo ----------

    private static void Encabezado(IXLRange rango, XLColor fondo)
    {
        rango.Style.Font.Bold = true;
        rango.Style.Font.FontColor = XLColor.White;
        rango.Style.Fill.BackgroundColor = fondo;
    }

    /// <summary>Siempre como texto: un contenido que empiece con "=" no debe interpretarse como fórmula.</summary>
    private static void Texto(IXLCell celda, string? valor)
    {
        if (string.IsNullOrEmpty(valor)) return;
        celda.SetValue(valor);
        celda.Style.NumberFormat.Format = "@";
    }

    private static void Numero(IXLCell celda, double? valor)
    {
        if (valor is { } v) celda.Value = v;
    }

    private static void Numero(IXLCell celda, int? valor)
    {
        if (valor is { } v) celda.Value = v;
    }

    private static void Marca(IXLCell celda, bool marcada)
    {
        if (marcada) celda.SetValue("*");
    }

    /// <summary>Orden de las hojas en el archivo del área: secundaria de menor a mayor y luego primaria de mayor a menor.</summary>
    private static int OrdenArea(string clave) =>
        clave.Length == 2 && char.IsDigit(clave[1])
            ? (clave[0] == 'S' ? clave[1] - '0' : 10 + (9 - (clave[1] - '0')))
            : 100;

    /// <summary>Nombres de hoja tal como los usa el área, para que reconozcan su archivo.</summary>
    private static string HojaArea(string clave, string grado) => clave switch
    {
        "S1" => "IRT 1° SECU",
        "S2" => "IRT 2° Secu",
        "S3" => "IRT 3° Secu",
        "P6" => "IRT 6° PRIM",
        "P5" => "IRT 5° Primaria",
        "P4" => "IRT 4° Prim",
        "P3" => "IRT 3° Primaria",
        _ => $"IRT {grado}",
    };

    private static string TituloAlfa(string clave, string grado) => clave switch
    {
        "S1" => "1ro Secundaria",
        "S2" => "2do Secundaria",
        "S3" => "3ro Secundaria",
        "P6" => "6to Primaria",
        "P5" => "5to Primaria",
        "P4" => "4to Primaria",
        "P3" => "3ro Primaria",
        _ => grado,
    };

    private static string ColorAlfa(string clave) => clave switch
    {
        "S1" => "#FFFF00",
        "S2" => "#CCC0DA",
        "P6" => "#DCE6F1",
        "P5" => "#FDE9D9",
        "P4" => "#F2DCDB",
        "P3" => "#D8E4BC",
        _ => "#EDEDED",
    };

    /// <summary>Código de grado del archivo del área: P6 → PRI_6, S2 → SEC_2.</summary>
    private static string CodigoGradoArea(string clave) =>
        clave.Length == 2 ? (clave[0] == 'S' ? "SEC_" : "PRI_") + clave[1] : clave;

    /// <summary>Excel no admite más de 31 caracteres ni : \ / ? * [ ] en el nombre de una hoja.</summary>
    private static string NombreHoja(string nombre)
    {
        var limpio = new string(nombre.Where(ch => ":\\/?*[]".IndexOf(ch) < 0).ToArray());
        return limpio.Length <= 31 ? limpio : limpio[..31];
    }

    private static string NombreArchivo(string nombre)
    {
        var limpio = new string(nombre.Select(ch => char.IsLetterOrDigit(ch) ? ch : '_').ToArray()).Trim('_');
        while (limpio.Contains("__")) limpio = limpio.Replace("__", "_");
        return limpio.Length <= 60 ? limpio : limpio[..60];
    }
}
