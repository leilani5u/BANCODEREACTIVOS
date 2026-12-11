using System.Text;
using System.Text.Json;
using BancoReactivos.Api.Reactivos;

namespace BancoReactivos.Api.Ia;

/// <summary>Datos del plan analítico que se mandan al modelo (solo textos de catálogo).</summary>
public sealed record ContextoPlan(string Disciplina, string Grado, string Nivel, string Contenido, string Pda, string? Descriptor);

/// <summary>
/// Arma las instrucciones para el modelo y valida lo que devuelve. Es lógica pura (sin red ni base de datos) para
/// poder probarla. Lo que regresa el modelo NUNCA se toma tal cual: se recortan longitudes, se exige una sola correcta
/// y se baraja la posición de la correcta (los modelos tienden a ponerla siempre en la A).
/// </summary>
public static class PromptSugerencia
{
    public const int MaxEnunciado = 4000;

    public const string Sistema =
        """
        Eres especialista en evaluación educativa de la Secretaría de Educación de Guanajuato (México) y redactas
        reactivos de opción múltiple alineados al plan analítico de la Nueva Escuela Mexicana.
        Reglas:
        - Escribe en español de México, claro y adecuado a la edad del grado indicado.
        - El reactivo evalúa exactamente el PDA (proceso de desarrollo de aprendizaje) indicado.
        - Solo UNA respuesta es correcta. Los distractores son plausibles y cada uno representa un error típico
          de los alumnos; no uses "todas las anteriores" ni "ninguna de las anteriores".
        - Las respuestas tienen longitud y estilo parecidos para no delatar la correcta.
        - No incluyas datos personales reales, marcas ni contenido sensible.
        - Responde SOLO con un objeto JSON válido, sin texto adicional.
        """;

    public static string PedirTodo(ContextoPlan c, int numRespuestas) =>
        $$"""
        {{Contexto(c)}}

        Redacta un reactivo nuevo con {{numRespuestas}} respuestas. Devuelve este JSON:
        {"enunciado": "...", "argumentacion": "por qué la correcta es correcta (máx. 2000 caracteres)",
         "respuestas": [{"texto": "...", "esCorrecta": true, "motivo": "por qué es correcta"},
                        {"texto": "...", "esCorrecta": false, "motivo": "qué error representa"}]}
        """;

    public static string PedirArgumentacion(ContextoPlan c, SugerenciaReactivo s) =>
        $$"""
        {{Contexto(c)}}

        {{Reactivo(s)}}

        Redacta otra argumentación, distinta a la anterior, de por qué la respuesta correcta lo es (máx. 2000 caracteres).
        Devuelve: {"argumentacion": "..."}
        """;

    public static string PedirRespuesta(ContextoPlan c, SugerenciaReactivo s, int indice)
    {
        var r = s.Respuestas[indice];
        var que = r.EsCorrecta
            ? "Redacta otra forma de expresar la respuesta correcta (debe seguir siendo correcta)."
            : "Redacta un distractor nuevo, distinto a todas las respuestas anteriores, que represente otro error típico.";
        return $$"""
            {{Contexto(c)}}

            {{Reactivo(s)}}

            Hay que reemplazar la respuesta {{Letra(indice)}} ("{{r.Texto}}"). {{que}}
            Devuelve: {"texto": "...", "motivo": "..."}
            """;
    }

    // ---------- Revisión para el juez (script 025) ----------

    public const int MaxObservaciones = 6;
    private static readonly string[] TiposObservacion = ["claridad", "alineacion", "correcta", "distractores", "pistas", "grado", "otro"];

