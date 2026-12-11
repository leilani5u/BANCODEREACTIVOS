namespace BancoReactivos.Api.RevisionPar;

public static class RevisionParEndpoints
{
    public static IEndpointRouteBuilder MapRevisionPar(this IEndpointRouteBuilder rutas)
    {
        var g = rutas.MapGroup("/api/revision-par").RequireAuthorization();

        // ---- ADMIN ----
        g.MapPost("/asignaciones", async (AsignacionRevisionSolicitud s, RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.AsignarAsync(s, ct)));

        g.MapGet("/asignaciones", async ([AsParameters] FiltroRevisiones f, RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ListarAsync(f, ct)));

        g.MapPost("/asignaciones/{id:int}/cancelar", async (int id, RevisionParServicio svc, CancellationToken ct) =>
        {
            await svc.CancelarAsync(id, ct);
            return Results.NoContent();
        });

        g.MapGet("/revisores", async (RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.RevisoresAsync(ct)));

        // ---- Revisor par ----
        g.MapGet("/mias", async (string? estado, RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.MisRevisionesAsync(estado, ct)));

        g.MapGet("/mias/{id:int}", async (int id, RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ObtenerAsync(id, ct)));

        g.MapPost("/mias/{id:int}/concluir", async (int id, ConclusionRevision c, RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.ConcluirAsync(id, c, ct)));

        // ---- Elaborador y ADMIN: revisiones de un reactivo ----
        rutas.MapGet("/api/reactivos/{id:int}/revisiones-par", async (int id, RevisionParServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.DeReactivoAsync(id, ct))).RequireAuthorization();

        return rutas;
    }
}
