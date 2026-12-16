using System.Security.Claims;
using BancoReactivos.Api.Datos;
using Dapper;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.Extensions.Caching.Memory;

namespace BancoReactivos.Api.Seguridad;

/// <summary>
/// Revalida la sesión contra la base de datos (cuenta activa, mismos roles y misma versión de sesión) como máximo una vez
/// por minuto por usuario. Las acciones del administrador que cambian la cuenta (baja, rol, restablecimiento) llaman a
/// <see cref="Invalidar"/>, por lo que surten efecto de inmediato en esta instancia; con varias instancias del servidor
/// el retraso máximo es el minuto del caché.
/// </summary>
public static class ValidadorSesion
{
    private static readonly TimeSpan Intervalo = TimeSpan.FromMinutes(1);

    private sealed record EstadoCuenta(bool Activa, string? Roles, int Version);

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
                // Los roles se comparan todos (principal y adicionales, script 029): si cambia alguno, la sesión ya no vale.
                @"SELECT CAST(CASE WHEN u.Activo = 1 AND rr.Roles IS NOT NULL THEN 1 ELSE 0 END AS bit) AS Activa,
                         rr.Roles, u.VersionSesion AS Version
                  FROM dbo.Usuario u " + RolesSesion.Apply + " WHERE u.UsuarioId = @id",
                new { id }, cancellationToken: contexto.HttpContext.RequestAborted));
        });

        var vigente = estado is { Activa: true }
            && estado.Roles == principal.FindFirstValue(Reclamaciones.RolesFirma)
            && estado.Version == version;
        if (!vigente) await Rechazar(contexto);
    }

    private static async Task Rechazar(CookieValidatePrincipalContext contexto)
    {
        contexto.RejectPrincipal();
        await contexto.HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    }
}
