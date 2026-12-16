using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Seguridad;

public sealed class CartaVigente
{
    public int CartaId { get; set; }
    public short Version { get; set; }
    public string Titulo { get; set; } = "";
    public string Texto { get; set; } = "";
    public DateTime FechaPublicacion { get; set; }
    /// <summary>Fecha en que el usuario actual la aceptó; nula si no la ha aceptado.</summary>
    public DateTime? FechaAceptacion { get; set; }
    /// <summary>Falso para los roles a los que no aplica (ADMIN).</summary>
    public bool Aplica { get; set; }
}

public sealed record AceptacionCartaSolicitud(int CartaId);

/// <summary>
/// Carta de confidencialidad (reunión del 03/12/2026): al entrar por primera vez, cada usuario la acepta antes de
/// usar el sistema. Sustituye la carta en papel que se firma en la mesa. Aplica a todos los roles menos ADMIN.
/// Si se publica una versión nueva, todos la aceptan de nuevo. La aceptación queda en dbo.CartaAceptacion (solo
/// inserción) y en la bitácora.
/// </summary>
public sealed class CartaServicio(FabricaConexiones fabrica, ILogger<CartaServicio> log)
{
    public static bool AplicaA(string rol) => rol != Roles.Admin;

    /// <summary>Con varios roles (script 029) aplica si alguno no es ADMIN: un ADMIN que también es juez la acepta.</summary>
    public static bool AplicaA(IEnumerable<string> roles) => roles.Any(AplicaA);

    private const string SelectVigente = @"SELECT c.CartaId, c.Version, c.Titulo, c.Texto, c.FechaPublicacion,
                     a.FechaAceptacion
              FROM dbo.CartaConfidencialidad c
              LEFT JOIN dbo.CartaAceptacion a ON a.CartaId = c.CartaId AND a.UsuarioId = @usuarioId
              WHERE c.Vigente = 1";

    /// <summary>Verdadero si el usuario aún no acepta la versión vigente. Sin carta vigente, no hay nada que aceptar.</summary>
    public async Task<bool> DebeAceptarAsync(int usuarioId, IReadOnlyList<string> roles, CancellationToken ct)
    {
        if (!AplicaA(roles)) return false;
        await using var cn = await fabrica.AbrirAsync(ct, usuarioId);
        return await DebeAceptarAsync(cn, usuarioId, ct);
    }

    private static Task<bool> DebeAceptarAsync(SqlConnection cn, int usuarioId, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            @"SELECT CAST(CASE WHEN EXISTS (
                         SELECT 1 FROM dbo.CartaConfidencialidad c
                         WHERE c.Vigente = 1
                           AND NOT EXISTS (SELECT 1 FROM dbo.CartaAceptacion a WHERE a.CartaId = c.CartaId AND a.UsuarioId = @usuarioId))
                    THEN 1 ELSE 0 END AS bit)",
            new { usuarioId }, cancellationToken: ct));

    public async Task<CartaVigente> ObtenerAsync(int usuarioId, IReadOnlyList<string> roles, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var carta = await cn.QuerySingleOrDefaultAsync<CartaVigente>(new CommandDefinition(
            SelectVigente, new { usuarioId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("No hay una carta de confidencialidad vigente.");
        carta.Aplica = AplicaA(roles);
        return carta;
    }

    /// <summary>
    /// Registra la aceptación de la versión vigente. Exige que <paramref name="cartaId"/> sea la vigente: si se publicó
    /// otra mientras el usuario leía, debe leer la nueva. Aceptar dos veces la misma no es error.
    /// </summary>
    public async Task<CartaVigente> AceptarAsync(int usuarioId, IReadOnlyList<string> roles, int cartaId, string? ip, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var vigente = await cn.QuerySingleOrDefaultAsync<CartaVigente>(new CommandDefinition(
            SelectVigente, new { usuarioId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("No hay una carta de confidencialidad vigente.");
        if (vigente.CartaId != cartaId)
            throw new ConflictoException("La carta de confidencialidad cambió. Léala de nuevo antes de aceptarla.");

        if (vigente.FechaAceptacion is null)
        {
            await using var tx = await cn.BeginTransactionAsync(ct);
            await cn.ExecuteAsync(new CommandDefinition(
                @"INSERT dbo.CartaAceptacion (UsuarioId, CartaId, DireccionIp) VALUES (@usuarioId, @cartaId, @ip);
                  INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
                  VALUES (@usuarioId, 'CartaConfidencialidad', @cartaId, NULL, 'ACEPTAR_CARTA', 'Version', @version);",
                new { usuarioId, cartaId, ip, version = vigente.Version.ToString() }, tx, cancellationToken: ct));
            await tx.CommitAsync(ct);
            log.LogInformation("Carta de confidencialidad v{Version} aceptada por la cuenta {UsuarioId}", vigente.Version, usuarioId);
            vigente = await cn.QuerySingleAsync<CartaVigente>(new CommandDefinition(SelectVigente, new { usuarioId }, cancellationToken: ct));
        }
        vigente.Aplica = AplicaA(roles);
        return vigente;
    }
}
