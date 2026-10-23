using System.Net;
using System.Net.Http.Json;
using BancoReactivos.Api.Examenes;
using BancoReactivos.Api.Reactivos;

namespace BancoReactivos.Api.Tests;

[Collection("api")]
public class ExamenTests(ApiFixture api)
{
    private const string Omitir = "Defina SBR_TEST_CONNECTION para las pruebas de integración.";

    // ---------- Ayudantes ----------

    /// <summary>Crea un reactivo y lo lleva a Evaluado con la puntuación y dificultad indicadas.</summary>
    private async Task<ReactivoDetalle> CrearEvaluado(string clave, decimal puntuacion = 8m, byte dificultad = 3)
    {
        var capt = await api.ClienteAsync("it_capt1");
        var r = await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(clave: clave));
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var d = (await r.Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        api.Asignar(d.ReactivoId, "it_juez1");
        api.Evaluar(d.ReactivoId, "it_juez1", puntuacion, dificultad);
        return d;
    }

    private async Task<ExamenDetalle> CrearExamen(HttpClient dis, string? clave = null)
    {
        var r = await dis.PostAsJsonAsync("/api/examenes", new ExamenEntrada
        {
            Clave = clave ?? ApiFixture.ClaveUnica("EX"), Nombre = "Evaluación de prueba", Descripcion = "Descripción",
            FechaAplicacion = DateOnly.FromDateTime(DateTime.Today.AddDays(10)),
        });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ExamenDetalle>())!;
    }

    private static async Task<ResumenSeleccion> Seleccionar(HttpClient dis, int examenId, params int[] reactivoIds)
    {
        var r = await dis.PostAsJsonAsync($"/api/examenes/{examenId}/reactivos", new SeleccionReactivos { ReactivoIds = reactivoIds.ToList() });
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ResumenSeleccion>())!;
    }

    private int Veces(int reactivoId) =>
        api.Escalar<int>("SELECT VecesUtilizado FROM bdr.Reactivo WHERE ReactivoId = @reactivoId", new { reactivoId });

    private static async Task<Pagina<ReactivoDisponible>> Disponibles(HttpClient c, string consulta) =>
        (await c.GetFromJsonAsync<Pagina<ReactivoDisponible>>($"/api/reactivos/disponibles?{consulta}"))!;

    // ---------- Alta y selección (CU-05) ----------

    [SkippableFact]
    public async Task CU05_el_diseñador_crea_una_evaluacion_y_selecciona_reactivos_evaluados()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("S");
        var r1 = await CrearEvaluado($"{prefijo}-1", 9m, 5);
        var r2 = await CrearEvaluado($"{prefijo}-2", 6m, 2);
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);
        Assert.Equal("Borrador", examen.Estatus);
        Assert.Equal("it_dis", examen.CreadoPor);

        var resumen = await Seleccionar(dis, examen.ExamenId, r1.ReactivoId, r2.ReactivoId);

        Assert.Equal(2, resumen.Exitosos);
        Assert.Equal(1, Veces(r1.ReactivoId));
        Assert.Equal(1, Veces(r2.ReactivoId));
        var detalle = (await dis.GetFromJsonAsync<ExamenDetalle>($"/api/examenes/{examen.ExamenId}"))!;
        Assert.Equal(2, detalle.NumReactivos);
        Assert.Equal([1, 2], detalle.Reactivos.Select(x => (int)x.Orden!));
        Assert.Equal([$"{prefijo}-1", $"{prefijo}-2"], detalle.Reactivos.Select(x => x.Clave));
        Assert.Equal(9m, detalle.Reactivos[0].PuntuacionPromedio);
        Assert.Equal(2m, detalle.Reactivos[1].DificultadPromedio);
        Assert.All(detalle.Reactivos, x => Assert.Equal("it_dis", x.SeleccionadoPor));
    }

    [SkippableFact]
    public async Task Los_disponibles_traen_la_vista_previa_de_la_descripcion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var clave = ApiFixture.ClaveUnica("VP");
        var r = await CrearEvaluado(clave);
        var dis = await api.ClienteAsync("it_dis");

        var fila = (await Disponibles(dis, $"clave={clave}")).Items.Single(x => x.ReactivoId == r.ReactivoId);

        Assert.Equal(r.Descripcion.Length <= 90 ? r.Descripcion : r.Descripcion[..90].TrimEnd() + "…", fila.Extracto);
    }

    [SkippableFact]
    public async Task CA07_solo_el_diseñador_crea_edita_cancela_y_selecciona_el_admin_solo_consulta()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearEvaluado(ApiFixture.ClaveUnica("R"));
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);
        var admin = await api.ClienteAsync("it_admin");

        // el ADMIN consulta
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync("/api/examenes")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync($"/api/examenes/{examen.ExamenId}")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync("/api/reactivos/utilizados")).StatusCode);
        // ...pero no modifica
        var nuevo = new ExamenEntrada { Clave = ApiFixture.ClaveUnica("EX"), Nombre = "Intento admin" };
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.PostAsJsonAsync("/api/examenes", nuevo)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}", new ExamenActualizacion { Nombre = "x" })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.PostAsJsonAsync($"/api/examenes/{examen.ExamenId}/reactivos", new SeleccionReactivos { ReactivoIds = [r.ReactivoId] })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.PostAsync($"/api/examenes/{examen.ExamenId}/cancelar", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.PostAsJsonAsync($"/api/examenes/{examen.ExamenId}/estatus", new CambioEstatusExamen { EstatusId = 2 })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.GetAsync("/api/reactivos/disponibles")).StatusCode);

        // capturista y juez no tienen acceso a nada
        foreach (var usuario in new[] { "it_capt1", "it_juez1" })
        {
            var c = await api.ClienteAsync(usuario);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/examenes")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync($"/api/examenes/{examen.ExamenId}")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/reactivos/utilizados")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.PostAsJsonAsync("/api/examenes", nuevo)).StatusCode);
        }
        Assert.Equal(0, Veces(r.ReactivoId));
    }

    [SkippableFact]
    public async Task CA08_no_se_selecciona_un_reactivo_que_no_esta_Evaluado_y_el_contador_no_cambia()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var registrado = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo())).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        var enEvaluacion = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo())).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        api.Asignar(enEvaluacion.ReactivoId, "it_juez1");
        var bueno = await CrearEvaluado(ApiFixture.ClaveUnica("B"));
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);

        var resumen = await Seleccionar(dis, examen.ExamenId, registrado.ReactivoId, enEvaluacion.ReactivoId, bueno.ReactivoId, 2000000000);

        Assert.Equal(1, resumen.Exitosos);
        Assert.Equal(3, resumen.Fallidos);
        Assert.True(resumen.Resultados.Single(x => x.Exito).ReactivoId == bueno.ReactivoId);
        Assert.Contains("Evaluado", resumen.Resultados.Single(x => x.ReactivoId == registrado.ReactivoId).Error);
        Assert.Equal(0, Veces(registrado.ReactivoId));
        Assert.Equal(0, Veces(enEvaluacion.ReactivoId));
        Assert.Equal(1, Veces(bueno.ReactivoId));
    }

    [SkippableFact]
    public async Task CA09_un_reactivo_usado_en_una_evaluacion_no_se_ofrece_ni_se_acepta_en_otra()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("U");
        var r = await CrearEvaluado($"{prefijo}-1");
        var dis = await api.ClienteAsync("it_dis");
        var a = await CrearExamen(dis);
        var b = await CrearExamen(dis);
        Assert.Single((await Disponibles(dis, $"clave={prefijo}")).Items);

        await Seleccionar(dis, a.ExamenId, r.ReactivoId);
        var enB = await Seleccionar(dis, b.ExamenId, r.ReactivoId);

        Assert.Equal(1, Veces(r.ReactivoId));
        Assert.Equal(1, enB.Fallidos);
        Assert.Contains("otra evaluacion vigente", enB.Resultados.Single().Error);
        Assert.Empty((await Disponibles(dis, $"clave={prefijo}")).Items);
        // el mismo reactivo dos veces en la misma evaluación tampoco se duplica
        Assert.Equal(1, (await Seleccionar(dis, a.ExamenId, r.ReactivoId)).Fallidos);
        Assert.Equal(1, Veces(r.ReactivoId));
    }

    [SkippableFact]
    public async Task CA10_al_cancelar_la_evaluacion_sus_reactivos_vuelven_a_la_pantalla_de_seleccion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("C");
        var r = await CrearEvaluado($"{prefijo}-1");
        var dis = await api.ClienteAsync("it_dis");
        var a = await CrearExamen(dis);
        await Seleccionar(dis, a.ExamenId, r.ReactivoId);
        Assert.Empty((await Disponibles(dis, $"clave={prefijo}")).Items);

        Assert.Equal(HttpStatusCode.NoContent, (await dis.PostAsync($"/api/examenes/{a.ExamenId}/cancelar", null)).StatusCode);

        var disponible = Assert.Single((await Disponibles(dis, $"clave={prefijo}")).Items);
        Assert.Equal(0, disponible.VecesUtilizado);
        Assert.Equal(0, Veces(r.ReactivoId));
        var cancelada = (await dis.GetFromJsonAsync<ExamenDetalle>($"/api/examenes/{a.ExamenId}"))!;
        Assert.Equal(4, cancelada.EstatusExamenId);
        Assert.NotNull(cancelada.FechaCancelacion);

        // una cancelada no se vuelve a cancelar, ni se edita, ni admite reactivos; sus reactivos sirven para otra evaluación
        Assert.Equal(HttpStatusCode.Conflict, (await dis.PostAsync($"/api/examenes/{a.ExamenId}/cancelar", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await dis.PutAsJsonAsync($"/api/examenes/{a.ExamenId}", new ExamenActualizacion { Nombre = "x" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await dis.PostAsJsonAsync($"/api/examenes/{a.ExamenId}/estatus", new CambioEstatusExamen { EstatusId = 1 })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await dis.PostAsJsonAsync($"/api/examenes/{a.ExamenId}/reactivos", new SeleccionReactivos { ReactivoIds = [r.ReactivoId] })).StatusCode);
        var b = await CrearExamen(dis);
        Assert.Equal(1, (await Seleccionar(dis, b.ExamenId, r.ReactivoId)).Exitosos);
        Assert.Equal(1, Veces(r.ReactivoId));
    }

    // ---------- Pantalla de selección (RF-18) ----------

    [SkippableFact]
    public async Task RF18_la_pantalla_muestra_solo_reactivos_evaluados_y_no_utilizados_con_filtros_y_orden()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("D");
        var alto = await CrearEvaluado($"{prefijo}-A", 9m, 5);
        var bajo = await CrearEvaluado($"{prefijo}-B", 6m, 2);
        var inactivo = await CrearEvaluado($"{prefijo}-C");
        var capt = await api.ClienteAsync("it_capt1");
        var admin = await api.ClienteAsync("it_admin");
        var registrado = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(clave: $"{prefijo}-D"))).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        var enEvaluacion = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(clave: $"{prefijo}-E"))).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        api.Asignar(enEvaluacion.ReactivoId, "it_juez1");
        Assert.Equal(HttpStatusCode.NoContent, (await admin.PostAsync($"/api/reactivos/{inactivo.ReactivoId}/baja", null)).StatusCode);
        var dis = await api.ClienteAsync("it_dis");

        var todos = await Disponibles(dis, $"clave={prefijo}");
        var porPuntuacion = await Disponibles(dis, $"clave={prefijo}&ordenarPor=puntuacion&descendente=true");
        var puntuacionMinima = await Disponibles(dis, $"clave={prefijo}&puntuacionMin=7");
        var dificultadMaxima = await Disponibles(dis, $"clave={prefijo}&dificultadMax=3");
        var paginado = await Disponibles(dis, $"clave={prefijo}&tamano=1&pagina=2");

        Assert.Equal([alto.ReactivoId, bajo.ReactivoId], todos.Items.Select(i => i.ReactivoId));   // sin registrado, en evaluación ni inactivo
        Assert.Equal(2, todos.Total);
        Assert.Equal(9m, todos.Items[0].PuntuacionPromedio);
        Assert.Equal(5m, todos.Items[0].DificultadPromedio);
        Assert.Equal(1, todos.Items[0].JuecesConcluidos);
        Assert.Equal([alto.ReactivoId, bajo.ReactivoId], porPuntuacion.Items.Select(i => i.ReactivoId));
        Assert.Equal([alto.ReactivoId], puntuacionMinima.Items.Select(i => i.ReactivoId));
        Assert.Equal([bajo.ReactivoId], dificultadMaxima.Items.Select(i => i.ReactivoId));
        Assert.Equal([bajo.ReactivoId], paginado.Items.Select(i => i.ReactivoId));
        Assert.Equal(2, paginado.Total);
        Assert.DoesNotContain(todos.Items, i => i.ReactivoId == registrado.ReactivoId);
        Assert.Equal((HttpStatusCode)422, (await dis.GetAsync("/api/reactivos/disponibles?ordenarPor=contenido")).StatusCode);
    }

    [SkippableFact]
    public async Task El_diseñador_abre_el_contenido_de_un_reactivo_disponible()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearEvaluado(ApiFixture.ClaveUnica("V"));
        var dis = await api.ClienteAsync("it_dis");

        var d = await dis.GetFromJsonAsync<ReactivoDetalle>($"/api/reactivos/{r.ReactivoId}");

        Assert.Equal(r.Descripcion, d!.Descripcion);
        Assert.Equal(3, d.EstatusId);
    }

    // ---------- Quitar, ordenar, editar, estatus ----------

    [SkippableFact]
    public async Task Quitar_un_reactivo_baja_el_contador_y_lo_libera()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("Q");
        var r = await CrearEvaluado($"{prefijo}-1");
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);
        await Seleccionar(dis, examen.ExamenId, r.ReactivoId);

        Assert.Equal(HttpStatusCode.NoContent, (await dis.DeleteAsync($"/api/examenes/{examen.ExamenId}/reactivos/{r.ReactivoId}")).StatusCode);

        Assert.Equal(0, Veces(r.ReactivoId));
        Assert.Single((await Disponibles(dis, $"clave={prefijo}")).Items);
        Assert.Equal(HttpStatusCode.NotFound, (await dis.DeleteAsync($"/api/examenes/{examen.ExamenId}/reactivos/{r.ReactivoId}")).StatusCode);
        Assert.Equal(1, api.Escalar<int>("SELECT COUNT(*) FROM bdr.Bitacora WHERE ReactivoId = @id AND Accion = 'QUITAR_EXAMEN'", new { id = r.ReactivoId }));
    }

    [SkippableFact]
    public async Task Reordenar_exige_el_conjunto_completo_y_lo_registra_en_la_bitacora()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("O");
        var r1 = await CrearEvaluado($"{prefijo}-1");
        var r2 = await CrearEvaluado($"{prefijo}-2");
        var r3 = await CrearEvaluado($"{prefijo}-3");
        var dis = await api.ClienteAsync("it_dis");
        var admin = await api.ClienteAsync("it_admin");
        var examen = await CrearExamen(dis);
        await Seleccionar(dis, examen.ExamenId, r1.ReactivoId, r2.ReactivoId, r3.ReactivoId);

        var r = await dis.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}/orden", new OrdenReactivos { ReactivoIds = [r3.ReactivoId, r1.ReactivoId, r2.ReactivoId] });

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var detalle = (await r.Content.ReadFromJsonAsync<ExamenDetalle>())!;
        Assert.Equal([$"{prefijo}-3", $"{prefijo}-1", $"{prefijo}-2"], detalle.Reactivos.Select(x => x.Clave));
        Assert.Equal(3, api.Escalar<int>("SELECT COUNT(*) FROM bdr.Bitacora WHERE Accion = 'ORDEN_EXAMEN' AND ReactivoId IN (@a, @b, @c)",
            new { a = r1.ReactivoId, b = r2.ReactivoId, c = r3.ReactivoId }));

        // faltan, sobran o se repiten reactivos
        foreach (var ids in new[] { new[] { r1.ReactivoId, r2.ReactivoId }, [r1.ReactivoId, r2.ReactivoId, r3.ReactivoId, 2000000000], [r1.ReactivoId, r1.ReactivoId, r2.ReactivoId] })
            Assert.Equal((HttpStatusCode)422, (await dis.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}/orden", new OrdenReactivos { ReactivoIds = ids.ToList() })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await admin.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}/orden", new OrdenReactivos { ReactivoIds = [r1.ReactivoId] })).StatusCode);
    }

    [SkippableFact]
    public async Task Editar_los_datos_de_la_evaluacion_queda_en_bitacora_y_la_clave_no_cambia()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);

        var r = await dis.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}", new ExamenActualizacion
        {
            Nombre = "Nombre actualizado", Descripcion = "Otra descripción", FechaAplicacion = DateOnly.FromDateTime(DateTime.Today.AddDays(30)),
        });

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var editado = (await r.Content.ReadFromJsonAsync<ExamenDetalle>())!;
        Assert.Equal("Nombre actualizado", editado.Nombre);
        Assert.Equal(examen.Clave, editado.Clave);
        Assert.Equal(DateTime.Today.AddDays(30), editado.FechaAplicacion);
        Assert.Equal(1, api.Escalar<int>(
            "SELECT COUNT(*) FROM bdr.Bitacora WHERE Entidad = 'Examen' AND EntidadId = @id AND Campo = N'Nombre' AND Accion = 'UPDATE' AND ValorNuevo = N'Nombre actualizado' AND UsuarioId = @u",
            new { id = examen.ExamenId, u = api.UsuarioId("it_dis") }));
        Assert.Equal(2, api.Escalar<int>(
            "SELECT COUNT(*) FROM bdr.Bitacora WHERE Entidad = 'Examen' AND EntidadId = @id AND Campo IN (N'Descripcion', N'FechaAplicacion') AND Accion = 'UPDATE'", new { id = examen.ExamenId }));
    }

    [SkippableFact]
    public async Task Las_reglas_de_captura_de_la_evaluacion_se_validan()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var dis = await api.ClienteAsync("it_dis");
        var existente = await CrearExamen(dis);

        foreach (var (nombre, entrada) in new (string, ExamenEntrada)[]
                 {
                     ("sin clave", new() { Clave = " ", Nombre = "n" }),
                     ("clave larga", new() { Clave = new string('X', 31), Nombre = "n" }),
                     ("sin nombre", new() { Clave = ApiFixture.ClaveUnica("EX"), Nombre = "" }),
                     ("nombre largo", new() { Clave = ApiFixture.ClaveUnica("EX"), Nombre = new string('n', 151) }),
                     ("descripción larga", new() { Clave = ApiFixture.ClaveUnica("EX"), Nombre = "n", Descripcion = new string('d', 501) }),
                 })
        {
            var r = await dis.PostAsJsonAsync("/api/examenes", entrada);
            Assert.True(r.StatusCode == (HttpStatusCode)422, $"{nombre}: esperaba 422 y fue {(int)r.StatusCode}");
        }
        var duplicada = await dis.PostAsJsonAsync("/api/examenes", new ExamenEntrada { Clave = existente.Clave, Nombre = "otra" });
        Assert.Equal(HttpStatusCode.Conflict, duplicada.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await dis.GetAsync("/api/examenes/2000000000")).StatusCode);
    }

    [SkippableFact]
    public async Task Estatus_de_la_evaluacion_Borrador_Programado_Aplicado()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r1 = await CrearEvaluado(ApiFixture.ClaveUnica("E"));
        var r2 = await CrearEvaluado(ApiFixture.ClaveUnica("E"));
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);
        Task<HttpResponseMessage> Cambiar(byte e) => dis.PostAsJsonAsync($"/api/examenes/{examen.ExamenId}/estatus", new CambioEstatusExamen { EstatusId = e });

        Assert.Equal((HttpStatusCode)422, (await Cambiar(2)).StatusCode);                   // sin reactivos no se programa
        await Seleccionar(dis, examen.ExamenId, r1.ReactivoId);
        var programada = await Cambiar(2);
        Assert.Equal(HttpStatusCode.OK, programada.StatusCode);
        Assert.Equal("Programado", (await programada.Content.ReadFromJsonAsync<ExamenDetalle>())!.Estatus);
        Assert.Equal(1, (await Seleccionar(dis, examen.ExamenId, r2.ReactivoId)).Exitosos);  // Programado admite reactivos

        Assert.Equal(HttpStatusCode.OK, (await Cambiar(1)).StatusCode);                     // vuelve a Borrador
        Assert.Equal(HttpStatusCode.OK, (await Cambiar(2)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Cambiar(3)).StatusCode);                     // Aplicado
        Assert.Equal(HttpStatusCode.Conflict, (await Cambiar(2)).StatusCode);               // Aplicado no retrocede
        Assert.Equal(HttpStatusCode.Conflict, (await Cambiar(4)).StatusCode);               // cancelar tiene su propio endpoint
        Assert.Equal(HttpStatusCode.Conflict, (await dis.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}", new ExamenActualizacion { Nombre = "x" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await dis.DeleteAsync($"/api/examenes/{examen.ExamenId}/reactivos/{r1.ReactivoId}")).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await dis.PutAsJsonAsync($"/api/examenes/{examen.ExamenId}/orden", new OrdenReactivos { ReactivoIds = [r2.ReactivoId, r1.ReactivoId] })).StatusCode);
    }

    [SkippableFact]
    public async Task Cancelar_una_evaluacion_aplicada_depende_del_parametro()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearEvaluado(ApiFixture.ClaveUnica("P"));
        var dis = await api.ClienteAsync("it_dis");
        var examen = await CrearExamen(dis);
        await Seleccionar(dis, examen.ExamenId, r.ReactivoId);
        await dis.PostAsJsonAsync($"/api/examenes/{examen.ExamenId}/estatus", new CambioEstatusExamen { EstatusId = 2 });
        await dis.PostAsJsonAsync($"/api/examenes/{examen.ExamenId}/estatus", new CambioEstatusExamen { EstatusId = 3 });

        try
        {
            api.Ejecutar("UPDATE bdr.Parametro SET Valor = N'0' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO'");
            Assert.Equal(HttpStatusCode.Conflict, (await dis.PostAsync($"/api/examenes/{examen.ExamenId}/cancelar", null)).StatusCode);
            Assert.Equal(1, Veces(r.ReactivoId));

            api.Ejecutar("UPDATE bdr.Parametro SET Valor = N'1' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO'");
            Assert.Equal(HttpStatusCode.NoContent, (await dis.PostAsync($"/api/examenes/{examen.ExamenId}/cancelar", null)).StatusCode);
            Assert.Equal(0, Veces(r.ReactivoId));
        }
        finally
        {
            api.Ejecutar("UPDATE bdr.Parametro SET Valor = N'0' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO'");   // valor por omision (CU-06)
        }
    }

    // ---------- Consultas ----------

    [SkippableFact]
    public async Task El_listado_de_evaluaciones_filtra_y_pagina()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("L");
        var r = await CrearEvaluado(ApiFixture.ClaveUnica("L"));
        var dis = await api.ClienteAsync("it_dis");
        var admin = await api.ClienteAsync("it_admin");
        var uno = await CrearExamen(dis, $"{prefijo}-1");
        await CrearExamen(dis, $"{prefijo}-2");
        await CrearExamen(dis, $"{prefijo}-3");
        await Seleccionar(dis, uno.ExamenId, r.ReactivoId);
        await dis.PostAsJsonAsync($"/api/examenes/{uno.ExamenId}/estatus", new CambioEstatusExamen { EstatusId = 2 });

        var todas = (await admin.GetFromJsonAsync<Pagina<ExamenResumen>>($"/api/examenes?clave={prefijo}"))!;
        var programadas = (await dis.GetFromJsonAsync<Pagina<ExamenResumen>>($"/api/examenes?clave={prefijo}&estatusId=2"))!;
        var pagina2 = (await dis.GetFromJsonAsync<Pagina<ExamenResumen>>($"/api/examenes?clave={prefijo}&tamano=2&pagina=2"))!;

        Assert.Equal(3, todas.Total);
        Assert.Equal(uno.ExamenId, Assert.Single(programadas.Items).ExamenId);
        Assert.Equal(1, programadas.Items[0].NumReactivos);
        Assert.Single(pagina2.Items);
        Assert.Equal(3, pagina2.Total);
    }

    [SkippableFact]
    public async Task Reactivos_utilizados_muestran_la_evaluacion_vigente_donde_se_usaron()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("X");
        var r1 = await CrearEvaluado($"{prefijo}-1");
        var r2 = await CrearEvaluado($"{prefijo}-2");
        var dis = await api.ClienteAsync("it_dis");
        var admin = await api.ClienteAsync("it_admin");
        var capt = await api.ClienteAsync("it_capt1");
        var vigente = await CrearExamen(dis);
        var cancelada = await CrearExamen(dis);
        await Seleccionar(dis, vigente.ExamenId, r1.ReactivoId);
        await Seleccionar(dis, cancelada.ExamenId, r2.ReactivoId);
        await dis.PostAsync($"/api/examenes/{cancelada.ExamenId}/cancelar", null);

        var vistaAdmin = (await admin.GetFromJsonAsync<Pagina<ReactivoUtilizado>>($"/api/reactivos/utilizados?clave={prefijo}"))!;
        var porExamen = (await dis.GetFromJsonAsync<Pagina<ReactivoUtilizado>>($"/api/reactivos/utilizados?examenId={vigente.ExamenId}"))!;

        var u = Assert.Single(vistaAdmin.Items);                 // la evaluación cancelada ya no cuenta
        Assert.Equal(r1.ReactivoId, u.ReactivoId);
        Assert.Equal(vigente.Clave, u.ExamenClave);
        Assert.Equal("it_dis", u.SeleccionadoPor);
        Assert.Single(porExamen.Items);
        Assert.Equal(HttpStatusCode.Forbidden, (await capt.GetAsync("/api/reactivos/utilizados")).StatusCode);
    }

    // ---------- Concurrencia ----------

    [SkippableFact]
    public async Task Dos_sesiones_que_seleccionan_el_mismo_reactivo_a_la_vez_solo_una_lo_logra()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await CrearEvaluado(ApiFixture.ClaveUnica("K"));
        var dis1 = await api.ClienteAsync("it_dis");
        var dis2 = await api.ClienteAsync("it_dis");
        var a = await CrearExamen(dis1);
        var b = await CrearExamen(dis1);

        var resultados = await Task.WhenAll(
            dis1.PostAsJsonAsync($"/api/examenes/{a.ExamenId}/reactivos", new SeleccionReactivos { ReactivoIds = [r.ReactivoId] }),
            dis2.PostAsJsonAsync($"/api/examenes/{b.ExamenId}/reactivos", new SeleccionReactivos { ReactivoIds = [r.ReactivoId] }));

        Assert.All(resultados, x => Assert.Equal(HttpStatusCode.OK, x.StatusCode));
        var resumenes = await Task.WhenAll(resultados.Select(x => x.Content.ReadFromJsonAsync<ResumenSeleccion>()));
        Assert.Equal(1, resumenes.Sum(x => x!.Exitosos));
        Assert.Equal(1, resumenes.Sum(x => x!.Fallidos));
        Assert.Equal(1, Veces(r.ReactivoId));
        Assert.Equal(1, api.Escalar<int>(
            "SELECT COUNT(*) FROM bdr.ExamenReactivo er JOIN bdr.Examen e ON e.ExamenId = er.ExamenId WHERE er.ReactivoId = @id AND e.EstatusExamenId <> 4",
            new { id = r.ReactivoId }));
    }
}
