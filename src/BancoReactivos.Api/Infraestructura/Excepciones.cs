namespace BancoReactivos.Api.Infraestructura;

/// <summary>Datos de entrada inválidos (HTTP 422).</summary>
public sealed class ValidacionException : Exception
{
    public ValidacionException(IDictionary<string, string[]> errores) : base("Los datos enviados no son válidos.") =>
        Errores = new Dictionary<string, string[]>(errores);

    public ValidacionException(string campo, string mensaje) : this(new Dictionary<string, string[]> { [campo] = [mensaje] }) { }

    public IReadOnlyDictionary<string, string[]> Errores { get; }
}

/// <summary>El recurso no existe (HTTP 404).</summary>
public sealed class NoEncontradoException(string mensaje) : Exception(mensaje);

/// <summary>El usuario autenticado no tiene permiso sobre el recurso (HTTP 403).</summary>
public sealed class ProhibidoException(string mensaje) : Exception(mensaje);

/// <summary>La operación choca con el estado actual del recurso (HTTP 409).</summary>
public sealed class ConflictoException(string mensaje) : Exception(mensaje);
