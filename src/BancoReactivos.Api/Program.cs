using BancoReactivos.Api.Administracion;
using BancoReactivos.Api.Auditoria;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Evaluacion;
using BancoReactivos.Api.Examenes;
using BancoReactivos.Api.Ia;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using BancoReactivos.Cifrado;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using System.Threading.RateLimiting;

var builder = WebApplication.CreateBuilder(args);

builder.WebHost.ConfigureKestrel(k => k.Limits.MaxRequestBodySize = 1024 * 1024);   // por omisión 1 MB; los endpoints de reactivos lo amplían

// ---- Cifrado ----
builder.Services.AddCifradoReactivos(builder.Configuration);
builder.Services.AddSingleton<LlaveCatalogoSql>();
builder.Services.AddSingleton<ILlaveCatalogo>(sp => sp.GetRequiredService<LlaveCatalogoSql>());

// ---- Seguridad ----
builder.Services.Configure<SeguridadOptions>(builder.Configuration.GetSection(SeguridadOptions.Seccion));
builder.Services.AddHttpContextAccessor();
builder.Services.AddMemoryCache();
builder.Services.AddSingleton<IPasswordHasher<UsuarioCredencial>, PasswordHasher<UsuarioCredencial>>();
builder.Services.AddSingleton<PoliticaContrasena>();
builder.Services.AddScoped<IUsuarioActual, UsuarioActual>();
builder.Services.AddScoped<ServicioAutenticacion>();
builder.Services.AddScoped<CartaServicio>();

var seguridad = builder.Configuration.GetSection(SeguridadOptions.Seccion).Get<SeguridadOptions>() ?? new SeguridadOptions();
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.Cookie.Name = "sbr.sesion";
        o.Cookie.HttpOnly = true;
        o.Cookie.SameSite = SameSiteMode.Strict;
        o.Cookie.SecurePolicy = builder.Environment.IsDevelopment() ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
        o.ExpireTimeSpan = TimeSpan.FromMinutes(seguridad.MinutosSesion);   // sesión con expiración
        o.SlidingExpiration = true;
        o.Events.OnValidatePrincipal = ValidadorSesion.ValidarAsync;
        // API: responder códigos en lugar de redirigir a una página de inicio de sesión
        o.Events.OnRedirectToLogin = c => { c.Response.StatusCode = StatusCodes.Status401Unauthorized; return Task.CompletedTask; };
        o.Events.OnRedirectToAccessDenied = c => { c.Response.StatusCode = StatusCodes.Status403Forbidden; return Task.CompletedTask; };
    });
builder.Services.AddAuthorization(o =>
{
    o.AddPolicy(AdministracionEndpoints.PoliticaAdmin, p => p.RequireRole(Roles.Admin));
    // Todo endpoint exige sesión salvo que declare AllowAnonymous: un endpoint nuevo nunca queda público por omisión.
    o.FallbackPolicy = new Microsoft.AspNetCore.Authorization.AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build();
});

// Límite por IP en el inicio de sesión (el bloqueo por cuenta no frena el relleno de credenciales ni el sondeo de usuarios).
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy("login", http => RateLimitPartition.GetFixedWindowLimiter(
        http.Connection.RemoteIpAddress?.ToString() ?? "desconocida",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = seguridad.LoginPorMinuto, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
});

// ---- Datos y reactivos ----
builder.Services.AddScoped<FabricaConexiones>();
builder.Services.AddScoped<ReactivoRepositorio>();
builder.Services.AddScoped<ReactivoServicio>();
builder.Services.AddScoped<LinajeServicio>();
builder.Services.AddScoped<EvaluacionServicio>();
builder.Services.AddScoped<BancoReactivos.Api.RevisionPar.RevisionParServicio>();
builder.Services.AddScoped<BancoReactivos.Api.Avisos.AvisoServicio>();
builder.Services.AddScoped<ExamenServicio>();
builder.Services.AddScoped<BancoReactivos.Api.Examenes.ExportacionExamenServicio>();
builder.Services.AddScoped<BitacoraServicio>();
builder.Services.AddScoped<ReporteServicio>();
builder.Services.AddScoped<UsuarioAdminServicio>();
builder.Services.AddScoped<CatalogoAdminServicio>();
builder.Services.AddScoped<LlaveServicio>();
builder.Services.AddScoped<DiagnosticoServicio>();
builder.Services.AddScoped<DiagnosticoCargaServicio>();
builder.Services.Configure<AuditoriaOptions>(builder.Configuration.GetSection(AuditoriaOptions.Seccion));
builder.Services.Configure<InterfazOptions>(builder.Configuration.GetSection(InterfazOptions.Seccion));

