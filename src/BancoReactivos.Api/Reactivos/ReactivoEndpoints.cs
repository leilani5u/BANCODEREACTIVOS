namespace BancoReactivos.Api.Reactivos;

public static class ReactivoEndpoints
{
    public static IEndpointRouteBuilder MapReactivos(this IEndpointRouteBuilder rutas)
    {
        rutas.MapGet("/api/catalogos/areas", async (ReactivoServicio s, CancellationToken ct) =>
            Results.Ok((await s.AreasAsync(ct)).Select(a => new { areaId = a.Id, nombre = a.Nombre })))
            .RequireAuthorization();

        var g = rutas.MapGroup("/api/reactivos").RequireAuthorization();

        g.MapPost("/", async (ReactivoEntrada e, ReactivoServicio s, CancellationToken ct) =>
        {
            var d = await s.CrearAsync(e, ct);
            return Results.Created($"/api/reactivos/{d.ReactivoId}", d);
        });

        g.MapGet("/", async ([AsParameters] FiltroReactivos f, ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(await s.ListarAsync(f, ct)));

        // Sugerencia para el alta: { clave: "EJ-013" } o { clave: null } si no hay una clave con secuencia.
        g.MapGet("/siguiente-clave", async (ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(new { clave = await s.SiguienteClaveAsync(ct) }));

        // Aviso en vivo del alta y la edición: { disponible: true | false }.
        g.MapGet("/clave-disponible", async (string clave, ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(new { disponible = await s.ClaveDisponibleAsync(clave, ct) }));

        g.MapGet("/{id:int}",async (int id, ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(await s.ObtenerAsync(id, ct)));

        g.MapPut("/{id:int}", async (int id, ReactivoEntrada e, ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(await s.ActualizarAsync(id, e, ct)));

        g.MapPost("/{id:int}/baja", async (int id, ReactivoServicio s, CancellationToken ct) =>
        {
            await s.InactivarAsync(id, ct);
            return Results.NoContent();
        });

        return rutas;
    }
}
