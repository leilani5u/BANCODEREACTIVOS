namespace BancoReactivos.Api.Infraestructura;

/// <summary>Opciones de la interfaz que se pueden cambiar sin recompilar el front (sección "Interfaz" de appsettings).</summary>
public sealed class InterfazOptions
{
    public const string Seccion = "Interfaz";

    /// <summary>
    /// Muestra u oculta la guía paso a paso por rol. true = el botón "Guía" aparece y se abre sola la primera vez
    /// que cada persona entra; false = no hay guía en ninguna pantalla. Por omisión: true.
    /// </summary>
    public bool GuiaActiva { get; set; } = true;
}
