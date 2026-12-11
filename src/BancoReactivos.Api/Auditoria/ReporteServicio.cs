using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using Dapper;

namespace BancoReactivos.Api.Auditoria;

/// <summary>Reportes de RF-23 para el ADMIN y el DISEÑADOR. Solo metadatos: no se descifra contenido.</summary>
internal sealed class ReporteServicio(FabricaConexiones fabrica, IUsuarioActual usuario)
{
    public Task<List<ReactivosPorEstatus>> PorEstatusAsync(CancellationToken ct) =>
        Consultar<ReactivosPorEstatus>("SELECT EstatusReactivoId, Estatus, Total FROM dbo.vw_Rep_ReactivosPorEstatus ORDER BY EstatusReactivoId", ct);

    public Task<List<ReactivosPorArea>> PorAreaAsync(CancellationToken ct) =>
        Consultar<ReactivosPorArea>(
            @"SELECT AreaId, Area, Total, Registrados, EnEvaluacion, Evaluados, Inactivos, Utilizados, Disponibles
              FROM dbo.vw_Rep_ReactivosPorArea ORDER BY Area", ct);

    public Task<List<AvanceJuez>> AvanceJuecesAsync(CancellationToken ct) =>
        Consultar<AvanceJuez>(
            @"SELECT v.JuezUsuarioId, v.Juez, v.Asignados, v.SinIniciar, v.EnProceso, v.Concluidos, v.Cancelados, v.Vencidos,
                     CONCAT_WS(' ', u.Nombre, u.ApellidoPaterno, u.ApellidoMaterno) AS NombreCompleto,
                     (SELECT MIN(a.FechaLimite) FROM dbo.ReactivoAsignacion a
                      WHERE a.JuezUsuarioId = v.JuezUsuarioId AND a.EstatusAsignacionId IN (1, 2)
                        AND a.FechaLimite < CAST(SYSDATETIME() AS date)) AS VencidoDesde,
                     (SELECT MIN(a.FechaLimite) FROM dbo.ReactivoAsignacion a
                      WHERE a.JuezUsuarioId = v.JuezUsuarioId AND a.EstatusAsignacionId IN (1, 2)
                        AND a.FechaLimite >= CAST(SYSDATETIME() AS date)) AS ProximoVencimiento
              FROM dbo.vw_Rep_AvanceJuez v
              JOIN dbo.Usuario u ON u.UsuarioId = v.JuezUsuarioId
              ORDER BY v.Juez", ct);

    public async Task<ResumenUso> UsoAsync(CancellationToken ct)
    {
        Exigir();
        await using var cn = await fabrica.AbrirAsync(ct);
        var r = await cn.QuerySingleAsync<ResumenUso>(new CommandDefinition(
            @"SELECT COUNT(*) AS Total,
                     ISNULL(SUM(CASE WHEN EstatusReactivoId = 3 THEN 1 ELSE 0 END), 0) AS Evaluados,
                     ISNULL(SUM(CASE WHEN EnExamenVigente = 1 THEN 1 ELSE 0 END), 0) AS Utilizados,
                     ISNULL(SUM(CASE WHEN EstatusReactivoId = 3 AND EnExamenVigente = 0 THEN 1 ELSE 0 END), 0) AS Disponibles
              FROM dbo.vw_ReactivoResumen", cancellationToken: ct));
        var base_ = r.Utilizados + r.Disponibles;
        r.PorcentajeUtilizado = base_ == 0 ? 0 : Math.Round(100m * r.Utilizados / base_, 2);
        return r;
    }

    private async Task<List<T>> Consultar<T>(string sql, CancellationToken ct)
    {
        Exigir();
        await using var cn = await fabrica.AbrirAsync(ct);
        return (await cn.QueryAsync<T>(new CommandDefinition(sql, cancellationToken: ct))).ToList();
    }

    private void Exigir()
    {
        if (usuario.Rol is not (Roles.Admin or Roles.Diseñador))
            throw new ProhibidoException("Su rol no permite consultar los reportes.");
    }
}
