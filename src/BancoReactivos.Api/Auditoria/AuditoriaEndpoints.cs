namespace BancoReactivos.Api.Auditoria;

public static class AuditoriaEndpoints
{
    public static IEndpointRouteBuilder MapAuditoria(this IEndpointRouteBuilder rutas)
    {
        // ---- Bitácora (solo ADMIN) ----
        var bitacora = rutas.MapGroup("/api/bitacora").RequireAuthorization();

        bitacora.MapGet("/", async ([AsParameters] FiltroBitacora f, BitacoraServicio s, CancellationToken ct) =>
            Results.Ok(await s.ConsultarAsync(f, ct)));

        bitacora.MapGet("/exportar", async ([AsParameters] FiltroBitacora f, string? formato, BitacoraServicio s, CancellationToken ct) =>
        {
            var archivo = await s.ExportarAsync(f, formato, ct);
            return Results.File(archivo.Contenido, archivo.TipoContenido, archivo.Nombre);
        });

        // ---- Reportes (ADMIN y DISEÑADOR) ----
        var reportes = rutas.MapGroup("/api/reportes").RequireAuthorization();

        reportes.MapGet("/reactivos-por-estatus", async (ReporteServicio s, CancellationToken ct) => Results.Ok(await s.PorEstatusAsync(ct)));
        reportes.MapGet("/reactivos-por-area", async (ReporteServicio s, CancellationToken ct) => Results.Ok(await s.PorAreaAsync(ct)));
        reportes.MapGet("/uso", async (ReporteServicio s, CancellationToken ct) => Results.Ok(await s.UsoAsync(ct)));
        reportes.MapGet("/avance-jueces", async (ReporteServicio s, CancellationToken ct) => Results.Ok(await s.AvanceJuecesAsync(ct)));

        return rutas;
    }
}
