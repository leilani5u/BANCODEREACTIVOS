using System.Security.Cryptography;

namespace BancoReactivos.Cifrado;

/// <summary>
/// Campo al que pertenece el contenido. Se incluye como dato autenticado (AAD) en el cifrado
/// y como contexto del HMAC, de modo que un contenido cifrado no puede moverse a otro campo.
/// </summary>
public enum CampoCifrado
{
    ReactivoDescripcion = 1,
    ReactivoImagen = 2,
    RespuestaTexto = 3,
    RespuestaImagen = 4,
    ReactivoArgumentacion = 5,
    /// <summary>Copia completa de una versión del reactivo (linaje, script 025). Usa la llave de datos del reactivo.</summary>
    ReactivoVersion = 6,
}

/// <summary>El contenido cifrado fue modificado o no corresponde a su llave/campo (etiqueta GCM inválida).</summary>
public sealed class ContenidoAlteradoException : Exception
{
    public ContenidoAlteradoException(string mensaje, Exception? inner = null) : base(mensaje, inner) { }
}

/// <summary>La llave solicitada no existe o el almacén de llaves no está disponible.</summary>
public sealed class LlaveNoDisponibleException : Exception
{
    public LlaveNoDisponibleException(string mensaje, Exception? inner = null) : base(mensaje, inner) { }
}

/// <summary>Llave maestra (KEK) registrada en dbo.CatLlaveCifrado. El material vive en el almacén de llaves.</summary>
public sealed record LlaveCifrado(short Id, string Alias);

/// <summary>Catálogo de llaves (metadatos). La implementación de producción lee dbo.CatLlaveCifrado.</summary>
public interface ILlaveCatalogo
{
    Task<LlaveCifrado> ObtenerActivaAsync(CancellationToken ct = default);
    Task<LlaveCifrado> ObtenerAsync(short llaveId, CancellationToken ct = default);
}

/// <summary>
/// Almacén de llaves: envuelve y desenvuelve DEK con la KEK identificada por su alias y entrega
/// la llave secreta del HMAC. Las KEK nunca salen del almacén en producción (Key Vault / HSM).
/// </summary>
public interface IProveedorLlaves
{
    Task<byte[]> EnvolverAsync(string alias, byte[] dek, CancellationToken ct = default);
    Task<byte[]> DesenvolverAsync(string alias, byte[] dekEnvuelta, CancellationToken ct = default);
    Task<byte[]> ObtenerLlaveHmacAsync(CancellationToken ct = default);
}

/// <summary>
/// Llave de datos (DEK) de un registro, en claro y envuelta. Solo vive en memoria el tiempo que
/// se usa: al liberarla se borra. Guardar en la base de datos únicamente <see cref="DekCifrada"/>
/// y <see cref="LlaveCifradoId"/>.
/// </summary>
public sealed class ClaveDatos : IDisposable
{
    private readonly byte[] _dek;
    private bool _liberada;

    public ClaveDatos(byte[] dek, byte[] dekCifrada, short llaveCifradoId)
    {
        _dek = dek;
        DekCifrada = dekCifrada;
        LlaveCifradoId = llaveCifradoId;
    }

    /// <summary>DEK envuelta con la KEK (columna DekCifrada).</summary>
    public byte[] DekCifrada { get; }

    /// <summary>KEK usada para envolverla (columna LlaveCifradoId).</summary>
    public short LlaveCifradoId { get; }

    internal byte[] Dek => _liberada ? throw new ObjectDisposedException(nameof(ClaveDatos)) : _dek;

    public void Dispose()
    {
        if (_liberada) return;
        CryptographicOperations.ZeroMemory(_dek);
        _liberada = true;
    }
}

/// <summary>Contenido listo para guardar: texto cifrado y su HMAC.</summary>
public sealed record ContenidoProtegido(byte[] Cifrado, byte[] Hmac);

/// <summary>Única capa que ve contenido en claro (EDT 4.1).</summary>
public interface IServicioCifrado
{
    /// <summary>Crea una DEK nueva y la envuelve con la KEK activa (un registro nuevo).</summary>
    Task<ClaveDatos> NuevaClaveDatosAsync(CancellationToken ct = default);

    /// <summary>Desenvuelve la DEK guardada de un registro para leer o modificar su contenido.</summary>
    Task<ClaveDatos> AbrirClaveDatosAsync(byte[] dekCifrada, short llaveCifradoId, CancellationToken ct = default);

    /// <summary>Rotación (RF-26): envuelve la misma DEK con la KEK activa. El contenido no se vuelve a cifrar.</summary>
    Task<ClaveDatos> ReenvolverAsync(ClaveDatos clave, CancellationToken ct = default);

    byte[] Cifrar(ClaveDatos clave, ReadOnlySpan<byte> plano, CampoCifrado campo);
    byte[] Descifrar(ClaveDatos clave, ReadOnlySpan<byte> cifrado, CampoCifrado campo);
    string DescifrarTexto(ClaveDatos clave, ReadOnlySpan<byte> cifrado, CampoCifrado campo);

    /// <summary>HMAC-SHA256 con la llave secreta del almacén y el campo como contexto.</summary>
    Task<byte[]> CalcularHmacAsync(ReadOnlyMemory<byte> plano, CampoCifrado campo, CancellationToken ct = default);

    /// <summary>Cifra y calcula el HMAC del contenido en claro (las dos columnas que se guardan).</summary>
    Task<ContenidoProtegido> ProtegerAsync(ClaveDatos clave, ReadOnlyMemory<byte> plano, CampoCifrado campo, CancellationToken ct = default);
    Task<ContenidoProtegido> ProtegerTextoAsync(ClaveDatos clave, string texto, CampoCifrado campo, CancellationToken ct = default);
}
