USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_material_complementario
Objetivo: Alta de material complementario.
Autor: [Completar] | Requerimientos/RN: [Completar]
Parámetros, tipos y valores permitidos: TODO
Resultado/columnas o identificador de salida: TODO
Validaciones, errores y permisos requeridos: TODO
Prueba válida, frontera e inválida: TODO
*/


CREATE OR ALTER PROCEDURE dbo.spi_material_complementario
    @titulo NVARCHAR(50),
    @formato NVARCHAR(20),
    @anioPublicacion INT,
    @numCopia INT = 1,
    @nombreAutor NVARCHAR(100),
    @esTesis BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @idEjemplar INT, @idRecurso INT, @idAutor INT;

        INSERT INTO dbo.Ejemplares (numCopia, estadoEjemplar)
        VALUES (@numCopia, N'En existencia');
        SET @idEjemplar = SCOPE_IDENTITY();

        -- Tanto MaterialesComplementarios como Tesis permiten 1 renovación
        INSERT INTO dbo.Recursos (titulo, formato, cantidadRenovaciones, añoPublicacion, idEjemplar_FK)
        VALUES (@titulo, @formato, 1, @anioPublicacion, @idEjemplar);
        SET @idRecurso = SCOPE_IDENTITY();

        IF @esTesis = 1
            INSERT INTO dbo.Tesis (idRecurso_FK) VALUES (@idRecurso);
        ELSE
            INSERT INTO dbo.MaterialesComplementarios (idRecurso_FK) VALUES (@idRecurso);

        SELECT @idAutor = idAutores FROM dbo.Autores WHERE NombreAutor = @nombreAutor;
        IF @idAutor IS NULL
        BEGIN
            INSERT INTO dbo.Autores (NombreAutor) VALUES (@nombreAutor);
            SET @idAutor = SCOPE_IDENTITY();
        END

        INSERT INTO dbo.AutoresRecursos (idAutores_FK, idRecurso_FK)
        VALUES (@idAutor, @idRecurso);

        COMMIT TRANSACTION;
        SELECT @idRecurso AS idRecursoCreado, @idEjemplar AS idEjemplarCreado;
    END TRY
    BEGIN CATCH
    --Revisa el contador de transacciones abiertas. Si es mayor que 0, significa que hay una transacción activa sin cerrar.
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    --ROLLBACK TRANSACTION: Cancela y revierte todo lo que se haya insertado, actualizado o borrado dentro de esa transacción desde que inició.
        THROW;
    END CATCH
END
GO