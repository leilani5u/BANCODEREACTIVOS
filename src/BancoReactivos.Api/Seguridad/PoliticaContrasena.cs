using System.Security.Cryptography;
using Microsoft.Extensions.Options;

namespace BancoReactivos.Api.Seguridad;

/// <summary>Política de contraseñas y generación de contraseñas temporales.</summary>
public sealed class PoliticaContrasena(IOptions<SeguridadOptions> opciones)
{
    private const string Mayusculas = "ABCDEFGHJKLMNPQRSTUVWXYZ";      // sin I ni O (ambiguas)
    private const string Minusculas = "abcdefghijkmnopqrstuvwxyz";     // sin l
    private const string Digitos = "23456789";                          // sin 0 ni 1
    private const string Simbolos = "!@#$%&*?-_+=";

    /// <returns>Los incumplimientos, o una lista vacía si la contraseña es válida.</returns>
    public string[] Validar(string? password, string? nombreUsuario = null)
    {
        var o = opciones.Value;
        var errores = new List<string>();
        if (string.IsNullOrEmpty(password)) return ["La contraseña es obligatoria."];

        if (password.Length < o.MinLongitudPassword) errores.Add($"Debe tener al menos {o.MinLongitudPassword} caracteres.");
        if (password.Length > o.MaxLongitudPassword) errores.Add($"Admite hasta {o.MaxLongitudPassword} caracteres.");
        if (o.RequiereMayuscula && !password.Any(char.IsUpper)) errores.Add("Debe incluir una letra mayúscula.");
        if (o.RequiereMinuscula && !password.Any(char.IsLower)) errores.Add("Debe incluir una letra minúscula.");
        if (o.RequiereDigito && !password.Any(char.IsDigit)) errores.Add("Debe incluir un número.");
        if (o.RequiereSimbolo && !password.Any(c => !char.IsLetterOrDigit(c) && !char.IsWhiteSpace(c))) errores.Add("Debe incluir un símbolo.");
        if (!string.IsNullOrWhiteSpace(nombreUsuario) && nombreUsuario.Length >= 3
            && password.Contains(nombreUsuario, StringComparison.OrdinalIgnoreCase))
            errores.Add("No debe contener el nombre de usuario.");
        return errores.ToArray();
    }

    /// <summary>Contraseña aleatoria que cumple la política (para claves temporales).</summary>
    public string Generar()
    {
        var o = opciones.Value;
        var largo = Math.Clamp(Math.Max(16, o.MinLongitudPassword), 8, o.MaxLongitudPassword);
        var todos = Mayusculas + Minusculas + Digitos + Simbolos;

        var caracteres = new List<char>();
        if (o.RequiereMayuscula) caracteres.Add(Elegir(Mayusculas));
        if (o.RequiereMinuscula) caracteres.Add(Elegir(Minusculas));
        if (o.RequiereDigito) caracteres.Add(Elegir(Digitos));
        if (o.RequiereSimbolo) caracteres.Add(Elegir(Simbolos));
        while (caracteres.Count < largo) caracteres.Add(Elegir(todos));

        // mezcla (Fisher-Yates con generador criptográfico)
        for (var i = caracteres.Count - 1; i > 0; i--)
        {
            var j = RandomNumberGenerator.GetInt32(i + 1);
            (caracteres[i], caracteres[j]) = (caracteres[j], caracteres[i]);
        }
        return new string(caracteres.ToArray());
    }

    private static char Elegir(string alfabeto) => alfabeto[RandomNumberGenerator.GetInt32(alfabeto.Length)];
}
