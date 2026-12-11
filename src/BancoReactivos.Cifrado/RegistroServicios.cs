using Azure.Identity;
using Azure.Security.KeyVault.Keys;
using Azure.Security.KeyVault.Secrets;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Cifrado;

public sealed class CifradoOptions
{
    public const string Seccion = "Cifrado";

    /// <summary>"Local" (solo desarrollo) o "AzureKeyVault".</summary>
    public string Proveedor { get; set; } = "Local";
    public LocalOptions Local { get; set; } = new();
    public AzureKeyVaultOptions AzureKeyVault { get; set; } = new();
}

public sealed class LocalOptions
{
    public string Directorio { get; set; } = ".llaves-dev";
    public string[] Aliases { get; set; } = ["desarrollo"];
    public bool GenerarSiNoExisten { get; set; } = true;
}

public sealed class AzureKeyVaultOptions
{
    /// <summary>Ej. https://mi-vault.vault.azure.net/</summary>
    public string? VaultUri { get; set; }
    public string NombreSecretoHmac { get; set; } = "sbr-hmac";
}

public static class RegistroServicios
{
    /// <summary>
    /// Registra el servicio de cifrado y el almacén de llaves según la sección "Cifrado".
    /// Quien llame debe registrar además un <see cref="ILlaveCatalogo"/>.
    /// </summary>
    public static IServiceCollection AddCifradoReactivos(this IServiceCollection servicios, IConfiguration configuracion)
    {
        servicios.Configure<CifradoOptions>(configuracion.GetSection(CifradoOptions.Seccion));
        servicios.AddSingleton<IProveedorLlaves>(sp =>
        {
            var o = sp.GetRequiredService<IOptions<CifradoOptions>>().Value;
            return o.Proveedor switch
            {
                "Local" => ProveedorLlavesLocal.DesdeDirectorio(o.Local.Directorio, o.Local.Aliases, o.Local.GenerarSiNoExisten),
                "AzureKeyVault" => CrearAzure(o.AzureKeyVault),
                _ => throw new InvalidOperationException($"Proveedor de llaves desconocido: '{o.Proveedor}'."),
            };
        });
        servicios.AddSingleton<IServicioCifrado, ServicioCifrado>();
        return servicios;
    }

    private static ProveedorLlavesAzureKeyVault CrearAzure(AzureKeyVaultOptions o)
    {
        if (string.IsNullOrWhiteSpace(o.VaultUri))
            throw new InvalidOperationException("Cifrado:AzureKeyVault:VaultUri es obligatorio.");
        var uri = new Uri(o.VaultUri);
        var credencial = new DefaultAzureCredential();
        return new ProveedorLlavesAzureKeyVault(
            new KeyClient(uri, credencial), new SecretClient(uri, credencial), o.NombreSecretoHmac);
    }
}

