using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using ClosedXML.Excel;

namespace BancoReactivos.Api.Administracion;

/// <summary>Indicadores de un ítem calculados por teoría clásica de los tests (TCT).</summary>
public sealed record ItemCalculado(
    string Item, string Asignatura, short NumeroItem, int N, double Media, double Ds,
    double? Pbis, double? PbisSiElim, double? AlfaSiElim, double? AlfaAsignatura, bool XPbis, bool XAlfa);

public sealed record ResultadoCalculo(int Alumnos, double? AlfaGrado, int NElementos, List<ItemCalculado> Items, List<string> Avisos);

/// <summary>Base de respuestas ya leída: ítems (columnas), clave opcional por ítem y una fila por alumno.</summary>
public sealed record BaseRespuestas(List<string> Items, Dictionary<string, string> Clave, List<string?[]> Alumnos);

/// <summary>
/// Diagnóstico de pilotaje calculado en el sistema (reunión del 03/12/2026: "cargar los archivos y que nos devuelva
/// los mismos resultados"). Reproduce los pasos que hoy hace el área: calificar A/B/C/D contra la clave (1 correcta,
/// 0 incorrecta, 9 sin respuesta, que se excluye del ítem), alfa de Cronbach (SPSS) y, por ítem, media de aciertos, desviación, correlación
/// punto biserial y alfa si se elimina, con las marcas x_pbis y x_alfa verificadas en el script 021.
/// NO calcula la parte IRT (irt_dif, irt_disc): para igualar a R hace falta el script y el modelo que usa el área.
/// Mientras tanto esas columnas quedan vacías y sus marcas en 0.
/// </summary>
public static partial class DiagnosticoCalculo
{
    /// <summary>Regla verificada en el archivo del área (script 021): x_pbis = pbis &lt; 0.20.</summary>
    public const double PbisMinimo = 0.20;

    [GeneratedRegex(@"^([A-Za-z]{2,4})_(\d{1,3})$")]
    private static partial Regex ColumnaItem();

