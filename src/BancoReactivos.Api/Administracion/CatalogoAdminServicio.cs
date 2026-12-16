using System.Data;
using System.Text.RegularExpressions;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Administracion;

/// <summary>Administración de roles (RF-03) y catálogos de áreas y grados de dificultad (RF-04). Los estatus son de solo consulta.</summary>
internal sealed partial class CatalogoAdminServicio(FabricaConexiones fabrica)
{
    private static readonly HashSet<string> RolesDelSistema = [Roles.Admin, Roles.Capturista, Roles.Elaborador, Roles.RevisorPar, Roles.Juez, Roles.Diseñador];

    // ---------- Roles ----------

    public async Task<List<RolResumen>> RolesAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var roles = (await cn.QueryAsync<RolResumen>(new CommandDefinition(
            @"SELECT r.RolId, r.Clave, r.Nombre, r.Descripcion, r.Activo,
                     (SELECT COUNT(*) FROM dbo.Usuario u WHERE u.Activo = 1 AND (u.RolId = r.RolId
                         OR EXISTS (SELECT 1 FROM dbo.UsuarioRolAdicional a WHERE a.UsuarioId = u.UsuarioId AND a.RolId = r.RolId))) AS NumUsuarios
              FROM dbo.Rol r ORDER BY r.RolId", cancellationToken: ct))).ToList();
        roles.ForEach(r => r.EsDelSistema = RolesDelSistema.Contains(r.Clave));
        return roles;
    }

    /// <summary>
    /// Da de alta un rol en el catálogo. Los permisos de cada rol viven en el código: un rol nuevo puede asignarse a
    /// usuarios, pero no concede acceso a ninguna función hasta que se programe.
    /// </summary>
    public async Task<RolResumen> CrearRolAsync(RolEntrada e, CancellationToken ct)
    {
        var errores = ValidarRol(e.Nombre, e.Descripcion);
        var clave = e.Clave?.Trim().ToUpperInvariant() ?? "";
        if (!ClaveRol().IsMatch(clave))
            errores["clave"] = ["Use de 2 a 20 caracteres: mayúsculas, números o guion bajo, empezando por una letra."];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var id = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"INSERT dbo.Rol (Clave, Nombre, Descripcion) VALUES (@clave, @nombre, @descripcion);
              SELECT CAST(SCOPE_IDENTITY() AS int);",
            new { clave, nombre = e.Nombre.Trim(), descripcion = Vacio(e.Descripcion) }, cancellationToken: ct));
        return await RolAsync(cn, id, ct);
    }

