using BancoReactivos.Api.Reactivos;

namespace BancoReactivos.Api.RevisionPar;

// ---------- ADMIN: asignación y seguimiento ----------

public sealed class AsignacionRevisionSolicitud
{
    public List<int> ReactivoIds { get; set; } = [];
    public int RevisorId { get; set; }
    public DateOnly? FechaLimite { get; set; }
}

public sealed class ResultadoAsignacionRevision
{
    public int ReactivoId { get; set; }
    public bool Exito { get; set; }
    public string? Error { get; set; }
}

public sealed class ResumenAsignacionRevision
{
    public int Exitosas { get; set; }
    public int Fallidas { get; set; }
    public List<ResultadoAsignacionRevision> Resultados { get; set; } = [];
}

public sealed class FiltroRevisiones
{
    public int? ReactivoId { get; set; }
    public int? RevisorId { get; set; }
    public byte? EstatusId { get; set; }
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

/// <summary>Fila del seguimiento del ADMIN: él sí ve al autor y al revisor.</summary>
public sealed class RevisionResumen
{
    public int RevisionParId { get; set; }
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public string Autor { get; set; } = "";
    public int RevisorUsuarioId { get; set; }
    public string Revisor { get; set; } = "";
    public short Ciclo { get; set; }
    public byte EstatusRevisionParId { get; set; }
    public string Estatus { get; set; } = "";
    public DateTime FechaAsignacion { get; set; }
    public DateTime? FechaLimite { get; set; }
    public DateTime? FechaConclusion { get; set; }
    public string? Observaciones { get; set; }
}

/// <summary>Usuario que puede revisar como par (CAPT o REVPAR activo).</summary>
public sealed class RevisorPar
{
    public int UsuarioId { get; set; }
    public string Nombre { get; set; } = "";
    public int Pendientes { get; set; }
}

// ---------- Revisor par ----------

/// <summary>Bandeja del revisor: sin autor (no debe saber quién elaboró el reactivo).</summary>
public sealed class MiRevision
{
    public int RevisionParId { get; set; }
    public int ReactivoId { get; set; }
    public string Clave { get; set; } = "";
    public string Area { get; set; } = "";
    public byte EstatusRevisionParId { get; set; }
    public string Estatus { get; set; } = "";
    public DateTime FechaAsignacion { get; set; }
    public DateTime? FechaLimite { get; set; }
    public DateTime? FechaConclusion { get; set; }
    public bool Vencida { get; set; }
    public string? Extracto { get; set; }
}

public sealed class RevisionDetalle
{
    public int RevisionParId { get; set; }
    public byte EstatusRevisionParId { get; set; }
    public string Estatus { get; set; } = "";
    public DateTime? FechaLimite { get; set; }
    public string? Observaciones { get; set; }
    public bool Editable { get; set; }
    public ReactivoDetalle Reactivo { get; set; } = new();
}

public sealed class ConclusionRevision
{
    public bool? Aprobada { get; set; }
    public string? Observaciones { get; set; }
}

// ---------- Elaborador: observaciones recibidas ----------

public sealed class RevisionDeReactivo
{
    public int RevisionParId { get; set; }
    public short Ciclo { get; set; }
    public byte EstatusRevisionParId { get; set; }
    public string Estatus { get; set; } = "";
    public DateTime FechaAsignacion { get; set; }
    public DateTime? FechaConclusion { get; set; }
    public string? Observaciones { get; set; }
    /// <summary>Solo para el ADMIN; el elaborador recibe null.</summary>
    public string? Revisor { get; set; }
}