// ---- Asistente de IA (Azure OpenAI) para el alta de reactivos ----
builder.Services.Configure<IaOptions>(builder.Configuration.GetSection(IaOptions.Seccion));
builder.Services.AddHttpClient<IClienteIa, ClienteAzureOpenAI>(c => c.Timeout = TimeSpan.FromMinutes(5));   // el tope real lo pone IA:AzureOpenAI:SegundosEspera
builder.Services.AddScoped<SugerenciaIaServicio>();
builder.Services.AddScoped<RevisionJuezIaServicio>();

builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<ManejadorExcepciones>();

var app = builder.Build();

// Las llaves en archivo son solo para desarrollo: producción debe usar el almacén de llaves.
if (!app.Environment.IsDevelopment() && app.Configuration["Cifrado:Proveedor"] is null or "Local")
    throw new InvalidOperationException("Cifrado:Proveedor debe ser 'AzureKeyVault' fuera de Desarrollo.");

// Desarrollo con llaves locales: no generar llaves nuevas sobre una base que ya tiene contenido cifrado.
if (app.Environment.IsDevelopment() && app.Configuration["Cifrado:Proveedor"] is null or "Local")
    await VerificacionLlavesLocales.ExigirAsync(app.Configuration, app.Logger);

if (app.Environment.IsDevelopment() && app.Configuration.GetValue<bool>("Desarrollo:SembrarUsuarios"))
    await DatosDesarrollo.SembrarAsync(app.Services, app.Configuration, app.Logger);

app.UseExceptionHandler();
if (!app.Environment.IsDevelopment()) app.UseHsts();
app.UseHttpsRedirection();

// Cabeceras de seguridad. El front compilado no usa scripts ni estilos de otros orígenes.
app.Use(async (contexto, siguiente) =>
{
    var h = contexto.Response.Headers;
    h["X-Content-Type-Options"] = "nosniff";
    h["X-Frame-Options"] = "DENY";
    h["Referrer-Policy"] = "no-referrer";
    h["Content-Security-Policy"] = "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; " +
                                   "object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none'";
    // Las respuestas de la API llevan datos sensibles (contraseñas temporales, reactivos, bitácora): no se guardan en caché.
    if (contexto.Request.Path.StartsWithSegments("/api"))
    {
        h.CacheControl = "no-store";
        h.Pragma = "no-cache";
    }
    // Solo la captura de reactivos (texto e imágenes en Base64) admite cuerpos grandes.
    if (contexto.Request.Path.StartsWithSegments("/api/reactivos") && !HttpMethods.IsGet(contexto.Request.Method)
        && contexto.Features.Get<Microsoft.AspNetCore.Http.Features.IHttpMaxRequestBodySizeFeature>() is { IsReadOnly: false } limite)
        limite.MaxRequestBodySize = 30 * 1024 * 1024;
    await siguiente();
});
// Front React compilado en wwwroot (web/ → npm run build). Los archivos de /assets llevan el hash del contenido en su
// nombre y nunca cambian, así que se guardan un año; el resto (index.html, logos, fuentes) conserva su nombre aunque
// cambie su contenido, por lo que el navegador debe revalidarlos siempre y no mostrar una versión vieja.
var archivosFront = new StaticFileOptions
{
    OnPrepareResponse = ctx => ctx.Context.Response.Headers.CacheControl =
        ctx.Context.Request.Path.StartsWithSegments("/assets") ? "public, max-age=31536000, immutable" : "no-cache",
};
app.UseDefaultFiles();
app.UseStaticFiles(archivosFront);
app.UseRateLimiter();
app.UseAuthentication();

