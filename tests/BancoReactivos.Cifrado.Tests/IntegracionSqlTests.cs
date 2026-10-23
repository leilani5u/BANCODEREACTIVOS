using System.Text;
using BancoReactivos.Cifrado;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Cifrado.Tests;

/// <summary>
/// CA-11, CA-12 y CA-14 contra SQL Server real. Requiere la base creada con los scripts 001 a 007 y la
/// variable de entorno SBR_TEST_CONNECTION. Cada prueba corre dentro de una transacción que se revierte.
/// Sin la variable, las pruebas se omiten (no fallan).
/// </summary>
public class IntegracionSqlTests
{
    private static readonly string? Conexion = Environment.GetEnvironmentVariable("SBR_TEST_CONNECTION");

    private const string TextoSecreto = "PREGUNTA-CONFIDENCIAL: ¿cuál es la respuesta correcta?";
    private static readonly byte[] ImagenSecreta = [.. "IMG-CONFIDENCIAL"u8.ToArray(), .. new byte[2000]];

    /// <summary>Inserta un reactivo con su contenido cifrado en una transacción abierta.</summary>
    private static async Task<(SqlConnection cn, SqlTransaction tx, int reactivoId, ServicioCifrado servicio, ClaveDatos clave)> PrepararAsync()
    {
        var cn = new SqlConnection(Conexion);
        await cn.OpenAsync();
        var tx = (SqlTransaction)await cn.BeginTransactionAsync();

        // Llave registrada en el catálogo (se revierte con la transacción)
        var alias = "kek-it-" + Guid.NewGuid().ToString("N")[..8];
        var llaveId = (short)await Escalar(cn, tx,
            "UPDATE bdr.CatLlaveCifrado SET Activa = 0 WHERE Activa = 1; " +
            "INSERT bdr.CatLlaveCifrado (Alias) VALUES (@a); SELECT CAST(SCOPE_IDENTITY() AS smallint);",
            ("@a", alias));
        var usuarioId = (int)await Escalar(cn, tx,
            "INSERT bdr.Usuario (RolId, NombreUsuario, Nombre, ApellidoPaterno, Correo, PasswordHash) " +
            "SELECT RolId, @u, @u, N'IT', @u + N'@it.test', N'x' FROM bdr.Rol WHERE Clave = 'CAPT'; " +
            "SELECT CAST(SCOPE_IDENTITY() AS int);", ("@u", "it" + Guid.NewGuid().ToString("N")[..8]));
        var areaId = (int)await Escalar(cn, tx, "SELECT TOP 1 AreaId FROM bdr.CatArea ORDER BY AreaId");

        var catalogo = new CatalogoLlavesEnMemoria(alias);
        var servicio = new ServicioCifrado(ProveedorLlavesLocal.CrearAleatorio(alias), catalogo);
        var clave = await servicio.NuevaClaveDatosAsync();
        var desc = await servicio.ProtegerTextoAsync(clave, TextoSecreto, CampoCifrado.ReactivoDescripcion);
        var img = await servicio.ProtegerAsync(clave, ImagenSecreta, CampoCifrado.ReactivoImagen);

        await using var cmd = new SqlCommand(
            "INSERT bdr.Reactivo (Clave, AreaId, DescripcionCifrada, DescripcionHmac, ImagenCifrada, ImagenTipoMime, " +
            "ImagenHmac, DekCifrada, LlaveCifradoId, CreadoPorUsuarioId) " +
            "VALUES (@c, @area, @d, @dh, @i, 'image/png', @ih, @dek, @llave, @u); SELECT CAST(SCOPE_IDENTITY() AS int);",
            cn, tx);
        cmd.Parameters.AddWithValue("@c", "IT-" + Guid.NewGuid().ToString("N")[..10]);
        cmd.Parameters.AddWithValue("@area", areaId);
        cmd.Parameters.AddWithValue("@d", desc.Cifrado);
        cmd.Parameters.AddWithValue("@dh", desc.Hmac);
        cmd.Parameters.AddWithValue("@i", img.Cifrado);
        cmd.Parameters.AddWithValue("@ih", img.Hmac);
        cmd.Parameters.AddWithValue("@dek", clave.DekCifrada);
        cmd.Parameters.AddWithValue("@llave", llaveId);
        cmd.Parameters.AddWithValue("@u", usuarioId);
        var reactivoId = (int)(await cmd.ExecuteScalarAsync())!;

        return (cn, tx, reactivoId, servicio, clave);
    }

    private static async Task<object> Escalar(SqlConnection cn, SqlTransaction tx, string sql, params (string, object)[] ps)
    {
        await using var cmd = new SqlCommand(sql, cn, tx);
        foreach (var (n, v) in ps) cmd.Parameters.AddWithValue(n, v);
        return (await cmd.ExecuteScalarAsync())!;
    }

