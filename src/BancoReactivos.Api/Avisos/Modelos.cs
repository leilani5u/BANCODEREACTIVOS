namespace BancoReactivos.Api.Avisos;

/// <summary>Tipos de aviso (columna dbo.Aviso.Tipo, script 027).</summary>
public static class TiposAviso
{
    public const string RevisionAsignada = "REVISION_ASIGNADA";
    public const string RevisionCancelada = "REVISION_CANCELADA";
    public const string RevisionAprobada = "REVISION_APROBADA";
    public const string RevisionDevuelta = "REVISION_DEVUELTA";
    public const string RevisionCorregida = "REVISION_CORREGIDA";
}

/// <summary>
/// Solo para el ADMIN: reactivos que faltan por enviar a revisión par (dbo.fn_ReactivosPorRevisar). Se calcula al
/// consultar, así que baja sola cuando el ADMIN los asigna.
/// </summary>
public sealed class PendientesRevision
{
    public int PorRevisar { get; set; }
    public int Nuevos { get; set; }
    public int Corregidos { get; set; }
    public int Editados { get; set; }
}

public sealed class Aviso
{
    public int AvisoId { get; set; }
    public string Tipo { get; set; } = "";
    public int? ReactivoId { get; set; }
    public int? RevisionParId { get; set; }
    public string Mensaje { get; set; } = "";
    public DateTime FechaCreacion { get; set; }
    public bool Leido { get; set; }
}

public sealed class NoLeidosPorTipo
{
    public string Tipo { get; set; } = "";
    public int Total { get; set; }
}

/// <summary>Avisos del usuario de la sesión: los más recientes y cuántos siguen sin leer (en total y por tipo).</summary>
public sealed class MisAvisos
{
    public int NoLeidos { get; set; }
    public List<NoLeidosPorTipo> PorTipo { get; set; } = [];
    public List<Aviso> Items { get; set; } = [];
    /// <summary>Null para los roles que no asignan revisiones.</summary>
    public PendientesRevision? Pendientes { get; set; }
}
