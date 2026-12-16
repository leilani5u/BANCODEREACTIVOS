using System.Buffers.Binary;
using System.Globalization;
using System.Text.Json;
using BancoReactivos.Api.Auditoria;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using ClosedXML.Excel;
using Dapper;
using DocumentFormat.OpenXml;
using DocumentFormat.OpenXml.Packaging;
using DocumentFormat.OpenXml.Wordprocessing;
using A = DocumentFormat.OpenXml.Drawing;
using DW = DocumentFormat.OpenXml.Drawing.Wordprocessing;
using PIC = DocumentFormat.OpenXml.Drawing.Pictures;

namespace BancoReactivos.Api.Examenes;

/// <summary>
/// Productos finales de una evaluación (reunión del 15/12/2026): el cuadernillo en Word y la tabla de especificaciones
/// en Excel. Solo ADMIN y DISEÑADOR (los mismos permisos de <see cref="ExamenServicio.ObtenerAsync"/>); cada reactivo se
/// descifra con <see cref="ReactivoServicio.ObtenerAsync"/>, que vuelve a revisar el acceso. Cada descarga queda en la
/// bitácora porque saca contenido confidencial del sistema.
/// </summary>
internal sealed class ExportacionExamenServicio(
    ExamenServicio examenes, ReactivoServicio reactivos, FabricaConexiones fabrica, IUsuarioActual usuario)
{
    public const string TipoXlsx = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    public const string TipoDocx = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";

    public async Task<ArchivoExportado> CuadernilloWordAsync(int examenId, bool conClave, CancellationToken ct)
    {
        var (examen, detalle) = await CargarAsync(examenId, ct);
        var bytes = CuadernilloWord.Generar(examen, detalle, conClave);
        await RegistrarAsync(examenId, "EXPORTAR_CUADERNILLO", "docx", new { Reactivos = detalle.Count, ConClave = conClave }, ct);
        return new ArchivoExportado(bytes, TipoDocx, $"Cuadernillo_{NombreArchivo(examen.Clave)}.docx");
    }

    public async Task<ArchivoExportado> EspecificacionesAsync(int examenId, CancellationToken ct)
    {
        var (examen, detalle) = await CargarAsync(examenId, ct);
        await using var cn = await fabrica.AbrirAsync(ct);
        var dificultades = (await cn.QueryAsync<(byte Id, string Nombre)>(new CommandDefinition(
            "SELECT GradoDificultadId, Nombre FROM dbo.CatGradoDificultad", cancellationToken: ct))).ToDictionary(d => d.Id, d => d.Nombre);
        var trayectoria = (await cn.QueryAsync<TrayectoriaReactivo>(new CommandDefinition(SqlTrayectoria,
            new { examenId }, cancellationToken: ct))).ToDictionary(t => t.ReactivoId);

        var bytes = TablaEspecificaciones.Generar(examen, detalle, dificultades, trayectoria);
        await RegistrarAsync(examenId, "EXPORTAR_ESPECIFICACION", "xlsx", new { Reactivos = detalle.Count }, ct);
        return new ArchivoExportado(bytes, TipoXlsx, $"Tabla_especificaciones_{NombreArchivo(examen.Clave)}.xlsx");
    }

    private async Task<(ExamenDetalle Examen, List<ReactivoDetalle> Detalle)> CargarAsync(int examenId, CancellationToken ct)
    {
        var examen = await examenes.ObtenerAsync(examenId, ct);      // exige ADMIN o DISEÑADOR
        if (examen.Reactivos.Count == 0) throw new ConflictoException("La evaluación aún no tiene reactivos.");
        var detalle = new List<ReactivoDetalle>(examen.Reactivos.Count);
        foreach (var r in examen.Reactivos) detalle.Add(await reactivos.ObtenerAsync(r.ReactivoId, ct));
        return (examen, detalle);
    }

    private async Task RegistrarAsync(int examenId, string accion, string formato, object resumen, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
              VALUES (@u, 'Examen', @examenId, NULL, @accion, @formato, @resumen)",
            new { u = usuario.Id, examenId, accion, formato, resumen = JsonSerializer.Serialize(resumen) }, cancellationToken: ct));
    }

    private static string NombreArchivo(string clave)
    {
        var invalidos = Path.GetInvalidFileNameChars();
        var limpio = new string(clave.Select(c => invalidos.Contains(c) || char.IsWhiteSpace(c) ? '_' : c).ToArray());
        return limpio.Length == 0 ? "evaluacion" : limpio;
    }

    /// <summary>Fechas del proceso de cada reactivo de la evaluación (sin nombres: el documento se comparte).</summary>
    private const string SqlTrayectoria = @"
        SELECT r.ReactivoId, r.FechaCreacion AS Alta,
               (SELECT COUNT(*) FROM dbo.ReactivoVersion v WHERE v.ReactivoId = r.ReactivoId AND v.Motivo IN ('EDICION', 'JUEZ')) AS Ediciones,
               (SELECT MAX(rp.FechaConclusion) FROM dbo.RevisionPar rp
                 WHERE rp.ReactivoId = r.ReactivoId AND rp.EstatusRevisionParId = 2) AS RevisionParAprobada,
               (SELECT COUNT(*) FROM dbo.RevisionPar rp
                 WHERE rp.ReactivoId = r.ReactivoId AND rp.EstatusRevisionParId = 3) AS Devoluciones,
               (SELECT MAX(b.FechaHora) FROM dbo.Bitacora b
                 WHERE b.ReactivoId = r.ReactivoId AND b.Entidad = 'Reactivo' AND b.Campo = 'EstatusReactivoId' AND b.ValorNuevo = '6') AS Piloteado,
               (SELECT TOP (1) d.DictamenFinal FROM dbo.vw_DiagnosticoItem d
                  JOIN dbo.DiagnosticoPilotaje p ON p.DiagnosticoId = d.DiagnosticoId
                 WHERE d.ReactivoId = r.ReactivoId ORDER BY p.FechaCarga DESC) AS DictamenPilotaje,
               (SELECT COUNT(*) FROM dbo.ReactivoAsignacion a
                 WHERE a.ReactivoId = r.ReactivoId AND a.Ciclo = r.CicloActual AND a.EstatusAsignacionId = 3) AS JuecesConcluidos,
               (SELECT MAX(a.FechaConclusion) FROM dbo.ReactivoAsignacion a
                 WHERE a.ReactivoId = r.ReactivoId AND a.Ciclo = r.CicloActual AND a.EstatusAsignacionId = 3) AS JueceoConcluido,
               CASE WHEN r.EstatusReactivoId IN (3, 7) THEN
                   (SELECT MAX(b.FechaHora) FROM dbo.Bitacora b
                     WHERE b.ReactivoId = r.ReactivoId AND b.Entidad = 'Reactivo' AND b.Campo = 'EstatusReactivoId'
                       AND b.ValorNuevo = CAST(r.EstatusReactivoId AS varchar(3))) END AS Dictamen
        FROM dbo.ExamenReactivo er
        JOIN dbo.Reactivo r ON r.ReactivoId = er.ReactivoId
        WHERE er.ExamenId = @examenId";
}

