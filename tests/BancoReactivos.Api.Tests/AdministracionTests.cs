using System.Net;
using System.Net.Http.Json;
using BancoReactivos.Api.Administracion;
using BancoReactivos.Api.Examenes;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Api.Tests;

[Collection("api")]
public class AdministracionTests(ApiFixture api)
{
    private const string Omitir = "Defina SBR_TEST_CONNECTION para las pruebas de integración.";
    private const string PasswordValida = "Valida-Pass-1!";

    // ---------- Ayudantes ----------

    private int RolId(string clave) => api.Escalar<int>("SELECT RolId FROM dbo.Rol WHERE Clave = @clave", new { clave });

    private static string NombreUnico() => "u" + Guid.NewGuid().ToString("N")[..10];

    private async Task<UsuarioConPassword> CrearUsuario(HttpClient admin, string rol = "CAPT", string? password = PasswordValida,
        bool generar = false, string? nombreUsuario = null, bool liberar = true)
    {
        var nombre = nombreUsuario ?? NombreUnico();
        var r = await admin.PostAsJsonAsync("/api/admin/usuarios", new UsuarioEntrada
        {
            NombreUsuario = nombre, Nombre = "Nombre", ApellidoPaterno = "Paterno", ApellidoMaterno = "Materno",
            Correo = $"{nombre}@prueba.test", RolId = RolId(rol), Password = generar ? null : password, GenerarPassword = generar,
        });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var creado = (await r.Content.ReadFromJsonAsync<UsuarioConPassword>())!;
        // el alta deja la contraseña como temporal; las pruebas que no son del cambio obligatorio la dan por cambiada
        if (liberar) api.Ejecutar("UPDATE dbo.Usuario SET DebeCambiarPassword = 0 WHERE UsuarioId = @id", new { id = creado.Usuario.UsuarioId });
        return creado;
    }

    private Task<HttpResponseMessage> Login(HttpClient c, string usuario, string password) =>
        c.PostAsJsonAsync("/api/auth/login", new LoginSolicitud(api.CorreoDe(usuario), password));

    private async Task<HttpClient> ClienteDe(string usuario, string password)
    {
        var c = api.CrearCliente();
        (await Login(c, usuario, password)).EnsureSuccessStatusCode();
        return c;
    }

    private static async Task<ProblemDetails> Problema(HttpResponseMessage r) => (await r.Content.ReadFromJsonAsync<ProblemDetails>())!;

    // ---------- Política de contraseñas (sin base de datos) ----------

    [Theory]
    [InlineData("Corta-1!", false)]                       // menos de 10
    [InlineData("sinmayuscula-123!", false)]
    [InlineData("SINMINUSCULA-123!", false)]
    [InlineData("SinNumeros-Aqui!", false)]
    [InlineData("SinSimbolo1234", false)]
    [InlineData("Valida-Pass-1!", true)]
    [InlineData("Otra clave 9 con espacios!", true)]
    public void La_politica_exige_longitud_y_variedad_de_caracteres(string password, bool valida)
    {
        var politica = new PoliticaContrasena(Options.Create(new SeguridadOptions()));

        Assert.Equal(valida, politica.Validar(password, "usuario1").Length == 0);
    }

    [Fact]
    public void La_politica_rechaza_vacias_largas_y_las_que_contienen_el_usuario()
    {
        var politica = new PoliticaContrasena(Options.Create(new SeguridadOptions()));

        Assert.NotEmpty(politica.Validar(null));
        Assert.NotEmpty(politica.Validar(""));
        Assert.NotEmpty(politica.Validar(new string('a', 129) + "A1!"));
        Assert.Contains(politica.Validar("MariaLopez-123!", "marialopez"), e => e.Contains("nombre de usuario"));
    }

    [Fact]
    public void Las_contrasenas_generadas_siempre_cumplen_la_politica_y_no_se_repiten()
    {
        var politica = new PoliticaContrasena(Options.Create(new SeguridadOptions()));

        var generadas = Enumerable.Range(0, 300).Select(_ => politica.Generar()).ToList();

        Assert.All(generadas, g => Assert.Empty(politica.Validar(g)));
        Assert.Equal(300, generadas.Distinct().Count());
        Assert.All(generadas, g => Assert.True(g.Length >= 16));
    }

    // ---------- Acceso ----------

