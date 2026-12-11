/* =====================================================================
   SISTEMA DE BANCO DE REACTIVOS (SBR)
   Script   : 020 - Contenidos y PDA de EJEMPLO (v2.3)

   *** ESTE SCRIPT NO VA A PRODUCCION ***

   Carga 2 contenidos con 2 PDA para cada grado (3.o prim a 3.o sec)
   y disciplina (ESP, MATE, CIEN) para poder capturar y
   probar reactivos. NO son los contenidos oficiales del plan analitico:
   son datos de ejemplo, redactados aqui, para que la pantalla de alta
   tenga con que trabajar mientras el area usuaria entrega las tablas
   reales de contenidos y PDA de cada grado y disciplina.

   Cuando lleguen las tablas oficiales:
     1) Cargarlas con un script propio (021_contenidos_oficiales.sql).
     2) Marcar estas filas como Activo = 0, o borrarlas si ningun
        reactivo las referencia:
          DELETE dbo.CatPda        WHERE Clave LIKE 'EJ-%';
          DELETE dbo.CatContenido  WHERE Clave LIKE 'EJ-%';

   Todas las claves de ejemplo empiezan con EJ- justamente para poder
   distinguirlas de las oficiales.

   Idempotente: no duplica si ya se ejecuto.
   ===================================================================== */
USE BancoReactivos;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @ejemplos TABLE (
    GradoClave varchar(10), AreaClave varchar(20),
    ContClave varchar(30), ContTexto nvarchar(1000),
    PdaClave varchar(30),  PdaTexto nvarchar(1000), PdaDescriptor nvarchar(250));

