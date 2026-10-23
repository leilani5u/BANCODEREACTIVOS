using System.Numerics;
using System.Text.RegularExpressions;

namespace BancoReactivos.Api.Reactivos;

/// <summary>
/// Calcula la clave que sigue a una clave dada, para sugerirla al capturar un reactivo nuevo.
/// Una clave "con secuencia" termina en un número: EJ-012 → EJ-013, REA-0099 → REA-0100 (se conserva el prefijo y los ceros).
/// </summary>
internal static partial class SugerenciaClave
{
    /// <summary>Longitud máxima de la clave de un reactivo (columna Reactivo.Clave y validación de captura).</summary>
    public const int MaxLongitud = ValidadorReactivo.MaxClave;

    [GeneratedRegex(@"^(?<prefijo>.*?)(?<numero>\d+)$")]
    private static partial Regex Patron();

    private static readonly char[] Separadores = ['-', '_', '.', '/', ' '];

    /// <returns>La clave siguiente, o null si <paramref name="clave"/> no tiene forma de secuencia.</returns>
    public static string? Siguiente(string? clave)
    {
        if (string.IsNullOrWhiteSpace(clave)) return null;
        var m = Patron().Match(clave.Trim());
        if (!m.Success) return null;

        var prefijo = m.Groups["prefijo"].Value;
        var digitos = m.Groups["numero"].Value;

        // Una sola cifra pegada a letras (p. ej. el final de "Tabdfd3bfb1f8") es casualidad, no secuencia: se pide un
        // separador antes del número ("X-9") o al menos dos cifras ("EJ-012", "REA0042").
        var haySeparador = prefijo.Length > 0 && Array.IndexOf(Separadores, prefijo[^1]) >= 0;
        if (digitos.Length < 2 && !haySeparador) return null;

        var siguiente = (BigInteger.Parse(digitos) + 1).ToString().PadLeft(digitos.Length, '0');
        var resultado = prefijo + siguiente;
        return resultado.Length <= MaxLongitud ? resultado : null;
    }
}
