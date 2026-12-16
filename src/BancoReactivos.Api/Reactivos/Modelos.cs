namespace BancoReactivos.Api.Reactivos;

// ---------- Entrada ----------
// Las imágenes viajan como Base64 en JSON (byte[]). Una imagen vacía equivale a "sin imagen".

public sealed class RespuestaEntrada
{
    public string? Texto { get; set; }
    public byte[]? Imagen { get; set; }
    public bool EsCorrecta { get; set; }
}

public sealed class ReactivoEntrada
{
    public string Clave { get; set; } = "";
    /// <summary>Disciplina: español, matemáticas o ciencias (dbo.CatArea).</summary>
    public int AreaId { get; set; }
    /// <summary>Grado escolar. Obligatorio (reunión 19/11/2026, 00:01:55).</summary>
    public int GradoId { get; set; }
    /// <summary>Contenido del plan analítico. Obligatorio: «todos los reactivos tienen que tener
    /// identificado un contenido y un PDA» (reunión 19/11/2026).</summary>
    public int ContenidoId { get; set; }
    /// <summary>PDA del contenido elegido. Obligatorio, igual que el contenido.</summary>
    public int PdaId { get; set; }
    public string Descripcion { get; set; } = "";
    public string Argumentacion { get; set; } = "";
    /// <summary>Dificultad que propone quien captura. Opcional: el juez dictamina la suya al evaluar.</summary>
    public byte? GradoDificultadPropuestoId { get; set; }
    public byte[]? Imagen { get; set; }
    public List<RespuestaEntrada> Respuestas { get; set; } = [];

    /// <summary>Solo al actualizar: versión leída (Base64), para detectar ediciones simultáneas.</summary>
    public string? RowVer { get; set; }

    /// <summary>Solo en el alta: reactivo del que este es variante (linaje, script 025). Se ignora al actualizar.</summary>
    public int? ReactivoOrigenId { get; set; }
}

public sealed class FiltroReactivos
{
    public string? Clave { get; set; }            // prefijo
    public int? AreaId { get; set; }
    public int? GradoId { get; set; }
    public byte? EstatusId { get; set; }
    public bool? Usado { get; set; }              // VecesUtilizado > 0
    public bool? PorRevisar { get; set; }         // true: solo los que faltan por enviar a revisión par (fn_ReactivosPorRevisar, script 027)
    public string? Texto { get; set; }            // búsqueda sobre contenido descifrado (en la aplicación)
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

// ---------- Salida ----------

public sealed class ImagenSalida
{
    public string TipoMime { get; set; } = "";
    public byte[] Contenido { get; set; } = [];
}

public sealed class RespuestaSalida
{
    public int Orden { get; set; }
    public string? Texto { get; set; }
    public ImagenSalida? Imagen { get; set; }
    public bool EsCorrecta { get; set; }
}

public sealed class ReactivoDetalle
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public int AreaId { get; set; }
    public string Area { get; set; } = "";
    /// <summary>Campo formativo, derivado de la disciplina: no se captura (reunión 19/11/2026, 00:12:32).</summary>
    public string? CampoFormativo { get; set; }
    /// <summary>Nulos en los reactivos capturados antes del script 019.</summary>
    public int? GradoId { get; set; }
    public string? Grado { get; set; }
    public int? ContenidoId { get; set; }
    public string? Contenido { get; set; }
    public int? PdaId { get; set; }
    public string? Pda { get; set; }
    public string? PdaDescriptor { get; set; }
    public byte EstatusId { get; set; }
    public short CicloActual { get; set; }
    public int VecesUtilizado { get; set; }
    public int CreadoPorUsuarioId { get; set; }
    public string Descripcion { get; set; } = "";
    /// <summary>Vacía en los reactivos capturados antes de que el campo existiera.</summary>
    public string Argumentacion { get; set; } = "";
    public byte? GradoDificultadPropuestoId { get; set; }
    public ImagenSalida? Imagen { get; set; }
    public List<RespuestaSalida> Respuestas { get; set; } = [];
    public string RowVer { get; set; } = "";
}

// ---------- Catálogos académicos (script 019) ----------