INSERT @ejemplos VALUES
 ('P3', 'ESP', 'EJ-ESP-P3-01', N'Lectura de cuentos y comprensión de la secuencia de hechos.',
                'EJ-ESP-P3-01-A', N'Ordena los sucesos principales de un cuento leído.', N'Ordenar sucesos de un cuento'),
 ('P3', 'ESP', 'EJ-ESP-P3-01', N'Lectura de cuentos y comprensión de la secuencia de hechos.',
                'EJ-ESP-P3-01-B', N'Identifica a los personajes y el lugar donde ocurre la historia.', N'Identificar personajes y lugar'),
 ('P3', 'ESP', 'EJ-ESP-P3-02', N'Uso de mayúsculas y punto en la escritura de oraciones.',
                'EJ-ESP-P3-02-A', N'Escribe oraciones que inician con mayúscula y terminan con punto.', N'Usar mayúscula inicial y punto'),
 ('P3', 'ESP', 'EJ-ESP-P3-02', N'Uso de mayúsculas y punto en la escritura de oraciones.',
                'EJ-ESP-P3-02-B', N'Corrige el uso de mayúsculas en nombres propios.', N'Mayúsculas en nombres propios'),
 ('P4', 'ESP', 'EJ-ESP-P4-01', N'Comprensión de textos instructivos.',
                'EJ-ESP-P4-01-A', N'Identifica el orden de los pasos en un instructivo.', N'Ordenar pasos de un instructivo'),
 ('P4', 'ESP', 'EJ-ESP-P4-01', N'Comprensión de textos instructivos.',
                'EJ-ESP-P4-01-B', N'Reconoce los materiales que pide un instructivo.', N'Reconocer materiales de un instructivo'),
 ('P4', 'ESP', 'EJ-ESP-P4-02', N'Uso del diccionario y del orden alfabético.',
                'EJ-ESP-P4-02-A', N'Ordena una lista de palabras alfabéticamente.', N'Ordenar palabras alfabéticamente'),
 ('P4', 'ESP', 'EJ-ESP-P4-02', N'Uso del diccionario y del orden alfabético.',
                'EJ-ESP-P4-02-B', N'Elige la acepción adecuada de una palabra según el contexto.', N'Elegir la acepción según el contexto'),
 ('P5', 'ESP', 'EJ-ESP-P5-01', N'Lectura de textos informativos y localización de información explícita.',
                'EJ-ESP-P5-01-A', N'Localiza un dato explícito en un texto informativo breve.', N'Localizar información explícita'),
 ('P5', 'ESP', 'EJ-ESP-P5-01', N'Lectura de textos informativos y localización de información explícita.',
                'EJ-ESP-P5-01-B', N'Distingue la idea principal de un párrafo informativo.', N'Distinguir la idea principal'),
 ('P5', 'ESP', 'EJ-ESP-P5-02', N'Elaboración de resúmenes a partir de textos expositivos.',
                'EJ-ESP-P5-02-A', N'Selecciona las ideas principales para resumir un texto.', N'Seleccionar ideas para resumir'),
 ('P5', 'ESP', 'EJ-ESP-P5-02', N'Elaboración de resúmenes a partir de textos expositivos.',
                'EJ-ESP-P5-02-B', N'Distingue información relevante de detalles secundarios.', N'Distinguir lo relevante de lo secundario'),
 ('P6', 'ESP', 'EJ-ESP-P6-01', N'Lectura crítica de noticias: hechos y opiniones.',
                'EJ-ESP-P6-01-A', N'Distingue hechos de opiniones en una nota periodística.', N'Distinguir hechos de opiniones'),
 ('P6', 'ESP', 'EJ-ESP-P6-01', N'Lectura crítica de noticias: hechos y opiniones.',
                'EJ-ESP-P6-01-B', N'Identifica la fuente de la información en una noticia.', N'Identificar la fuente de una noticia'),
 ('P6', 'ESP', 'EJ-ESP-P6-02', N'Uso de signos de puntuación en textos narrativos.',
                'EJ-ESP-P6-02-A', N'Emplea la coma en enumeraciones.', N'Usar la coma en enumeraciones'),
 ('P6', 'ESP', 'EJ-ESP-P6-02', N'Uso de signos de puntuación en textos narrativos.',
                'EJ-ESP-P6-02-B', N'Usa el guion largo para marcar diálogos.', N'Usar el guion largo en diálogos'),
 ('S1', 'ESP', 'EJ-ESP-S1-01', N'Análisis de textos literarios: narrador y punto de vista.',
                'EJ-ESP-S1-01-A', N'Identifica el tipo de narrador de un relato.', N'Identificar el tipo de narrador'),
 ('S1', 'ESP', 'EJ-ESP-S1-01', N'Análisis de textos literarios: narrador y punto de vista.',
                'EJ-ESP-S1-01-B', N'Reconoce el tiempo y el espacio de la narración.', N'Reconocer tiempo y espacio narrativos'),
 ('S1', 'ESP', 'EJ-ESP-S1-02', N'Lenguaje figurado en la poesía.',
                'EJ-ESP-S1-02-A', N'Identifica metáforas y comparaciones en un poema.', N'Identificar metáforas y comparaciones'),
 ('S1', 'ESP', 'EJ-ESP-S1-02', N'Lenguaje figurado en la poesía.',
                'EJ-ESP-S1-02-B', N'Interpreta el sentido de una expresión figurada.', N'Interpretar lenguaje figurado'),
 ('S2', 'ESP', 'EJ-ESP-01', N'Comprensión de textos argumentativos y reconocimiento de la postura del autor.',
                'EJ-ESP-01-A', N'Identifica la tesis y los argumentos que la sostienen en un texto breve.', N'Identificar la tesis de un texto'),
 ('S2', 'ESP', 'EJ-ESP-01', N'Comprensión de textos argumentativos y reconocimiento de la postura del autor.',
                'EJ-ESP-01-B', N'Distingue argumentos de contraargumentos en un texto.', N'Distinguir argumentos y contraargumentos'),
 ('S2', 'ESP', 'EJ-ESP-02', N'Uso de recursos cohesivos en la producción de textos escritos.',
                'EJ-ESP-02-A', N'Emplea nexos y referencias para dar cohesión a un párrafo.', N'Usar nexos con cohesión'),
 ('S2', 'ESP', 'EJ-ESP-02', N'Uso de recursos cohesivos en la producción de textos escritos.',
                'EJ-ESP-02-B', N'Identifica a qué se refiere un pronombre dentro de un párrafo.', N'Identificar el referente de un pronombre'),
 ('S3', 'ESP', 'EJ-ESP-S3-01', N'Participación en debates y valoración de argumentos.',
                'EJ-ESP-S3-01-A', N'Evalúa la solidez de un argumento presentado en un debate.', N'Evaluar la solidez de un argumento'),
 ('S3', 'ESP', 'EJ-ESP-S3-01', N'Participación en debates y valoración de argumentos.',
                'EJ-ESP-S3-01-B', N'Reconoce falacias comunes en un discurso.', N'Reconocer falacias'),
 ('S3', 'ESP', 'EJ-ESP-S3-02', N'Escritura de ensayos breves.',
                'EJ-ESP-S3-02-A', N'Organiza introducción, desarrollo y conclusión en un ensayo.', N'Organizar la estructura de un ensayo'),
 ('S3', 'ESP', 'EJ-ESP-S3-02', N'Escritura de ensayos breves.',
                'EJ-ESP-S3-02-B', N'Selecciona evidencias para sustentar una postura.', N'Sustentar una postura con evidencias'),
 ('P3', 'MATE', 'EJ-MAT-P3-01', N'Suma y resta de números de hasta tres cifras.',
                'EJ-MAT-P3-01-A', N'Resuelve problemas de suma con reagrupación.', N'Sumar con reagrupación'),
 ('P3', 'MATE', 'EJ-MAT-P3-01', N'Suma y resta de números de hasta tres cifras.',
                'EJ-MAT-P3-01-B', N'Resuelve problemas de resta con números de tres cifras.', N'Restar números de tres cifras'),
 ('P3', 'MATE', 'EJ-MAT-P3-02', N'Medición de longitudes con unidades convencionales.',
                'EJ-MAT-P3-02-A', N'Mide objetos en centímetros con una regla.', N'Medir en centímetros'),
 ('P3', 'MATE', 'EJ-MAT-P3-02', N'Medición de longitudes con unidades convencionales.',
                'EJ-MAT-P3-02-B', N'Compara longitudes expresadas en metros y centímetros.', N'Comparar metros y centímetros'),
 ('P4', 'MATE', 'EJ-MAT-P4-01', N'Multiplicación de números naturales.',
                'EJ-MAT-P4-01-A', N'Resuelve problemas de multiplicación de dos cifras por una.', N'Multiplicar dos cifras por una'),
 ('P4', 'MATE', 'EJ-MAT-P4-01', N'Multiplicación de números naturales.',
                'EJ-MAT-P4-01-B', N'Usa la multiplicación para contar elementos en arreglos rectangulares.', N'Multiplicar en arreglos rectangulares'),
 ('P4', 'MATE', 'EJ-MAT-P4-02', N'Fracciones como parte de un todo.',
                'EJ-MAT-P4-02-A', N'Representa fracciones en figuras divididas en partes iguales.', N'Representar fracciones'),
 ('P4', 'MATE', 'EJ-MAT-P4-02', N'Fracciones como parte de un todo.',
                'EJ-MAT-P4-02-B', N'Compara fracciones con el mismo denominador.', N'Comparar fracciones homogéneas'),
 ('P5', 'MATE', 'EJ-MAT-P5-01', N'Resolución de problemas de suma y resta de fracciones con distinto denominador.',
                'EJ-MAT-P5-01-A', N'Suma dos fracciones con denominadores distintos en un problema de contexto.', N'Sumar fracciones heterogéneas'),
 ('P5', 'MATE', 'EJ-MAT-P5-01', N'Resolución de problemas de suma y resta de fracciones con distinto denominador.',
                'EJ-MAT-P5-01-B', N'Resta fracciones con distinto denominador en un problema.', N'Restar fracciones heterogéneas'),
 ('P5', 'MATE', 'EJ-MAT-P5-02', N'Lectura e interpretación de tablas y gráficas de barras.',
                'EJ-MAT-P5-02-A', N'Obtiene información de una gráfica de barras.', N'Leer una gráfica de barras'),
 ('P5', 'MATE', 'EJ-MAT-P5-02', N'Lectura e interpretación de tablas y gráficas de barras.',
                'EJ-MAT-P5-02-B', N'Organiza datos en una tabla de frecuencias.', N'Organizar datos en una tabla'),
 ('P6', 'MATE', 'EJ-MAT-P6-01', N'Porcentajes en situaciones cotidianas.',
                'EJ-MAT-P6-01-A', N'Calcula el porcentaje de una cantidad.', N'Calcular un porcentaje'),
 ('P6', 'MATE', 'EJ-MAT-P6-01', N'Porcentajes en situaciones cotidianas.',
                'EJ-MAT-P6-01-B', N'Resuelve problemas de descuentos.', N'Resolver problemas de descuentos'),
 ('P6', 'MATE', 'EJ-MAT-P6-02', N'Volumen de prismas rectangulares.',
                'EJ-MAT-P6-02-A', N'Calcula el volumen de un prisma a partir de sus medidas.', N'Calcular el volumen de un prisma'),
 ('P6', 'MATE', 'EJ-MAT-P6-02', N'Volumen de prismas rectangulares.',
                'EJ-MAT-P6-02-B', N'Relaciona el volumen con unidades cúbicas.', N'Relacionar volumen y unidades cúbicas'),
 ('S1', 'MATE', 'EJ-MAT-S1-01', N'Números con signo y sus operaciones.',
                'EJ-MAT-S1-01-A', N'Ordena números positivos y negativos en la recta numérica.', N'Ordenar números con signo'),
 ('S1', 'MATE', 'EJ-MAT-S1-01', N'Números con signo y sus operaciones.',
                'EJ-MAT-S1-01-B', N'Suma y resta números con signo.', N'Sumar y restar números con signo'),
 ('S1', 'MATE', 'EJ-MAT-S1-02', N'Proporcionalidad directa.',
                'EJ-MAT-S1-02-A', N'Resuelve problemas de valor faltante.', N'Resolver valor faltante'),
 ('S1', 'MATE', 'EJ-MAT-S1-02', N'Proporcionalidad directa.',
                'EJ-MAT-S1-02-B', N'Identifica la constante de proporcionalidad en una tabla.', N'Identificar la constante de proporcionalidad'),
 ('S2', 'MATE', 'EJ-MAT-01', N'Resolución de problemas que implican el uso de ecuaciones lineales de una variable.',
                'EJ-MAT-01-A', N'Plantea y resuelve una ecuación de primer grado a partir de un enunciado.', N'Resolver ecuaciones de primer grado'),
 ('S2', 'MATE', 'EJ-MAT-01', N'Resolución de problemas que implican el uso de ecuaciones lineales de una variable.',
                'EJ-MAT-01-B', N'Comprueba la solución de una ecuación sustituyendo el valor.', N'Comprobar la solución de una ecuación'),
 ('S2', 'MATE', 'EJ-MAT-02', N'Cálculo de perímetros y áreas de figuras compuestas.',
                'EJ-MAT-02-A', N'Calcula el área de una figura formada por rectángulos y triángulos.', N'Calcular área de figuras compuestas'),
 ('S2', 'MATE', 'EJ-MAT-02', N'Cálculo de perímetros y áreas de figuras compuestas.',
                'EJ-MAT-02-B', N'Calcula el perímetro de una figura compuesta.', N'Calcular perímetro de figuras compuestas'),
 ('S3', 'MATE', 'EJ-MAT-S3-01', N'Ecuaciones cuadráticas.',
                'EJ-MAT-S3-01-A', N'Resuelve ecuaciones cuadráticas por factorización.', N'Resolver por factorización'),
 ('S3', 'MATE', 'EJ-MAT-S3-01', N'Ecuaciones cuadráticas.',
                'EJ-MAT-S3-01-B', N'Interpreta las soluciones de una ecuación cuadrática en un problema.', N'Interpretar soluciones cuadráticas'),
 ('S3', 'MATE', 'EJ-MAT-S3-02', N'Teorema de Pitágoras.',
                'EJ-MAT-S3-02-A', N'Calcula la hipotenusa de un triángulo rectángulo.', N'Calcular la hipotenusa'),
 ('S3', 'MATE', 'EJ-MAT-S3-02', N'Teorema de Pitágoras.',
                'EJ-MAT-S3-02-B', N'Aplica el teorema de Pitágoras en problemas de contexto.', N'Aplicar el teorema de Pitágoras'),
 ('P3', 'CIEN', 'EJ-CIE-P3-01', N'Características de los seres vivos.',
                'EJ-CIE-P3-01-A', N'Distingue seres vivos de objetos inertes.', N'Distinguir seres vivos'),
 ('P3', 'CIEN', 'EJ-CIE-P3-01', N'Características de los seres vivos.',
                'EJ-CIE-P3-01-B', N'Identifica las necesidades básicas de plantas y animales.', N'Necesidades de plantas y animales'),
 ('P3', 'CIEN', 'EJ-CIE-P3-02', N'Estados físicos del agua.',
                'EJ-CIE-P3-02-A', N'Reconoce los estados sólido, líquido y gaseoso del agua.', N'Reconocer estados del agua'),
 ('P3', 'CIEN', 'EJ-CIE-P3-02', N'Estados físicos del agua.',
                'EJ-CIE-P3-02-B', N'Relaciona los cambios de estado con la temperatura.', N'Relacionar cambios de estado y temperatura'),
 ('P4', 'CIEN', 'EJ-CIE-P4-01', N'Alimentación saludable y el Plato del Bien Comer.',
                'EJ-CIE-P4-01-A', N'Clasifica alimentos según los grupos del Plato del Bien Comer.', N'Clasificar alimentos'),
 ('P4', 'CIEN', 'EJ-CIE-P4-01', N'Alimentación saludable y el Plato del Bien Comer.',
                'EJ-CIE-P4-01-B', N'Propone un menú equilibrado.', N'Proponer un menú equilibrado'),
 ('P4', 'CIEN', 'EJ-CIE-P4-02', N'Cadenas alimentarias.',
                'EJ-CIE-P4-02-A', N'Ordena organismos en una cadena alimentaria.', N'Ordenar una cadena alimentaria'),
 ('P4', 'CIEN', 'EJ-CIE-P4-02', N'Cadenas alimentarias.',
                'EJ-CIE-P4-02-B', N'Distingue productores de consumidores.', N'Distinguir productores y consumidores'),
 ('P5', 'CIEN', 'EJ-CIE-P5-01', N'Sistema digestivo y sus funciones.',
                'EJ-CIE-P5-01-A', N'Ordena el recorrido de los alimentos en el sistema digestivo.', N'Recorrido de los alimentos'),
 ('P5', 'CIEN', 'EJ-CIE-P5-01', N'Sistema digestivo y sus funciones.',
                'EJ-CIE-P5-01-B', N'Relaciona cada órgano digestivo con su función.', N'Órgano digestivo y función'),
 ('P5', 'CIEN', 'EJ-CIE-P5-02', N'Mezclas y métodos de separación.',
                'EJ-CIE-P5-02-A', N'Elige un método adecuado para separar una mezcla.', N'Elegir método de separación'),
 ('P5', 'CIEN', 'EJ-CIE-P5-02', N'Mezclas y métodos de separación.',
                'EJ-CIE-P5-02-B', N'Distingue mezclas homogéneas de heterogéneas.', N'Distinguir tipos de mezcla'),
 ('P6', 'CIEN', 'EJ-CIE-P6-01', N'El sistema solar y los movimientos de la Tierra.',
                'EJ-CIE-P6-01-A', N'Relaciona la rotación de la Tierra con el día y la noche.', N'Rotación: día y noche'),
 ('P6', 'CIEN', 'EJ-CIE-P6-01', N'El sistema solar y los movimientos de la Tierra.',
                'EJ-CIE-P6-01-B', N'Relaciona la traslación de la Tierra con las estaciones del año.', N'Traslación: estaciones'),
 ('P6', 'CIEN', 'EJ-CIE-P6-02', N'Circuitos eléctricos sencillos.',
                'EJ-CIE-P6-02-A', N'Identifica los elementos de un circuito eléctrico.', N'Elementos de un circuito'),
 ('P6', 'CIEN', 'EJ-CIE-P6-02', N'Circuitos eléctricos sencillos.',
                'EJ-CIE-P6-02-B', N'Distingue materiales conductores de aislantes.', N'Conductores y aislantes'),
 ('S1', 'CIEN', 'EJ-CIE-S1-01', N'La célula como unidad de los seres vivos.',
                'EJ-CIE-S1-01-A', N'Identifica las partes de la célula y su función.', N'Partes de la célula'),
 ('S1', 'CIEN', 'EJ-CIE-S1-01', N'La célula como unidad de los seres vivos.',
                'EJ-CIE-S1-01-B', N'Distingue células animales de células vegetales.', N'Célula animal y vegetal'),
 ('S1', 'CIEN', 'EJ-CIE-S1-02', N'Biodiversidad y su conservación.',
                'EJ-CIE-S1-02-A', N'Reconoce causas de la pérdida de biodiversidad.', N'Causas de pérdida de biodiversidad'),
 ('S1', 'CIEN', 'EJ-CIE-S1-02', N'Biodiversidad y su conservación.',
                'EJ-CIE-S1-02-B', N'Propone acciones para conservar un ecosistema.', N'Conservar un ecosistema'),
 ('S2', 'CIEN', 'EJ-CIE-01', N'Funciones de los sistemas del cuerpo humano y su relación con la salud.',
                'EJ-CIE-01-A', N'Relaciona la función de un órgano con el sistema al que pertenece.', N'Relacionar órgano y sistema'),
 ('S2', 'CIEN', 'EJ-CIE-01', N'Funciones de los sistemas del cuerpo humano y su relación con la salud.',
                'EJ-CIE-01-B', N'Identifica hábitos que favorecen la salud de un sistema del cuerpo.', N'Hábitos saludables por sistema'),
 ('S2', 'CIEN', 'EJ-CIE-S2-02', N'Movimiento: rapidez y velocidad.',
                'EJ-CIE-S2-02-A', N'Calcula la rapidez a partir de la distancia y el tiempo.', N'Calcular la rapidez'),
 ('S2', 'CIEN', 'EJ-CIE-S2-02', N'Movimiento: rapidez y velocidad.',
                'EJ-CIE-S2-02-B', N'Interpreta una gráfica de distancia contra tiempo.', N'Interpretar gráfica distancia-tiempo'),
 ('S3', 'CIEN', 'EJ-CIE-S3-01', N'Reacciones químicas y conservación de la masa.',
                'EJ-CIE-S3-01-A', N'Identifica evidencias de que ocurrió una reacción química.', N'Evidencias de reacción química'),
 ('S3', 'CIEN', 'EJ-CIE-S3-01', N'Reacciones químicas y conservación de la masa.',
                'EJ-CIE-S3-01-B', N'Aplica la ley de conservación de la masa en una ecuación química.', N'Conservación de la masa'),
 ('S3', 'CIEN', 'EJ-CIE-S3-02', N'La tabla periódica de los elementos.',
                'EJ-CIE-S3-02-A', N'Ubica elementos por su grupo y periodo.', N'Ubicar grupo y periodo'),
 ('S3', 'CIEN', 'EJ-CIE-S3-02', N'La tabla periódica de los elementos.',
                'EJ-CIE-S3-02-B', N'Distingue metales de no metales.', N'Metales y no metales');