    private static async Task<byte[]> LeerBytes(SqlConnection cn, SqlTransaction tx, string columna, int id) =>
        (byte[])await Escalar(cn, tx, $"SELECT {columna} FROM bdr.Reactivo WHERE ReactivoId = @id", ("@id", id));

    [SkippableFact]
    public async Task CA11_select_directo_solo_muestra_datos_binarios_ilegibles()
    {
        Skip.If(Conexion is null, "Defina SBR_TEST_CONNECTION para las pruebas de integración.");
        var (cn, tx, id, servicio, clave) = await PrepararAsync();
        await using (cn) await using (tx) using (clave)
        {
            var descripcion = await LeerBytes(cn, tx, "DescripcionCifrada", id);
            var imagen = await LeerBytes(cn, tx, "ImagenCifrada", id);

            Assert.True(descripcion.AsSpan().IndexOf(Encoding.UTF8.GetBytes("PREGUNTA")) < 0);
            Assert.True(descripcion.AsSpan().IndexOf(Encoding.UTF8.GetBytes("CONFIDENCIAL")) < 0);
            Assert.True(imagen.AsSpan().IndexOf("IMG-CONFIDENCIAL"u8) < 0);
            Assert.Equal(TextoSecreto, servicio.DescifrarTexto(clave, descripcion, CampoCifrado.ReactivoDescripcion));
            Assert.Equal(ImagenSecreta, servicio.Descifrar(clave, imagen, CampoCifrado.ReactivoImagen));
        }
    }

    [SkippableFact]
    public async Task CA12_modificar_un_byte_en_la_base_de_datos_se_detecta_y_no_muestra_contenido()
    {
        Skip.If(Conexion is null, "Defina SBR_TEST_CONNECTION para las pruebas de integración.");
        var (cn, tx, id, servicio, clave) = await PrepararAsync();
        await using (cn) await using (tx) using (clave)
        {
            var alterado = await LeerBytes(cn, tx, "DescripcionCifrada", id);
            alterado[alterado.Length / 2] ^= 0x01;
            await using (var upd = new SqlCommand("UPDATE bdr.Reactivo SET DescripcionCifrada = @v WHERE ReactivoId = @id", cn, tx))
            {
                upd.Parameters.AddWithValue("@v", alterado);
                upd.Parameters.AddWithValue("@id", id);
                await upd.ExecuteNonQueryAsync();
            }

            var leido = await LeerBytes(cn, tx, "DescripcionCifrada", id);
            Assert.Throws<ContenidoAlteradoException>(
                () => servicio.DescifrarTexto(clave, leido, CampoCifrado.ReactivoDescripcion));
        }
    }

    [SkippableFact]
    public async Task CA14_la_bitacora_guarda_el_valor_cifrado_y_nunca_el_texto_en_claro()
    {
        Skip.If(Conexion is null, "Defina SBR_TEST_CONNECTION para las pruebas de integración.");
        var (cn, tx, id, servicio, clave) = await PrepararAsync();
        await using (cn) await using (tx) using (clave)
        {
            var nuevo = await servicio.ProtegerTextoAsync(clave, "TEXTO-NUEVO-SECRETO", CampoCifrado.ReactivoDescripcion);
            await using (var upd = new SqlCommand(
                "UPDATE bdr.Reactivo SET DescripcionCifrada = @c, DescripcionHmac = @h WHERE ReactivoId = @id", cn, tx))
            {
                upd.Parameters.AddWithValue("@c", nuevo.Cifrado);
                upd.Parameters.AddWithValue("@h", nuevo.Hmac);
                upd.Parameters.AddWithValue("@id", id);
                await upd.ExecuteNonQueryAsync();
            }

            await using var cmd = new SqlCommand(
                "SELECT ValorAnterior, ValorNuevo FROM bdr.Bitacora " +
                "WHERE ReactivoId = @id AND Campo = N'DescripcionCifrada' AND Accion = 'UPDATE'", cn, tx);
            cmd.Parameters.AddWithValue("@id", id);
            await using var r = await cmd.ExecuteReaderAsync();
            Assert.True(await r.ReadAsync());
            var anterior = r.GetString(0);
            var actual = r.GetString(1);

            Assert.StartsWith("0x", anterior);
            Assert.Equal("0x" + Convert.ToHexString(nuevo.Cifrado), actual, ignoreCase: true);
            Assert.DoesNotContain("SECRETO", actual);
            Assert.DoesNotContain("PREGUNTA", anterior);
        }
    }
}
