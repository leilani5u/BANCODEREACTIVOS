using System.Security.Claims;

namespace BancoReactivos.Api.Seguridad;

public static class Roles
{
    /// <summary>Administrador general.</summary>
    public const string Admin = "ADMIN";
    /// <summary>Elaborador de reactivos y revisor par: tiene las dos funciones (script 026).</summary>
    public const string Capturista = "CAPT";
    /// <summary>Solo elaborador de reactivos.</summary>
    public const string Elaborador = "ELAB";
    /// <summary>Solo revisor par: revisa reactivos de otros elaboradores, nunca los propios.</summary>
    public const string RevisorPar = "REVPAR";
    public const string Juez = "JUEZ";
    public const string Diseñador = "DISEÑADOR";

    /// <summary>Si el rol elabora reactivos (los suyos): CAPT o ELAB.</summary>
    public static bool EsElaborador(string rol) => rol is Capturista or Elaborador;

    /// <summary>Si el rol revisa como par reactivos de otros: CAPT o REVPAR.</summary>
    public static bool EsRevisorPar(string rol) => rol is Capturista or RevisorPar;
}

public sealed class SeguridadOptions
{
    public const string Seccion = "Seguridad";

    /// <summary>Intentos fallidos consecutivos que bloquean la cuenta.</summary>
    public int MaxIntentosFallidos { get; set; } = 5;
    public int MinutosBloqueo { get; set; } = 15;
    /// <summary>Expiración de la sesión por inactividad (renovable).</summary>
    public int MinutosSesion { get; set; } = 20;
    /// <summary>Intentos de inicio de sesión por minuto y por IP.</summary>
    public int LoginPorMinuto { get; set; } = 10;

    // Política de contraseñas (altas, restablecimientos y cambios)
    public int MinLongitudPassword { get; set; } = 10;
    public int MaxLongitudPassword { get; set; } = 128;
    public bool RequiereMayuscula { get; set; } = true;
    public bool RequiereMinuscula { get; set; } = true;
    public bool RequiereDigito { get; set; } = true;
    public bool RequiereSimbolo { get; set; } = true;
}

/// <summary>Reclamaciones propias de la sesión.</summary>
public static class Reclamaciones
{
    /// <summary>Versión de sesión del usuario; si el ADMIN la sube, la sesión deja de ser válida.</summary>
    public const string VersionSesion = "sbr:ver";
    /// <summary>"1" mientras el usuario deba cambiar su contraseña temporal.</summary>
    public const string DebeCambiarPassword = "sbr:cp";
    /// <summary>"1" mientras el usuario no acepte la carta de confidencialidad vigente.</summary>
    public const string DebeAceptarCarta = "sbr:carta";
}

/// <summary>Tipo de apoyo para <c>IPasswordHasher</c> (el hash no depende del usuario).</summary>
public sealed class UsuarioCredencial;

/// <summary>Usuario autenticado de la solicitud actual.</summary>
public interface IUsuarioActual
{
    bool Autenticado { get; }
    int Id { get; }
    string NombreUsuario { get; }
    string Rol { get; }
}

public sealed class UsuarioActual(IHttpContextAccessor accesor) : IUsuarioActual
{
    private ClaimsPrincipal? Principal => accesor.HttpContext?.User;

    public bool Autenticado => Principal?.Identity?.IsAuthenticated == true;

    public int Id => Autenticado && int.TryParse(Principal!.FindFirstValue(ClaimTypes.NameIdentifier), out var id)
        ? id
        : throw new InvalidOperationException("No hay un usuario autenticado.");

    public string NombreUsuario => Principal?.FindFirstValue(ClaimTypes.Name)
        ?? throw new InvalidOperationException("No hay un usuario autenticado.");

    public string Rol => Principal?.FindFirstValue(ClaimTypes.Role)
        ?? throw new InvalidOperationException("No hay un usuario autenticado.");
}