    [SkippableFact]
    public async Task Solo_el_admin_administra()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        foreach (var usuario in new[] { "it_capt1", "it_juez1", "it_dis" })
        {
            var c = await api.ClienteAsync(usuario);
            foreach (var ruta in new[] { "usuarios", "roles", "areas", "llaves" })
                Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync($"/api/admin/{ruta}")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.PostAsJsonAsync("/api/admin/usuarios", new UsuarioEntrada())).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await c.PostAsJsonAsync("/api/admin/llaves/rotar", new RotacionSolicitud { Alias = "x" })).StatusCode);
        }
        Assert.Equal(HttpStatusCode.Unauthorized, (await api.CrearCliente().GetAsync("/api/admin/usuarios")).StatusCode);
    }

    // ---------- Usuarios: alta y contraseña temporal (RF-02) ----------

    [SkippableFact]
    public async Task Alta_con_password_generada_obliga_a_cambiarla_antes_de_continuar()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");

        var r = await admin.PostAsJsonAsync("/api/admin/usuarios", new UsuarioEntrada
        {
            NombreUsuario = NombreUnico(), Nombre = "Ana", ApellidoPaterno = "Pérez", Correo = $"{NombreUnico()}@prueba.test",
            RolId = RolId("CAPT"), GenerarPassword = true,
        });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var cuerpo = await r.Content.ReadAsStringAsync();
        Assert.DoesNotContain("passwordHash", cuerpo, StringComparison.OrdinalIgnoreCase);
        var creado = (await r.Content.ReadFromJsonAsync<UsuarioConPassword>())!;
        var temporal = creado.PasswordTemporal!;
        Assert.True(creado.Usuario.DebeCambiarPassword);
        Assert.Equal("CAPT", creado.Usuario.Rol);
        Assert.Empty(new PoliticaContrasena(Options.Create(new SeguridadOptions())).Validar(temporal));

        // la sesión con contraseña temporal solo llega a /api/auth y /health
        var usuario = creado.Usuario.NombreUsuario;
        var c = api.CrearCliente();
        var login = await Login(c, usuario, temporal);
        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
        Assert.True((await login.Content.ReadFromJsonAsync<Dictionary<string, object>>())!["debeCambiarPassword"].ToString() == "True");
        var bloqueado = await c.GetAsync("/api/reactivos");
        Assert.Equal(HttpStatusCode.Forbidden, bloqueado.StatusCode);
        Assert.Equal("Cambio de contraseña requerido", (await Problema(bloqueado)).Title);
        Assert.Equal(HttpStatusCode.OK, (await c.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await c.GetAsync("/health")).StatusCode);

        // el cambio exige la actual, la política y una contraseña distinta
        Task<HttpResponseMessage> Cambiar(string actual, string nueva) =>
            c.PostAsJsonAsync("/api/auth/cambiar-password", new CambioPasswordSolicitud(actual, nueva));
        Assert.Equal((HttpStatusCode)422, (await Cambiar("incorrecta", "Nueva-Clave-9!")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Cambiar(temporal, "debil")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Cambiar(temporal, temporal)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await c.GetAsync("/api/reactivos")).StatusCode);   // sigue restringido

        var cambio = await Cambiar(temporal, "Nueva-Clave-9!");
        Assert.Equal(HttpStatusCode.OK, cambio.StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await c.GetAsync("/api/reactivos")).StatusCode);   // la sesión se renovó sin volver a entrar
        Assert.False(api.Escalar<bool>("SELECT DebeCambiarPassword FROM dbo.Usuario WHERE NombreUsuario = @usuario", new { usuario }));
        Assert.Equal(HttpStatusCode.Unauthorized, (await Login(api.CrearCliente(), usuario, temporal)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Login(api.CrearCliente(), usuario, "Nueva-Clave-9!")).StatusCode);

        // la bitácora registra el alta y el cambio de contraseña sin guardar nunca el hash
        var filas = api.Escalar<int>("SELECT COUNT(*) FROM dbo.Bitacora WHERE Entidad = 'Usuario' AND EntidadId = @id AND Campo = N'PasswordHash' AND ValorNuevo = N'(cambiada)'",
            new { id = creado.Usuario.UsuarioId });
        Assert.Equal(1, filas);
        Assert.Equal(0, api.Escalar<int>("SELECT COUNT(*) FROM dbo.Bitacora WHERE Entidad = 'Usuario' AND EntidadId = @id AND (ValorNuevo LIKE 'AQAAAA%' OR ValorAnterior LIKE 'AQAAAA%')",
            new { id = creado.Usuario.UsuarioId }));
    }

    [SkippableFact]
    public async Task Cambiar_la_password_cierra_las_demas_sesiones_del_usuario()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var u = (await CrearUsuario(admin)).Usuario;
        var sesionA = await ClienteDe(u.NombreUsuario, PasswordValida);
        var sesionB = await ClienteDe(u.NombreUsuario, PasswordValida);
        Assert.Equal(HttpStatusCode.OK, (await sesionA.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await sesionB.GetAsync("/api/auth/yo")).StatusCode);

        (await sesionA.PostAsJsonAsync("/api/auth/cambiar-password", new CambioPasswordSolicitud(PasswordValida, "Otra-Clave-7!"))).EnsureSuccessStatusCode();

        Assert.Equal(HttpStatusCode.OK, (await sesionA.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await sesionB.GetAsync("/api/auth/yo")).StatusCode);
    }

    [SkippableFact]
    public async Task Alta_con_password_propia_aplica_la_politica()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var nombre = NombreUnico();

        foreach (var password in new[] { "corta", "sinmayuscula-123!", "SinNumeros-Aqui!", "SinSimbolo1234", $"X{nombre}-1A!", "" })
        {
            var r = await admin.PostAsJsonAsync("/api/admin/usuarios", new UsuarioEntrada
            {
                NombreUsuario = nombre, Nombre = "n", ApellidoPaterno = "p", Correo = $"{nombre}@prueba.test", RolId = RolId("CAPT"), Password = password,
            });
            Assert.True(r.StatusCode == (HttpStatusCode)422, $"'{password}': esperaba 422 y fue {(int)r.StatusCode}");
        }
        Assert.Equal(0, api.Escalar<int>("SELECT COUNT(*) FROM dbo.Usuario WHERE NombreUsuario = @nombre", new { nombre }));
    }

    [SkippableFact]
    public async Task Alta_valida_los_datos_los_duplicados_y_el_rol()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var existente = (await CrearUsuario(admin)).Usuario;
        var rolInactivo = RolId("CAPT");
        UsuarioEntrada Base() => new()
        {
            NombreUsuario = NombreUnico(), Nombre = "n", ApellidoPaterno = "p", Correo = $"{NombreUnico()}@prueba.test",
            RolId = RolId("JUEZ"), Password = PasswordValida,
        };

        foreach (var (nombre, modificar) in new (string, Action<UsuarioEntrada>)[]
                 {
                     ("usuario con espacios", e => e.NombreUsuario = "con espacios"),
                     ("usuario corto", e => e.NombreUsuario = "ab"),
                     ("usuario largo", e => e.NombreUsuario = new string('a', 51)),
                     ("sin nombre", e => e.Nombre = " "),
                     ("sin apellido", e => e.ApellidoPaterno = ""),
                     ("correo inválido", e => e.Correo = "no-es-correo"),
                     ("correo sin dominio", e => e.Correo = "a@"),
                     ("rol inexistente", e => e.RolId = 999999),
                 })
        {
            var e = Base(); modificar(e);
            var r = await admin.PostAsJsonAsync("/api/admin/usuarios", e);
            Assert.True(r.StatusCode == (HttpStatusCode)422, $"{nombre}: esperaba 422 y fue {(int)r.StatusCode}");
        }

        var usuarioRepetido = Base(); usuarioRepetido.NombreUsuario = existente.NombreUsuario;
        var correoRepetido = Base(); correoRepetido.Correo = existente.Correo;
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/usuarios", usuarioRepetido)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/usuarios", correoRepetido)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await admin.GetAsync("/api/admin/usuarios/2000000000")).StatusCode);
        _ = rolInactivo;
    }

    [SkippableFact]
    public async Task El_listado_de_usuarios_filtra_pagina_y_nunca_expone_hashes()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var prefijo = "lst" + Guid.NewGuid().ToString("N")[..6];
        var a = await CrearUsuario(admin, "CAPT", nombreUsuario: $"{prefijo}a");
        var b = await CrearUsuario(admin, "JUEZ", nombreUsuario: $"{prefijo}b");
        await CrearUsuario(admin, "JUEZ", nombreUsuario: $"{prefijo}c");
        (await admin.PostAsync($"/api/admin/usuarios/{b.Usuario.UsuarioId}/baja", null)).EnsureSuccessStatusCode();

        var respuesta = await admin.GetAsync($"/api/admin/usuarios?texto={prefijo}");
        var cuerpo = await respuesta.Content.ReadAsStringAsync();
        var todos = (await respuesta.Content.ReadFromJsonAsync<Pagina<UsuarioResumen>>())!;
        var jueces = (await admin.GetFromJsonAsync<Pagina<UsuarioResumen>>($"/api/admin/usuarios?texto={prefijo}&rolId={RolId("JUEZ")}"))!;
        var activos = (await admin.GetFromJsonAsync<Pagina<UsuarioResumen>>($"/api/admin/usuarios?texto={prefijo}&activo=true"))!;
        var pagina2 = (await admin.GetFromJsonAsync<Pagina<UsuarioResumen>>($"/api/admin/usuarios?texto={prefijo}&tamano=2&pagina=2"))!;
        var porCorreo = (await admin.GetFromJsonAsync<Pagina<UsuarioResumen>>($"/api/admin/usuarios?texto={a.Usuario.Correo}"))!;

        Assert.DoesNotContain("passwordHash", cuerpo, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("AQAAAA", cuerpo);
        Assert.Equal(3, todos.Total);
        Assert.Equal([$"{prefijo}a", $"{prefijo}b", $"{prefijo}c"], todos.Items.Select(u => u.NombreUsuario));
        Assert.Equal(2, jueces.Total);
        Assert.Equal(2, activos.Total);
        Assert.Single(pagina2.Items);
        Assert.Equal(a.Usuario.UsuarioId, Assert.Single(porCorreo.Items).UsuarioId);
    }

    // ---------- Edición, baja y reactivación ----------

    [SkippableFact]
    public async Task Cambiar_el_rol_cierra_de_inmediato_la_sesion_abierta_y_queda_en_bitacora()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var u = (await CrearUsuario(admin, "CAPT")).Usuario;
        var sesion = await ClienteDe(u.NombreUsuario, PasswordValida);
        Assert.Equal(HttpStatusCode.OK, (await sesion.GetAsync("/api/reactivos")).StatusCode);   // CAPT sí

        var r = await admin.PutAsJsonAsync($"/api/admin/usuarios/{u.UsuarioId}", new UsuarioActualizacion
        {
            Nombre = "Nuevo", ApellidoPaterno = "Apellido", ApellidoMaterno = null, Correo = $"nuevo{u.NombreUsuario}@prueba.test", RolId = RolId("DISEÑADOR"),
        });

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var editado = (await r.Content.ReadFromJsonAsync<UsuarioResumen>())!;
        Assert.Equal("DISEÑADOR", editado.Rol);
        Assert.Equal("Nuevo", editado.Nombre);
        Assert.Null(editado.ApellidoMaterno);
        Assert.Equal(HttpStatusCode.Unauthorized, (await sesion.GetAsync("/api/reactivos")).StatusCode);   // sin esperar al caché
        var nueva = await ClienteDe(u.NombreUsuario, PasswordValida);
        Assert.Equal("DISEÑADOR", (await nueva.GetFromJsonAsync<Dictionary<string, object>>("/api/auth/yo"))!["rol"].ToString());
        Assert.Equal(HttpStatusCode.Forbidden, (await nueva.GetAsync("/api/reactivos")).StatusCode);

        var cambio = api.Escalar<int>(
            "SELECT COUNT(*) FROM dbo.Bitacora WHERE Entidad = 'Usuario' AND EntidadId = @id AND Campo = N'RolId' AND Accion = 'UPDATE' AND UsuarioId = @admin",
            new { id = u.UsuarioId, admin = api.UsuarioId("it_admin") });
        Assert.Equal(1, cambio);
    }

    [SkippableFact]
    public async Task Editar_sin_cambiar_el_rol_no_cierra_la_sesion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var u = (await CrearUsuario(admin, "CAPT")).Usuario;
        var sesion = await ClienteDe(u.NombreUsuario, PasswordValida);
        await sesion.GetAsync("/api/auth/yo");

        var r = await admin.PutAsJsonAsync($"/api/admin/usuarios/{u.UsuarioId}", new UsuarioActualizacion
        {
            Nombre = "Otro", ApellidoPaterno = "Nombre", Correo = u.Correo, RolId = u.RolId,
        });

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await sesion.GetAsync("/api/auth/yo")).StatusCode);
    }

    [SkippableFact]
    public async Task Baja_logica_cierra_la_sesion_impide_entrar_y_se_puede_revertir()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var u = (await CrearUsuario(admin)).Usuario;
        var sesion = await ClienteDe(u.NombreUsuario, PasswordValida);
        await sesion.GetAsync("/api/auth/yo");

        var baja = await admin.PostAsync($"/api/admin/usuarios/{u.UsuarioId}/baja", null);

        Assert.Equal(HttpStatusCode.OK, baja.StatusCode);
        Assert.False((await baja.Content.ReadFromJsonAsync<UsuarioResumen>())!.Activo);
        Assert.Equal(HttpStatusCode.Unauthorized, (await sesion.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await Login(api.CrearCliente(), u.NombreUsuario, PasswordValida)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsync($"/api/admin/usuarios/{u.UsuarioId}/baja", null)).StatusCode);   // ya está de baja
        Assert.Equal(1, api.Escalar<int>("SELECT COUNT(*) FROM dbo.Usuario WHERE UsuarioId = @id", new { id = u.UsuarioId }));      // baja lógica: el registro permanece

        var alta = await admin.PostAsync($"/api/admin/usuarios/{u.UsuarioId}/alta", null);
        Assert.Equal(HttpStatusCode.OK, alta.StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Login(api.CrearCliente(), u.NombreUsuario, PasswordValida)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsync($"/api/admin/usuarios/{u.UsuarioId}/alta", null)).StatusCode);
        Assert.Equal(2, api.Escalar<int>("SELECT COUNT(*) FROM dbo.Bitacora WHERE Entidad = 'Usuario' AND EntidadId = @id AND Campo = N'Activo' AND Accion = 'UPDATE'", new { id = u.UsuarioId }));
    }

    [SkippableFact]
    public async Task El_admin_no_puede_darse_de_baja_cambiarse_el_rol_ni_restablecerse_la_password()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var yo = api.UsuarioId("it_admin");

        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsync($"/api/admin/usuarios/{yo}/baja", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync($"/api/admin/usuarios/{yo}/restablecer-password", new RestablecerPasswordSolicitud { GenerarPassword = true })).StatusCode);
        var propio = await admin.GetFromJsonAsync<UsuarioResumen>($"/api/admin/usuarios/{yo}");
        var r = await admin.PutAsJsonAsync($"/api/admin/usuarios/{yo}", new UsuarioActualizacion
        {
            Nombre = propio!.Nombre, ApellidoPaterno = propio.ApellidoPaterno, Correo = propio.Correo, RolId = RolId("CAPT"),
        });
        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
        Assert.Equal("ADMIN", api.Escalar<string>("SELECT r.Clave FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId WHERE u.UsuarioId = @yo", new { yo }));
    }

    [SkippableFact]
    public async Task Un_juez_con_asignaciones_pendientes_no_puede_cambiar_de_rol_ni_darse_de_baja()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var capt = await api.ClienteAsync("it_capt1");
        var juez = (await CrearUsuario(admin, "JUEZ")).Usuario;
        var reactivo = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo())).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        var envio = await admin.PostAsJsonAsync("/api/asignaciones", new BancoReactivos.Api.Evaluacion.AsignacionSolicitud { ReactivoIds = [reactivo.ReactivoId], JuezIds = [juez.UsuarioId] });
        Assert.Equal(HttpStatusCode.OK, envio.StatusCode);
        var actualizacion = new UsuarioActualizacion { Nombre = "n", ApellidoPaterno = "p", Correo = juez.Correo, RolId = RolId("CAPT") };

        var baja = await admin.PostAsync($"/api/admin/usuarios/{juez.UsuarioId}/baja", null);
        var cambioRol = await admin.PutAsJsonAsync($"/api/admin/usuarios/{juez.UsuarioId}", actualizacion);

        Assert.Equal(HttpStatusCode.Conflict, baja.StatusCode);
        Assert.Contains("asignación(es) pendiente(s)", (await Problema(baja)).Detail);
        Assert.Equal(HttpStatusCode.Conflict, cambioRol.StatusCode);

        // al cancelar la asignación ya se puede
        var asignacion = api.Escalar<int>("SELECT AsignacionId FROM dbo.ReactivoAsignacion WHERE JuezUsuarioId = @id", new { id = juez.UsuarioId });
        (await admin.PostAsync($"/api/asignaciones/{asignacion}/cancelar", null)).EnsureSuccessStatusCode();
        Assert.Equal(HttpStatusCode.OK, (await admin.PutAsJsonAsync($"/api/admin/usuarios/{juez.UsuarioId}", actualizacion)).StatusCode);
    }

    // ---------- Restablecer contraseña y desbloquear ----------

    [SkippableFact]
    public async Task Restablecer_la_password_la_hace_temporal_desbloquea_y_cierra_las_sesiones()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var u = (await CrearUsuario(admin)).Usuario;
        var sesion = await ClienteDe(u.NombreUsuario, PasswordValida);
        await sesion.GetAsync("/api/auth/yo");
        var anonimo = api.CrearCliente();
        for (var i = 0; i < 5; i++) await Login(anonimo, u.NombreUsuario, "mala");
        Assert.Equal(HttpStatusCode.Locked, (await Login(anonimo, u.NombreUsuario, PasswordValida)).StatusCode);

        var debil = await admin.PostAsJsonAsync($"/api/admin/usuarios/{u.UsuarioId}/restablecer-password", new RestablecerPasswordSolicitud { Password = "debil" });
        Assert.Equal((HttpStatusCode)422, debil.StatusCode);
        var r = await admin.PostAsJsonAsync($"/api/admin/usuarios/{u.UsuarioId}/restablecer-password", new RestablecerPasswordSolicitud { GenerarPassword = true });

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var reset = (await r.Content.ReadFromJsonAsync<UsuarioConPassword>())!;
        Assert.True(reset.Usuario.DebeCambiarPassword);
        Assert.False(reset.Usuario.Bloqueado);
        Assert.Equal(HttpStatusCode.Unauthorized, (await sesion.GetAsync("/api/auth/yo")).StatusCode);        // sesión anterior cerrada
        Assert.Equal(HttpStatusCode.Unauthorized, (await Login(anonimo, u.NombreUsuario, PasswordValida)).StatusCode);   // la anterior ya no sirve
        var login = await Login(anonimo, u.NombreUsuario, reset.PasswordTemporal!);
        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await anonimo.GetAsync("/api/reactivos")).StatusCode);        // debe cambiarla
    }

    [SkippableFact]
    public async Task Desbloquear_permite_entrar_de_nuevo()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var u = (await CrearUsuario(admin)).Usuario;
        var anonimo = api.CrearCliente();
        for (var i = 0; i < 5; i++) await Login(anonimo, u.NombreUsuario, "mala");
        var bloqueado = (await admin.GetFromJsonAsync<UsuarioResumen>($"/api/admin/usuarios/{u.UsuarioId}"))!;
        Assert.True(bloqueado.Bloqueado);

        var r = await admin.PostAsync($"/api/admin/usuarios/{u.UsuarioId}/desbloquear", null);

        Assert.False((await r.Content.ReadFromJsonAsync<UsuarioResumen>())!.Bloqueado);
        Assert.Equal(HttpStatusCode.OK, (await Login(anonimo, u.NombreUsuario, PasswordValida)).StatusCode);
    }

    // ---------- Roles (RF-03) ----------

    [SkippableFact]
    public async Task Roles_alta_edicion_y_desactivacion_con_sus_restricciones()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var clave = "T" + Guid.NewGuid().ToString("N")[..8].ToUpperInvariant();

        var lista = (await admin.GetFromJsonAsync<List<RolResumen>>("/api/admin/roles"))!;
        Assert.Equal(["ADMIN", "CAPT", "JUEZ", "DISEÑADOR"], lista.Where(r => r.EsDelSistema).Select(r => r.Clave));

        var creado = await admin.PostAsJsonAsync("/api/admin/roles", new RolEntrada { Clave = clave.ToLowerInvariant(), Nombre = "Rol de prueba", Descripcion = "d" });
        Assert.Equal(HttpStatusCode.Created, creado.StatusCode);
        var rol = (await creado.Content.ReadFromJsonAsync<RolResumen>())!;
        Assert.Equal(clave, rol.Clave);                    // se normaliza a mayúsculas
        Assert.False(rol.EsDelSistema);
        Assert.True(rol.Activo);

        foreach (var invalida in new[] { "1ABC", "A", "CON ESPACIO", "ÑANDU", new string('A', 21), "" })
            Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/roles", new RolEntrada { Clave = invalida, Nombre = "x" })).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/roles", new RolEntrada { Clave = "OKROL", Nombre = " " })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/roles", new RolEntrada { Clave = clave, Nombre = "otro" })).StatusCode);

        var editado = await admin.PutAsJsonAsync($"/api/admin/roles/{rol.RolId}", new RolActualizacion { Nombre = "Renombrado", Descripcion = null, Activo = true });
        Assert.Equal("Renombrado", (await editado.Content.ReadFromJsonAsync<RolResumen>())!.Nombre);

        // los roles del sistema no se desactivan
        var admins = lista.Single(r => r.Clave == "ADMIN");
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PutAsJsonAsync($"/api/admin/roles/{admins.RolId}", new RolActualizacion { Nombre = admins.Nombre, Activo = false })).StatusCode);

        // un rol con usuarios activos tampoco; vacío sí; y un rol inactivo no se puede asignar
        var u = (await CrearUsuarioConRolId(admin, rol.RolId)).Usuario;
        var desactivar = new RolActualizacion { Nombre = "Renombrado", Activo = false };
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PutAsJsonAsync($"/api/admin/roles/{rol.RolId}", desactivar)).StatusCode);
        (await admin.PostAsync($"/api/admin/usuarios/{u.UsuarioId}/baja", null)).EnsureSuccessStatusCode();
        Assert.Equal(HttpStatusCode.OK, (await admin.PutAsJsonAsync($"/api/admin/roles/{rol.RolId}", desactivar)).StatusCode);
        var nuevo = NombreUnico();
        var asignar = await admin.PostAsJsonAsync("/api/admin/usuarios", new UsuarioEntrada
        { NombreUsuario = nuevo, Nombre = "n", ApellidoPaterno = "p", Correo = $"{nuevo}@prueba.test", RolId = rol.RolId, Password = PasswordValida });
        Assert.Equal((HttpStatusCode)422, asignar.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await admin.PutAsJsonAsync("/api/admin/roles/2000000000", desactivar)).StatusCode);
    }

    private async Task<UsuarioConPassword> CrearUsuarioConRolId(HttpClient admin, int rolId)
    {
        var nombre = NombreUnico();
        var r = await admin.PostAsJsonAsync("/api/admin/usuarios", new UsuarioEntrada
        { NombreUsuario = nombre, Nombre = "n", ApellidoPaterno = "p", Correo = $"{nombre}@prueba.test", RolId = rolId, Password = PasswordValida });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<UsuarioConPassword>())!;
    }

    // ---------- Catálogos (RF-04) ----------

    [SkippableFact]
    public async Task Areas_alta_edicion_y_desactivacion_sin_afectar_a_los_reactivos_existentes()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var capt = await api.ClienteAsync("it_capt1");
        var clave = "A" + Guid.NewGuid().ToString("N")[..10];

        var creada = await admin.PostAsJsonAsync("/api/admin/areas", new AreaEntrada { Clave = clave, Nombre = "Área de prueba" });
        Assert.Equal(HttpStatusCode.Created, creada.StatusCode);
        var area = (await creada.Content.ReadFromJsonAsync<AreaAdmin>())!;
        Assert.True(area.Activo);
        Assert.Equal(0, area.NumReactivos);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/areas", new AreaEntrada { Clave = clave, Nombre = "x" })).StatusCode);
        foreach (var invalida in new[] { "", "con espacio", new string('A', 21), "ñ" })
            Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/areas", new AreaEntrada { Clave = invalida, Nombre = "x" })).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/areas", new AreaEntrada { Clave = "OKAREA", Nombre = "" })).StatusCode);

        // un reactivo en el área, y luego se desactiva el área
        var e = api.Nuevo(); e.AreaId = area.AreaId;
        var reactivo = (await (await capt.PostAsJsonAsync("/api/reactivos", e)).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        var visibles = (await capt.GetFromJsonAsync<List<Dictionary<string, object>>>("/api/catalogos/areas"))!;
        Assert.Contains(visibles, a => a["areaId"].ToString() == area.AreaId.ToString());

        var r = await admin.PutAsJsonAsync($"/api/admin/areas/{area.AreaId}", new AreaActualizacion { Nombre = "Área renombrada", Activo = false });
        var editada = (await r.Content.ReadFromJsonAsync<AreaAdmin>())!;
        Assert.False(editada.Activo);
        Assert.Equal("Área renombrada", editada.Nombre);
        Assert.Equal(1, editada.NumReactivos);

        var despues = (await capt.GetFromJsonAsync<List<Dictionary<string, object>>>("/api/catalogos/areas"))!;
        Assert.DoesNotContain(despues, a => a["areaId"].ToString() == area.AreaId.ToString());          // no se ofrece
        var nuevo = api.Nuevo(); nuevo.AreaId = area.AreaId;
        Assert.Equal((HttpStatusCode)422, (await capt.PostAsJsonAsync("/api/reactivos", nuevo)).StatusCode);   // ni se acepta
        Assert.Equal(HttpStatusCode.OK, (await capt.GetAsync($"/api/reactivos/{reactivo.ReactivoId}")).StatusCode);   // el existente sigue intacto
        Assert.Equal(HttpStatusCode.NotFound, (await admin.PutAsJsonAsync("/api/admin/areas/2000000000", new AreaActualizacion { Nombre = "x" })).StatusCode);
    }

    [SkippableFact]
    public async Task Grados_de_dificultad_se_renombran_y_el_valor_se_valida()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var escala = (await admin.GetFromJsonAsync<List<GradoDificultadDto>>("/api/catalogos/dificultades"))!;
        var media = escala.Single(g => g.Valor == 3);

        // renombrar (y restaurar siempre, aunque la prueba falle: otras pruebas leen este nombre)
        try
        {
            var r = await admin.PutAsJsonAsync($"/api/admin/dificultades/{media.GradoDificultadId}", new DificultadActualizacion { Nombre = "Intermedia" });
            var renombrado = (await r.Content.ReadFromJsonAsync<GradoDificultadDto>())!;
            Assert.Equal("Intermedia", renombrado.Nombre);
            Assert.Equal((byte)3, renombrado.Valor);        // el valor no cambia
        }
        finally
        {
            api.Ejecutar("UPDATE dbo.CatGradoDificultad SET Nombre = @nombre WHERE GradoDificultadId = @id", new { nombre = media.Nombre, id = media.GradoDificultadId });
        }

        Assert.Equal((HttpStatusCode)422, (await admin.PutAsJsonAsync($"/api/admin/dificultades/{media.GradoDificultadId}", new DificultadActualizacion { Nombre = " " })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await admin.PutAsJsonAsync("/api/admin/dificultades/250", new DificultadActualizacion { Nombre = "x" })).StatusCode);
        foreach (var valor in new[] { 0, 11, -1 })
            Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/dificultades", new DificultadEntrada { Valor = valor, Nombre = "x" })).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/dificultades", new DificultadEntrada { Valor = 7, Nombre = "" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/dificultades", new DificultadEntrada { Valor = 3, Nombre = "Repetida" })).StatusCode);
    }

    [SkippableFact]
    public async Task Se_puede_ampliar_la_escala_de_dificultad_con_un_valor_nuevo()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        // limpia valores de la ampliación de corridas anteriores que no estén en uso (el catálogo no tiene baja)
        const string limpiar = @"DELETE g FROM dbo.CatGradoDificultad g
            WHERE g.Valor > 5 AND NOT EXISTS (SELECT 1 FROM dbo.ReactivoEvaluacion e WHERE e.GradoDificultadId = g.GradoDificultadId)";
        api.Ejecutar(limpiar);
        var admin = await api.ClienteAsync("it_admin");

        try
        {
            var r = await admin.PostAsJsonAsync("/api/admin/dificultades", new DificultadEntrada { Valor = 6, Nombre = "Nivel 6" });

            Assert.Equal(HttpStatusCode.Created, r.StatusCode);
            var grado = (await r.Content.ReadFromJsonAsync<GradoDificultadDto>())!;
            Assert.Equal((byte)6, grado.Valor);
            Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/dificultades", new DificultadEntrada { Valor = 6, Nombre = "Repetido" })).StatusCode);
            var visible = (await admin.GetFromJsonAsync<List<GradoDificultadDto>>("/api/catalogos/dificultades"))!;
            Assert.Contains(visible, g => g.GradoDificultadId == grado.GradoDificultadId && g.Valor == 6);
        }
        finally
        {
            api.Ejecutar(limpiar);
        }
    }

    [SkippableFact]
    public async Task Los_estatus_son_de_solo_consulta()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var juez = await api.ClienteAsync("it_juez1");

        var e = (await juez.GetFromJsonAsync<CatalogoEstatus>("/api/catalogos/estatus"))!;

        Assert.Equal(["REGISTRADO", "EN_EVALUACION", "EVALUADO", "INACTIVO"], e.Reactivo.Select(x => x.Clave));
        Assert.Equal(["ASIGNADO", "EN_EVALUACION", "EVALUADO", "CANCELADO"], e.Asignacion.Select(x => x.Clave));
        Assert.Equal(["BORRADOR", "PROGRAMADO", "APLICADO", "CANCELADO"], e.Examen.Select(x => x.Clave));
        var admin = await api.ClienteAsync("it_admin");
        foreach (var metodo in new[] { HttpMethod.Post, HttpMethod.Put, HttpMethod.Delete })
        {
            var r = await admin.SendAsync(new HttpRequestMessage(metodo, "/api/catalogos/estatus") { Content = JsonContent.Create(new { }) });
            Assert.True(r.StatusCode is HttpStatusCode.MethodNotAllowed or HttpStatusCode.NotFound, $"{metodo}: {(int)r.StatusCode}");
        }
        Assert.Equal(HttpStatusCode.Unauthorized, (await api.CrearCliente().GetAsync("/api/catalogos/estatus")).StatusCode);
    }

    // ---------- Llaves de cifrado (RF-04, RF-26) ----------

    [SkippableFact]
    public async Task El_catalogo_de_llaves_cuenta_las_DEK_en_uso()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");

        var llaves = (await admin.GetFromJsonAsync<List<LlaveAdmin>>("/api/admin/llaves"))!;

        Assert.Single(llaves, l => l.Activa);
        Assert.All(llaves, l => Assert.Equal("AES-256-GCM", l.Algoritmo));
        Assert.All(llaves.Where(l => !l.Activa), l => Assert.NotNull(l.FechaRetiro));
        Assert.Equal(api.Escalar<int>("SELECT (SELECT COUNT(*) FROM dbo.Reactivo) + (SELECT COUNT(*) FROM dbo.ReactivoRespuesta)"),
                     llaves.Sum(l => l.DekEnUso));
    }

    [SkippableFact]
    public async Task RF26_rotar_y_reenvolver_conserva_el_contenido_y_no_altera_el_estado_de_los_reactivos()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var capt = await api.ClienteAsync("it_capt1");
        var dis = await api.ClienteAsync("it_dis");
        var marca = Guid.NewGuid().ToString("N");

        // contenido previo a la rotación: uno Registrado y uno Evaluado y utilizado en una evaluación vigente
        var registrado = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(descripcion: "Previo-" + marca))).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        var usado = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(descripcion: "Usado-" + marca))).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        api.Asignar(usado.ReactivoId, "it_juez1");
        api.Evaluar(usado.ReactivoId, "it_juez1");
        var examen = (await (await dis.PostAsJsonAsync("/api/examenes", new ExamenEntrada { Clave = ApiFixture.ClaveUnica("EX"), Nombre = "Rotación" })).Content.ReadFromJsonAsync<ExamenDetalle>())!;
        (await dis.PostAsJsonAsync($"/api/examenes/{examen.ExamenId}/reactivos", new SeleccionReactivos { ReactivoIds = [usado.ReactivoId] })).EnsureSuccessStatusCode();
        var cambiosDeEstatus = api.Escalar<int>("SELECT COUNT(*) FROM dbo.Bitacora WHERE ReactivoId = @id AND Campo = N'EstatusReactivoId'", new { id = usado.ReactivoId });
        var llaveAnterior = api.Escalar<short>("SELECT LlaveCifradoId FROM dbo.CatLlaveCifrado WHERE Activa = 1");

        // 1) rotar: la llave nueva queda activa y la anterior retirada pero aún en uso
        var alias = "rot-" + Guid.NewGuid().ToString("N")[..10];
        var rotacion = await admin.PostAsJsonAsync("/api/admin/llaves/rotar", new RotacionSolicitud { Alias = alias });
        Assert.Equal(HttpStatusCode.Created, rotacion.StatusCode);
        var nueva = (await rotacion.Content.ReadFromJsonAsync<LlaveAdmin>())!;
        Assert.True(nueva.Activa);
        Assert.Equal(alias, nueva.Alias);
        var llaves = (await admin.GetFromJsonAsync<List<LlaveAdmin>>("/api/admin/llaves"))!;
        var anterior = llaves.Single(l => l.LlaveCifradoId == llaveAnterior);
        Assert.False(anterior.Activa);
        Assert.NotNull(anterior.FechaRetiro);
        Assert.True(anterior.DekEnUso > 0);
        Assert.Single(llaves, l => l.Activa);

        // 2) el contenido nuevo ya usa la llave nueva, sin esperar al caché
        var posterior = (await (await capt.PostAsJsonAsync("/api/reactivos", api.Nuevo(descripcion: "Posterior-" + marca))).Content.ReadFromJsonAsync<ReactivoDetalle>())!;
        Assert.Equal(nueva.LlaveCifradoId, api.Escalar<short>("SELECT LlaveCifradoId FROM dbo.Reactivo WHERE ReactivoId = @id", new { id = posterior.ReactivoId }));

        // 3) reenvolver por lotes hasta que no haya más avance (quedan solo datos de relleno de otras pruebas, con llaves inexistentes)
        var procesados = 0;
        for (var i = 0; i < 50; i++)
        {
            var lote = await admin.PostAsync("/api/admin/llaves/reenvolver?lote=1000", null);
            Assert.Equal(HttpStatusCode.OK, lote.StatusCode);
            var res = (await lote.Content.ReadFromJsonAsync<ResultadoReenvuelto>())!;
            procesados += res.Procesados;
            if (res.Procesados == 0) break;
        }
        Assert.True(procesados >= 6, $"Se esperaba reenvolver al menos las 6 DEK de los dos reactivos (se procesaron {procesados}).");

        // 4) las DEK de los reactivos de la prueba ya están envueltas con la llave nueva...
        foreach (var id in new[] { registrado.ReactivoId, usado.ReactivoId })
        {
            Assert.Equal(nueva.LlaveCifradoId, api.Escalar<short>("SELECT LlaveCifradoId FROM dbo.Reactivo WHERE ReactivoId = @id", new { id }));
            Assert.Equal(0, api.Escalar<int>("SELECT COUNT(*) FROM dbo.ReactivoRespuesta WHERE ReactivoId = @id AND LlaveCifradoId <> @llave", new { id, llave = nueva.LlaveCifradoId }));
        }
        // ...y el contenido se lee igual
        var leidoRegistrado = (await admin.GetFromJsonAsync<ReactivoDetalle>($"/api/reactivos/{registrado.ReactivoId}"))!;
        var leidoUsado = (await admin.GetFromJsonAsync<ReactivoDetalle>($"/api/reactivos/{usado.ReactivoId}"))!;
        Assert.Equal("Previo-" + marca, leidoRegistrado.Descripcion);
        Assert.Equal(["Ciudad de México", "Guadalajara"], leidoRegistrado.Respuestas.Select(x => x.Texto));
        Assert.Equal("Usado-" + marca, leidoUsado.Descripcion);

        // 5) el reenvuelto NO es un cambio de contenido: el reactivo utilizado sigue Evaluado, en su evaluación y en el mismo ciclo
        Assert.Equal(3, leidoUsado.EstatusId);
        Assert.Equal(1, leidoUsado.CicloActual);
        Assert.Equal(1, leidoUsado.VecesUtilizado);
        Assert.Equal(1, api.Escalar<int>("SELECT COUNT(*) FROM dbo.ExamenReactivo WHERE ExamenId = @e AND ReactivoId = @r", new { e = examen.ExamenId, r = usado.ReactivoId }));
        Assert.Equal(cambiosDeEstatus, api.Escalar<int>("SELECT COUNT(*) FROM dbo.Bitacora WHERE ReactivoId = @id AND Campo = N'EstatusReactivoId'", new { id = usado.ReactivoId }));

        // 6) la rotación quedó en la bitácora
        Assert.Equal(1, api.Escalar<int>(
            "SELECT COUNT(*) FROM dbo.Bitacora WHERE Accion = 'ROTACION_LLAVE' AND EntidadId = @id AND UsuarioId = @admin",
            new { id = nueva.LlaveCifradoId, admin = api.UsuarioId("it_admin") }));
    }

    [SkippableFact]
    public async Task La_rotacion_valida_el_alias_y_el_lote_del_reenvuelto()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var admin = await api.ClienteAsync("it_admin");
        var activa = api.Escalar<string>("SELECT Alias FROM dbo.CatLlaveCifrado WHERE Activa = 1");

        foreach (var alias in new[] { "", "   ", "con espacio", "../escape", new string('a', 151), "ñandu" })
            Assert.Equal((HttpStatusCode)422, (await admin.PostAsJsonAsync("/api/admin/llaves/rotar", new RotacionSolicitud { Alias = alias })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await admin.PostAsJsonAsync("/api/admin/llaves/rotar", new RotacionSolicitud { Alias = activa })).StatusCode);   // ya registrada
        foreach (var lote in new[] { 0, -5, 1001 })
            Assert.Equal((HttpStatusCode)422, (await admin.PostAsync($"/api/admin/llaves/reenvolver?lote={lote}", null)).StatusCode);
        Assert.Single((await admin.GetFromJsonAsync<List<LlaveAdmin>>("/api/admin/llaves"))!, l => l.Activa);   // los rechazos no tocaron nada
    }
}
