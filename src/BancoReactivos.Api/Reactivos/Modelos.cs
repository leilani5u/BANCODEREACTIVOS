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
    public int AreaId { get; set; }
    public string Descripcion { get; set; } = "";
    public byte[]? Imagen { get; set; }
    public List<RespuestaEntrada> Respuestas { get; set; } = [];

    /// <summary>Solo al actualizar: versión leída (Base64), para detectar ediciones simultáneas.</summary>
    public string? RowVer { get; set; }
}

public sealed class FiltroReactivos
{
    public string? Clave { get; set; }            // prefijo
    public int? AreaId { get; set; }
    public byte? EstatusId { get; set; }
    public bool? Usado { get; set; }              // VecesUtilizado > 0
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
    public byte EstatusId { get; set; }
    public short CicloActual { get; set; }
    public int VecesUtilizado { get; set; }
    public int CreadoPorUsuarioId { get; set; }
    public string Descripcion { get; set; } = "";
    public ImagenSalida? Imagen { get; set; }
    public List<RespuestaSalida> Respuestas { get; set; } = [];
    public string RowVer { get; set; } = "";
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

internal sealed class ReactivoFila
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public int AreaId { get; set; }
    public string Area { get; set; } = "";
    public byte EstatusReactivoId { get; set; }
    public short CicloActual { get; set; }
    public int VecesUtilizado { get; set; }
    public int CreadoPorUsuarioId { get; set; }
    public byte[] DescripcionCifrada { get; set; } = [];
    public byte[] DescripcionHmac { get; set; } = [];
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