internal sealed class TrayectoriaReactivo
{
    public int ReactivoId { get; set; }
    public DateTime Alta { get; set; }
    public int Ediciones { get; set; }
    public DateTime? RevisionParAprobada { get; set; }
    public int Devoluciones { get; set; }
    public DateTime? Piloteado { get; set; }
    public string? DictamenPilotaje { get; set; }
    public int JuecesConcluidos { get; set; }
    public DateTime? JueceoConcluido { get; set; }
    public DateTime? Dictamen { get; set; }
}

internal static class Opciones
{
    private const string Letras = "ABCDEFGHIJKLMNOPQRST";
    public static string Letra(int i) => i < Letras.Length ? Letras[i].ToString() : (i + 1).ToString(CultureInfo.InvariantCulture);
    public static List<RespuestaSalida> Ordenadas(ReactivoDetalle r) => [.. r.Respuestas.OrderBy(o => o.Orden)];
    public static string Correctas(ReactivoDetalle r) =>
        string.Join(", ", Ordenadas(r).Select((o, i) => o.EsCorrecta ? Letra(i) : null).Where(l => l is not null));
    public static string Fecha(DateTime? f) => f?.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture) ?? "";
}

// ---------- Tabla de especificaciones (Excel) ----------

internal static class TablaEspecificaciones
{
    private const int MaxCelda = 32_000;

