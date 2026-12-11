using BancoReactivos.Api.Administracion;

namespace BancoReactivos.Api.Ia;

public static class IaEndpoints
{
    public static IEndpointRouteBuilder MapIa(this IEndpointRouteBuilder rutas)
    {
        var g = rutas.MapGroup("/api/ia").RequireAuthorization();

        // ¿Puede este usuario pedir sugerencias? Lo usa el alta de reactivos para mostrar u ocultar el asistente.
        g.MapGet("/estado", async (SugerenciaIaServicio s, CancellationToken ct) => Results.Ok(await s.EstadoAsync(ct)));

        g.MapPost("/sugerencias", async (SolicitudSugerencia e, SugerenciaIaServicio s, CancellationToken ct) =>
            Results.Ok(await s.SugerirAsync(e, ct)));

        // Después de guardar el reactivo: qué sugerencias se aceptaron, editaron o descartaron (solo para la Bitácora).
        g.MapPost("/resumen", async (ResumenUsoIa e, SugerenciaIaServicio s, CancellationToken ct) =>
        {
            await s.RegistrarResumenAsync(e, ct);
            return Results.NoContent();
        });

        // Juez: revisión del reactivo que está evaluando. Solo de consulta: no cambia nada del reactivo.
        g.MapPost("/revision-juez/{asignacionId:int}", async (int asignacionId, RevisionJuezIaServicio s, CancellationToken ct) =>
            Results.Ok(await s.RevisarAsync(asignacionId, ct)));

        var admin = rutas.MapGroup("/api/admin/ia").RequireAuthorization(AdministracionEndpoints.PoliticaAdmin);
        admin.MapGet("/", async (SugerenciaIaServicio s, CancellationToken ct) => Results.Ok(await s.ConfiguracionAsync(ct)));
        admin.MapPut("/", async (ConfiguracionIaEntrada e, SugerenciaIaServicio s, CancellationToken ct) =>
            Results.Ok(await s.GuardarConfiguracionAsync(e, ct)));

        return rutas;
    }
}
