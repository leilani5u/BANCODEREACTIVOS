using System.Data;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Examenes;

/// <summary>
/// Evaluaciones (exámenes) y selección de reactivos (RF-18 a RF-20, RF-25). Solo el DISEÑADOR crea, edita, cancela y
/// selecciona; el ADMIN únicamente consulta (RN-09). El contador de uso, la exclusión de reactivos utilizados y las
/// transiciones de estatus las aplican los triggers y procedimientos de la base de datos.
/// </summary>
internal sealed class ExamenServicio(FabricaConexiones fabrica, IUsuarioActual usuario, ReactivoServicio reactivos)
{
    private const int MaxClave = 30, MaxNombre = 150, MaxDescripcion = 500, MaxSeleccion = 200, LargoExtracto = 90;

    private const string SelectResumen = @"SELECT e.ExamenId, e.Clave, e.Nombre, e.Descripcion, e.FechaAplicacion,
            e.EstatusExamenId, ce.Nombre AS Estatus, e.EtapaExamenId, et.Nombre AS Etapa,
            (SELECT COUNT(*) FROM dbo.ExamenReactivo er WHERE er.ExamenId = e.ExamenId) AS NumReactivos,
            u.NombreUsuario AS CreadoPor, e.FechaCreacion, e.FechaCancelacion
        FROM dbo.Examen e
        JOIN dbo.CatEstatusExamen ce ON ce.EstatusExamenId = e.EstatusExamenId
        JOIN dbo.CatEtapaExamen et ON et.EtapaExamenId = e.EtapaExamenId
        JOIN dbo.Usuario u ON u.UsuarioId = e.CreadoPorUsuarioId";

    // ---------- Evaluaciones ----------

    public async Task<ExamenDetalle> CrearAsync(ExamenEntrada e, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        var errores = ValidarDatos(e.Nombre, e.Descripcion);
        if (string.IsNullOrWhiteSpace(e.Clave)) errores["clave"] = ["La clave es obligatoria."];
        else if (e.Clave.Trim().Length > MaxClave) errores["clave"] = [$"La clave admite hasta {MaxClave} caracteres."];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var p = new DynamicParameters();
        p.Add("Clave", e.Clave.Trim());
        p.Add("Nombre", e.Nombre.Trim());
        p.Add("Descripcion", e.Descripcion);
        p.Add("FechaAplicacion", Fecha(e.FechaAplicacion), DbType.Date);
        p.Add("UsuarioId", usuario.Id);
        p.Add("ExamenId", dbType: DbType.Int32, direction: ParameterDirection.Output);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_CrearExamen", p, commandType: CommandType.StoredProcedure, cancellationToken: ct));
        return await ObtenerAsync(p.Get<int>("ExamenId"), ct);
    }