    public static byte[] Generar(ExamenDetalle examen, List<ReactivoDetalle> detalle,
        IReadOnlyDictionary<byte, string> dificultades, IReadOnlyDictionary<int, TrayectoriaReactivo> trayectoria)
    {
        using var libro = new XLWorkbook();
        var items = examen.Reactivos;

        // Hoja 1: especificaciones
        var hoja = libro.Worksheets.Add("Especificaciones");
        var fila = Encabezado(hoja, "Tabla de especificaciones", examen);
        string[] columnas =
        [
            "Núm.", "Clave del reactivo", "Campo formativo", "Disciplina", "Grado", "Contenido", "PDA", "Descriptor del PDA",
            "Dificultad propuesta", "Dificultad de jueces (promedio)", "Opciones", "Respuesta correcta",
            "Argumentación de la respuesta correcta", "Imagen", "Estatus", "Ciclo",
        ];
        var inicio = fila;
        Titulos(hoja, fila, columnas);
        for (var i = 0; i < detalle.Count; i++)
        {
            var r = detalle[i];
            var item = items[i];
            fila++;
            var tieneImagen = r.Imagen is not null || r.Respuestas.Any(o => o.Imagen is not null);
            object?[] valores =
            [
                i + 1, r.Clave, r.CampoFormativo, r.Area, r.Grado, r.Contenido, r.Pda, r.PdaDescriptor,
                r.GradoDificultadPropuestoId is { } g ? dificultades.GetValueOrDefault(g, "") : "",
                item.DificultadPromedio, r.Respuestas.Count, Opciones.Correctas(r), r.Argumentacion,
                tieneImagen ? "Sí" : "No", item.EstatusReactivo, (int)r.CicloActual,
            ];
            Escribir(hoja, fila, valores);
        }
        Formato(hoja, inicio, fila, columnas.Length, [6, 16, 22, 20, 14, 40, 40, 40, 14, 14, 9, 12, 60, 9, 14, 7]);
        hoja.Column(10).Style.NumberFormat.Format = "0.00";

        // Hoja 2: trayectoria de cada reactivo (sustento del proceso)
        var tray = libro.Worksheets.Add("Trayectoria");
        fila = Encabezado(tray, "Trayectoria de los reactivos", examen);
        string[] columnasTray =
        [
            "Núm.", "Clave del reactivo", "Elaborado", "Ediciones", "Devoluciones de revisión par", "Revisión par aprobada",
            "Piloteado", "Dictamen del pilotaje", "Jueces que concluyeron", "Jueceo concluido", "Estatus actual", "Fecha del dictamen",
        ];
        inicio = fila;
        Titulos(tray, fila, columnasTray);
        for (var i = 0; i < detalle.Count; i++)
        {
            var r = detalle[i];
            var t = trayectoria.GetValueOrDefault(r.ReactivoId);
            fila++;
            object?[] valores =
            [
                i + 1, r.Clave, Opciones.Fecha(t?.Alta), t?.Ediciones ?? 0, t?.Devoluciones ?? 0, Opciones.Fecha(t?.RevisionParAprobada),
                Opciones.Fecha(t?.Piloteado), t?.DictamenPilotaje, t?.JuecesConcluidos ?? 0, Opciones.Fecha(t?.JueceoConcluido),
                items[i].EstatusReactivo, Opciones.Fecha(t?.Dictamen),
            ];
            Escribir(tray, fila, valores);
        }
        Formato(tray, inicio, fila, columnasTray.Length, [6, 16, 12, 10, 14, 14, 12, 16, 12, 14, 14, 14]);

        using var ms = new MemoryStream();
        libro.SaveAs(ms);
        return ms.ToArray();
    }

