using System.Data;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.RevisionPar;

/// <summary>
/// Revisión par (cambios del área del 11/12/2026). El ADMIN asigna un reactivo Registrado a un revisor par que no es su
/// autor; el revisor lo aprueba (pasa a Revisado) o lo devuelve con observaciones (sigue Registrado y el elaborador las
/// ve). El revisor no edita y no sabe quién elaboró el reactivo. Las reglas las aplican también los procedimientos y el
/// trigger de dbo.RevisionPar (script 026).
/// </summary>
internal sealed class RevisionParServicio(FabricaConexiones fabrica, ReactivoServicio reactivos, IUsuarioActual usuario)
{
    private const int MaxReactivosPorEnvio = 200, MaxObservaciones = 2000, LargoExtracto = 90;

    // ---------- ADMIN ----------

    public async Task<ResumenAsignacionRevision> AsignarAsync(AsignacionRevisionSolicitud s, CancellationToken ct)
    {
        ExigirAdmin();
        var ids = s.ReactivoIds.Distinct().ToList();
        var errores = new Dictionary<string, string[]>();
        if (ids.Count == 0) errores["reactivoIds"] = ["Seleccione al menos un reactivo."];
        if (ids.Count > MaxReactivosPorEnvio) errores["reactivoIds"] = [$"Se admiten hasta {MaxReactivosPorEnvio} reactivos por envío."];
        if (s.RevisorId <= 0) errores["revisorId"] = ["Seleccione el revisor par."];
        if (s.FechaLimite is { } f && f < DateOnly.FromDateTime(DateTime.Today)) errores["fechaLimite"] = ["La fecha límite no puede ser anterior a hoy."];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var resumen = new ResumenAsignacionRevision();
        foreach (var reactivoId in ids)
        {
            var r = new ResultadoAsignacionRevision { ReactivoId = reactivoId };
            try
            {
                var p = new DynamicParameters();
                p.Add("ReactivoId", reactivoId);
                p.Add("RevisorUsuarioId", s.RevisorId);
                p.Add("AdminUsuarioId", usuario.Id);
                p.Add("FechaLimite", s.FechaLimite?.ToDateTime(TimeOnly.MinValue), DbType.Date);
                await cn.ExecuteAsync(new CommandDefinition("dbo.usp_AsignarRevisionPar", p,
                    commandType: CommandType.StoredProcedure, cancellationToken: ct));
                r.Exito = true;
                resumen.Exitosas++;
            }
            catch (SqlException ex) when (ex.Number is >= 50000 and < 51000)
            {
                r.Error = ex.Message;      // se informa por reactivo y se sigue con los demás
                resumen.Fallidas++;
            }
            resumen.Resultados.Add(r);
        }
        return resumen;
    }

