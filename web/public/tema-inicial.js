// Aplica el tema guardado antes de pintar, para que no haya un destello del tema equivocado.
// "sistema" (o nada guardado) no pone atributo: manda la preferencia del sistema operativo.
// Es un archivo aparte (no un script en línea) para que la CSP pueda prohibir los scripts en línea.
try {
  var t = localStorage.getItem('sbr.tema')
  if (t === 'claro' || t === 'oscuro') document.documentElement.setAttribute('data-tema', t)
} catch {}
