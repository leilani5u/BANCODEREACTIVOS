# Cambios solicitados (22–23 oct 2026)

Resumen para revisión y para pasar al repositorio. Las rutas son relativas a la raíz del proyecto.

## 1. Base de datos
- **Rol `DISEÑADOR`** (antes `DISENADOR`) en todos los scripts de `database/` (001, 002, 003, 004, 005, 007, 008, 009, 011): clave del rol, funciones, triggers, procedimientos y mensajes.
  - Bases ya creadas necesitan una migración (los scripts de datos iniciales solo insertan si la tabla está vacía):
    ```sql
    UPDATE dbo.Rol SET Clave = 'DISEÑADOR', Nombre = N'Diseñador de instrumentos de evaluacion' WHERE Clave = 'DISENADOR';
    ```
  - Los `.sql` ahora contienen `ñ`: guardarlos en UTF-8 con BOM o ejecutarlos con `sqlcmd -f 65001`.
- **Parámetro `EXAMEN_CANCELAR_APLICADO`** con valor por omisión `0` (CU-06: no se cancelan evaluaciones aplicadas): `database/003_indices_catalogos.sql`, `database/006_pruebas_criterios_aceptacion.sql`, `tests/BancoReactivos.Api.Tests/ExamenTests.cs`. En bases existentes: `UPDATE dbo.Parametro SET Valor = N'0' WHERE Clave = 'EXAMEN_CANCELAR_APLICADO';`

## 2. API (C#)
- Renombre `Disenador` → `Diseñador` en identificadores y valor del rol (`Seguridad/Usuario.cs`, servicios, `DatosDesarrollo.cs`) y en las pruebas (`tests/`).
- **Guía por rol activable con un valor:** `Infraestructura/InterfazOptions.cs`; `Program.cs` (opciones y `GET /api/configuracion`, anónimo); `appsettings.json` → `"Interfaz": { "GuiaActiva": true }`.
- **Enviar a jueces sin pares repetidos:** `Evaluacion/EvaluacionServicio.cs` (`VigentesAsync`), `Evaluacion/Modelos.cs` (`AsignacionVigente`), `Evaluacion/EvaluacionEndpoints.cs` (`GET /api/asignaciones/vigentes`, solo ADMIN).

## 3. Front (web/)
- **Guía paso a paso por rol:** `src/guia/pasos.ts` (textos), `src/guia/Guia.tsx`, `src/Diseno.tsx`, estilos al final de `src/index.css`. Se apaga con `Interfaz:GuiaActiva`.
- **Enviar a jueces:** `src/pages/asignaciones/Enviar.tsx` desactiva a los jueces que ya tienen los reactivos elegidos, avisa los parciales y envía a cada juez solo lo que le falta.
- **Marca:** logo nuevo en `public/logo-banco-reactivos.png` y `public/img/logo-banco-reactivos.png`; panel de `src/sbr/paginas/Login.tsx` y franja de `src/sbr/paginas/Inicio.tsx` en `#004a8a`; título del sitio «Sistema de Banco de Reactivos» y pie «SEG · Dirección de Ingeniería de Software» (`src/Marco.tsx`, `index.html`); icono de pestaña.
- **Color de botones y acentos:** `#24008A` → `#004a8a` (hover `#0a5fa5`) en `src/index.css`, `src/sbr/estilos/*.css` y `src/sbr/paginas/*.tsx`.
- **Menú del icono de usuario:** `src/sbr/MenuCuenta.tsx` (nombre y rol, tema, cambiar contraseña, cerrar sesión), usado en `src/sbr/MarcoSbr.tsx`.
- **Tema oscuro de las pantallas nuevas:** colores fijos pasados a variables `--sbr-*`; paletas clara y oscura al final de `src/sbr/estilos/sbr.css`; afecta `src/sbr/estilos/*.css`, `src/sbr/paginas/*.tsx` y `src/sbr/formato.ts`. El panel con logo conserva `#004a8a` fijo.

## 4. Documentación
- `docs/diccionario-de-datos.md` (versión 2.0, reemplaza al diccionario v1.1).
- `docs/verificacion-requerimientos.html` (lista de puntos de los documentos con su estado).
- `README.md` y `docs/*.md`: `DISENADOR` → `DISEÑADOR`, usuario de prueba `diseñador`.