/* Contenidos */
INSERT dbo.CatContenido (GradoId, AreaId, Clave, Texto)
SELECT g.GradoId, a.AreaId, e.ContClave, e.ContTexto
FROM (SELECT DISTINCT GradoClave, AreaClave, ContClave, ContTexto FROM @ejemplos) e
JOIN dbo.CatGrado g ON g.Clave = e.GradoClave
JOIN dbo.CatArea  a ON a.Clave = e.AreaClave
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatContenido c
                  WHERE c.GradoId = g.GradoId AND c.AreaId = a.AreaId AND c.Clave = e.ContClave);

/* PDA */
INSERT dbo.CatPda (ContenidoId, Clave, Texto, Descriptor)
SELECT c.ContenidoId, e.PdaClave, e.PdaTexto, e.PdaDescriptor
FROM @ejemplos e
JOIN dbo.CatGrado g    ON g.Clave = e.GradoClave
JOIN dbo.CatArea  a    ON a.Clave = e.AreaClave
JOIN dbo.CatContenido c ON c.GradoId = g.GradoId AND c.AreaId = a.AreaId AND c.Clave = e.ContClave
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatPda p WHERE p.ContenidoId = c.ContenidoId AND p.Clave = e.PdaClave);
GO

PRINT '--- Contenidos y PDA de ejemplo cargados ---';
SELECT g.Clave AS Grado, a.Nombre AS Disciplina, c.Clave AS Contenido, p.Clave AS Pda, p.Descriptor
FROM dbo.CatContenido c
JOIN dbo.CatGrado g ON g.GradoId = c.GradoId
JOIN dbo.CatArea  a ON a.AreaId  = c.AreaId
LEFT JOIN dbo.CatPda p ON p.ContenidoId = c.ContenidoId
WHERE c.Clave LIKE 'EJ-%'
ORDER BY g.Orden, a.Nombre, c.Clave;
GO
