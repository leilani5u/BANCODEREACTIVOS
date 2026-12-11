namespace BancoReactivos.Api.Examenes;

// ---------- Evaluaciones (exámenes) ----------

public sealed class ExamenEntrada
{
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public DateOnly? FechaAplicacion { get; set; }
}

/// <summary>Datos editables de una evaluación (la clave no cambia).</summary>
public sealed class ExamenActualizacion
{
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public DateOnly? FechaAplicacion { get; set; }
}

public sealed class CambioEstatusExamen
{
    /// <summary>1 Borrador, 2 Programado, 3 Aplicado. Para cancelar use POST .../cancelar.</summary>
    public byte EstatusId { get; set; }
}

public sealed class FiltroExamenes
{
    public string? Clave { get; set; }          // prefijo
    public byte? EstatusId { get; set; }
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

public class ExamenResumen
{
    public int ExamenId { get; set; }
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public DateTime? FechaAplicacion { get; set; }
    public byte EstatusExamenId { get; set; }
    public string Estatus { get; set; } = "";
    /// <summary>0 Ensamble 0, 1 Pilotaje, 2 Jueceo, 3 Ensamble 1 (script 026). La avanza el ADMIN.</summary>
    public byte EtapaExamenId { get; set; }
    public string Etapa { get; set; } = "";
    public int NumReactivos { get; set; }
    public string CreadoPor { get; set; } = "";
    public DateTime FechaCreacion { get; set; }
    public DateTime? FechaCancelacion { get; set; }
}

public sealed class ExamenReactivoItem
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public string Area { get; set; } = "";
    public short? Orden { get; set; }
    public byte EstatusReactivoId { get; set; }
    public string EstatusReactivo { get; set; } = "";
    public decimal? PuntuacionPromedio { get; set; }
    public decimal? DificultadPromedio { get; set; }
    public DateTime FechaSeleccion { get; set; }
    public string SeleccionadoPor { get; set; } = "";
}

public sealed class ExamenDetalle : ExamenResumen
{
    public List<ExamenReactivoItem> Reactivos { get; set; } = [];
}

// ---------- Selección de reactivos ----------

public sealed class SeleccionReactivos
{
    public List<int> ReactivoIds { get; set; } = [];
}

public sealed class ResultadoSeleccion
{
    public int ReactivoId { get; set; }
    public bool Exito { get; set; }
    public string? Error { get; set; }
}

public sealed class ResumenSeleccion
{
    public int Exitosos { get; set; }
    public int Fallidos { get; set; }
    public List<ResultadoSeleccion> Resultados { get; set; } = [];
}

/// <summary>Nuevo orden: los identificadores de TODOS los reactivos de la evaluación, en el orden deseado.</summary>
public sealed class OrdenReactivos
{
    public List<int> ReactivoIds { get; set; } = [];
}

// ---------- Pantalla de selección y reactivos utilizados ----------

public sealed class FiltroDisponibles
{
    /// <summary>Evaluación para la que se selecciona: su etapa decide qué se ofrece (Ensamble 0: Revisados; Ensamble 1: Validados).</summary>
    public int? ExamenId { get; set; }
    public string? Clave { get; set; }          // prefijo
    public int? AreaId { get; set; }
    public decimal? DificultadMin { get; set; }
    public decimal? DificultadMax { get; set; }
    /// <summary>clave (por omisión), dificultad o usos. La puntuación ya no se usa (11/12/2026).</summary>
    public string? OrdenarPor { get; set; }
    public bool? Descendente { get; set; }
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

public sealed class ReactivoDisponible
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public int AreaId { get; set; }
    public string Area { get; set; } = "";
    public int VecesUtilizado { get; set; }
    public short CicloActual { get; set; }
    public int JuecesConcluidos { get; set; }
    public decimal? PuntuacionPromedio { get; set; }
    public decimal? DificultadPromedio { get; set; }
    /// <summary>Inicio de la descripción (descifrada) para la vista previa; null si no se pudo descifrar.</summary>
    public string? Extracto { get; set; }
}

public sealed class FiltroUtilizados
{
    public int? ExamenId { get; set; }
    public string? Clave { get; set; }          // prefijo de la clave del reactivo
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

public sealed class ReactivoUtilizado
{
    public int ReactivoId { get; set; }
    public string ReactivoClave { get; set; } = "";
    public int ExamenId { get; set; }
    public string ExamenClave { get; set; } = "";
    public string ExamenNombre { get; set; } = "";
    public string EstatusExamen { get; set; } = "";
    public short? Orden { get; set; }
    public DateTime FechaSeleccion { get; set; }
    public string SeleccionadoPor { get; set; } = "";
}
