using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Azure.Identity;
using Azure.Security.KeyVault.Secrets;
using BancoReactivos.Cifrado;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Api.Ia;

/// <summary>Modelo de lenguaje que devuelve JSON. Interfaz para poder sustituirlo en pruebas.</summary>
public interface IClienteIa
{
    bool Configurado { get; }
    /// <summary>"Key Vault (secreto …)", "configuración" o "sin configurar". Solo informativo para el ADMIN.</summary>
    string OrigenLlave { get; }
    Task<string> CompletarJsonAsync(string sistema, string usuario, CancellationToken ct);
}

/// <summary>
/// Llama a Azure OpenAI (chat completions, salida JSON). La llave de API se lee del Key Vault del sistema y se guarda
/// una hora en memoria; nunca se registra en logs ni se devuelve al front.
/// </summary>
public sealed class ClienteAzureOpenAI(
    HttpClient http,
    IOptions<IaOptions> opciones,
    IOptions<CifradoOptions> cifrado,
    IMemoryCache cache,
    ILogger<ClienteAzureOpenAI> log) : IClienteIa
{
    private const string LlaveCache = "ia:apikey";
    private AzureOpenAiOptions O => opciones.Value.AzureOpenAI;

    public bool Configurado => O.Configurado;

    public string OrigenLlave =>
        !string.IsNullOrWhiteSpace(O.ApiKey) ? "configuración (solo Desarrollo)"
        : !string.IsNullOrWhiteSpace(cifrado.Value.AzureKeyVault.VaultUri) ? $"Key Vault (secreto «{O.NombreSecretoApiKey}»)"
        : "sin configurar";

    public async Task<string> CompletarJsonAsync(string sistema, string usuario, CancellationToken ct)
    {
        if (!O.Configurado) throw new IaNoDisponibleException("El asistente de IA no está configurado (falta IA:AzureOpenAI:Endpoint o Deployment).");
        var llave = await LlaveAsync(ct);

        var url = $"{O.Endpoint.TrimEnd('/')}/openai/deployments/{Uri.EscapeDataString(O.Deployment)}/chat/completions?api-version={Uri.EscapeDataString(O.ApiVersion)}";
        var cuerpo = new JsonObject
        {
            ["messages"] = new JsonArray(
                new JsonObject { ["role"] = "system", ["content"] = sistema },
                new JsonObject { ["role"] = "user", ["content"] = usuario }),
            // max_completion_tokens (no max_tokens) y sin temperature: los modelos de razonamiento rechazan esos dos
            // parámetros, y los anteriores (gpt-4o) también aceptan esta forma. El margen incluye los tokens de razonamiento.
            ["max_completion_tokens"] = 6000,
            ["response_format"] = new JsonObject { ["type"] = "json_object" },
        };

        // Cuerpo con Content-Length (no "chunked"): algunos proxies corporativos rechazan las solicitudes por partes.
        using var solicitud = new HttpRequestMessage(HttpMethod.Post, url) { Content = new StringContent(cuerpo.ToJsonString(), Encoding.UTF8, "application/json") };
        solicitud.Headers.Add("api-key", llave);

        using var limite = CancellationTokenSource.CreateLinkedTokenSource(ct);
        limite.CancelAfter(TimeSpan.FromSeconds(Math.Clamp(O.SegundosEspera, 5, 300)));
        HttpResponseMessage r;
        try
        {
            r = await http.SendAsync(solicitud, limite.Token);
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            throw new IaNoDisponibleException("El servicio de IA tardó demasiado en responder. Intente de nuevo.");
        }
        catch (HttpRequestException e)
        {
            log.LogWarning(e, "No se pudo conectar con Azure OpenAI");
            throw new IaNoDisponibleException("No se pudo conectar con el servicio de IA. Revise la salida a internet del servidor.");
        }

        using (r)
        {
            if (!r.IsSuccessStatusCode)
            {
                var detalle = await r.Content.ReadAsStringAsync(ct);
                log.LogWarning("Azure OpenAI respondió {Estado}: {Detalle}", (int)r.StatusCode, detalle.Length > 500 ? detalle[..500] : detalle);
                if (r.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden) cache.Remove(LlaveCache);   // por si se rotó la llave
                throw new IaNoDisponibleException(r.StatusCode switch
                {
                    HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden => "El servicio de IA rechazó la llave de API. Avise al administrador.",
                    HttpStatusCode.NotFound => "No se encontró el despliegue del modelo en Azure OpenAI. Avise al administrador.",
                    HttpStatusCode.TooManyRequests => "El servicio de IA está saturado. Espere un minuto e intente de nuevo.",
                    HttpStatusCode.BadRequest when detalle.Contains("content_filter", StringComparison.OrdinalIgnoreCase)
                        => "El filtro de contenido del servicio de IA bloqueó la solicitud. Intente con otro contenido o PDA.",
                    _ => "El servicio de IA no respondió correctamente. Intente más tarde.",
                });
            }
            using var doc = JsonDocument.Parse(await r.Content.ReadAsStreamAsync(ct));
            var eleccion = doc.RootElement.GetProperty("choices")[0];
            if (eleccion.TryGetProperty("finish_reason", out var fin) && fin.GetString() == "content_filter")
                throw new IaNoDisponibleException("El filtro de contenido del servicio de IA bloqueó la respuesta. Intente de nuevo.");
            return eleccion.GetProperty("message").GetProperty("content").GetString() ?? "";
        }
    }

    private async Task<string> LlaveAsync(CancellationToken ct)
    {
        if (!string.IsNullOrWhiteSpace(O.ApiKey)) return O.ApiKey;
        if (cache.TryGetValue(LlaveCache, out string? guardada) && guardada is not null) return guardada;

        var vault = cifrado.Value.AzureKeyVault.VaultUri;
        if (string.IsNullOrWhiteSpace(vault))
            throw new IaNoDisponibleException("No hay llave de API para el servicio de IA (sin Key Vault configurado).");
        try
        {
            var cliente = new SecretClient(new Uri(vault), new DefaultAzureCredential());
            var secreto = await cliente.GetSecretAsync(O.NombreSecretoApiKey, cancellationToken: ct);
            var valor = secreto.Value.Value;
            cache.Set(LlaveCache, valor, TimeSpan.FromHours(1));
            return valor;
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            log.LogError(e, "No se pudo leer el secreto {Secreto} del Key Vault", O.NombreSecretoApiKey);
            throw new IaNoDisponibleException("No se pudo leer la llave del servicio de IA en el almacén de llaves. Avise al administrador.");
        }
    }
}

/// <summary>El servicio de IA no se puede usar ahora (HTTP 503).</summary>
public sealed class IaNoDisponibleException(string mensaje) : Exception(mensaje);

/// <summary>Se alcanzó el límite diario de sugerencias del usuario (HTTP 429).</summary>
public sealed class LimiteIaException(string mensaje) : Exception(mensaje);
