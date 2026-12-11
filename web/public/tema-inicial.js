// El sistema usa solo el tema claro: se fija antes de pintar para que no haya destello oscuro
// (con preferencia oscura del sistema operativo) y se borra la elección guardada por versiones anteriores.
// Es un archivo aparte (no un script en línea) para que la CSP pueda prohibir los scripts en línea.
document.documentElement.setAttribute('data-tema', 'claro')
try {
  localStorage.removeItem('sbr.tema')
} catch {}
