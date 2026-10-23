using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace BancoReactivos.Cifrado;

/// <summary>
/// Almacén de llaves SOLO PARA DESARROLLO Y PRUEBAS: las KEK están en archivos o en memoria.
/// En producción se usa <see cref="ProveedorLlavesAzureKeyVault"/>.
/// La DEK se envuelve con AES-256-GCM: nonce (12 B) | DEK cifrada | etiqueta (16 B).
/// </summary>
public sealed partial class ProveedorLlavesLocal : IProveedorLlaves
{
    private const int TamanoNonce = 12;
    private const int TamanoEtiqueta = 16;

    private readonly ConcurrentDictionary<string, byte[]> _keks;
    private readonly byte[] _llaveHmac;
    private readonly string? _directorio;
    private readonly bool _crearBajoDemanda;
    private readonly object _bloqueoArchivos = new();

    /// <param name="directorio">Carpeta de los archivos kek-{alias}.key (opcional).</param>
    /// <param name="crearBajoDemanda">
    /// Si es verdadero, envolver con un alias nuevo crea su archivo (simula dar de alta una llave en el vault para
    /// una rotación). Desenvolver nunca crea llaves: una llave inexistente no puede abrir contenido.
    /// </param>
    public ProveedorLlavesLocal(IReadOnlyDictionary<string, byte[]> keks, byte[] llaveHmac,
        string? directorio = null, bool crearBajoDemanda = false)
    {
        foreach (var (alias, kek) in keks)
            if (kek.Length != 32)
                throw new ArgumentException($"La KEK '{alias}' debe medir 32 bytes.", nameof(keks));
        if (llaveHmac.Length < 32)
            throw new ArgumentException("La llave HMAC debe medir al menos 32 bytes.", nameof(llaveHmac));

        _keks = new ConcurrentDictionary<string, byte[]>(keks);
        _llaveHmac = llaveHmac;
        _directorio = directorio;
        _crearBajoDemanda = crearBajoDemanda && directorio is not null;
    }

    /// <summary>Llaves aleatorias en memoria (pruebas).</summary>
    public static ProveedorLlavesLocal CrearAleatorio(params string[] aliases) =>
        new(aliases.ToDictionary(a => a, _ => RandomNumberGenerator.GetBytes(32)),
            RandomNumberGenerator.GetBytes(32));

    /// <summary>Agrega una KEK aleatoria (simula crear una llave nueva en el almacén para una rotación).</summary>
    public void AgregarLlave(string alias) => _keks[alias] = RandomNumberGenerator.GetBytes(32);

    /// <summary>Lee kek-{alias}.key y hmac.key (Base64). Crea los que falten si <paramref name="generarFaltantes"/>.</summary>
    public static ProveedorLlavesLocal DesdeDirectorio(string directorio, IEnumerable<string> aliases, bool generarFaltantes)
    {
        Directory.CreateDirectory(directorio);
        var keks = new Dictionary<string, byte[]>();
        foreach (var alias in aliases)
        {
            ValidarAlias(alias);
            keks[alias] = LeerOGenerar(RutaKek(directorio, alias), generarFaltantes);
        }
        var hmac = LeerOGenerar(Path.Combine(directorio, "hmac.key"), generarFaltantes);
        return new ProveedorLlavesLocal(keks, hmac, directorio, generarFaltantes);
    }

    public Task<byte[]> EnvolverAsync(string alias, byte[] dek, CancellationToken ct = default)
    {
        var kek = ObtenerKek(alias, puedeCrear: true);
        var salida = new byte[TamanoNonce + dek.Length + TamanoEtiqueta];
        var nonce = salida.AsSpan(0, TamanoNonce);
        RandomNumberGenerator.Fill(nonce);
        using var aes = new AesGcm(kek, TamanoEtiqueta);
        aes.Encrypt(nonce, dek, salida.AsSpan(TamanoNonce, dek.Length),
            salida.AsSpan(TamanoNonce + dek.Length, TamanoEtiqueta), Aad(alias));
        return Task.FromResult(salida);
    }

    public Task<byte[]> DesenvolverAsync(string alias, byte[] dekEnvuelta, CancellationToken ct = default)
    {
        var kek = ObtenerKek(alias, puedeCrear: false);
        if (dekEnvuelta.Length < TamanoNonce + TamanoEtiqueta)
            throw new ContenidoAlteradoException("La llave de datos envuelta tiene un formato inválido.");

        var largo = dekEnvuelta.Length - TamanoNonce - TamanoEtiqueta;
        var dek = new byte[largo];
        try
        {
            using var aes = new AesGcm(kek, TamanoEtiqueta);
            aes.Decrypt(dekEnvuelta.AsSpan(0, TamanoNonce), dekEnvuelta.AsSpan(TamanoNonce, largo),
                dekEnvuelta.AsSpan(TamanoNonce + largo, TamanoEtiqueta), dek, Aad(alias));
            return Task.FromResult(dek);
        }
        catch (CryptographicException ex)
        {
            CryptographicOperations.ZeroMemory(dek);
            throw new ContenidoAlteradoException(
                "La llave de datos no pudo desenvolverse: fue alterada o la KEK no corresponde.", ex);
        }
    }

    public Task<byte[]> ObtenerLlaveHmacAsync(CancellationToken ct = default) => Task.FromResult(_llaveHmac);

    private byte[] ObtenerKek(string alias, bool puedeCrear)
    {
        if (_keks.TryGetValue(alias, out var kek)) return kek;

        if (_directorio is not null && AliasValidoRegex().IsMatch(alias))
        {
            lock (_bloqueoArchivos)
            {
                if (_keks.TryGetValue(alias, out kek)) return kek;
                var ruta = RutaKek(_directorio, alias);
                if (File.Exists(ruta) || (puedeCrear && _crearBajoDemanda))
                    return _keks[alias] = LeerOGenerar(ruta, generar: true);
            }
        }
        throw new LlaveNoDisponibleException($"La llave '{alias}' no está disponible en el almacén.");
    }

    private static string RutaKek(string directorio, string alias) => Path.Combine(directorio, $"kek-{alias}.key");

    private static void ValidarAlias(string alias)
    {
        if (!AliasValidoRegex().IsMatch(alias))
            throw new ArgumentException($"Alias de llave inválido: '{alias}'.", nameof(alias));
    }

    private static byte[] Aad(string alias) => Encoding.UTF8.GetBytes($"SBR/v1/DEK/{alias}");

    private static byte[] LeerOGenerar(string ruta, bool generar)
    {
        if (File.Exists(ruta))
            return Convert.FromBase64String(File.ReadAllText(ruta).Trim());
        if (!generar)
            throw new LlaveNoDisponibleException($"No existe el archivo de llave '{ruta}'.");
        var llave = RandomNumberGenerator.GetBytes(32);
        File.WriteAllText(ruta, Convert.ToBase64String(llave));
        return llave;
    }

    [GeneratedRegex(@"^[A-Za-z0-9._-]{1,100}$")]
    private static partial Regex AliasValidoRegex();
}
