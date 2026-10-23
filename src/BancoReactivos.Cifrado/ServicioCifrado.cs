using System.Security.Cryptography;
using System.Text;

namespace BancoReactivos.Cifrado;

/// <summary>
/// Cifrado de sobre: cada registro tiene su propia DEK (AES-256) envuelta con una KEK del almacén
/// de llaves. El contenido se cifra con AES-256-GCM.
/// Formato del contenido cifrado: versión (1 B) | nonce (12 B) | texto cifrado | etiqueta GCM (16 B).
/// El cifrado es no determinista (nonce aleatorio); por eso los cambios se detectan con el HMAC.
/// </summary>
public sealed class ServicioCifrado : IServicioCifrado
{
    private const byte Version = 1;
    private const int TamanoNonce = 12;
    private const int TamanoEtiqueta = 16;
    private const int TamanoDek = 32;
    private const int Encabezado = 1 + TamanoNonce;

    private readonly IProveedorLlaves _proveedor;
    private readonly ILlaveCatalogo _catalogo;

    public ServicioCifrado(IProveedorLlaves proveedor, ILlaveCatalogo catalogo)
    {
        _proveedor = proveedor;
        _catalogo = catalogo;
    }

    public async Task<ClaveDatos> NuevaClaveDatosAsync(CancellationToken ct = default)
    {
        var llave = await _catalogo.ObtenerActivaAsync(ct);
        var dek = RandomNumberGenerator.GetBytes(TamanoDek);
        try
        {
            var envuelta = await _proveedor.EnvolverAsync(llave.Alias, dek, ct);
            return new ClaveDatos(dek, envuelta, llave.Id);
        }
        catch
        {
            CryptographicOperations.ZeroMemory(dek);
            throw;
        }
    }

    public async Task<ClaveDatos> AbrirClaveDatosAsync(byte[] dekCifrada, short llaveCifradoId, CancellationToken ct = default)
    {
        var llave = await _catalogo.ObtenerAsync(llaveCifradoId, ct);
        var dek = await _proveedor.DesenvolverAsync(llave.Alias, dekCifrada, ct);
        if (dek.Length != TamanoDek)
        {
            CryptographicOperations.ZeroMemory(dek);
            throw new ContenidoAlteradoException("La llave de datos desenvuelta tiene un tamaño inválido.");
        }
        return new ClaveDatos(dek, dekCifrada, llaveCifradoId);
    }

    public async Task<ClaveDatos> ReenvolverAsync(ClaveDatos clave, CancellationToken ct = default)
    {
        var llave = await _catalogo.ObtenerActivaAsync(ct);
        var copia = (byte[])clave.Dek.Clone();
        try
        {
            var envuelta = await _proveedor.EnvolverAsync(llave.Alias, copia, ct);
            return new ClaveDatos(copia, envuelta, llave.Id);
        }
        catch
        {
            CryptographicOperations.ZeroMemory(copia);
            throw;
        }
    }

    public byte[] Cifrar(ClaveDatos clave, ReadOnlySpan<byte> plano, CampoCifrado campo)
    {
        var salida = new byte[Encabezado + plano.Length + TamanoEtiqueta];
        salida[0] = Version;
        var nonce = salida.AsSpan(1, TamanoNonce);
        RandomNumberGenerator.Fill(nonce);

        using var aes = new AesGcm(clave.Dek, TamanoEtiqueta);
        aes.Encrypt(nonce, plano,
            salida.AsSpan(Encabezado, plano.Length),
            salida.AsSpan(Encabezado + plano.Length, TamanoEtiqueta),
            DatosAutenticados(campo));
        return salida;
    }

    public byte[] Descifrar(ClaveDatos clave, ReadOnlySpan<byte> cifrado, CampoCifrado campo)
    {
        if (cifrado.Length < Encabezado + TamanoEtiqueta || cifrado[0] != Version)
            throw new ContenidoAlteradoException("El contenido cifrado tiene un formato inválido.");

        var largo = cifrado.Length - Encabezado - TamanoEtiqueta;
        var plano = new byte[largo];
        try
        {
            using var aes = new AesGcm(clave.Dek, TamanoEtiqueta);
            aes.Decrypt(
                cifrado.Slice(1, TamanoNonce),
                cifrado.Slice(Encabezado, largo),
                cifrado.Slice(Encabezado + largo, TamanoEtiqueta),
                plano,
                DatosAutenticados(campo));
            return plano;
        }
        catch (CryptographicException ex)
        {
            CryptographicOperations.ZeroMemory(plano);
            throw new ContenidoAlteradoException(
                "El contenido cifrado fue alterado o no corresponde a su llave o campo.", ex);
        }
    }

    public string DescifrarTexto(ClaveDatos clave, ReadOnlySpan<byte> cifrado, CampoCifrado campo)
    {
        var plano = Descifrar(clave, cifrado, campo);
        try { return Encoding.UTF8.GetString(plano); }
        finally { CryptographicOperations.ZeroMemory(plano); }
    }

    public async Task<byte[]> CalcularHmacAsync(ReadOnlyMemory<byte> plano, CampoCifrado campo, CancellationToken ct = default)
    {
        var llave = await _proveedor.ObtenerLlaveHmacAsync(ct);
        using var hmac = IncrementalHash.CreateHMAC(HashAlgorithmName.SHA256, llave);
        hmac.AppendData(Encoding.UTF8.GetBytes($"SBR/v1/hmac/{campo}\0"));
        hmac.AppendData(plano.Span);
        return hmac.GetHashAndReset();
    }

    public async Task<ContenidoProtegido> ProtegerAsync(ClaveDatos clave, ReadOnlyMemory<byte> plano, CampoCifrado campo, CancellationToken ct = default)
    {
        var cifrado = Cifrar(clave, plano.Span, campo);
        var hmac = await CalcularHmacAsync(plano, campo, ct);
        return new ContenidoProtegido(cifrado, hmac);
    }

    public Task<ContenidoProtegido> ProtegerTextoAsync(ClaveDatos clave, string texto, CampoCifrado campo, CancellationToken ct = default)
    {
        var bytes = Encoding.UTF8.GetBytes(texto);
        return ProtegerAsync(clave, bytes, campo, ct);
    }

    private static byte[] DatosAutenticados(CampoCifrado campo) =>
        Encoding.UTF8.GetBytes($"SBR/v1/{campo}");
}
