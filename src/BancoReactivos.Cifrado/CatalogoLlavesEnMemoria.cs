namespace BancoReactivos.Cifrado;

/// <summary>Catálogo de llaves en memoria (pruebas y desarrollo). Producción: bdr.CatLlaveCifrado.</summary>
public sealed class CatalogoLlavesEnMemoria : ILlaveCatalogo
{
    private readonly Dictionary<short, LlaveCifrado> _llaves = new();
    private short _activa;
    private short _siguiente = 1;

    public CatalogoLlavesEnMemoria(string aliasInicial) => Rotar(aliasInicial);

    /// <summary>Registra una llave nueva como activa (la anterior queda retirada pero consultable).</summary>
    public LlaveCifrado Rotar(string alias)
    {
        var llave = new LlaveCifrado(_siguiente++, alias);
        _llaves[llave.Id] = llave;
        _activa = llave.Id;
        return llave;
    }

    public Task<LlaveCifrado> ObtenerActivaAsync(CancellationToken ct = default) =>
        Task.FromResult(_llaves[_activa]);

    public Task<LlaveCifrado> ObtenerAsync(short llaveId, CancellationToken ct = default) =>
        _llaves.TryGetValue(llaveId, out var l)
            ? Task.FromResult(l)
            : throw new LlaveNoDisponibleException($"La llave {llaveId} no está registrada.");
}
