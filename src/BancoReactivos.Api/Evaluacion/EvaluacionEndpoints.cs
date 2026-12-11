namespace BancoReactivos.Api.Evaluacion;

public static class EvaluacionEndpoints
{
    public static IEndpointRouteBuilder MapEvaluacion(this IEndpointRouteBuilder rutas)
    {
        rutas.MapGet("/api/catalogos/dificultades", async (EvaluacionServicio s, CancellationToken ct) =>
            Results.Ok(await s.DificultadesAsync(ct))).RequireAuthorization();

        // ---- ADMIN: envío a jueces y seguimiento ----
        var asignaciones = rutas.MapGroup("/api/asignaciones").RequireAuthorization();

        asignaciones.MapPost("/", async (AsignacionSolicitud s, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.AsignarAsync(s, ct)));

        asignaciones.MapGet("/", async ([AsParameters] FiltroAsignaciones f, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ListarAsignacionesAsync(f, ct)));

        // ?reactivoIds=1&reactivoIds=2 → jueces que ya tienen cada reactivo en el ciclo vigente
        asignaciones.MapGet("/vigentes", async (int[]? reactivoIds, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.VigentesAsync(reactivoIds ?? [], ct)));

        asignaciones.MapPost("/{id:int}/cancelar", async (int id, EvaluacionServicio svc, CancellationToken ct) =>
        {
            await svc.CancelarAsignacionAsync(id, ct);
            return Results.NoContent();
        });

        asignaciones.MapPost("/{id:int}/reasignar", async (int id, ReasignacionSolicitud s, EvaluacionServicio svc, CancellationToken ct) =>
        {
            await svc.ReasignarAsync(id, s, ct);
            return Results.NoContent();
        });

        // ---- ADMIN: Validado o No validado después del jueceo ----
        rutas.MapPost("/api/reactivos/{id:int}/dictamen", async (int id, DictamenSolicitud d, EvaluacionServicio svc, CancellationToken ct) =>
        {
            await svc.DictaminarAsync(id, d, ct);
            return Results.NoContent();
        }).RequireAuthorization();

        // ---- ADMIN y DISEÑADOR: resultados por reactivo ----
        rutas.MapGet("/api/reactivos/{id:int}/resultados", async (int id, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ResultadosAsync(id, ct))).RequireAuthorization();

        // ---- JUEZ ----
        var juez = rutas.MapGroup("/api/juez").RequireAuthorization();

        juez.MapGet("/reactivos", async (string? estado, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.MisReactivosAsync(estado, ct)));

        juez.MapGet("/asignaciones/{id:int}", async (int id, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ObtenerEvaluacionAsync(id, ct)));

        juez.MapPut("/asignaciones/{id:int}", async (int id, EvaluacionJuezEntrada e, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.GuardarAsync(id, e, ct)));

        // El juez edita todo el instrumento, también las respuestas (11/12/2026).
        juez.MapPut("/asignaciones/{id:int}/instrumento", async (int id, Reactivos.ReactivoEntrada e, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.EditarReactivoAsync(id, e, ct)));

        juez.MapPost("/asignaciones/{id:int}/concluir", async (int id, EvaluacionJuezEntrada? e, EvaluacionServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ConcluirAsync(id, e, ct)));

        return rutas;
    }
}
