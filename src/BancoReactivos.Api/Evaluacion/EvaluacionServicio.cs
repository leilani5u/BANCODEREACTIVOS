using System.Data;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Evaluacion;

/// <summary>
/// Flujo de evaluación (RF-10 a RF-17): el ADMIN envía reactivos a jueces y da seguimiento; el juez consulta
/// sus reactivos, modifica descripción e imagen, captura su evaluación y la concluye; ADMIN y DISEÑADOR consultan
/// los resultados. Las reglas de estatus (RN-03 a RN-08) las aplican los procedimientos y triggers de la base de datos.
/// </summary>
internal sealed class EvaluacionServicio(
    FabricaConexiones fabrica,
    ReactivoServicio reactivos,
    IUsuarioActual usuario)
{
    private const int MaxReactivosPorEnvio = 200, MaxJuecesPorEnvio = 50, MaxObservacion = 2000, MaxIndicaciones = 500, LargoExtracto = 90;

    private sealed class AsignacionFila
    {
        public int AsignacionId { get; set; }
        public int ReactivoId { get; set; }
        public int JuezUsuarioId { get; set; }
        public byte EstatusAsignacionId { get; set; }
        public string Estatus { get; set; } = "";
        public DateTime? FechaLimite { get; set; }
        public string? Indicaciones { get; set; }
        public byte? GradoDificultadId { get; set; }
        public decimal? Puntuacion { get; set; }
        public string? Observacion { get; set; }
        public DateTime? UltimoGuardado { get; set; }
        public int OtrosJueces { get; set; }
    }

    // ---------- ADMIN: envío a jueces y seguimiento ----------

    public async Task<ResumenAsignaciones> AsignarAsync(AsignacionSolicitud s, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        var reactivoIds = s.ReactivoIds.Distinct().ToList();
        var juezIds = s.JuezIds.Distinct().ToList();

        var errores = new Dictionary<string, string[]>();
        if (reactivoIds.Count == 0) errores["reactivoIds"] = ["Seleccione al menos un reactivo."];
        if (reactivoIds.Count > MaxReactivosPorEnvio) errores["reactivoIds"] = [$"Se admiten hasta {MaxReactivosPorEnvio} reactivos por envío."];
        if (juezIds.Count == 0) errores["juezIds"] = ["Seleccione al menos un juez."];
        if (juezIds.Count > MaxJuecesPorEnvio) errores["juezIds"] = [$"Se admiten hasta {MaxJuecesPorEnvio} jueces por envío."];
        if (s.FechaLimite is { } f && f < DateOnly.FromDateTime(DateTime.Today)) errores["fechaLimite"] = ["La fecha límite no puede ser anterior a hoy."];
        var indicaciones = string.IsNullOrWhiteSpace(s.Indicaciones) ? null : s.Indicaciones.Trim();
        if (indicaciones?.Length > MaxIndicaciones) errores["indicaciones"] = [$"Las indicaciones admiten hasta {MaxIndicaciones} caracteres."];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var resumen = new ResumenAsignaciones();
        foreach (var reactivoId in reactivoIds)
            foreach (var juezId in juezIds)
            {
                var r = new ResultadoAsignacion { ReactivoId = reactivoId, JuezId = juezId };
                try
                {
                    var p = new DynamicParameters();
                    p.Add("ReactivoId", reactivoId);
                    p.Add("JuezUsuarioId", juezId);
                    p.Add("AdminUsuarioId", usuario.Id);
                    p.Add("FechaLimite", s.FechaLimite?.ToDateTime(TimeOnly.MinValue), DbType.Date);
                    p.Add("Indicaciones", indicaciones);
                    await cn.ExecuteAsync(new CommandDefinition("dbo.usp_AsignarReactivo", p,
                        commandType: CommandType.StoredProcedure, cancellationToken: ct));
                    r.Exito = true;
                    resumen.Exitosas++;
                }
                catch (SqlException ex) when (ex.Number is >= 50000 and < 51000)
                {
                    r.Error = ex.Message;     // regla de negocio: se informa por par y se continúa con los demás
                    resumen.Fallidas++;
                }
                resumen.Resultados.Add(r);
            }
        return resumen;
    }

    public async Task<Pagina<AsignacionResumen>> ListarAsignacionesAsync(FiltroAsignaciones f, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        var pagina = Math.Max(1, f.Pagina ?? 1);
        var tamano = Math.Clamp(f.Tamano ?? 20, 1, 100);
        const string desde = @"FROM dbo.vw_EvaluacionPorJuez v
            WHERE (@reactivoId IS NULL OR v.ReactivoId = @reactivoId)
              AND (@juezId IS NULL OR v.JuezUsuarioId = @juezId)
              AND (@estatusId IS NULL OR v.EstatusAsignacionId = @estatusId)
              AND (@vencidas IS NULL OR @vencidas = 0
                   OR (v.EstatusAsignacionId IN (1, 2) AND v.FechaLimite < CAST(SYSDATETIME() AS date)))";
        var p = new { reactivoId = f.ReactivoId, juezId = f.JuezId, estatusId = f.EstatusId, vencidas = f.Vencidas,
                      salto = (pagina - 1) * tamano, cantidad = tamano };

        await using var cn = await fabrica.AbrirAsync(ct);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition($"SELECT COUNT(*) {desde} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<AsignacionResumen>(new CommandDefinition(
            $@"SELECT v.AsignacionId, v.ReactivoId, v.Clave, v.Ciclo, v.JuezUsuarioId, v.Juez, v.EstatusAsignacionId,
                      v.EstatusAsignacion, v.DificultadValor, v.Dificultad, v.Puntuacion, v.FechaAsignacion, v.FechaLimite,
                      v.FechaConclusion,
                      CAST(CASE WHEN v.EstatusAsignacionId IN (1, 2) AND v.FechaLimite < CAST(SYSDATETIME() AS date)
                                THEN 1 ELSE 0 END AS bit) AS Vencida
               {desde} ORDER BY v.FechaAsignacion DESC, v.AsignacionId DESC
               OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)", p, cancellationToken: ct))).ToList();
        return new Pagina<AsignacionResumen> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    /// <summary>
    /// Jueces que ya tienen asignado cada reactivo en su ciclo vigente (cualquier asignación no cancelada). Lo usa la
    /// pantalla de envío para no ofrecer un par que la regla RN-04 rechazaría.
    /// </summary>
    public async Task<List<AsignacionVigente>> VigentesAsync(IReadOnlyCollection<int> reactivoIds, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        if (reactivoIds.Count == 0) return [];
        if (reactivoIds.Count > MaxReactivosPorEnvio)
            throw new ValidacionException("reactivoIds", $"Se admiten hasta {MaxReactivosPorEnvio} reactivos por consulta.");

        await using var cn = await fabrica.AbrirAsync(ct);
        return (await cn.QueryAsync<AsignacionVigente>(new CommandDefinition(
            @"SELECT a.ReactivoId, a.JuezUsuarioId AS JuezId
              FROM dbo.ReactivoAsignacion a
              JOIN dbo.Reactivo r ON r.ReactivoId = a.ReactivoId AND a.Ciclo = r.CicloActual
              WHERE a.EstatusAsignacionId <> 4 AND a.ReactivoId IN @reactivoIds",
            new { reactivoIds }, cancellationToken: ct))).ToList();
    }

    public async Task CancelarAsignacionAsync(int asignacionId, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_CancelarAsignacion",
            new { AsignacionId = asignacionId, AdminUsuarioId = usuario.Id },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
    }

    /// <summary>
    /// Pasa una asignación pendiente a otro juez (EDT 4.2, Seguimiento). Se asigna primero al juez nuevo y después se cancela
    /// la original, todo en una transacción: si algo falla no se pierde la asignación y el reactivo nunca queda sin
    /// pendientes a mitad de camino (lo que lo habría pasado a Evaluado o Registrado).
    /// </summary>
    public async Task ReasignarAsync(int asignacionId, ReasignacionSolicitud s, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        if (s.FechaLimite is { } f && f < DateOnly.FromDateTime(DateTime.Today))
            throw new ValidacionException("fechaLimite", "La fecha límite no puede ser anterior a hoy.");

        await using var cn = await fabrica.AbrirAsync(ct);
        var origen = await cn.QuerySingleOrDefaultAsync<AsignacionFila>(new CommandDefinition(
            @"SELECT AsignacionId, ReactivoId, JuezUsuarioId, EstatusAsignacionId, FechaLimite, Indicaciones
              FROM dbo.ReactivoAsignacion WHERE AsignacionId = @asignacionId", new { asignacionId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("La asignación no existe.");
        if (origen.EstatusAsignacionId is not (1 or 2))
            throw new ConflictoException("Solo se reasignan asignaciones pendientes.");
        if (origen.JuezUsuarioId == s.JuezId)
            throw new ValidacionException("juezId", "Elija un juez distinto al actual.");

        await using var tx = (SqlTransaction)await cn.BeginTransactionAsync(ct);
        var p = new DynamicParameters();
        p.Add("ReactivoId", origen.ReactivoId);
        p.Add("JuezUsuarioId", s.JuezId);
        p.Add("AdminUsuarioId", usuario.Id);
        p.Add("FechaLimite", (s.FechaLimite is { } nueva ? nueva.ToDateTime(TimeOnly.MinValue) : origen.FechaLimite), DbType.Date);
        p.Add("Indicaciones", origen.Indicaciones);     // el juez nuevo recibe las mismas indicaciones
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_AsignarReactivo", p, tx,
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_CancelarAsignacion",
            new { AsignacionId = asignacionId, AdminUsuarioId = usuario.Id }, tx,
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
        await tx.CommitAsync(ct);
    }

    // ---------- JUEZ: bandeja y evaluación ----------

    public async Task<List<MiReactivo>> MisReactivosAsync(string? estado, CancellationToken ct)
    {
        ExigirRol(Roles.Juez);
        byte? estatus = estado?.Trim().ToLowerInvariant() switch
        {
            null or "" => null,
            "pendientes" => 1,
            "enproceso" => 2,
            "concluidos" => 3,
            _ => throw new ValidacionException("estado", "Use pendientes, enProceso o concluidos."),
        };

        await using var cn = await fabrica.AbrirAsync(ct);
        var filas = (await cn.QueryAsync<MiReactivo>(new CommandDefinition(
            @"SELECT a.AsignacionId, a.ReactivoId, r.Clave, ar.Nombre AS Area, a.EstatusAsignacionId,
                     ea.Nombre AS EstatusAsignacion, a.FechaAsignacion, a.FechaLimite,
                     CAST(CASE WHEN a.EstatusAsignacionId IN (1, 2) AND a.FechaLimite < CAST(SYSDATETIME() AS date)
                               THEN 1 ELSE 0 END AS bit) AS Vencida,
                     e.GradoDificultadId, e.Puntuacion
              FROM dbo.ReactivoAsignacion a
              JOIN dbo.Reactivo r ON r.ReactivoId = a.ReactivoId
              JOIN dbo.CatArea ar ON ar.AreaId = r.AreaId
              JOIN dbo.CatEstatusAsignacion ea ON ea.EstatusAsignacionId = a.EstatusAsignacionId
              LEFT JOIN dbo.ReactivoEvaluacion e ON e.AsignacionId = a.AsignacionId
              WHERE a.JuezUsuarioId = @juez AND a.Ciclo = r.CicloActual AND a.EstatusAsignacionId <> 4
                AND (@estatus IS NULL OR a.EstatusAsignacionId = @estatus)
              ORDER BY CASE WHEN a.EstatusAsignacionId = 3 THEN 1 ELSE 0 END,
                       CASE WHEN a.FechaLimite IS NULL THEN 1 ELSE 0 END, a.FechaLimite, a.AsignacionId",
            new { juez = usuario.Id, estatus }, cancellationToken: ct))).ToList();

        // Solo se descifran reactivos asignados a este juez (la consulta ya filtró por JuezUsuarioId).
        var extractos = await reactivos.ExtractosAsync(filas.Select(f => f.ReactivoId).Distinct().ToList(), LargoExtracto, ct);
        foreach (var f in filas) f.Extracto = extractos.GetValueOrDefault(f.ReactivoId);
        return filas;
    }

    public async Task<EvaluacionJuezDetalle> ObtenerEvaluacionAsync(int asignacionId, CancellationToken ct)
    {
        ExigirRol(Roles.Juez);
        await using var cn = await fabrica.AbrirAsync(ct);
        var a = await CargarPropiaAsync(cn, asignacionId, ct);
        var reactivo = await reactivos.ObtenerAsync(a.ReactivoId, ct);   // descifra solo este reactivo, para este juez

        return new EvaluacionJuezDetalle
        {
            AsignacionId = a.AsignacionId, EstatusAsignacionId = a.EstatusAsignacionId, EstatusAsignacion = a.Estatus,
            FechaLimite = a.FechaLimite, Indicaciones = a.Indicaciones, Editable = a.EstatusAsignacionId is 1 or 2,
            OtrosJueces = a.OtrosJueces,
            Evaluacion = new DatosEvaluacion
            {
                GradoDificultadId = a.GradoDificultadId, Puntuacion = a.Puntuacion, Observacion = a.Observacion, UltimoGuardado = a.UltimoGuardado,
            },
            Reactivo = reactivo,
        };
    }

    /// <summary>Guarda avances sin concluir (RF-14).</summary>
    public async Task<EvaluacionJuezDetalle> GuardarAsync(int asignacionId, EvaluacionJuezEntrada e, CancellationToken ct)
    {
        await EjecutarAsync(asignacionId, e, concluir: false, ct);
        return await ObtenerEvaluacionAsync(asignacionId, ct);
    }

    /// <summary>Concluye y envía como evaluada (RF-15); opcionalmente guarda lo capturado en la misma operación.</summary>
    public async Task<EvaluacionJuezDetalle> ConcluirAsync(int asignacionId, EvaluacionJuezEntrada? e, CancellationToken ct)
    {
        await EjecutarAsync(asignacionId, e ?? new EvaluacionJuezEntrada(), concluir: true, ct);
        return await ObtenerEvaluacionAsync(asignacionId, ct);
    }

    /// <summary>
    /// El juez edita todo el instrumento (también las respuestas) mientras su asignación está pendiente. La edición y el
    /// paso de la asignación a "En evaluación" se guardan en una sola transacción.
    /// </summary>
    public async Task<EvaluacionJuezDetalle> EditarReactivoAsync(int asignacionId, ReactivoEntrada e, CancellationToken ct)
    {
        ExigirRol(Roles.Juez);
        int reactivoId;
        await using (var cn = await fabrica.AbrirAsync(ct))
        {
            var a = await CargarPropiaAsync(cn, asignacionId, ct);
            if (a.EstatusAsignacionId is not (1 or 2))
                throw new ConflictoException("La evaluación ya fue concluida o cancelada y no puede modificarse.");
            reactivoId = a.ReactivoId;
        }
        await reactivos.EditarComoJuezAsync(reactivoId, e, (cn, tx) =>
            cn.ExecuteAsync(new CommandDefinition("dbo.usp_GuardarEvaluacion",
                new { AsignacionId = asignacionId, JuezUsuarioId = usuario.Id },
                tx, commandType: CommandType.StoredProcedure, cancellationToken: ct)), ct);
        return await ObtenerEvaluacionAsync(asignacionId, ct);
    }

    // ---------- ADMIN: dictamen después del jueceo ----------

    /// <summary>Validado o No validado (decisión del área del 11/12/2026: lo decide el ADMIN, no los jueces).</summary>
    public async Task DictaminarAsync(int reactivoId, DictamenSolicitud d, CancellationToken ct)
    {
        ExigirRol(Roles.Admin);
        if (d.Validado is null) throw new ValidacionException("validado", "Indique si el reactivo queda Validado o No validado.");
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_DictaminarReactivo",
            new { ReactivoId = reactivoId, Validado = d.Validado.Value, AdminUsuarioId = usuario.Id },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));
    }

    // ---------- ADMIN y DISEÑADOR: resultados ----------

    public async Task<ResultadoReactivo> ResultadosAsync(int reactivoId, CancellationToken ct)
    {
        ExigirRol(Roles.Admin, Roles.Diseñador);
        await using var cn = await fabrica.AbrirAsync(ct);

        var r = await cn.QuerySingleOrDefaultAsync<ResultadoReactivo>(new CommandDefinition(
            @"SELECT ReactivoId, Clave, EstatusReactivoId AS EstatusId, Estatus, CicloActual, JuecesConcluidos,
                     PuntuacionPromedio, DificultadPromedio
              FROM dbo.vw_ReactivoResumen WHERE ReactivoId = @reactivoId", new { reactivoId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El reactivo no existe.");

        // El Diseñador solo consulta los resultados de reactivos Validados (matriz de permisos 4.3).
        if (usuario.Rol == Roles.Diseñador && r.EstatusId != 3)
            throw new ProhibidoException("Solo puede consultar los resultados de reactivos Validados.");

        r.Jueces = (await cn.QueryAsync<ResultadoJuez>(new CommandDefinition(
            @"SELECT AsignacionId, JuezUsuarioId, Juez, EstatusAsignacionId, EstatusAsignacion, DificultadValor, Dificultad,
                     Puntuacion, Observacion, FechaAsignacion, FechaLimite, FechaConclusion
              FROM dbo.vw_EvaluacionPorJuez WHERE ReactivoId = @reactivoId AND Ciclo = @ciclo ORDER BY Juez",
            new { reactivoId, ciclo = r.CicloActual }, cancellationToken: ct))).ToList();
        return r;
    }

    public async Task<List<GradoDificultad>> DificultadesAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        // Los activos primero: las pantallas ofrecen esos para elegir y usan los retirados solo para
        // resolver el nombre de los dictámenes emitidos con la escala anterior (script 018).
        return (await cn.QueryAsync<GradoDificultad>(new CommandDefinition(
            "SELECT GradoDificultadId, Valor, Nombre, Clave, Activo FROM dbo.CatGradoDificultad ORDER BY Activo DESC, Valor",
            cancellationToken: ct))).ToList();
    }

    // ---------- Apoyo ----------

    private async Task EjecutarAsync(int asignacionId, EvaluacionJuezEntrada e, bool concluir, CancellationToken ct)
    {
        ExigirRol(Roles.Juez);
        var errores = Validar(e);
        var hayContenido = e.Descripcion is not null || e.Imagen is { Length: > 0 } || e.QuitarImagen;
        byte[]? rowVer = null;
        if (hayContenido)
        {
            if (string.IsNullOrWhiteSpace(e.RowVer)) errores["rowVer"] = ["La versión leída del reactivo es obligatoria para modificar su contenido."];
            else
            {
                try { rowVer = Convert.FromBase64String(e.RowVer); }
                catch (FormatException) { errores["rowVer"] = ["La versión no es válida."]; }
            }
        }
        if (errores.Count > 0) throw new ValidacionException(errores);
        var hayEvaluacion = e.GradoDificultadId is not null || e.Puntuacion is not null || e.Observacion is not null;

        await using var cn = await fabrica.AbrirAsync(ct);
        var a = await CargarPropiaAsync(cn, asignacionId, ct);
        if (a.EstatusAsignacionId is not (1 or 2))
            throw new ConflictoException("La evaluación ya fue concluida o cancelada y no puede modificarse.");

        // Un dictamen nuevo solo puede usar un grado vigente del catálogo: los grados retirados (script 018)
        // se conservan por los dictámenes ya emitidos, no para emitir otros.
        if (e.GradoDificultadId is { } grado && !await cn.ExecuteScalarAsync<bool>(new CommandDefinition(
                @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.CatGradoDificultad
                                                WHERE GradoDificultadId = @grado AND Activo = 1)
                                  THEN 1 ELSE 0 END AS bit)", new { grado }, cancellationToken: ct)))
            throw new ValidacionException("gradoDificultadId", "El grado de dificultad no existe o ya no está vigente.");

        // Una sola transacción: el contenido del reactivo y la evaluación se guardan juntos o no se guardan.
        await using var tx = (SqlTransaction)await cn.BeginTransactionAsync(ct);
        if (hayContenido)
            await reactivos.ModificarContenidoComoJuezAsync(cn, tx, a.ReactivoId, e.Descripcion, e.Imagen, e.QuitarImagen, rowVer!, ct);

        if (hayEvaluacion || !concluir)
            await cn.ExecuteAsync(new CommandDefinition("dbo.usp_GuardarEvaluacion",
                new { AsignacionId = asignacionId, JuezUsuarioId = usuario.Id, e.GradoDificultadId, e.Puntuacion, e.Observacion },
                tx, commandType: CommandType.StoredProcedure, cancellationToken: ct));

        if (concluir)
            await cn.ExecuteAsync(new CommandDefinition("dbo.usp_ConcluirEvaluacion",
                new { AsignacionId = asignacionId, JuezUsuarioId = usuario.Id },
                tx, commandType: CommandType.StoredProcedure, cancellationToken: ct));

        await tx.CommitAsync(ct);
    }

    /// <summary>Carga la asignación y verifica que pertenezca al juez autenticado (RN-05, CA-03).</summary>
    private async Task<AsignacionFila> CargarPropiaAsync(SqlConnection cn, int asignacionId, CancellationToken ct)
    {
        var a = await cn.QuerySingleOrDefaultAsync<AsignacionFila>(new CommandDefinition(
            @"SELECT a.AsignacionId, a.ReactivoId, a.JuezUsuarioId, a.EstatusAsignacionId, ea.Nombre AS Estatus, a.FechaLimite, a.Indicaciones,
                     e.GradoDificultadId, e.Puntuacion, e.Observacion,
                     COALESCE(e.FechaActualizacion, e.FechaCreacion) AS UltimoGuardado,
                     (SELECT COUNT(*) FROM dbo.ReactivoAsignacion o
                      WHERE o.ReactivoId = a.ReactivoId AND o.Ciclo = a.Ciclo AND o.AsignacionId <> a.AsignacionId
                        AND o.EstatusAsignacionId <> 4) AS OtrosJueces
              FROM dbo.ReactivoAsignacion a
              JOIN dbo.CatEstatusAsignacion ea ON ea.EstatusAsignacionId = a.EstatusAsignacionId
              LEFT JOIN dbo.ReactivoEvaluacion e ON e.AsignacionId = a.AsignacionId
              WHERE a.AsignacionId = @asignacionId", new { asignacionId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("La asignación no existe.");
        if (a.JuezUsuarioId != usuario.Id)
            throw new ProhibidoException("La asignación no le pertenece.");
        return a;
    }

    private static Dictionary<string, string[]> Validar(EvaluacionJuezEntrada e)
    {
        var errores = new Dictionary<string, string[]>();
        if (e.Puntuacion is { } p && (p < 0 || p > 10 || decimal.Round(p, 2) != p))
            errores["puntuacion"] = ["La puntuación debe estar entre 0 y 10, con hasta 2 decimales."];
        if (e.Observacion is { Length: > MaxObservacion })
            errores["observacion"] = [$"La observación admite hasta {MaxObservacion} caracteres."];
        if (e.Descripcion is not null && string.IsNullOrWhiteSpace(e.Descripcion))
            errores["descripcion"] = ["La descripción no puede quedar vacía."];
        if (e.Imagen is { Length: > 0 } img && ImagenValidador.Validar(img) is { } errImg)
            errores["imagen"] = [errImg];
        if (e.Imagen is { Length: > 0 } && e.QuitarImagen)
            errores["quitarImagen"] = ["No puede reemplazar y quitar la imagen a la vez."];
        return errores;
    }

    private void ExigirRol(params string[] roles)
    {
        if (!roles.Contains(usuario.Rol)) throw new ProhibidoException("Su rol no permite esta operación.");
    }
}
