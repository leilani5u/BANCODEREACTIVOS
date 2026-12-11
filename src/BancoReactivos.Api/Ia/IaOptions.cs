namespace BancoReactivos.Api.Ia;

/// <summary>
/// Conexión con Azure OpenAI para el asistente de reactivos (sección "IA" de appsettings).
/// Activar/apagar y el límite diario NO van aquí: están en dbo.Parametro (IA_HABILITADA, IA_LIMITE_DIARIO) y los
/// cambia el ADMIN desde Administración › Asistente IA sin reiniciar el sitio.
/// </summary>
public sealed class IaOptions
{
    public const string Seccion = "IA";

    public AzureOpenAiOptions AzureOpenAI { get; set; } = new();
}

public sealed class AzureOpenAiOptions
{
    /// <summary>https://&lt;recurso&gt;.openai.azure.com (sin la ruta /openai/...).</summary>
    public string Endpoint { get; set; } = "";

    /// <summary>Nombre del despliegue (deployment) del modelo en el recurso, p. ej. "gpt-4o".</summary>
    public string Deployment { get; set; } = "";

    public string ApiVersion { get; set; } = "2024-10-21";

    /// <summary>
    /// Secreto del Key Vault (el mismo de Cifrado:AzureKeyVault:VaultUri) que guarda la llave de API.
    /// Es la forma recomendada: la llave nunca queda en archivos.
    /// </summary>
    public string NombreSecretoApiKey { get; set; } = "sbr-azure-openai-key";

    /// <summary>Solo para Desarrollo (user-secrets o variable IA__AzureOpenAI__ApiKey). Si viene, no se consulta el Key Vault.</summary>
    public string? ApiKey { get; set; }

    public int SegundosEspera { get; set; } = 60;

    public bool Configurado => !string.IsNullOrWhiteSpace(Endpoint) && !string.IsNullOrWhiteSpace(Deployment);
}
