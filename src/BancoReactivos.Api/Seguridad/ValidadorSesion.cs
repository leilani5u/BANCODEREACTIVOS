using System.Security.Claims;
using BancoReactivos.Api.Datos;
using Dapper;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.Extensions.Caching.Memory;

namespace BancoReactivos.Api.Seguridad;

/// <summary>
/// Revalida la sesión contra la base de datos (cuenta activa, mismo rol y misma versión de sesión) como máximo una vez
/// por minuto por usuario. Las acciones del administrador que cambian la cuenta (baja, rol, restablecimiento) llaman a
/// <see cref="Invalidar"/>, por lo que surten efecto de inmediato en esta instancia; con varias instancias del servidor
/// el retraso máximo es el minuto del caché.
/// </summary>
public static class ValidadorSesion
{
    private static readonly TimeSpan Intervalo = TimeSpan.FromMinutes(1);

    private sealed record EstadoCuenta(bool Activa, string Rol, int Version);

    private static string Clave(int usuarioId) => $"sesion:{usuarioId}";

    public static void Invalidar(IMemoryCache cache, int usuarioId) => cache.Remove(Clave(usuarioId));

    public static async Task ValidarAsync(CookieValidatePrincipalContext contexto)
    {
        var principal = contexto.Principal;
        if (!int.TryParse(principal?.FindFirstValue(ClaimTypes.NameIdentifier), out var id)
            || !int.TryParse(principal.FindFirstValue(Reclamaciones.VersionSesion), out var version))
        {
            await Rechazar(contexto);
            return;
        }

        var cache = contexto.HttpContext.RequestServices.GetRequiredService<IMemoryCache>();
        var estado = await cache.GetOrCreateAsync(Clave(id), async entrada =>
        {
            entrada.AbsoluteExpirationRelativeToNow = Intervalo;
            var fabrica = contexto.HttpContext.RequestServices.GetRequiredService<FabricaConexiones>();
            await using var cn = await fabrica.AbrirAsync(contexto.HttpContext.RequestAborted, usuarioId: null);
            return await cn.QuerySingleOrDefaultAsync<EstadoCuenta>(new CommandDefinition(
                @"SELECT CAST(CASE WHEN u.Activo = 1 AND r.Activo = 1 THEN 1 ELSE 0 END AS bit) AS Activa,
                         r.Clave AS Rol, u.VersionSesion AS Version
                  FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId WHERE u.UsuarioId = @id",
                new { id }, cancellationToken: contexto.HttpContext.RequestAborted));
        });

        var vigente = estado is { Activa: true }
            && estado.Rol == principal.FindFirstValue(ClaimTypes.Role)
            && estado.Version == version;
        if (!vigente) await Rechazar(contexto);
    }

    private static async Task Rechazar(CookieValidatePrincipalContext contexto)
    {
        contexto.RejectPrincipal();
        await contexto.HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    }
}
