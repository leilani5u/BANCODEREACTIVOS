using BancoReactivos.Api.Datos;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Reactivos;

/// <summary>
/// Acceso a datos de reactivos. Solo recibe y entrega contenido YA cifrado: la base de datos nunca ve
/// texto ni imágenes en claro (RN-15). Las reglas de negocio las aplican además los triggers y procedimientos.
/// </summary>
internal sealed class ReactivoRepositorio
{
    private const string ColumnasFila = @"r.ReactivoId, r.Clave, r.AreaId, a.Nombre AS Area, r.EstatusReactivoId, r.CicloActual,
        r.VecesUtilizado, r.CreadoPorUsuarioId, r.DescripcionCifrada, r.DescripcionHmac, r.ImagenCifrada, r.ImagenTipoMime,
        r.ImagenHmac, r.DekCifrada, r.LlaveCifradoId, r.RowVer";

    public Task<ReactivoFila?> ObtenerAsync(SqlConnection cn, int id, CancellationToken ct, SqlTransaction? tx = null) =>
        cn.QuerySingleOrDefaultAsync<ReactivoFila>(new CommandDefinition(
            $"SELECT {ColumnasFila} FROM bdr.Reactivo r JOIN bdr.CatArea a ON a.AreaId = r.AreaId WHERE r.ReactivoId = @id",
            new { id }, tx, cancellationToken: ct));

    public async Task<List<RespuestaFila>> RespuestasAsync(SqlConnection cn, int reactivoId, CancellationToken ct, SqlTransaction? tx = null) =>
        (await cn.QueryAsync<RespuestaFila>(new CommandDefinition(
            @"SELECT RespuestaId, ReactivoId, Orden, TextoCifrado, TextoHmac, ImagenCifrada, ImagenTipoMime, ImagenHmac,
                     DekCifrada, LlaveCifradoId, EsCorrecta
              FROM bdr.ReactivoRespuesta WHERE ReactivoId = @reactivoId ORDER BY Orden",
            new { reactivoId }, tx, cancellationToken: ct))).ToList();

