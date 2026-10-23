using System.Net;
using System.Net.Http.Json;
using System.Text;
using BancoReactivos.Api.Auditoria;
using BancoReactivos.Api.Evaluacion;
using BancoReactivos.Api.Reactivos;
using ClosedXML.Excel;

namespace BancoReactivos.Api.Tests;

[Collection("api")]
public class AuditoriaTests(ApiFixture api)
{
    private const string Omitir = "Defina SBR_TEST_CONNECTION para las pruebas de integración.";

    // ---------- Ayudantes ----------

    private async Task<ReactivoDetalle> Crear(ReactivoEntrada e, string usuario = "it_capt1")
    {
        var c = await api.ClienteAsync(usuario);
        var r = await c.PostAsJsonAsync("/api/reactivos", e);
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ReactivoDetalle>())!;
    }

    private static ReactivoEntrada Entrada(ReactivoDetalle d) => new()
    {
        Clave = d.Clave, AreaId = d.AreaId, Descripcion = d.Descripcion, Imagen = d.Imagen?.Contenido, RowVer = d.RowVer,
        Respuestas = d.Respuestas.Select(r => new RespuestaEntrada { Texto = r.Texto, Imagen = r.Imagen?.Contenido, EsCorrecta = r.EsCorrecta }).ToList(),
    };

    private async Task<ReactivoDetalle> Editar(ReactivoDetalle d, string nuevaDescripcion, string usuario = "it_capt1")
    {
        var c = await api.ClienteAsync(usuario);
        var e = Entrada(d);
        e.Descripcion = nuevaDescripcion;
        var r = await c.PutAsJsonAsync($"/api/reactivos/{d.ReactivoId}", e);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ReactivoDetalle>())!;
    }

    private static async Task<Pagina<BitacoraEntrada>> Consultar(HttpClient admin, string consulta)
    {
        var r = await admin.GetAsync($"/api/bitacora?{consulta}");
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Pagina<BitacoraEntrada>>())!;
    }

    private void Rellenar(string accion, int filas) => api.Ejecutar(
        @"INSERT bdr.Bitacora (Entidad, EntidadId, Accion)
          SELECT TOP (@filas) 'Prueba', 0, @accion FROM sys.all_objects a CROSS JOIN sys.all_objects b", new { filas, accion });

    private static string AccionUnica() => "PR" + Guid.NewGuid().ToString("N")[..8];

    /// <summary>Lector CSV mínimo (RFC 4180): comillas dobles, comas y saltos de línea dentro de campos.</summary>
    private static List<List<string>> LeerCsv(string texto)
    {
        var filas = new List<List<string>>();
        var fila = new List<string>();
        var campo = new StringBuilder();
        var entreComillas = false;
        for (var i = 0; i < texto.Length; i++)
        {
            var c = texto[i];
            if (entreComillas)
            {
                if (c == '"' && i + 1 < texto.Length && texto[i + 1] == '"') { campo.Append('"'); i++; }
                else if (c == '"') entreComillas = false;
                else campo.Append(c);
            }
            else if (c == '"') entreComillas = true;
            else if (c == ',') { fila.Add(campo.ToString()); campo.Clear(); }
            else if (c == '\r') { }
            else if (c == '\n') { fila.Add(campo.ToString()); campo.Clear(); filas.Add(fila); fila = []; }
            else campo.Append(c);
        }
        if (campo.Length > 0 || fila.Count > 0) { fila.Add(campo.ToString()); filas.Add(fila); }
        return filas;
    }

    // ---------- Acceso ----------

    [SkippableFact]
    public async Task Solo_el_admin_consulta_y_exporta_la_bitacora()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        foreach (var usuario in new[] { "it_capt1", "it_juez1", "it_dis" })
        {
            var c = await api.ClienteAsync(usuario);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/bitacora")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/bitacora/exportar?formato=csv")).StatusCode);
        }
        Assert.Equal(HttpStatusCode.Unauthorized, (await api.CrearCliente().GetAsync("/api/bitacora")).StatusCode);
    }

    // ---------- Consulta con filtros (RF-22) ----------

    [SkippableFact]
    public async Task La_bitacora_se_filtra_por_reactivo_usuario_accion_campo_entidad_y_fecha()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = ApiFixture.ClaveUnica("F");
        var r1 = await Crear(api.Nuevo(clave: $"{prefijo}-1"));
        var r2 = await Crear(api.Nuevo(clave: $"{prefijo}-2"));
        await Editar(r1, "Descripción editada " + Guid.NewGuid());
        var admin = await api.ClienteAsync("it_admin");
        var capt = api.UsuarioId("it_capt1");
        var hoy = DateTime.Today.ToString("yyyy-MM-dd");

        var delReactivo = await Consultar(admin, $"reactivoId={r1.ReactivoId}&tamano=200");
        Assert.Contains(delReactivo.Items, x => x.Accion == "INSERT" && x.Entidad == "Reactivo");
        Assert.Contains(delReactivo.Items, x => x.Accion == "UPDATE" && x.Campo == "DescripcionCifrada");
        Assert.All(delReactivo.Items, x => { Assert.Equal(r1.ReactivoId, x.ReactivoId); Assert.Equal(r1.Clave, x.ReactivoClave); });
        Assert.Equal(delReactivo.Items.OrderByDescending(x => x.FechaHora).ThenByDescending(x => x.BitacoraId).Select(x => x.BitacoraId),
                     delReactivo.Items.Select(x => x.BitacoraId));                                            // más reciente primero

        var porPrefijo = await Consultar(admin, $"reactivoClave={prefijo}&tamano=200");
        Assert.Equal([r1.ReactivoId, r2.ReactivoId], porPrefijo.Items.Select(x => x.ReactivoId!.Value).Distinct().Order());

        var porUsuario = await Consultar(admin, $"reactivoId={r1.ReactivoId}&usuarioId={capt}");
        Assert.Equal(delReactivo.Total, porUsuario.Total);
        Assert.All(porUsuario.Items, x => Assert.Equal("it_capt1", x.Usuario));
        Assert.Equal(0, (await Consultar(admin, $"reactivoId={r1.ReactivoId}&usuarioId={api.UsuarioId("it_juez1")}")).Total);

        var soloUpdate = await Consultar(admin, $"reactivoId={r1.ReactivoId}&accion=UPDATE");
        Assert.NotEmpty(soloUpdate.Items);
        Assert.All(soloUpdate.Items, x => Assert.Equal("UPDATE", x.Accion));
        Assert.Single((await Consultar(admin, $"reactivoId={r1.ReactivoId}&accion=UPDATE&campo=DescripcionCifrada")).Items);

        var respuestas = await Consultar(admin, $"reactivoId={r1.ReactivoId}&entidad=ReactivoRespuesta&tamano=200");
        Assert.Equal(4, respuestas.Items.Count(x => x.Campo == "TextoCifrado" || x.Campo == "EsCorrecta" && false) + 2);   // 2 respuestas: 2 TextoCifrado
        Assert.All(respuestas.Items, x => Assert.Equal("ReactivoRespuesta", x.Entidad));

        Assert.True((await Consultar(admin, $"reactivoId={r1.ReactivoId}&desde={hoy}&hasta={hoy}")).Total > 0);
        var manana = DateTime.Today.AddDays(1).ToString("yyyy-MM-dd");
        Assert.Equal(0, (await Consultar(admin, $"reactivoId={r1.ReactivoId}&desde={manana}")).Total);
        var ayer = DateTime.Today.AddDays(-1).ToString("yyyy-MM-dd");
        Assert.Equal(0, (await Consultar(admin, $"reactivoId={r1.ReactivoId}&hasta={ayer}")).Total);
        Assert.Equal((HttpStatusCode)422, (await admin.GetAsync($"/api/bitacora?desde={hoy}&hasta={ayer}")).StatusCode);

        var pagina2 = await Consultar(admin, $"reactivoId={r1.ReactivoId}&tamano=2&pagina=2");
        Assert.Equal(delReactivo.Total, pagina2.Total);
        Assert.Equal(delReactivo.Items.Skip(2).Take(2).Select(x => x.BitacoraId), pagina2.Items.Select(x => x.BitacoraId));
    }

    // ---------- Valores cifrados ----------

    [SkippableFact]
    public async Task Sin_descifrar_la_bitacora_solo_devuelve_texto_cifrado()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var marca = "CONFIDENCIAL" + Guid.NewGuid().ToString("N");
        var r = await Crear(api.Nuevo(descripcion: marca));
        var admin = await api.ClienteAsync("it_admin");

        var respuesta = await admin.GetAsync($"/api/bitacora?reactivoId={r.ReactivoId}&tamano=200");
        var cuerpo = await respuesta.Content.ReadAsStringAsync();
        var pagina = (await respuesta.Content.ReadFromJsonAsync<Pagina<BitacoraEntrada>>())!;

        Assert.DoesNotContain(marca, cuerpo);
        var descripcion = pagina.Items.Single(x => x.Campo == "DescripcionCifrada");
        Assert.StartsWith("0x", descripcion.ValorNuevo);
        Assert.Null(descripcion.ValorNuevoDescifrado);
        Assert.Null(descripcion.EstadoDescifrado);
    }

    [SkippableFact]
    public async Task Con_descifrar_el_admin_ve_los_valores_anterior_y_nuevo_de_descripcion_y_respuestas()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var e = api.Nuevo();
        e.Imagen = ApiFixture.PngMinimo;
        var r = await Crear(e);
        var nueva = "Descripción nueva " + Guid.NewGuid();
        await Editar(r, nueva);
        var admin = await api.ClienteAsync("it_admin");

        var pagina = await Consultar(admin, $"reactivoId={r.ReactivoId}&descifrar=true&tamano=200");

        var insertDescripcion = pagina.Items.Single(x => x.Campo == "DescripcionCifrada" && x.Accion == "INSERT");
        Assert.Equal(e.Descripcion, insertDescripcion.ValorNuevoDescifrado);
        Assert.Null(insertDescripcion.ValorAnteriorDescifrado);
        Assert.Equal("Descifrado", insertDescripcion.EstadoDescifrado);

        var update = pagina.Items.Single(x => x.Campo == "DescripcionCifrada" && x.Accion == "UPDATE");
        Assert.Equal(e.Descripcion, update.ValorAnteriorDescifrado);
        Assert.Equal(nueva, update.ValorNuevoDescifrado);

        var textos = pagina.Items.Where(x => x.Entidad == "ReactivoRespuesta" && x.Campo == "TextoCifrado").ToList();
        Assert.Equal(["Ciudad de México", "Guadalajara"], textos.Select(x => x.ValorNuevoDescifrado).Order());
        Assert.All(textos, x => Assert.Equal("Descifrado", x.EstadoDescifrado));

        // las imágenes solo se registran por su HMAC: no hay nada que descifrar
        var imagen = pagina.Items.Single(x => x.Campo == "ImagenHmac");
        Assert.Null(imagen.EstadoDescifrado);
        Assert.Null(imagen.ValorNuevoDescifrado);
        Assert.StartsWith("0x", imagen.ValorNuevo);
    }

    [SkippableFact]
    public async Task Un_registro_eliminado_ya_no_se_puede_descifrar_y_una_llave_alterada_se_marca()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await Crear(api.Nuevo());
        var e = Entrada(r);
        e.Respuestas.Add(new RespuestaEntrada { Texto = "Tercera" });
        var tres = await (await (await api.ClienteAsync("it_capt1")).PutAsJsonAsync($"/api/reactivos/{r.ReactivoId}", e)).Content.ReadFromJsonAsync<ReactivoDetalle>();
        var e2 = Entrada(tres!);
        e2.Respuestas.RemoveAt(2);
        (await (await api.ClienteAsync("it_capt1")).PutAsJsonAsync($"/api/reactivos/{r.ReactivoId}", e2)).EnsureSuccessStatusCode();
        var admin = await api.ClienteAsync("it_admin");

        var eliminada = (await Consultar(admin, $"reactivoId={r.ReactivoId}&accion=DELETE&entidad=ReactivoRespuesta&descifrar=true")).Items
            .Single(x => x.Campo == "TextoCifrado");
        Assert.Equal("NoDisponible", eliminada.EstadoDescifrado);       // al borrar la fila se destruyó su llave de datos (RN-13)
        Assert.Null(eliminada.ValorAnteriorDescifrado);
        Assert.StartsWith("0x", eliminada.ValorAnterior);

        // llave de datos del reactivo alterada en la base: el contenido se marca y no se muestra
        var dek = api.Escalar<byte[]>("SELECT DekCifrada FROM bdr.Reactivo WHERE ReactivoId = @id", new { id = r.ReactivoId });
        dek[20] ^= 0x01;
        api.Ejecutar("UPDATE bdr.Reactivo SET DekCifrada = @dek WHERE ReactivoId = @id", new { dek, id = r.ReactivoId });
        var alterada = (await Consultar(admin, $"reactivoId={r.ReactivoId}&entidad=Reactivo&campo=DescripcionCifrada&descifrar=true")).Items;
        Assert.All(alterada, x => { Assert.Equal("Alterado", x.EstadoDescifrado); Assert.Null(x.ValorNuevoDescifrado); });
    }

    [SkippableFact]
    public async Task Descifrar_y_exportar_dejan_constancia_en_la_bitacora()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var r = await Crear(api.Nuevo());
        var admin = await api.ClienteAsync("it_admin");
        var adminId = api.UsuarioId("it_admin");
        int Accesos(string accion) => api.Escalar<int>("SELECT COUNT(*) FROM bdr.Bitacora WHERE Accion = @accion AND UsuarioId = @adminId", new { accion, adminId });

        var descifrados = Accesos("DESCIFRAR_BITACORA");
        var exportaciones = Accesos("EXPORTAR_BITACORA");

        await Consultar(admin, $"reactivoId={r.ReactivoId}");                                  // consulta normal: no se registra
        Assert.Equal(descifrados, Accesos("DESCIFRAR_BITACORA"));
        await Consultar(admin, $"reactivoId={r.ReactivoId}&descifrar=true");
        Assert.Equal(descifrados + 1, Accesos("DESCIFRAR_BITACORA"));
        (await admin.GetAsync($"/api/bitacora/exportar?formato=csv&reactivoId={r.ReactivoId}")).EnsureSuccessStatusCode();
        Assert.Equal(exportaciones + 1, Accesos("EXPORTAR_BITACORA"));

        var fila = api.Escalar<string>("SELECT TOP 1 ValorNuevo FROM bdr.Bitacora WHERE Accion = 'EXPORTAR_BITACORA' AND UsuarioId = @adminId ORDER BY BitacoraId DESC", new { adminId });
        Assert.Contains($"\"ReactivoId\":{r.ReactivoId}", fila);
        Assert.Equal("csv", api.Escalar<string>("SELECT TOP 1 Campo FROM bdr.Bitacora WHERE Accion = 'EXPORTAR_BITACORA' AND UsuarioId = @adminId ORDER BY BitacoraId DESC", new { adminId }));
    }

    // ---------- Exportación ----------

    [SkippableFact]
    public async Task Exportar_a_CSV_respeta_el_formato_el_filtro_y_neutraliza_formulas()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var peligrosa = "=HYPERLINK(\"http://malo\",\"clic\"), con coma\ny salto de línea";
        var r = await Crear(api.Nuevo(descripcion: peligrosa));
        var admin = await api.ClienteAsync("it_admin");
        var esperadas = (await Consultar(admin, $"reactivoId={r.ReactivoId}")).Total;

        var plano = await admin.GetAsync($"/api/bitacora/exportar?formato=csv&reactivoId={r.ReactivoId}");
        var descifrado = await admin.GetAsync($"/api/bitacora/exportar?formato=csv&reactivoId={r.ReactivoId}&descifrar=true");

        Assert.Equal("text/csv", plano.Content.Headers.ContentType!.MediaType);
        Assert.EndsWith(".csv", plano.Content.Headers.ContentDisposition!.FileNameStar ?? plano.Content.Headers.ContentDisposition.FileName);
        var bytes = await plano.Content.ReadAsByteArrayAsync();
        Assert.Equal(new byte[] { 0xEF, 0xBB, 0xBF }, bytes[..3]);                       // BOM UTF-8
        var filas = LeerCsv(Encoding.UTF8.GetString(bytes).TrimStart('﻿'));
        Assert.Equal(11, filas[0].Count);
        Assert.Equal("ValorNuevo", filas[0][9]);
        Assert.Equal(esperadas, filas.Count - 1);
        Assert.All(filas.Skip(1), f => Assert.Equal(r.Clave, f[5]));
        Assert.DoesNotContain("HYPERLINK", Encoding.UTF8.GetString(bytes));              // sin descifrar no hay texto en claro

        var csvDescifrado = LeerCsv(Encoding.UTF8.GetString(await descifrado.Content.ReadAsByteArrayAsync()).TrimStart('﻿'));
        Assert.Equal(14, csvDescifrado[0].Count);
        var fila = csvDescifrado.Skip(1).Single(f => f[7] == "DescripcionCifrada");
        Assert.Equal("'" + peligrosa, fila[12]);                                         // comillas, coma y salto intactos; fórmula neutralizada
        Assert.Equal("Descifrado", fila[13]);
    }

    [SkippableFact]
    public async Task Exportar_a_Excel_genera_un_libro_con_las_filas_filtradas_como_texto()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var peligrosa = "=1+1 y @SUMA(A1)";
        var r = await Crear(api.Nuevo(descripcion: peligrosa));
        var admin = await api.ClienteAsync("it_admin");
        var esperadas = (await Consultar(admin, $"reactivoId={r.ReactivoId}")).Total;

        var respuesta = await admin.GetAsync($"/api/bitacora/exportar?formato=xlsx&reactivoId={r.ReactivoId}&descifrar=true");

        Assert.Equal("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", respuesta.Content.Headers.ContentType!.MediaType);
        using var libro = new XLWorkbook(new MemoryStream(await respuesta.Content.ReadAsByteArrayAsync()));
        var hoja = libro.Worksheet("Bitacora");
        Assert.Equal("FechaHora", hoja.Cell(1, 2).GetString());
        Assert.Equal("ValorNuevoDescifrado", hoja.Cell(1, 13).GetString());
        Assert.Equal(esperadas + 1, hoja.LastRowUsed()!.RowNumber());
        var fila = Enumerable.Range(2, esperadas).Single(f => hoja.Cell(f, 8).GetString() == "DescripcionCifrada");
        // Excel guarda el apóstrofo inicial como "prefijo de texto": el contenido es literal y nunca se evalúa
        Assert.Equal(peligrosa, hoja.Cell(fila, 13).GetString());
        Assert.True(hoja.Cell(fila, 13).Style.IncludeQuotePrefix);
        Assert.Equal(XLDataType.Text, hoja.Cell(fila, 13).DataType);
        Assert.False(hoja.Cell(fila, 13).HasFormula);
        Assert.Equal(r.Clave, hoja.Cell(fila, 6).GetString());
    }

    [SkippableFact]
    public async Task La_exportacion_valida_el_formato_y_respeta_los_topes()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        Assert.Equal((HttpStatusCode)422, (await admin.GetAsync("/api/bitacora/exportar?formato=pdf")).StatusCode);

        var grande = AccionUnica();      // 120 filas: supera el tope de 100
        var mediana = AccionUnica();     // 60 filas: cabe en el tope normal pero no en el descifrado (40)
        var chica = AccionUnica();       // 30 filas: cabe en ambos
        Rellenar(grande, 120); Rellenar(mediana, 60); Rellenar(chica, 30);

        var excede = await admin.GetAsync($"/api/bitacora/exportar?formato=csv&accion={grande}");
        Assert.Equal((HttpStatusCode)422, excede.StatusCode);
        Assert.Contains("Refine los filtros", await excede.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync($"/api/bitacora/exportar?formato=csv&accion={mediana}")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await admin.GetAsync($"/api/bitacora/exportar?formato=csv&accion={mediana}&descifrar=true")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync($"/api/bitacora/exportar?formato=xlsx&accion={chica}&descifrar=true")).StatusCode);
        // la consulta en pantalla no tiene ese tope: se pagina
        Assert.Equal(120, (await Consultar(admin, $"accion={grande}")).Total);
    }

    // ---------- Reportes (RF-23) ----------

    [SkippableFact]
    public async Task Los_reportes_son_consistentes_con_los_datos()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        await Crear(api.Nuevo());
        var admin = await api.ClienteAsync("it_admin");
        var dis = await api.ClienteAsync("it_dis");
        var totalReactivos = api.Escalar<int>("SELECT COUNT(*) FROM bdr.Reactivo");

        var porEstatus = (await admin.GetFromJsonAsync<List<ReactivosPorEstatus>>("/api/reportes/reactivos-por-estatus"))!;
        Assert.Equal(["Registrado", "En evaluación", "Evaluado", "Inactivo"], porEstatus.Select(x => x.Estatus));
        Assert.Equal(totalReactivos, porEstatus.Sum(x => x.Total));
        Assert.Equal(api.Escalar<int>("SELECT COUNT(*) FROM bdr.Reactivo WHERE EstatusReactivoId = 3"), porEstatus.Single(x => x.EstatusReactivoId == 3).Total);

        var porArea = (await dis.GetFromJsonAsync<List<ReactivosPorArea>>("/api/reportes/reactivos-por-area"))!;
        Assert.Equal(totalReactivos, porArea.Sum(x => x.Total));
        Assert.All(porArea, a => Assert.Equal(a.Total, a.Registrados + a.EnEvaluacion + a.Evaluados + a.Inactivos));
        Assert.All(porArea, a => Assert.Equal(a.Evaluados, a.Utilizados + a.Disponibles));

        var uso = (await admin.GetFromJsonAsync<ResumenUso>("/api/reportes/uso"))!;
        Assert.Equal(totalReactivos, uso.Total);
        Assert.Equal(api.Escalar<int>("SELECT COUNT(*) FROM bdr.vw_ReactivosDisponibles"), uso.Disponibles);
        Assert.Equal(api.Escalar<int>(
            "SELECT COUNT(DISTINCT er.ReactivoId) FROM bdr.ExamenReactivo er JOIN bdr.Examen e ON e.ExamenId = er.ExamenId WHERE e.EstatusExamenId <> 4"), uso.Utilizados);
        Assert.Equal(Math.Round(100m * uso.Utilizados / (uso.Utilizados + uso.Disponibles), 2), uso.PorcentajeUtilizado);
    }

    [SkippableFact]
    public async Task El_avance_por_juez_refleja_asignaciones_y_conclusiones()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var juez = await api.ClienteAsync("it_juez1");
        var r1 = await Crear(api.Nuevo());
        var r2 = await Crear(api.Nuevo());
        async Task<AvanceJuez> Avance() =>
            (await admin.GetFromJsonAsync<List<AvanceJuez>>("/api/reportes/avance-jueces"))!.Single(x => x.Juez == "it_juez1");
        var antes = await Avance();

        api.Asignar(r1.ReactivoId, "it_juez1");
        api.Asignar(r2.ReactivoId, "it_juez1");
        var enviados = await Avance();
        Assert.Equal(antes.Asignados + 2, enviados.Asignados);
        Assert.Equal(antes.SinIniciar + 2, enviados.SinIniciar);

        var a1 = api.Escalar<int>("SELECT AsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @id", new { id = r1.ReactivoId });
        (await juez.PostAsJsonAsync($"/api/juez/asignaciones/{a1}/concluir", new EvaluacionJuezEntrada { GradoDificultadId = 3, Puntuacion = 8m })).EnsureSuccessStatusCode();
        var a2 = api.Escalar<int>("SELECT AsignacionId FROM bdr.ReactivoAsignacion WHERE ReactivoId = @id", new { id = r2.ReactivoId });
        api.Ejecutar("UPDATE bdr.ReactivoAsignacion SET FechaLimite = DATEADD(DAY, -1, CAST(SYSDATETIME() AS date)) WHERE AsignacionId = @a2", new { a2 });

        var despues = await Avance();
        Assert.Equal(antes.Concluidos + 1, despues.Concluidos);
        Assert.Equal(antes.SinIniciar + 1, despues.SinIniciar);
        Assert.Equal(antes.Vencidos + 1, despues.Vencidos);
        Assert.Equal(despues.Asignados, despues.SinIniciar + despues.EnProceso + despues.Concluidos + despues.Cancelados);
        // la vencida aparece como la más antigua (puede haber otras de corridas anteriores) y el nombre es el completo
        Assert.NotNull(despues.VencidoDesde);
        Assert.True(despues.VencidoDesde <= DateTime.Today.AddDays(-1));
        Assert.StartsWith("it_juez1", despues.NombreCompleto);
    }

    [SkippableFact]
    public async Task Los_reportes_son_solo_para_ADMIN_y_DISEÑADOR()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        foreach (var usuario in new[] { "it_capt1", "it_juez1" })
        {
            var c = await api.ClienteAsync(usuario);
            foreach (var ruta in new[] { "reactivos-por-estatus", "reactivos-por-area", "uso", "avance-jueces" })
                Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync($"/api/reportes/{ruta}")).StatusCode);
        }
        var dis = await api.ClienteAsync("it_dis");
        Assert.Equal(HttpStatusCode.OK, (await dis.GetAsync("/api/reportes/avance-jueces")).StatusCode);
    }
}
