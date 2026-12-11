namespace BancoReactivos.Api.Reactivos;

/// <summary>Imágenes permitidas: PNG, JPG y GIF, hasta 5 MB. El tipo se determina por el contenido, no por el nombre (EDT 4.7).</summary>
public static class ImagenValidador
{
    public const int TamanoMaximo = 5 * 1024 * 1024;

    /// <returns>El tipo MIME real, o null si el contenido no es PNG, JPG ni GIF.</returns>
    public static string? TipoMime(ReadOnlySpan<byte> b)
    {
        if (b.StartsWith(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A })) return "image/png";
        if (b.StartsWith(new byte[] { 0xFF, 0xD8, 0xFF })) return "image/jpeg";
        if (b.StartsWith("GIF87a"u8) || b.StartsWith("GIF89a"u8)) return "image/gif";
        return null;
    }

    /// <summary>Mensaje de error, o null si la imagen es válida.</summary>
    public static string? Validar(byte[] imagen)
    {
        if (imagen.Length > TamanoMaximo) return "La imagen excede el tamaño máximo de 5 MB.";
        return TipoMime(imagen) is null ? "La imagen debe ser PNG, JPG o GIF." : null;
    }
}

/// <summary>Reglas de captura de RF-05, RF-06, RF-07, RN-01 y RN-16.</summary>
public static class ValidadorReactivo
{
    public const int MaxClave = 30;
    public const int MaxTextoRespuesta = 1000;
    public const int MaxArgumentacion = 2000;
    public const int MinRespuestas = 2;
    public const int MaxRespuestas = 20;

    public static Dictionary<string, string[]> Validar(ReactivoEntrada e)
    {
        var errores = new Dictionary<string, List<string>>();
        void Error(string campo, string mensaje)
        {
            if (!errores.TryGetValue(campo, out var l)) errores[campo] = l = [];
            l.Add(mensaje);
        }

        if (string.IsNullOrWhiteSpace(e.Clave)) Error("clave", "La clave es obligatoria.");
        else if (e.Clave.Trim().Length > MaxClave) Error("clave", $"La clave admite hasta {MaxClave} caracteres.");
        if (e.AreaId <= 0) Error("areaId", "La disciplina es obligatoria.");
        if (string.IsNullOrWhiteSpace(e.Descripcion)) Error("descripcion", "La descripción es obligatoria.");

        // Clasificación académica: el área usuaria la puso como condición, no como mejora.
        // «Todos los reactivos tienen que tener identificado un contenido y un PDA» (reunión 19/11/2026).
        if (e.GradoId <= 0) Error("gradoId", "El grado es obligatorio.");
        if (e.ContenidoId <= 0) Error("contenidoId", "El contenido es obligatorio.");
        if (e.PdaId <= 0) Error("pdaId", "El PDA es obligatorio.");

        // La argumentación es obligatoria: sustenta por qué la respuesta marcada es la correcta.
        if (string.IsNullOrWhiteSpace(e.Argumentacion)) Error("argumentacion", "La argumentación es obligatoria.");
        else if (e.Argumentacion.Length > MaxArgumentacion) Error("argumentacion", $"La argumentación admite hasta {MaxArgumentacion} caracteres.");

        if (e.GradoDificultadPropuestoId is 0) Error("gradoDificultadPropuestoId", "El grado de dificultad no es válido.");

        if (e.Imagen is { Length: > 0 } img && ImagenValidador.Validar(img) is { } errImg) Error("imagen", errImg);

        var respuestas = e.Respuestas ?? [];
        if (respuestas.Count < MinRespuestas) Error("respuestas", $"Se requieren al menos {MinRespuestas} respuestas.");
        if (respuestas.Count > MaxRespuestas) Error("respuestas", $"Se admiten hasta {MaxRespuestas} respuestas.");
        if (respuestas.Count >= 1 && !respuestas.Any(r => r.EsCorrecta)) Error("respuestas", "Se requiere al menos una respuesta correcta.");

        for (var i = 0; i < respuestas.Count; i++)
        {
            var r = respuestas[i];
            var campo = $"respuestas[{i}]";
            var tieneTexto = !string.IsNullOrWhiteSpace(r.Texto);
            var tieneImagen = r.Imagen is { Length: > 0 };
            if (!tieneTexto && !tieneImagen) Error(campo, "La respuesta debe tener texto, imagen o ambos.");
            if (tieneTexto && r.Texto!.Length > MaxTextoRespuesta) Error(campo, $"El texto admite hasta {MaxTextoRespuesta} caracteres.");
            if (tieneImagen && ImagenValidador.Validar(r.Imagen!) is { } err) Error(campo, err);
        }

        return errores.ToDictionary(k => k.Key, k => k.Value.ToArray());
    }
}
