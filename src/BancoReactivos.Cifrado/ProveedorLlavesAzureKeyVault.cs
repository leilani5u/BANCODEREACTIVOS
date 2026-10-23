using System.Collections.Concurrent;
using Azure;
using Azure.Security.KeyVault.Keys;
using Azure.Security.KeyVault.Keys.Cryptography;
using Azure.Security.KeyVault.Secrets;

namespace BancoReactivos.Cifrado;

/// <summary>
/// Almacén de llaves de producción en Azure Key Vault (o Managed HSM).
/// - La KEK es una llave RSA del vault; la DEK se envuelve con RSA-OAEP-256 dentro del vault,
///   por lo que la KEK nunca sale de él. Una llave RSA-4096 produce 512 bytes (cabe en varbinary(512)).
/// - El alias de la KEK es el nombre de la llave en el vault, o "nombre/versión" para fijar versión.
/// - La llave del HMAC es un secreto del vault (Base64, 32 bytes o más), con caché de 30 minutos.
/// La cuenta de servicio solo necesita permisos wrapKey, unwrapKey y get secret.
/// </summary>
public sealed class ProveedorLlavesAzureKeyVault : IProveedorLlaves
{
    private static readonly TimeSpan VigenciaCacheHmac = TimeSpan.FromMinutes(30);

    private readonly KeyClient _llaves;
    private readonly SecretClient _secretos;
    private readonly string _nombreSecretoHmac;
    private readonly ConcurrentDictionary<string, CryptographyClient> _clientes = new();
    private readonly SemaphoreSlim _bloqueoHmac = new(1, 1);
    private byte[]? _hmac;
    private DateTimeOffset _hmacExpira;

    public ProveedorLlavesAzureKeyVault(KeyClient llaves, SecretClient secretos, string nombreSecretoHmac)
    {
        _llaves = llaves;
        _secretos = secretos;
        _nombreSecretoHmac = nombreSecretoHmac;
    }

    public async Task<byte[]> EnvolverAsync(string alias, byte[] dek, CancellationToken ct = default)
    {
        try
        {
            var r = await Cliente(alias).WrapKeyAsync(KeyWrapAlgorithm.RsaOaep256, dek, ct);
            return r.EncryptedKey;
        }
        catch (RequestFailedException ex)
        {
            throw new LlaveNoDisponibleException($"No fue posible envolver con la llave '{alias}' del vault.", ex);
        }
    }

    public async Task<byte[]> DesenvolverAsync(string alias, byte[] dekEnvuelta, CancellationToken ct = default)
    {
        try
        {
            var r = await Cliente(alias).UnwrapKeyAsync(KeyWrapAlgorithm.RsaOaep256, dekEnvuelta, ct);
            return r.Key;
        }
        catch (RequestFailedException ex) when (ex.Status is 400)
        {
            throw new ContenidoAlteradoException("La llave de datos no pudo desenvolverse: fue alterada o la KEK no corresponde.", ex);
        }
        catch (RequestFailedException ex)
        {
            throw new LlaveNoDisponibleException($"No fue posible desenvolver con la llave '{alias}' del vault.", ex);
        }
    }

    public async Task<byte[]> ObtenerLlaveHmacAsync(CancellationToken ct = default)
    {
        if (_hmac is not null && DateTimeOffset.UtcNow < _hmacExpira) return _hmac;

        await _bloqueoHmac.WaitAsync(ct);
        try
        {
            if (_hmac is not null && DateTimeOffset.UtcNow < _hmacExpira) return _hmac;
            try
            {
                var secreto = await _secretos.GetSecretAsync(_nombreSecretoHmac, cancellationToken: ct);
                var llave = Convert.FromBase64String(secreto.Value.Value);
                if (llave.Length < 32)
                    throw new LlaveNoDisponibleException($"El secreto '{_nombreSecretoHmac}' debe tener al menos 32 bytes.");
                _hmac = llave;
                _hmacExpira = DateTimeOffset.UtcNow + VigenciaCacheHmac;
                return llave;
            }
            catch (RequestFailedException ex)
            {
                throw new LlaveNoDisponibleException($"No fue posible leer el secreto '{_nombreSecretoHmac}' del vault.", ex);
            }
        }
        finally
        {
            _bloqueoHmac.Release();
        }
    }

    private CryptographyClient Cliente(string alias) =>
        _clientes.GetOrAdd(alias, a =>
        {
            var partes = a.Split('/', 2);
            return partes.Length == 2
                ? _llaves.GetCryptographyClient(partes[0], partes[1])
                : _llaves.GetCryptographyClient(partes[0]);
        });
}
