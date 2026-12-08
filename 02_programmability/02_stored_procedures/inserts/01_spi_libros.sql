USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_libros
Objetivo: Alta de libros generales en Ejemplares, Recursos, LibrosGenerales y relación con Autores.
Autor: Stephanie Cruz Murrieta | Requerimientos/RN: RN-02, RN-09, RN-10
Parámetros, tipos y valores permitidos:
  @titulo NVARCHAR(50) (obligatorio, no vacío)
  @formato NVARCHAR(20) (obligatorio, no vacío)
  @anioPublicacion INT (obligatorio, año válido)
  @numCopia INT = 1 (obligatorio, > 0)
  @nombreAutor NVARCHAR(100) (obligatorio, no vacío)
  @ISBN NVARCHAR(20) (obligatorio, no vacío)
  @edicion INT (obligatorio, > 0)
  @editorial NVARCHAR(50) (obligatorio, no vacío)
Resultado/columnas o identificador de salida:
  Devuelve una fila con idRecursoCreado e idEjemplarCreado.
Validaciones, errores y permisos requeridos:
  Valida campos obligatorios y valores positivos (THROW 50001); revierte transacción si @@TRANCOUNT > 0;
  requiere permiso EXECUTE según RN-10 (ej. usrBiblioteca).
Prueba válida, frontera e inválida:
  Válida: EXEC dbo.spi_libros @titulo = N'Fundamentos de Redes', @formato = N'Impreso', @anioPublicacion = 2022, @numCopia = 1, @nombreAutor = N'Andrew S. Tanenbaum', @ISBN = N'978-6073252454', @edicion = 5, @editorial = N'Pearson';
  Frontera: @numCopia = 1, @edicion = 1.
  Inválida: @numCopia = 0 o @titulo = N'   ' (lanza error 50001 y hace ROLLBACK).
*/

CREATE OR ALTER PROCEDURE dbo.spi_libros
    @titulo NVARCHAR(50),
    @formato NVARCHAR(20),
    @anioPublicacion INT,
    @numCopia INT = 1,
    @nombreAutor NVARCHAR(100),
    @ISBN NVARCHAR(20),
    @edicion INT,
    @editorial NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
    --quita espacios en blanco a la izquierda y a la derecha.
    -- Así, si alguien manda '   ' (solo espacios), al limpiarlo queda '' y también es rechazado.
        IF @titulo IS NULL OR LTRIM(RTRIM(@titulo)) = N''
            THROW 50001, 'El parámetro @titulo es obligatorio.', 1;

        IF @formato IS NULL OR LTRIM(RTRIM(@formato)) = N''
            THROW 50001, 'El parámetro @formato es obligatorio.', 1;

        IF @nombreAutor IS NULL OR LTRIM(RTRIM(@nombreAutor)) = N''
            THROW 50001, 'El parámetro @nombreAutor es obligatorio.', 1;

        IF @ISBN IS NULL OR LTRIM(RTRIM(@ISBN)) = N''
            THROW 50001, 'El parámetro @ISBN es obligatorio.', 1;

        IF @editorial IS NULL OR LTRIM(RTRIM(@editorial)) = N''
            THROW 50001, 'El parámetro @editorial es obligatorio.', 1;

        IF @numCopia IS NULL OR @numCopia <= 0
            THROW 50001, 'El parámetro @numCopia debe ser mayor que 0.', 1;

        IF @edicion IS NULL OR @edicion <= 0
            THROW 50001, 'El parámetro @edicion debe ser mayor que 0.', 1;

        IF @anioPublicacion IS NULL OR @anioPublicacion < 1450 OR @anioPublicacion > YEAR(GETDATE()) + 1
            THROW 50001, 'El parámetro @anioPublicacion está fuera de un rango válido.', 1;

        SET @titulo = LTRIM(RTRIM(@titulo));
        SET @formato = LTRIM(RTRIM(@formato));
        SET @nombreAutor = LTRIM(RTRIM(@nombreAutor));
        SET @ISBN = LTRIM(RTRIM(@ISBN));
        SET @editorial = LTRIM(RTRIM(@editorial));

        BEGIN TRANSACTION;

        DECLARE @idEjemplar INT, @idRecurso INT, @idAutor INT;

        INSERT INTO dbo.Ejemplares (numCopia, estadoEjemplar)
        VALUES (@numCopia, N'En existencia');
        SET @idEjemplar = CAST(SCOPE_IDENTITY() AS INT);

        -- LibrosGenerales permiten 1 renovación según políticas de circulación
        INSERT INTO dbo.Recursos (titulo, formato, cantidadRenovaciones, añoPublicacion, idEjemplar_FK)
        VALUES (@titulo, @formato, 1, @anioPublicacion, @idEjemplar);
        SET @idRecurso = CAST(SCOPE_IDENTITY() AS INT);

        INSERT INTO dbo.LibrosGenerales (ISBN, edicion, editorial, idRecurso_FK)
        VALUES (@ISBN, @edicion, @editorial, @idRecurso);

        SELECT @idAutor = idAutores
        FROM dbo.Autores
        WHERE NombreAutor = @nombreAutor;

        IF @idAutor IS NULL
        BEGIN
            INSERT INTO dbo.Autores (NombreAutor)
            VALUES (@nombreAutor);
            SET @idAutor = CAST(SCOPE_IDENTITY() AS INT);
        END

        INSERT INTO dbo.AutoresRecursos (idAutores_FK, idRecurso_FK)
        VALUES (@idAutor, @idRecurso);

        COMMIT TRANSACTION;

        SELECT
            @idRecurso AS idRecursoCreado,
            @idEjemplar AS idEjemplarCreado;
    END TRY
    BEGIN CATCH
        --Revisa el contador de transacciones abiertas. Si es mayor que 0, significa que hay una transacción activa sin cerrar.
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    --ROLLBACK TRANSACTION: Cancela y revierte todo lo que se haya insertado, actualizado o borrado dentro de esa transacción desde que inició.
        THROW;
    END CATCH;
END;
GO