    private static int Encabezado(IXLWorksheet hoja, string titulo, ExamenDetalle e)
    {
        hoja.Cell(1, 1).Value = titulo;
        hoja.Cell(1, 1).Style.Font.Bold = true;
        hoja.Cell(1, 1).Style.Font.FontSize = 14;
        hoja.Cell(2, 1).Value = "Evaluación";
        hoja.Cell(2, 2).Value = Texto($"{e.Clave} · {e.Nombre}");
        hoja.Cell(3, 1).Value = "Etapa";
        hoja.Cell(3, 2).Value = $"{e.Etapa} ({e.Estatus})";
        hoja.Cell(4, 1).Value = "Fecha de aplicación";
        hoja.Cell(4, 2).Value = e.FechaAplicacion is null ? "Por definir" : Opciones.Fecha(e.FechaAplicacion);
        hoja.Cell(5, 1).Value = "Generada";
        hoja.Cell(5, 2).Value = DateTime.Now.ToString("dd/MM/yyyy HH:mm", CultureInfo.InvariantCulture);
        hoja.Range(2, 1, 5, 1).Style.Font.Bold = true;
        hoja.Cell(6, 1).Value = "Documento confidencial: contiene las respuestas correctas.";
        hoja.Cell(6, 1).Style.Font.Italic = true;
        return 8;
    }

    private static void Titulos(IXLWorksheet hoja, int fila, string[] columnas)
    {
        for (var c = 0; c < columnas.Length; c++) hoja.Cell(fila, c + 1).Value = columnas[c];
        var rango = hoja.Range(fila, 1, fila, columnas.Length);
        rango.Style.Font.Bold = true;
        rango.Style.Font.FontColor = XLColor.White;
        rango.Style.Fill.BackgroundColor = XLColor.FromHtml("#004B87");
        rango.Style.Alignment.WrapText = true;
        rango.Style.Alignment.Vertical = XLAlignmentVerticalValues.Center;
    }

    private static void Escribir(IXLWorksheet hoja, int fila, object?[] valores)
    {
        for (var c = 0; c < valores.Length; c++)
        {
            var celda = hoja.Cell(fila, c + 1);
            switch (valores[c])
            {
                case null: break;
                case int n: celda.Value = n; break;
                case decimal d: celda.Value = d; break;
                case var v: celda.Value = Texto(v.ToString() ?? ""); celda.Style.NumberFormat.Format = "@"; break;
            }
        }
    }

    /// <summary>El contenido viene de usuarios: se neutralizan fórmulas y se recorta al límite de Excel.</summary>
    private static string Texto(string s)
    {
        var t = BitacoraServicio.Neutralizar(s);
        return t.Length > MaxCelda ? t[..MaxCelda] + "…" : t;
    }

    private static void Formato(IXLWorksheet hoja, int inicio, int fin, int columnas, int[] anchos)
    {
        var tabla = hoja.Range(inicio, 1, fin, columnas);
        tabla.Style.Border.OutsideBorder = XLBorderStyleValues.Thin;
        tabla.Style.Border.InsideBorder = XLBorderStyleValues.Thin;
        tabla.Style.Border.OutsideBorderColor = XLColor.FromHtml("#C9CED6");
        tabla.Style.Border.InsideBorderColor = XLColor.FromHtml("#C9CED6");
        if (fin > inicio)
        {
            var cuerpo = hoja.Range(inicio + 1, 1, fin, columnas);
            cuerpo.Style.Alignment.WrapText = true;
            cuerpo.Style.Alignment.Vertical = XLAlignmentVerticalValues.Top;
        }
        for (var c = 0; c < anchos.Length; c++) hoja.Column(c + 1).Width = anchos[c];
        hoja.SheetView.FreezeRows(inicio);
        hoja.Range(inicio, 1, fin, columnas).SetAutoFilter();
        hoja.PageSetup.PageOrientation = XLPageOrientation.Landscape;
        hoja.PageSetup.FitToPages(1, 0);
        hoja.PageSetup.SetRowsToRepeatAtTop(inicio, inicio);
    }
}

