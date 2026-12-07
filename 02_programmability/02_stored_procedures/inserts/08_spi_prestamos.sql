USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_prestamos
Objetivo: Alta de préstamos; validar elegibilidad, disponibilidad, límites, adeudos y plazos.
Autor: [Completar] | Requerimientos/RN: [Completar]
Parámetros, tipos y valores permitidos: TODO
Resultado/columnas o identificador de salida: TODO
Validaciones, errores y permisos requeridos: TODO
Prueba válida, frontera e inválida: TODO
*/

CREATE OR ALTER PROCEDURE dbo.spi_prestamos
    @idPersonaFEI INT,
    @idEjemplar INT,
    @fechaSalida DATE
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        -- RN-01: Verificar que la persona exista en PersonasFEI y no tenga bloqueo activo
        IF NOT EXISTS (SELECT 1 FROM dbo.PersonasFEI WHERE idPersonaFEI = @idPersonaFEI)
            THROW 50010, 'RN-01: La persona no está registrada en PersonasFEI.', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Sanciones s
            INNER JOIN dbo.DetallesPrestamos dp ON s.idDetallePrestamo_FK = dp.idDetallePrestamo
            INNER JOIN dbo.Prestamos p ON dp.idPrestamos_FK = p.idPrestamos
            WHERE p.idPersonaFei_FK = @idPersonaFEI
              AND s.bloqueoSistema = 1
        )
            THROW 50011, 'RN-01: El usuario tiene un bloqueo activo en Sanciones.', 1;

        -- RN-02: Verificar existencia y disponibilidad del ejemplar
        IF NOT EXISTS (
            SELECT 1 FROM dbo.Ejemplares
            WHERE idEjemplar = @idEjemplar AND estadoEjemplar = N'En existencia'
        )
            THROW 50012, 'RN-02: El ejemplar no existe o no está disponible (ya está prestado).', 1;

        -- Determinar categoría y plazo según subtipo (RN-03 y RN-04)
        DECLARE @categoria NVARCHAR(30), @maxPermitido INT, @diasPrestamo INT = 7;

        SELECT
            @categoria = CASE
                WHEN lg.idRecurso_FK IS NOT NULL THEN N'LibrosGenerales'
                WHEN t.idRecurso_FK IS NOT NULL THEN N'Tesis'
                WHEN re.idRecurso_FK IS NOT NULL THEN N'RecursosElectronicos'
                WHEN mc.idRecurso_FK IS NOT NULL THEN N'MaterialesComplementarios'
                WHEN v.idRecurso_FK IS NOT NULL THEN N'Videos'
                WHEN lr.idRecurso_FK IS NOT NULL THEN N'LibrosReferencia'
                WHEN ll.idRecurso_FK IS NOT NULL THEN N'LibrosLiteratura'
            END,
            @maxPermitido = CASE
                WHEN lg.idRecurso_FK IS NOT NULL THEN 4
                WHEN t.idRecurso_FK IS NOT NULL THEN 3
                WHEN re.idRecurso_FK IS NOT NULL THEN 3
                WHEN mc.idRecurso_FK IS NOT NULL THEN 4
                WHEN v.idRecurso_FK IS NOT NULL THEN 2
                WHEN lr.idRecurso_FK IS NOT NULL THEN 2
                WHEN ll.idRecurso_FK IS NOT NULL THEN 3
            END,
            @diasPrestamo = CASE
                WHEN ll.idRecurso_FK IS NOT NULL THEN 45
                ELSE 7
            END
        FROM dbo.Recursos r
        LEFT JOIN dbo.LibrosGenerales lg ON lg.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.Tesis t ON t.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.RecursosElectronicos re ON re.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.MaterialesComplementarios mc ON mc.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.Videos v ON v.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.LibrosReferencia lr ON lr.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.LibrosLiteratura ll ON ll.idRecurso_FK = r.idRecurso
        WHERE r.idEjemplar_FK = @idEjemplar;

        IF @categoria IS NULL
            THROW 50013, 'El ejemplar no está asociado a ningún subtipo de recurso válido.', 1;

        -- RN-03: Contar préstamos activos del usuario en la misma categoría
        DECLARE @activosCategoria INT;
        SELECT @activosCategoria = COUNT(*)
        FROM dbo.DetallesPrestamos dp
        INNER JOIN dbo.Prestamos p ON dp.idPrestamos_FK = p.idPrestamos
        INNER JOIN dbo.Recursos r ON dp.idEjemplar_FK = r.idEjemplar_FK
        LEFT JOIN dbo.LibrosGenerales lg ON lg.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.Tesis t ON t.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.RecursosElectronicos re ON re.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.MaterialesComplementarios mc ON mc.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.Videos v ON v.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.LibrosReferencia lr ON lr.idRecurso_FK = r.idRecurso
        LEFT JOIN dbo.LibrosLiteratura ll ON ll.idRecurso_FK = r.idRecurso
        WHERE p.idPersonaFei_FK = @idPersonaFEI
          AND dp.fechaDevolucion IS NULL
          AND (
                (@categoria = N'LibrosGenerales' AND lg.idRecurso_FK IS NOT NULL) OR
                (@categoria = N'Tesis' AND t.idRecurso_FK IS NOT NULL) OR
                (@categoria = N'RecursosElectronicos' AND re.idRecurso_FK IS NOT NULL) OR
                (@categoria = N'MaterialesComplementarios' AND mc.idRecurso_FK IS NOT NULL) OR
                (@categoria = N'Videos' AND v.idRecurso_FK IS NOT NULL) OR
                (@categoria = N'LibrosReferencia' AND lr.idRecurso_FK IS NOT NULL) OR
                (@categoria = N'LibrosLiteratura' AND ll.idRecurso_FK IS NOT NULL)
              );

        IF @activosCategoria >= @maxPermitido
            THROW 50014, 'RN-03: El usuario alcanzó el límite máximo de préstamos activos en esta categoría.', 1;

        -- Insertar encabezado y detalle (RN-08 se valida por CHECK en Prestamos)
        DECLARE @idPrestamo INT, @fechaLimite DATE = DATEADD(DAY, @diasPrestamo, @fechaSalida);

        INSERT INTO dbo.Prestamos (fechaSalida, idPersonaFei_FK)
        VALUES (@fechaSalida, @idPersonaFEI);
        SET @idPrestamo = SCOPE_IDENTITY();

        INSERT INTO dbo.DetallesPrestamos (fechaDevolucion, fechaLimiteDevolucion, prorrogasUsadas, idEjemplar_FK, idPrestamos_FK)
        VALUES (NULL, @fechaLimite, 0, @idEjemplar, @idPrestamo);

        -- RN-02: Marcar ejemplar como 'No disponible'
        UPDATE dbo.Ejemplares
        SET estadoEjemplar = N'No disponible'
        WHERE idEjemplar = @idEjemplar;

        COMMIT TRANSACTION;
        SELECT @idPrestamo AS idPrestamoCreado, @fechaLimite AS fechaLimiteDevolucion;
    END TRY
    BEGIN CATCH
    --Revisa el contador de transacciones abiertas. Si es mayor que 0, significa que hay una transacción activa sin cerrar.
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    --ROLLBACK TRANSACTION: Cancela y revierte todo lo que se haya insertado, actualizado o borrado dentro de esa transacción desde que inició.
        THROW;
    END CATCH
END
GO