using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Infraestructura;

/// <summary>
/// Solo Desarrollo con llaves locales (Cifrado:Proveedor = Local). Si faltan los archivos de llave y la base ya tiene
/// reactivos cifrados, la API no arranca: con Cifrado:Local:GenerarSiNoExisten crearía llaves nuevas y lo que ya está
/// cifrado dejaría de abrirse. Pasó el 14/12/2026 al mover el proyecto de carpeta sin copiar .llaves-dev (no está en Git).
/// Con la base vacía (instalación nueva) no se interviene: las llaves se generan como siempre.
/// </summary>
public static class VerificacionLlavesLocales
{
    public static async Task ExigirAsync(IConfiguration cfg, ILogger log)
    {
        var directorio = Path.GetFullPath(cfg["Cifrado:Local:Directorio"] ?? ".llaves-dev");
        var aliases = cfg.GetSection("Cifrado:Local:Aliases").Get<string[]>() ?? ["desarrollo"];
        var faltan = aliases.Select(a => $"kek-{a}.key").Prepend("hmac.key")
            .Where(f => !File.Exists(Path.Combine(directorio, f))).ToList();
        if (faltan.Count == 0) return;

        int reactivos;
        try
        {
            await using var cn = new SqlConnection(cfg.GetConnectionString("BancoReactivos"));
            await cn.OpenAsync();
            reactivos = await cn.ExecuteScalarAsync<int>(
                "SELECT CASE WHEN OBJECT_ID(N'dbo.Reactivo', N'U') IS NULL THEN 0 ELSE (SELECT COUNT(*) FROM dbo.Reactivo) END");
        }
        catch (SqlException ex)
        {
            log.LogWarning(ex, "No se pudo revisar la base antes de usar las llaves locales de '{Directorio}'.", directorio);
            return;
        }
        if (reactivos == 0) return;

        throw new InvalidOperationException(
            $"Faltan las llaves de cifrado {string.Join(", ", faltan)} en '{directorio}', pero la base ya tiene {reactivos} " +
            "reactivos cifrados. Si se generaran llaves nuevas, esos reactivos ya no podrían abrirse. Copie aquí la carpeta " +
            ".llaves-dev con la que se cifró esta base (no está en Git: hay que copiarla al mover o clonar el proyecto), " +
            "o apunte Cifrado:Local:Directorio a ella.");
    }
}
