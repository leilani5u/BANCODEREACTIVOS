namespace BancoReactivos.Api.Administracion;

// ---------- Usuarios (RF-02) ----------

public sealed class UsuarioEntrada
{
    public string NombreUsuario { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string ApellidoPaterno { get; set; } = "";
    public string? ApellidoMaterno { get; set; }
    public string Correo { get; set; } = "";
    /// <summary>Rol principal: decide la pantalla de inicio.</summary>
    public int RolId { get; set; }
    /// <summary>Otros roles del mismo usuario (script 029), p. ej. un elaborador que también es juez.</summary>
    public List<int>? RolesAdicionales { get; set; }

    /// <summary>Contraseña inicial indicada por el administrador (debe cumplir la política).</summary>
    public string? Password { get; set; }
    /// <summary>Genera una contraseña temporal aleatoria y la devuelve una sola vez.</summary>
    public bool GenerarPassword { get; set; }
}

public sealed class UsuarioActualizacion
{
    public string Nombre { get; set; } = "";
    public string ApellidoPaterno { get; set; } = "";
    public string? ApellidoMaterno { get; set; }
    public string Correo { get; set; } = "";
    public int RolId { get; set; }
    /// <summary>Lista completa de roles adicionales. Null: no se cambian.</summary>
    public List<int>? RolesAdicionales { get; set; }
}

public sealed class RestablecerPasswordSolicitud
{
    public string? Password { get; set; }
    public bool GenerarPassword { get; set; }
}

public sealed class FiltroUsuarios
{
    /// <summary>Busca en usuario, correo y nombre.</summary>
    public string? Texto { get; set; }
    /// <summary>Usuarios con ese rol, como principal o como adicional.</summary>
    public int? RolId { get; set; }
    public bool? Activo { get; set; }
    public int? Pagina { get; set; }
    public int? Tamano { get; set; }
}

public class UsuarioResumen
{
    public int UsuarioId { get; set; }
    public string NombreUsuario { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string ApellidoPaterno { get; set; } = "";
    public string? ApellidoMaterno { get; set; }
    public string Correo { get; set; } = "";
    public int RolId { get; set; }
    public string Rol { get; set; } = "";
    public string RolNombre { get; set; } = "";
    /// <summary>Identificadores de los roles adicionales (script 029).</summary>
    public List<int> RolesAdicionales => RolesAdicionalesIds is null ? [] : [.. RolesAdicionalesIds.Split(',').Select(int.Parse)];
    /// <summary>Nombres de los roles adicionales, separados por coma, para mostrar.</summary>
    public string? RolesAdicionalesNombres { get; set; }
    [System.Text.Json.Serialization.JsonIgnore] public string? RolesAdicionalesIds { get; set; }
    public bool Activo { get; set; }
    public bool Bloqueado { get; set; }
    public bool DebeCambiarPassword { get; set; }
    public DateTime? UltimoAcceso { get; set; }
    public DateTime FechaCreacion { get; set; }
}

/// <summary>Respuesta de alta o restablecimiento: la contraseña temporal solo se muestra aquí, una vez.</summary>
public sealed class UsuarioConPassword
{
    public UsuarioResumen Usuario { get; set; } = new();
    public string? PasswordTemporal { get; set; }
}

// ---------- Roles (RF-03) ----------

public sealed class RolEntrada
{
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
}

public sealed class RolActualizacion
{
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public bool Activo { get; set; }
}

public sealed class RolResumen
{
    public int RolId { get; set; }
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public bool Activo { get; set; }
    public int NumUsuarios { get; set; }
    /// <summary>ADMIN, CAPT, JUEZ y DISEÑADOR: sus permisos viven en el código y no pueden desactivarse.</summary>
    public bool EsDelSistema { get; set; }
}

// ---------- Catálogos (RF-04) ----------

public sealed class AreaEntrada
{
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
}

public sealed class AreaActualizacion
{
    public string Nombre { get; set; } = "";
    public bool Activo { get; set; }
}

public sealed class AreaAdmin
{
    public int AreaId { get; set; }
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
    public bool Activo { get; set; }
    public int NumReactivos { get; set; }
}

public sealed class DificultadEntrada
{
    /// <summary>Valor numérico de la escala (1 a 10); no se repite ni se modifica después.</summary>
    public int Valor { get; set; }
    public string Nombre { get; set; } = "";
    /// <summary>Letra con la que el área usuaria trabaja el grado (F, M, D). Obligatoria: el catálogo exige
    /// que todo grado activo tenga su letra, y no puede repetirse entre los activos (script 018).</summary>
    public string Clave { get; set; } = "";
}

public sealed class DificultadActualizacion
{
    public string Nombre { get; set; } = "";
    /// <summary>Letra del grado. Nula conserva la actual.</summary>
    public string? Clave { get; set; }
    /// <summary>Retira el grado del catálogo sin borrarlo: los dictámenes que lo usan se conservan y
    /// la API deja de ofrecerlo. Nulo conserva el estado actual.</summary>
    public bool? Activo { get; set; }
}

public sealed class ElementoCatalogo
{
    public int Id { get; set; }
    public string Clave { get; set; } = "";
    public string Nombre { get; set; } = "";
}

/// <summary>Los estatus son de solo consulta (RF-04): los usa la lógica del sistema.</summary>
public sealed class CatalogoEstatus
{
    public List<ElementoCatalogo> Reactivo { get; set; } = [];
    public List<ElementoCatalogo> Asignacion { get; set; } = [];
    public List<ElementoCatalogo> Examen { get; set; } = [];
}

// ---------- Llaves de cifrado (RF-26) ----------

public sealed class LlaveAdmin
{
    public short LlaveCifradoId { get; set; }
    public string Alias { get; set; } = "";
    public string Algoritmo { get; set; } = "";
    public bool Activa { get; set; }
    public DateTime FechaCreacion { get; set; }
    public DateTime? FechaRetiro { get; set; }
    /// <summary>Llaves de datos (reactivos y respuestas) que siguen envueltas con esta llave.</summary>
    public int DekEnUso { get; set; }
}

public sealed class RotacionSolicitud
{
    public string Alias { get; set; } = "";
}

public sealed class ErrorReenvuelto
{
    public string Entidad { get; set; } = "";
    public int Id { get; set; }
    public string Error { get; set; } = "";
}

public sealed class ResultadoReenvuelto
{
    public int Procesados { get; set; }
    public int Fallidos { get; set; }
    /// <summary>Llaves de datos que aún usan una llave retirada. Cuando llega a 0 la llave retirada puede darse de baja del vault.</summary>
    public int Pendientes { get; set; }
    public List<ErrorReenvuelto> Errores { get; set; } = [];
}
