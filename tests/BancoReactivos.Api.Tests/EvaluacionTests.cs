using System.Net;
using System.Net.Http.Json;
using BancoReactivos.Api.Evaluacion;
using BancoReactivos.Api.Reactivos;
using Microsoft.AspNetCore.Mvc;

namespace BancoReactivos.Api.Tests;

[Collection("api")]
public class EvaluacionTests(ApiFixture api)
{
    private const string Omitir = "Defina SBR_TEST_CONNECTION para las pruebas de integración.";

    // ---------- Ayudantes ----------

    private async Task<ReactivoDetalle> CrearReactivo()
    {
        var capt = await api.ClienteAsync("it_capt1");
        var r = await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo());
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ReactivoDetalle>())!;
    }

    private async Task<ResumenAsignaciones> Enviar(IEnumerable<int> reactivos, IEnumerable<string> jueces, DateOnly? limite = null)
    {
        var admin = await api.ClienteAsync("it_admin");
        var r = await admin.PostAsJsonAsync("/api/asignaciones", new AsignacionSolicitud
        {
            ReactivoIds = reactivos.ToList(), JuezIds = jueces.Select(api.UsuarioId).ToList(), FechaLimite = limite,
        });
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ResumenAsignaciones>())!;
    }

    private int AsignacionId(int reactivoId, string juez) => api.Escalar<int>(
        "SELECT AsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @reactivoId AND JuezUsuarioId = @j",
        new { reactivoId, j = api.UsuarioId(juez) });

    private int EstatusReactivo(int id) =>
        api.Escalar<int>("SELECT EstatusReactivoId FROM bdr.Reactivo WHERE ReactivoId = @id", new { id });

    private async Task<EvaluacionJuezDetalle> Detalle(HttpClient juez, int asignacionId)
    {
        var r = await juez.GetAsync($"/api/juez/asignaciones/{asignacionId}");
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
    }

    private static EvaluacionJuezEntrada Completa(decimal puntuacion = 8m, byte grado = 3) =>
        new() { GradoDificultadId = grado, Puntuacion = puntuacion, Observacion = "Buen reactivo" };

    // ---------- Envío a jueces (RF-10) ----------

    [SkippableFact]
    public async Task CU02_el_admin_envia_varios_reactivos_a_varios_jueces()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r1 = await CrearReactivo();
        var r2 = await CrearReactivo();

        var resumen = await Enviar([r1.ReactivoId, r2.ReactivoId], ["it_juez1", "it_juez2"], DateOnly.FromDateTime(DateTime.Today.AddDays(7)));

        Assert.Equal(4, resumen.Exitosas);
        Assert.Equal(0, resumen.Fallidas);
        Assert.Equal(2, EstatusReactivo(r1.ReactivoId));
        Assert.Equal(2, EstatusReactivo(r2.ReactivoId));
        var admin = await api.ClienteAsync("it_admin");
        var lista = (await admin.GetFromJsonAsync<Pagina<AsignacionResumen>>($"/api/asignaciones?reactivoId={r1.ReactivoId}"))!;
        Assert.Equal(2, lista.Total);
        Assert.All(lista.Items, a => { Assert.Equal(1, a.EstatusAsignacionId); Assert.Equal(r1.Clave, a.Clave); Assert.NotNull(a.FechaLimite); });
    }

    [SkippableFact]
    public async Task Solo_el_admin_envia_cancela_y_da_seguimiento()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        foreach (var usuario in new[] { "it_capt1", "it_juez1", "it_dis" })
        {
            var c = await api.ClienteAsync(usuario);
            var envio = await c.PostAsJsonAsync("/api/asignaciones", new AsignacionSolicitud { ReactivoIds = [r.ReactivoId], JuezIds = [api.UsuarioId("it_juez1")] });
            Assert.Equal(HttpStatusCode.Forbidden, envio.StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/asignaciones")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.PostAsync("/api/asignaciones/1/cancelar", null)).StatusCode);
        }
        Assert.Equal(1, EstatusReactivo(r.ReactivoId));   // nada se asignó
    }

    [SkippableFact]
    public async Task CA02_no_se_asigna_un_reactivo_sin_respuesta_correcta()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        api.Ejecutar("UPDATE bdr.ReactivoRespuesta SET EsCorrecta = 0 WHERE ReactivoId = @id", new { id = r.ReactivoId });

        var resumen = await Enviar([r.ReactivoId], ["it_juez1"]);

        Assert.Equal(1, resumen.Fallidas);
        Assert.Contains("respuesta", resumen.Resultados.Single().Error, StringComparison.OrdinalIgnoreCase);
        Assert.Equal(1, EstatusReactivo(r.ReactivoId));
    }

    [SkippableFact]
    public async Task Los_errores_se_informan_por_par_sin_detener_los_demas()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        var admin = await api.ClienteAsync("it_admin");

        // un juez válido, un capturista (no es juez) y un reactivo inexistente
        var respuesta = await admin.PostAsJsonAsync("/api/asignaciones", new AsignacionSolicitud
        {
            ReactivoIds = [r.ReactivoId, 2000000000], JuezIds = [api.UsuarioId("it_juez1"), api.UsuarioId("it_capt1")],
        });
        var resumen = (await respuesta.Content.ReadFromJsonAsync<ResumenAsignaciones>())!;

        Assert.Equal(1, resumen.Exitosas);
        Assert.Equal(3, resumen.Fallidas);
        Assert.True(resumen.Resultados.Single(x => x.Exito).JuezId == api.UsuarioId("it_juez1"));
        // el mismo juez dos veces sobre el mismo reactivo
        var duplicado = await Enviar([r.ReactivoId], ["it_juez1"]);
        Assert.Equal(1, duplicado.Fallidas);
        Assert.Contains("ya tiene", duplicado.Resultados.Single().Error);
    }

    [SkippableFact]
    public async Task Envio_con_datos_invalidos_se_rechaza_con_422()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var r = await CrearReactivo();

        foreach (var solicitud in new[]
                 {
                     new AsignacionSolicitud { ReactivoIds = [], JuezIds = [api.UsuarioId("it_juez1")] },
                     new AsignacionSolicitud { ReactivoIds = [r.ReactivoId], JuezIds = [] },
                     new AsignacionSolicitud { ReactivoIds = [r.ReactivoId], JuezIds = [api.UsuarioId("it_juez1")], FechaLimite = DateOnly.FromDateTime(DateTime.Today.AddDays(-1)) },
                 })
            Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/asignaciones", solicitud)).StatusCode);
    }

    // ---------- Bandeja y pantalla del juez ----------

    [SkippableFact]
    public async Task RF11_el_juez_solo_ve_en_su_bandeja_lo_que_se_le_asigno()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"], DateOnly.FromDateTime(DateTime.Today.AddDays(3)));
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");

        var mios = (await juez1.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos"))!;
        var ajenos = (await juez2.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos"))!;
        var pendientes = (await juez1.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos?estado=pendientes"))!;
        var concluidos = (await juez1.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos?estado=concluidos"))!;

        var item = Assert.Single(mios, m => m.ReactivoId == r.ReactivoId);
        Assert.Equal(r.Clave, item.Clave);
        Assert.Equal("Asignado", item.EstatusAsignacion);
        Assert.False(item.Vencida);
        Assert.DoesNotContain(ajenos, m => m.ReactivoId == r.ReactivoId);
        Assert.Contains(pendientes, m => m.ReactivoId == r.ReactivoId);
        Assert.DoesNotContain(concluidos, m => m.ReactivoId == r.ReactivoId);
        Assert.Equal((HttpStatusCode)422, (await juez1.GetAsync("/api/juez/reactivos?estado=otro")).StatusCode);
    }

    [SkippableFact]
    public async Task Una_asignacion_vencida_se_marca_en_la_bandeja_y_en_el_seguimiento()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"], DateOnly.FromDateTime(DateTime.Today.AddDays(1)));
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        api.Ejecutar("UPDATE bdr.ReactivoAsignacion SET FechaLimite = DATEADD(DAY, -2, CAST(SYSDATETIME() AS date)) WHERE AsignacionId = @a", new { a });

        var juez = await api.ClienteAsync("it_juez1");
        var admin = await api.ClienteAsync("it_admin");
        var mios = (await juez.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos"))!;
        var vencidas = (await admin.GetFromJsonAsync<Pagina<AsignacionResumen>>($"/api/asignaciones?vencidas=true&reactivoId={r.ReactivoId}"))!;

        Assert.True(mios.Single(m => m.AsignacionId == a).Vencida);
        Assert.Single(vencidas.Items);
        Assert.True(vencidas.Items[0].Vencida);
    }

    [SkippableFact]
    public async Task CA03_el_juez_abre_su_asignacion_con_el_contenido_descifrado_y_ningun_otro_usuario()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");
        var admin = await api.ClienteAsync("it_admin");

        var d = await Detalle(juez1, a);

        Assert.Equal(r.Descripcion, d.Reactivo.Descripcion);
        Assert.Equal(["Ciudad de México", "Guadalajara"], d.Reactivo.Respuestas.Select(x => x.Texto));
        Assert.True(d.Editable);
        Assert.Equal("Asignado", d.EstatusAsignacion);
        Assert.Equal(HttpStatusCode.Forbidden, (await juez2.GetAsync($"/api/juez/asignaciones/{a}")).StatusCode);   // otro juez
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.GetAsync($"/api/juez/asignaciones/{a}")).StatusCode);   // otro rol
        Assert.Equal(HttpStatusCode.NotFound, (await juez1.GetAsync("/api/juez/asignaciones/2000000000")).StatusCode);
    }

    [SkippableFact]
    public async Task La_bandeja_trae_el_inicio_de_la_descripcion_descifrada()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var larga = "Lee con atención el siguiente texto y responde cuál es la idea principal del autor. " + Guid.NewGuid();
        var creado = await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(descripcion: larga));
        var r = (await creado.Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        await Enviar([r.ReactivoId], ["it_juez1"]);

        var bandeja = await (await api.ClienteAsync("it_juez1")).GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos?estado=pendientes");
        var fila = bandeja!.Single(f => f.ReactivoId == r.ReactivoId);

        Assert.EndsWith("…", fila.Extracto);
        Assert.StartsWith("Lee con atención el siguiente texto", fila.Extracto);
        Assert.True(fila.Extracto!.Length <= 91);
    }

    [SkippableFact]
    public async Task El_detalle_dice_cuantos_jueces_mas_tienen_el_reactivo_y_cuando_se_guardo()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1", "it_juez2"]);
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        var juez = await api.ClienteAsync("it_juez1");

        var antes = await Detalle(juez, a);
        Assert.Equal(1, antes.OtrosJueces);
        Assert.Null(antes.Evaluacion.UltimoGuardado);

        var guardado = (await (await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}", new EvaluacionJuezEntrada { Observacion = "Avance" }))
            .Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
        Assert.NotNull(guardado.Evaluacion.UltimoGuardado);

        // al cancelar la del otro juez ya no se cuenta
        var admin = await api.ClienteAsync("it_admin");
        await admin.PostAsync($"/api/asignaciones/{AsignacionId(r.ReactivoId, "it_juez2")}/cancelar", null);
        Assert.Equal(0, (await Detalle(juez, a)).OtrosJueces);
    }

    // ---------- Evaluación del juez (RF-12 a RF-15) ----------

    [SkippableFact]
    public async Task RF13_RF14_el_juez_guarda_avances_y_la_asignacion_pasa_a_en_evaluacion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        var juez = await api.ClienteAsync("it_juez1");

        var parcial = await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}", new EvaluacionJuezEntrada { Observacion = "Primera lectura" });
        Assert.Equal(HttpStatusCode.OK, parcial.StatusCode);
        var d1 = (await parcial.Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
        Assert.Equal("En evaluación", d1.EstatusAsignacion);
        Assert.Equal("Primera lectura", d1.Evaluacion.Observacion);
        Assert.Null(d1.Evaluacion.Puntuacion);

        // el siguiente avance conserva lo capturado antes (los campos nulos no se tocan)
        var d2 = (await (await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}", new EvaluacionJuezEntrada { Puntuacion = 7.5m, GradoDificultadId = 4 }))
            .Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
        Assert.Equal(7.5m, d2.Evaluacion.Puntuacion);
        Assert.Equal((byte)4, d2.Evaluacion.GradoDificultadId);
        Assert.Equal("Primera lectura", d2.Evaluacion.Observacion);
        Assert.True(d2.Editable);
        // bitácora a nombre del juez
        Assert.True(api.Escalar<int>(
            "SELECT COUNT(*) FROM bdr.Bitacora WHERE ReactivoId = @id AND Entidad = 'ReactivoEvaluacion' AND UsuarioId = @u",
            new { id = r.ReactivoId, u = api.UsuarioId("it_juez1") }) >= 2);
    }

    [SkippableFact]
    public async Task RF12_el_juez_modifica_descripcion_e_imagen_y_queda_en_bitacora()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        var juez = await api.ClienteAsync("it_juez1");
        var admin = await api.ClienteAsync("it_admin");
        var antes = await Detalle(juez, a);

        var nueva = "Descripción corregida por el juez " + Guid.NewGuid();
        var r1 = await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}",
            new EvaluacionJuezEntrada { Descripcion = nueva, Imagen = ApiFixture.PngMinimo, RowVer = antes.Reactivo.RowVer });
        Assert.Equal(HttpStatusCode.OK, r1.StatusCode);
        var despues = (await r1.Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
        Assert.Equal(nueva, despues.Reactivo.Descripcion);
        Assert.Equal(ApiFixture.PngMinimo, despues.Reactivo.Imagen!.Contenido);
        Assert.NotEqual(antes.Reactivo.RowVer, despues.Reactivo.RowVer);
        Assert.Equal(2, despues.Reactivo.EstatusId);          // sigue En evaluación (no abre nuevo ciclo)
        Assert.Equal(1, despues.Reactivo.CicloActual);

        // el ADMIN ve el cambio; la bitácora lo atribuye al juez
        var visto = await admin.GetFromJsonAsync<ReactivoDetalle>($"/api/reactivos/{r.ReactivoId}");
        Assert.Equal(nueva, visto!.Descripcion);
        Assert.Equal(1, api.Escalar<int>(
            "SELECT COUNT(*) FROM bdr.Bitacora WHERE ReactivoId = @id AND Campo = N'DescripcionCifrada' AND Accion = 'UPDATE' AND UsuarioId = @u",
            new { id = r.ReactivoId, u = api.UsuarioId("it_juez1") }));

        // quitar la imagen
        var sinImagen = (await (await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}",
            new EvaluacionJuezEntrada { QuitarImagen = true, RowVer = despues.Reactivo.RowVer })).Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
        Assert.Null(sinImagen.Reactivo.Imagen);
        Assert.Equal(nueva, sinImagen.Reactivo.Descripcion);
    }

    [SkippableFact]
    public async Task Dos_jueces_editando_el_mismo_reactivo_se_detectan_con_la_version()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1", "it_juez2"]);
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");
        var v1 = await Detalle(juez1, AsignacionId(r.ReactivoId, "it_juez1"));
        var v2 = await Detalle(juez2, AsignacionId(r.ReactivoId, "it_juez2"));   // misma versión leída

        var primero = await juez1.PutAsJsonAsync($"/api/juez/asignaciones/{v1.AsignacionId}",
            new EvaluacionJuezEntrada { Descripcion = "Edición del juez 1 " + Guid.NewGuid(), RowVer = v1.Reactivo.RowVer });
        var segundo = await juez2.PutAsJsonAsync($"/api/juez/asignaciones/{v2.AsignacionId}",
            new EvaluacionJuezEntrada { Descripcion = "Edición del juez 2 " + Guid.NewGuid(), RowVer = v2.Reactivo.RowVer, Puntuacion = 9m });

        Assert.Equal(HttpStatusCode.OK, primero.StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, segundo.StatusCode);
        // la edición rechazada no dejó la evaluación a medias (misma transacción)
        var sinCambio = await Detalle(juez2, v2.AsignacionId);
        Assert.Null(sinCambio.Evaluacion.Puntuacion);
        Assert.Equal("Asignado", sinCambio.EstatusAsignacion);
    }

    [SkippableFact]
    public async Task Las_reglas_de_captura_del_juez_se_validan_con_422()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        var juez = await api.ClienteAsync("it_juez1");
        var d = await Detalle(juez, a);

        foreach (var (nombre, entrada) in new (string, EvaluacionJuezEntrada)[]
                 {
                     ("puntuación 11", new() { Puntuacion = 11m }),
                     ("puntuación negativa", new() { Puntuacion = -0.5m }),
                     ("tres decimales", new() { Puntuacion = 7.555m }),
                     ("observación muy larga", new() { Observacion = new string('x', 2001) }),
                     ("descripción vacía", new() { Descripcion = "  ", RowVer = d.Reactivo.RowVer }),
                     ("imagen falsa", new() { Imagen = [1, 2, 3, 4], RowVer = d.Reactivo.RowVer }),
                     ("descripción sin versión", new() { Descripcion = "nueva" }),
                     ("reemplazar y quitar imagen", new() { Imagen = ApiFixture.PngMinimo, QuitarImagen = true, RowVer = d.Reactivo.RowVer }),
                     ("dificultad inexistente", new() { GradoDificultadId = 99 }),
                 })
        {
            var resp = await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}", entrada);
            Assert.True(resp.StatusCode == (HttpStatusCode)422, $"{nombre}: esperaba 422 y fue {(int)resp.StatusCode}");
        }
    }

    [SkippableFact]
    public async Task CA04_no_se_concluye_sin_dificultad_y_puntuacion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        var juez = await api.ClienteAsync("it_juez1");

        Assert.Equal((HttpStatusCode)422, (await juez.PostAsync($"/api/juez/asignaciones/{a}/concluir", null)).StatusCode);   // nada capturado
        await juez.PutAsJsonAsync($"/api/juez/asignaciones/{a}", new EvaluacionJuezEntrada { GradoDificultadId = 3 });
        Assert.Equal((HttpStatusCode)422, (await juez.PostAsync($"/api/juez/asignaciones/{a}/concluir", null)).StatusCode);   // falta la puntuación
        Assert.Equal("En evaluación", (await Detalle(juez, a)).EstatusAsignacion);
    }

    [SkippableFact]
    public async Task CA05_CA06_el_reactivo_pasa_a_Evaluado_cuando_concluyen_todos_los_jueces()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1", "it_juez2"]);
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");
        var a1 = AsignacionId(r.ReactivoId, "it_juez1");
        var a2 = AsignacionId(r.ReactivoId, "it_juez2");

        await juez1.PutAsJsonAsync($"/api/juez/asignaciones/{a1}", Completa(8m, 3));
        var c1 = await juez1.PostAsync($"/api/juez/asignaciones/{a1}/concluir", null);
        Assert.Equal(HttpStatusCode.OK, c1.StatusCode);
        var concluida = (await c1.Content.ReadFromJsonAsync<EvaluacionJuezDetalle>())!;
        Assert.Equal(3, concluida.EstatusAsignacionId);
        Assert.False(concluida.Editable);
        Assert.Equal(2, EstatusReactivo(r.ReactivoId));                       // CA-05: falta el segundo juez

        // RN-07: lo concluido ya no se modifica ni se concluye otra vez
        Assert.Equal(HttpStatusCode.Conflict, (await juez1.PutAsJsonAsync($"/api/juez/asignaciones/{a1}", Completa(2m, 1))).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await juez1.PostAsync($"/api/juez/asignaciones/{a1}/concluir", null)).StatusCode);
        Assert.Equal(8m, (await Detalle(juez1, a1)).Evaluacion.Puntuacion);

        // CU-04: guardar y concluir en una sola llamada
        var c2 = await juez2.PostAsJsonAsync($"/api/juez/asignaciones/{a2}/concluir", Completa(6m, 4));
        Assert.Equal(HttpStatusCode.OK, c2.StatusCode);
        Assert.Equal(3, EstatusReactivo(r.ReactivoId));                       // CA-06
        var concluidos = (await juez2.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos?estado=concluidos"))!;
        Assert.Contains(concluidos, m => m.ReactivoId == r.ReactivoId && m.Puntuacion == 6m);
    }

    // ---------- Resultados (RF-17) ----------

    [SkippableFact]
    public async Task RF17_los_resultados_muestran_el_detalle_por_juez_y_los_promedios()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1", "it_juez2"]);
        var admin = await api.ClienteAsync("it_admin");
        var dis = await api.ClienteAsync("it_dis");
        var capt = await api.ClienteAsync("it_capt1");
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");
        var url = $"/api/reactivos/{r.ReactivoId}/resultados";

        Assert.Equal(HttpStatusCode.Forbidden, (await dis.GetAsync(url)).StatusCode);    // aún no Evaluado
        Assert.Equal(HttpStatusCode.Forbidden, (await capt.GetAsync(url)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await juez1.GetAsync(url)).StatusCode);
        var parcial = (await admin.GetFromJsonAsync<ResultadoReactivo>(url))!;           // el admin sí, aun en proceso
        Assert.Equal(2, parcial.Jueces.Count);
        Assert.Equal(0, parcial.JuecesConcluidos);

        await juez1.PostAsJsonAsync($"/api/juez/asignaciones/{AsignacionId(r.ReactivoId, "it_juez1")}/concluir", Completa(8m, 3));
        await juez2.PostAsJsonAsync($"/api/juez/asignaciones/{AsignacionId(r.ReactivoId, "it_juez2")}/concluir", Completa(6m, 4));

        var res = (await dis.GetFromJsonAsync<ResultadoReactivo>(url))!;                 // ahora Evaluado
        Assert.Equal(3, res.EstatusId);
        Assert.Equal(2, res.JuecesConcluidos);
        Assert.Equal(7m, res.PuntuacionPromedio);
        Assert.Equal(3.5m, res.DificultadPromedio);
        Assert.Equal(["it_juez1", "it_juez2"], res.Jueces.Select(j => j.Juez));
        Assert.Equal("Buen reactivo", res.Jueces[0].Observacion);
        Assert.All(res.Jueces, j => Assert.Equal("Evaluado", j.EstatusAsignacion));
    }

    // ---------- Seguimiento: cancelar y reasignar ----------

    [SkippableFact]
    public async Task Cancelar_una_asignacion_pendiente_puede_completar_el_ciclo_RN08()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1", "it_juez2"]);
        var admin = await api.ClienteAsync("it_admin");
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");
        var a1 = AsignacionId(r.ReactivoId, "it_juez1");
        var a2 = AsignacionId(r.ReactivoId, "it_juez2");

        await juez1.PostAsJsonAsync($"/api/juez/asignaciones/{a1}/concluir", Completa());
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsync($"/api/asignaciones/{a1}/cancelar", null)).StatusCode);   // ya concluida
        Assert.Equal(HttpStatusCode.NoContent, (await admin.PostAsync($"/api/asignaciones/{a2}/cancelar", null)).StatusCode);

        Assert.Equal(3, EstatusReactivo(r.ReactivoId));          // sin pendientes y con una concluida
        var bandeja2 = (await juez2.GetFromJsonAsync<List<MiReactivo>>("/api/juez/reactivos"))!;
        Assert.DoesNotContain(bandeja2, m => m.ReactivoId == r.ReactivoId);
        Assert.Equal(HttpStatusCode.Conflict, (await juez2.PutAsJsonAsync($"/api/juez/asignaciones/{a2}", Completa())).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await admin.PostAsync("/api/asignaciones/2000000000/cancelar", null)).StatusCode);
    }

    [SkippableFact]
    public async Task El_juez_ve_las_indicaciones_y_la_reasignacion_las_conserva()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        var admin = await api.ClienteAsync("it_admin");
        var envio = await admin.PostAsJsonAsync("/api/asignaciones", new AsignacionSolicitud
        {
            ReactivoIds = [r.ReactivoId], JuezIds = [api.UsuarioId("it_juez1")], Indicaciones = "  Revisar la redacción del enunciado  ",
        });
        Assert.Equal(HttpStatusCode.OK, envio.StatusCode);

        var a1 = AsignacionId(r.ReactivoId, "it_juez1");
        Assert.Equal("Revisar la redacción del enunciado", (await Detalle(await api.ClienteAsync("it_juez1"), a1)).Indicaciones);
        Assert.Equal(1, api.Escalar<int>(
            "SELECT COUNT(*) FROM bdr.Bitacora WHERE Entidad = 'ReactivoAsignacion' AND EntidadId = @a1 AND Campo = N'Indicaciones'", new { a1 }));

        Assert.Equal(HttpStatusCode.NoContent,
            (await admin.PostAsJsonAsync($"/api/asignaciones/{a1}/reasignar", new ReasignacionSolicitud { JuezId = api.UsuarioId("it_juez2") })).StatusCode);
        var a2 = AsignacionId(r.ReactivoId, "it_juez2");
        Assert.Equal("Revisar la redacción del enunciado", (await Detalle(await api.ClienteAsync("it_juez2"), a2)).Indicaciones);
    }

    [SkippableFact]
    public async Task Sin_indicaciones_se_guarda_nulo_y_las_muy_largas_se_rechazan()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        var admin = await api.ClienteAsync("it_admin");

        var largas = await admin.PostAsJsonAsync("/api/asignaciones", new AsignacionSolicitud
        {
            ReactivoIds = [r.ReactivoId], JuezIds = [api.UsuarioId("it_juez1")], Indicaciones = new string('x', 501),
        });
        Assert.Equal(HttpStatusCode.UnprocessableEntity, largas.StatusCode);

        await admin.PostAsJsonAsync("/api/asignaciones", new AsignacionSolicitud
        {
            ReactivoIds = [r.ReactivoId], JuezIds = [api.UsuarioId("it_juez1")], Indicaciones = "   ",
        });
        var a = AsignacionId(r.ReactivoId, "it_juez1");
        Assert.Null((await Detalle(await api.ClienteAsync("it_juez1"), a)).Indicaciones);
    }

    [SkippableFact]
    public async Task Reasignar_pasa_la_asignacion_pendiente_a_otro_juez_sin_dejar_al_reactivo_sin_pendientes()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var admin = await api.ClienteAsync("it_admin");
        var a1 = AsignacionId(r.ReactivoId, "it_juez1");
        var juez2 = api.UsuarioId("it_juez2");

        Assert.Equal(HttpStatusCode.UnprocessableEntity,
            (await admin.PostAsJsonAsync($"/api/asignaciones/{a1}/reasignar", new ReasignacionSolicitud { JuezId = api.UsuarioId("it_juez1") })).StatusCode);   // mismo juez
        Assert.Equal(HttpStatusCode.NoContent,
            (await admin.PostAsJsonAsync($"/api/asignaciones/{a1}/reasignar", new ReasignacionSolicitud { JuezId = juez2 })).StatusCode);

        Assert.Equal(4, api.Escalar<int>("SELECT EstatusAsignacionId FROM bdr.ReactivoAsignacion WHERE AsignacionId = @a1", new { a1 }));
        Assert.Equal(1, api.Escalar<int>("SELECT EstatusAsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @id AND JuezUsuarioId = @juez2",
            new { id = r.ReactivoId, juez2 }));
        Assert.Equal(2, EstatusReactivo(r.ReactivoId));          // siguió En evaluación todo el tiempo

        // la original ya está cancelada: no se reasigna otra vez; y un juez inexistente se rechaza sin tocar nada
        Assert.Equal(HttpStatusCode.Conflict,
            (await admin.PostAsJsonAsync($"/api/asignaciones/{a1}/reasignar", new ReasignacionSolicitud { JuezId = juez2 })).StatusCode);
        var a2 = AsignacionId(r.ReactivoId, "it_juez2");
        var rechazo = await admin.PostAsJsonAsync($"/api/asignaciones/{a2}/reasignar", new ReasignacionSolicitud { JuezId = api.UsuarioId("it_capt1") });
        Assert.True((int)rechazo.StatusCode is >= 400 and < 500);
        Assert.Equal(1, api.Escalar<int>("SELECT EstatusAsignacionId FROM bdr.ReactivoAsignacion WHERE AsignacionId = @a2", new { a2 }));   // intacta

        var capt = await api.ClienteAsync("it_capt1");
        Assert.Equal(HttpStatusCode.Forbidden,
            (await capt.PostAsJsonAsync($"/api/asignaciones/{a2}/reasignar", new ReasignacionSolicitud { JuezId = api.UsuarioId("it_juez1") })).StatusCode);
    }

    [SkippableFact]
    public async Task Si_se_cancelan_todas_las_asignaciones_el_reactivo_regresa_a_Registrado_y_puede_reasignarse()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearReactivo();
        await Enviar([r.ReactivoId], ["it_juez1"]);
        var admin = await api.ClienteAsync("it_admin");
        var a = AsignacionId(r.ReactivoId, "it_juez1");

        await admin.PostAsync($"/api/asignaciones/{a}/cancelar", null);
        Assert.Equal(1, EstatusReactivo(r.ReactivoId));

        var otra = await Enviar([r.ReactivoId], ["it_juez1"]);   // se reactiva la misma asignación
        Assert.Equal(1, otra.Exitosas);
        Assert.Equal(2, EstatusReactivo(r.ReactivoId));
        Assert.Equal(a, AsignacionId(r.ReactivoId, "it_juez1"));
        var juez = await api.ClienteAsync("it_juez1");
        Assert.True((await Detalle(juez, a)).Editable);
    }

    [SkippableFact]
    public async Task El_catalogo_de_dificultades_tiene_la_escala_de_1_a_5()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var juez = await api.ClienteAsync("it_juez1");

        var escala = (await juez.GetFromJsonAsync<List<GradoDificultad>>("/api/catalogos/dificultades"))!;

        // la escala base es 1 a 5; el administrador puede ampliarla (valores 6 a 10), siempre en orden ascendente
        Assert.Equal([1, 2, 3, 4, 5], escala.Select(g => (int)g.Valor).Take(5));
        Assert.Equal(escala.Select(g => (int)g.Valor).Order(), escala.Select(g => (int)g.Valor));
        Assert.Equal("Media", escala.Single(g => g.Valor == 3).Nombre);
    }
}