// Contraseña temporal: hasta cambiarla, la sesión solo puede usar /api/auth y /health dentro de la API. Las rutas
// del front (/sbr, /admin, ...) no se bloquean: deben servir index.html para que el usuario vea la pantalla de cambio.
app.Use(async (contexto, siguiente) =>
{
    if (contexto.User.Identity?.IsAuthenticated == true
        && contexto.Request.Path.StartsWithSegments("/api")
        && contexto.User.HasClaim(Reclamaciones.DebeCambiarPassword, "1")
        && !AutenticacionEndpoints.PermitidaConPasswordTemporal(contexto.Request.Path))
    {
        await Results.Problem(statusCode: 403, title: "Cambio de contraseña requerido",
            detail: "Debe cambiar su contraseña temporal antes de continuar (POST /api/auth/cambiar-password).").ExecuteAsync(contexto);
        return;
    }
    // Carta de confidencialidad (reunión del 03/12/2026): hasta aceptarla, solo /api/auth y /health dentro de la API.
    // Igual que arriba, solo se bloquea /api: las rutas del front (incluida /sbr/carta) siguen sirviendo index.html.
    if (contexto.User.Identity?.IsAuthenticated == true
        && contexto.Request.Path.StartsWithSegments("/api")
        && contexto.User.HasClaim(Reclamaciones.DebeAceptarCarta, "1")
        && !AutenticacionEndpoints.PermitidaConPasswordTemporal(contexto.Request.Path))
    {
        await Results.Problem(statusCode: 403, title: "Carta de confidencialidad pendiente",
            detail: "Debe aceptar la carta de confidencialidad antes de continuar (POST /api/auth/carta/aceptar).").ExecuteAsync(contexto);
        return;
    }
    await siguiente();
});

app.UseAuthorization();

app.MapGet("/health", () => Results.Ok(new { estado = "ok" })).AllowAnonymous();

// Opciones de interfaz para el front (hoy solo la guía por rol). No expone nada sensible.
app.MapGet("/api/configuracion", (Microsoft.Extensions.Options.IOptions<InterfazOptions> o) =>
    Results.Ok(new { guiaActiva = o.Value.GuiaActiva })).AllowAnonymous();
app.MapAutenticacion();
app.MapReactivos();
app.MapEvaluacion();
BancoReactivos.Api.RevisionPar.RevisionParEndpoints.MapRevisionPar(app);
BancoReactivos.Api.Avisos.AvisoEndpoints.MapAvisos(app);
app.MapExamenes();
app.MapAuditoria();
app.MapAdministracion();
app.MapIa();

// Rutas del front (React Router): cualquier ruta que no sea de la API ni /health devuelve index.html.
// Las direcciones con extensión (/assets/app.js, /logo.png) quedan fuera: una ruta que coincide impide que
// UseStaticFiles las sirva, y un archivo que no existe debe dar 404 en lugar de la página de inicio.
app.MapFallbackToFile("{*ruta:regex(^(?!api(/|$)|health)[^.]*$)}", "index.html", archivosFront).AllowAnonymous();

if (app.Environment.IsDevelopment())
{
    // Diagnóstico: cifra y descifra un texto con la llave activa del catálogo (solo Desarrollo).
    app.MapGet("/health/cifrado", async (IServicioCifrado cifrado, CancellationToken ct) =>
    {
        const string texto = "prueba de cifrado";
        using var clave = await cifrado.NuevaClaveDatosAsync(ct);
        var protegido = await cifrado.ProtegerTextoAsync(clave, texto, CampoCifrado.ReactivoDescripcion, ct);
        var recuperado = cifrado.DescifrarTexto(clave, protegido.Cifrado, CampoCifrado.ReactivoDescripcion);
        return Results.Ok(new
        {
            estado = recuperado == texto ? "ok" : "falla",
            llaveCifradoId = clave.LlaveCifradoId,
            bytesCifrados = protegido.Cifrado.Length,
            hmacHex = Convert.ToHexString(protegido.Hmac),
        });
    }).AllowAnonymous();
}

app.Run();

public partial class Program;
