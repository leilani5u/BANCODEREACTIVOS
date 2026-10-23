namespace BancoReactivos.Api.Datos;

internal static class Sql
{
    /// <summary>Escapa los comodines de LIKE (usar con <c>ESCAPE '\'</c>).</summary>
    public static string EscaparLike(string s) =>
        s.Replace(@"\", @"\\").Replace("%", @"\%").Replace("_", @"\_").Replace("[", @"\[");
}
