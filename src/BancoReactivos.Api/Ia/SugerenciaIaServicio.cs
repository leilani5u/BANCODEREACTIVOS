using System.Text.Json;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Api.Ia;

/// <summary>
/// Asistente de IA para el alta de reactivos. Sugiere enunciado, argumentación y respuestas a partir del plan analítico;
/// el docente decide qué acepta, edita o descarta. Reglas (área usuaria, 09/12/2026):
/// solo ADMIN y Capturista; se enciende/apaga y se limita por día desde Administración (dbo.Parametro);
/// cada sugerencia y lo que se hizo con ella queda en la Bitácora (solo el ADMIN la ve; los jueces no).
/// </summary>
public sealed class SugerenciaIaServicio(
    FabricaConexiones fabrica,
    IUsuarioActual usuario,
    IClienteIa cliente,
    IMemoryCache cache,
    IOptions<IaOptions> opciones,
    ILogger<SugerenciaIaServicio> log)
{
    public const string ParamHabilitada = "IA_HABILITADA";
    public const string ParamLimite = "IA_LIMITE_DIARIO";
    /// <summary>Revisión del reactivo con IA para el juez (script 025). Apagada por omisión.</summary>
    public const string ParamJuez = "IA_JUEZ_HABILITADA";
    public const int LimitePorOmision = 50;
    public const string AccionSugerencia = "IA_SUGERENCIA";
    public const string AccionResultado = "IA_RESULTADO";
    private const int RespuestasPorOmision = 4;
    private static readonly TimeSpan VigenciaSugerencia = TimeSpan.FromHours(3);
    private static readonly string[] EstadosValidos = ["aceptada", "editada", "descartada"];

    private sealed record SugerenciaGuardada(int ContenidoId, int PdaId, SugerenciaReactivo Sugerencia);

    private bool RolPermitido => usuario.TieneRol(Roles.Admin) || Roles.EsElaborador(usuario);

    // ---------- Estado para el front ----------

    /// <summary>
    /// ADMIN y Capturista: el asistente del alta. Juez: la revisión del reactivo, que además necesita
    /// IA_JUEZ_HABILITADA. Los dos comparten el límite diario de sugerencias por usuario.
    /// </summary>
    public async Task<EstadoIa> EstadoAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var (habilitada, limite, juez) = await ParametrosAsync(cn, ct);
        var esJuez = usuario.TieneRol(Roles.Juez);
        var encendidaJuez = habilitada && juez;
        // Quien elabora ve el interruptor del alta; quien solo es juez, el suyo (como antes de tener varios roles).
        var encendida = RolPermitido ? habilitada : esJuez && encendidaJuez;
        var usadas = RolPermitido || esJuez ? await UsadasHoyAsync(cn, ct) : 0;
        return new EstadoIa
        {
            Habilitada = encendida,
            Configurada = cliente.Configurado,
            Disponible = (RolPermitido || esJuez) && encendida && cliente.Configurado,
            DisponibleJuez = esJuez && encendidaJuez && cliente.Configurado,
            UsadasHoy = usadas,
            LimiteDiario = limite,
        };
    }

    // ---------- Sugerir ----------

    public async Task<SugerenciaReactivo> SugerirAsync(SolicitudSugerencia s, CancellationToken ct)
    {
        if (!RolPermitido) throw new ProhibidoException("Su rol no permite usar el asistente de IA.");
        var parte = (s.Parte ?? "todo").Trim().ToLowerInvariant();
        if (parte is not ("todo" or "argumentacion" or "respuesta")) throw new ValidacionException("parte", "Use todo, argumentacion o respuesta.");

        await using var cn = await fabrica.AbrirAsync(ct);
        var (habilitada, limite, _) = await ParametrosAsync(cn, ct);
        if (!habilitada) throw new IaNoDisponibleException("El asistente de IA está apagado. El administrador lo puede encender en Administración.");
        if (!cliente.Configurado) throw new IaNoDisponibleException("El asistente de IA no está configurado en el servidor.");

        var usadas = await UsadasHoyAsync(cn, ct);
        if (usadas >= limite)
            throw new LimiteIaException($"Ya usó las {limite} sugerencias de IA de hoy. Mañana se renuevan; mientras tanto puede capturar el reactivo a mano.");

        var plan = await PlanAsync(cn, s, ct);

        SugerenciaReactivo resultado;
        SugerenciaGuardada? previa = null;
        if (parte != "todo")
        {
            previa = Previa(s);
            if (previa.ContenidoId != s.ContenidoId || previa.PdaId != s.PdaId)
                throw new ValidacionException("sugerenciaId", "La sugerencia anterior era de otro contenido o PDA. Pida una sugerencia completa.");
        }

        if (parte == "todo")
        {
            var n = Math.Clamp(s.NumRespuestas ?? RespuestasPorOmision, 2, 6);
            var json = await cliente.CompletarJsonAsync(PromptSugerencia.Sistema, PromptSugerencia.PedirTodo(plan, n), ct);
            resultado = Leer(() => PromptSugerencia.LeerTodo(json, n, Random.Shared));
            resultado.SugerenciaId = Guid.NewGuid().ToString("N");
            cache.Set(LlaveCache(resultado.SugerenciaId), new SugerenciaGuardada(s.ContenidoId, s.PdaId, resultado), VigenciaSugerencia);
        }
        else if (parte == "argumentacion")
        {
            var base_ = previa!.Sugerencia;
            var json = await cliente.CompletarJsonAsync(PromptSugerencia.Sistema, PromptSugerencia.PedirArgumentacion(plan, base_), ct);
            var arg = Leer(() => PromptSugerencia.LeerArgumentacion(json));
            base_.Argumentacion = arg;
            resultado = new SugerenciaReactivo { SugerenciaId = base_.SugerenciaId, Argumentacion = arg };
        }
        else
        {
            var base_ = previa!.Sugerencia;
            var i = s.Indice ?? -1;
            if (i < 0 || i >= base_.Respuestas.Count) throw new ValidacionException("indice", "La respuesta indicada no existe en la sugerencia.");
            var json = await cliente.CompletarJsonAsync(PromptSugerencia.Sistema, PromptSugerencia.PedirRespuesta(plan, base_, i), ct);
            var nueva = Leer(() => PromptSugerencia.LeerRespuesta(json, base_.Respuestas[i].EsCorrecta));
            base_.Respuestas[i] = nueva;   // la siguiente petición ya no repetirá la anterior
            resultado = new SugerenciaReactivo { SugerenciaId = base_.SugerenciaId, Respuesta = nueva };
        }

        // Bitácora: quién pidió qué y de qué plan. NUNCA el texto sugerido (iría en claro).
        var detalle = JsonSerializer.Serialize(new { parte, s.AreaId, s.GradoId, s.ContenidoId, s.PdaId, s.Indice, resultado.SugerenciaId });
        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
              VALUES (@u, 'AsistenteIA', 0, NULL, @accion, @parte, @detalle)",
            new { u = usuario.Id, accion = AccionSugerencia, parte, detalle }, cancellationToken: ct));

        resultado.UsadasHoy = usadas + 1;
        resultado.LimiteDiario = limite;
        return resultado;
    }

    // ---------- Resultado (qué se aceptó, editó o descartó) ----------

    public async Task RegistrarResumenAsync(ResumenUsoIa r, CancellationToken ct)
    {
        if (!RolPermitido) throw new ProhibidoException("Su rol no permite usar el asistente de IA.");
        if (r.Piezas.Count is 0 or > 30) throw new ValidacionException("piezas", "Envíe entre 1 y 30 piezas.");
        foreach (var p in r.Piezas)
        {
            if (!EstadosValidos.Contains(p.Estado)) throw new ValidacionException("piezas", "Estado inválido: use aceptada, editada o descartada.");
            if (p.Pieza is not ("enunciado" or "argumentacion") && !(p.Pieza.StartsWith("respuesta-") && p.Pieza.Length <= 13))
                throw new ValidacionException("piezas", "Pieza inválida.");
        }

        await using var cn = await fabrica.AbrirAsync(ct);
        var autor = await cn.ExecuteScalarAsync<int?>(new CommandDefinition(
            "SELECT CreadoPorUsuarioId FROM dbo.Reactivo WHERE ReactivoId = @id", new { id = r.ReactivoId }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El reactivo no existe.");
        if (autor != usuario.Id && !usuario.TieneRol(Roles.Admin)) throw new ProhibidoException("El reactivo no es suyo.");

        var detalle = JsonSerializer.Serialize(new
        {
            r.SugerenciaId,
            aceptadas = r.Piezas.Count(p => p.Estado == "aceptada"),
            editadas = r.Piezas.Count(p => p.Estado == "editada"),
            descartadas = r.Piezas.Count(p => p.Estado == "descartada"),
            piezas = r.Piezas.ToDictionary(p => p.Pieza, p => p.Estado),
        });
        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
              VALUES (@u, 'Reactivo', @id, @id, @accion, N'sugerencias', @detalle)",
            new { u = usuario.Id, id = r.ReactivoId, accion = AccionResultado, detalle }, cancellationToken: ct));
    }

    // ---------- Administración ----------

    public async Task<ConfiguracionIaAdmin> ConfiguracionAsync(CancellationToken ct)
    {
        ExigirAdmin();
        await using var cn = await fabrica.AbrirAsync(ct);
        var (habilitada, limite, juez) = await ParametrosAsync(cn, ct);
        var hoy = await cn.QuerySingleAsync<(int Sugerencias, int Usuarios)>(new CommandDefinition(
            @"SELECT COUNT(*), COUNT(DISTINCT UsuarioId) FROM dbo.Bitacora
              WHERE Accion = @accion AND FechaHora >= CAST(CAST(SYSDATETIME() AS date) AS datetime2(3))",
            new { accion = AccionSugerencia }, cancellationToken: ct));
        var o = opciones.Value.AzureOpenAI;
        return new ConfiguracionIaAdmin
        {
            Habilitada = habilitada, HabilitadaJuez = juez, LimiteDiario = limite, Configurada = cliente.Configurado,
            Endpoint = o.Endpoint, Deployment = o.Deployment, OrigenLlave = cliente.OrigenLlave,
            SugerenciasHoy = hoy.Sugerencias, UsuariosHoy = hoy.Usuarios,
        };
    }

    public async Task<ConfiguracionIaAdmin> GuardarConfiguracionAsync(ConfiguracionIaEntrada e, CancellationToken ct)
    {
        ExigirAdmin();
        if (e.LimiteDiario is < 1 or > 1000) throw new ValidacionException("limiteDiario", "El límite diario debe estar entre 1 y 1000.");
        await using (var cn = await fabrica.AbrirAsync(ct))
        {
            var antes = await ParametrosAsync(cn, ct);
            await GuardarParametroAsync(cn, ParamHabilitada, e.Habilitada ? "1" : "0", "Asistente de IA en el alta de reactivos (1 = encendido, 0 = apagado)", ct);
            await GuardarParametroAsync(cn, ParamLimite, e.LimiteDiario.ToString(), "Sugerencias de IA por usuario al día", ct);
            await GuardarParametroAsync(cn, ParamJuez, e.HabilitadaJuez ? "1" : "0",
                "Revision de reactivos con IA para el juez (1 = encendido). Envia el contenido del reactivo a Azure OpenAI.", ct);
            await cn.ExecuteAsync(new CommandDefinition(
                @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorAnterior, ValorNuevo)
                  VALUES (@u, 'Parametro', 0, NULL, 'CONFIG_IA', N'IA_HABILITADA/IA_LIMITE_DIARIO/IA_JUEZ_HABILITADA', @antes, @despues)",
                new
                {
                    u = usuario.Id,
                    antes = $"{(antes.Habilitada ? 1 : 0)}/{antes.Limite}/{(antes.Juez ? 1 : 0)}",
                    despues = $"{(e.Habilitada ? 1 : 0)}/{e.LimiteDiario}/{(e.HabilitadaJuez ? 1 : 0)}",
                }, cancellationToken: ct));
        }
        return await ConfiguracionAsync(ct);
    }

    // ---------- Apoyo ----------

    private void ExigirAdmin()
    {
        if (!usuario.TieneRol(Roles.Admin)) throw new ProhibidoException("Solo el administrador puede configurar el asistente de IA.");
    }

    private static string LlaveCache(string id) => $"ia:sug:{id}";

    private SugerenciaGuardada Previa(SolicitudSugerencia s)
    {
        if (string.IsNullOrWhiteSpace(s.SugerenciaId)
            || !cache.TryGetValue(LlaveCache(s.SugerenciaId), out SugerenciaGuardada? g) || g is null)
            throw new ValidacionException("sugerenciaId", "La sugerencia anterior ya expiró. Pida una sugerencia completa.");
        return g;
    }

    private T Leer<T>(Func<T> leer)
    {
        try { return leer(); }
        catch (IaRespuestaInvalidaException e)
        {
            log.LogWarning("Sugerencia de IA descartada: {Motivo}", e.Message);
            throw new IaNoDisponibleException("La IA devolvió una sugerencia incompleta. Intente de nuevo.");
        }
    }

    internal async Task<(bool Habilitada, int Limite, bool Juez)> ParametrosAsync(SqlConnection cn, CancellationToken ct)
    {
        var p = (await cn.QueryAsync<(string Clave, string Valor)>(new CommandDefinition(
            "SELECT Clave, Valor FROM dbo.Parametro WHERE Clave IN (@a, @b, @c)",
            new { a = ParamHabilitada, b = ParamLimite, c = ParamJuez }, cancellationToken: ct))).ToDictionary(x => x.Clave, x => x.Valor.Trim());
        // Sin el script 024 (o el 025, para el juez) el asistente queda apagado: nunca se enciende por omisión.
        var habilitada = p.TryGetValue(ParamHabilitada, out var h) && h == "1";
        var limite = p.TryGetValue(ParamLimite, out var l) && int.TryParse(l, out var n) && n > 0 ? n : LimitePorOmision;
        var juez = p.TryGetValue(ParamJuez, out var j) && j == "1";
        return (habilitada, limite, juez);
    }

    internal Task<int> UsadasHoyAsync(SqlConnection cn, CancellationToken ct) =>
        cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"SELECT COUNT(*) FROM dbo.Bitacora
              WHERE Accion = @accion AND UsuarioId = @u AND FechaHora >= CAST(CAST(SYSDATETIME() AS date) AS datetime2(3))",
            new { accion = AccionSugerencia, u = usuario.Id }, cancellationToken: ct));

    private static Task GuardarParametroAsync(SqlConnection cn, string clave, string valor, string descripcion, CancellationToken ct) =>
        cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE dbo.Parametro SET Valor = @valor WHERE Clave = @clave;
              IF @@ROWCOUNT = 0 INSERT dbo.Parametro (Clave, Valor, Descripcion) VALUES (@clave, @valor, @descripcion);",
            new { clave, valor, descripcion }, cancellationToken: ct));

    /// <summary>Textos del plan analítico. Valida de una vez que grado, disciplina, contenido y PDA sean coherentes.</summary>
    private static async Task<ContextoPlan> PlanAsync(SqlConnection cn, SolicitudSugerencia s, CancellationToken ct)
    {
        var fila = await cn.QuerySingleOrDefaultAsync<ContextoPlanFila>(new CommandDefinition(
            @"SELECT a.Nombre AS Disciplina, g.Nombre AS Grado, g.Nivel, c.Texto AS Contenido, p.Texto AS Pda, p.Descriptor
              FROM dbo.CatContenido c
              JOIN dbo.CatArea  a ON a.AreaId = c.AreaId
              JOIN dbo.CatGrado g ON g.GradoId = c.GradoId
              JOIN dbo.CatPda   p ON p.ContenidoId = c.ContenidoId
              WHERE c.ContenidoId = @ContenidoId AND c.AreaId = @AreaId AND c.GradoId = @GradoId AND p.PdaId = @PdaId
                AND c.Activo = 1 AND c.Excluido = 0 AND p.Activo = 1 AND p.Excluido = 0",
            new { s.ContenidoId, s.AreaId, s.GradoId, s.PdaId }, cancellationToken: ct))
            ?? throw new ValidacionException("pdaId", "Elija disciplina, grado, contenido y PDA válidos antes de pedir una sugerencia.");
        return new ContextoPlan(fila.Disciplina, fila.Grado, fila.Nivel, fila.Contenido, fila.Pda, fila.Descriptor);
    }

    private sealed class ContextoPlanFila
    {
        public string Disciplina { get; set; } = "";
        public string Grado { get; set; } = "";
        public string Nivel { get; set; } = "";
        public string Contenido { get; set; } = "";
        public string Pda { get; set; } = "";
        public string? Descriptor { get; set; }
    }
}
