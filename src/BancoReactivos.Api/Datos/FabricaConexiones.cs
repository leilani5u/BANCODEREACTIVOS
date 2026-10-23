using BancoReactivos.Api.Seguridad;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Datos;

/// <summary>
/// Abre conexiones a SQL Server y establece el usuario de sesión (<c>sp_set_session_context</c>, clave
/// UsuarioId) que leen los triggers de bitácora (EDT 4.5). Toda conexión de negocio debe abrirse aquí.
/// </summary>
public sealed class FabricaConexiones(IConfiguration configuracion, IUsuarioActual usuario)
{
    private readonly string _cadena = configuracion.GetConnectionString("BancoReactivos")
        ?? throw new InvalidOperationException("Falta la cadena de conexión 'BancoReactivos'.");

    /// <param name="usuarioId">Usuario que firma los cambios; por omisión el usuario autenticado.</param>
    public async Task<SqlConnection> AbrirAsync(CancellationToken ct, int? usuarioId = null)
    {
        var conexion = new SqlConnection(_cadena);
        try
        {
            await conexion.OpenAsync(ct);
            var id = usuarioId ?? (usuario.Autenticado ? usuario.Id : null);
            if (id is not null)
            {
                await using var cmd = new SqlCommand("EXEC sp_set_session_context N'UsuarioId', @id", conexion);
                cmd.Parameters.AddWithValue("@id", id.Value);
                await cmd.ExecuteNonQueryAsync(ct);
            }
            return conexion;
        }
        catch
        {
            await conexion.DisposeAsync();
            throw;
        }
    }
}
