USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_usuarios
Objetivo: Alta de usuarios.
Autor: [Completar] | Requerimientos/RN: [Completar]
Parámetros, tipos y valores permitidos: TODO
Resultado/columnas o identificador de salida: TODO
Validaciones, errores y permisos requeridos: TODO
Prueba válida, frontera e inválida: TODO
*/

CREATE OR ALTER PROCEDURE dbo.spi_usuarios
    @nombre NVARCHAR(50),
    @correo NVARCHAR(50),
    @tipoUsuario NVARCHAR(20), -- 'Estudiante' o 'Maestro'
    @idMatricula NVARCHAR(9) = NULL,
    @carrera INT = NULL,
    @semestre INT = NULL,
    @idMaestro NVARCHAR(5) = NULL,
    @area NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @idPersonaFEI INT;

        INSERT INTO dbo.PersonasFEI (nombre, correo)
        VALUES (@nombre, @correo);
        SET @idPersonaFEI = SCOPE_IDENTITY();

        IF @tipoUsuario = N'Estudiante'
        BEGIN
            IF @idMatricula IS NULL OR @carrera IS NULL OR @semestre IS NULL
                THROW 50001, 'Faltan datos obligatorios para registrar al Estudiante.', 1;

            INSERT INTO dbo.Estudiantes (idMatricula, carrera, semestre, idPersonaFEI_FK)
            VALUES (@idMatricula, @carrera, @semestre, @idPersonaFEI);
        END
        ELSE IF @tipoUsuario = N'Maestro'
        BEGIN
            IF @idMaestro IS NULL OR @area IS NULL
                THROW 50002, 'Faltan datos obligatorios para registrar al Maestro.', 1;

            INSERT INTO dbo.Maestro (idMaestro, area, idPersonaFEI_FK)
            VALUES (@idMaestro, @area, @idPersonaFEI);
        END
        ELSE
            THROW 50003, 'El tipoUsuario debe ser Estudiante o Maestro.', 1;

        COMMIT TRANSACTION;
        SELECT @idPersonaFEI AS idPersonaFEICreada;
    END TRY
    BEGIN CATCH
    --Revisa el contador de transacciones abiertas. Si es mayor que 0, significa que hay una transacción activa sin cerrar.
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    --ROLLBACK TRANSACTION: Cancela y revierte todo lo que se haya insertado, actualizado o borrado dentro de esa transacción desde que inició.
        THROW;
    END CATCH
END
GO