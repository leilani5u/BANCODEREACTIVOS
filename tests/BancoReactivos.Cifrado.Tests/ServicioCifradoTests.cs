using System.Security.Cryptography;
using System.Text;
using BancoReactivos.Cifrado;

namespace BancoReactivos.Cifrado.Tests;

public class ServicioCifradoTests
{
    private readonly ProveedorLlavesLocal _proveedor = ProveedorLlavesLocal.CrearAleatorio("kek-1");
    private readonly CatalogoLlavesEnMemoria _catalogo = new("kek-1");
    private readonly ServicioCifrado _servicio;

    public ServicioCifradoTests() => _servicio = new ServicioCifrado(_proveedor, _catalogo);

    private const CampoCifrado Campo = CampoCifrado.ReactivoDescripcion;

    [Fact]
    public async Task Texto_cifrado_y_descifrado_recupera_el_original()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        const string texto = "¿Cuál es la capital de México? Ñandú — 日本語";

        var p = await _servicio.ProtegerTextoAsync(clave, texto, Campo);

        Assert.Equal(texto, _servicio.DescifrarTexto(clave, p.Cifrado, Campo));
    }

    [Fact]
    public async Task El_contenido_cifrado_no_contiene_el_texto_en_claro()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var plano = Encoding.UTF8.GetBytes("RESPUESTA-CORRECTA-CONFIDENCIAL");

        var cifrado = _servicio.Cifrar(clave, plano, Campo);

        Assert.True(cifrado.AsSpan().IndexOf(plano) < 0);
        Assert.Equal(1 + 12 + plano.Length + 16, cifrado.Length);   // versión + nonce + datos + etiqueta
    }

    [Fact]
    public async Task El_cifrado_es_no_determinista()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var plano = Encoding.UTF8.GetBytes("mismo texto");

        var a = _servicio.Cifrar(clave, plano, Campo);
        var b = _servicio.Cifrar(clave, plano, Campo);

        Assert.NotEqual(a, b);
    }

    [Theory]
    [InlineData(0)]    // versión
    [InlineData(5)]    // nonce
    [InlineData(20)]   // texto cifrado
    [InlineData(-1)]   // etiqueta GCM (último byte)
    public async Task CA12_modificar_un_byte_se_detecta(int posicion)
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var cifrado = _servicio.Cifrar(clave, Encoding.UTF8.GetBytes("contenido de un reactivo"), Campo);
        var i = posicion < 0 ? cifrado.Length + posicion : posicion;
        cifrado[i] ^= 0x01;

        Assert.Throws<ContenidoAlteradoException>(() => _servicio.Descifrar(clave, cifrado, Campo));
    }

    [Fact]
    public async Task Contenido_truncado_se_rechaza()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var cifrado = _servicio.Cifrar(clave, Encoding.UTF8.GetBytes("abc"), Campo);

        Assert.Throws<ContenidoAlteradoException>(() => _servicio.Descifrar(clave, cifrado[..^1], Campo));
        Assert.Throws<ContenidoAlteradoException>(() => _servicio.Descifrar(clave, cifrado.AsSpan(0, 10), Campo));
        Assert.Throws<ContenidoAlteradoException>(() => _servicio.Descifrar(clave, ReadOnlySpan<byte>.Empty, Campo));
    }

    [Fact]
    public async Task El_contenido_no_puede_moverse_a_otro_campo()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var cifrado = _servicio.Cifrar(clave, Encoding.UTF8.GetBytes("descripcion"), CampoCifrado.ReactivoDescripcion);

        Assert.Throws<ContenidoAlteradoException>(
            () => _servicio.Descifrar(clave, cifrado, CampoCifrado.RespuestaTexto));
    }

    [Fact]
    public async Task Otra_llave_de_datos_no_descifra()
    {
        using var a = await _servicio.NuevaClaveDatosAsync();
        using var b = await _servicio.NuevaClaveDatosAsync();
        var cifrado = _servicio.Cifrar(a, Encoding.UTF8.GetBytes("secreto"), Campo);

        Assert.Throws<ContenidoAlteradoException>(() => _servicio.Descifrar(b, cifrado, Campo));
    }

    [Fact]
    public async Task Cada_registro_obtiene_una_dek_distinta_y_envuelta_distinta()
    {
        using var a = await _servicio.NuevaClaveDatosAsync();
        using var b = await _servicio.NuevaClaveDatosAsync();

        Assert.NotEqual(a.DekCifrada, b.DekCifrada);
        Assert.Equal(1, a.LlaveCifradoId);
        // Distinta DEK: el contenido cifrado con una no se abre con la otra (ver prueba "Otra_llave_de_datos_no_descifra").
        Assert.NotEqual(_servicio.Cifrar(a, new byte[] { 1 }, Campo)[13..], _servicio.Cifrar(b, new byte[] { 1 }, Campo)[13..]);
    }

    [Fact]
    public async Task La_dek_guardada_permite_abrir_el_contenido_despues()
    {
        byte[] dekGuardada, cifrado; short llaveId;
        using (var clave = await _servicio.NuevaClaveDatosAsync())
        {
            dekGuardada = clave.DekCifrada;
            llaveId = clave.LlaveCifradoId;
            cifrado = _servicio.Cifrar(clave, Encoding.UTF8.GetBytes("persistido"), Campo);
        }

        using var abierta = await _servicio.AbrirClaveDatosAsync(dekGuardada, llaveId);

        Assert.Equal("persistido", _servicio.DescifrarTexto(abierta, cifrado, Campo));
    }

    [Fact]
    public async Task Dek_envuelta_alterada_se_detecta()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var alterada = (byte[])clave.DekCifrada.Clone();
        alterada[20] ^= 0x80;

        await Assert.ThrowsAsync<ContenidoAlteradoException>(
            () => _servicio.AbrirClaveDatosAsync(alterada, clave.LlaveCifradoId));
    }

    [Fact]
    public async Task La_dek_no_se_abre_con_una_kek_equivocada()
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var otro = new ServicioCifrado(ProveedorLlavesLocal.CrearAleatorio("kek-1"), new CatalogoLlavesEnMemoria("kek-1"));

        await Assert.ThrowsAsync<ContenidoAlteradoException>(
            () => otro.AbrirClaveDatosAsync(clave.DekCifrada, clave.LlaveCifradoId));
    }

    [Fact]
    public async Task Llave_inexistente_se_reporta()
    {
        await Assert.ThrowsAsync<LlaveNoDisponibleException>(
            () => _servicio.AbrirClaveDatosAsync(new byte[60], 99));
    }

    [Fact]
    public async Task Rotacion_reenvuelve_la_dek_sin_recifrar_el_contenido()
    {
        using var original = await _servicio.NuevaClaveDatosAsync();
        var cifrado = _servicio.Cifrar(original, Encoding.UTF8.GetBytes("contenido estable"), Campo);

        _proveedor.AgregarLlave("kek-2");
        _catalogo.Rotar("kek-2");
        using var rotada = await _servicio.ReenvolverAsync(original);

        Assert.Equal(2, rotada.LlaveCifradoId);
        Assert.NotEqual(original.DekCifrada, rotada.DekCifrada);
        // El mismo contenido sigue siendo legible con la DEK reenvuelta (reabierta desde lo guardado)...
        using var reabierta = await _servicio.AbrirClaveDatosAsync(rotada.DekCifrada, rotada.LlaveCifradoId);
        Assert.Equal("contenido estable", _servicio.DescifrarTexto(reabierta, cifrado, Campo));
        // ...y la DEK antigua, envuelta con la KEK retirada, aun se puede abrir mientras esa llave exista.
        using var antigua = await _servicio.AbrirClaveDatosAsync(original.DekCifrada, original.LlaveCifradoId);
        Assert.Equal("contenido estable", _servicio.DescifrarTexto(antigua, cifrado, Campo));
    }

    [Fact]
    public async Task Hmac_es_determinista_y_depende_del_contenido_y_del_campo()
    {
        var plano = Encoding.UTF8.GetBytes("texto");

        var h1 = await _servicio.CalcularHmacAsync(plano, Campo);
        var h2 = await _servicio.CalcularHmacAsync(plano, Campo);
        var otroTexto = await _servicio.CalcularHmacAsync(Encoding.UTF8.GetBytes("texto2"), Campo);
        var otroCampo = await _servicio.CalcularHmacAsync(plano, CampoCifrado.RespuestaTexto);

        Assert.Equal(32, h1.Length);
        Assert.Equal(h1, h2);
        Assert.NotEqual(h1, otroTexto);
        Assert.NotEqual(h1, otroCampo);
    }

    [Fact]
    public async Task Hmac_depende_de_la_llave_secreta()
    {
        var otro = new ServicioCifrado(ProveedorLlavesLocal.CrearAleatorio("kek-1"), new CatalogoLlavesEnMemoria("kek-1"));
        var plano = Encoding.UTF8.GetBytes("imagen conocida");

        Assert.NotEqual(await _servicio.CalcularHmacAsync(plano, Campo), await otro.CalcularHmacAsync(plano, Campo));
    }

    [Fact]
    public async Task Hmac_coincide_con_la_definicion_documentada()
    {
        var plano = Encoding.UTF8.GetBytes("texto");
        var llave = await _proveedor.ObtenerLlaveHmacAsync();
        byte[] mensaje = [.. Encoding.UTF8.GetBytes("SBR/v1/hmac/ReactivoDescripcion\0"), .. plano];
        var esperado = HMACSHA256.HashData(llave, mensaje);

        Assert.Equal(esperado, await _servicio.CalcularHmacAsync(plano, Campo));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(5 * 1024 * 1024)]    // imagen del tamaño máximo propuesto (5 MB)
    public async Task Cifra_cualquier_tamano_incluida_una_imagen_de_5_MB(int tamano)
    {
        using var clave = await _servicio.NuevaClaveDatosAsync();
        var plano = RandomNumberGenerator.GetBytes(tamano);

        var p = await _servicio.ProtegerAsync(clave, plano, CampoCifrado.ReactivoImagen);

        Assert.Equal(plano, _servicio.Descifrar(clave, p.Cifrado, CampoCifrado.ReactivoImagen));
    }

    [Fact]
    public async Task Clave_liberada_no_se_puede_usar()
    {
        var clave = await _servicio.NuevaClaveDatosAsync();
        clave.Dispose();

        Assert.Throws<ObjectDisposedException>(() => _servicio.Cifrar(clave, new byte[] { 1 }, Campo));
    }

    [Fact]
    public void Proveedor_local_valida_el_tamano_de_las_llaves()
    {
        Assert.Throws<ArgumentException>(() =>
            new ProveedorLlavesLocal(new Dictionary<string, byte[]> { ["x"] = new byte[16] }, new byte[32]));
        Assert.Throws<ArgumentException>(() =>
            new ProveedorLlavesLocal(new Dictionary<string, byte[]> { ["x"] = new byte[32] }, new byte[8]));
    }

    [Fact]
    public async Task Proveedor_local_crea_bajo_demanda_solo_al_envolver_y_nunca_al_desenvolver()
    {
        var dir = Path.Combine(Path.GetTempPath(), "sbr-llaves-" + Guid.NewGuid().ToString("N"));
        try
        {
            var p = ProveedorLlavesLocal.DesdeDirectorio(dir, ["kek-a"], generarFaltantes: true);
            var dek = RandomNumberGenerator.GetBytes(32);

            // una llave que no existe no abre nada y no se crea por intentarlo
            await Assert.ThrowsAsync<LlaveNoDisponibleException>(() => p.DesenvolverAsync("nueva", new byte[60]));
            Assert.False(File.Exists(Path.Combine(dir, "kek-nueva.key")));

            // envolver con un alias nuevo lo da de alta (simula la llave creada en el vault) y se reutiliza después
            var envuelta = await p.EnvolverAsync("nueva", dek);
            Assert.True(File.Exists(Path.Combine(dir, "kek-nueva.key")));
            Assert.Equal(dek, await p.DesenvolverAsync("nueva", envuelta));
            var otraInstancia = ProveedorLlavesLocal.DesdeDirectorio(dir, ["kek-a"], generarFaltantes: false);
            Assert.Equal(dek, await otraInstancia.DesenvolverAsync("nueva", envuelta));   // la encuentra en el directorio

            await Assert.ThrowsAsync<LlaveNoDisponibleException>(() => p.EnvolverAsync("../escape", dek));
            // sin crearBajoDemanda (generarFaltantes: false) tampoco se crea al envolver
            await Assert.ThrowsAsync<LlaveNoDisponibleException>(() => otraInstancia.EnvolverAsync("otra", dek));
        }
        finally
        {
            if (Directory.Exists(dir)) Directory.Delete(dir, recursive: true);
        }
    }

    [Fact]
    public async Task Proveedor_local_desde_directorio_genera_y_reutiliza_las_llaves()
    {
        var dir = Path.Combine(Path.GetTempPath(), "sbr-llaves-" + Guid.NewGuid().ToString("N"));
        try
        {
            var p1 = ProveedorLlavesLocal.DesdeDirectorio(dir, ["kek-a"], generarFaltantes: true);
            var dek = RandomNumberGenerator.GetBytes(32);
            var envuelta = await p1.EnvolverAsync("kek-a", dek);

            var p2 = ProveedorLlavesLocal.DesdeDirectorio(dir, ["kek-a"], generarFaltantes: false);

            Assert.Equal(dek, await p2.DesenvolverAsync("kek-a", envuelta));
            Assert.Equal(await p1.ObtenerLlaveHmacAsync(), await p2.ObtenerLlaveHmacAsync());
            Assert.Throws<ArgumentException>(() => ProveedorLlavesLocal.DesdeDirectorio(dir, ["../malo"], true));
            Assert.Throws<LlaveNoDisponibleException>(() => ProveedorLlavesLocal.DesdeDirectorio(dir, ["kek-b"], false));
        }
        finally
        {
            if (Directory.Exists(dir)) Directory.Delete(dir, recursive: true);
        }
    }
}
