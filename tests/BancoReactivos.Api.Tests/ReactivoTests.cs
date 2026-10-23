using System.Net.Http.Json;
using System.Net;
using System.Text;
using BancoReactivos.Api.Reactivos;
using Microsoft.AspNetCore.Mvc;

namespace BancoReactivos.Api.Tests;

[Collection("api")]
public class ReactivoTests(ApiFixture api)
{
    private const string Omitir = "Defina SBR_TEST_CONNECTION para las pruebas de integración.";

    private static async Task<ReactivoDetalle> Leer(HttpResponseMessage r) =>
        (await r.Content.ReadFromJsonAsync<ReactivoDetalle>())!;

    private async Task<ReactivoDetalle> Crear(HttpClient c, ReactivoEntrada e)
    {
        var r = await c.PostAsJsonAsync("/api/reactivos", e);
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return await Leer(r);
    }

    private static ReactivoEntrada Entrada(ReactivoDetalle d) => new()
    {
        Clave = d.Clave, AreaId = d.AreaId, Descripcion = d.Descripcion, Imagen = d.Imagen?.Contenido, RowVer = d.RowVer,
        Respuestas = d.Respuestas.Select(r => new RespuestaEntrada { Texto = r.Texto, Imagen = r.Imagen?.Contenido, EsCorrecta = r.EsCorrecta }).ToList(),
    };

    private static async Task<ProblemDetails> Problema(HttpResponseMessage r) =>
        (await r.Content.ReadFromJsonAsync<ProblemDetails>())!;

    // ---------- Alta y cifrado ----------

    [SkippableFact]
    public async Task CU01_alta_y_lectura_devuelven_el_contenido_descifrado()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var e = api.Nuevo();
        e.Imagen = ApiFixture.PngMinimo;
        e.Respuestas[1].Texto = null;                      // respuesta con solo imagen (CA-13)
        e.Respuestas[1].Imagen = ApiFixture.PngMinimo;

        var creado = await Crear(capt, e);
        var leido = await Leer(await capt.GetAsync($"/api/reactivos/{creado.ReactivoId}"));

