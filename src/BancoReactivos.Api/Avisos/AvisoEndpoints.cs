namespace BancoReactivos.Api.Avisos;

public static class AvisoEndpoints
{
    public static IEndpointRouteBuilder MapAvisos(this IEndpointRouteBuilder rutas)
    {
        var g = rutas.MapGroup("/api/avisos").RequireAuthorization();

        g.MapGet("", async (int? limite, AvisoServicio svc, CancellationToken ct) =>
            Results.Ok(await svc.MiosAsync(limite, ct)));

        g.MapPost("/{id:int}/leido", async (int id, AvisoServicio svc, CancellationToken ct) =>
        {
            await svc.MarcarLeidoAsync(id, ct);
            return Results.NoContent();
        });

        g.MapPost("/leidos", async (AvisoServicio svc, CancellationToken ct) =>
        {
            await svc.MarcarTodosAsync(ct);
            return Results.NoContent();
        });

        return rutas;
    }
}
