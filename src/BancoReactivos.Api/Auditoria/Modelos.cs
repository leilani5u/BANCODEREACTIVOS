namespace BancoReactivos.Api.Auditoria;

public sealed class AuditoriaOptions
{
    public const string Seccion = "Auditoria";

    /// <summary>Máximo de filas por exportación.</summary>
    public int MaxFilasExportacion { get; set; } = 50_000;

    /// <summary>
    /// Máximo de filas cuando se exporta descifrado: cada reactivo distinto exige desenvolver su llave en el
    /// almacén de llaves, que es lento.
    /// </summary>
    public int MaxFilasExportacionDescifrada { get; set; } = 5_000;
}

public sealed class FiltroBitacora
{
    public int? ReactivoId { get; set; }
    public string? ReactivoClave { get; set; }   // prefijo
    public int? UsuarioId { get; set; }
    public string? Accion { get; set; }          // INSERT, UPDATE, DELETE, ASIGNACION, ESTATUS, SELECCION_EXAMEN, ...
    public string? Entidad { get; set; }         // Reactivo, ReactivoRespuesta, ReactivoAsignacion, ...
    public string? Campo { get; set; }
    public DateOnly? Desde { get; set; }
    public DateOnly? Hasta { get; set; }         // inclusive

    /// <summary>Descifra los valores cifrados de descripción y texto de respuestas (el acceso queda registrado).</summary>
    public bool? Descifrar { get; set; }
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

public sealed class BitacoraEntrada
{
    public long BitacoraId { get; set; }
    public DateTime FechaHora { get; set; }
    public int? UsuarioId { get; set; }
    public string? Usuario { get; set; }
    public string Entidad { get; set; } = "";
    public int EntidadId { get; set; }
    public int? ReactivoId { get; set; }
    public string? ReactivoClave { get; set; }
    public string Accion { get; set; } = "";
    public string? Campo { get; set; }
    /// <summary>Texto cifrado en hexadecimal (descripción y texto) o HMAC (imágenes): nunca contenido en claro.</summary>
    public string? ValorAnterior { get; set; }
    public string? ValorNuevo { get; set; }
    public string? Equipo { get; set; }

    // Solo con descifrar=true y para campos cifrados
    public string? ValorAnteriorDescifrado { get; set; }
    public string? ValorNuevoDescifrado { get; set; }
    /// <summary>Descifrado, NoDisponible (el registro ya no existe o su llave no está) o Alterado.</summary>
    public string? EstadoDescifrado { get; set; }
}

public sealed record ArchivoExportado(byte[] Contenido, string TipoContenido, string Nombre);

// ---------- Reportes (RF-23) ----------

public sealed class ReactivosPorEstatus
{
    public byte EstatusReactivoId { get; set; }
    public string Estatus { get; set; } = "";
    public int Total { get; set; }
}

public sealed class ReactivosPorArea
{
    public int AreaId { get; set; }
    public string Area { get; set; } = "";
    public int Total { get; set; }
    public int Registrados { get; set; }
    public int EnEvaluacion { get; set; }
    public int Evaluados { get; set; }
    public int Inactivos { get; set; }
    public int Utilizados { get; set; }
    public int Disponibles { get; set; }
}

public sealed class ResumenUso
{
    public int Total { get; set; }
    public int Evaluados { get; set; }
    public int Utilizados { get; set; }
    public int Disponibles { get; set; }
    /// <summary>Utilizados entre (utilizados + disponibles), en porcentaje.</summary>
    public decimal PorcentajeUtilizado { get; set; }
}

public sealed class AvanceJuez
{
    public int JuezUsuarioId { get; set; }
    public string Juez { get; set; } = "";
    public int Asignados { get; set; }
    public int SinIniciar { get; set; }
    public int EnProceso { get; set; }
    public int Concluidos { get; set; }
    public int Cancelados { get; set; }
    public int Vencidos { get; set; }
    /// <summary>Nombre y apellidos del juez (Juez es su nombre de usuario).</summary>
    public string NombreCompleto { get; set; } = "";
    /// <summary>Fecha límite pendiente más antigua que ya venció; null si no tiene vencidas.</summary>
    public DateTime? VencidoDesde { get; set; }
    /// <summary>Siguiente fecha límite pendiente a partir de hoy; null si no hay.</summary>
    public DateTime? ProximoVencimiento { get; set; }
}