    public async Task<Pagina<RevisionResumen>> ListarAsync(FiltroRevisiones f, CancellationToken ct)
    {
        ExigirAdmin();
        var pagina = Math.Max(1, f.Pagina ?? 1);
        var tamano = Math.Clamp(f.Tamano ?? 20, 1, 100);
        const string desde = @"FROM dbo.RevisionPar rp
            JOIN dbo.Reactivo r ON r.ReactivoId = rp.ReactivoId
            JOIN dbo.Usuario a ON a.UsuarioId = r.CreadoPorUsuarioId
            JOIN dbo.Usuario v ON v.UsuarioId = rp.RevisorUsuarioId
            JOIN dbo.CatEstatusRevisionPar e ON e.EstatusRevisionParId = rp.EstatusRevisionParId
            WHERE (@reactivoId IS NULL OR rp.ReactivoId = @reactivoId)
              AND (@revisorId IS NULL OR rp.RevisorUsuarioId = @revisorId)
              AND (@estatusId IS NULL OR rp.EstatusRevisionParId = @estatusId)";
        var p = new { reactivoId = f.ReactivoId, revisorId = f.RevisorId, estatusId = f.EstatusId, salto = (pagina - 1) * tamano, cantidad = tamano };

        await using var cn = await fabrica.AbrirAsync(ct);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {desde} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<RevisionResumen>(new CommandDefinition(
            $@"SELECT rp.RevisionParId, rp.ReactivoId, r.Clave, CONCAT(a.Nombre, ' ', a.ApellidoPaterno) AS Autor,
                      rp.RevisorUsuarioId, CONCAT(v.Nombre, ' ', v.ApellidoPaterno) AS Revisor, rp.Ciclo,
                      rp.EstatusRevisionParId, e.Nombre AS Estatus, rp.FechaAsignacion, rp.FechaLimite, rp.FechaConclusion, rp.Observaciones
               {desde} ORDER BY rp.FechaAsignacion DESC, rp.RevisionParId DESC
               OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)", p, cancellationToken: ct))).ToList();
        return new Pagina<RevisionResumen> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    /// <summary>Usuarios activos con la función de revisor par (CAPT o REVPAR), con sus revisiones pendientes.</summary>
    public async Task<List<RevisorPar>> RevisoresAsync(CancellationToken ct)
    {
        ExigirAdmin();
        await using var cn = await fabrica.AbrirAsync(ct);
        return (await cn.QueryAsync<RevisorPar>(new CommandDefinition(
            @"SELECT u.UsuarioId, CONCAT(u.Nombre, ' ', u.ApellidoPaterno) AS Nombre,
                     (SELECT COUNT(*) FROM dbo.RevisionPar rp WHERE rp.RevisorUsuarioId = u.UsuarioId AND rp.EstatusRevisionParId = 1) AS Pendientes
              FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId
              WHERE u.Activo = 1 AND r.Activo = 1 AND r.Clave IN (@capt, @revpar)
              ORDER BY u.Nombre, u.ApellidoPaterno",
            new { capt = Roles.Capturista, revpar = Roles.RevisorPar }, cancellationToken: ct))).ToList();
    }

    public async Task CancelarAsync(int revisionId, CancellationToken ct)
    {
        ExigirAdmin();
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_CancelarRevisionPar",
            new { RevisionParId = revisionId, AdminUsuarioId = usuario.Id },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
    }

    // ---------- Revisor par ----------

    public async Task<List<MiRevision>> MisRevisionesAsync(string? estado, CancellationToken ct)
    {
        ExigirRevisor();
        bool? pendientes = estado?.Trim().ToLowerInvariant() switch
        {
            null or "" => null,
            "pendientes" => true,
            "concluidas" => false,
            _ => throw new ValidacionException("estado", "Use pendientes o concluidas."),
        };

        await using var cn = await fabrica.AbrirAsync(ct);
        var filas = (await cn.QueryAsync<MiRevision>(new CommandDefinition(
            @"SELECT rp.RevisionParId, rp.ReactivoId, r.Clave, ar.Nombre AS Area, rp.EstatusRevisionParId, e.Nombre AS Estatus,
                     rp.FechaAsignacion, rp.FechaLimite, rp.FechaConclusion,
                     CAST(CASE WHEN rp.EstatusRevisionParId = 1 AND rp.FechaLimite < CAST(SYSDATETIME() AS date)
                               THEN 1 ELSE 0 END AS bit) AS Vencida
              FROM dbo.RevisionPar rp
              JOIN dbo.Reactivo r ON r.ReactivoId = rp.ReactivoId
              JOIN dbo.CatArea ar ON ar.AreaId = r.AreaId
              JOIN dbo.CatEstatusRevisionPar e ON e.EstatusRevisionParId = rp.EstatusRevisionParId
              WHERE rp.RevisorUsuarioId = @u AND rp.EstatusRevisionParId <> 4
                AND (@pendientes IS NULL OR (@pendientes = 1 AND rp.EstatusRevisionParId = 1)
                                         OR (@pendientes = 0 AND rp.EstatusRevisionParId IN (2, 3)))
              ORDER BY CASE WHEN rp.EstatusRevisionParId = 1 THEN 0 ELSE 1 END,
                       CASE WHEN rp.FechaLimite IS NULL THEN 1 ELSE 0 END, rp.FechaLimite, rp.RevisionParId",
            new { u = usuario.Id, pendientes }, cancellationToken: ct))).ToList();

        // Solo se descifran reactivos asignados a este revisor (la consulta ya filtró por RevisorUsuarioId).
        var extractos = await reactivos.ExtractosAsync(filas.Select(f => f.ReactivoId).Distinct().ToList(), LargoExtracto, ct);
        foreach (var f in filas) f.Extracto = extractos.GetValueOrDefault(f.ReactivoId);
        return filas;
    }

    public async Task<RevisionDetalle> ObtenerAsync(int revisionId, CancellationToken ct)
    {
        ExigirRevisor();
        await using var cn = await fabrica.AbrirAsync(ct);
        var d = await CargarPropiaAsync(cn, revisionId, ct);
        d.Reactivo = await reactivos.ObtenerAsync(d.ReactivoId, ct);     // el autor ya viene oculto (CreadoPorUsuarioId = 0)
        return new RevisionDetalle
        {
            RevisionParId = d.RevisionParId, EstatusRevisionParId = d.EstatusRevisionParId, Estatus = d.Estatus,
            FechaLimite = d.FechaLimite, Observaciones = d.Observaciones, Editable = d.EstatusRevisionParId == 1, Reactivo = d.Reactivo,
        };
    }

    public async Task<RevisionDetalle> ConcluirAsync(int revisionId, ConclusionRevision c, CancellationToken ct)
    {
        ExigirRevisor();
        var errores = new Dictionary<string, string[]>();
        var observaciones = string.IsNullOrWhiteSpace(c.Observaciones) ? null : c.Observaciones.Trim();
        if (c.Aprobada is null) errores["aprobada"] = ["Indique si aprueba el reactivo o lo devuelve."];
        if (c.Aprobada == false && observaciones is null) errores["observaciones"] = ["Para devolver el reactivo escriba las observaciones para el elaborador."];
        if (observaciones is { Length: > MaxObservaciones }) errores["observaciones"] = [$"Las observaciones admiten hasta {MaxObservaciones} caracteres."];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using (var cn = await fabrica.AbrirAsync(ct))
        {
            await CargarPropiaAsync(cn, revisionId, ct);
            await cn.ExecuteAsync(new CommandDefinition("dbo.usp_ConcluirRevisionPar",
                new { RevisionParId = revisionId, RevisorUsuarioId = usuario.Id, Aprobada = c.Aprobada!.Value, Observaciones = observaciones },
                commandType: CommandType.StoredProcedure, cancellationToken: ct));
        }
        return await ObtenerAsync(revisionId, ct);
    }

    // ---------- Elaborador (y ADMIN): observaciones recibidas ----------

    public async Task<List<RevisionDeReactivo>> DeReactivoAsync(int reactivoId, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var autor = await cn.ExecuteScalarAsync<int?>(new CommandDefinition(
            "SELECT CreadoPorUsuarioId FROM dbo.Reactivo WHERE ReactivoId = @reactivoId", new { reactivoId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El reactivo no existe.");
        var esAdmin = usuario.Rol == Roles.Admin;
        if (!esAdmin && autor != usuario.Id)
            throw new ProhibidoException("Solo el administrador general y el elaborador consultan las revisiones par del reactivo.");

        var filas = (await cn.QueryAsync<RevisionDeReactivo>(new CommandDefinition(
            @"SELECT rp.RevisionParId, rp.Ciclo, rp.EstatusRevisionParId, e.Nombre AS Estatus, rp.FechaAsignacion, rp.FechaConclusion,
                     rp.Observaciones, CONCAT(v.Nombre, ' ', v.ApellidoPaterno) AS Revisor
              FROM dbo.RevisionPar rp
              JOIN dbo.Usuario v ON v.UsuarioId = rp.RevisorUsuarioId
              JOIN dbo.CatEstatusRevisionPar e ON e.EstatusRevisionParId = rp.EstatusRevisionParId
              WHERE rp.ReactivoId = @reactivoId ORDER BY rp.FechaAsignacion DESC, rp.RevisionParId DESC",
            new { reactivoId }, cancellationToken: ct))).ToList();
        if (!esAdmin) filas.ForEach(f => f.Revisor = null);
        return filas;
    }

    // ---------- Apoyo ----------

    private sealed class RevisionFila
    {
        public int RevisionParId { get; set; }
        public int ReactivoId { get; set; }
        public int RevisorUsuarioId { get; set; }
        public byte EstatusRevisionParId { get; set; }
        public string Estatus { get; set; } = "";
        public DateTime? FechaLimite { get; set; }
        public string? Observaciones { get; set; }
        public ReactivoDetalle Reactivo { get; set; } = new();
    }

    private async Task<RevisionFila> CargarPropiaAsync(SqlConnection cn, int revisionId, CancellationToken ct)
    {
        var d = await cn.QuerySingleOrDefaultAsync<RevisionFila>(new CommandDefinition(
            @"SELECT rp.RevisionParId, rp.ReactivoId, rp.RevisorUsuarioId, rp.EstatusRevisionParId, e.Nombre AS Estatus,
                     rp.FechaLimite, rp.Observaciones
              FROM dbo.RevisionPar rp JOIN dbo.CatEstatusRevisionPar e ON e.EstatusRevisionParId = rp.EstatusRevisionParId
              WHERE rp.RevisionParId = @revisionId", new { revisionId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("La revisión par no existe.");
        if (d.RevisorUsuarioId != usuario.Id || d.EstatusRevisionParId == 4)
            throw new ProhibidoException("La revisión par no le pertenece.");
        return d;
    }

    private void ExigirAdmin()
    {
        if (usuario.Rol != Roles.Admin) throw new ProhibidoException("Su rol no permite esta operación.");
    }

    private void ExigirRevisor()
    {
        if (!Roles.EsRevisorPar(usuario.Rol)) throw new ProhibidoException("Esta función es del revisor par.");
    }
}
