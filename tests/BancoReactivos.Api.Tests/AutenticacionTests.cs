using System.Net.Http.Json;
using System.Net;
using BancoReactivos.Api.Seguridad;

namespace BancoReactivos.Api.Tests;

[Collection("api")]
public class AutenticacionTests(ApiFixture api)
{
    private const string Omitir = "Defina SBR_TEST_CONNECTION para las pruebas de integración.";

    private async Task<HttpResponseMessage> Login(HttpClient c, string usuario, string password) =>
        await c.PostAsJsonAsync("/api/auth/login", new LoginSolicitud(api.CorreoDe(usuario), password));

    [SkippableFact]
    public async Task Login_correcto_crea_sesion_con_el_rol()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var c = await api.ClienteAsync("it_capt1");

        var r = await c.GetAsync("/api/auth/yo");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var yo = await r.Content.ReadFromJsonAsync<Dictionary<string, object>>();
        Assert.Equal("CAPT", yo!["rol"].ToString());
        Assert.Equal("it_capt1", yo["nombreUsuario"].ToString());
    }

    [SkippableFact]
    public async Task Sin_sesion_el_acceso_se_rechaza_con_401()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var c = api.CrearCliente();

        Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetAsync("/api/reactivos")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetAsync("/api/catalogos/areas")).StatusCode);
    }

    [SkippableFact]
    public async Task Contrasena_incorrecta_y_usuario_inexistente_dan_la_misma_respuesta()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var c = api.CrearCliente();

        var malaClave = await Login(c, "it_capt2", "incorrecta");
        var noExiste = await Login(c, "no_existe_" + Guid.NewGuid().ToString("N")[..6], "incorrecta");

        Assert.Equal(HttpStatusCode.Unauthorized, malaClave.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, noExiste.StatusCode);
        // mismo cuerpo salvo el identificador de traza (no revela si la cuenta existe)
        var a = await malaClave.Content.ReadFromJsonAsync<Microsoft.AspNetCore.Mvc.ProblemDetails>();
        var b = await noExiste.Content.ReadFromJsonAsync<Microsoft.AspNetCore.Mvc.ProblemDetails>();
        Assert.Equal((a!.Status, a.Title, a.Detail), (b!.Status, b.Title, b.Detail));
        api.Ejecutar("UPDATE dbo.Usuario SET IntentosFallidos = 0 WHERE NombreUsuario = 'it_capt2'");
    }

    [SkippableFact]
    public async Task Usuario_inactivo_no_puede_iniciar_sesion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        var r = await Login(api.CrearCliente(), "it_inactivo", ApiFixture.Password);

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [SkippableFact]
    public async Task Tras_5_intentos_fallidos_la_cuenta_se_bloquea_aun_con_la_contrasena_correcta()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        api.Ejecutar("UPDATE dbo.Usuario SET IntentosFallidos = 0, BloqueadoHasta = NULL WHERE NombreUsuario = 'it_bloqueo'");
        var c = api.CrearCliente();

        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.Unauthorized, (await Login(c, "it_bloqueo", "mala")).StatusCode);

        var bloqueado = await Login(c, "it_bloqueo", ApiFixture.Password);
        Assert.Equal(HttpStatusCode.Locked, bloqueado.StatusCode);
        Assert.True(api.Escalar<bool>("SELECT CASE WHEN BloqueadoHasta > SYSDATETIME() THEN 1 ELSE 0 END FROM dbo.Usuario WHERE NombreUsuario = 'it_bloqueo'"));

        // al vencer el bloqueo vuelve a entrar y el contador queda en cero
        api.Ejecutar("UPDATE dbo.Usuario SET BloqueadoHasta = DATEADD(MINUTE, -1, SYSDATETIME()) WHERE NombreUsuario = 'it_bloqueo'");
        Assert.Equal(HttpStatusCode.OK, (await Login(c, "it_bloqueo", ApiFixture.Password)).StatusCode);
        Assert.Equal(0, api.Escalar<int>("SELECT IntentosFallidos FROM dbo.Usuario WHERE NombreUsuario = 'it_bloqueo'"));
    }

    [SkippableFact]
    public async Task Un_login_exitoso_reinicia_el_contador_de_intentos()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        api.Ejecutar("UPDATE dbo.Usuario SET IntentosFallidos = 0, BloqueadoHasta = NULL WHERE NombreUsuario = 'it_capt2'");
        var c = api.CrearCliente();

        await Login(c, "it_capt2", "mala");
        await Login(c, "it_capt2", "mala");
        Assert.Equal(2, api.Escalar<int>("SELECT IntentosFallidos FROM dbo.Usuario WHERE NombreUsuario = 'it_capt2'"));

        Assert.Equal(HttpStatusCode.OK, (await Login(c, "it_capt2", ApiFixture.Password)).StatusCode);
        Assert.Equal(0, api.Escalar<int>("SELECT IntentosFallidos FROM dbo.Usuario WHERE NombreUsuario = 'it_capt2'"));
        Assert.NotNull(api.Escalar<DateTime?>("SELECT UltimoAcceso FROM dbo.Usuario WHERE NombreUsuario = 'it_capt2'"));
    }

    [SkippableFact]
    public async Task La_contrasena_se_guarda_solo_como_hash_con_sal()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        var hash = api.Escalar<string>("SELECT PasswordHash FROM dbo.Usuario WHERE NombreUsuario = 'it_admin'");

        Assert.DoesNotContain(ApiFixture.Password, hash);
        Assert.StartsWith("AQAAAA", hash);   // formato PBKDF2 de ASP.NET Identity (versión 3)
    }

    [SkippableFact]
    public async Task Logout_cierra_la_sesion()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var c = await api.ClienteAsync("it_juez1");

        Assert.Equal(HttpStatusCode.NoContent, (await c.PostAsync("/api/auth/logout", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetAsync("/api/auth/yo")).StatusCode);
    }

    [SkippableFact]
    public async Task Una_baja_de_usuario_invalida_la_sesion_abierta()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);
        var c = await api.ClienteAsync("it_baja");
        api.Ejecutar("UPDATE dbo.Usuario SET Activo = 0 WHERE NombreUsuario = 'it_baja'");

        try { Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetAsync("/api/auth/yo")).StatusCode); }
        finally { api.Ejecutar("UPDATE dbo.Usuario SET Activo = 1 WHERE NombreUsuario = 'it_baja'"); }
    }

    [SkippableFact]
    public async Task Cookie_de_sesion_es_httponly_samesite_strict()
    {
        Skip.If(ApiFixture.Conexion is null, Omitir);

        var r = await Login(api.CrearCliente(), "it_dis", ApiFixture.Password);

        var cookie = r.Headers.GetValues("Set-Cookie").Single(h => h.StartsWith("sbr.sesion="));
        Assert.Contains("httponly", cookie, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("samesite=strict", cookie, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("secure", cookie, StringComparison.OrdinalIgnoreCase);
    }
}
