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
    private const string ColumnasFila = @"r.ReactivoId, r.Clave, r.AreaId, a.Nombre AS Area, cf.Nombre AS CampoFormativo,
        r.GradoId, g.Nombre AS Grado, r.ContenidoId, c.Texto AS Contenido, r.PdaId, p.Texto AS Pda,
        p.Descriptor AS PdaDescriptor, r.EstatusReactivoId, r.CicloActual,
        r.VecesUtilizado, r.CreadoPorUsuarioId, r.DescripcionCifrada, r.DescripcionHmac, r.ArgumentacionCifrada,
        r.ArgumentacionHmac, r.GradoDificultadPropuestoId, r.ImagenCifrada, r.ImagenTipoMime,
        r.ImagenHmac, r.DekCifrada, r.LlaveCifradoId, r.RowVer";

    /// <summary>Los LEFT JOIN son necesarios: la clasificación es nula en los reactivos previos al script 019.</summary>
    private const string DesdeFila = @"FROM dbo.Reactivo r
        JOIN dbo.CatArea a ON a.AreaId = r.AreaId
        LEFT JOIN dbo.CatCampoFormativo cf ON cf.CampoFormativoId = a.CampoFormativoId
        LEFT JOIN dbo.CatGrado g ON g.GradoId = r.GradoId
        LEFT JOIN dbo.CatContenido c ON c.ContenidoId = r.ContenidoId
        LEFT JOIN dbo.CatPda p ON p.PdaId = r.PdaId";

    public Task<ReactivoFila?> ObtenerAsync(SqlConnection cn, int id, CancellationToken ct, SqlTransaction? tx = null) =>
        cn.QuerySingleOrDefaultAsync<ReactivoFila>(new CommandDefinition(
            $"SELECT {ColumnasFila} {DesdeFila} WHERE r.ReactivoId = @id",
            new { id }, tx, cancellationToken: ct));

    public async Task<List<RespuestaFila>> RespuestasAsync(SqlConnection cn, int reactivoId, CancellationToken ct, SqlTransaction? tx = null) =>
        (await cn.QueryAsync<RespuestaFila>(new CommandDefinition(
            @"SELECT RespuestaId, ReactivoId, Orden, TextoCifrado, TextoHmac, ImagenCifrada, ImagenTipoMime, ImagenHmac,
                     DekCifrada, LlaveCifradoId, EsCorrecta
              FROM dbo.ReactivoRespuesta WHERE ReactivoId = @reactivoId ORDER BY Orden",
            new { reactivoId }, tx, cancellationToken: ct))).ToList();

    public Task<bool> AreaActivaAsync(SqlConnection cn, int areaId, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            "SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.CatArea WHERE AreaId = @areaId AND Activo = 1) THEN 1 ELSE 0 END AS bit)",
            new { areaId }, cancellationToken: ct));

    /// <summary>Solo los grados vigentes: los retirados (script 018) se conservan por los dictámenes ya
    /// emitidos, no para proponerlos en un reactivo nuevo.</summary>
    public Task<bool> DificultadExisteAsync(SqlConnection cn, byte gradoId, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.CatGradoDificultad
                                            WHERE GradoDificultadId = @gradoId AND Activo = 1)
                              THEN 1 ELSE 0 END AS bit)",
            new { gradoId }, cancellationToken: ct));

    public Task<bool> JuezTieneAsignacionAsync(SqlConnection cn, int reactivoId, int juezId, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.ReactivoAsignacion a JOIN dbo.Reactivo r ON r.ReactivoId = a.ReactivoId
                                            WHERE a.ReactivoId = @reactivoId AND a.JuezUsuarioId = @juezId
                                              AND a.Ciclo = r.CicloActual AND a.EstatusAsignacionId <> 4)
                              THEN 1 ELSE 0 END AS bit)",
            new { reactivoId, juezId }, cancellationToken: ct));

    public async Task<List<(int Id, string Nombre)>> AreasAsync(SqlConnection cn, CancellationToken ct) =>
        (await cn.QueryAsync<(int, string)>(new CommandDefinition(
            "SELECT AreaId, Nombre FROM dbo.CatArea WHERE Activo = 1 ORDER BY Nombre", cancellationToken: ct))).ToList();

    /// <summary>Claves de los reactivos más recientes (de todo el banco, también inactivos), el más nuevo primero.</summary>
    public async Task<List<string>> ClavesRecientesAsync(SqlConnection cn, int cantidad, CancellationToken ct) =>
        (await cn.QueryAsync<string>(new CommandDefinition(
            "SELECT TOP (@cantidad) Clave FROM dbo.Reactivo ORDER BY ReactivoId DESC",
            new { cantidad }, cancellationToken: ct))).ToList();

    public Task<bool> ClaveExisteAsync(SqlConnection cn, string clave, CancellationToken ct) =>
        cn.ExecuteScalarAsync<bool>(new CommandDefinition(
            "SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.Reactivo WHERE Clave = @clave) THEN 1 ELSE 0 END AS bit)",
            new { clave }, cancellationToken: ct));

    public async Task<int> InsertarAsync(SqlConnection cn, SqlTransaction tx, string clave, int areaId, int creadoPor,
        Clasificacion clasificacion,
        byte[] descripcion, byte[] descripcionHmac, byte[]? argumentacion, byte[]? argumentacionHmac, byte? dificultadPropuesta,
        byte[]? imagen, string? mime, byte[]? imagenHmac, byte[] dek, short llaveId, int? origenId, CancellationToken ct)
    {
        // SCOPE_IDENTITY en lugar de OUTPUT: la tabla tiene triggers.
        return await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"INSERT dbo.Reactivo (Clave, AreaId, GradoId, ContenidoId, PdaId,
                                   DescripcionCifrada, DescripcionHmac, ArgumentacionCifrada, ArgumentacionHmac,
                                   GradoDificultadPropuestoId, ImagenCifrada, ImagenTipoMime, ImagenHmac,
                                   DekCifrada, LlaveCifradoId, CreadoPorUsuarioId, ReactivoOrigenId)
              VALUES (@clave, @areaId, @gradoId, @contenidoId, @pdaId,
                      @descripcion, @descripcionHmac, @argumentacion, @argumentacionHmac,
                      @dificultadPropuesta, @imagen, @mime, @imagenHmac, @dek, @llaveId, @creadoPor, @origenId);
              SELECT CAST(SCOPE_IDENTITY() AS int);",
            new { clave, areaId, creadoPor, clasificacion.GradoId, clasificacion.ContenidoId, clasificacion.PdaId,
                  descripcion, descripcionHmac, argumentacion, argumentacionHmac, dificultadPropuesta,
                  imagen, mime, imagenHmac, dek, llaveId, origenId },
            tx, cancellationToken: ct));
    }

    // ---------- Linaje (script 025) ----------

    /// <summary>Nombres de la clasificación y de la dificultad, para guardarlos en la versión tal como son hoy.</summary>
    public async Task<NombresClasificacion> NombresAsync(SqlConnection cn, int areaId, int? gradoId, int? contenidoId, int? pdaId,
        byte? dificultadId, CancellationToken ct, SqlTransaction? tx = null) =>
        await cn.QuerySingleAsync<NombresClasificacion>(new CommandDefinition(
            @"SELECT (SELECT Nombre FROM dbo.CatArea WHERE AreaId = @areaId) AS Area,
                     (SELECT Nombre FROM dbo.CatGrado WHERE GradoId = @gradoId) AS Grado,
                     (SELECT Texto FROM dbo.CatContenido WHERE ContenidoId = @contenidoId) AS Contenido,
                     (SELECT Texto FROM dbo.CatPda WHERE PdaId = @pdaId) AS Pda,
                     (SELECT CONCAT(COALESCE(Clave + ' · ', ''), Nombre) FROM dbo.CatGradoDificultad
                      WHERE GradoDificultadId = @dificultadId) AS Dificultad",
            new { areaId, gradoId, contenidoId, pdaId, dificultadId }, tx, cancellationToken: ct));

    public Task<VersionFila?> UltimaVersionAsync(SqlConnection cn, int reactivoId, CancellationToken ct, SqlTransaction? tx = null) =>
        cn.QuerySingleOrDefaultAsync<VersionFila>(new CommandDefinition(
            @"SELECT TOP (1) NumeroVersion, ContenidoCifrado, ContenidoHmac
              FROM dbo.ReactivoVersion WHERE ReactivoId = @reactivoId ORDER BY NumeroVersion DESC",
            new { reactivoId }, tx, cancellationToken: ct));

    /// <summary>
    /// Agrega la versión siguiente. El número y el ciclo se calculan en la misma instrucción, dentro de la transacción
    /// que ya bloqueó la fila del reactivo, así que dos guardados no pueden tomar el mismo número.
    /// </summary>
    public Task InsertarVersionAsync(SqlConnection cn, SqlTransaction tx, int reactivoId, string motivo, string? resumen,
        byte[] contenido, byte[] hmac, int usuarioId, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.ReactivoVersion (ReactivoId, NumeroVersion, Ciclo, Motivo, Resumen, ContenidoCifrado, ContenidoHmac, UsuarioId)
              SELECT r.ReactivoId,
                     ISNULL((SELECT MAX(v.NumeroVersion) FROM dbo.ReactivoVersion v WITH (UPDLOCK, HOLDLOCK)
                             WHERE v.ReactivoId = r.ReactivoId), 0) + 1,
                     r.CicloActual, @motivo, @resumen, @contenido, @hmac, @usuarioId
              FROM dbo.Reactivo r WHERE r.ReactivoId = @reactivoId",
            new { reactivoId, motivo, resumen, contenido, hmac, usuarioId }, tx, cancellationToken: ct));

    /// <returns>Filas afectadas: 0 si la versión (RowVer) ya cambió.</returns>
    public Task<int> ActualizarAsync(SqlConnection cn, SqlTransaction tx, int id, byte[] rowVer, string clave, int areaId,
        Clasificacion clasificacion,
        byte[] descripcion, byte[] descripcionHmac, byte[]? argumentacion, byte[]? argumentacionHmac, byte? dificultadPropuesta,
        byte[]? imagen, string? mime, byte[]? imagenHmac, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE dbo.Reactivo
              SET Clave = @clave, AreaId = @areaId, GradoId = @gradoId, ContenidoId = @contenidoId, PdaId = @pdaId,
                  DescripcionCifrada = @descripcion, DescripcionHmac = @descripcionHmac,
                  ArgumentacionCifrada = @argumentacion, ArgumentacionHmac = @argumentacionHmac,
                  GradoDificultadPropuestoId = @dificultadPropuesta,
                  ImagenCifrada = @imagen, ImagenTipoMime = @mime, ImagenHmac = @imagenHmac
              WHERE ReactivoId = @id AND RowVer = @rowVer",
            new { id, rowVer, clave, areaId, clasificacion.GradoId, clasificacion.ContenidoId, clasificacion.PdaId,
                  descripcion, descripcionHmac, argumentacion, argumentacionHmac, dificultadPropuesta,
                  imagen, mime, imagenHmac }, tx, cancellationToken: ct));

    // ---------- Catálogos académicos (script 019) ----------

    public async Task<List<GradoEscolar>> GradosAsync(SqlConnection cn, CancellationToken ct) =>
        (await cn.QueryAsync<GradoEscolar>(new CommandDefinition(
            "SELECT GradoId, Clave, Nombre, Nivel, Orden FROM dbo.CatGrado WHERE Activo = 1 ORDER BY Orden",
            cancellationToken: ct))).ToList();

    /// <summary>Contenidos vigentes de un grado y una disciplina. Los excluidos del cuadernillo no se ofrecen.</summary>
    public async Task<List<ElementoPlan>> ContenidosAsync(SqlConnection cn, int gradoId, int areaId, CancellationToken ct) =>
        (await cn.QueryAsync<ElementoPlan>(new CommandDefinition(
            @"SELECT ContenidoId AS Id, Clave, Texto, NULL AS Descriptor
              FROM dbo.CatContenido
              WHERE GradoId = @gradoId AND AreaId = @areaId AND Activo = 1 AND Excluido = 0
              ORDER BY Clave", new { gradoId, areaId }, cancellationToken: ct))).ToList();

    public async Task<List<ElementoPlan>> PdasAsync(SqlConnection cn, int contenidoId, CancellationToken ct) =>
        (await cn.QueryAsync<ElementoPlan>(new CommandDefinition(
            @"SELECT PdaId AS Id, Clave, Texto, Descriptor
              FROM dbo.CatPda
              WHERE ContenidoId = @contenidoId AND Activo = 1 AND Excluido = 0
              ORDER BY Clave", new { contenidoId }, cancellationToken: ct))).ToList();

    /// <summary>
    /// Comprueba de una sola vez que el grado existe, que el contenido pertenece a ese grado y a esa
    /// disciplina, y que el PDA pertenece a ese contenido. Sin esto la FK aceptaría combinaciones
    /// incoherentes (un contenido de 5.º de primaria en un reactivo de 2.º de secundaria).
    /// </summary>
    public Task<string?> ValidarClasificacionAsync(SqlConnection cn, int gradoId, int areaId, int contenidoId, int pdaId,
        CancellationToken ct) =>
        cn.ExecuteScalarAsync<string?>(new CommandDefinition(
            @"SELECT CASE
                  WHEN NOT EXISTS (SELECT 1 FROM dbo.CatGrado WHERE GradoId = @gradoId AND Activo = 1)
                      THEN 'gradoId'
                  WHEN NOT EXISTS (SELECT 1 FROM dbo.CatContenido
                                   WHERE ContenidoId = @contenidoId AND GradoId = @gradoId AND AreaId = @areaId
                                     AND Activo = 1 AND Excluido = 0)
                      THEN 'contenidoId'
                  WHEN NOT EXISTS (SELECT 1 FROM dbo.CatPda
                                   WHERE PdaId = @pdaId AND ContenidoId = @contenidoId AND Activo = 1 AND Excluido = 0)
                      THEN 'pdaId'
                  ELSE NULL END",
            new { gradoId, areaId, contenidoId, pdaId }, cancellationToken: ct));

    public Task InsertarRespuestaAsync(SqlConnection cn, SqlTransaction tx, RespuestaFila r, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.ReactivoRespuesta (ReactivoId, Orden, TextoCifrado, TextoHmac, ImagenCifrada, ImagenTipoMime, ImagenHmac,
                                            DekCifrada, LlaveCifradoId, EsCorrecta)
              VALUES (@ReactivoId, @Orden, @TextoCifrado, @TextoHmac, @ImagenCifrada, @ImagenTipoMime, @ImagenHmac,
                      @DekCifrada, @LlaveCifradoId, @EsCorrecta)", r, tx, cancellationToken: ct));

    public Task ActualizarRespuestaAsync(SqlConnection cn, SqlTransaction tx, RespuestaFila r, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE dbo.ReactivoRespuesta
              SET TextoCifrado = @TextoCifrado, TextoHmac = @TextoHmac, ImagenCifrada = @ImagenCifrada,
                  ImagenTipoMime = @ImagenTipoMime, ImagenHmac = @ImagenHmac, EsCorrecta = @EsCorrecta
              WHERE RespuestaId = @RespuestaId", r, tx, cancellationToken: ct));

    public Task EliminarRespuestasDesdeAsync(SqlConnection cn, SqlTransaction tx, int reactivoId, int totalConservar, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            "DELETE dbo.ReactivoRespuesta WHERE ReactivoId = @reactivoId AND Orden > @totalConservar",
            new { reactivoId, totalConservar }, tx, cancellationToken: ct));

    /// <summary>Listado por metadatos (sin descifrar). <paramref name="creadorId"/> limita a los reactivos de un capturista.</summary>
    public async Task<(List<ReactivoResumen> Filas, int Total)> ListarAsync(SqlConnection cn, FiltroReactivos f, int? creadorId,
        int salto, int cantidad, CancellationToken ct)
    {
        const string desde = @"FROM dbo.vw_ReactivoResumen v JOIN dbo.Reactivo b ON b.ReactivoId = v.ReactivoId
            WHERE (@clave IS NULL OR v.Clave LIKE @clave ESCAPE '\')
              AND (@areaId IS NULL OR v.AreaId = @areaId)
              AND (@estatusId IS NULL OR v.EstatusReactivoId = @estatusId)
              AND (@usado IS NULL OR (@usado = 1 AND v.VecesUtilizado > 0) OR (@usado = 0 AND v.VecesUtilizado = 0))
              AND (@creadorId IS NULL OR b.CreadoPorUsuarioId = @creadorId)
              AND (@porRevisar = 0 OR v.ReactivoId IN (SELECT ReactivoId FROM dbo.fn_ReactivosPorRevisar()))";
        var p = new
        {
            clave = string.IsNullOrWhiteSpace(f.Clave) ? null : Sql.EscaparLike(f.Clave.Trim()) + "%",
            areaId = f.AreaId, estatusId = f.EstatusId, usado = f.Usado, creadorId, salto, cantidad,
            porRevisar = f.PorRevisar == true,
        };

        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {desde} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<ReactivoResumen>(new CommandDefinition(
            $@"SELECT v.ReactivoId, v.Clave, v.AreaId, v.Area, v.EstatusReactivoId AS EstatusId, v.Estatus, v.CicloActual,
                      v.VecesUtilizado, v.EnExamenVigente, v.PuntuacionPromedio, v.DificultadPromedio,
                      (SELECT COUNT(*) FROM dbo.ReactivoRespuesta x WHERE x.ReactivoId = b.ReactivoId) AS NumRespuestas,
                      (SELECT COUNT(*) FROM dbo.ReactivoRespuesta x WHERE x.ReactivoId = b.ReactivoId AND x.EsCorrecta = 1) AS NumCorrectas,
                      CAST(CASE WHEN b.ImagenTipoMime IS NULL THEN 0 ELSE 1 END AS bit) AS TieneImagen,
                      (SELECT CONCAT(u.Nombre, ' ', u.ApellidoPaterno) FROM dbo.Usuario u WHERE u.UsuarioId = b.CreadoPorUsuarioId) AS Registro,
                      b.FechaCreacion,
                      (SELECT g.Nombre FROM dbo.CatGrado g WHERE g.GradoId = b.GradoId) AS Grado
               {desde} ORDER BY v.Clave OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)",
            p, cancellationToken: ct))).ToList();
        return (filas, total);
    }

    public async Task<List<DescripcionFila>> DescripcionesAsync(SqlConnection cn, IEnumerable<int> ids, CancellationToken ct) =>
        (await cn.QueryAsync<DescripcionFila>(new CommandDefinition(
            "SELECT ReactivoId, DescripcionCifrada, DekCifrada, LlaveCifradoId FROM dbo.Reactivo WHERE ReactivoId IN @ids",
            new { ids }, cancellationToken: ct))).ToList();

}
