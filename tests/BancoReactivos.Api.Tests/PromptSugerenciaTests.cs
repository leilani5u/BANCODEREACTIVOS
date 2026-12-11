using BancoReactivos.Api.Ia;

namespace BancoReactivos.Api.Tests;

/// <summary>Validación de lo que devuelve el modelo de IA; lógica pura, sin red ni base de datos.</summary>
public class PromptSugerenciaTests
{
    private const string Valida = """
        {"enunciado":"Don Luis repartió 3/4 de pizza entre 3 niños. ¿Cuánto le tocó a cada uno?",
         "argumentacion":"3/4 ÷ 3 = 1/4.",
         "respuestas":[{"texto":"1/4","esCorrecta":true,"motivo":"correcta"},
                       {"texto":"1/3","esCorrecta":false,"motivo":"confunde"},
                       {"texto":"9/4","esCorrecta":false,"motivo":"multiplica"},
                       {"texto":"3/4","esCorrecta":false,"motivo":"no divide"}]}
        """;

    [Fact]
    public void Lee_una_sugerencia_valida_con_una_sola_correcta()
    {
        var s = PromptSugerencia.LeerTodo(Valida, 4, new Random(1));
        Assert.StartsWith("Don Luis", s.Enunciado);
        Assert.Equal(4, s.Respuestas.Count);
        Assert.Single(s.Respuestas, r => r.EsCorrecta);
        Assert.Contains(s.Respuestas, r => r.Texto == "1/4" && r.EsCorrecta);
    }

    [Fact]
    public void Baraja_la_posicion_de_la_correcta()
    {
        var posiciones = Enumerable.Range(0, 40)
            .Select(i => PromptSugerencia.LeerTodo(Valida, 4, new Random(i)).Respuestas.FindIndex(r => r.EsCorrecta))
            .Distinct().Count();
        Assert.True(posiciones > 1);
    }

    [Fact]
    public void Acepta_json_envuelto_en_bloque_de_codigo() =>
        Assert.NotNull(PromptSugerencia.LeerTodo("```json\n" + Valida + "\n```", 4, new Random(1)).Enunciado);

    [Fact]
    public void Deja_solo_una_correcta_y_recorta_al_numero_pedido()
    {
        const string json = """
            {"enunciado":"E","argumentacion":"A","respuestas":[
              {"texto":"a","esCorrecta":true},{"texto":"b","esCorrecta":true},{"texto":"c"},{"texto":"d"},{"texto":"e"},{"texto":"c"}]}
            """;
        var s = PromptSugerencia.LeerTodo(json, 3, new Random(2));
        Assert.Equal(3, s.Respuestas.Count);
        Assert.Single(s.Respuestas, r => r.EsCorrecta);
        Assert.Equal(3, s.Respuestas.Select(r => r.Texto).Distinct().Count());
    }

    [Theory]
    [InlineData("no es json")]
    [InlineData("""{"enunciado":"E","argumentacion":"A","respuestas":[{"texto":"a"},{"texto":"b"}]}""")]           // ninguna correcta
    [InlineData("""{"enunciado":"E","argumentacion":"A","respuestas":[{"texto":"a","esCorrecta":true}]}""")]        // solo una respuesta
    [InlineData("""{"argumentacion":"A","respuestas":[{"texto":"a","esCorrecta":true},{"texto":"b"}]}""")]          // sin enunciado
    public void Rechaza_respuestas_que_no_sirven(string json) =>
        Assert.Throws<IaRespuestaInvalidaException>(() => PromptSugerencia.LeerTodo(json, 4, new Random(1)));

    [Fact]
    public void Recorta_textos_demasiado_largos()
    {
        var largo = new string('x', 5000);
        var s = PromptSugerencia.LeerTodo(
            $$"""{"enunciado":"E","argumentacion":"{{largo}}","respuestas":[{"texto":"{{largo}}","esCorrecta":true},{"texto":"b"}]}""", 4, new Random(1));
        Assert.Equal(2000, s.Argumentacion!.Length);
        Assert.All(s.Respuestas, r => Assert.True(r.Texto.Length <= 1000));
    }

    [Fact]
    public void El_mensaje_solo_lleva_datos_del_plan()
    {
        var plan = new ContextoPlan("Matemáticas", "6.º", "Primaria", "Fracciones", "Resuelve repartos", null);
        var texto = PromptSugerencia.PedirTodo(plan, 4);
        Assert.Contains("Matemáticas", texto);
        Assert.Contains("Resuelve repartos", texto);
        Assert.Contains("4 respuestas", texto);
    }
}