    public const string SistemaRevision =
        """
        Eres especialista en evaluación educativa de la Secretaría de Educación de Guanajuato (México). Apoyas a un
        juez que valora un reactivo de opción múltiple alineado al plan analítico de la Nueva Escuela Mexicana.
        Tu revisión es una propuesta: el juez decide si aplica cada cambio y puede editarlo antes de guardar.
        Revisa:
        - claridad y redacción del enunciado, y que sea adecuado a la edad del grado;
        - que evalúe el PDA indicado;
        - que haya exactamente una respuesta correcta y que en verdad sea correcta;
        - que los distractores sean plausibles y representen errores típicos;
        - que nada en el enunciado o en las respuestas delate la correcta (longitud, palabras repetidas, etc.).
        Sé concreto y breve. No propongas cambios innecesarios. Escribe en español de México.
        Responde SOLO con un objeto JSON válido, sin texto adicional.
        """;

    public static string PedirRevision(ContextoPlan c, ReactivoDetalle r)
    {
        var sb = new StringBuilder();
        sb.AppendLine(Contexto(c)).AppendLine().AppendLine("Reactivo a revisar:");
        sb.AppendLine($"Enunciado: {r.Descripcion}");
        if (r.Imagen is not null) sb.AppendLine("(El enunciado incluye una imagen que no puedes ver.)");
        if (!string.IsNullOrWhiteSpace(r.Argumentacion)) sb.AppendLine($"Argumentación de la respuesta correcta: {r.Argumentacion}");
        for (var i = 0; i < r.Respuestas.Count; i++)
        {
            var x = r.Respuestas[i];
            var texto = x.Texto ?? "(sin texto)";
            var img = x.Imagen is null ? "" : " [incluye una imagen que no puedes ver]";
            sb.AppendLine($"{Letra(i)}) {texto}{img}{(x.EsCorrecta ? "  [marcada como correcta]" : "")}");
        }
        sb.AppendLine();
        sb.Append($$"""
            Devuelve este JSON (máximo {{MaxObservaciones}} observaciones; sugiere solo las respuestas que convenga mejorar
            y no cambies cuál es la correcta; usa null en "enunciadoSugerido" o en "argumentacionSugerida" si ya están bien):
            {"observaciones": [{"tipo": "claridad|alineacion|correcta|distractores|pistas|grado|otro", "texto": "..."}],
             "enunciadoSugerido": "..." ,
             "argumentacionSugerida": "..." ,
             "respuestasSugeridas": [{"letra": "B", "texto": "...", "motivo": "..."}]}
            """);
        return sb.ToString();
    }

    /// <summary>Valida la revisión del modelo. Las letras deben existir en el reactivo; lo demás se recorta.</summary>
    public static RevisionIaJuez LeerRevision(string json, int numRespuestas)
    {
        using var doc = Parsear(json);
        var raiz = doc.RootElement;
        var revision = new RevisionIaJuez();

        if (raiz.TryGetProperty("observaciones", out var obs) && obs.ValueKind == JsonValueKind.Array)
            foreach (var o in obs.EnumerateArray())
            {
                if (o.ValueKind != JsonValueKind.Object || revision.Observaciones.Count >= MaxObservaciones) continue;
                var texto = TextoOpcional(o, "texto", 600);
                if (string.IsNullOrWhiteSpace(texto)) continue;
                var tipo = (TextoOpcional(o, "tipo", 20) ?? "").ToLowerInvariant().Replace("ó", "o");
                revision.Observaciones.Add(new ObservacionIa { Tipo = TiposObservacion.Contains(tipo) ? tipo : "otro", Texto = texto });
            }

        var enunciado = TextoOpcional(raiz, "enunciadoSugerido", MaxEnunciado);
        revision.EnunciadoSugerido = string.IsNullOrWhiteSpace(enunciado) || enunciado.Equals("null", StringComparison.OrdinalIgnoreCase)
            ? null : enunciado;
        var argumentacion = TextoOpcional(raiz, "argumentacionSugerida", ValidadorReactivo.MaxArgumentacion);
        revision.ArgumentacionSugerida = string.IsNullOrWhiteSpace(argumentacion) || argumentacion.Equals("null", StringComparison.OrdinalIgnoreCase)
            ? null : argumentacion;

        if (raiz.TryGetProperty("respuestasSugeridas", out var arr) && arr.ValueKind == JsonValueKind.Array)
            foreach (var e in arr.EnumerateArray())
            {
                if (e.ValueKind != JsonValueKind.Object) continue;
                var letra = (TextoOpcional(e, "letra", 3) ?? "").Trim().TrimEnd(')').ToUpperInvariant();
                var texto = TextoOpcional(e, "texto", ValidadorReactivo.MaxTextoRespuesta);
                if (letra.Length != 1 || letra[0] < 'A' || letra[0] >= 'A' + numRespuestas || string.IsNullOrWhiteSpace(texto)) continue;
                if (revision.RespuestasSugeridas.Any(x => x.Letra == letra)) continue;
                revision.RespuestasSugeridas.Add(new RespuestaRevisada { Letra = letra, Texto = texto, Motivo = TextoOpcional(e, "motivo", 500) ?? "" });
            }
        revision.RespuestasSugeridas = revision.RespuestasSugeridas.OrderBy(x => x.Letra).ToList();

        if (revision.Observaciones.Count == 0 && revision.EnunciadoSugerido is null && revision.ArgumentacionSugerida is null
            && revision.RespuestasSugeridas.Count == 0)
            throw new IaRespuestaInvalidaException("la revisión viene vacía");
        return revision;
    }