// ---------- Cuadernillo (Word) ----------

internal static class CuadernilloWord
{
    private const long EmuPorPixel = 9525;               // 96 ppp
    private const long EmuPorPulgada = 914400;

    public static byte[] Generar(ExamenDetalle examen, List<ReactivoDetalle> detalle, bool conClave)
    {
        using var ms = new MemoryStream();
        using (var doc = WordprocessingDocument.Create(ms, WordprocessingDocumentType.Document))
        {
            var main = doc.AddMainDocumentPart();
            Estilos(main);
            var cuerpo = new Body();
            main.Document = new Document(cuerpo);
            var c = new Constructor(main);

            // Portada
            cuerpo.Append(Parrafo(examen.Nombre, negrita: true, tamano: 32, despues: 80));
            if (!string.IsNullOrWhiteSpace(examen.Descripcion)) cuerpo.Append(Parrafo(examen.Descripcion, despues: 160));
            cuerpo.Append(Dato("Clave", examen.Clave));
            cuerpo.Append(Dato("Fecha de aplicación", examen.FechaAplicacion is null ? "Por definir" : Opciones.Fecha(examen.FechaAplicacion)));
            cuerpo.Append(Dato("Reactivos", detalle.Count.ToString(CultureInfo.InvariantCulture)));
            cuerpo.Append(Dato("Nombre del alumno", "______________________________________________"));
            // El orden de los hijos de w:pPr lo fija el esquema: bordes, sombreado y después el espaciado.
            var instr = new Paragraph(new ParagraphProperties(
                new ParagraphBorders(new BottomBorder { Val = BorderValues.Single, Size = 12, Color = "111111", Space = 8 }),
                new Shading { Val = ShadingPatternValues.Clear, Fill = "F3F5F8", Color = "auto" },
                new SpacingBetweenLines { Before = "200", After = "240" }));
            AgregarTexto(instr, "Lee con atención cada pregunta y elige una sola respuesta. Marca tu respuesta en la hoja de respuestas.");
            cuerpo.Append(instr);

            // Reactivos
            for (var i = 0; i < detalle.Count; i++)
            {
                var r = detalle[i];
                var enunciado = new Paragraph(Propiedades(antes: 240, despues: 100, izquierda: 360, colgante: 360, mantenerConSiguiente: true));
                enunciado.Append(Corrida($"{i + 1}.\t", negrita: true));
                AgregarTexto(enunciado, r.Descripcion);
                cuerpo.Append(enunciado);
                if (r.Imagen is { } img && c.Imagen(img, 6.0, 3.4) is { } dibujo)
                    cuerpo.Append(new Paragraph(Propiedades(despues: 100, izquierda: 360, mantenerConSiguiente: true), new Run(dibujo)));

                var ops = Opciones.Ordenadas(r);
                for (var j = 0; j < ops.Count; j++)
                {
                    var o = ops[j];
                    var p = new Paragraph(Propiedades(despues: 60, izquierda: 720, colgante: 360, mantenerConSiguiente: j < ops.Count - 1));
                    p.Append(Corrida($"{Opciones.Letra(j)})\t", negrita: true));
                    if (!string.IsNullOrWhiteSpace(o.Texto)) AgregarTexto(p, o.Texto);
                    if (o.Imagen is { } oi && c.Imagen(oi, 2.6, 1.6) is { } d)
                    {
                        if (!string.IsNullOrWhiteSpace(o.Texto)) p.Append(new Run(new Break()));
                        p.Append(new Run(d));
                    }
                    cuerpo.Append(p);
                }
            }

            // Clave de respuestas en página aparte
            if (conClave)
            {
                cuerpo.Append(new Paragraph(new Run(new Break { Type = BreakValues.Page })));
                cuerpo.Append(Parrafo($"Clave de respuestas · {examen.Clave}", negrita: true, tamano: 26, despues: 160));
                var tabla = Tabla(["Núm.", "Respuesta", "Reactivo", "Disciplina", "Grado"]);
                for (var i = 0; i < detalle.Count; i++)
                {
                    var r = detalle[i];
                    tabla.Append(FilaTabla([(i + 1).ToString(CultureInfo.InvariantCulture), Opciones.Correctas(r), r.Clave, r.Area, r.Grado ?? "—"]));
                }
                cuerpo.Append(tabla);
            }

            cuerpo.Append(Seccion(main));
            main.Document.Save();
        }
        return ms.ToArray();
    }

