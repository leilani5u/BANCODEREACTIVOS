using System.Security.Claims;
using BancoReactivos.Api.Infraestructura;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.Extensions.Caching.Memory;

namespace BancoReactivos.Api.Seguridad;

public sealed record LoginSolicitud(string? Usuario, string? Password);
public sealed record CambioPasswordSolicitud(string? Actual, string? Nueva);

public static class AutenticacionEndpoints
{
    /// <summary>Rutas que un usuario con contraseña temporal puede usar antes de cambiarla.</summary>
    public static bool PermitidaConPasswordTemporal(PathString ruta) =>
        ruta.StartsWithSegments("/api/auth") || ruta.StartsWithSegments("/health");

    public static IEndpointRouteBuilder MapAutenticacion(this IEndpointRouteBuilder rutas)
    {
        var grupo = rutas.MapGroup("/api/auth");

        grupo.MapPost("/login", async (LoginSolicitud solicitud, ServicioAutenticacion auth, HttpContext http, CancellationToken ct) =>
        {
            var r = await auth.IniciarSesionAsync(solicitud.Usuario, solicitud.Password, ct);
            switch (r.Estado)
            {
                case EstadoLogin.Exito:
                    await IniciarSesionCookie(http, r.Usuario!);
                    return Results.Ok(Respuesta(r.Usuario!));
                case EstadoLogin.Bloqueado:
                    return Results.Problem(statusCode: 423, title: "Cuenta bloqueada",
                        detail: $"Demasiados intentos fallidos. Intente de nuevo en {r.MinutosRestantes} minuto(s).");
                default:
                    return Results.Problem(statusCode: 401, title: "Credenciales inválidas",
                        detail: "Usuario o contraseña incorrectos.");
            }
        }).AllowAnonymous().RequireRateLimiting("login");

        grupo.MapPost("/logout", async (HttpContext http) =>
        {
            await http.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
            return Results.NoContent();
        }).RequireAuthorization();

        grupo.MapGet("/yo", (IUsuarioActual usuario, HttpContext http) => Results.Ok(new
        {
            usuarioId = usuario.Id, nombreUsuario = usuario.NombreUsuario, rol = usuario.Rol,
            debeCambiarPassword = http.User.HasClaim(Reclamaciones.DebeCambiarPassword, "1"),
        })).RequireAuthorization();

        // Permitido también con contraseña temporal: es la única salida de ese estado.
        grupo.MapPost("/cambiar-password", async (CambioPasswordSolicitud s, IUsuarioActual usuario, ServicioAutenticacion auth,
            IMemoryCache cache, HttpContext http, CancellationToken ct) =>
        {
            var sesion = await auth.CambiarPasswordAsync(usuario.Id, s.Actual, s.Nueva, ct);
            ValidadorSesion.Invalidar(cache, sesion.UsuarioId);
            await IniciarSesionCookie(http, sesion);        // la sesión actual se renueva con la nueva versión
            return Results.Ok(Respuesta(sesion));
        }).RequireAuthorization();

        return rutas;
    }

    private static object Respuesta(UsuarioSesion u) =>
        new { u.UsuarioId, u.NombreUsuario, u.Nombre, u.Rol, u.DebeCambiarPassword };

    private static Task IniciarSesionCookie(HttpContext http, UsuarioSesion u)
    {
        var identidad = new ClaimsIdentity(
        [
            new Claim(ClaimTypes.NameIdentifier, u.UsuarioId.ToString()),
            new Claim(ClaimTypes.Name, u.NombreUsuario),
            new Claim(ClaimTypes.Role, u.Rol),
            new Claim(Reclamaciones.VersionSesion, u.VersionSesion.ToString()),
            new Claim(Reclamaciones.DebeCambiarPassword, u.DebeCambiarPassword ? "1" : "0"),
        ], CookieAuthenticationDefaults.AuthenticationScheme);
        return http.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, new ClaimsPrincipal(identidad));
    }
}
