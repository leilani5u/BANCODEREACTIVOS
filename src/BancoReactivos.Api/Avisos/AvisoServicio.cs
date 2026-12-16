using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using Dapper;

namespace BancoReactivos.Api.Avisos;

/// <summary>
/// Avisos dentro del sistema (solicitud del 14/12/2026). Los crea el trigger dbo.trg_RevisionPar_Avisos (script 027);
/// aquí solo se consultan y se marcan como leídos, y cada usuario ve únicamente los suyos.
/// </summary>
internal sealed class AvisoServicio(FabricaConexiones fabrica, IUsuarioActual usuario)
{
    private const int LimitePorOmision = 30, LimiteMaximo = 100;

    public async Task<MisAvisos> MiosAsync(int? limite, CancellationToken ct)
    {
        var cantidad = Math.Clamp(limite ?? LimitePorOmision, 1, LimiteMaximo);
        await using var cn = await fabrica.AbrirAsync(ct);
        var porTipo = (await cn.QueryAsync<NoLeidosPorTipo>(new CommandDefinition(
            @"SELECT Tipo, COUNT(*) AS Total FROM dbo.Aviso
              WHERE UsuarioId = @u AND FechaLectura IS NULL GROUP BY Tipo",
            new { u = usuario.Id }, cancellationToken: ct))).ToList();
        var items = (await cn.QueryAsync<Aviso>(new CommandDefinition(
            @"SELECT TOP (@cantidad) AvisoId, Tipo, ReactivoId, RevisionParId, Mensaje, FechaCreacion,
                     CAST(CASE WHEN FechaLectura IS NULL THEN 0 ELSE 1 END AS bit) AS Leido
              FROM dbo.Aviso WHERE UsuarioId = @u ORDER BY AvisoId DESC",
            new { u = usuario.Id, cantidad }, cancellationToken: ct))).ToList();
        PendientesRevision? pendientes = null;
        if (usuario.TieneRol(Roles.Admin))
        {
            pendientes = await cn.QuerySingleAsync<PendientesRevision>(new CommandDefinition(
                @"SELECT COUNT(*) AS PorRevisar,
                         ISNULL(SUM(CASE WHEN Motivo = 'NUEVO' THEN 1 ELSE 0 END), 0) AS Nuevos,
                         ISNULL(SUM(CASE WHEN Motivo = 'CORREGIDO' THEN 1 ELSE 0 END), 0) AS Corregidos,
                         ISNULL(SUM(CASE WHEN Motivo = 'EDITADO' THEN 1 ELSE 0 END), 0) AS Editados
                  FROM dbo.fn_ReactivosPorRevisar()", cancellationToken: ct));
        }
        return new MisAvisos { NoLeidos = porTipo.Sum(t => t.Total), PorTipo = porTipo, Items = items, Pendientes = pendientes };
    }

    public async Task MarcarLeidoAsync(int avisoId, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var propio = await cn.ExecuteScalarAsync<int?>(new CommandDefinition(
            "SELECT UsuarioId FROM dbo.Aviso WHERE AvisoId = @avisoId", new { avisoId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El aviso no existe.");
        if (propio != usuario.Id) throw new NoEncontradoException("El aviso no existe.");   // no se revela que es de otro
        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.Aviso SET FechaLectura = SYSDATETIME() WHERE AvisoId = @avisoId AND FechaLectura IS NULL",
            new { avisoId }, cancellationToken: ct));
    }

    public async Task MarcarTodosAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.Aviso SET FechaLectura = SYSDATETIME() WHERE UsuarioId = @u AND FechaLectura IS NULL",
            new { u = usuario.Id }, cancellationToken: ct));
    }
}