    public static bool EsItem(string encabezado, out string asignatura, out short numero)
    {
        var m = ColumnaItem().Match(encabezado.Trim());
        asignatura = m.Success ? m.Groups[1].Value.ToUpperInvariant() : "";
        numero = m.Success ? short.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture) : (short)0;
        return m.Success;
    }

    // ---------- Lectura ----------

    /// <summary>
    /// Lee la base (xlsx o csv). Primera fila: encabezados; las columnas con forma ASIGNATURA_NUM (MAT_21, ESP_10, CIE_3)
    /// son ítems y las demás (folio, nombre, escuela) se ignoran. Una fila cuya primera columna diga "CLAVE" trae la
    /// respuesta correcta de cada ítem; las demás filas son alumnos.
    /// </summary>
    public static BaseRespuestas Leer(byte[] contenido, string nombreArchivo)
    {
        var filas = nombreArchivo.EndsWith(".csv", StringComparison.OrdinalIgnoreCase) ? LeerCsv(contenido) : LeerXlsx(contenido);
        if (filas.Count == 0) throw new FormatException("El archivo está vacío.");

        var encabezados = filas[0];
        var columnas = new List<(int Col, string Item)>();
        for (var c = 0; c < encabezados.Length; c++)
            if (encabezados[c] is { } h && EsItem(h, out var a, out var n)) columnas.Add((c, $"{a}_{n}"));
        if (columnas.Count == 0)
            throw new FormatException("No se encontraron columnas de ítems. Los encabezados deben tener la forma MAT_1, ESP_10, CIE_3.");
        var repetidos = columnas.GroupBy(x => x.Item).Where(g => g.Count() > 1).Select(g => g.Key).ToList();
        if (repetidos.Count > 0) throw new FormatException($"Hay ítems repetidos en los encabezados: {string.Join(", ", repetidos)}.");

        var clave = new Dictionary<string, string>();
        var alumnos = new List<string?[]>();
        foreach (var f in filas.Skip(1))
        {
            var valores = columnas.Select(x => x.Col < f.Length ? f[x.Col]?.Trim() : null).ToArray();
            if (valores.All(string.IsNullOrEmpty)) continue;                   // renglón vacío
            if (f.Any(v => string.Equals(v?.Trim(), "CLAVE", StringComparison.OrdinalIgnoreCase)))
            {
                for (var i = 0; i < columnas.Count; i++)
                    if (!string.IsNullOrEmpty(valores[i])) clave[columnas[i].Item] = valores[i]!.ToUpperInvariant();
                continue;
            }
            alumnos.Add(valores);
        }
        return new BaseRespuestas(columnas.Select(x => x.Item).ToList(), clave, alumnos);
    }

    private static List<string?[]> LeerXlsx(byte[] contenido)
    {
        using var ms = new MemoryStream(contenido);
        using var libro = new XLWorkbook(ms);
        var hoja = libro.Worksheets.First();
        var rango = hoja.RangeUsed();
        if (rango is null) return [];
        var ultimaCol = rango.LastColumn().ColumnNumber();
        return rango.Rows().Select(r => Enumerable.Range(1, ultimaCol)
            .Select(c => r.WorksheetRow().Cell(c).GetFormattedString()).Select(v => string.IsNullOrWhiteSpace(v) ? null : v)
            .ToArray()).ToList();
    }

    private static List<string?[]> LeerCsv(byte[] contenido)
    {
        var texto = Encoding.UTF8.GetString(contenido).TrimStart('﻿');
        var lineas = texto.Split('\n').Select(l => l.TrimEnd('\r')).Where(l => l.Length > 0).ToList();
        if (lineas.Count == 0) return [];
        var sep = lineas[0].Count(ch => ch == ';') > lineas[0].Count(ch => ch == ',') ? ';' : ',';
        return lineas.Select(l => l.Split(sep).Select(v => string.IsNullOrWhiteSpace(v) ? null : v.Trim().Trim('"')).ToArray()).ToList();
    }

    // ---------- Calificación ----------

    /// <summary>Valor de una celda: 1 correcta, 0 incorrecta, null sin respuesta (9, vacío, "*").</summary>
    public readonly record struct Calificacion(bool Valida, int? Puntaje);

    /// <summary>
    /// Con clave: 1 si coincide, 0 si es otra opción. Sin clave se aceptan valores ya calificados (1/0/9), como la base
    /// que el área limpia en SPSS. "Sin respuesta" (9, vacío, "*") queda FUERA del ítem: en el archivo del área la N
    /// cambia de un ítem a otro (208, 205, 204 en 6.º), así que no cuenta como incorrecta.
    /// </summary>
    public static Calificacion Calificar(string? valor, string? clave)
    {
        var v = valor?.Trim().ToUpperInvariant();
        if (string.IsNullOrEmpty(v) || v is "9" or "*" or "-" or ".") return new(true, null);
        if (clave is not null) return new(true, v == clave ? 1 : 0);
        return v switch
        {
            "1" => new(true, 1),
            "0" => new(true, 0),
            _ => new(false, null),             // letra sin clave: no se puede calificar
        };
    }

    // ---------- Indicadores ----------

    /// <summary>
    /// Por ítem, con los alumnos que lo contestaron: N, media de aciertos, desviación, punto biserial contra el total de
    /// su asignatura y contra el total sin el ítem. Alfa por asignatura y "alfa si se elimina" con los alumnos que
    /// contestaron todos los ítems del conjunto (eliminación por lista, como el análisis de fiabilidad de SPSS).
    /// SUPUESTO hasta comparar con los archivos del área: el total de cada alumno suma solo lo que contestó.
    /// </summary>
    public static ResultadoCalculo Calcular(BaseRespuestas b)
    {
        var avisos = new List<string>();
        var sinClave = new List<string>();
        var k = b.Items.Count;
        var n = b.Alumnos.Count;
        if (n < 2) throw new FormatException("Se necesitan al menos 2 alumnos para calcular los indicadores.");

        var x = new int?[n, k];
        for (var j = 0; j < k; j++)
        {
            b.Clave.TryGetValue(b.Items[j], out var clave);
            for (var i = 0; i < n; i++)
            {
                var c = Calificar(b.Alumnos[i][j], clave);
                if (!c.Valida && !sinClave.Contains(b.Items[j])) sinClave.Add(b.Items[j]);
                x[i, j] = c.Puntaje;
            }
        }
        if (sinClave.Count > 0)
            throw new FormatException($"Faltan respuestas correctas para: {string.Join(", ", sinClave.Take(10))}{(sinClave.Count > 10 ? "…" : "")}. " +
                                      "Agregue una fila CLAVE o elija el cuadernillo de la evaluación.");

        var items = new List<ItemCalculado>();
        foreach (var grupo in Enumerable.Range(0, k).GroupBy(j => b.Items[j].Split('_')[0]))
        {
            var cols = grupo.ToArray();
            var total = Enumerable.Range(0, n).Select(i => (double)cols.Sum(j => x[i, j] ?? 0)).ToArray();
            var alfa = Alfa(x, cols, n);
            if (cols.Length < 2) avisos.Add($"{grupo.Key}: con un solo ítem no se calcula alfa.");
            foreach (var j in cols)
            {
                var conRespuesta = Enumerable.Range(0, n).Where(i => x[i, j] is not null).ToArray();
                if (conRespuesta.Length < 2) { avisos.Add($"{b.Items[j]}: menos de 2 alumnos lo contestaron; se omite."); continue; }
                var col = conRespuesta.Select(i => (double)x[i, j]!.Value).ToArray();
                var tot = conRespuesta.Select(i => total[i]).ToArray();
                var resto = tot.Select((t, idx) => t - col[idx]).ToArray();
                var pbis = Correlacion(col, tot);
                var pbisSiElim = Correlacion(col, resto);
                var alfaSiElim = cols.Length > 2 ? Alfa(x, cols.Where(c => c != j).ToArray(), n) : null;
                EsItem(b.Items[j], out var asig, out var num);
                items.Add(new ItemCalculado(b.Items[j], asig, num, col.Length, col.Average(), Desviacion(col), pbis, pbisSiElim, alfaSiElim, alfa,
                    XPbis: pbis is { } p && p < PbisMinimo,
                    XAlfa: alfaSiElim is { } ase && alfa is { } a && ase > a));
            }
        }
        var todas = Enumerable.Range(0, k).ToArray();
        return new ResultadoCalculo(n, Alfa(x, todas, n), k, items.OrderBy(i => i.NumeroItem).ToList(), avisos);
    }

    /// <summary>
    /// Alfa de Cronbach con varianzas muestrales y solo los alumnos que contestaron todos los ítems de <paramref name="cols"/>.
    /// Nulo con menos de 2 ítems, menos de 2 alumnos completos o varianza total cero.
    /// </summary>
    public static double? Alfa(int?[,] x, int[] cols, int n)
    {
        if (cols.Length < 2) return null;
        var completos = Enumerable.Range(0, n).Where(i => cols.All(j => x[i, j] is not null)).ToArray();
        if (completos.Length < 2) return null;
        var sumaVar = cols.Sum(j => Varianza(completos.Select(i => (double)x[i, j]!.Value).ToArray()));
        var varTotal = Varianza(completos.Select(i => (double)cols.Sum(j => x[i, j]!.Value)).ToArray());
        if (varTotal <= 0) return null;
        var kk = cols.Length;
        return kk / (kk - 1.0) * (1 - sumaVar / varTotal);
    }

    private static double Varianza(double[] v)
    {
        var m = v.Average();
        return v.Sum(a => (a - m) * (a - m)) / (v.Length - 1);
    }

    private static double Desviacion(double[] v) => Math.Sqrt(Varianza(v));

    /// <summary>Correlación de Pearson (con un ítem 0/1 es la punto biserial). Nula si alguna variable no varía.</summary>
    public static double? Correlacion(double[] a, double[] b)
    {
        double ma = a.Average(), mb = b.Average(), sab = 0, saa = 0, sbb = 0;
        for (var i = 0; i < a.Length; i++)
        {
            sab += (a[i] - ma) * (b[i] - mb);
            saa += (a[i] - ma) * (a[i] - ma);
            sbb += (b[i] - mb) * (b[i] - mb);
        }
        return saa <= 0 || sbb <= 0 ? null : sab / Math.Sqrt(saa * sbb);
    }
}