    public Task<bool> AreaActivaAsync(SqlConnection cn, int areaId, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            "SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM bdr.CatArea WHERE AreaId = @areaId AND Activo = 1) THEN 1 ELSE 0 END AS bit)",
            new { areaId }, cancellationToken: ct));

    public Task<bool> JuezTieneAsignacionAsync(SqlConnection cn, int reactivoId, int juezId, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM bdr.ReactivoAsignacion a JOIN bdr.Reactivo r ON r.ReactivoId = a.ReactivoId
                                            WHERE a.ReactivoId = @reactivoId AND a.JuezUsuarioId = @juezId
                                              AND a.Ciclo = r.CicloActual AND a.EstatusAsignacionId <> 4)
                              THEN 1 ELSE 0 END AS bit)",
            new { reactivoId, juezId }, cancellationToken: ct));

    public async Task<List<(int Id, string Nombre)>> AreasAsync(SqlConnection cn, CancellationToken ct) =>
        (await cn.QueryAsync<(int, string)>(new CommandDefinition(
            "SELECT AreaId, Nombre FROM bdr.CatArea WHERE Activo = 1 ORDER BY Nombre", cancellationToken: ct))).ToList();

    /// <summary>Claves de los reactivos más recientes (de todo el banco, también inactivos), el más nuevo primero.</summary>
    public async Task<List<string>> ClavesRecientesAsync(SqlConnection cn, int cantidad, CancellationToken ct) =>
        (await cn.QueryAsync<string>(new CommandDefinition(
            "SELECT TOP (@cantidad) Clave FROM bdr.Reactivo ORDER BY ReactivoId DESC",
            new { cantidad }, cancellationToken: ct))).ToList();

    public Task<bool> ClaveExisteAsync(SqlConnection cn, string clave, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            "SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM bdr.Reactivo WHERE Clave = @clave) THEN 1 ELSE 0 END AS bit)",
            new { clave }, cancellationToken: ct));

    public async Task<int> InsertarAsync(SqlConnection cn, SqlTransaction tx, string clave, int areaId, int creadoPor,
        byte[] descripcion, byte[] descripcionHmac, byte[]? imagen, string? mime, byte[]? imagenHmac,
        byte[] dek, short llaveId, CancellationToken ct)
    {
        // SCOPE_IDENTITY en lugar de OUTPUT: la tabla tiene triggers.
        return await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"INSERT bdr.Reactivo (Clave, AreaId, DescripcionCifrada, DescripcionHmac, ImagenCifrada, ImagenTipoMime, ImagenHmac,
                                   DekCifrada, LlaveCifradoId, CreadoPorUsuarioId)
              VALUES (@clave, @areaId, @descripcion, @descripcionHmac, @imagen, @mime, @imagenHmac, @dek, @llaveId, @creadoPor);
              SELECT CAST(SCOPE_IDENTITY() AS int);",
            new { clave, areaId, creadoPor, descripcion, descripcionHmac, imagen, mime, imagenHmac, dek, llaveId },
            tx, cancellationToken: ct));
    }

    /// <returns>Filas afectadas: 0 si la versión (RowVer) ya cambió.</returns>
    public Task<int> ActualizarAsync(SqlConnection cn, SqlTransaction tx, int id, byte[] rowVer, string clave, int areaId,
        byte[] descripcion, byte[] descripcionHmac, byte[]? imagen, string? mime, byte[]? imagenHmac, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE bdr.Reactivo
              SET Clave = @clave, AreaId = @areaId, DescripcionCifrada = @descripcion, DescripcionHmac = @descripcionHmac,
                  ImagenCifrada = @imagen, ImagenTipoMime = @mime, ImagenHmac = @imagenHmac
              WHERE ReactivoId = @id AND RowVer = @rowVer",
            new { id, rowVer, clave, areaId, descripcion, descripcionHmac, imagen, mime, imagenHmac }, tx, cancellationToken: ct));

    public Task InsertarRespuestaAsync(SqlConnection cn, SqlTransaction tx, RespuestaFila r, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"INSERT bdr.ReactivoRespuesta (ReactivoId, Orden, TextoCifrado, TextoHmac, ImagenCifrada, ImagenTipoMime, ImagenHmac,
                                            DekCifrada, LlaveCifradoId, EsCorrecta)
              VALUES (@ReactivoId, @Orden, @TextoCifrado, @TextoHmac, @ImagenCifrada, @ImagenTipoMime, @ImagenHmac,
                      @DekCifrada, @LlaveCifradoId, @EsCorrecta)", r, tx, cancellationToken: ct));

    public Task ActualizarRespuestaAsync(SqlConnection cn, SqlTransaction tx, RespuestaFila r, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE bdr.ReactivoRespuesta
              SET TextoCifrado = @TextoCifrado, TextoHmac = @TextoHmac, ImagenCifrada = @ImagenCifrada,
                  ImagenTipoMime = @ImagenTipoMime, ImagenHmac = @ImagenHmac, EsCorrecta = @EsCorrecta
              WHERE RespuestaId = @RespuestaId", r, tx, cancellationToken: ct));

    public Task EliminarRespuestasDesdeAsync(SqlConnection cn, SqlTransaction tx, int reactivoId, int totalConservar, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            "DELETE bdr.ReactivoRespuesta WHERE ReactivoId = @reactivoId AND Orden > @totalConservar",
            new { reactivoId, totalConservar }, tx, cancellationToken: ct));

    /// <summary>Listado por metadatos (sin descifrar). <paramref name="creadorId"/> limita a los reactivos de un capturista.</summary>
    public async Task<(List<ReactivoResumen> Filas, int Total)> ListarAsync(SqlConnection cn, FiltroReactivos f, int? creadorId,
        int salto, int cantidad, CancellationToken ct)
    {
        const string desde = @"FROM bdr.vw_ReactivoResumen v JOIN bdr.Reactivo b ON b.ReactivoId = v.ReactivoId
            WHERE (@clave IS NULL OR v.Clave LIKE @clave ESCAPE '\')
              AND (@areaId IS NULL OR v.AreaId = @areaId)
              AND (@estatusId IS NULL OR v.EstatusReactivoId = @estatusId)
              AND (@usado IS NULL OR (@usado = 1 AND v.VecesUtilizado > 0) OR (@usado = 0 AND v.VecesUtilizado = 0))
              AND (@creadorId IS NULL OR b.CreadoPorUsuarioId = @creadorId)";
        var p = new
        {
            clave = string.IsNullOrWhiteSpace(f.Clave) ? null : Sql.EscaparLike(f.Clave.Trim()) + "%",
            areaId = f.AreaId, estatusId = f.EstatusId, usado = f.Usado, creadorId, salto, cantidad,
        };

        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {desde} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<ReactivoResumen>(new CommandDefinition(
            $@"SELECT v.ReactivoId, v.Clave, v.AreaId, v.Area, v.EstatusReactivoId AS EstatusId, v.Estatus, v.CicloActual,
                      v.VecesUtilizado, v.EnExamenVigente, v.PuntuacionPromedio, v.DificultadPromedio,
                      (SELECT COUNT(*) FROM bdr.ReactivoRespuesta x WHERE x.ReactivoId = b.ReactivoId) AS NumRespuestas,
                      (SELECT COUNT(*) FROM bdr.ReactivoRespuesta x WHERE x.ReactivoId = b.ReactivoId AND x.EsCorrecta = 1) AS NumCorrectas,
                      CAST(CASE WHEN b.ImagenTipoMime IS NULL THEN 0 ELSE 1 END AS bit) AS TieneImagen,
                      (SELECT CONCAT(u.Nombre, ' ', u.ApellidoPaterno) FROM bdr.Usuario u WHERE u.UsuarioId = b.CreadoPorUsuarioId) AS Registro,
                      b.FechaCreacion
               {desde} ORDER BY v.Clave OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)",
            p, cancellationToken: ct))).ToList();
        return (filas, total);
    }

    public async Task<List<DescripcionFila>> DescripcionesAsync(SqlConnection cn, IEnumerable<int> ids, CancellationToken ct) =>
        (await cn.QueryAsync<DescripcionFila>(new CommandDefinition(
            "SELECT ReactivoId, DescripcionCifrada, DekCifrada, LlaveCifradoId FROM bdr.Reactivo WHERE ReactivoId IN @ids",
            new { ids }, cancellationToken: ct))).ToList();

}
