using BancoReactivos.Cifrado;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Infraestructura;

/// <summary>
/// Catálogo de llaves sobre bdr.CatLlaveCifrado (solo metadatos: el material vive en el almacén).
/// La llave activa se guarda en caché un minuto; una rotación se aplica en ese plazo.
/// </summary>
public sealed class LlaveCatalogoSql : ILlaveCatalogo
{
    private static readonly TimeSpan Vigencia = TimeSpan.FromMinutes(1);

    private readonly string _cadenaConexion;
    private LlaveCifrado? _activa;
    private DateTimeOffset _activaExpira;

    public LlaveCatalogoSql(IConfiguration configuracion)
    {
        _cadenaConexion = configuracion.GetConnectionString("BancoReactivos")
            ?? throw new InvalidOperationException("Falta la cadena de conexión 'BancoReactivos'.");
    }

    /// <summary>Descarta la llave activa en caché (tras una rotación el contenido nuevo debe usar la nueva de inmediato).</summary>
    public void Invalidar() => _activa = null;

    public async Task<LlaveCifrado> ObtenerActivaAsync(CancellationToken ct = default)
    {
        if (_activa is not null && DateTimeOffset.UtcNow < _activaExpira) return _activa;

        var llave = await ConsultarAsync("SELECT LlaveCifradoId, Alias FROM bdr.CatLlaveCifrado WHERE Activa = 1", null, ct)
            ?? throw new LlaveNoDisponibleException("No hay una llave de cifrado activa en bdr.CatLlaveCifrado.");
        _activa = llave;
        _activaExpira = DateTimeOffset.UtcNow + Vigencia;
        return llave;
    }

    public async Task<LlaveCifrado> ObtenerAsync(short llaveId, CancellationToken ct = default) =>
        await ConsultarAsync("SELECT LlaveCifradoId, Alias FROM bdr.CatLlaveCifrado WHERE LlaveCifradoId = @id",
            new SqlParameter("@id", llaveId), ct)
        ?? throw new LlaveNoDisponibleException($"La llave {llaveId} no está registrada en bdr.CatLlaveCifrado.");

    private async Task<LlaveCifrado?> ConsultarAsync(string sql, SqlParameter? parametro, CancellationToken ct)
    {
        await using var conexion = new SqlConnection(_cadenaConexion);
        await conexion.OpenAsync(ct);
        await using var cmd = new SqlCommand(sql, conexion);
        if (parametro is not null) cmd.Parameters.Add(parametro);
        await using var lector = await cmd.ExecuteReaderAsync(ct);
        return await lector.ReadAsync(ct) ? new LlaveCifrado(lector.GetInt16(0), lector.GetString(1)) : null;
    }
}
