using BancoReactivos.Api.Ia;
using BancoReactivos.Api.Reactivos;

namespace BancoReactivos.Api.Tests;

/// <summary>Lógica sin base de datos del linaje (resumen de cambios entre versiones) y de la revisión de IA del juez.</summary>
public class LinajeYRevisionIaTests
{
    private static ContenidoVersion Base() => new()
    {
        Clave = "MAT-001", AreaId = 1, GradoId = 6, ContenidoId = 10, PdaId = 20, GradoDificultadPropuestoId = 2,
        Descripcion = "¿Cuánto es 1/2 + 1/4?", Argumentacion = "Se suman con común denominador.",
        Respuestas =
        [
            new RespuestaSalida { Orden = 1, Texto = "3/4", EsCorrecta = true },
            new RespuestaSalida { Orden = 2, Texto = "2/6" },
        ],
    };

    [Fact]
    public void Sin_version_anterior_no_hay_resumen() => Assert.Null(VersionesReactivo.Resumen(null, Base()));

    [Fact]
    public void Sin_cambios_no_hay_resumen() => Assert.Null(VersionesReactivo.Resumen(Base(), Base()));

    [Fact]
    public void Resume_los_campos_que_cambiaron()
    {
        var antes = Base();
        var despues = antes with
        {
            Descripcion = "¿Cuánto es un medio más un cuarto?",
            PdaId = 21,
            Respuestas =
            [
                new RespuestaSalida { Orden = 1, Texto = "3/4" },
                new RespuestaSalida { Orden = 2, Texto = "2/6", EsCorrecta = true },
                new RespuestaSalida { Orden = 3, Texto = "1/8" },
            ],
        };
        var r = VersionesReactivo.Resumen(antes, despues);
        Assert.Equal("Clasificación, Enunciado, Respuesta C (nueva), Respuesta correcta", r);
    }

    [Fact]
    public void Lee_una_revision_valida_y_normaliza_tipos_y_letras()
    {
        var r = PromptSugerencia.LeerRevision("""
            {"observaciones":[{"tipo":"Alineación","texto":"No evalúa el PDA."},{"tipo":"rarísimo","texto":"Otra cosa."},{"tipo":"claridad","texto":""}],
             "enunciadoSugerido":"Nuevo enunciado",
             "respuestasSugeridas":[{"letra":"b)","texto":"1/3","motivo":"Distractor plausible"},{"letra":"Z","texto":"fuera"},{"letra":"A","texto":"3/4"}]}
            """, 4);
        Assert.Equal(["alineacion", "otro"], r.Observaciones.Select(o => o.Tipo));
        Assert.Equal("Nuevo enunciado", r.EnunciadoSugerido);
        Assert.Equal(["A", "B"], r.RespuestasSugeridas.Select(x => x.Letra));
    }

    [Theory]
    [InlineData("""{"observaciones":[],"enunciadoSugerido":null,"respuestasSugeridas":[]}""")]
    [InlineData("""{"observaciones":[{"tipo":"claridad","texto":"  "}],"enunciadoSugerido":"null"}""")]
    [InlineData("no es json")]
    public void Rechaza_revisiones_vacias(string json) =>
        Assert.Throws<IaRespuestaInvalidaException>(() => PromptSugerencia.LeerRevision(json, 4));
}
