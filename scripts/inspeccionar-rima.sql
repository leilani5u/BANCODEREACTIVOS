/* SOLO LECTURA: lista la estructura de ReactivosRIMA. No crea, modifica ni borra nada.
   Ejecutar en SSMS contra DELFIN.seg.guanajuato.gob.mx / ReactivosRIMA y pegar el resultado. */
SET NOCOUNT ON;

SELECT 'TABLA' AS tipo, s.name AS esquema, t.name AS objeto, c.column_id AS orden, c.name AS columna,
       ty.name AS tipo_dato, c.max_length, c.is_nullable, c.is_identity
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.columns c ON c.object_id = t.object_id
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
ORDER BY s.name, t.name, c.column_id;

SELECT 'LLAVE_FORANEA' AS tipo, OBJECT_SCHEMA_NAME(fk.parent_object_id) AS esquema, OBJECT_NAME(fk.parent_object_id) AS tabla,
       fk.name AS restriccion, OBJECT_NAME(fk.referenced_object_id) AS referencia
FROM sys.foreign_keys fk;

SELECT 'OBJETO' AS tipo, SCHEMA_NAME(schema_id) AS esquema, name AS objeto, type_desc
FROM sys.objects
WHERE type IN ('V','P','FN','IF','TF','TR') AND is_ms_shipped = 0
ORDER BY type_desc, name;
