using BancoReactivos.Api.Examenes;
using BancoReactivos.Api.Reactivos;
using ClosedXML.Excel;
using DocumentFormat.OpenXml.Packaging;
using DocumentFormat.OpenXml.Validation;

namespace BancoReactivos.Api.Tests;

/// <summary>Cuadernillo en Word y tabla de especificaciones en Excel (reunión del 15/12/2026); no necesitan base de datos.</summary>
public class ExportacionExamenTests
{
    // Imágenes reales de 1x1 y una cabecera JPG de 640x480 (solo se leen sus dimensiones).
    private static readonly byte[] Png = Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==");
    private static readonly byte[] Gif = Convert.FromBase64String("R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7");
    private static readonly byte[] Jpg =
    [
        0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
        0xFF, 0xC0, 0x00, 0x11, 0x08, 0x01, 0xE0, 0x02, 0x80, 0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01, 0xFF, 0xD9,
    ];

    [Fact]
    public void Lee_las_dimensiones_de_png_gif_y_jpg()
    {
        Assert.Equal((1, 1), DimensionesImagen.Leer(Png));
        Assert.Equal((1, 1), DimensionesImagen.Leer(Gif));
        Assert.Equal((640, 480), DimensionesImagen.Leer(Jpg));
        Assert.Null(DimensionesImagen.Leer([0x00, 0x01, 0x02]));
    }

    [Fact]
    public void El_cuadernillo_en_Word_es_valido_e_incluye_imagenes_y_clave()
    {
        var (examen, detalle) = Ejemplo();
        var bytes = CuadernilloWord.Generar(examen, detalle, conClave: true);

        using var ms = new MemoryStream(bytes);
        using var doc = WordprocessingDocument.Open(ms, false);
        var errores = new OpenXmlValidator().Validate(doc).Select(e => $"{e.Path?.XPath}: {e.Description}").ToList();
        Assert.True(errores.Count == 0, string.Join("\n", errores));

        Assert.Equal(3, doc.MainDocumentPart!.ImageParts.Count());       // enunciado PNG, opciones GIF y JPG
        var texto = doc.MainDocumentPart.Document.Body!.InnerText;
        Assert.Contains("¿Cuánto es 2 + 2?", texto);
        Assert.Contains("Clave de respuestas · EV-01", texto);
        Assert.False(texto.Contains('\u0001'));                         // los caracteres de control se quitan
        Assert.Contains("Línea dos", texto);
    }

    [Fact]
    public void Sin_clave_el_cuadernillo_no_trae_las_respuestas()
    {
        var (examen, detalle) = Ejemplo();
        using var ms = new MemoryStream(CuadernilloWord.Generar(examen, detalle, conClave: false));
        using var doc = WordprocessingDocument.Open(ms, false);
        Assert.DoesNotContain("Clave de respuestas", doc.MainDocumentPart!.Document.Body!.InnerText);
    }

    [Fact]
    public void La_tabla_de_especificaciones_trae_clasificacion_respuesta_y_trayectoria()
    {
        var (examen, detalle) = Ejemplo();
        var trayectoria = new Dictionary<int, TrayectoriaReactivo>
        {
            [10] = new() { ReactivoId = 10, Alta = new DateTime(2026, 11, 5), RevisionParAprobada = new DateTime(2026, 11, 20), JuecesConcluidos = 2 },
        };
        var bytes = TablaEspecificaciones.Generar(examen, detalle, new Dictionary<byte, string> { [3] = "Medio" }, trayectoria);

        using var libro = new XLWorkbook(new MemoryStream(bytes));
        var hoja = libro.Worksheet("Especificaciones");
        Assert.Equal("Clave del reactivo", hoja.Cell(8, 2).GetString());
        Assert.Equal("R-001", hoja.Cell(9, 2).GetString());
        Assert.Equal("Medio", hoja.Cell(9, 9).GetString());
        Assert.Equal("B", hoja.Cell(9, 12).GetString());
        // Texto de usuario que parece fórmula: queda como texto (prefijo de texto de Excel), nunca como fórmula.
        Assert.False(hoja.Cell(9, 13).HasFormula);
        Assert.Equal(XLDataType.Text, hoja.Cell(9, 13).DataType);
        Assert.EndsWith("=HYPERLINK(\"x\")", hoja.Cell(9, 13).GetString());

        var tray = libro.Worksheet("Trayectoria");
        Assert.Equal("05/11/2026", tray.Cell(9, 3).GetString());
        Assert.Equal("20/11/2026", tray.Cell(9, 6).GetString());
        Assert.Equal(2, tray.Cell(9, 9).GetValue<int>());
    }

    private static (ExamenDetalle, List<ReactivoDetalle>) Ejemplo()
    {
        var examen = new ExamenDetalle
        {
            ExamenId = 1, Clave = "EV-01", Nombre = "Evaluación de prueba", Descripcion = "Primaria", Etapa = "Ensamble 1", Estatus = "Borrador",
            Reactivos = [new ExamenReactivoItem { ReactivoId = 10, Clave = "R-001", EstatusReactivo = "Validado", DificultadPromedio = 2.5m }],
        };
        var reactivo = new ReactivoDetalle
        {
            ReactivoId = 10, Clave = "R-001", Area = "Matemáticas", CampoFormativo = "Saberes", Grado = "3° primaria",
            Contenido = "Suma", Pda = "Suma de números", GradoDificultadPropuestoId = 3, CicloActual = 1,
            Descripcion = "¿Cuánto es 2 + 2?\nLínea dos\u0001", Argumentacion = "=HYPERLINK(\"x\")",
            Imagen = new ImagenSalida { TipoMime = "image/png", Contenido = Png },
            Respuestas =
            [
                new RespuestaSalida { Orden = 1, Texto = "3" },
                new RespuestaSalida { Orden = 2, Texto = "4", EsCorrecta = true, Imagen = new ImagenSalida { TipoMime = "image/gif", Contenido = Gif } },
                new RespuestaSalida { Orden = 3, Imagen = new ImagenSalida { TipoMime = "image/jpeg", Contenido = Jpg } },
            ],
        };
        return (examen, [reactivo]);
    }
}
