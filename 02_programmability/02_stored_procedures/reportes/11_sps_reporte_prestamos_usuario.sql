USE BibliotecaFEI;
GO
/* Procedimiento: dbo.sps_reporte_prestamos_usuario
Objetivo: Préstamos por usuario; definir filtros y tratamiento de usuarios sin préstamos.
Autor: [Completar] | Requerimientos/RN: [Completar]
Parámetros, tipos y valores permitidos: TODO
Resultado/columnas o identificador de salida: TODO
Validaciones, errores y permisos requeridos: TODO
Prueba válida, frontera e inválida: TODO
*/

-- Requisito oficial: Historial y conteo de préstamos por usuario.
-- TODO: JOIN, agregaciones y GROUP BY/HAVING según corresponda.

CREATE OR ALTER PROCEDURE dbo.sps_reporte_prestamos_usuario
    @matricula VARCHAR(20) = NULL,
    @incluirSinPrestamos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF @matricula IS NOT NULL AND LTRIM(RTRIM(@matricula)) = ''
        BEGIN
            THROW 50011, 'El parámetro @matricula no puede estar vacío o contener solo espacios.', 1;
        END;

        SELECT
            u.matricula,                                      -- Ajusta al nombre exacto en tu tabla de usuarios
            u.nombreCompleto,                                 -- Ajusta al nombre exacto en tu tabla de usuarios
            COUNT(p.idPrestamo) AS totalPrestamos,            -- Ajusta al PK de préstamos (evita contar NULLs del LEFT JOIN)
            MAX(p.fechaPrestamo) AS ultimoPrestamo,           -- Ajusta a la columna de fecha en préstamos
            CASE
                WHEN COUNT(p.idPrestamo) = 0 THEN 'Sin préstamos'
                ELSE 'Con préstamos'
            END AS estadoHistorial
        FROM dbo.Usuarios AS u                                -- Ajusta al nombre real de la tabla de usuarios
        LEFT JOIN dbo.Prestamos AS p                          -- Ajusta al nombre real de la tabla de préstamos
            ON p.matricula_FK = u.matricula                   -- Ajusta a la columna FK hacia usuarios
        WHERE (@matricula IS NULL OR u.matricula = @matricula)
        GROUP BY
            u.matricula,
            u.nombreCompleto
        HAVING (@incluirSinPrestamos = 1 OR COUNT(p.idPrestamo) > 0)
        ORDER BY
            totalPrestamos DESC,
            u.matricula ASC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() >= 50000
            THROW;

        DECLARE @MensajeError NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @Severidad INT = ERROR_SEVERITY();
        DECLARE @Estado INT = ERROR_STATE();
        RAISERROR (@MensajeError, @Severidad, @Estado);
    END CATCH
END;
GO