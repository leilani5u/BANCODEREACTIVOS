using BancoReactivos.Api.Reactivos;

namespace BancoReactivos.Api.Tests;

/// <summary>Lógica pura de la clave sugerida para el alta de reactivos; no necesita base de datos.</summary>
public class SugerenciaClaveTests
{
    [Theory]
    [InlineData("EJ-012", "EJ-013")]
    [InlineData("EJ-009", "EJ-010")]          // se conserva el ancho al pasar de 009 a 010
    [InlineData("REA-0099", "REA-0100")]
    [InlineData("REA-0001", "REA-0002")]
    [InlineData("REA0042", "REA0043")]        // sin separador, con dos o más cifras
    [InlineData("X-9", "X-10")]               // una cifra, pero precedida de separador
    [InlineData("999", "1000")]               // solo número: crece
    [InlineData("  EJ-012  ", "EJ-013")]      // los espacios sobrantes no cuentan
    [InlineData("MAT-2026-007", "MAT-2026-008")]   // solo cambia el último número
    public void Suma_uno_al_ultimo_numero_y_conserva_prefijo_y_ceros(string clave, string esperada) =>
        Assert.Equal(esperada, SugerenciaClave.Siguiente(clave));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("EJ")]                        // no termina en número
    [InlineData("EJ-ABC")]
    [InlineData("Tabdfd3bfb1f8")]             // una cifra pegada a letras: casualidad, no secuencia
    [InlineData("A1B2")]
    public void No_sugiere_nada_si_la_clave_no_tiene_forma_de_secuencia(string? clave) =>
        Assert.Null(SugerenciaClave.Siguiente(clave));

    [Fact]
    public void No_sugiere_una_clave_que_exceda_la_longitud_maxima()
    {
        var ultima = new string('A', SugerenciaClave.MaxLongitud - 4) + "-999";       // 30 caracteres: la siguiente tendría 31
        Assert.Equal(SugerenciaClave.MaxLongitud, ultima.Length);
        Assert.Null(SugerenciaClave.Siguiente(ultima));
    }

    [Fact]
    public void Una_clave_de_la_longitud_maxima_sin_desbordar_si_se_sugiere()
    {
        var ultima = new string('A', SugerenciaClave.MaxLongitud - 4) + "-998";
        Assert.Equal(new string('A', SugerenciaClave.MaxLongitud - 4) + "-999", SugerenciaClave.Siguiente(ultima));
    }
}
