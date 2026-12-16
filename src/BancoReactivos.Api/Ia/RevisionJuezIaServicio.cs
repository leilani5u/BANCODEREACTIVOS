using System.Text.Json;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Dapper;

namespace BancoReactivos.Api.Ia;

/// <summary>
/// Revisión del reactivo con IA para el juez (decisión del área, 10/12/2026): la IA comenta claridad, alineación al
/// PDA, respuesta correcta y distractores, y puede proponer otro enunciado o respuestas. Es SOLO de consulta: nada de
/// lo que devuelve cambia el reactivo, y el juez no tiene cómo aplicarlo; si está de acuerdo, lo dice con sus palabras
/// en su opinión. A diferencia del alta, AQUÍ SÍ se envía el contenido del reactivo al proveedor, por eso tiene su
/// propio interruptor (IA_JUEZ_HABILITADA, apagado por omisión). No se envían datos de personas.
/// </summary>
internal sealed class RevisionJuezIaServicio(
    FabricaConexiones fabrica,
    IUsuarioActual usuario,
    IClienteIa cliente,
    SugerenciaIaServicio ia,
    ReactivoServicio reactivos,
    ILogger<RevisionJuezIaServicio> log)
{
    public const string CampoBitacora = "revision-juez";

    public async Task<RevisionIaJuez> RevisarAsync(int asignacionId, CancellationToken ct)
    {
        if (!usuario.TieneRol(Roles.Juez)) throw new ProhibidoException("La revisión con IA es para el juez que evalúa el reactivo.");

        await using var cn = await fabrica.AbrirAsync(ct);
        var (habilitada, limite, juez) = await ia.ParametrosAsync(cn, ct);
        if (!habilitada || !juez)
            throw new IaNoDisponibleException("La revisión con IA para jueces está apagada. El administrador la puede encender en Administración.");
        if (!cliente.Configurado) throw new IaNoDisponibleException("El asistente de IA no está configurado en el servidor.");

        var usadas = await ia.UsadasHoyAsync(cn, ct);
        if (usadas >= limite)
            throw new LimiteIaException($"Ya usó las {limite} sugerencias de IA de hoy. Mañana se renuevan.");

        var a = await cn.QuerySingleOrDefaultAsync<(int ReactivoId, int JuezUsuarioId, byte EstatusAsignacionId)>(new CommandDefinition(
            "SELECT ReactivoId, JuezUsuarioId, EstatusAsignacionId FROM dbo.ReactivoAsignacion WHERE AsignacionId = @asignacionId",
            new { asignacionId }, cancellationToken: ct));
        if (a.ReactivoId == 0) throw new NoEncontradoException("La asignación no existe.");
        if (a.JuezUsuarioId != usuario.Id) throw new ProhibidoException("La asignación no le pertenece.");
        if (a.EstatusAsignacionId is not (1 or 2))
            throw new ConflictoException("La evaluación ya fue concluida o cancelada.");

        // Descifra solo este reactivo, con el permiso del juez (asignación vigente).
        var r = await reactivos.ObtenerAsync(a.ReactivoId, ct);
        var plan = new ContextoPlan(r.Area, r.Grado ?? "(sin grado registrado)", "",
            r.Contenido ?? "(sin contenido registrado)", r.Pda ?? "(sin PDA registrado)", r.PdaDescriptor);

        var json = await cliente.CompletarJsonAsync(PromptSugerencia.SistemaRevision, PromptSugerencia.PedirRevision(plan, r), ct);
        RevisionIaJuez revision;
        try { revision = PromptSugerencia.LeerRevision(json, r.Respuestas.Count); }
        catch (IaRespuestaInvalidaException e)
        {
            log.LogWarning("Revisión de IA descartada: {Motivo}", e.Message);
            throw new IaNoDisponibleException("La IA devolvió una revisión incompleta. Intente de nuevo.");
        }

        // Bitácora: quién pidió la revisión y de qué reactivo. NUNCA el texto (iría en claro).
        await cn.ExecuteAsync(new CommandDefinition(
            @"INSERT dbo.Bitacora (UsuarioId, Entidad, EntidadId, ReactivoId, Accion, Campo, ValorNuevo)
              VALUES (@u, 'AsistenteIA', @asignacionId, @reactivoId, @accion, @campo, @detalle)",
            new
            {
                u = usuario.Id, asignacionId, reactivoId = a.ReactivoId, accion = SugerenciaIaServicio.AccionSugerencia,
                campo = CampoBitacora,
                detalle = JsonSerializer.Serialize(new
                {
                    asignacionId, observaciones = revision.Observaciones.Count,
                    enunciado = revision.EnunciadoSugerido is not null, argumentacion = revision.ArgumentacionSugerida is not null,
                    respuestas = revision.RespuestasSugeridas.Count,
                }),
            }, cancellationToken: ct));

        revision.UsadasHoy = usadas + 1;
        revision.LimiteDiario = limite;
        return revision;
    }
}