    private static string Contexto(ContextoPlan c)
    {
        var sb = new StringBuilder();
        sb.AppendLine($"Disciplina: {c.Disciplina}");
        sb.AppendLine(string.IsNullOrWhiteSpace(c.Nivel) ? $"Grado: {c.Grado}" : $"Grado: {c.Grado} ({c.Nivel})");
        sb.AppendLine($"Contenido del plan analítico: {c.Contenido}");
        sb.AppendLine($"PDA: {c.Pda}");
        if (!string.IsNullOrWhiteSpace(c.Descriptor)) sb.AppendLine($"Descriptor del PDA: {c.Descriptor}");
        return sb.ToString().TrimEnd();
    }

    private static string Reactivo(SugerenciaReactivo s)
    {
        var sb = new StringBuilder("Reactivo sugerido antes:\n");
        sb.AppendLine($"Enunciado: {s.Enunciado}");
        for (var i = 0; i < s.Respuestas.Count; i++)
            sb.AppendLine($"{Letra(i)}) {s.Respuestas[i].Texto}{(s.Respuestas[i].EsCorrecta ? "  [correcta]" : "")}");
        sb.Append($"Argumentación: {s.Argumentacion}");
        return sb.ToString();
    }

    public static string Letra(int i) => ((char)('A' + i)).ToString();

    // ---------- Validación de la respuesta del modelo ----------