    public async Task<ExamenDetalle> ObtenerAsync(int id, CancellationToken ct)
    {
        ExigirRol(Roles.Admin, Roles.Diseñador);
        await using var cn = await fabrica.AbrirAsync(ct);
        var examen = await cn.QuerySingleOrDefaultAsync<ExamenDetalle>(new CommandDefinition(
            $"{SelectResumen} WHERE e.ExamenId = @id", new { id }, cancellationToken: ct))
            ?? throw new NoEncontradoException("La evaluación no existe.");

        examen.Reactivos = (await cn.QueryAsync<ExamenReactivoItem>(new CommandDefinition(
            @"SELECT er.ReactivoId, v.Clave, v.Area, er.Orden, v.EstatusReactivoId, v.Estatus AS EstatusReactivo,
                     v.PuntuacionPromedio, v.DificultadPromedio,
                     er.FechaSeleccion, u.NombreUsuario AS SeleccionadoPor
              FROM dbo.ExamenReactivo er
              JOIN dbo.vw_ReactivoResumen v ON v.ReactivoId = er.ReactivoId
              JOIN dbo.Usuario u ON u.UsuarioId = er.SeleccionadoPorUsuarioId
              WHERE er.ExamenId = @id ORDER BY er.Orden, er.ExamenReactivoId", new { id }, cancellationToken: ct))).ToList();
        return examen;
    }

    public async Task<Pagina<ExamenResumen>> ListarAsync(FiltroExamenes f, CancellationToken ct)
    {
        ExigirRol(Roles.Admin, Roles.Diseñador);
        var (pagina, tamano) = Paginacion(f.Pagina, f.Tamano);
        const string filtro = @"WHERE (@clave IS NULL OR e.Clave LIKE @clave ESCAPE '\')
                                  AND (@estatusId IS NULL OR e.EstatusExamenId = @estatusId)";
        var p = new
        {
            clave = string.IsNullOrWhiteSpace(f.Clave) ? null : Sql.EscaparLike(f.Clave.Trim()) + "%",
            estatusId = f.EstatusId, salto = (pagina - 1) * tamano, cantidad = tamano,
        };

        await using var cn = await fabrica.AbrirAsync(ct);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            $"SELECT COUNT(*) FROM dbo.Examen e {filtro} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<ExamenResumen>(new CommandDefinition(
            $"{SelectResumen} {filtro} ORDER BY e.FechaCreacion DESC, e.ExamenId DESC OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)",
            p, cancellationToken: ct))).ToList();
        return new Pagina<ExamenResumen> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    public async Task<ExamenDetalle> ActualizarAsync(int id, ExamenActualizacion e, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        var errores = ValidarDatos(e.Nombre, e.Descripcion);
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var p = new DynamicParameters();
        p.Add("ExamenId", id);
        p.Add("UsuarioId", usuario.Id);
        p.Add("Nombre", e.Nombre.Trim());
        p.Add("Descripcion", e.Descripcion);
        p.Add("FechaAplicacion", Fecha(e.FechaAplicacion), DbType.Date);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_ActualizarExamen", p, commandType: CommandType.StoredProcedure, cancellationToken: ct));
        return await ObtenerAsync(id, ct);
    }

    public async Task<ExamenDetalle> CambiarEstatusAsync(int id, CambioEstatusExamen c, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_CambiarEstatusExamen",
            new { ExamenId = id, UsuarioId = usuario.Id, EstatusId = c.EstatusId },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
        return await ObtenerAsync(id, ct);
    }

    /// <summary>
    /// El ADMIN avanza la evaluación una etapa: Ensamble 0 → Pilotaje → Jueceo → Ensamble 1. Las reglas (reactivos
    /// Revisados, paso a Piloteado, salida de los No validados) las aplica usp_AvanzarEtapaExamen.
    /// </summary>
    public async Task<ExamenDetalle> AvanzarEtapaAsync(int id, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        await using (var cn = await fabrica.AbrirAsync(ct))
            await cn.ExecuteAsync(new CommandDefinition("dbo.usp_AvanzarEtapaExamen",
                new { ExamenId = id, AdminUsuarioId = usuario.Id }, commandType: CommandType.StoredProcedure, cancellationToken: ct));
        return await ObtenerAsync(id, ct);
    }

    public async Task CancelarAsync(int id, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_CancelarExamen",
            new { ExamenId = id, UsuarioId = usuario.Id }, commandType: CommandType.StoredProcedure, cancellationToken: ct));
    }

    // ---------- Selección de reactivos (CU-05) ----------

    /// <summary>Agrega reactivos a la evaluación. Cada reactivo se procesa por separado y se informa su resultado.</summary>
    public async Task<ResumenSeleccion> SeleccionarAsync(int examenId, SeleccionReactivos s, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        var ids = s.ReactivoIds.Distinct().ToList();
        if (ids.Count == 0) throw new ValidacionException("reactivoIds", "Seleccione al menos un reactivo.");
        if (ids.Count > MaxSeleccion) throw new ValidacionException("reactivoIds", $"Se admiten hasta {MaxSeleccion} reactivos por operación.");

        await using var cn = await fabrica.AbrirAsync(ct);
        var examen = await cn.QuerySingleOrDefaultAsync<(byte Estatus, byte Etapa)>(new CommandDefinition(
            "SELECT EstatusExamenId, EtapaExamenId FROM dbo.Examen WHERE ExamenId = @examenId", new { examenId }, cancellationToken: ct));
        if (examen.Estatus == 0) throw new NoEncontradoException("La evaluación no existe.");
        if (examen.Estatus is not (1 or 2) || examen.Etapa is not (0 or 3))
            throw new ConflictoException("La evaluación solo admite cambios de reactivos en Ensamble 0 o Ensamble 1.");

        var resumen = new ResumenSeleccion();
        foreach (var reactivoId in ids)
        {
            var r = new ResultadoSeleccion { ReactivoId = reactivoId };
            try
            {
                await cn.ExecuteAsync(new CommandDefinition("dbo.usp_AgregarReactivoExamen",
                    new { ExamenId = examenId, ReactivoId = reactivoId, UsuarioId = usuario.Id },
                    commandType: CommandType.StoredProcedure, cancellationToken: ct));
                r.Exito = true;
                resumen.Exitosos++;
            }
            catch (SqlException ex) when (ex.Number is >= 50000 and < 51000)
            {
                r.Error = ex.Message;     // p. ej. ya utilizado en otra evaluación (50033) o no Evaluado (50031)
                resumen.Fallidos++;
            }
            catch (SqlException ex) when (ex.Number is 2627 or 2601)
            {
                r.Error = "El reactivo ya forma parte de esta evaluación.";
                resumen.Fallidos++;
            }
            resumen.Resultados.Add(r);
        }
        return resumen;
    }

    public async Task QuitarAsync(int examenId, int reactivoId, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_QuitarReactivoExamen",
            new { ExamenId = examenId, ReactivoId = reactivoId, UsuarioId = usuario.Id },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
    }

    public async Task<ExamenDetalle> OrdenarAsync(int examenId, OrdenReactivos o, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        await using var cn = await fabrica.AbrirAsync(ct);

        var actuales = (await cn.QueryAsync<int>(new CommandDefinition(
            "SELECT ReactivoId FROM dbo.ExamenReactivo WHERE ExamenId = @examenId", new { examenId }, cancellationToken: ct))).ToHashSet();
        if (o.ReactivoIds.Distinct().Count() != o.ReactivoIds.Count || !actuales.SetEquals(o.ReactivoIds))
            throw new ValidacionException("reactivoIds", "Debe incluir exactamente los reactivos de la evaluación, sin repetir.");

        var tabla = new DataTable();
        tabla.Columns.Add("ReactivoId", typeof(int));
        tabla.Columns.Add("Orden", typeof(short));
        for (var i = 0; i < o.ReactivoIds.Count; i++) tabla.Rows.Add(o.ReactivoIds[i], (short)(i + 1));

        var p = new DynamicParameters();
        p.Add("ExamenId", examenId);
        p.Add("UsuarioId", usuario.Id);
        p.Add("Orden", tabla.AsTableValuedParameter("dbo.tt_OrdenReactivo"));
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_ReordenarReactivosExamen", p,
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
        return await ObtenerAsync(examenId, ct);
    }

    // ---------- Pantallas de consulta ----------

    /// <summary>
    /// Pantalla de selección (RF-18): reactivos que no están en una evaluación vigente. Para una evaluación en Ensamble 0
    /// se ofrecen los Revisados; en Ensamble 1 (o sin evaluación), los Validados.
    /// </summary>
    public async Task<Pagina<ReactivoDisponible>> DisponiblesAsync(FiltroDisponibles f, CancellationToken ct)
    {
        ExigirRol(Roles.Diseñador);
        var (pagina, tamano) = Paginacion(f.Pagina, f.Tamano);
        var columna = f.OrdenarPor?.Trim().ToLowerInvariant() switch
        {
            null or "" or "clave" => "v.Clave",
            "dificultad" => "v.DificultadPromedio",
            "usos" => "v.VecesUtilizado",
            _ => throw new ValidacionException("ordenarPor", "Use clave, dificultad o usos."),
        };
        var sentido = f.Descendente == true ? "DESC" : "ASC";   // columna y sentido salen de una lista cerrada

        await using var cn = await fabrica.AbrirAsync(ct);
        byte estatusReactivo = 3;                                   // Validado
        if (f.ExamenId is { } examenId)
        {
            var etapa = await cn.ExecuteScalarAsync<byte?>(new CommandDefinition(
                "SELECT EtapaExamenId FROM dbo.Examen WHERE ExamenId = @examenId", new { examenId }, cancellationToken: ct))
                ?? throw new NoEncontradoException("La evaluación no existe.");
            if (etapa == 0) estatusReactivo = 5;                     // Revisado
            else if (etapa != 3)
                return new Pagina<ReactivoDisponible> { Items = [], Total = 0, NumeroPagina = pagina, Tamano = tamano };
        }

        const string desde = @"FROM dbo.vw_ReactivosDisponibles v
            WHERE v.EstatusReactivoId = @estatusReactivo
              AND (@clave IS NULL OR v.Clave LIKE @clave ESCAPE '\')
              AND (@areaId IS NULL OR v.AreaId = @areaId)
              AND (@dificultadMin IS NULL OR v.DificultadPromedio >= @dificultadMin)
              AND (@dificultadMax IS NULL OR v.DificultadPromedio <= @dificultadMax)";
        var p = new
        {
            clave = string.IsNullOrWhiteSpace(f.Clave) ? null : Sql.EscaparLike(f.Clave.Trim()) + "%",
            areaId = f.AreaId, estatusReactivo,
            dificultadMin = f.DificultadMin, dificultadMax = f.DificultadMax,
            salto = (pagina - 1) * tamano, cantidad = tamano,
        };

        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {desde} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<ReactivoDisponible>(new CommandDefinition(
            $@"SELECT v.ReactivoId, v.Clave, v.AreaId, v.Area, v.VecesUtilizado, v.CicloActual, v.JuecesConcluidos,
                      v.PuntuacionPromedio, v.DificultadPromedio
               {desde} ORDER BY {columna} {sentido}, v.ReactivoId
               OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)", p, cancellationToken: ct))).ToList();

        // Vista previa: solo Revisados o Validados (los que el Diseñador puede consultar, matriz 4.3) y solo los de esta página.
        var extractos = await reactivos.ExtractosAsync(filas.Select(r => r.ReactivoId).ToList(), LargoExtracto, ct);
        foreach (var r in filas) r.Extracto = extractos.GetValueOrDefault(r.ReactivoId);
        return new Pagina<ReactivoDisponible> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    /// <summary>Reactivos utilizados y la evaluación vigente en que se usaron.</summary>
    public async Task<Pagina<ReactivoUtilizado>> UtilizadosAsync(FiltroUtilizados f, CancellationToken ct)
    {
        ExigirRol(Roles.Admin, Roles.Diseñador);
        var (pagina, tamano) = Paginacion(f.Pagina, f.Tamano);
        const string desde = @"FROM dbo.vw_ReactivosUtilizados v
            WHERE (@examenId IS NULL OR v.ExamenId = @examenId)
              AND (@clave IS NULL OR v.ReactivoClave LIKE @clave ESCAPE '\')";
        var p = new
        {
            examenId = f.ExamenId,
            clave = string.IsNullOrWhiteSpace(f.Clave) ? null : Sql.EscaparLike(f.Clave.Trim()) + "%",
            salto = (pagina - 1) * tamano, cantidad = tamano,
        };

        await using var cn = await fabrica.AbrirAsync(ct);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {desde} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<ReactivoUtilizado>(new CommandDefinition(
            $@"SELECT v.ReactivoId, v.ReactivoClave, v.ExamenId, v.ExamenClave, v.ExamenNombre, v.EstatusExamen, v.Orden,
                      v.FechaSeleccion, v.SeleccionadoPor
               {desde} ORDER BY v.ExamenClave, v.Orden, v.ReactivoClave
               OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)", p, cancellationToken: ct))).ToList();
        return new Pagina<ReactivoUtilizado> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    // ---------- Apoyo ----------

    private static Dictionary<string, string[]> ValidarDatos(string? nombre, string? descripcion)
    {
        var errores = new Dictionary<string, string[]>();
        if (string.IsNullOrWhiteSpace(nombre)) errores["nombre"] = ["El nombre es obligatorio."];
        else if (nombre.Trim().Length > MaxNombre) errores["nombre"] = [$"El nombre admite hasta {MaxNombre} caracteres."];
        if (descripcion is { Length: > MaxDescripcion }) errores["descripcion"] = [$"La descripción admite hasta {MaxDescripcion} caracteres."];
        return errores;
    }

    private static (int Pagina, int Tamano) Paginacion(int? pagina, int? tamano) =>
        (Math.Max(1, pagina ?? 1), Math.Clamp(tamano ?? 20, 1, 100));

    private static DateTime? Fecha(DateOnly? f) => f?.ToDateTime(TimeOnly.MinValue);

    private void ExigirRol(params string[] roles)
    {
        if (!roles.Contains(usuario.Rol)) throw new ProhibidoException("Su rol no permite esta operación.");
    }
}
