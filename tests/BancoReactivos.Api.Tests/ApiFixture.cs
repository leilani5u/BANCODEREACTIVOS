using System.Net.Http.Json;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Tests;

/// <summary>
/// Levanta la API completa (cookies, autorización, cifrado, SQL Server) contra una base creada con los scripts
/// 001 a 007. Requiere la variable de entorno SBR_TEST_CONNECTION; sin ella las pruebas se omiten.
/// Los datos de prueba se conservan (la bitácora es inmutable): cada prueba usa claves únicas.
/// </summary>
public sealed class ApiFixture : WebApplicationFactory<Program>, IAsyncLifetime
{
    public const string Password = "Prueba-123!";
    public static readonly string? Conexion = Environment.GetEnvironmentVariable("SBR_TEST_CONNECTION");

    private static readonly (string Usuario, string Rol, bool Activo)[] Usuarios =
    [
        ("it_admin", "ADMIN", true), ("it_capt1", "CAPT", true), ("it_capt2", "CAPT", true),
        ("it_juez1", "JUEZ", true), ("it_juez2", "JUEZ", true), ("it_dis", "DISEÑADOR", true),
        ("it_inactivo", "CAPT", false), ("it_bloqueo", "CAPT", true), ("it_baja", "CAPT", true),
    ];

    public int AreaId { get; private set; }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Development");
        builder.UseSetting("ConnectionStrings:BancoReactivos", Conexion ?? "");
        builder.UseSetting("Cifrado:Proveedor", "Local");
        builder.UseSetting("Cifrado:Local:Directorio", Path.Combine(Path.GetTempPath(), "sbr-test-llaves"));
        builder.UseSetting("Desarrollo:SembrarUsuarios", "false");
        builder.UseSetting("Seguridad:LoginPorMinuto", "100000");   // las pruebas inician sesión muchas veces desde la misma IP
        // topes de exportación bajos para poder probarlos con pocas filas
        builder.UseSetting("Auditoria:MaxFilasExportacion", "100");
        builder.UseSetting("Auditoria:MaxFilasExportacionDescifrada", "40");
    }

    public async Task InitializeAsync()
    {
        if (Conexion is null) return;
        await using var cn = Abrir();
        // La API de pruebas usa el proveedor local con la llave 'desarrollo': debe ser la activa del catálogo
        // (otras pruebas, como las de rotación, pueden haber dejado activa otra).
        await cn.ExecuteAsync(
            @"IF NOT EXISTS (SELECT 1 FROM dbo.CatLlaveCifrado WHERE Activa = 1 AND Alias = N'desarrollo')
              BEGIN
                  UPDATE dbo.CatLlaveCifrado SET Activa = 0, FechaRetiro = COALESCE(FechaRetiro, SYSDATETIME()) WHERE Activa = 1;
                  IF EXISTS (SELECT 1 FROM dbo.CatLlaveCifrado WHERE Alias = N'desarrollo')
                      UPDATE dbo.CatLlaveCifrado SET Activa = 1, FechaRetiro = NULL WHERE Alias = N'desarrollo';
                  ELSE
                      INSERT dbo.CatLlaveCifrado (Alias) VALUES (N'desarrollo');
              END");
        AreaId = await cn.ExecuteScalarAsync<int>("SELECT TOP 1 AreaId FROM dbo.CatArea WHERE Activo = 1 ORDER BY AreaId");

        var hash = new PasswordHasher<UsuarioCredencial>().HashPassword(null!, Password);
        foreach (var (usuario, rol, activo) in Usuarios)
        {
            await cn.ExecuteAsync(
                @"IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE NombreUsuario = @usuario)
                    INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash)
                    SELECT RolId, @usuario, @usuario, N'Prueba', @usuario + N'@prueba.test', @hash FROM dbo.Rol WHERE Clave = @rol;
                  UPDATE dbo.Usuario SET Activo = @activo, IntentosFallidos = 0, BloqueadoHasta = NULL, PasswordHash = @hash
                  WHERE NombreUsuario = @usuario;", new { usuario, rol, activo, hash });
        }
    }

    Task IAsyncLifetime.DisposeAsync() => Task.CompletedTask;

    public SqlConnection Abrir()
    {
        var cn = new SqlConnection(Conexion);
        cn.Open();
        return cn;
    }

    public HttpClient CrearCliente() => CreateClient(new WebApplicationFactoryClientOptions
    {
        BaseAddress = new Uri("https://localhost"), HandleCookies = true, AllowAutoRedirect = false,
    });

    /// <summary>Cliente HTTP con la sesión iniciada.</summary>
    public async Task<HttpClient> ClienteAsync(string usuario, string? password = null)
    {
        var cliente = CrearCliente();
        var r = await cliente.PostAsJsonAsync("/api/auth/login", new LoginSolicitud(CorreoDe(usuario), password ?? Password));
        r.EnsureSuccessStatusCode();
        return cliente;
    }

    public int UsuarioId(string usuario)
    {
        using var cn = Abrir();
        return cn.ExecuteScalar<int>("SELECT UsuarioId FROM dbo.Usuario WHERE NombreUsuario = @usuario", new { usuario });
    }

    /// <summary>El login es por correo: las pruebas nombran al usuario y aquí se traduce (si no existe, se manda tal cual).</summary>
    public string CorreoDe(string usuario)
    {
        using var cn = Abrir();
        return cn.ExecuteScalar<string?>("SELECT Correo FROM dbo.Usuario WHERE NombreUsuario = @usuario", new { usuario }) ?? usuario;
    }

    public T Escalar<T>(string sql, object? parametros = null)
    {
        using var cn = Abrir();
        return cn.ExecuteScalar<T>(sql, parametros)!;
    }

    public void Ejecutar(string sql, object? parametros = null)
    {
        using var cn = Abrir();
        cn.Execute(sql, parametros);
    }

    // ---- Atajos del flujo de evaluación (procedimientos de la base de datos) ----
    public void Asignar(int reactivoId, string juez) =>
        Ejecutar("EXEC dbo.usp_AsignarReactivo @reactivoId, @juez, @admin", new { reactivoId, juez = UsuarioId(juez), admin = UsuarioId("it_admin") });

    public void Evaluar(int reactivoId, string juez, decimal puntuacion = 8m, byte dificultad = 3)
    {
        var j = UsuarioId(juez);
        var a = Escalar<int>("SELECT AsignacionId FROM dbo.ReactivoAsignacion WHERE ReactivoId = @reactivoId AND JuezUsuarioId = @j", new { reactivoId, j });
        Ejecutar("EXEC dbo.usp_GuardarEvaluacion @a, @j, @dificultad, @puntuacion, N'ok'", new { a, j, dificultad, puntuacion });
        Ejecutar("EXEC dbo.usp_ConcluirEvaluacion @a, @j", new { a, j });
    }

    // ---- Datos de entrada ----
    public static string ClaveUnica(string prefijo = "T") => prefijo + Guid.NewGuid().ToString("N")[..12];

    public ReactivoEntrada Nuevo(string? clave = null, string? descripcion = null) => new()
    {
        Clave = clave ?? ClaveUnica(), AreaId = AreaId,
        Descripcion = descripcion ?? "¿Cuál es la capital de México? " + Guid.NewGuid(),
        Respuestas =
        [
            new RespuestaEntrada { Texto = "Ciudad de México", EsCorrecta = true },
            new RespuestaEntrada { Texto = "Guadalajara" },
        ],
    };

    public static readonly byte[] PngMinimo = Convert.FromBase64String(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==");
}

[CollectionDefinition("api")]
public sealed class ApiCollection : ICollectionFixture<ApiFixture>;
