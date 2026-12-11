using BancoReactivos.Api.Reactivos;

namespace BancoReactivos.Api.Evaluacion;

// ---------- Envío a jueces (ADMIN) ----------

public sealed class AsignacionSolicitud
{
    public List<int> ReactivoIds { get; set; } = [];
    public List<int> JuezIds { get; set; } = [];
    public DateOnly? FechaLimite { get; set; }
    /// <summary>Indicaciones del administrador para el juez (opcional, se guardan en claro).</summary>
    public string? Indicaciones { get; set; }
}

/// <summary>Un juez que ya tiene asignado un reactivo en el ciclo vigente.</summary>
public sealed class AsignacionVigente
{
    public int ReactivoId { get; set; }
    public int JuezId { get; set; }
}

/// <summary>Reasignación: la asignación pendiente pasa a otro juez. Sin fecha límite se conserva la de la original.</summary>
public sealed class ReasignacionSolicitud
{
    public int JuezId { get; set; }
    public DateOnly? FechaLimite { get; set; }
}

/// <summary>Resultado de asignar un reactivo a un juez. Cada par se procesa en su propia transacción.</summary>
public sealed class ResultadoAsignacion
{
    public int ReactivoId { get; set; }
    public int JuezId { get; set; }
    public bool Exito { get; set; }
    public string? Error { get; set; }
}

public sealed class ResumenAsignaciones
{
    public int Exitosas { get; set; }
    public int Fallidas { get; set; }
    public List<ResultadoAsignacion> Resultados { get; set; } = [];
}

public sealed class FiltroAsignaciones
{
    public int? ReactivoId { get; set; }
    public int? JuezId { get; set; }
    public byte? EstatusId { get; set; }
    public bool? Vencidas { get; set; }
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

public sealed class AsignacionResumen
{
    public int AsignacionId { get; set; }
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public short Ciclo { get; set; }
    public int JuezUsuarioId { get; set; }
    public string Juez { get; set; } = "";
    public byte EstatusAsignacionId { get; set; }
    public string EstatusAsignacion { get; set; } = "";
    public byte? DificultadValor { get; set; }
    public string? Dificultad { get; set; }
    public decimal? Puntuacion { get; set; }
    public DateTime FechaAsignacion { get; set; }
    public DateTime? FechaLimite { get; set; }
    public DateTime? FechaConclusion { get; set; }
    public bool Vencida { get; set; }
}

// ---------- Bandeja y evaluación del juez ----------

public sealed class MiReactivo
{
    public int AsignacionId { get; set; }
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public string Area { get; set; } = "";
    public byte EstatusAsignacionId { get; set; }
    public string EstatusAsignacion { get; set; } = "";
    public DateTime FechaAsignacion { get; set; }
    public DateTime? FechaLimite { get; set; }
    public bool Vencida { get; set; }
    public byte? GradoDificultadId { get; set; }
    public decimal? Puntuacion { get; set; }
    /// <summary>Inicio de la descripción (descifrada); null si no se pudo descifrar.</summary>
    public string? Extracto { get; set; }
}

public sealed class DatosEvaluacion
{
    public byte? GradoDificultadId { get; set; }
    public decimal? Puntuacion { get; set; }
    public string? Observacion { get; set; }
    /// <summary>Último guardado de la evaluación; null si el juez aún no guarda nada.</summary>
    public DateTime? UltimoGuardado { get; set; }
}

public sealed class EvaluacionJuezDetalle
{
    public int AsignacionId { get; set; }
    public byte EstatusAsignacionId { get; set; }
    public string EstatusAsignacion { get; set; } = "";
    public DateTime? FechaLimite { get; set; }
    public string? Indicaciones { get; set; }
    /// <summary>Otros jueces con este reactivo en el ciclo vigente (sin canceladas): pueden editar el mismo contenido.</summary>
    public int OtrosJueces { get; set; }
    /// <summary>Verdadero mientras la asignación no esté concluida ni cancelada (RN-05, RN-07).</summary>
    public bool Editable { get; set; }
    public DatosEvaluacion Evaluacion { get; set; } = new();
    public ReactivoDetalle Reactivo { get; set; } = new();
}

/// <summary>
/// Guardar avances o concluir desde una sola pantalla. Los campos nulos conservan el valor actual.
/// Si se envía descripción o imagen se exige <see cref="RowVer"/> (el valor leído) para detectar ediciones simultáneas.
/// </summary>
public sealed class EvaluacionJuezEntrada
{
    public string? Descripcion { get; set; }
    public byte[]? Imagen { get; set; }
    public bool QuitarImagen { get; set; }
    public string? RowVer { get; set; }

    public byte? GradoDificultadId { get; set; }
    public decimal? Puntuacion { get; set; }
    public string? Observacion { get; set; }
}

// ---------- Resultados (RF-17) ----------

public sealed class ResultadoJuez
{
    public int AsignacionId { get; set; }
    public int JuezUsuarioId { get; set; }
    public string Juez { get; set; } = "";
    public byte EstatusAsignacionId { get; set; }
    public string EstatusAsignacion { get; set; } = "";
    public byte? DificultadValor { get; set; }
    public string? Dificultad { get; set; }
    public decimal? Puntuacion { get; set; }
    public string? Observacion { get; set; }
    public DateTime FechaAsignacion { get; set; }
    public DateTime? FechaLimite { get; set; }
    public DateTime? FechaConclusion { get; set; }
}

public sealed class ResultadoReactivo
{
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public byte EstatusId { get; set; }
    public string Estatus { get; set; } = "";
    public short CicloActual { get; set; }
    public int JuecesConcluidos { get; set; }
    public decimal? PuntuacionPromedio { get; set; }
    public decimal? DificultadPromedio { get; set; }
    public List<ResultadoJuez> Jueces { get; set; } = [];
}

/// <summary>
/// Grado de dificultad. El área usuaria trabaja con letra (F, M, D); <see cref="Clave"/> es esa letra.
/// Se devuelven también los grados retirados (<see cref="Activo"/> falso) para poder mostrar el nombre de
/// los dictámenes emitidos con la escala anterior; las pantallas solo ofrecen los activos para elegir.
/// </summary>
public sealed class GradoDificultad
{
    public byte GradoDificultadId { get; set; }
    public byte Valor { get; set; }
    public string Nombre { get; set; } = "";
    public string? Clave { get; set; }
    public bool Activo { get; set; }
}

/// <summary>Dictamen del ADMIN al terminar el jueceo: true = Validado, false = No validado.</summary>
public sealed class DictamenSolicitud
{
    public bool? Validado { get; set; }
}
