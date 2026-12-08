USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_usuarios
Objetivo: Alta de usuarios FEI en PersonasFEI y su subtipo correspondiente (Estudiantes o Maestro).
Autor: Stephanie Cruz Murrieta | Requerimientos/RN: RN-01, RN-09, RN-10
Parámetros, tipos y valores permitidos:
  @nombre NVARCHAR(50) (obligatorio, no vacío)
  @correo NVARCHAR(50) (obligatorio, no vacío)
  @tipoUsuario NVARCHAR(20) ('Estudiante' o 'Maestro')
  @idMatricula NVARCHAR(9) = NULL (obligatorio y no vacío si @tipoUsuario = 'Estudiante')
  @carrera NVARCHAR(100) = NULL (obligatorio y no vacío si @tipoUsuario = 'Estudiante')
  @semestre INT = NULL (obligatorio y > 0 si @tipoUsuario = 'Estudiante')
  @idMaestro NVARCHAR(5) = NULL (obligatorio y no vacío si @tipoUsuario = 'Maestro')
  @area NVARCHAR(50) = NULL (obligatorio y no vacío si @tipoUsuario = 'Maestro')
Resultado/columnas o identificador de salida:
  Devuelve una fila con idPersonaFEICreada.
Validaciones, errores y permisos requeridos:
  Valida campos comunes, tipo de usuario y campos específicos del subtipo (THROW 50001..50003);
  revierte transacción si @@TRANCOUNT > 0; requiere permiso EXECUTE según RN-10.
Prueba válida, frontera e inválida:
  Válida: EXEC dbo.spi_usuarios @nombre = N'Ana López', @correo = N'alopez@uv.mx', @tipoUsuario = N'Estudiante', @idMatricula = N'z24012345', @carrera = N'Ing de Software', @semestre = 3;
  Frontera: @tipoUsuario = N'Maestro', @semestre = 1.
  Inválida: @tipoUsuario = N'Externo' o falta @idMatricula/@carrera en Estudiante (lanza error y hace ROLLBACK).
*/

CREATE OR ALTER PROCEDURE dbo.spi_usuarios
    @nombre NVARCHAR(50),
    @correo NVARCHAR(50),
    @tipoUsuario NVARCHAR(20), -- 'Estudiante' o 'Maestro'
    @idMatricula NVARCHAR(9) = NULL,
    @carrera NVARCHAR(100) = NULL,
    @semestre INT = NULL,
    @idMaestro NVARCHAR(5) = NULL,
    @area NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        -- Valida que los datos generales de la persona no vengan vacíos o solo con espacios
        IF @nombre IS NULL OR LTRIM(RTRIM(@nombre)) = N''
            THROW 50001, 'El parámetro @nombre es obligatorio.', 1;

        IF @correo IS NULL OR LTRIM(RTRIM(@correo)) = N''
            THROW 50001, 'El parámetro @correo es obligatorio.', 1;

        -- Limpia espacios en blanco en cadenas para mantener consistencia en los datos
        SET @nombre = LTRIM(RTRIM(@nombre));
        SET @correo = LTRIM(RTRIM(@correo));
        SET @tipoUsuario = LTRIM(RTRIM(@tipoUsuario));
        SET @idMatricula = CASE WHEN @idMatricula IS NULL THEN NULL ELSE LTRIM(RTRIM(@idMatricula)) END;
        SET @carrera = CASE WHEN @carrera IS NULL THEN NULL ELSE LTRIM(RTRIM(@carrera)) END;
        SET @idMaestro = CASE WHEN @idMaestro IS NULL THEN NULL ELSE LTRIM(RTRIM(@idMaestro)) END;
        SET @area = CASE WHEN @area IS NULL THEN NULL ELSE LTRIM(RTRIM(@area)) END;

        BEGIN TRANSACTION;

        DECLARE @idPersonaFEI INT;

        -- Inserta primero en la entidad base PersonasFEI para obtener su identificador
        INSERT INTO dbo.PersonasFEI (nombre, correo)
        VALUES (@nombre, @correo);
        SET @idPersonaFEI = CAST(SCOPE_IDENTITY() AS INT); -- Recupera el ID autogenerado de PersonasFEI

        -- Registra en Estudiantes o Maestro según el tipo de usuario indicado
        IF @tipoUsuario = N'Estudiante'
        BEGIN
            IF @idMatricula IS NULL OR @idMatricula = N'' OR @carrera IS NULL OR @carrera = N'' OR @semestre IS NULL
                THROW 50001, 'Faltan datos obligatorios para registrar al Estudiante.', 1;

            IF @semestre <= 0
                THROW 50001, 'El parámetro @semestre debe ser mayor que 0.', 1;

            INSERT INTO dbo.Estudiantes (idMatricula, carrera, semestre, idPersonaFEI_FK)
            VALUES (@idMatricula, @carrera, @semestre, @idPersonaFEI);
        END
        ELSE IF @tipoUsuario = N'Maestro'
        BEGIN
            IF @idMaestro IS NULL OR @idMaestro = N'' OR @area IS NULL OR @area = N''
                THROW 50002, 'Faltan datos obligatorios para registrar al Maestro.', 1;

            INSERT INTO dbo.Maestro (idMaestro, area, idPersonaFEI_FK)
            VALUES (@idMaestro, @area, @idPersonaFEI);
        END
        ELSE
            THROW 50003, 'El tipoUsuario debe ser Estudiante o Maestro.', 1;

        COMMIT TRANSACTION; -- Confirma todos los cambios si no hubo errores
        SELECT @idPersonaFEI AS idPersonaFEICreada; -- Devuelve el ID de la persona creada
    END TRY
    BEGIN CATCH
    --Revisa el contador de transacciones abiertas. Si es mayor que 0, significa que hay una transacción activa sin cerrar.
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    --ROLLBACK TRANSACTION: Cancela y revierte todo lo que se haya insertado, actualizado o borrado dentro de esa transacción desde que inició.
        THROW; -- Re-lanza el error original hacia quien llamó el procedimiento
    END CATCH
END
GO