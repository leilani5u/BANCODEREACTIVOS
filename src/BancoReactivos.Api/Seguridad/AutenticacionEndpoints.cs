using System.Security.Claims;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using Dapper;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.Extensions.Caching.Memory;

namespace BancoReactivos.Api.Seguridad;

/// <summary>`Usuario` lleva el correo institucional (se conserva el nombre del campo por compatibilidad).</summary>
public sealed record LoginSolicitud(string? Usuario, string? Password);
public sealed record CambioPasswordSolicitud(string? Actual, string? Nueva);
public sealed class PerfilUsuario
{
    public string NombreCompleto { get; init; } = "";
    public string? Correo { get; init; }
}

public static class AutenticacionEndpoints
{
    /// <summary>Rutas que un usuario con contraseña temporal puede usar antes de cambiarla.</summary>
    public static bool PermitidaConPasswordTemporal(PathString ruta) =>
        ruta.StartsWithSegments("/api/auth") || ruta.StartsWithSegments("/health");

    public static IEndpointRouteBuilder MapAutenticacion(this IEndpointRouteBuilder rutas)
    {
        var grupo = rutas.MapGroup("/api/auth");

        grupo.MapPost("/login", async (LoginSolicitud solicitud, ServicioAutenticacion auth, CartaServicio carta, HttpContext http,
            CancellationToken ct) =>
        {
            var r = await auth.IniciarSesionAsync(solicitud.Usuario, solicitud.Password, ct);
            switch (r.Estado)
            {
                case EstadoLogin.Exito:
                    var sesion = r.Usuario! with { DebeAceptarCarta = await carta.DebeAceptarAsync(r.Usuario!.UsuarioId, r.Usuario.Roles, ct) };
                    await IniciarSesionCookie(http, sesion);
                    return Results.Ok(Respuesta(sesion));
                case EstadoLogin.Bloqueado:
                    return Results.Problem(statusCode: 423, title: "Cuenta bloqueada",
                        detail: $"Demasiados intentos fallidos. Intente de nuevo en {r.MinutosRestantes} minuto(s).");
                default:
                    return Results.Problem(statusCode: 401, title: "Credenciales inválidas",
                        detail: "Correo o contraseña incorrectos.");
            }
        }).AllowAnonymous().RequireRateLimiting("login");

        grupo.MapPost("/logout", async (HttpContext http) =>
        {
            await http.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
            return Results.NoContent();
        }).RequireAuthorization();

        grupo.MapGet("/yo", (IUsuarioActual usuario, HttpContext http) => Results.Ok(new
        {
            usuarioId = usuario.Id, nombreUsuario = usuario.NombreUsuario, rol = usuario.Rol, roles = usuario.Roles,
            debeCambiarPassword = http.User.HasClaim(Reclamaciones.DebeCambiarPassword, "1"),
            debeAceptarCarta = http.User.HasClaim(Reclamaciones.DebeAceptarCarta, "1"),
        })).RequireAuthorization();

        // Datos de la tarjeta de usuario del encabezado. Se piden al abrirla, no en cada pantalla.
        grupo.MapGet("/perfil", async (IUsuarioActual usuario, FabricaConexiones fabrica, CancellationToken ct) =>
        {
            await using var cn = await fabrica.AbrirAsync(ct);
            var p = await cn.QuerySingleOrDefaultAsync<PerfilUsuario>(new CommandDefinition(
                @"SELECT CONCAT_WS(' ', u.Nombre, u.ApellidoPaterno, u.ApellidoMaterno) AS NombreCompleto, u.Correo
                  FROM dbo.Usuario u WHERE u.UsuarioId = @Id", new { usuario.Id }, cancellationToken: ct));
            return p is null ? Results.NotFound() : Results.Ok(p);
        }).RequireAuthorization();

        // Permitido también con contraseña temporal: es la única salida de ese estado.
        grupo.MapPost("/cambiar-password", async (CambioPasswordSolicitud s, IUsuarioActual usuario, ServicioAutenticacion auth,
            CartaServicio carta, IMemoryCache cache, HttpContext http, CancellationToken ct) =>
        {
            var sesion = await auth.CambiarPasswordAsync(usuario.Id, s.Actual, s.Nueva, ct);
            sesion = sesion with { DebeAceptarCarta = await carta.DebeAceptarAsync(sesion.UsuarioId, sesion.Roles, ct) };
            ValidadorSesion.Invalidar(cache, sesion.UsuarioId);
            await IniciarSesionCookie(http, sesion);        // la sesión actual se renueva con la nueva versión
            return Results.Ok(Respuesta(sesion));
        }).RequireAuthorization();

        // Carta de confidencialidad (reunión del 03/12/2026). Permitidas también antes de aceptarla: son la única salida.
        grupo.MapGet("/carta", (IUsuarioActual usuario, CartaServicio carta, CancellationToken ct) =>
            carta.ObtenerAsync(usuario.Id, usuario.Roles, ct)).RequireAuthorization();

        grupo.MapPost("/carta/aceptar", async (AceptacionCartaSolicitud s, IUsuarioActual usuario, CartaServicio carta,
            HttpContext http, CancellationToken ct) =>
        {
            var aceptada = await carta.AceptarAsync(usuario.Id, usuario.Roles, s.CartaId,
                http.Connection.RemoteIpAddress?.ToString(), ct);
            // La sesión se renueva sin la marca: desde ahora puede usar el resto de la API.
            var sesion = new UsuarioSesion(usuario.Id, usuario.NombreUsuario, http.User.FindFirstValue(ClaimTypes.Name) ?? usuario.NombreUsuario,
                usuario.Roles, http.User.HasClaim(Reclamaciones.DebeCambiarPassword, "1"),
                int.Parse(http.User.FindFirstValue(Reclamaciones.VersionSesion)!), DebeAceptarCarta: false);
            await IniciarSesionCookie(http, sesion);
            return Results.Ok(aceptada);
        }).RequireAuthorization();

        return rutas;
    }

    private static object Respuesta(UsuarioSesion u) =>
        new { u.UsuarioId, u.NombreUsuario, u.Nombre, u.Rol, u.Roles, u.DebeCambiarPassword, u.DebeAceptarCarta };

    private static Task IniciarSesionCookie(HttpContext http, UsuarioSesion u)
    {
        var identidad = new ClaimsIdentity(
        [
            new Claim(ClaimTypes.NameIdentifier, u.UsuarioId.ToString()),
            new Claim(ClaimTypes.Name, u.NombreUsuario),
            .. u.Roles.Select(r => new Claim(ClaimTypes.Role, r)),         // un usuario puede tener varios roles (script 029)
            new Claim(Reclamaciones.RolPrincipal, u.Rol),
            new Claim(Reclamaciones.RolesFirma, string.Join(',', u.Roles)),
            new Claim(Reclamaciones.VersionSesion, u.VersionSesion.ToString()),
            new Claim(Reclamaciones.DebeCambiarPassword, u.DebeCambiarPassword ? "1" : "0"),
            new Claim(Reclamaciones.DebeAceptarCarta, u.DebeAceptarCarta ? "1" : "0"),
        ], CookieAuthenticationDefaults.AuthenticationScheme);
        return http.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, new ClaimsPrincipal(identidad));
    }
}