public sealed class GradoEscolar
{
    public int GradoId { get; set; }
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string Nivel { get; set; } = "";
    public byte Orden { get; set; }
}

/// <summary>Contenido o PDA del plan analítico. El área los identifica por su texto, no por su número
/// («nosotros siempre tomamos el texto», reunión 19/11/2026, 00:16:04); la clave es interna.</summary>
public sealed class ElementoPlan
{
    public int Id { get; set; }
    public string Clave { get; set; } = "";
    public string Texto { get; set; } = "";
    public string? Descriptor { get; set; }
}

public sealed class ReactivoResumen
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public int AreaId { get; set; }
    public string Area { get; set; } = "";
    public byte EstatusId { get; set; }
    public string Estatus { get; set; } = "";
    public short CicloActual { get; set; }
    public int VecesUtilizado { get; set; }
    public bool EnExamenVigente { get; set; }
    public decimal? PuntuacionPromedio { get; set; }
    public decimal? DificultadPromedio { get; set; }
    public int NumRespuestas { get; set; }
    public int NumCorrectas { get; set; }
    public bool TieneImagen { get; set; }
    public string Registro { get; set; } = "";       // nombre de quien lo capturó
    public DateTime FechaCreacion { get; set; }
    /// <summary>Grado escolar (script 019). Nulo en los reactivos capturados antes de ese script.</summary>
    public string? Grado { get; set; }
}

public sealed class Pagina<T>
{
    public List<T> Items { get; set; } = [];
    public int Total { get; set; }
    public int NumeroPagina { get; set; }
    public int Tamano { get; set; }
    /// <summary>La búsqueda por texto se limitó a los primeros candidatos; refine los filtros.</summary>
    public bool Truncado { get; set; }
}

// ---------- Filas de base de datos ----------

/// <summary>Clasificación académica del reactivo (script 019). Nula en los capturados antes de ese script,
/// por eso los tres campos admiten nulo aunque la API los exija al guardar uno nuevo.</summary>
internal readonly record struct Clasificacion(int? GradoId, int? ContenidoId, int? PdaId);

internal sealed class ReactivoFila
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public int AreaId { get; set; }
    public string Area { get; set; } = "";
    public string? CampoFormativo { get; set; }
    public int? GradoId { get; set; }
    public string? Grado { get; set; }
    public int? ContenidoId { get; set; }
    public string? Contenido { get; set; }
    public int? PdaId { get; set; }
    public string? Pda { get; set; }
    public string? PdaDescriptor { get; set; }
    public byte EstatusReactivoId { get; set; }
    public short CicloActual { get; set; }
    public int VecesUtilizado { get; set; }
    public int CreadoPorUsuarioId { get; set; }
    public byte[] DescripcionCifrada { get; set; } = [];
    public byte[] DescripcionHmac { get; set; } = [];
    public byte[]? ArgumentacionCifrada { get; set; }
    public byte[]? ArgumentacionHmac { get; set; }
    public byte? GradoDificultadPropuestoId { get; set; }
    public byte[]? ImagenCifrada { get; set; }
    public string? ImagenTipoMime { get; set; }
    public byte[]? ImagenHmac { get; set; }
    public byte[] DekCifrada { get; set; } = [];
    public short LlaveCifradoId { get; set; }
    public byte[] RowVer { get; set; } = [];
}

internal sealed class RespuestaFila
{
    public int RespuestaId { get; set; }
    public int ReactivoId { get; set; }
    public byte Orden { get; set; }
    public byte[]? TextoCifrado { get; set; }
    public byte[]? TextoHmac { get; set; }
    public byte[]? ImagenCifrada { get; set; }
    public string? ImagenTipoMime { get; set; }
    public byte[]? ImagenHmac { get; set; }
    public byte[] DekCifrada { get; set; } = [];
    public short LlaveCifradoId { get; set; }
    public bool EsCorrecta { get; set; }
}

internal sealed class DescripcionFila
{
    public int ReactivoId { get; set; }
    public byte[] DescripcionCifrada { get; set; } = [];
    public byte[] DekCifrada { get; set; } = [];
    public short LlaveCifradoId { get; set; }
}
