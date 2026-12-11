namespace BancoReactivos.Api.Examenes;

public static class ExamenEndpoints
{
    public static IEndpointRouteBuilder MapExamenes(this IEndpointRouteBuilder rutas)
    {
        // ---- Pantallas de consulta de reactivos para el Diseñador ----
        rutas.MapGet("/api/reactivos/disponibles", async ([AsParameters] FiltroDisponibles f, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.DisponiblesAsync(f, ct))).RequireAuthorization();

        rutas.MapGet("/api/reactivos/utilizados", async ([AsParameters] FiltroUtilizados f, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.UtilizadosAsync(f, ct))).RequireAuthorization();

        // ---- Evaluaciones ----
        var g = rutas.MapGroup("/api/examenes").RequireAuthorization();

        g.MapPost("/", async (ExamenEntrada e, ExamenServicio s, CancellationToken ct) =>
        {
            var d = await s.CrearAsync(e, ct);
            return Results.Created($"/api/examenes/{d.ExamenId}", d);
        });

        g.MapGet("/", async ([AsParameters] FiltroExamenes f, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.ListarAsync(f, ct)));

        g.MapGet("/{id:int}", async (int id, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.ObtenerAsync(id, ct)));

        g.MapPut("/{id:int}", async (int id, ExamenActualizacion e, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.ActualizarAsync(id, e, ct)));

        g.MapPost("/{id:int}/estatus", async (int id, CambioEstatusExamen c, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.CambiarEstatusAsync(id, c, ct)));

        // ADMIN: Ensamble 0 → Pilotaje → Jueceo → Ensamble 1
        g.MapPost("/{id:int}/avanzar-etapa", async (int id, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.AvanzarEtapaAsync(id, ct)));

        g.MapPost("/{id:int}/cancelar", async (int id, ExamenServicio s, CancellationToken ct) =>
        {
            await s.CancelarAsync(id, ct);
            return Results.NoContent();
        });

        g.MapPost("/{id:int}/reactivos", async (int id, SeleccionReactivos sel, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.SeleccionarAsync(id, sel, ct)));

        g.MapDelete("/{id:int}/reactivos/{reactivoId:int}", async (int id, int reactivoId, ExamenServicio s, CancellationToken ct) =>
        {
            await s.QuitarAsync(id, reactivoId, ct);
            return Results.NoContent();
        });

        g.MapPut("/{id:int}/orden", async (int id, OrdenReactivos o, ExamenServicio s, CancellationToken ct) =>
            Results.Ok(await s.OrdenarAsync(id, o, ct)));

        return rutas;
    }
}
