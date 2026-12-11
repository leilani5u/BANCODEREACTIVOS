using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Infraestructura;

/// <summary>
/// Solo Desarrollo (Desarrollo:SembrarUsuarios = true): crea un usuario por rol y la llave de cifrado local
/// si la base está vacía. En otros ambientes los usuarios los da de alta el ADMIN.
/// </summary>
public static class DatosDesarrollo
{
    public static async Task SembrarAsync(IServiceProvider servicios, IConfiguration cfg, ILogger log)
    {
        var contrasena = cfg["Desarrollo:PasswordInicial"];
        if (string.IsNullOrWhiteSpace(contrasena)) return;

        var hasher = servicios.GetRequiredService<IPasswordHasher<UsuarioCredencial>>();
        await using var cn = new SqlConnection(cfg.GetConnectionString("BancoReactivos"));
        await cn.OpenAsync();

        var alias = cfg.GetSection("Cifrado:Local:Aliases").Get<string[]>()?.FirstOrDefault() ?? "desarrollo";
        if (await cn.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM dbo.CatLlaveCifrado WHERE Activa = 1") == 0)
        {
            await cn.ExecuteAsync("INSERT dbo.CatLlaveCifrado (Alias) VALUES (@alias)", new { alias });
            log.LogWarning("Desarrollo: se registró la llave de cifrado '{Alias}'.", alias);
        }

        if (await cn.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM dbo.Usuario") > 0) return;

        foreach (var (rol, usuario) in new[] { (Roles.Admin, "admin"), (Roles.Capturista, "capturista"), (Roles.Juez, "juez"), (Roles.Diseñador, "diseñador") })
        {
            await cn.ExecuteAsync(
                @"INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash)
                  SELECT RolId, @usuario, @usuario, N'Desarrollo', @usuario + N'@seg.guanajuato.gob.mx', @hash FROM dbo.Rol WHERE Clave = @rol",
                new { usuario, rol, hash = hasher.HashPassword(null!, contrasena) });
        }
        log.LogWarning("Desarrollo: se crearon los usuarios admin, capturista, juez y diseñador con la contraseña inicial configurada.");
    }
}
