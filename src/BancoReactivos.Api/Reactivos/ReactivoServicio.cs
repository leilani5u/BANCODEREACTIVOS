using System.Globalization;
using System.Text;
using BancoReactivos.Api.Datos;
using BancoReactivos.Api.Infraestructura;
using BancoReactivos.Api.Seguridad;
using BancoReactivos.Cifrado;
using Dapper;
using Microsoft.Data.SqlClient;

namespace BancoReactivos.Api.Reactivos;

/// <summary>
/// Casos de uso de reactivos (RF-05 a RF-09): valida, autoriza por rol y por pertenencia, cifra al guardar y
/// descifra solo el reactivo que se abre. Es la única capa que ve contenido en claro junto con el servicio de cifrado.
/// </summary>
internal sealed class ReactivoServicio(
    FabricaConexiones fabrica,
    ReactivoRepositorio repo,
    IServicioCifrado cifrado,
    IUsuarioActual usuario,
    ILogger<ReactivoServicio> log)
{
    // Estatus del reactivo (script 026): Registrado -> Revisado -> Piloteado -> En jueceo -> Validado / No validado.
    private const byte Registrado = 1, EnJueceo = 2, Validado = 3, Revisado = 5, NoValidado = 7;
    public const int MaxCandidatosBusquedaTexto = 500;

    // ---------- Consulta ----------

    public async Task<ReactivoDetalle> ObtenerAsync(int id, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var fila = await repo.ObtenerAsync(cn, id, ct) ?? throw new NoEncontradoException("El reactivo no existe.");
        if (!await PuedeVerAsync(cn, fila, ct))
            throw new ProhibidoException("No tiene acceso a este reactivo.");
        var respuestas = await repo.RespuestasAsync(cn, id, ct);
        return await ConstruirDetalleAsync(fila, respuestas, ct);
    }

    /// <summary>
    /// Inicio de la descripción de cada reactivo (hasta <paramref name="largo"/> caracteres, con "…" si se recorta), para la
    /// bandeja del juez. Quien llama ya verificó que el usuario puede ver esos reactivos. Un reactivo que no se puede
    /// descifrar (llave no disponible o contenido alterado) se omite del resultado: la bandeja no se cae por uno.
    /// </summary>
    internal async Task<Dictionary<int, string>> ExtractosAsync(IReadOnlyCollection<int> ids, int largo, CancellationToken ct)
    {
        var extractos = new Dictionary<int, string>();
        if (ids.Count == 0) return extractos;
        await using var cn = await fabrica.AbrirAsync(ct);
        foreach (var d in await repo.DescripcionesAsync(cn, ids, ct))
        {
            try
            {
                using var clave = await cifrado.AbrirClaveDatosAsync(d.DekCifrada, d.LlaveCifradoId, ct);
                var texto = cifrado.DescifrarTexto(clave, d.DescripcionCifrada, CampoCifrado.ReactivoDescripcion).Trim();
                extractos[d.ReactivoId] = texto.Length <= largo ? texto : texto[..largo].TrimEnd() + "…";
            }
            catch (Exception ex) when (ex is ContenidoAlteradoException or LlaveNoDisponibleException)
            {
                log.LogError(ex, "Reactivo {ReactivoId} sin extracto: no se pudo descifrar", d.ReactivoId);
            }
        }
        return extractos;
    }

    public async Task<Pagina<ReactivoResumen>> ListarAsync(FiltroReactivos filtro, CancellationToken ct)
    {
        ExigirElaboradorOAdmin();
        var pagina = Math.Max(1, filtro.Pagina ?? 1);
        var tamano = Math.Clamp(filtro.Tamano ?? 20, 1, 100);
        int? creador = usuario.TieneRol(Roles.Admin) ? null : usuario.Id;

        await using var cn = await fabrica.AbrirAsync(ct);

        if (string.IsNullOrWhiteSpace(filtro.Texto))
        {
            var (filas, total) = await repo.ListarAsync(cn, filtro, creador, (pagina - 1) * tamano, tamano, ct);
            return new Pagina<ReactivoResumen> { Items = filas, Total = total, NumeroPagina = pagina, Tamano = tamano };
        }

        // RF-08: la base de datos no puede buscar en contenido cifrado. Se filtra por metadatos, se toman los
        // primeros candidatos y la aplicación busca el texto sobre el contenido que el usuario puede descifrar.
        var (candidatos, totalCandidatos) = await repo.ListarAsync(cn, filtro, creador, 0, MaxCandidatosBusquedaTexto, ct);
        var descripciones = (await repo.DescripcionesAsync(cn, candidatos.Select(c => c.ReactivoId), ct))
            .ToDictionary(d => d.ReactivoId);

        var coincidencias = new List<ReactivoResumen>();
        foreach (var c in candidatos)
        {
            if (!descripciones.TryGetValue(c.ReactivoId, out var d)) continue;
            try
            {
                using var clave = await cifrado.AbrirClaveDatosAsync(d.DekCifrada, d.LlaveCifradoId, ct);
                var texto = cifrado.DescifrarTexto(clave, d.DescripcionCifrada, CampoCifrado.ReactivoDescripcion);
                if (CultureInfo.InvariantCulture.CompareInfo.IndexOf(texto, filtro.Texto.Trim(),
                        CompareOptions.IgnoreCase | CompareOptions.IgnoreNonSpace) >= 0)
                    coincidencias.Add(c);
            }
            catch (ContenidoAlteradoException ex)
            {
                log.LogError(ex, "Reactivo {ReactivoId} con contenido alterado omitido de la búsqueda", c.ReactivoId);
            }
        }

        return new Pagina<ReactivoResumen>
        {
            Items = coincidencias.Skip((pagina - 1) * tamano).Take(tamano).ToList(),
            Total = coincidencias.Count,
            NumeroPagina = pagina,
            Tamano = tamano,
            Truncado = totalCandidatos > MaxCandidatosBusquedaTexto,
        };
    }

    public async Task<List<(int Id, string Nombre)>> AreasAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return await repo.AreasAsync(cn, ct);
    }

    // ---------- Catálogos académicos (script 019) ----------

    public async Task<List<GradoEscolar>> GradosAsync(CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return await repo.GradosAsync(cn, ct);
    }

    public async Task<List<ElementoPlan>> ContenidosAsync(int gradoId, int areaId, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return await repo.ContenidosAsync(cn, gradoId, areaId, ct);
    }

    public async Task<List<ElementoPlan>> PdasAsync(int contenidoId, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        return await repo.PdasAsync(cn, contenidoId, ct);
    }

    /// <summary>
    /// Clave que sigue a la del reactivo más reciente del banco (EJ-012 → EJ-013), para precargarla en el alta.
    /// Se revisa todo el banco, no solo lo del usuario, porque la clave es única (RN-01). Es solo una sugerencia:
    /// null si no hay una clave con secuencia; si la sugerida ya existe se avanza hasta una libre.
    /// </summary>
    public async Task<string?> SiguienteClaveAsync(CancellationToken ct)
    {
        ExigirElaboradorOAdmin();
        await using var cn = await fabrica.AbrirAsync(ct);

        foreach (var reciente in await repo.ClavesRecientesAsync(cn, 50, ct))
        {
            var candidata = SugerenciaClave.Siguiente(reciente);
            if (candidata is null) continue;                       // esta clave no tiene forma de secuencia: probar con la anterior

            for (var intentos = 0; intentos < 1000 && candidata is not null; intentos++)
            {
                if (!await repo.ClaveExisteAsync(cn, candidata, ct)) return candidata;
                candidata = SugerenciaClave.Siguiente(candidata);
            }
            return null;
        }
        return null;
    }

    /// <summary>Si la clave aún no la usa ningún reactivo del banco (RN-01). Solo para avisar al capturar; el guardado vuelve a validarla.</summary>
    public async Task<bool> ClaveDisponibleAsync(string clave, CancellationToken ct)
    {
        ExigirElaboradorOAdmin();
        await using var cn = await fabrica.AbrirAsync(ct);
        return !await repo.ClaveExisteAsync(cn, clave.Trim(), ct);
    }

    // ---------- Alta (CU-01) ----------

    public async Task<ReactivoDetalle> CrearAsync(ReactivoEntrada e, CancellationToken ct)
    {
        ExigirElaboradorOAdmin();
        var errores = ValidadorReactivo.Validar(e);
        if (errores.Count > 0) throw new ValidacionException(errores);

        // Todo el cifrado ocurre antes de abrir la transacción (las llamadas al almacén de llaves son lentas).
        using var clave = await cifrado.NuevaClaveDatosAsync(ct);
        var descripcion = await cifrado.ProtegerTextoAsync(clave, e.Descripcion, CampoCifrado.ReactivoDescripcion, ct);
        var argumentacion = await cifrado.ProtegerTextoAsync(clave, e.Argumentacion, CampoCifrado.ReactivoArgumentacion, ct);
        ContenidoProtegido? imagen = e.Imagen is { Length: > 0 } img
            ? await cifrado.ProtegerAsync(clave, img, CampoCifrado.ReactivoImagen, ct) : null;

        var respuestas = new List<RespuestaFila>();
        for (var i = 0; i < e.Respuestas.Count; i++)
            respuestas.Add(await NuevaRespuestaAsync(e.Respuestas[i], (byte)(i + 1), ct));

        await using var cn = await fabrica.AbrirAsync(ct);
        if (!await repo.AreaActivaAsync(cn, e.AreaId, ct))
            throw new ValidacionException("areaId", "La disciplina no existe o está inactiva.");
        await ExigirDificultadValidaAsync(cn, e.GradoDificultadPropuestoId, ct);
        await ExigirClasificacionValidaAsync(cn, e, ct);

        // Variante (linaje): solo de un reactivo que el usuario puede ver; el capturista, de los suyos.
        if (e.ReactivoOrigenId is { } origenId)
        {
            var origen = await repo.ObtenerAsync(cn, origenId, ct)
                ?? throw new ValidacionException("reactivoOrigenId", "El reactivo de origen no existe.");
            if (!await PuedeVerAsync(cn, origen, ct))
                throw new ProhibidoException("Solo puede crear variantes de los reactivos que usted puede consultar.");
        }

        // Versión 1 del linaje: la copia completa de lo que se da de alta, cifrada con la llave del reactivo.
        var nombres = await repo.NombresAsync(cn, e.AreaId, e.GradoId, e.ContenidoId, e.PdaId, e.GradoDificultadPropuestoId, ct);
        var (version, versionHmac) = await VersionesReactivo.ProtegerAsync(cifrado, clave, VersionesReactivo.Desde(e, nombres), ct);

        int id;
        await using (var tx = (SqlTransaction)await cn.BeginTransactionAsync(ct))
        {
            id = await repo.InsertarAsync(cn, tx, e.Clave.Trim(), e.AreaId, usuario.Id,
                new Clasificacion(e.GradoId, e.ContenidoId, e.PdaId),
                descripcion.Cifrado, descripcion.Hmac, argumentacion.Cifrado, argumentacion.Hmac, e.GradoDificultadPropuestoId,
                imagen?.Cifrado, imagen is null ? null : ImagenValidador.TipoMime(e.Imagen!), imagen?.Hmac,
                clave.DekCifrada, clave.LlaveCifradoId, e.ReactivoOrigenId, ct);
            foreach (var r in respuestas)
            {
                r.ReactivoId = id;
                await repo.InsertarRespuestaAsync(cn, tx, r, ct);
            }
            await repo.InsertarVersionAsync(cn, tx, id, e.ReactivoOrigenId is null ? VersionesReactivo.Alta : VersionesReactivo.Variante,
                null, version, versionHmac, usuario.Id, ct);
            await tx.CommitAsync(ct);
        }
        return await ObtenerAsync(id, ct);
    }

    // ---------- Edición (RF-09, RN-12) ----------

    public async Task<ReactivoDetalle> ActualizarAsync(int id, ReactivoEntrada e, CancellationToken ct)
    {
        ExigirElaboradorOAdmin();
        await GuardarEdicionAsync(id, e, VersionesReactivo.Edicion, async (cn, fila) =>
        {
            var esAdmin = usuario.TieneRol(Roles.Admin);
            if (!esAdmin && fila.CreadoPorUsuarioId != usuario.Id)
                throw new ProhibidoException("Solo puede modificar los reactivos que usted elaboró.");
            // Registrado: ADMIN y su elaborador. Revisado, Validado o No validado sin uso: solo ADMIN (vuelve a Registrado
            // y debe revisarse otra vez, RN-12). En jueceo lo editan los jueces; Piloteado e Inactivo son solo consulta.
            if (!(fila.EstatusReactivoId == Registrado
                  || (esAdmin && fila.EstatusReactivoId is Revisado or Validado or NoValidado)))
                throw new ConflictoException("El estatus actual del reactivo no permite editarlo.");
            if (await cn.ExecuteScalarAsync<bool>(new CommandDefinition(
                    @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.RevisionPar
                                                    WHERE ReactivoId = @id AND EstatusRevisionParId = 1)
                                      THEN 1 ELSE 0 END AS bit)", new { id }, cancellationToken: ct)))
                throw new ConflictoException("El reactivo está en revisión par: espere a que el revisor concluya.");
        }, null, ct);
        return await ObtenerAsync(id, ct);
    }

    /// <summary>
    /// El juez edita todo el reactivo (enunciado, argumentación, imagen, clasificación y respuestas) mientras está En
    /// jueceo; la clave no cambia. El llamador ya verificó que la asignación es suya y está pendiente, y pasa en
    /// <paramref name="dentroDeTransaccion"/> lo que debe guardarse junto (marcar la asignación en proceso).
    /// </summary>
    internal async Task EditarComoJuezAsync(int id, ReactivoEntrada e,
        Func<SqlConnection, SqlTransaction, Task> dentroDeTransaccion, CancellationToken ct)
    {
        await GuardarEdicionAsync(id, e, VersionesReactivo.Juez, (_, fila) =>
        {
            if (fila.EstatusReactivoId != EnJueceo)
                throw new ConflictoException("El instrumento ya no está en jueceo y no puede editarse.");
            e.Clave = fila.Clave;
            return Task.CompletedTask;
        }, dentroDeTransaccion, ct);
    }

    /// <summary>Validación, cifrado y guardado de una edición completa, con su versión en el linaje.</summary>
    private async Task GuardarEdicionAsync(int id, ReactivoEntrada e, string motivo,
        Func<SqlConnection, ReactivoFila, Task> autorizar,
        Func<SqlConnection, SqlTransaction, Task>? dentroDeTransaccion, CancellationToken ct)
    {
        await using var cn = await fabrica.AbrirAsync(ct);
        var fila = await repo.ObtenerAsync(cn, id, ct) ?? throw new NoEncontradoException("El reactivo no existe.");
        await autorizar(cn, fila);

        var errores = ValidadorReactivo.Validar(e);
        byte[]? rowVer = null;
        if (string.IsNullOrWhiteSpace(e.RowVer)) errores["rowVer"] = ["La versión leída del reactivo es obligatoria."];
        else
        {
            try { rowVer = Convert.FromBase64String(e.RowVer); }
            catch (FormatException) { errores["rowVer"] = ["La versión no es válida."]; }
        }
        if (errores.Count > 0) throw new ValidacionException(errores);

        if (!await repo.AreaActivaAsync(cn, e.AreaId, ct))
            throw new ValidacionException("areaId", "La disciplina no existe o está inactiva.");
        await ExigirDificultadValidaAsync(cn, e.GradoDificultadPropuestoId, ct);
        await ExigirClasificacionValidaAsync(cn, e, ct);

        var existentes = await repo.RespuestasAsync(cn, id, ct);
        using var clave = await cifrado.AbrirClaveDatosAsync(fila.DekCifrada, fila.LlaveCifradoId, ct);

        // Solo se vuelve a cifrar lo que cambió (el HMAC detecta el cambio sin descifrar): evita ruido en la bitácora.
        var bytesDescripcion = Encoding.UTF8.GetBytes(e.Descripcion);
        var descripcionHmac = await cifrado.CalcularHmacAsync(bytesDescripcion, CampoCifrado.ReactivoDescripcion, ct);
        var descripcionCifrada = Iguales(descripcionHmac, fila.DescripcionHmac)
            ? fila.DescripcionCifrada : cifrado.Cifrar(clave, bytesDescripcion, CampoCifrado.ReactivoDescripcion);

        var bytesArgumentacion = Encoding.UTF8.GetBytes(e.Argumentacion);
        var argumentacionHmac = await cifrado.CalcularHmacAsync(bytesArgumentacion, CampoCifrado.ReactivoArgumentacion, ct);
        var argumentacionCifrada = Iguales(argumentacionHmac, fila.ArgumentacionHmac) && fila.ArgumentacionCifrada is not null
            ? fila.ArgumentacionCifrada : cifrado.Cifrar(clave, bytesArgumentacion, CampoCifrado.ReactivoArgumentacion);

        byte[]? imagenCifrada = null, imagenHmac = null; string? mime = null;
        if (e.Imagen is { Length: > 0 } img)
        {
            mime = ImagenValidador.TipoMime(img);
            imagenHmac = await cifrado.CalcularHmacAsync(img, CampoCifrado.ReactivoImagen, ct);
            imagenCifrada = Iguales(imagenHmac, fila.ImagenHmac) && fila.ImagenCifrada is not null
                ? fila.ImagenCifrada : cifrado.Cifrar(clave, img, CampoCifrado.ReactivoImagen);
        }

        var inserciones = new List<RespuestaFila>();
        var actualizaciones = new List<RespuestaFila>();
        for (var i = 0; i < e.Respuestas.Count; i++)
        {
            var orden = (byte)(i + 1);
            var existente = existentes.FirstOrDefault(x => x.Orden == orden);
            if (existente is null)
                inserciones.Add(await NuevaRespuestaAsync(e.Respuestas[i], orden, ct, id));
            else if (await ActualizarRespuestaAsync(existente, e.Respuestas[i], ct) is { } cambiada)
                actualizaciones.Add(cambiada);
        }

        // Linaje: la versión nueva se compara con la última guardada. Un reactivo anterior al linaje guarda
        // primero su estado actual como versión INICIAL, para que la edición tenga contra qué compararse.
        var ultima = await repo.UltimaVersionAsync(cn, id, ct);
        ContenidoVersion previo;
        (byte[] Cifrado, byte[] Hmac)? inicial = null;
        if (ultima is null)
        {
            previo = await ContenidoActualAsync(cn, fila, existentes, null, ct);
            inicial = await VersionesReactivo.ProtegerAsync(cifrado, clave, previo, ct);
        }
        else previo = VersionesReactivo.Leer(cifrado, clave, ultima.ContenidoCifrado);
        var nuevo = VersionesReactivo.Desde(e,
            await repo.NombresAsync(cn, e.AreaId, e.GradoId, e.ContenidoId, e.PdaId, e.GradoDificultadPropuestoId, ct));
        var (version, versionHmac) = await VersionesReactivo.ProtegerAsync(cifrado, clave, nuevo, ct);
        var cambioContenido = !Iguales(versionHmac, inicial?.Hmac ?? ultima!.ContenidoHmac);

        await using (var tx = (SqlTransaction)await cn.BeginTransactionAsync(ct))
        {
            // Primero el reactivo (verifica RowVer); las respuestas pueden modificar la fila del reactivo vía trigger.
            var filas = await repo.ActualizarAsync(cn, tx, id, rowVer!, e.Clave.Trim(), e.AreaId,
                new Clasificacion(e.GradoId, e.ContenidoId, e.PdaId),
                descripcionCifrada, descripcionHmac, argumentacionCifrada, argumentacionHmac, e.GradoDificultadPropuestoId,
                imagenCifrada, mime, imagenHmac, ct);
            if (filas == 0)
                throw new ConflictoException("El reactivo fue modificado por otro usuario. Recargue e intente de nuevo.");

            foreach (var r in actualizaciones) await repo.ActualizarRespuestaAsync(cn, tx, r, ct);
            await repo.EliminarRespuestasDesdeAsync(cn, tx, id, e.Respuestas.Count, ct);
            foreach (var r in inserciones) await repo.InsertarRespuestaAsync(cn, tx, r, ct);

            if (inicial is { } ini)
                await repo.InsertarVersionAsync(cn, tx, id, VersionesReactivo.Inicial, null, ini.Cifrado, ini.Hmac, fila.CreadoPorUsuarioId, ct);
            if (cambioContenido)
                await repo.InsertarVersionAsync(cn, tx, id, motivo, VersionesReactivo.Resumen(previo, nuevo),
                    version, versionHmac, usuario.Id, ct);
            if (dentroDeTransaccion is not null) await dentroDeTransaccion(cn, tx);
            await tx.CommitAsync(ct);
        }
    }

    /// <summary>Contenido actual en claro, como versión del linaje (para guardar la versión INICIAL).</summary>
    private async Task<ContenidoVersion> ContenidoActualAsync(SqlConnection cn, ReactivoFila fila, List<RespuestaFila> respuestas,
        SqlTransaction? tx, CancellationToken ct)
    {
        var detalle = await ConstruirDetalleAsync(fila, respuestas, ct);
        var nombres = await repo.NombresAsync(cn, fila.AreaId, fila.GradoId, fila.ContenidoId, fila.PdaId, fila.GradoDificultadPropuestoId, ct, tx);
        return VersionesReactivo.Desde(detalle, nombres);
    }

    // ---------- Edición por el juez (RF-12) ----------

    /// <summary>
    /// El juez modifica la descripción y/o la imagen del reactivo asignado, dentro de la transacción del llamador.
    /// Los parámetros nulos conservan el valor actual. La autorización (asignación vigente) la verifica el llamador.
    /// </summary>
    internal async Task ModificarContenidoComoJuezAsync(SqlConnection cn, SqlTransaction tx, int reactivoId,
        string? descripcion, byte[]? imagen, bool quitarImagen, byte[] rowVer, CancellationToken ct)
    {
        var fila = await repo.ObtenerAsync(cn, reactivoId, ct, tx) ?? throw new NoEncontradoException("El reactivo no existe.");
        using var clave = await cifrado.AbrirClaveDatosAsync(fila.DekCifrada, fila.LlaveCifradoId, ct);

        var descCifrada = fila.DescripcionCifrada;
        var descHmac = fila.DescripcionHmac;
        if (descripcion is not null)
        {
            var bytes = Encoding.UTF8.GetBytes(descripcion);
            descHmac = await cifrado.CalcularHmacAsync(bytes, CampoCifrado.ReactivoDescripcion, ct);
            if (!Iguales(descHmac, fila.DescripcionHmac))
                descCifrada = cifrado.Cifrar(clave, bytes, CampoCifrado.ReactivoDescripcion);
            else descHmac = fila.DescripcionHmac;
        }

        var imgCifrada = fila.ImagenCifrada; var imgHmac = fila.ImagenHmac; var mime = fila.ImagenTipoMime;
        if (imagen is { Length: > 0 })
        {
            mime = ImagenValidador.TipoMime(imagen);
            imgHmac = await cifrado.CalcularHmacAsync(imagen, CampoCifrado.ReactivoImagen, ct);
            if (!Iguales(imgHmac, fila.ImagenHmac) || fila.ImagenCifrada is null)
                imgCifrada = cifrado.Cifrar(clave, imagen, CampoCifrado.ReactivoImagen);
        }
        else if (quitarImagen)
        {
            imgCifrada = null; imgHmac = null; mime = null;
        }

        // El juez no toca la argumentación, la dificultad propuesta ni la clasificación: se reenvían tal cual.
        var filas = await repo.ActualizarAsync(cn, tx, reactivoId, rowVer, fila.Clave, fila.AreaId,
            new Clasificacion(fila.GradoId, fila.ContenidoId, fila.PdaId),
            descCifrada, descHmac, fila.ArgumentacionCifrada, fila.ArgumentacionHmac, fila.GradoDificultadPropuestoId,
            imgCifrada, mime, imgHmac, ct);
        if (filas == 0)
            throw new ConflictoException("El reactivo fue modificado por otro usuario. Recargue e intente de nuevo.");

        // Linaje: versión JUEZ con el enunciado y la imagen nuevos; el resto se copia de la última versión.
        var ultima = await repo.UltimaVersionAsync(cn, reactivoId, ct, tx);
        ContenidoVersion previo;
        if (ultima is null)
        {
            // Reactivo anterior al linaje: su estado previo al cambio del juez queda como versión INICIAL.
            previo = await ContenidoActualAsync(cn, fila, await repo.RespuestasAsync(cn, reactivoId, ct, tx), tx, ct);
            var (ini, iniHmac) = await VersionesReactivo.ProtegerAsync(cifrado, clave, previo, ct);
            await repo.InsertarVersionAsync(cn, tx, reactivoId, VersionesReactivo.Inicial, null, ini, iniHmac, fila.CreadoPorUsuarioId, ct);
        }
        else previo = VersionesReactivo.Leer(cifrado, clave, ultima.ContenidoCifrado);

        var nuevo = previo with
        {
            Descripcion = descripcion ?? previo.Descripcion,
            Imagen = imagen is { Length: > 0 } ? new ImagenSalida { TipoMime = mime ?? "", Contenido = imagen }
                : quitarImagen ? null : previo.Imagen,
        };
        if (VersionesReactivo.Resumen(previo, nuevo) is { } resumen)
        {
            var (version, versionHmac) = await VersionesReactivo.ProtegerAsync(cifrado, clave, nuevo, ct);
            await repo.InsertarVersionAsync(cn, tx, reactivoId, VersionesReactivo.Juez, resumen, version, versionHmac, usuario.Id, ct);
        }
    }

    // ---------- Baja lógica (RN-13) ----------

    public async Task InactivarAsync(int id, CancellationToken ct)
    {
        ExigirElaboradorOAdmin();
        await using var cn = await fabrica.AbrirAsync(ct);
        await cn.ExecuteAsync(new CommandDefinition("dbo.usp_InactivarReactivo",
            new { ReactivoId = id, UsuarioId = usuario.Id }, commandType: System.Data.CommandType.StoredProcedure, cancellationToken: ct));
    }

    // ---------- Apoyo ----------

    private void ExigirElaboradorOAdmin()
    {
        if (!usuario.TieneRol(Roles.Admin) && !Roles.EsElaborador(usuario))
            throw new ProhibidoException("Su rol no permite esta operación.");
    }

    /// <summary>La dificultad propuesta es opcional; si viene, debe estar vigente en el catálogo (la FK daría un error sin mensaje).</summary>
    private async Task ExigirDificultadValidaAsync(SqlConnection cn, byte? gradoId, CancellationToken ct)
    {
        if (gradoId is { } g && !await repo.DificultadExisteAsync(cn, g, ct))
            throw new ValidacionException("gradoDificultadPropuestoId", "El grado de dificultad no existe o ya no está vigente.");
    }

    /// <summary>
    /// La FK sola no basta: aceptaría un contenido de otro grado o de otra disciplina, y un PDA de otro
    /// contenido. Esta comprobación cierra esas combinaciones incoherentes con un mensaje por campo.
    /// </summary>
    private async Task ExigirClasificacionValidaAsync(SqlConnection cn, ReactivoEntrada e, CancellationToken ct)
    {
        var campo = await repo.ValidarClasificacionAsync(cn, e.GradoId, e.AreaId, e.ContenidoId, e.PdaId, ct);
        if (campo is null) return;
        throw new ValidacionException(campo, campo switch
        {
            "gradoId" => "El grado no existe o está inactivo.",
            "contenidoId" => "El contenido no existe, o no corresponde al grado y la disciplina elegidos.",
            _ => "El PDA no existe o no corresponde al contenido elegido.",
        });
    }

    /// <summary>
    /// Autorización por pertenencia (matriz de permisos 4.3): quién descifra qué. El elaborador ve los suyos; el revisor
    /// par, los que le asignaron para revisar; el Diseñador, los Revisados y Validados y los de sus evaluaciones.
    /// </summary>
    private async Task<bool> PuedeVerAsync(SqlConnection cn, ReactivoFila f, CancellationToken ct)
    {
        if (usuario.TieneRol(Roles.Admin)) return true;
        if (Roles.EsElaborador(usuario) && f.CreadoPorUsuarioId == usuario.Id) return true;
        if (Roles.EsRevisorPar(usuario) && await cn.ExecuteScalarAsync<bool>(new CommandDefinition(
                @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.RevisionPar
                                                WHERE ReactivoId = @r AND RevisorUsuarioId = @u AND EstatusRevisionParId <> 4)
                                  THEN 1 ELSE 0 END AS bit)", new { r = f.ReactivoId, u = usuario.Id }, cancellationToken: ct)))
            return true;
        // Con varios roles (script 029) basta con que alguno de ellos dé acceso.
        if (usuario.TieneRol(Roles.Juez) && await repo.JuezTieneAsignacionAsync(cn, f.ReactivoId, usuario.Id, ct)) return true;
        return usuario.TieneRol(Roles.Diseñador)
            && (f.EstatusReactivoId is Validado or Revisado || await cn.ExecuteScalarAsync<bool>(new CommandDefinition(
                @"SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.ExamenReactivo er JOIN dbo.Examen e ON e.ExamenId = er.ExamenId
                                                WHERE er.ReactivoId = @r AND e.EstatusExamenId <> 4)
                                  THEN 1 ELSE 0 END AS bit)", new { r = f.ReactivoId }, cancellationToken: ct)));
    }

    private async Task<RespuestaFila> NuevaRespuestaAsync(RespuestaEntrada r, byte orden, CancellationToken ct, int reactivoId = 0)
    {
        using var clave = await cifrado.NuevaClaveDatosAsync(ct);
        var fila = new RespuestaFila
        {
            ReactivoId = reactivoId, Orden = orden, EsCorrecta = r.EsCorrecta,
            DekCifrada = clave.DekCifrada, LlaveCifradoId = clave.LlaveCifradoId,
        };
        if (Texto(r) is { } texto)
        {
            var p = await cifrado.ProtegerTextoAsync(clave, texto, CampoCifrado.RespuestaTexto, ct);
            fila.TextoCifrado = p.Cifrado; fila.TextoHmac = p.Hmac;
        }
        if (r.Imagen is { Length: > 0 } img)
        {
            var p = await cifrado.ProtegerAsync(clave, img, CampoCifrado.RespuestaImagen, ct);
            fila.ImagenCifrada = p.Cifrado; fila.ImagenHmac = p.Hmac; fila.ImagenTipoMime = ImagenValidador.TipoMime(img);
        }
        return fila;
    }

    /// <returns>La fila actualizada, o null si la respuesta no cambió.</returns>
    private async Task<RespuestaFila?> ActualizarRespuestaAsync(RespuestaFila actual, RespuestaEntrada nueva, CancellationToken ct)
    {
        var texto = Texto(nueva);
        var textoHmac = texto is null ? null : await cifrado.CalcularHmacAsync(Encoding.UTF8.GetBytes(texto), CampoCifrado.RespuestaTexto, ct);
        var imagenHmac = nueva.Imagen is { Length: > 0 } i ? await cifrado.CalcularHmacAsync(i, CampoCifrado.RespuestaImagen, ct) : null;

        var textoCambio = !Iguales(textoHmac, actual.TextoHmac);
        var imagenCambio = !Iguales(imagenHmac, actual.ImagenHmac);
        if (!textoCambio && !imagenCambio && nueva.EsCorrecta == actual.EsCorrecta) return null;

        var fila = new RespuestaFila
        {
            RespuestaId = actual.RespuestaId, ReactivoId = actual.ReactivoId, Orden = actual.Orden,
            DekCifrada = actual.DekCifrada, LlaveCifradoId = actual.LlaveCifradoId, EsCorrecta = nueva.EsCorrecta,
            TextoCifrado = actual.TextoCifrado, TextoHmac = actual.TextoHmac,
            ImagenCifrada = actual.ImagenCifrada, ImagenHmac = actual.ImagenHmac, ImagenTipoMime = actual.ImagenTipoMime,
        };

        if (textoCambio || imagenCambio)
        {
            using var clave = await cifrado.AbrirClaveDatosAsync(actual.DekCifrada, actual.LlaveCifradoId, ct);
            if (textoCambio)
            {
                fila.TextoHmac = textoHmac;
                fila.TextoCifrado = texto is null ? null : cifrado.Cifrar(clave, Encoding.UTF8.GetBytes(texto), CampoCifrado.RespuestaTexto);
            }
            if (imagenCambio)
            {
                fila.ImagenHmac = imagenHmac;
                fila.ImagenCifrada = nueva.Imagen is { Length: > 0 } img ? cifrado.Cifrar(clave, img, CampoCifrado.RespuestaImagen) : null;
                fila.ImagenTipoMime = nueva.Imagen is { Length: > 0 } img2 ? ImagenValidador.TipoMime(img2) : null;
            }
        }
        return fila;
    }

    private async Task<ReactivoDetalle> ConstruirDetalleAsync(ReactivoFila f, List<RespuestaFila> respuestas, CancellationToken ct)
    {
        var detalle = new ReactivoDetalle
        {
            ReactivoId = f.ReactivoId, Clave = f.Clave, AreaId = f.AreaId, Area = f.Area, EstatusId = f.EstatusReactivoId,
            CicloActual = f.CicloActual, VecesUtilizado = f.VecesUtilizado,
            // Revisor par y juez no deben saber quién elaboró el reactivo: solo el ADMIN y el autor reciben el dato.
            CreadoPorUsuarioId = usuario.TieneRol(Roles.Admin) || f.CreadoPorUsuarioId == usuario.Id ? f.CreadoPorUsuarioId : 0,
            GradoDificultadPropuestoId = f.GradoDificultadPropuestoId,
            CampoFormativo = f.CampoFormativo,
            GradoId = f.GradoId, Grado = f.Grado,
            ContenidoId = f.ContenidoId, Contenido = f.Contenido,
            PdaId = f.PdaId, Pda = f.Pda, PdaDescriptor = f.PdaDescriptor,
            RowVer = Convert.ToBase64String(f.RowVer),
        };

        using (var clave = await cifrado.AbrirClaveDatosAsync(f.DekCifrada, f.LlaveCifradoId, ct))
        {
            detalle.Descripcion = cifrado.DescifrarTexto(clave, f.DescripcionCifrada, CampoCifrado.ReactivoDescripcion);
            // Nula en los reactivos capturados antes de que existiera el campo (script 017).
            if (f.ArgumentacionCifrada is not null)
                detalle.Argumentacion = cifrado.DescifrarTexto(clave, f.ArgumentacionCifrada, CampoCifrado.ReactivoArgumentacion);
            if (f.ImagenCifrada is not null)
                detalle.Imagen = new ImagenSalida
                {
                    TipoMime = f.ImagenTipoMime ?? "application/octet-stream",
                    Contenido = cifrado.Descifrar(clave, f.ImagenCifrada, CampoCifrado.ReactivoImagen),
                };
        }

        foreach (var r in respuestas)
        {
            using var clave = await cifrado.AbrirClaveDatosAsync(r.DekCifrada, r.LlaveCifradoId, ct);
            detalle.Respuestas.Add(new RespuestaSalida
            {
                Orden = r.Orden, EsCorrecta = r.EsCorrecta,
                Texto = r.TextoCifrado is null ? null : cifrado.DescifrarTexto(clave, r.TextoCifrado, CampoCifrado.RespuestaTexto),
                Imagen = r.ImagenCifrada is null ? null : new ImagenSalida
                {
                    TipoMime = r.ImagenTipoMime ?? "application/octet-stream",
                    Contenido = cifrado.Descifrar(clave, r.ImagenCifrada, CampoCifrado.RespuestaImagen),
                },
            });
        }
        return detalle;
    }

    private static string? Texto(RespuestaEntrada r) => string.IsNullOrWhiteSpace(r.Texto) ? null : r.Texto;

    private static bool Iguales(byte[]? a, byte[]? b) =>
        a is null ? b is null : b is not null && a.AsSpan().SequenceEqual(b);
}
