using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using Dapper;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Api.Seguridad;

public enum EstadoLogin { Exito, CredencialesInvalidas, Bloqueado }

/// <param name="Roles">Todos los roles activos, el principal primero (script 029).</param>
public sealed record UsuarioSesion(
    int UsuarioId, string NombreUsuario, string Nombre, IReadOnlyList<string> Roles, bool DebeCambiarPassword, int VersionSesion,
    bool DebeAceptarCarta = false)
{
    /// <summary>Rol principal: decide la pantalla de inicio.</summary>
    public string Rol => Roles[0];
}

/// <summary>Consulta de los roles activos de un usuario, en el mismo orden en el inicio de sesión y al revalidarla.</summary>
internal static class RolesSesion
{
    /// <summary>Para un OUTER APPLY sobre dbo.Usuario u: columna Roles (claves separadas por coma) o NULL si no tiene ninguno activo.</summary>
    public const string Apply = @"OUTER APPLY (SELECT STRING_AGG(CAST(x.Clave AS nvarchar(20)), N',') WITHIN GROUP (ORDER BY x.EsPrincipal DESC, x.Clave) AS Roles
                         FROM dbo.fn_RolesUsuario(u.UsuarioId) x WHERE x.Activo = 1) rr";

    public static IReadOnlyList<string> Separar(string? roles) =>
        string.IsNullOrEmpty(roles) ? [] : roles.Split(',', StringSplitOptions.RemoveEmptyEntries);
}

public sealed record ResultadoLogin(EstadoLogin Estado, UsuarioSesion? Usuario = null, int MinutosRestantes = 0);