    public async Task<RolResumen> ActualizarRolAsync(int id, RolActualizacion e, CancellationToken ct)
    {
        var errores = ValidarRol(e.Nombre, e.Descripcion);
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var actual = await RolAsync(cn, id, ct);
        if (!e.Activo && actual.Activo)
        {
            if (actual.EsDelSistema) throw new ConflictoException("Los roles del sistema no pueden desactivarse.");
            if (actual.NumUsuarios > 0)
                throw new ConflictoException($"El rol tiene {actual.NumUsuarios} usuario(s) activo(s): cámbieles el rol antes de desactivarlo.");
        }

        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.Rol SET Nombre = @nombre, Descripcion = @descripcion, Activo = @activo WHERE RolId = @id",
            new { id, nombre = e.Nombre.Trim(), descripcion = Vacio(e.Descripcion), activo = e.Activo }, cancellationToken: ct));
        return await RolAsync(cn, id, ct);
    }

    // ---------- Áreas ----------

    public async Task<List<AreaAdmin>> AreasAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return (await cn.QueryAsync<AreaAdmin>(new CommandDefinition(
            @"SELECT a.AreaId, a.Clave, a.Nombre, a.Activo,
                     (SELECT COUNT(*) FROM dbo.Reactivo r WHERE r.AreaId = a.AreaId) AS NumReactivos
              FROM dbo.CatArea a ORDER BY a.Nombre", cancellationToken: ct))).ToList();
    }

    public async Task<AreaAdmin> CrearAreaAsync(AreaEntrada e, CancellationToken ct)
    {
        var errores = ValidarArea(e.Nombre);
        var clave = e.Clave?.Trim() ?? "";
        if (!ClaveArea().IsMatch(clave))
            errores["clave"] = ["Use de 1 a 20 caracteres: letras, números, guion o guion bajo."];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        var id = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            "INSERT dbo.CatArea (Clave, Nombre) VALUES (@clave, @nombre); SELECT CAST(SCOPE_IDENTITY() AS int);",
            new { clave, nombre = e.Nombre.Trim() }, cancellationToken: ct));
        return await AreaAsync(cn, id, ct);
    }

    /// <summary>Desactivar un área no afecta a sus reactivos: solo impide capturar nuevos reactivos en ella.</summary>
    public async Task<AreaAdmin> ActualizarAreaAsync(int id, AreaActualizacion e, CancellationToken ct)
    {
        var errores = ValidarArea(e.Nombre);
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        await AreaAsync(cn, id, ct);
        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.CatArea SET Nombre = @nombre, Activo = @activo WHERE AreaId = @id",
            new { id, nombre = e.Nombre.Trim(), activo = e.Activo }, cancellationToken: ct));
        return await AreaAsync(cn, id, ct);
    }

    // ---------- Grados de dificultad ----------

    public async Task<GradoDificultadDto> CrearDificultadAsync(DificultadEntrada e, CancellationToken ct)
    {
        var errores = new Dictionary<string, string[]>();
        if (e.Valor is < 1 or > 10) errores["valor"] = ["El valor de la escala debe estar entre 1 y 10."];
        if (string.IsNullOrWhiteSpace(e.Nombre)) errores["nombre"] = ["El nombre es obligatorio."];
        else if (e.Nombre.Trim().Length > 60) errores["nombre"] = ["El nombre admite hasta 60 caracteres."];
        if (ValidarClaveDificultad(e.Clave) is { } errClave) errores["clave"] = [errClave];
        if (errores.Count > 0) throw new ValidacionException(errores);

        await using var cn = await fabrica.AbrirAsync(ct);
        await using var tx = (SqlTransaction)await cn.BeginTransactionAsync(ct);
        // El identificador no es IDENTITY (valor fijo): se toma el siguiente bajo bloqueo.
        var id = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            "SELECT ISNULL(MAX(GradoDificultadId), 0) + 1 FROM dbo.CatGradoDificultad WITH (UPDLOCK, HOLDLOCK)", transaction: tx, cancellationToken: ct));
        if (id > 255) throw new ConflictoException("El catálogo alcanzó su capacidad máxima.");
        var clave = e.Clave.Trim().ToUpperInvariant();
        if (await cn.ExecuteScalarAsync<bool>(new CommandDefinition(
                "SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.CatGradoDificultad WHERE Clave = @clave AND Activo = 1) THEN 1 ELSE 0 END AS bit)",
                new { clave }, tx, cancellationToken: ct)))
            throw new ValidacionException("clave", $"Ya hay un grado activo con la letra {clave}.");
        await cn.ExecuteAsync(new CommandDefinition(
            "INSERT dbo.CatGradoDificultad (GradoDificultadId, Valor, Nombre, Clave) VALUES (@id, @valor, @nombre, @clave)",
            new { id, valor = e.Valor, nombre = e.Nombre.Trim(), clave }, tx, cancellationToken: ct));
        await tx.CommitAsync(ct);
        return await DificultadAsync(cn, id, ct);
    }

    /// <summary>
    /// Se renombra, se cambia la letra y se activa o retira. El valor numérico NO se toca: ya forma parte
    /// de los promedios de las evaluaciones. Retirar un grado no borra nada: los dictámenes que lo usan
    /// se conservan y la API deja de ofrecerlo (script 018).
    /// </summary>
    public async Task<GradoDificultadDto> ActualizarDificultadAsync(int id, DificultadActualizacion e, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(e.Nombre) || e.Nombre.Trim().Length > 60)
            throw new ValidacionException("nombre", "El nombre es obligatorio y admite hasta 60 caracteres.");
        if (e.Clave is not null && ValidarClaveDificultad(e.Clave) is { } errClave)
            throw new ValidacionException("clave", errClave);

        await using var cn = await fabrica.AbrirAsync(ct);
        var actual = await DificultadAsync(cn, id, ct);
        var clave = e.Clave is null ? actual.Clave : e.Clave.Trim().ToUpperInvariant();
        var activo = e.Activo ?? actual.Activo;
        if (activo && string.IsNullOrEmpty(clave))
            throw new ValidacionException("clave", "Un grado activo necesita su letra.");
        if (activo && !string.IsNullOrEmpty(clave) && await cn.ExecuteScalarAsync<bool>(new CommandDefinition(
                @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.CatGradoDificultad
                                                WHERE Clave = @clave AND Activo = 1 AND GradoDificultadId <> @id)
                                  THEN 1 ELSE 0 END AS bit)",
                new { clave, id }, cancellationToken: ct)))
            throw new ValidacionException("clave", $"Ya hay otro grado activo con la letra {clave}.");

        await cn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.CatGradoDificultad SET Nombre = @nombre, Clave = @clave, Activo = @activo WHERE GradoDificultadId = @id",
            new { id, nombre = e.Nombre.Trim(), clave = string.IsNullOrEmpty(clave) ? null : clave, activo },
            cancellationToken: ct));
        return await DificultadAsync(cn, id, ct);
    }

    /// <returns>Mensaje de error, o null si la letra es válida.</returns>
    private static string? ValidarClaveDificultad(string? clave) =>
        string.IsNullOrWhiteSpace(clave) ? "La letra del grado es obligatoria."
        : clave.Trim().Length != 1 ? "La letra del grado es un solo carácter (F, M, D)."
        : !char.IsAsciiLetter(clave.Trim()[0]) ? "La letra del grado debe ser una letra."
        : null;

    // ---------- Estatus (solo consulta) ----------

    public async Task<CatalogoEstatus> EstatusAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        async Task<List<ElementoCatalogo>> Leer(string tabla, string id) =>   // tabla e id: valores fijos de este método
            (await cn.QueryAsync<ElementoCatalogo>(new CommandDefinition(
                $"SELECT {id} AS Id, Clave, Nombre FROM dbo.{tabla} ORDER BY {id}", cancellationToken: ct))).ToList();
        return new CatalogoEstatus
        {
            Reactivo = await Leer("CatEstatusReactivo", "EstatusReactivoId"),
            Asignacion = await Leer("CatEstatusAsignacion", "EstatusAsignacionId"),
            Examen = await Leer("CatEstatusExamen", "EstatusExamenId"),
        };
    }

    // ---------- Apoyo ----------

    private static Dictionary<string, string[]> ValidarRol(string? nombre, string? descripcion)
    {
        var errores = new Dictionary<string, string[]>();
        if (string.IsNullOrWhiteSpace(nombre)) errores["nombre"] = ["El nombre es obligatorio."];
        else if (nombre.Trim().Length > 60) errores["nombre"] = ["El nombre admite hasta 60 caracteres."];
        if (descripcion is { Length: > 250 }) errores["descripcion"] = ["La descripción admite hasta 250 caracteres."];
        return errores;
    }

    private static Dictionary<string, string[]> ValidarArea(string? nombre)
    {
        var errores = new Dictionary<string, string[]>();
        if (string.IsNullOrWhiteSpace(nombre)) errores["nombre"] = ["El nombre es obligatorio."];
        else if (nombre.Trim().Length > 120) errores["nombre"] = ["El nombre admite hasta 120 caracteres."];
        return errores;
    }

    private static string? Vacio(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();

    private async Task<RolResumen> RolAsync(SqlConnection cn, int id, CancellationToken ct)
    {
        var r = await cn.QuerySingleOrDefaultAsync<RolResumen>(new CommandDefinition(
            @"SELECT r.RolId, r.Clave, r.Nombre, r.Descripcion, r.Activo,
                     (SELECT COUNT(*) FROM dbo.Usuario u WHERE u.Activo = 1 AND (u.RolId = r.RolId
                         OR EXISTS (SELECT 1 FROM dbo.UsuarioRolAdicional a WHERE a.UsuarioId = u.UsuarioId AND a.RolId = r.RolId))) AS NumUsuarios
              FROM dbo.Rol r WHERE r.RolId = @id", new { id }, cancellationToken: ct))
            ?? throw new NoEncontradoException("El rol no existe.");
        r.EsDelSistema = RolesDelSistema.Contains(r.Clave);
        return r;
    }

    private static async Task<AreaAdmin> AreaAsync(SqlConnection cn, int id, CancellationToken ct) =>
        await cn.QuerySingleOrDefaultAsync<AreaAdmin>(new CommandDefinition(
            @"SELECT a.AreaId, a.Clave, a.Nombre, a.Activo, (SELECT COUNT(*) FROM dbo.Reactivo r WHERE r.AreaId = a.AreaId) AS NumReactivos
              FROM dbo.CatArea a WHERE a.AreaId = @id", new { id }, cancellationToken: ct))
        ?? throw new NoEncontradoException("El área no existe.");

    private static async Task<GradoDificultadDto> DificultadAsync(SqlConnection cn, int id, CancellationToken ct) =>
        await cn.QuerySingleOrDefaultAsync<GradoDificultadDto>(new CommandDefinition(
            "SELECT GradoDificultadId, Valor, Nombre, Clave, Activo FROM dbo.CatGradoDificultad WHERE GradoDificultadId = @id",
            new { id }, cancellationToken: ct))
        ?? throw new NoEncontradoException("El grado de dificultad no existe.");

    [GeneratedRegex(@"^[A-Z][A-Z0-9_]{1,19}$")]
    private static partial Regex ClaveRol();

    [GeneratedRegex(@"^[A-Za-z0-9_-]{1,20}$")]
    private static partial Regex ClaveArea();
}

public sealed class GradoDificultadDto
{
    public byte GradoDificultadId { get; set; }
    public byte Valor { get; set; }
    public string Nombre { get; set; } = "";
    /// <summary>Letra con la que el área trabaja el grado (F, M, D). Nula en los grados históricos retirados.</summary>
    public string? Clave { get; set; }
    public bool Activo { get; set; }
}
