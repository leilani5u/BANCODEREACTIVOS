using System.Data;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Cifrado;
using Dapper;

namespace BancoReactivos.Api.Administracion;

/// <summary>
/// Catálogo de llaves de cifrado y rotación de la KEK (RF-26). La rotación tiene dos pasos:
/// 1) <see cref="RotarAsync"/> registra la llave nueva como activa (el contenido nuevo ya la usa);
/// 2) <see cref="ReenvolverAsync"/> envuelve con la llave nueva las llaves de datos (DEK) que aún usan la retirada. El
///    contenido NO se vuelve a cifrar, solo cambia la envoltura de su DEK. La llave retirada debe seguir disponible en
///    el almacén hasta que no queden pendientes.
/// </summary>
internal sealed partial class LlaveServicio(
    FabricaConexiones fabrica,
    IProveedorLlaves proveedor,
    IServicioCifrado cifrado,
    Infraestructura.LlaveCatalogoSql catalogo,
    ILogger<LlaveServicio> log)
{
    private const int MaxLote = 1000, MaxErroresInformados = 20;

    // (entidad, tabla, columna de id): lista cerrada, no viene de la entrada del usuario
    private static readonly (string Entidad, string Tabla, string Id)[] Origenes =
        [("Reactivo", "dbo.Reactivo", "ReactivoId"), ("ReactivoRespuesta", "dbo.ReactivoRespuesta", "RespuestaId")];

    private sealed class FilaDek
    {
        public int Id { get; set; }
        public byte[] DekCifrada { get; set; } = [];
        public short LlaveCifradoId { get; set; }
    }

    public async Task<List<LlaveAdmin>> ListarAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return (await cn.QueryAsync<LlaveAdmin>(new CommandDefinition(ConsultaLlaves + " ORDER BY k.LlaveCifradoId", cancellationToken: ct))).ToList();
    }

    public async Task<LlaveAdmin> RotarAsync(RotacionSolicitud s, int adminId, CancellationToken ct)
    {
        var alias = s.Alias?.Trim() ?? "";
        if (!AliasValido().IsMatch(alias))
            throw new ValidacionException("alias", "Use de 1 a 150 caracteres: letras, números, punto, guion, guion bajo o diagonal (nombre/versión).");

        // La llave debe existir y funcionar en el almacén ANTES de activarla: si no, el contenido nuevo quedaría sin poder cifrarse.
        var dek = RandomNumberGenerator.GetBytes(32);
        try
        {
            var envuelta = await proveedor.EnvolverAsync(alias, dek, ct);
            var abierta = await proveedor.DesenvolverAsync(alias, envuelta, ct);
            if (!CryptographicOperations.FixedTimeEquals(dek, abierta))
                throw new ValidacionException("alias", "La llave no devolvió el mismo resultado en la prueba de verificación.");
        }
        catch (Exception ex) when (ex is LlaveNoDisponibleException or ContenidoAlteradoException)
        {
            log.LogWarning(ex, "Rotación rechazada: la llave '{Alias}' no pasó la verificación", alias);
            throw new ValidacionException("alias", "La llave no está disponible o no funciona en el almacén de llaves.");
        }

        await using var cn = await fabrica.AbrirAsync(ct);
        var p = new DynamicParameters();
        p.Add("Alias", alias);
        p.Add("AdminUsuarioId", adminId);
        p.Add("LlaveCifradoId", dbType: DbType.Int16, direction: ParameterDirection.Output);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_RotarLlaveCifrado", p, commandType: CommandType.StoredProcedure, cancellationToken: ct));
        catalogo.Invalidar();      // el contenido nuevo usa la llave nueva desde ya (sin esperar al caché)

        var id = p.Get<short>("LlaveCifradoId");
        return await cn.QuerySingleAsync<LlaveAdmin>(new CommandDefinition(
            ConsultaLlaves + " WHERE k.LlaveCifradoId = @id", new { id }, cancellationToken: ct));
    }

    public async Task<ResultadoReenvuelto> ReenvolverAsync(int lote, CancellationToken ct)
    {
        if (lote is < 1 or > MaxLote) throw new ValidacionException("lote", $"El lote debe estar entre 1 y {MaxLote}.");

        await using var cn = await fabrica.AbrirAsync(ct);
        var resultado = new ResultadoReenvuelto();
        var restante = lote;

        foreach (var (entidad, tabla, columnaId) in Origenes)
        {
            if (restante <= 0) break;
            var filas = (await cn.QueryAsync<FilaDek>(new CommandDefinition(
                $@"SELECT TOP (@restante) t.{columnaId} AS Id, t.DekCifrada, t.LlaveCifradoId
                   FROM {tabla} t JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = t.LlaveCifradoId AND k.Activa = 0
                   ORDER BY t.{columnaId}", new { restante }, cancellationToken: ct))).ToList();
            restante -= filas.Count;

            foreach (var fila in filas)
            {
                try
                {
                    using var abierta = await cifrado.AbrirClaveDatosAsync(fila.DekCifrada, fila.LlaveCifradoId, ct);
                    using var nueva = await cifrado.ReenvolverAsync(abierta, ct);
                    // Compara y cambia: si otra operación ya cambió la envoltura, no se pisa.
                    var filasAfectadas = await cn.ExecuteAsync(new CommandDefinition(
                        $"UPDATE {tabla} SET DekCifrada = @nueva, LlaveCifradoId = @llave WHERE {columnaId} = @id AND DekCifrada = @vieja",
                        new { nueva = nueva.DekCifrada, llave = nueva.LlaveCifradoId, id = fila.Id, vieja = fila.DekCifrada }, cancellationToken: ct));
                    if (filasAfectadas == 1) resultado.Procesados++;
                }
                catch (Exception ex) when (ex is LlaveNoDisponibleException or ContenidoAlteradoException)
                {
                    resultado.Fallidos++;
                    if (resultado.Errores.Count < MaxErroresInformados)
                        resultado.Errores.Add(new ErrorReenvuelto { Entidad = entidad, Id = fila.Id, Error = ex.Message });
                    log.LogError(ex, "No se pudo reenvolver la DEK de {Entidad} {Id}", entidad, fila.Id);
                }
            }
        }

        resultado.Pendientes = await cn.ExecuteScalarAsync<int>(new CommandDefinition(
            @"SELECT (SELECT COUNT(*) FROM dbo.Reactivo t JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = t.LlaveCifradoId AND k.Activa = 0)
                   + (SELECT COUNT(*) FROM dbo.ReactivoRespuesta t JOIN dbo.CatLlaveCifrado k ON k.LlaveCifradoId = t.LlaveCifradoId AND k.Activa = 0)",
            cancellationToken: ct));
        return resultado;
    }

    private const string ConsultaLlaves = @"SELECT k.LlaveCifradoId, k.Alias, k.Algoritmo, k.Activa, k.FechaCreacion, k.FechaRetiro,
            (SELECT COUNT(*) FROM dbo.Reactivo r WHERE r.LlaveCifradoId = k.LlaveCifradoId)
          + (SELECT COUNT(*) FROM dbo.ReactivoRespuesta s WHERE s.LlaveCifradoId = k.LlaveCifradoId) AS DekEnUso
        FROM dbo.CatLlaveCifrado k";

    [GeneratedRegex(@"^[A-Za-z0-9._/-]{1,150}$")]
    private static partial Regex AliasValido();
}
