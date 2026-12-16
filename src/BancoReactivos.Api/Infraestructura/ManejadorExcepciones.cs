using BancoReactivos.Api.Ia;
using BancoReactivos.Cifrado;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Infraestructura;

/// <summary>
/// Convierte las excepciones de negocio, de cifrado y los errores de reglas de la base de datos
/// (catálogo de errores del script 004) en respuestas ProblemDetails. Nunca devuelve contenido de reactivos.
/// </summary>
public sealed class ManejadorExcepciones(ILogger<ManejadorExcepciones> log, IHostEnvironment entorno) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext http, Exception ex, CancellationToken ct)
    {
        ProblemDetails problema = ex switch
        {
            ValidacionException v => new ValidationProblemDetails(v.Errores.ToDictionary(k => k.Key, k => k.Value))
            {
                Status = 422, Title = "Datos inválidos", Detail = v.Message,
            },
            BadHttpRequestException b => Problema(b.StatusCode, "Solicitud inválida", b.Message),
            NoEncontradoException n => Problema(404, "No encontrado", n.Message),
            ProhibidoException p => Problema(403, "Acceso denegado", p.Message),
            ConflictoException c => Problema(409, "Conflicto con el estado del recurso", c.Message),
            LimiteIaException l => Problema(429, "Límite de sugerencias alcanzado", l.Message),
            IaNoDisponibleException i => Problema(503, "Asistente de IA no disponible", i.Message),
            ContenidoAlteradoException => Problema(500, "Contenido alterado",
                "El contenido almacenado no superó la verificación de integridad y no se muestra."),
            LlaveNoDisponibleException => Problema(503, "Almacén de llaves no disponible",
                "No fue posible usar la llave de cifrado. Intente más tarde."),
            SqlException s when MapearSql(s) is { } m => Problema(m.Status, m.Titulo, m.Detalle),
            // Solo en Desarrollo se devuelve el tipo y mensaje de la excepción para diagnosticar; fuera de él, nunca.
            _ => Problema(500, "Error interno", entorno.IsDevelopment() ? $"{ex.GetType().Name}: {ex.Message}" : "Ocurrió un error inesperado."),
        };

        if (problema.Status >= 500) log.LogError(ex, "Error {Estado} en {Ruta}", problema.Status, http.Request.Path);
        else log.LogInformation("{Estado} en {Ruta}: {Titulo}", problema.Status, http.Request.Path, problema.Title);

        problema.Instance = http.Request.Path;
        http.Response.StatusCode = problema.Status ?? 500;
        await http.Response.WriteAsJsonAsync(problema, problema.GetType(), options: null, contentType: "application/problem+json", ct);
        return true;
    }

    private static ProblemDetails Problema(int estado, string titulo, string detalle) =>
        new() { Status = estado, Title = titulo, Detail = detalle };

    /// <summary>Errores 50xxx del catálogo de la base de datos y violaciones de restricciones.</summary>
    private static (int Status, string Titulo, string Detalle)? MapearSql(SqlException e) => e.Number switch
    {
        50001 or 50002 => (403, "Acceso denegado", e.Message),
        50038 => (404, "No encontrado", e.Message),
        50010 or 50013 or 50021 or 50031 or 50033 or 50034 or 50035 or 50036 or 50037 or 50041 or 50042 or 50044
            => (409, "Conflicto con el estado del recurso", e.Message),
        50011 or 50012 or 50020 or 50043 or 50045 or 50046 => (422, "Regla de negocio incumplida", e.Message),
        2627 or 2601 => (409, "Registro duplicado", "Ya existe un registro con ese valor único (por ejemplo, la clave)."),
        547 => (422, "Datos inválidos", "Los datos no cumplen las restricciones de integridad."),
        _ => null,
    };
}