/// <summary>
/// Inicio de sesión con usuario y contraseña (RF-01). La contraseña se verifica contra un hash con sal
/// (PBKDF2 de ASP.NET Identity); tras N intentos fallidos la cuenta se bloquea por un tiempo (EDT 3.3).
/// El conteo y el bloqueo se resuelven en una sola sentencia SQL con la hora del servidor.
/// </summary>
public sealed class ServicioAutenticacion(
    FabricaConexiones fabrica,
    IPasswordHasher<UsuarioCredencial> hasher,
    PoliticaContrasena politica,
    IOptions<SeguridadOptions> opciones,
    ILogger<ServicioAutenticacion> log)
{
    // Hash válido para igualar el tiempo de respuesta cuando el usuario no existe.
    private static readonly string HashFicticio = new PasswordHasher<UsuarioCredencial>().HashPassword(null!, "no-existe");

    private const string ContarFallo = @"UPDATE dbo.Usuario
                  SET IntentosFallidos = CASE WHEN IntentosFallidos + 1 >= @max THEN 0 ELSE IntentosFallidos + 1 END,
                      BloqueadoHasta   = CASE WHEN IntentosFallidos + 1 >= @max
                                              THEN DATEADD(MINUTE, @minutos, SYSDATETIME()) ELSE BloqueadoHasta END
                  WHERE UsuarioId = @id";

    private sealed class FilaUsuario
    {
        public int UsuarioId { get; set; }
        public string NombreUsuario { get; set; } = "";
        public string Nombre { get; set; } = "";
        public string? Roles { get; set; }
        public string PasswordHash { get; set; } = "";
        public bool Activo { get; set; }
        public bool Bloqueado { get; set; }
        public int MinutosRestantes { get; set; }
        public bool DebeCambiarPassword { get; set; }
        public int VersionSesion { get; set; }
    }

    private const string SelectUsuario = @"SELECT u.UsuarioId, u.NombreUsuario, u.Nombre, rr.Roles, u.PasswordHash,
                     u.Activo, u.DebeCambiarPassword, u.VersionSesion,
                     CAST(CASE WHEN u.BloqueadoHasta > SYSDATETIME() THEN 1 ELSE 0 END AS bit) AS Bloqueado,
                     CASE WHEN u.BloqueadoHasta > SYSDATETIME()
                          THEN DATEDIFF(MINUTE, SYSDATETIME(), u.BloqueadoHasta) + 1 ELSE 0 END AS MinutosRestantes
              FROM dbo.Usuario u " + RolesSesion.Apply;

    /// <summary>Se entra con el correo institucional (único por usuario), no con el nombre de usuario.</summary>
    public async Task<ResultadoLogin> IniciarSesionAsync(string? correo, string? password, CancellationToken ct)
    {
        var o = opciones.Value;
        await using var cn = await fabrica.AbrirAsync(ct);

        correo = correo?.Trim();
        var fila = string.IsNullOrWhiteSpace(correo) ? null : await cn.QuerySingleOrDefaultAsync<FilaUsuario>(new CommandDefinition(
            $"{SelectUsuario} WHERE u.Correo = @correo", new { correo }, cancellationToken: ct));

        if (fila is null)
        {
            hasher.VerifyHashedPassword(null!, HashFicticio, password ?? "");   // iguala tiempos
            log.LogWarning("Inicio de sesión fallido: usuario inexistente o vacío");
            return new ResultadoLogin(EstadoLogin.CredencialesInvalidas);
        }

        if (fila.Bloqueado)
        {
            log.LogWarning("Inicio de sesión rechazado: cuenta {UsuarioId} bloqueada", fila.UsuarioId);
            return new ResultadoLogin(EstadoLogin.Bloqueado, MinutosRestantes: fila.MinutosRestantes);
        }

        var verificacion = hasher.VerifyHashedPassword(null!, fila.PasswordHash, password ?? "");
        if (verificacion == PasswordVerificationResult.Failed || !fila.Activo || fila.Roles is null)
        {
            await cn.ExecuteAsync(new CommandDefinition(ContarFallo,
                new { id = fila.UsuarioId, max = o.MaxIntentosFallidos, minutos = o.MinutosBloqueo }, cancellationToken: ct));
            log.LogWarning("Inicio de sesión fallido para la cuenta {UsuarioId}", fila.UsuarioId);
            return new ResultadoLogin(EstadoLogin.CredencialesInvalidas);
        }

        var nuevoHash = verificacion == PasswordVerificationResult.SuccessRehashNeeded
            ? hasher.HashPassword(null!, password!) : null;
        await cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE dbo.Usuario
              SET IntentosFallidos = 0, BloqueadoHasta = NULL, UltimoAcceso = SYSDATETIME(),
                  PasswordHash = COALESCE(@hash, PasswordHash)
              WHERE UsuarioId = @id", new { id = fila.UsuarioId, hash = nuevoHash }, cancellationToken: ct));

        log.LogInformation("Inicio de sesión correcto: cuenta {UsuarioId}", fila.UsuarioId);
        return new ResultadoLogin(EstadoLogin.Exito,
            new UsuarioSesion(fila.UsuarioId, fila.NombreUsuario, fila.Nombre, RolesSesion.Separar(fila.Roles), fila.DebeCambiarPassword, fila.VersionSesion));
    }

    /// <summary>
    /// El usuario autenticado cambia su contraseña. Exige la actual (los errores cuentan para el bloqueo), aplica la
    /// política y sube la versión de sesión: las demás sesiones abiertas del usuario quedan invalidadas.
    /// </summary>
    public async Task<UsuarioSesion> CambiarPasswordAsync(int usuarioId, string? actual, string? nueva, CancellationToken ct)
    {
        var o = opciones.Value;
        await using var cn = await fabrica.AbrirAsync(ct);
        var fila = await cn.QuerySingleOrDefaultAsync<FilaUsuario>(new CommandDefinition(
            $"{SelectUsuario} WHERE u.UsuarioId = @usuarioId", new { usuarioId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El usuario no existe.");

        if (fila.Bloqueado)
            throw new ConflictoException($"Cuenta bloqueada por intentos fallidos. Intente de nuevo en {fila.MinutosRestantes} minuto(s).");

        if (hasher.VerifyHashedPassword(null!, fila.PasswordHash, actual ?? "") == PasswordVerificationResult.Failed)
        {
            await cn.ExecuteAsync(new CommandDefinition(ContarFallo,
                new { id = fila.UsuarioId, max = o.MaxIntentosFallidos, minutos = o.MinutosBloqueo }, cancellationToken: ct));
            log.LogWarning("Cambio de contraseña rechazado: contraseña actual incorrecta (cuenta {UsuarioId})", fila.UsuarioId);
            throw new ValidacionException("actual", "La contraseña actual no es correcta.");
        }

        var errores = politica.Validar(nueva, fila.NombreUsuario).ToList();
        if (errores.Count == 0 && hasher.VerifyHashedPassword(null!, fila.PasswordHash, nueva!) != PasswordVerificationResult.Failed)
            errores.Add("La nueva contraseña debe ser distinta de la actual.");
        if (errores.Count > 0) throw new ValidacionException("nueva", string.Join(" ", errores));

        var version = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"UPDATE dbo.Usuario
              SET PasswordHash = @hash, DebeCambiarPassword = 0, IntentosFallidos = 0, BloqueadoHasta = NULL,
                  VersionSesion = VersionSesion + 1
              WHERE UsuarioId = @id;
              SELECT VersionSesion FROM dbo.Usuario WHERE UsuarioId = @id;",
            new { id = fila.UsuarioId, hash = hasher.HashPassword(null!, nueva!) }, cancellationToken: ct));

        log.LogInformation("Contraseña cambiada: cuenta {UsuarioId}", fila.UsuarioId);
        if (fila.Roles is null) throw new ProhibidoException("La cuenta no tiene un rol activo.");
        return new UsuarioSesion(fila.UsuarioId, fila.NombreUsuario, fila.Nombre, RolesSesion.Separar(fila.Roles), false, version);
    }
}
