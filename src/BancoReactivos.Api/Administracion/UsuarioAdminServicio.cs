using System.Net.Mail;
using System.Text.RegularExpressions;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Reactivos;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Caching.Memory;

namespace BancoReactivos.Api.Administracion;

/// <summary>
/// Administración de usuarios (RF-02): alta, edición, baja lógica, cambio de rol y restablecimiento de contraseña.
/// Garantías: nunca se devuelve ni se guarda una contraseña en claro; el administrador no puede darse de baja, cambiarse
/// el rol ni restablecerse la contraseña a sí mismo (así siempre queda al menos un administrador activo: quien actúa);
/// y cada cambio de cuenta invalida de inmediato las sesiones abiertas del usuario.
/// </summary>
internal sealed partial class UsuarioAdminServicio(
    FabricaConexiones fabrica,
    IUsuarioActual usuario,
    IPasswordHasher<UsuarioCredencial> hasher,
    PoliticaContrasena politica,
    IMemoryCache cache)
{
    private const string SelectResumen = @"SELECT u.UsuarioId, u.NombreUsuario, u.Nombre, u.ApellidoPaterno, u.ApellidoMaterno, u.Correo,
            u.RolId, r.Clave AS Rol, r.Nombre AS RolNombre, u.Activo, u.DebeCambiarPassword, u.UltimoAcceso, u.FechaCreacion,
            CAST(CASE WHEN u.BloqueadoHasta > SYSDATETIME() THEN 1 ELSE 0 END AS bit) AS Bloqueado,
            ra.Ids AS RolesAdicionalesIds, ra.Nombres AS RolesAdicionalesNombres
        FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId
        OUTER APPLY (SELECT STRING_AGG(CAST(a.RolId AS varchar(10)), ',') WITHIN GROUP (ORDER BY x.Nombre) AS Ids,
                            STRING_AGG(x.Nombre, N', ') WITHIN GROUP (ORDER BY x.Nombre) AS Nombres
                     FROM dbo.UsuarioRolAdicional a JOIN dbo.Rol x ON x.RolId = a.RolId WHERE a.UsuarioId = u.UsuarioId) ra";

    private sealed class Objetivo
    {
        public int UsuarioId { get; set; }
        public string NombreUsuario { get; set; } = "";
        public int RolId { get; set; }
        public string Rol { get; set; } = "";
        public bool Activo { get; set; }
        /// <summary>Roles adicionales actuales (script 029).</summary>
        public List<int> Adicionales { get; set; } = [];
    }

    // ---------- Consulta ----------

    public async Task<Pagina<UsuarioResumen>> ListarAsync(FiltroUsuarios f, CancellationToken ct)
    {
        var pagina = Math.Max(1, f.Pagina ?? 1);
        var tamano = Math.Clamp(f.Tamano ?? 20, 1, 100);
        const string filtro = @"WHERE (@texto IS NULL OR u.NombreUsuario LIKE @texto ESCAPE '\' OR u.Correo LIKE @texto ESCAPE '\'
                                       OR (u.Nombre + N' ' + u.ApellidoPaterno) LIKE @texto ESCAPE '\')
                                  AND (@rolId IS NULL OR u.RolId = @rolId
                                       OR EXISTS (SELECT 1 FROM dbo.UsuarioRolAdicional a WHERE a.UsuarioId = u.UsuarioId AND a.RolId = @rolId))
                                  AND (@activo IS NULL OR u.Activo = @activo)";
        var p = new
        {
            texto = string.IsNullOrWhiteSpace(f.Texto) ? null : "%" + Sql.EscaparLike(f.Texto.Trim()) + "%",
            rolId = f.RolId, activo = f.Activo, salto = (pagina - 1) * tamano, cantidad = tamano,
        };

        await using var cn = await fabrica.AbrirAsync(ct);
        var total = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            $"SELECT COUNT(*) FROM dbo.Usuario u {filtro} OPTION (RECOMPILE)", p, cancellationToken: ct));
        var filas = (await cn.QueryAsync<UsuarioResumen>(new CommandDefinition(
            $"{SelectResumen} {filtro} ORDER BY u.NombreUsuario OFFSET @salto ROWS FETCH NEXT @cantidad ROWS ONLY OPTION (RECOMPILE)",
            p, cancellationToken: ct))).ToList();
        return new Pagina<UsuarioResumen> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
    }

    public async Task<UsuarioResumen> ObtenerAsync(int id, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return await ResumenAsync(cn, id, ct);
    }

    // ---------- Alta ----------

    public async Task<UsuarioConPassword> CrearAsync(UsuarioEntrada e, CancellationToken ct)
    {
        var errores = ValidarDatos(e.Nombre, e.ApellidoPaterno, e.ApellidoMaterno, e.Correo);
        var nombreUsuario = e.NombreUsuario?.Trim() ?? "";
        if (!NombreUsuarioValido().IsMatch(nombreUsuario))
            errores["nombreUsuario"] = ["Use de 3 a 50 caracteres: letras, números, punto, guion o guion bajo."];
        var password = ResolverPassword(e.Password, e.GenerarPassword, nombreUsuario, errores, out var generada);
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        await ExigirRolActivoAsync(cn, e.RolId, ct);
        var adicionales = await AdicionalesValidosAsync(cn, e.RolId, e.RolesAdicionales, ct);

        await using var tx = await cn.BeginTransactionAsync(ct);
        var id = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"INSERT dbo.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, ApellidoMaterno, Correo, PasswordHash, DebeCambiarPassword)
              VALUES (@rolId, @nombreUsuario, @nombre, @apellidoPaterno, @apellidoMaterno, @correo, @hash, 1);
              SELECT CAST(SCOPE_IDENTITY() AS int);",
            new
            {
                rolId = e.RolId, nombreUsuario, nombre = e.Nombre.Trim(), apellidoPaterno = e.ApellidoPaterno.Trim(),
                apellidoMaterno = Vacio(e.ApellidoMaterno), correo = e.Correo.Trim(), hash = hasher.HashPassword(null!, password!),
            }, tx, cancellationToken: ct));
        await GuardarAdicionalesAsync(cn, tx, id, [], adicionales, ct);
        await tx.CommitAsync(ct);

        return new UsuarioConPassword { Usuario = await ResumenAsync(cn, id, ct), PasswordTemporal = generada };
    }

    // ---------- Edición y cambio de rol ----------

    public async Task<UsuarioResumen> ActualizarAsync(int id, UsuarioActualizacion e, CancellationToken ct)
    {
        var errores = ValidarDatos(e.Nombre, e.ApellidoPaterno, e.ApellidoMaterno, e.Correo);
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var o = await CargarAsync(cn, id, ct);
        // Sin lista de adicionales se conservan los actuales (menos el que pase a ser el principal).
        var adicionales = e.RolesAdicionales is null
            ? o.Adicionales.Where(r => r != e.RolId).ToList()
            : await AdicionalesValidosAsync(cn, e.RolId, e.RolesAdicionales, ct);
        var cambiaRol = e.RolId != o.RolId || !adicionales.Order().SequenceEqual(o.Adicionales.Order());
        if (cambiaRol)
        {
            if (id == usuario.Id) throw new ConflictoException("No puede cambiar sus propios roles.");
            if (e.RolId != o.RolId) await ExigirRolActivoAsync(cn, e.RolId, ct);
            await ExigirSinAsignacionesPendientesAsync(cn, o, await ClavesAsync(cn, [e.RolId, .. adicionales], ct), ct);
        }

        await using var tx = await cn.BeginTransactionAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE dbo.Usuario
              SET Nombre = @nombre, ApellidoPaterno = @apellidoPaterno, ApellidoMaterno = @apellidoMaterno, Correo = @correo,
                  RolId = @rolId, VersionSesion = VersionSesion + CASE WHEN @cambiaRol = 1 THEN 1 ELSE 0 END
              WHERE UsuarioId = @id",
            new
            {
                id, rolId = e.RolId, cambiaRol, nombre = e.Nombre.Trim(), apellidoPaterno = e.ApellidoPaterno.Trim(),
                apellidoMaterno = Vacio(e.ApellidoMaterno), correo = e.Correo.Trim(),
            }, tx, cancellationToken: ct));
        if (cambiaRol) await GuardarAdicionalesAsync(cn, tx, id, o.Adicionales, adicionales, ct);
        await tx.CommitAsync(ct);
        if (cambiaRol) ValidadorSesion.Invalidar(cache, id);
        return await ResumenAsync(cn, id, ct);
    }

    // ---------- Baja y alta lógicas ----------

    public async Task<UsuarioResumen> DarDeBajaAsync(int id, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var o = await CargarAsync(cn, id, ct);
        if (id == usuario.Id) throw new ConflictoException("No puede dar de baja su propia cuenta.");
        if (!o.Activo) throw new ConflictoException("El usuario ya está dado de baja.");
        await ExigirSinAsignacionesPendientesAsync(cn, o, [], ct);

        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.Usuario SET Activo = 0, VersionSesion = VersionSesion + 1 WHERE UsuarioId = @id", new { id }, cancellationToken: ct));
        ValidadorSesion.Invalidar(cache, id);
        return await ResumenAsync(cn, id, ct);
    }

    public async Task<UsuarioResumen> ReactivarAsync(int id, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var o = await CargarAsync(cn, id, ct);
        if (o.Activo) throw new ConflictoException("El usuario ya está activo.");
        await ExigirRolActivoAsync(cn, o.RolId, ct);

        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.Usuario SET Activo = 1, IntentosFallidos = 0, BloqueadoHasta = NULL WHERE UsuarioId = @id", new { id }, cancellationToken: ct));
        return await ResumenAsync(cn, id, ct);
    }

    // ---------- Contraseña y bloqueo ----------

    /// <summary>
    /// Restablece la contraseña: la nueva es temporal (el usuario debe cambiarla al entrar), desbloquea la cuenta y cierra
    /// sus sesiones abiertas. El administrador no puede restablecer la propia (use el cambio de contraseña).
    /// </summary>
    public async Task<UsuarioConPassword> RestablecerPasswordAsync(int id, RestablecerPasswordSolicitud s, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var o = await CargarAsync(cn, id, ct);
        if (id == usuario.Id) throw new ConflictoException("Para cambiar su propia contraseña use el cambio de contraseña.");

        var errores = new Dictionary<string, string[]>();
        var password = ResolverPassword(s.Password, s.GenerarPassword, o.NombreUsuario, errores, out var generada);
        if (errores.Count > 0) throw new ValidacionException(errores);

        await cn.ExecuteAsync(new CommandDefinition(
            @"UPDATE dbo.Usuario
              SET PasswordHash = @hash, DebeCambiarPassword = 1, IntentosFallidos = 0, BloqueadoHasta = NULL,
                  VersionSesion = VersionSesion + 1
              WHERE UsuarioId = @id", new { id, hash = hasher.HashPassword(null!, password!) }, cancellationToken: ct));
        ValidadorSesion.Invalidar(cache, id);
        return new UsuarioConPassword { Usuario = await ResumenAsync(cn, id, ct), PasswordTemporal = generada };
    }

    public async Task<UsuarioResumen> DesbloquearAsync(int id, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        await CargarAsync(cn, id, ct);
        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.Usuario SET IntentosFallidos = 0, BloqueadoHasta = NULL WHERE UsuarioId = @id", new { id }, cancellationToken: ct));
        return await ResumenAsync(cn, id, ct);
    }

    // ---------- Apoyo ----------

    private string? ResolverPassword(string? password, bool generar, string nombreUsuario,
        Dictionary<string, string[]> errores, out string? generada)
    {
        generada = null;
        if (generar)
        {
            generada = politica.Generar();
            return generada;
        }
        var problemas = politica.Validar(password, nombreUsuario);
        if (problemas.Length > 0) errores["password"] = problemas;
        return password;
    }

    private static Dictionary<string, string[]> ValidarDatos(string? nombre, string? paterno, string? materno, string? correo)
    {
        var errores = new Dictionary<string, string[]>();
        if (string.IsNullOrWhiteSpace(nombre)) errores["nombre"] = ["El nombre es obligatorio."];
        else if (nombre.Trim().Length > 80) errores["nombre"] = ["El nombre admite hasta 80 caracteres."];
        if (string.IsNullOrWhiteSpace(paterno)) errores["apellidoPaterno"] = ["El apellido paterno es obligatorio."];
        else if (paterno.Trim().Length > 80) errores["apellidoPaterno"] = ["El apellido paterno admite hasta 80 caracteres."];
        if (materno is { Length: > 80 }) errores["apellidoMaterno"] = ["El apellido materno admite hasta 80 caracteres."];
        if (!CorreoValido(correo)) errores["correo"] = ["Indique un correo electrónico válido (hasta 150 caracteres)."];
        return errores;
    }

    private static bool CorreoValido(string? correo)
    {
        if (string.IsNullOrWhiteSpace(correo) || correo.Trim().Length > 150) return false;
        return MailAddress.TryCreate(correo.Trim(), out var m) && m.Address == correo.Trim() && correo.Contains('@');
    }

    private static string? Vacio(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();

    private static async Task<UsuarioResumen> ResumenAsync(SqlConnection cn, int id, CancellationToken ct) =>
        await cn.QuerySingleOrDefaultAsync<UsuarioResumen>(new CommandDefinition(
            $"{SelectResumen} WHERE u.UsuarioId = @id", new { id }, cancellationToken: ct))
        ?? throw new NoEncontradoException("El usuario no existe.");

    private static async Task<Objetivo> CargarAsync(SqlConnection cn, int id, CancellationToken ct)
    {
        var o = await cn.QuerySingleOrDefaultAsync<Objetivo>(new CommandDefinition(
            @"SELECT u.UsuarioId, u.NombreUsuario, u.RolId, r.Clave AS Rol, u.Activo
              FROM dbo.Usuario u JOIN dbo.Rol r ON r.RolId = u.RolId WHERE u.UsuarioId = @id", new { id }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El usuario no existe.");
        o.Adicionales = (await cn.QueryAsync<int>(new CommandDefinition(
            "SELECT RolId FROM dbo.UsuarioRolAdicional WHERE UsuarioId = @id", new { id }, cancellationToken: ct))).ToList();
        return o;
    }

    /// <summary>Roles adicionales sin repetir y sin el principal; cada uno debe existir y estar activo.</summary>
    private static async Task<List<int>> AdicionalesValidosAsync(SqlConnection cn, int principal, List<int>? pedidos, CancellationToken ct)
    {
        var ids = (pedidos ?? []).Distinct().Where(r => r != principal).ToList();
        if (ids.Count == 0) return ids;
        var activos = (await cn.QueryAsync<int>(new CommandDefinition(
            "SELECT RolId FROM dbo.Rol WHERE Activo = 1 AND RolId IN @ids", new { ids }, cancellationToken: ct))).ToHashSet();
        if (ids.Any(r => !activos.Contains(r)))
            throw new ValidacionException("rolesAdicionales", "Algún rol adicional no existe o está inactivo.");
        return ids;
    }

    private static async Task<List<string>> ClavesAsync(SqlConnection cn, List<int> ids, CancellationToken ct) =>
        (await cn.QueryAsync<string>(new CommandDefinition(
            "SELECT Clave FROM dbo.Rol WHERE RolId IN @ids", new { ids }, cancellationToken: ct))).ToList();

    /// <summary>Deja en dbo.UsuarioRolAdicional exactamente <paramref name="nuevos"/>; el trigger lo anota en la bitácora.</summary>
    private async Task GuardarAdicionalesAsync(SqlConnection cn, System.Data.Common.DbTransaction tx, int id,
        List<int> actuales, List<int> nuevos, CancellationToken ct)
    {
        foreach (var rolId in actuales.Except(nuevos))
            await cn.ExecuteAsync(new CommandDefinition(
                "DELETE dbo.UsuarioRolAdicional WHERE UsuarioId = @id AND RolId = @rolId", new { id, rolId }, tx, cancellationToken: ct));
        foreach (var rolId in nuevos.Except(actuales))
            await cn.ExecuteAsync(new CommandDefinition(
                @"INSERT dbo.UsuarioRolAdicional (UsuarioId, RolId, AsignadoPorUsuarioId)
                  SELECT @id, @rolId, @admin WHERE NOT EXISTS (SELECT 1 FROM dbo.UsuarioRolAdicional WHERE UsuarioId = @id AND RolId = @rolId)",
                new { id, rolId, admin = usuario.Id }, tx, cancellationToken: ct));
    }

    private static async Task ExigirRolActivoAsync(SqlConnection cn, int rolId, CancellationToken ct)
    {
        var activo = await cn.ExecuteScalarAsync<bool?>(new CommandDefinition(
            "SELECT Activo FROM dbo.Rol WHERE RolId = @rolId", new { rolId }, cancellationToken: ct));
        if (activo is not true) throw new ValidacionException("rolId", "El rol no existe o está inactivo.");
    }

    /// <summary>
    /// Un juez con asignaciones pendientes no puede perder el rol de juez (ni darse de baja): primero se cancelan o se
    /// reasignan. Lo mismo para el revisor par con revisiones pendientes (script 026). <paramref name="conserva"/> son
    /// las claves de los roles que tendrá después del cambio (vacío en la baja).
    /// </summary>
    private static async Task ExigirSinAsignacionesPendientesAsync(SqlConnection cn, Objetivo o, List<string> conserva, CancellationToken ct)
    {
        if (!conserva.Any(Roles.EsRevisorPar))
        {
            var revisiones = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
                "SELECT COUNT(*) FROM dbo.RevisionPar WHERE RevisorUsuarioId = @id AND EstatusRevisionParId = 1",
                new { id = o.UsuarioId }, cancellationToken: ct));
            if (revisiones > 0)
                throw new ConflictoException($"El revisor par tiene {revisiones} revisión(es) pendiente(s): cancélelas antes.");
        }
        if (conserva.Contains(Roles.Juez)) return;
        var pendientes = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            "SELECT COUNT(*) FROM dbo.ReactivoAsignacion WHERE JuezUsuarioId = @id AND EstatusAsignacionId IN (1, 2)",
            new { id = o.UsuarioId }, cancellationToken: ct));
        if (pendientes > 0)
            throw new ConflictoException($"El juez tiene {pendientes} asignación(es) pendiente(s): cancélelas o reasígnelas antes.");
    }

    [GeneratedRegex(@"^[A-Za-z0-9._-]{3,50}$")]
    private static partial Regex NombreUsuarioValido();
}