    // ---- Párrafos y texto ----

    private static ParagraphProperties Propiedades(int antes = 0, int despues = 0, int izquierda = 0, int colgante = 0,
        bool mantenerConSiguiente = false)
    {
        var pp = new ParagraphProperties();
        if (mantenerConSiguiente) pp.Append(new KeepNext());
        pp.Append(new SpacingBetweenLines { Before = antes.ToString(CultureInfo.InvariantCulture), After = despues.ToString(CultureInfo.InvariantCulture) });
        if (izquierda > 0 || colgante > 0)
        {
            var sangria = new Indentation { Left = izquierda.ToString(CultureInfo.InvariantCulture) };
            if (colgante > 0) sangria.Hanging = colgante.ToString(CultureInfo.InvariantCulture);
            pp.Append(sangria);
        }
        return pp;
    }

    private static Paragraph Parrafo(string texto, bool negrita = false, int tamano = 0, int antes = 0, int despues = 120)
    {
        var p = new Paragraph(Propiedades(antes, despues));
        AgregarTexto(p, texto, negrita, tamano);
        return p;
    }

    private static Paragraph Dato(string etiqueta, string valor)
    {
        var p = new Paragraph(Propiedades(despues: 60));
        p.Append(Corrida($"{etiqueta}: ", negrita: true));
        p.Append(Corrida(valor));
        return p;
    }

    private static Run Corrida(string texto, bool negrita = false, int tamano = 0)
    {
        var rp = new RunProperties();
        if (negrita) rp.Append(new Bold());
        if (tamano > 0) rp.Append(new FontSize { Val = tamano.ToString(CultureInfo.InvariantCulture) });
        var run = new Run();
        if (rp.HasChildren) run.Append(rp);
        var partes = texto.Split('\t');
        for (var i = 0; i < partes.Length; i++)
        {
            if (i > 0) run.Append(new TabChar());
            if (partes[i].Length > 0) run.Append(new Text(Limpiar(partes[i])) { Space = SpaceProcessingModeValues.Preserve });
        }
        return run;
    }

    /// <summary>Respeta los saltos de línea del texto capturado.</summary>
    private static void AgregarTexto(Paragraph p, string texto, bool negrita = false, int tamano = 0)
    {
        var lineas = texto.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
        for (var i = 0; i < lineas.Length; i++)
        {
            if (i > 0) p.Append(new Run(new Break()));
            if (lineas[i].Length > 0) p.Append(Corrida(lineas[i], negrita, tamano));
        }
    }

    /// <summary>XML no admite caracteres de control: se quitan (salvo tabulador, que se trata aparte).</summary>
    private static string Limpiar(string s) =>
        s.Any(ch => char.IsControl(ch)) ? new string(s.Where(ch => !char.IsControl(ch)).ToArray()) : s;

    // ---- Tabla de la clave ----

