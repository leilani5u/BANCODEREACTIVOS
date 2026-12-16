namespace BancoReactivos.Api.Ia;

/// <summary>
/// Qué se pide. Solo se envían al proveedor los TEXTOS del catálogo (disciplina, grado, contenido y PDA);
/// nunca datos de usuarios ni reactivos del banco (decisión del área usuaria, 09/12/2026).
/// </summary>
public sealed class SolicitudSugerencia
{
    public int AreaId { get; set; }
    public int GradoId { get; set; }
    public int ContenidoId { get; set; }
    public int PdaId { get; set; }

    /// <summary>"todo" (por omisión), "argumentacion" o "respuesta".</summary>
    public string? Parte { get; set; }

    /// <summary>Para "argumentacion" y "respuesta": la sugerencia completa de la que se parte (la guarda el servidor).</summary>
    public string? SugerenciaId { get; set; }

    /// <summary>Para "respuesta": posición (0 = A) de la respuesta sugerida que se quiere cambiar.</summary>
    public int? Indice { get; set; }

    /// <summary>Para "todo": cuántas respuestas (2 a 6). Por omisión 4.</summary>
    public int? NumRespuestas { get; set; }
}

public sealed class RespuestaSugerida
{
    public string Texto { get; set; } = "";
    public bool EsCorrecta { get; set; }
    /// <summary>Por qué es la correcta o qué error representa el distractor. Solo orienta al docente; no se guarda.</summary>
    public string Motivo { get; set; } = "";
}

public sealed class SugerenciaReactivo
{
    public string SugerenciaId { get; set; } = "";
    public string? Enunciado { get; set; }
    public string? Argumentacion { get; set; }
    public List<RespuestaSugerida> Respuestas { get; set; } = [];
    /// <summary>Para "respuesta": la nueva respuesta que reemplaza a la del índice pedido.</summary>
    public RespuestaSugerida? Respuesta { get; set; }
    public int UsadasHoy { get; set; }
    public int LimiteDiario { get; set; }
}

public sealed class EstadoIa
{
    /// <summary>true si este usuario puede pedir sugerencias ahora (rol, encendido y configurado).</summary>
    public bool Disponible { get; set; }
    /// <summary>true si puede pedir la revisión con IA como juez (necesita además IA_JUEZ_HABILITADA). Con varios roles
    /// (script 029) un elaborador que también es juez tiene los dos interruptores por separado.</summary>
    public bool DisponibleJuez { get; set; }
    public bool Habilitada { get; set; }
    public bool Configurada { get; set; }
    public int UsadasHoy { get; set; }
    public int LimiteDiario { get; set; }
}

/// <summary>Qué hizo el docente con cada sugerencia, para la Bitácora. No incluye textos.</summary>
public sealed class ResumenUsoIa
{
    public int ReactivoId { get; set; }
    public string? SugerenciaId { get; set; }
    public List<PiezaUsoIa> Piezas { get; set; } = [];
}

public sealed class PiezaUsoIa
{
    /// <summary>"enunciado", "argumentacion" o "respuesta-A", "respuesta-B"…</summary>
    public string Pieza { get; set; } = "";
    /// <summary>"aceptada", "editada" o "descartada".</summary>
    public string Estado { get; set; } = "";
}

public sealed class ConfiguracionIaAdmin
{
    public bool Habilitada { get; set; }
    /// <summary>Revisión con IA para el juez (script 025). Envía el contenido del reactivo al proveedor.</summary>
    public bool HabilitadaJuez { get; set; }
    public int LimiteDiario { get; set; }
    public bool Configurada { get; set; }
    public string Endpoint { get; set; } = "";
    public string Deployment { get; set; } = "";
    public string OrigenLlave { get; set; } = "";
    public int SugerenciasHoy { get; set; }
    public int UsuariosHoy { get; set; }
}

public sealed class ConfiguracionIaEntrada
{
    public bool Habilitada { get; set; }
    public bool HabilitadaJuez { get; set; }
    public int LimiteDiario { get; set; }
}

// ---------- Revisión del reactivo para el juez (script 025) ----------

/// <summary>Observación de la IA sobre el reactivo. Solo de consulta: el juez no puede aplicarla.</summary>
public sealed class ObservacionIa
{
    /// <summary>claridad, alineacion, correcta, distractores, pistas, grado u otro.</summary>
    public string Tipo { get; set; } = "otro";
    public string Texto { get; set; } = "";
}

public sealed class RespuestaRevisada
{
    public string Letra { get; set; } = "";
    public string Texto { get; set; } = "";
    public string Motivo { get; set; } = "";
}

/// <summary>Revisión que la IA propone al juez. No cambia el reactivo: el juez solo la lee y, si quiere, da su opinión.</summary>
public sealed class RevisionIaJuez
{
    public List<ObservacionIa> Observaciones { get; set; } = [];
    public string? EnunciadoSugerido { get; set; }
    public string? ArgumentacionSugerida { get; set; }
    public List<RespuestaRevisada> RespuestasSugeridas { get; set; } = [];
    public int UsadasHoy { get; set; }
    public int LimiteDiario { get; set; }
}
