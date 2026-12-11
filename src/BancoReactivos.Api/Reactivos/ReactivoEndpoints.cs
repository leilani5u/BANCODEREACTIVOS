namespace BancoReactivos.Api.Reactivos;

public static class ReactivoEndpoints
{
    public static IEndpointRouteBuilder MapReactivos(this IEndpointRouteBuilder rutas)
    {
        rutas.MapGet("/api/catalogos/areas", async (ReactivoServicio s, CancellationToken ct) =>
            Results.Ok((await s.AreasAsync(ct)).Select(a => new { areaId = a.Id, nombre = a.Nombre })))
            .RequireAuthorization();

        // ---- Catálogos académicos (script 019) ----
        // Contenido y PDA se piden en cascada: el contenido depende del grado y la disciplina, y el PDA
        // del contenido. Así el capturista solo ve combinaciones válidas del plan analítico.

        rutas.MapGet("/api/catalogos/grados", async (ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(await s.GradosAsync(ct))).RequireAuthorization();

        rutas.MapGet("/api/catalogos/contenidos", async (int gradoId, int areaId, ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(await s.ContenidosAsync(gradoId, areaId, ct))).RequireAuthorization();

        rutas.MapGet("/api/catalogos/pdas", async (int contenidoId, ReactivoServicio s, CancellationToken ct) =>
            Results.Ok(await s.PdasAsync(contenidoId, ct))).RequireAuthorization();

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

        // ---- Linaje (script 025): ADMIN y el capturista dueño. El juez no. ----
        g.MapGet("/{id:int}/linaje", async (int id, LinajeServicio s, CancellationToken ct) =>
            Results.Ok(await s.ObtenerAsync(id, ct)));

        g.MapGet("/{id:int}/versiones/{numero:int}", async (int id, int numero, LinajeServicio s, CancellationToken ct) =>
            Results.Ok(await s.VersionAsync(id, numero, ct)));

        return rutas;
    }
}