    private static Table Tabla(string[] titulos)
    {
        var borde = () => new TableBorders(
            new TopBorder { Val = BorderValues.Single, Size = 4, Color = "C9CED6" },
            new LeftBorder { Val = BorderValues.Single, Size = 4, Color = "C9CED6" },
            new BottomBorder { Val = BorderValues.Single, Size = 4, Color = "C9CED6" },
            new RightBorder { Val = BorderValues.Single, Size = 4, Color = "C9CED6" },
            new InsideHorizontalBorder { Val = BorderValues.Single, Size = 4, Color = "C9CED6" },
            new InsideVerticalBorder { Val = BorderValues.Single, Size = 4, Color = "C9CED6" });
        var tabla = new Table(
            new TableProperties(new TableWidth { Type = TableWidthUnitValues.Pct, Width = "5000" }, borde()),
            new TableGrid(titulos.Select(_ => new GridColumn { Width = (10426 / titulos.Length).ToString(CultureInfo.InvariantCulture) })));
        var encabezado = FilaTabla(titulos, negrita: true);
        encabezado.PrependChild(new TableRowProperties(new TableHeader()));
        tabla.Append(encabezado);
        return tabla;
    }

    private static TableRow FilaTabla(string[] celdas, bool negrita = false) =>
        new(celdas.Select(t => new TableCell(new Paragraph(Propiedades(antes: 40, despues: 40), Corrida(t, negrita)))));

    // ---- Documento ----

    private static void Estilos(MainDocumentPart main)
    {
        var estilos = main.AddNewPart<StyleDefinitionsPart>();
        estilos.Styles = new Styles(new DocDefaults(
            new RunPropertiesDefault(new RunPropertiesBaseStyle(
                new RunFonts { Ascii = "Arial", HighAnsi = "Arial", ComplexScript = "Arial", EastAsia = "Arial" },
                new FontSize { Val = "23" }, new FontSizeComplexScript { Val = "23" },
                new Languages { Val = "es-MX" })),
            new ParagraphPropertiesDefault(new ParagraphPropertiesBaseStyle(
                new SpacingBetweenLines { After = "0", Line = "276", LineRule = LineSpacingRuleValues.Auto }))));
    }

    /// <summary>Hoja carta con el aviso de confidencialidad y el número de página al pie.</summary>
    private static SectionProperties Seccion(MainDocumentPart main)
    {
        var pie = main.AddNewPart<FooterPart>();
        var p = new Paragraph(new ParagraphProperties(new Justification { Val = JustificationValues.Center }));
        var rp = () => new RunProperties(new Color { Val = "555555" }, new FontSize { Val = "16" });
        p.Append(new Run(rp(), new Text("Secretaría de Educación de Guanajuato · Material confidencial · Prohibida su reproducción · Página ")
            { Space = SpaceProcessingModeValues.Preserve }));
        p.Append(new Run(rp(), new FieldChar { FieldCharType = FieldCharValues.Begin }));
        p.Append(new Run(rp(), new FieldCode(" PAGE ") { Space = SpaceProcessingModeValues.Preserve }));
        p.Append(new Run(rp(), new FieldChar { FieldCharType = FieldCharValues.Separate }));
        p.Append(new Run(rp(), new Text("1")));
        p.Append(new Run(rp(), new FieldChar { FieldCharType = FieldCharValues.End }));
        pie.Footer = new Footer(p);
        pie.Footer.Save();

        return new SectionProperties(
            new FooterReference { Type = HeaderFooterValues.Default, Id = main.GetIdOfPart(pie) },
            new PageSize { Width = 12240U, Height = 15840U },
            new PageMargin { Top = 1020, Bottom = 1020, Left = 907U, Right = 907U, Header = 567U, Footer = 567U, Gutter = 0U });
    }

    /// <summary>Agrega las imágenes al paquete y arma los dibujos en línea.</summary>
    private sealed class Constructor(MainDocumentPart main)
    {
        private uint id;