## Pendiente / a validar
- Las pruebas de integración y los scripts `006`, `008` y `009` no se ejecutaron (requieren SQL Server).
- La base `BancoReactivos_Test` contiene reactivos cifrados con llaves que ya no existen (de las pruebas de rotación): no se pueden abrir. Para trabajar usar `.\scripts\iniciar-api.ps1 -Trabajo`.
- Las pantallas con tema oscuro y los cambios de color no se vieron en el navegador.

## 5. Diseño ajustado a los Lineamientos Gráficos SEG 2024 (27 oct 2026)
Pantallas del diseño nuevo (`web/src/sbr/`), según el canvas «Sistema de Banco de Reactivos».
- **Barra del sistema:** ícono de 50 × 50 px en contenedor de 90 × 80 px (`src/sbr/IconoSistema.tsx`) y nombre «Banco de Reactivos» a la izquierda del menú (`src/sbr/MarcoSbr.tsx`, `src/sbr/estilos/sbr.css`). El header vuelve a «Información Educativa de Guanajuato».
- **Menú del Administrador:** 6 opciones de máximo 2 palabras; «Usuarios y roles» y «Catálogos» se agrupan en «Administración» (`/admin`).
- **Barra de accesibilidad:** se agrega «Recargar» y se muestra también en móvil (`src/BarraAccesibilidad.tsx`). El control de sonido no se incluye: el sistema no reproduce audio.
- **Colores de estatus** con Verde, Naranja, Bermellón y Magenta GTO en tono claro (`sbr.css`, variables `--sbr-ok/av/err/mor/az`); títulos en `#004B87`; pie con los colores del pie institucional.
- **Tablas:** encabezados sin mayúsculas, margen lateral de 25 px; etiquetas con esquinas de 4 px.
- **Acciones con ícono y texto** (Ver, Editar, Asignar, Solo lectura, Subir, Quitar) en lugar de solo ícono (`Reactivos.tsx`, `Seleccion.tsx`).
- **Textos de botones** (máx. 2 palabras): «Asignar jueces», «Confirmar asignación», «Concluir evaluación», «Programar evaluación», «Marcar aplicada», «Entrar».
- **Login:** campos obligatorios marcados, enlaces «Reportar incidencia» y «Manual de uso» (`URL_INCIDENCIAS` y `URL_MANUAL` en `Login.tsx`, pendientes de definir con DIS) e ícono del sistema en lugar del logo circular.
- **Bitácora:** las acciones se muestran con nombre legible («Alta», «Modificación», «Cambio de estatus»…) (`valoresBitacora.ts`).
- **Pantallas nuevas:** error 404 para rutas inexistentes bajo `/sbr` y `/sbr/mantenimiento` (`src/sbr/paginas/Estado.tsx`, `RutasSbr.tsx`).
- **Favicon** nuevo (`public/favicon.svg`) y título del sitio «Banco de Reactivos» (`index.html`).
- `src/BancoReactivos.Api/wwwroot/` recompilado.

## 6. Mismo marco en todo el sistema (28 oct 2026)
- Sin barra de accesibilidad; encabezado «Banco de Reactivos» (enlace al inicio del rol) y menú en banda azul claro (`src/sbr/MarcoSbr.tsx`, `src/sbr/estilos/sbr.css`).
- Las pantallas del front anterior (Evaluaciones, Utilizados, Reportes, Administración, detalle de reactivo, cambiar contraseña) usan ese mismo marco: `src/Marco.tsx` monta `MarcoSbr` con `index.css`; `src/Diseno.tsx` ya no dibuja su propio menú. Al navegar ya no cambia el encabezado, el menú ni el pie.
- Menú del Administrador: Inicio, Reactivos, Asignaciones, Evaluaciones, Bitácora y Administración. Reportes se abre desde el Inicio («Ver reportes») y Utilizados desde la tarjeta «Utilizados en evaluación».
- Las rutas anteriores que ya tienen pantalla nueva redirigen a ella: `/` → inicio del rol, `/reactivos` (listado, alta y edición) → `/sbr/reactivos…`, `/asignaciones` → `/sbr/asignaciones`, `/bitacora` → `/sbr/bitacora`, `/juez` → `/sbr/juez…`. El detalle `/reactivos/:id` sigue en el front anterior.
- Pie con el enlace real al Aviso de Privacidad (`VITE_AVISO_PRIVACIDAD_URL`).
- `index.css`: encabezados de tabla sin mayúsculas y etiquetas con esquinas de 4 px, igual que el diseño nuevo.
- En `wwwroot/assets/` solo se usa el `.js` que referencia `wwwroot/index.html`; los demás pueden borrarse.
