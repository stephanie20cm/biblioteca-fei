-- Obligatorio: atributos camelCase, iniciando con minúscula.
-- Obligatorio: atributos camelCase, iniciando con minúscula.
/*
    Proyecto: Biblioteca FEI
    Archivo: 01_create_database.sql
    Objetivo: Crear la base de datos.
*/

IF DB_ID(N'BibliotecaFEI') IS NULL
BEGIN
    EXEC(N'CREATE DATABASE BibliotecaFEI;');
    PRINT 'Base de datos creada correctamente.';
END
ELSE
BEGIN
    PRINT 'La base de datos ya existe.';
END
GO