        Assert.Equal(e.Descripcion, leido.Descripcion);
        Assert.Equal(1, leido.EstatusId);
        Assert.Equal(api.UsuarioId("it_capt1"), leido.CreadoPorUsuarioId);
        Assert.Equal("image/png", leido.Imagen!.TipoMime);
        Assert.Equal(ApiFixture.PngMinimo, leido.Imagen.Contenido);
        Assert.Equal(["Ciudad de México", null], leido.Respuestas.Select(r => r.Texto));
        Assert.Equal(ApiFixture.PngMinimo, leido.Respuestas[1].Imagen!.Contenido);
        Assert.True(leido.Respuestas[0].EsCorrecta);
        Assert.False(string.IsNullOrEmpty(leido.RowVer));
    }

    // ---------- Clave sugerida para el alta ----------

    private sealed record SiguienteClaveDto(string? Clave);

    private static string PrefijoUnico() => "S" + Guid.NewGuid().ToString("N")[..8];

    [SkippableFact]
    public async Task La_clave_sugerida_sale_del_reactivo_mas_reciente_de_todo_el_banco()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = PrefijoUnico();
        await Crear(await api.ClienteAsync("it_capt2"), api.Nuevo(clave: $"{prefijo}-009"));

        // it_capt1 no ve el reactivo de it_capt2, pero la clave es única en todo el banco (RN-01).
        var capt1 = await api.ClienteAsync("it_capt1");
        var r = await capt1.GetFromJsonAsync<SiguienteClaveDto>("/api/reactivos/siguiente-clave");

        Assert.Equal($"{prefijo}-010", r!.Clave);
    }

    [SkippableFact]
    public async Task La_clave_sugerida_salta_las_que_ya_estan_ocupadas()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = PrefijoUnico();
        await Crear(await api.ClienteAsync("it_capt2"), api.Nuevo(clave: $"{prefijo}-012"));
        var capt1 = await api.ClienteAsync("it_capt1");
        await Crear(capt1, api.Nuevo(clave: $"{prefijo}-011"));       // el más reciente; su siguiente (012) ya existe

        var r = await capt1.GetFromJsonAsync<SiguienteClaveDto>("/api/reactivos/siguiente-clave");

        Assert.Equal($"{prefijo}-013", r!.Clave);
    }

    [SkippableFact]
    public async Task La_clave_sugerida_acepta_el_alta_sin_conflicto()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = PrefijoUnico();
        var capt = await api.ClienteAsync("it_capt1");
        await Crear(capt, api.Nuevo(clave: $"{prefijo}-001"));

        var sugerida = (await capt.GetFromJsonAsync<SiguienteClaveDto>("/api/reactivos/siguiente-clave"))!.Clave;
        var creado = await Crear(capt, api.Nuevo(clave: sugerida));    // usar la sugerida no choca con ninguna clave existente

        Assert.Equal($"{prefijo}-002", creado.Clave);
    }

    private sealed record ClaveDisponibleDto(bool Disponible);

    [SkippableFact]
    public async Task La_clave_disponible_revisa_todo_el_banco()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var prefijo = PrefijoUnico();
        await Crear(await api.ClienteAsync("it_capt2"), api.Nuevo(clave: $"{prefijo}-001"));
        var capt1 = await api.ClienteAsync("it_capt1");

        var ocupada = await capt1.GetFromJsonAsync<ClaveDisponibleDto>($"/api/reactivos/clave-disponible?clave={prefijo}-001");
        var libre = await capt1.GetFromJsonAsync<ClaveDisponibleDto>($"/api/reactivos/clave-disponible?clave={prefijo}-002");

        Assert.False(ocupada!.Disponible);
        Assert.True(libre!.Disponible);
    }

    [SkippableTheory]
    [InlineData("it_juez1")]
    [InlineData("it_dis")]
    public async Task Solo_administrador_y_capturista_consultan_la_clave_disponible(string usuario)
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var cliente = await api.ClienteAsync(usuario);

        var r = await cliente.GetAsync("/api/reactivos/clave-disponible?clave=X");

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [SkippableTheory]
    [InlineData("it_juez1")]
    [InlineData("it_dis")]
    public async Task Solo_administrador_y_capturista_piden_la_clave_sugerida(string usuario)
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var cliente = await api.ClienteAsync(usuario);

        var r = await cliente.GetAsync("/api/reactivos/siguiente-clave");

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [SkippableFact]
    public async Task CA11_la_base_de_datos_solo_contiene_contenido_cifrado()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var marca = "SECRETO" + Guid.NewGuid().ToString("N");
        var e = api.Nuevo(descripcion: marca);
        e.Respuestas[0].Texto = "RESP-" + marca;
        e.Imagen = ApiFixture.PngMinimo;
        var creado = await Crear(capt, e);

        var desc = api.Escalar<byte[]>("SELECT DescripcionCifrada FROM bdr.Reactivo WHERE ReactivoId = @id", new { id = creado.ReactivoId });
        var img = api.Escalar<byte[]>("SELECT ImagenCifrada FROM bdr.Reactivo WHERE ReactivoId = @id", new { id = creado.ReactivoId });
        var txt = api.Escalar<byte[]>("SELECT TextoCifrado FROM bdr.ReactivoRespuesta WHERE ReactivoId = @id AND Orden = 1", new { id = creado.ReactivoId });

        Assert.True(desc.AsSpan().IndexOf(Encoding.UTF8.GetBytes(marca)) < 0);
        Assert.True(txt.AsSpan().IndexOf(Encoding.UTF8.GetBytes(marca)) < 0);
        Assert.True(img.AsSpan().IndexOf(ApiFixture.PngMinimo.AsSpan(0, 8)) < 0);   // ni la firma PNG
        Assert.Equal(1 + 12 + Encoding.UTF8.GetByteCount(marca) + 16, desc.Length);
    }

    [SkippableFact]
    public async Task La_bitacora_registra_al_usuario_autenticado_como_autor_del_cambio()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");

        var creado = await Crear(capt, api.Nuevo());

        var usuario = api.Escalar<int?>(
            "SELECT TOP 1 UsuarioId FROM bdr.Bitacora WHERE ReactivoId = @id AND Entidad = 'Reactivo' AND Accion = 'INSERT'",
            new { id = creado.ReactivoId });
        Assert.Equal(api.UsuarioId("it_capt1"), usuario);
        Assert.Equal(2, api.Escalar<int>(
            "SELECT COUNT(DISTINCT EntidadId) FROM bdr.Bitacora WHERE ReactivoId = @id AND Entidad = 'ReactivoRespuesta' AND UsuarioId = @u",
            new { id = creado.ReactivoId, u = api.UsuarioId("it_capt1") }));
    }

    [SkippableFact]
    public async Task CA12_si_el_contenido_se_altera_en_la_base_no_se_muestra()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var marca = "ALTERADO" + Guid.NewGuid().ToString("N");
        var creado = await Crear(capt, api.Nuevo(descripcion: marca));
        var bytes = api.Escalar<byte[]>("SELECT DescripcionCifrada FROM bdr.Reactivo WHERE ReactivoId = @id", new { id = creado.ReactivoId });
        bytes[bytes.Length / 2] ^= 0x01;
        api.Ejecutar("UPDATE bdr.Reactivo SET DescripcionCifrada = @bytes WHERE ReactivoId = @id", new { bytes, id = creado.ReactivoId });

        var r = await capt.GetAsync($"/api/reactivos/{creado.ReactivoId}");

        Assert.Equal(HttpStatusCode.InternalServerError, r.StatusCode);
        var cuerpo = await r.Content.ReadAsStringAsync();
        Assert.Contains("Contenido alterado", cuerpo);
        Assert.DoesNotContain(marca, cuerpo);
    }

    // ---------- Validación ----------

    [SkippableFact]
    public async Task CA01_clave_duplicada_se_rechaza()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var e = api.Nuevo();
        await Crear(capt, e);

        var r = await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(clave: e.Clave));

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [SkippableFact]
    public async Task Las_reglas_de_captura_se_validan_con_422()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");

        var unaRespuesta = api.Nuevo(); unaRespuesta.Respuestas.RemoveAt(1);
        var sinCorrecta = api.Nuevo(); sinCorrecta.Respuestas[0].EsCorrecta = false;
        var vacia = api.Nuevo(); vacia.Respuestas[1].Texto = " "; vacia.Respuestas[1].Imagen = null;           // CA-13
        var imagenFalsa = api.Nuevo(); imagenFalsa.Imagen = Encoding.UTF8.GetBytes("no soy una imagen");
        var imagenGrande = api.Nuevo(); imagenGrande.Imagen = [.. ApiFixture.PngMinimo, .. new byte[5 * 1024 * 1024]];
        var sinDescripcion = api.Nuevo(descripcion: "  ");
        var sinClave = api.Nuevo(); sinClave.Clave = "";
        var claveLarga = api.Nuevo(clave: new string('X', 31));
        var areaInvalida = api.Nuevo(); areaInvalida.AreaId = 999999;

        foreach (var (nombre, e) in new[]
                 {
                     ("una respuesta", unaRespuesta), ("sin correcta", sinCorrecta), ("respuesta vacía", vacia),
                     ("imagen falsa", imagenFalsa), ("imagen de más de 5 MB", imagenGrande), ("sin descripción", sinDescripcion),
                     ("sin clave", sinClave), ("clave larga", claveLarga), ("área inexistente", areaInvalida),
                 })
        {
            var r = await capt.PostAsJsonAsync("/api/reactivos", e);
            Assert.True(r.StatusCode == (HttpStatusCode)422, $"{nombre}: esperaba 422 y fue {(int)r.StatusCode}");
        }
    }

    [SkippableFact]
    public async Task Una_respuesta_con_solo_imagen_se_acepta_y_sin_texto_ni_imagen_se_rechaza_CA13()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var soloImagen = api.Nuevo();
        soloImagen.Respuestas[1] = new RespuestaEntrada { Imagen = ApiFixture.PngMinimo };
        var vacia = api.Nuevo();
        vacia.Respuestas[1] = new RespuestaEntrada();

        Assert.Equal(HttpStatusCode.Created, (await capt.PostAsJsonAsync("/api/reactivos", soloImagen)).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await capt.PostAsJsonAsync("/api/reactivos", vacia)).StatusCode);
    }

    // ---------- Autorización por rol y por pertenencia ----------

    [SkippableFact]
    public async Task Solo_ADMIN_y_CAPT_pueden_registrar_reactivos()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        foreach (var usuario in new[] { "it_juez1", "it_dis" })
        {
            var c = await api.ClienteAsync(usuario);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.PostAsJsonAsync("/api/reactivos", api.Nuevo())).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/reactivos")).StatusCode);
        }
        var admin = await api.ClienteAsync("it_admin");
        Assert.Equal(HttpStatusCode.Created, (await admin.PostAsJsonAsync("/api/reactivos", api.Nuevo())).StatusCode);
    }

    [SkippableFact]
    public async Task CA03_un_juez_solo_abre_los_reactivos_que_le_fueron_asignados()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var juez1 = await api.ClienteAsync("it_juez1");
        var juez2 = await api.ClienteAsync("it_juez2");
        var creado = await Crear(capt, api.Nuevo());
        var url = $"/api/reactivos/{creado.ReactivoId}";

        Assert.Equal(HttpStatusCode.Forbidden, (await juez1.GetAsync(url)).StatusCode);   // sin asignación

        api.Asignar(creado.ReactivoId, "it_juez1");

        Assert.Equal(HttpStatusCode.OK, (await juez1.GetAsync(url)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await juez2.GetAsync(url)).StatusCode);   // otro juez
    }

    [SkippableFact]
    public async Task Un_capturista_solo_ve_los_reactivos_que_captura_y_el_admin_todos()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt1 = await api.ClienteAsync("it_capt1");
        var capt2 = await api.ClienteAsync("it_capt2");
        var admin = await api.ClienteAsync("it_admin");
        var propio = await Crear(capt1, api.Nuevo());

        Assert.Equal(HttpStatusCode.Forbidden, (await capt2.GetAsync($"/api/reactivos/{propio.ReactivoId}")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync($"/api/reactivos/{propio.ReactivoId}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await admin.GetAsync("/api/reactivos/2000000000")).StatusCode);
    }

    [SkippableFact]
    public async Task El_diseñador_solo_abre_reactivos_evaluados()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var dis = await api.ClienteAsync("it_dis");
        var creado = await Crear(capt, api.Nuevo());
        var url = $"/api/reactivos/{creado.ReactivoId}";

        Assert.Equal(HttpStatusCode.Forbidden, (await dis.GetAsync(url)).StatusCode);   // Registrado
        api.Asignar(creado.ReactivoId, "it_juez1");
        Assert.Equal(HttpStatusCode.Forbidden, (await dis.GetAsync(url)).StatusCode);   // En evaluación
        api.Evaluar(creado.ReactivoId, "it_juez1");
        Assert.Equal(HttpStatusCode.OK, (await dis.GetAsync(url)).StatusCode);          // Evaluado
    }

    // ---------- Edición ----------

    [SkippableFact]
    public async Task Editar_cambia_el_contenido_y_la_bitacora_registra_solo_lo_modificado()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var creado = await Crear(capt, api.Nuevo());
        var antesResp = api.Escalar<int>("SELECT COUNT(*) FROM bdr.Bitacora WHERE ReactivoId = @id AND Entidad = 'ReactivoRespuesta' AND Accion = 'UPDATE'", new { id = creado.ReactivoId });

        var e = Entrada(creado);
        e.Descripcion = "Descripción modificada " + Guid.NewGuid();
        var r = await capt.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var editado = await Leer(r);
        Assert.Equal(e.Descripcion, editado.Descripcion);
        Assert.NotEqual(creado.RowVer, editado.RowVer);
        // las respuestas no cambiaron: no se vuelven a cifrar ni a registrar
        Assert.Equal(antesResp, api.Escalar<int>("SELECT COUNT(*) FROM bdr.Bitacora WHERE ReactivoId = @id AND Entidad = 'ReactivoRespuesta' AND Accion = 'UPDATE'", new { id = creado.ReactivoId }));
        // CA-14: una fila con valor anterior y nuevo cifrados, a nombre del usuario
        var fila = api.Escalar<int>(
            @"SELECT COUNT(*) FROM bdr.Bitacora WHERE ReactivoId = @id AND Campo = N'DescripcionCifrada' AND Accion = 'UPDATE'
                AND ValorAnterior LIKE '0x%' AND ValorNuevo LIKE '0x%' AND UsuarioId = @u",
            new { id = creado.ReactivoId, u = api.UsuarioId("it_capt1") });
        Assert.Equal(1, fila);
    }

    [SkippableFact]
    public async Task Editar_respuestas_agrega_modifica_y_elimina()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var creado = await Crear(capt, api.Nuevo());

        var e = Entrada(creado);
        e.Respuestas[1].Texto = "Monterrey (corregida)";
        e.Respuestas.Add(new RespuestaEntrada { Texto = "Puebla" });
        var tres = await Leer(await capt.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e));
        Assert.Equal(["Ciudad de México", "Monterrey (corregida)", "Puebla"], tres.Respuestas.Select(r => r.Texto));

        var e2 = Entrada(tres);
        e2.Respuestas.RemoveAt(2);
        var dos = await Leer(await capt.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e2));
        Assert.Equal(["Ciudad de México", "Monterrey (corregida)"], dos.Respuestas.Select(r => r.Texto));
    }

    [SkippableFact]
    public async Task Edicion_con_version_vencida_se_rechaza_409()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var admin = await api.ClienteAsync("it_admin");
        var creado = await Crear(capt, api.Nuevo());

        var e1 = Entrada(creado); e1.Descripcion = "Primera edición " + Guid.NewGuid();
        var e2 = Entrada(creado); e2.Descripcion = "Segunda edición " + Guid.NewGuid();   // misma RowVer leída

        Assert.Equal(HttpStatusCode.OK, (await capt.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e1)).StatusCode);
        var r = await admin.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e2);

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
        Assert.Contains("modificado por otro usuario", (await Problema(r)).Detail);
    }

    [SkippableFact]
    public async Task Solo_se_edita_segun_el_estatus_y_la_pertenencia()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt1 = await api.ClienteAsync("it_capt1");
        var capt2 = await api.ClienteAsync("it_capt2");
        var creado = await Crear(capt1, api.Nuevo());
        var e = Entrada(creado); e.Descripcion = "Intento ajeno";

        Assert.Equal(HttpStatusCode.Forbidden, (await capt2.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e)).StatusCode);

        api.Asignar(creado.ReactivoId, "it_juez1");                       // En evaluación: lo editan los jueces
        var enEvaluacion = Entrada(await Leer(await capt1.GetAsync($"/api/reactivos/{creado.ReactivoId}")));
        Assert.Equal(HttpStatusCode.Conflict, (await capt1.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", enEvaluacion)).StatusCode);

        api.Evaluar(creado.ReactivoId, "it_juez1");                       // Evaluado: el CAPT ya no, solo el ADMIN
        var evaluado = Entrada(await Leer(await capt1.GetAsync($"/api/reactivos/{creado.ReactivoId}")));
        Assert.Equal(HttpStatusCode.Conflict, (await capt1.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", evaluado)).StatusCode);
    }

    [SkippableFact]
    public async Task RN12_el_admin_edita_un_reactivo_evaluado_y_abre_un_nuevo_ciclo()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var admin = await api.ClienteAsync("it_admin");
        var creado = await Crear(capt, api.Nuevo());
        api.Asignar(creado.ReactivoId, "it_juez1");
        api.Evaluar(creado.ReactivoId, "it_juez1");
        var evaluado = await Leer(await admin.GetAsync($"/api/reactivos/{creado.ReactivoId}"));
        Assert.Equal(3, evaluado.EstatusId);

        var e = Entrada(evaluado); e.Descripcion = "Contenido corregido " + Guid.NewGuid();
        var nuevo = await Leer(await admin.PutAsJsonAsync($"/api/reactivos/{creado.ReactivoId}", e));

        Assert.Equal(1, nuevo.EstatusId);
        Assert.Equal(2, nuevo.CicloActual);
    }

    // ---------- Baja lógica ----------

    [SkippableFact]
    public async Task Baja_logica_segun_el_rol_y_el_estatus()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt1 = await api.ClienteAsync("it_capt1");
        var capt2 = await api.ClienteAsync("it_capt2");
        var admin = await api.ClienteAsync("it_admin");
        var propio = await Crear(capt1, api.Nuevo());
        var enEvaluacion = await Crear(capt1, api.Nuevo());
        api.Asignar(enEvaluacion.ReactivoId, "it_juez1");

        Assert.Equal(HttpStatusCode.Forbidden, (await capt2.PostAsync($"/api/reactivos/{propio.ReactivoId}/baja", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsync($"/api/reactivos/{enEvaluacion.ReactivoId}/baja", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await capt1.PostAsync($"/api/reactivos/{propio.ReactivoId}/baja", null)).StatusCode);

        Assert.Equal(4, (await Leer(await admin.GetAsync($"/api/reactivos/{propio.ReactivoId}"))).EstatusId);
        // Inactivo: solo consulta
        var e = Entrada(await Leer(await admin.GetAsync($"/api/reactivos/{propio.ReactivoId}")));
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PutAsJsonAsync($"/api/reactivos/{propio.ReactivoId}", e)).StatusCode);
    }

    // ---------- Consulta ----------

    [SkippableFact]
    public async Task Listado_filtra_pagina_y_respeta_la_pertenencia()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt1 = await api.ClienteAsync("it_capt1");
        var capt2 = await api.ClienteAsync("it_capt2");
        var admin = await api.ClienteAsync("it_admin");
        var prefijo = ApiFixture.ClaveUnica("L");
        for (var i = 1; i <= 3; i++) await Crear(capt1, api.Nuevo(clave: $"{prefijo}-{i}"));
        await Crear(capt2, api.Nuevo(clave: $"{prefijo}-X"));

        var pagina1 = (await admin.GetFromJsonAsync<Pagina<ReactivoResumen>>($"/api/reactivos?clave={prefijo}&tamano=3&pagina=1"))!;
        var pagina2 = (await admin.GetFromJsonAsync<Pagina<ReactivoResumen>>($"/api/reactivos?clave={prefijo}&tamano=3&pagina=2"))!;
        var propios = (await capt1.GetFromJsonAsync<Pagina<ReactivoResumen>>($"/api/reactivos?clave={prefijo}"))!;
        var filtrado = (await admin.GetFromJsonAsync<Pagina<ReactivoResumen>>($"/api/reactivos?clave={prefijo}&estatusId=2"))!;

        Assert.Equal(4, pagina1.Total);
        Assert.Equal([$"{prefijo}-1", $"{prefijo}-2", $"{prefijo}-3"], pagina1.Items.Select(i => i.Clave));
        Assert.Equal([$"{prefijo}-X"], pagina2.Items.Select(i => i.Clave));
        Assert.Equal(3, propios.Total);                       // capt1 no ve el de capt2
        Assert.Equal(0, filtrado.Total);                      // ninguno está En evaluación
    }

    [SkippableFact]
    public async Task La_busqueda_por_texto_se_hace_sobre_el_contenido_descifrado()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");
        var token = Guid.NewGuid().ToString("N");
        var prefijo = ApiFixture.ClaveUnica("B");
        var creado = await Crear(capt, api.Nuevo(clave: $"{prefijo}-1", descripcion: $"Ñandú-{token} vive en Sudamérica"));
        await Crear(capt, api.Nuevo(clave: $"{prefijo}-2"));

        // el prefijo de clave acota los candidatos (metadatos); el texto se busca sobre lo descifrado
        var acierto = (await capt.GetFromJsonAsync<Pagina<ReactivoResumen>>($"/api/reactivos?clave={prefijo}&texto=NANDU-{token}"))!;   // sin acentos ni mayúsculas
        var sinAcierto = (await capt.GetFromJsonAsync<Pagina<ReactivoResumen>>($"/api/reactivos?clave={prefijo}&texto=inexistente-{token}"))!;

        Assert.Equal([creado.ReactivoId], acierto.Items.Select(i => i.ReactivoId));
        Assert.Empty(sinAcierto.Items);
    }

    [SkippableFact]
    public async Task El_catalogo_de_areas_esta_disponible_para_usuarios_autenticados()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var capt = await api.ClienteAsync("it_capt1");

        var areas = await capt.GetFromJsonAsync<List<Dictionary<string, object>>>("/api/catalogos/areas");

        Assert.NotEmpty(areas!);
    }
}