        public Drawing? Imagen(ImagenSalida img, double anchoMaxPulgadas, double altoMaxPulgadas)
        {
            var tipo = img.TipoMime switch
            {
                "image/png" => ImagePartType.Png,
                "image/jpeg" => ImagePartType.Jpeg,
                "image/gif" => ImagePartType.Gif,
                _ => (PartTypeInfo?)null,
            };
            if (tipo is null || DimensionesImagen.Leer(img.Contenido) is not { } dim) return null;

            var parte = main.AddImagePart(tipo.Value);
            using (var s = new MemoryStream(img.Contenido)) parte.FeedData(s);
            var rel = main.GetIdOfPart(parte);

            long cx = dim.Ancho * EmuPorPixel, cy = dim.Alto * EmuPorPixel;
            var escala = Math.Min(1.0, Math.Min(anchoMaxPulgadas * EmuPorPulgada / cx, altoMaxPulgadas * EmuPorPulgada / cy));
            cx = (long)(cx * escala);
            cy = (long)(cy * escala);
            var n = ++id;

            return new Drawing(new DW.Inline(
                new DW.Extent { Cx = cx, Cy = cy },
                new DW.EffectExtent { LeftEdge = 0L, TopEdge = 0L, RightEdge = 0L, BottomEdge = 0L },
                new DW.DocProperties { Id = n, Name = $"Imagen {n}" },
                new DW.NonVisualGraphicFrameDrawingProperties(new A.GraphicFrameLocks { NoChangeAspect = true }),
                new A.Graphic(new A.GraphicData(
                    new PIC.Picture(
                        new PIC.NonVisualPictureProperties(
                            new PIC.NonVisualDrawingProperties { Id = 0U, Name = $"imagen{n}" },
                            new PIC.NonVisualPictureDrawingProperties()),
                        new PIC.BlipFill(new A.Blip { Embed = rel }, new A.Stretch(new A.FillRectangle())),
                        new PIC.ShapeProperties(
                            new A.Transform2D(new A.Offset { X = 0L, Y = 0L }, new A.Extents { Cx = cx, Cy = cy }),
                            new A.PresetGeometry(new A.AdjustValueList()) { Preset = A.ShapeTypeValues.Rectangle })))
                { Uri = "http://schemas.openxmlformats.org/drawingml/2006/picture" }))
            { DistanceFromTop = 0U, DistanceFromBottom = 0U, DistanceFromLeft = 0U, DistanceFromRight = 0U });
        }
    }
}

/// <summary>Ancho y alto en píxeles de PNG, JPG y GIF (los formatos que acepta el sistema).</summary>
internal static class DimensionesImagen
{
    public static (int Ancho, int Alto)? Leer(ReadOnlySpan<byte> b)
    {
        (int, int)? resultado = null;
        if (b.Length >= 24 && b[0] == 0x89 && b[1] == 0x50)                                  // PNG: IHDR
            resultado = (BinaryPrimitives.ReadInt32BigEndian(b[16..]), BinaryPrimitives.ReadInt32BigEndian(b[20..]));
        else if (b.Length >= 10 && b[0] == (byte)'G' && b[1] == (byte)'I' && b[2] == (byte)'F')
            resultado = (BinaryPrimitives.ReadUInt16LittleEndian(b[6..]), BinaryPrimitives.ReadUInt16LittleEndian(b[8..]));
        else if (b.Length >= 4 && b[0] == 0xFF && b[1] == 0xD8)
            resultado = Jpeg(b);
        return resultado is { Item1: > 0 and <= 20_000, Item2: > 0 and <= 20_000 } r ? r : null;
    }

    private static (int, int)? Jpeg(ReadOnlySpan<byte> b)
    {
        var i = 2;
        while (i + 9 < b.Length)
        {
            if (b[i] != 0xFF) { i++; continue; }
            var marca = b[i + 1];
            if (marca is 0xFF) { i++; continue; }
            if (marca is 0xD8 or 0x01 || marca is >= 0xD0 and <= 0xD7) { i += 2; continue; }
            var largo = BinaryPrimitives.ReadUInt16BigEndian(b[(i + 2)..]);
            // SOF0..SOF15 salvo DHT (C4), JPG (C8) y DAC (CC)
            if (marca is >= 0xC0 and <= 0xCF and not 0xC4 and not 0xC8 and not 0xCC)
                return (BinaryPrimitives.ReadUInt16BigEndian(b[(i + 7)..]), BinaryPrimitives.ReadUInt16BigEndian(b[(i + 5)..]));
            if (largo < 2) return null;
            i += 2 + largo;
        }
        return null;
    }
}