    /// <summary>Convierte el JSON del modelo en una sugerencia completa válida, o lanza <see cref="IaRespuestaInvalidaException"/>.</summary>
    public static SugerenciaReactivo LeerTodo(string json, int numRespuestas, Random azar)
    {
        using var doc = Parsear(json);
        var raiz = doc.RootElement;
        var enunciado = Texto(raiz, "enunciado", MaxEnunciado);
        var argumentacion = Texto(raiz, "argumentacion", ValidadorReactivo.MaxArgumentacion);
        if (!raiz.TryGetProperty("respuestas", out var arr) || arr.ValueKind != JsonValueKind.Array)
            throw new IaRespuestaInvalidaException("faltan las respuestas");

        var respuestas = new List<RespuestaSugerida>();
        foreach (var e in arr.EnumerateArray())
        {
            if (e.ValueKind != JsonValueKind.Object) continue;
            var texto = TextoOpcional(e, "texto", ValidadorReactivo.MaxTextoRespuesta);
            if (string.IsNullOrWhiteSpace(texto)) continue;
            if (respuestas.Any(x => string.Equals(x.Texto, texto, StringComparison.OrdinalIgnoreCase))) continue;   // repetidas
            respuestas.Add(new RespuestaSugerida
            {
                Texto = texto,
                EsCorrecta = e.TryGetProperty("esCorrecta", out var c) && c.ValueKind == JsonValueKind.True,
                Motivo = TextoOpcional(e, "motivo", 500) ?? "",
            });
        }

        // Exactamente una correcta: si el modelo marcó varias se queda la primera; si no marcó ninguna, no sirve.
        var correctas = respuestas.Where(r => r.EsCorrecta).ToList();
        if (correctas.Count == 0) throw new IaRespuestaInvalidaException("ninguna respuesta viene marcada como correcta");
        foreach (var extra in correctas.Skip(1)) respuestas.Remove(extra);

        if (respuestas.Count > numRespuestas)
        {
            var correcta = respuestas.First(r => r.EsCorrecta);
            respuestas = [correcta, .. respuestas.Where(r => !r.EsCorrecta).Take(numRespuestas - 1)];
        }
        if (respuestas.Count < ValidadorReactivo.MinRespuestas) throw new IaRespuestaInvalidaException("vinieron menos de 2 respuestas");

        // Barajar (Fisher–Yates) para que la correcta no quede siempre en la misma letra.
        for (var i = respuestas.Count - 1; i > 0; i--)
        {
            var j = azar.Next(i + 1);
            (respuestas[i], respuestas[j]) = (respuestas[j], respuestas[i]);
        }
        return new SugerenciaReactivo { Enunciado = enunciado, Argumentacion = argumentacion, Respuestas = respuestas };
    }

    public static string LeerArgumentacion(string json)
    {
        using var doc = Parsear(json);
        return Texto(doc.RootElement, "argumentacion", ValidadorReactivo.MaxArgumentacion);
    }

    public static RespuestaSugerida LeerRespuesta(string json, bool esCorrecta)
    {
        using var doc = Parsear(json);
        return new RespuestaSugerida
        {
            Texto = Texto(doc.RootElement, "texto", ValidadorReactivo.MaxTextoRespuesta),
            EsCorrecta = esCorrecta,
            Motivo = TextoOpcional(doc.RootElement, "motivo", 500) ?? "",
        };
    }

    private static JsonDocument Parsear(string json)
    {
        var limpio = json.Trim();
        // Algunos modelos envuelven el JSON en ```json ... ``` aunque se les pida que no.
        if (limpio.StartsWith("```"))
        {
            var ini = limpio.IndexOf('{');
            var fin = limpio.LastIndexOf('}');
            if (ini >= 0 && fin > ini) limpio = limpio[ini..(fin + 1)];
        }
        try
        {
            var doc = JsonDocument.Parse(limpio);
            if (doc.RootElement.ValueKind != JsonValueKind.Object) { doc.Dispose(); throw new IaRespuestaInvalidaException("no es un objeto JSON"); }
            return doc;
        }
        catch (JsonException) { throw new IaRespuestaInvalidaException("no es JSON válido"); }
    }

    private static string Texto(JsonElement e, string propiedad, int max) =>
        TextoOpcional(e, propiedad, max) is { Length: > 0 } t ? t : throw new IaRespuestaInvalidaException($"falta '{propiedad}'");

    private static string? TextoOpcional(JsonElement e, string propiedad, int max)
    {
        if (!e.TryGetProperty(propiedad, out var v)) return null;
        var t = v.ValueKind switch
        {
            JsonValueKind.String => v.GetString(),
            JsonValueKind.Number => v.GetRawText(),
            _ => null,
        };
        t = t?.Trim();
        return t is null ? null : t.Length > max ? t[..max].TrimEnd() : t;
    }
}

/// <summary>El modelo respondió algo que no se puede usar como sugerencia.</summary>
public sealed class IaRespuestaInvalidaException(string motivo) : Exception($"La respuesta del modelo no es válida: {motivo}.");
