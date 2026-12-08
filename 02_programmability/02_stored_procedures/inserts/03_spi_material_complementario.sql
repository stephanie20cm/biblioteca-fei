USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_material_complementario
Objetivo: Alta de material complementario o tesis en Ejemplares, Recursos, su subtipo y relación con Autores.
Autor: Stephanie Cruz Murrieta | Requerimientos/RN: RN-02, RN-03, RN-09, RN-10
Parámetros, tipos y valores permitidos:
  @titulo NVARCHAR(50) (obligatorio, no vacío)
  @formato NVARCHAR(20) (obligatorio, no vacío)
  @anioPublicacion INT (obligatorio, año válido)
  @numCopia INT = 1 (obligatorio, > 0)
  @nombreAutor NVARCHAR(100) (obligatorio, no vacío)
  @esTesis BIT = 0 (0 = MaterialesComplementarios; 1 = Tesis)
Resultado/columnas o identificador de salida:
  Devuelve una fila con idRecursoCreado e idEjemplarCreado.
Validaciones, errores y permisos requeridos:
  Valida campos obligatorios, @numCopia > 0 y rango de @anioPublicacion (THROW 50003);
  revierte transacción si @@TRANCOUNT > 0; requiere permiso EXECUTE según RN-10 (ej. usrBiblioteca).
Prueba válida, frontera e inválida:
  Válida: EXEC dbo.spi_material_complementario @titulo = N'Guía de Laboratorio SQL', @formato = N'Impreso', @anioPublicacion = 2024, @numCopia = 1, @nombreAutor = N'Equipo FEI', @esTesis = 0;
  Frontera: @numCopia = 1, @esTesis = 1.
  Inválida: @numCopia = 0 o @titulo = N'   ' (lanza error 50003 y hace ROLLBACK).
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
    --quita espacios en blanco a la izquierda y a la derecha.
    -- Así, si alguien manda '   ' (solo espacios), al limpiarlo queda '' y también es rechazado.
        IF @titulo IS NULL OR LTRIM(RTRIM(@titulo)) = N''
            THROW 50003, 'El parámetro @titulo es obligatorio.', 1;

        IF @formato IS NULL OR LTRIM(RTRIM(@formato)) = N''
            THROW 50003, 'El parámetro @formato es obligatorio.', 1;

        IF @nombreAutor IS NULL OR LTRIM(RTRIM(@nombreAutor)) = N''
            THROW 50003, 'El parámetro @nombreAutor es obligatorio.', 1;

        IF @numCopia IS NULL OR @numCopia <= 0
            THROW 50003, 'El parámetro @numCopia debe ser mayor que 0.', 1;

        IF @anioPublicacion IS NULL OR @anioPublicacion < 1450 OR @anioPublicacion > YEAR(GETDATE()) + 1
            THROW 50003, 'El parámetro @anioPublicacion está fuera de un rango válido.', 1;

        SET @titulo = LTRIM(RTRIM(@titulo));
        SET @formato = LTRIM(RTRIM(@formato));
        SET @nombreAutor = LTRIM(RTRIM(@nombreAutor));

        BEGIN TRANSACTION;

        DECLARE @idEjemplar INT, @idRecurso INT, @idAutor INT;

        INSERT INTO dbo.Ejemplares (numCopia, estadoEjemplar)
        VALUES (@numCopia, N'En existencia');
        SET @idEjemplar = CAST(SCOPE_IDENTITY() AS INT);

        -- Tanto MaterialesComplementarios como Tesis permiten 1 renovación
        INSERT INTO dbo.Recursos (titulo, formato, cantidadRenovaciones, añoPublicacion, idEjemplar_FK)
        VALUES (@titulo, @formato, 1, @anioPublicacion, @idEjemplar);
        SET @idRecurso = CAST(SCOPE_IDENTITY() AS INT);

        IF @esTesis = 1
            INSERT INTO dbo.Tesis (idRecurso_FK) VALUES (@idRecurso);
        ELSE
            INSERT INTO dbo.MaterialesComplementarios (idRecurso_FK) VALUES (@idRecurso);

        SELECT @idAutor = idAutores FROM dbo.Autores WHERE NombreAutor = @nombreAutor;
        IF @idAutor IS NULL
        BEGIN
            INSERT INTO dbo.Autores (NombreAutor) VALUES (@nombreAutor);
            SET @idAutor = CAST(SCOPE_IDENTITY() AS INT);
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