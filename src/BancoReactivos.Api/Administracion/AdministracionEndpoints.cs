using BancoReactivos.Api.Seguridad;

namespace BancoReactivos.Api.Administracion;

public static class AdministracionEndpoints
{
    public const string PoliticaAdmin = "Admin";

    public static IEndpointRouteBuilder MapAdministracion(this IEndpointRouteBuilder rutas)
    {
        // Los estatus son de solo consulta y los usa cualquier pantalla.
        rutas.MapGet("/api/catalogos/estatus", async (CatalogoAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.EstatusAsync(ct))).RequireAuthorization();

        var admin = rutas.MapGroup("/api/admin").RequireAuthorization(PoliticaAdmin);

        // ---- Usuarios (RF-02) ----
        var usuarios = admin.MapGroup("/usuarios");

        usuarios.MapGet("/", async ([AsParameters] FiltroUsuarios f, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ListarAsync(f, ct)));

        usuarios.MapPost("/", async (UsuarioEntrada e, UsuarioAdminServicio s, CancellationToken ct) =>
        {
            var r = await s.CrearAsync(e, ct);
            return Results.Created($"/api/admin/usuarios/{r.Usuario.UsuarioId}", r);
        });

        usuarios.MapGet("/{id:int}", async (int id, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ObtenerAsync(id, ct)));

        usuarios.MapPut("/{id:int}", async (int id, UsuarioActualizacion e, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ActualizarAsync(id, e, ct)));

        usuarios.MapPost("/{id:int}/baja", async (int id, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.DarDeBajaAsync(id, ct)));

        usuarios.MapPost("/{id:int}/alta", async (int id, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ReactivarAsync(id, ct)));

        usuarios.MapPost("/{id:int}/restablecer-password", async (int id, RestablecerPasswordSolicitud sol, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.RestablecerPasswordAsync(id, sol, ct)));

        usuarios.MapPost("/{id:int}/desbloquear", async (int id, UsuarioAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.DesbloquearAsync(id, ct)));

        // ---- Roles (RF-03) ----
        var roles = admin.MapGroup("/roles");
        roles.MapGet("/", async (CatalogoAdminServicio s, CancellationToken ct) => Results.Ok(await s.RolesAsync(ct)));
        roles.MapPost("/", async (RolEntrada e, CatalogoAdminServicio s, CancellationToken ct) =>
        {
            var r = await s.CrearRolAsync(e, ct);
            return Results.Created($"/api/admin/roles/{r.RolId}", r);
        });
        roles.MapPut("/{id:int}", async (int id, RolActualizacion e, CatalogoAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ActualizarRolAsync(id, e, ct)));

        // ---- Catálogos (RF-04): áreas y grados de dificultad ----
        var areas = admin.MapGroup("/areas");
        areas.MapGet("/", async (CatalogoAdminServicio s, CancellationToken ct) => Results.Ok(await s.AreasAsync(ct)));
        areas.MapPost("/", async (AreaEntrada e, CatalogoAdminServicio s, CancellationToken ct) =>
        {
            var a = await s.CrearAreaAsync(e, ct);
            return Results.Created($"/api/admin/areas/{a.AreaId}", a);
        });
        areas.MapPut("/{id:int}", async (int id, AreaActualizacion e, CatalogoAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ActualizarAreaAsync(id, e, ct)));

        var dificultades = admin.MapGroup("/dificultades");
        dificultades.MapPost("/", async (DificultadEntrada e, CatalogoAdminServicio s, CancellationToken ct) =>
        {
            var g = await s.CrearDificultadAsync(e, ct);
            return Results.Created($"/api/admin/dificultades/{g.GradoDificultadId}", g);
        });
        dificultades.MapPut("/{id:int}", async (int id, DificultadActualizacion e, CatalogoAdminServicio s, CancellationToken ct) =>
            Results.Ok(await s.ActualizarDificultadAsync(id, e, ct)));

        // ---- Llaves de cifrado (RF-04, RF-26) ----
        var llaves = admin.MapGroup("/llaves");
        llaves.MapGet("/", async (LlaveServicio s, CancellationToken ct) => Results.Ok(await s.ListarAsync(ct)));
        llaves.MapPost("/rotar", async (RotacionSolicitud sol, LlaveServicio s, IUsuarioActual usuario, CancellationToken ct) =>
        {
            var llave = await s.RotarAsync(sol, usuario.Id, ct);
            return Results.Created($"/api/admin/llaves/{llave.LlaveCifradoId}", llave);
        });
        llaves.MapPost("/reenvolver", async (int? lote, LlaveServicio s, CancellationToken ct) =>
            Results.Ok(await s.ReenvolverAsync(lote ?? 200, ct)));

        // ---- Diagnóstico de pilotaje (reunión 19/11/2026): solo ADMIN, lo exige el grupo ----
        var diagnosticos = admin.MapGroup("/diagnosticos");
        diagnosticos.MapGet("/", async (DiagnosticoServicio s, CancellationToken ct) => Results.Ok(await s.ListarAsync(ct)));
        // Reunión 03/12/2026: cargar la base de respuestas del pilotaje y calcular el diagnóstico en el sistema.
        diagnosticos.MapPost("/calcular", async (DiagnosticoCargaEntrada e, DiagnosticoCargaServicio s, CancellationToken ct) =>
        {
            var r = await s.CargarAsync(e, ct);
            return Results.Created($"/api/admin/diagnosticos/{r.DiagnosticoId}", r);
        });
        diagnosticos.MapGet("/{id:int}/exportar", async (int id, DiagnosticoServicio s, CancellationToken ct) =>
        {
            var archivo = await s.ExportarAsync(id, ct);
            return Results.File(archivo.Contenido, archivo.TipoContenido, archivo.Nombre);
        });

        return rutas;
    }
}
