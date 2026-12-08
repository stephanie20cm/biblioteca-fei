USE BibliotecaFEI;
GO

/*
Procedimiento: dbo.spa_fecha_prestamo
Objetivo: Actualizar fecha de préstamo y recalcular plazos/estatus conforme a reglas.
Autor: Domna Xanat Sampieri Hernandez
Requerimientos/RN: 
  -RN-04 (7 días / 45 días literatura)
  -RN-06 ($1.00 MXN/día retraso)
  -RN-08 (ventana 2026-11-15 a 2026-12-15)
  -RN-10 (acceso por SP).

Parámetros, tipos y valores permitidos:
  -@IdPrestamo INT                      : Obligatorio, existente en dbo.Prestamos
  -@NuevaFechaSalida DATE               : Obligatorio, entre '2026-11-15' y '2026-12-15' inclusive
  -@FechaReferenciaSancion DATE = NULL  : Opcional; por defecto fecha actual

Resultado/columnas o identificador de salida:
  -idPrestamos
  -fechaSalidaNueva
  -idDetallePrestamo
  -idEjemplar
  -formato
  -fechaLimiteDevolucion
  -diasAtraso
  -adeudoCalculado
  -estatusPlazo

Validaciones, errores y permisos requeridos:
  -Valida parámetros obligatorios
  -Existencia del préstamo y rango de fechas RN-08 (THROW 50001..50003)
  -Usa transacción con ROLLBACK en CATCH
  -EXECUTE para rol_biblioteca_operacion.

Prueba válida, frontera e inválida:
  -Válida   : @IdPrestamo válido y @NuevaFechaSalida = '2026-11-20'.
  -Frontera : @NuevaFechaSalida = '2026-11-15' o '2026-12-15'.
  -Inválida : @NuevaFechaSalida = '2026-11-14' o @IdPrestamo inexistente.
*/

CREATE OR ALTER PROCEDURE dbo.spa_fecha_prestamo
    @IdPrestamo              INT,
    @NuevaFechaSalida        DATE,
    @FechaReferenciaSancion  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FechaCorte DATE = COALESCE(@FechaReferenciaSancion, CAST(GETDATE() AS DATE));

    -- 1. Validaciones de entrada y reglas de negocio
    IF @IdPrestamo IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Prestamos WHERE idPrestamos = @IdPrestamo)
        THROW 50001, 'El @IdPrestamo indicado es obligatorio y debe existir en dbo.Prestamos.', 1;

    IF @NuevaFechaSalida IS NULL
        THROW 50002, 'El parámetro @NuevaFechaSalida es obligatorio.', 1;

    -- RN-08: Ventana permitida 2026-11-15 a 2026-12-15 (inclusive)
    IF @NuevaFechaSalida < '2026-11-15' OR @NuevaFechaSalida > '2026-12-15'
        THROW 50003, 'RN-08: @NuevaFechaSalida debe estar entre 2026-11-15 y 2026-12-15 (inclusive).', 1;

    BEGIN TRY
        BEGIN TRAN;

        -- 2. Actualizar fecha de salida en Prestamos
        UPDATE dbo.Prestamos
        SET fechaSalida = @NuevaFechaSalida
        WHERE idPrestamos = @IdPrestamo;

        -- 3. Recalcular fechaLimiteDevolucion por detalle según tipo/formato del recurso (RN-04)
        -- 45 días naturales para literatura; 7 días naturales para el resto de recursos.
        ;WITH DetalleConTipo AS (
            SELECT
                dp.idDetallePrestamo,
                dp.fechaDevolucion,
                CASE
                    WHEN ll.idRecurso_FK IS NOT NULL OR LOWER(LTRIM(RTRIM(r.formato))) LIKE '%literatura%'
                        THEN 45
                    ELSE 7
                END AS DiasPlazo
            FROM dbo.DetallesPrestamos AS dp
            INNER JOIN dbo.Ejemplares AS e
                ON e.idEjemplar = dp.idEjemplar_FK
            LEFT JOIN dbo.Recursos AS r
                ON r.idEjemplar_FK = e.idEjemplar
            LEFT JOIN dbo.LibrosLiteratura AS ll
                ON ll.idRecurso_FK = r.idRecurso
            WHERE dp.idPrestamos_FK = @IdPrestamo
        )
        UPDATE dp
        SET dp.fechaLimiteDevolucion = DATEADD(DAY, dct.DiasPlazo, @NuevaFechaSalida)
        FROM dbo.DetallesPrestamos AS dp
        INNER JOIN DetalleConTipo AS dct
            ON dct.idDetallePrestamo = dp.idDetallePrestamo;

        -- 4. Recalcular sanciones por retraso ($1.00 MXN por día natural vencido - RN-06)
        ;WITH CalculoAtraso AS (
            SELECT
                dp.idDetallePrestamo,
                CASE
                    WHEN dp.fechaDevolucion IS NOT NULL AND dp.fechaDevolucion <= dp.fechaLimiteDevolucion THEN 0
                    WHEN dp.fechaDevolucion IS NOT NULL AND dp.fechaDevolucion > dp.fechaLimiteDevolucion
                        THEN DATEDIFF(DAY, dp.fechaLimiteDevolucion, dp.fechaDevolucion)
                    WHEN dp.fechaDevolucion IS NULL AND @FechaCorte > dp.fechaLimiteDevolucion
                        THEN DATEDIFF(DAY, dp.fechaLimiteDevolucion, @FechaCorte)
                    ELSE 0
                END AS DiasAtraso
            FROM dbo.DetallesPrestamos AS dp
            WHERE dp.idPrestamos_FK = @IdPrestamo
        )
        UPDATE s
        SET
            s.adeudo = ca.DiasAtraso * 1, -- $1.00 MXN por día de retraso (RN-06)
            s.bloqueoSistema = CASE WHEN ca.DiasAtraso > 0 THEN 1 ELSE 0 END,
            s.fechaBloqueo = CASE
                WHEN ca.DiasAtraso > 0 THEN COALESCE(s.fechaBloqueo, @FechaCorte)
                ELSE NULL
            END
        FROM dbo.Sanciones AS s
        INNER JOIN CalculoAtraso AS ca
            ON ca.idDetallePrestamo = s.idDetallePrestamo_FK;

        COMMIT TRAN;

        -- 5. Devolver resultado actualizado
        SELECT
            p.idPrestamos,
            p.fechaSalida AS fechaSalidaNueva,
            dp.idDetallePrestamo,
            dp.idEjemplar_FK AS idEjemplar,
            r.formato,
            dp.fechaLimiteDevolucion,
            dp.fechaDevolucion,
            CASE
                WHEN dp.fechaDevolucion IS NOT NULL AND dp.fechaDevolucion <= dp.fechaLimiteDevolucion THEN 0
                WHEN dp.fechaDevolucion IS NOT NULL AND dp.fechaDevolucion > dp.fechaLimiteDevolucion
                    THEN DATEDIFF(DAY, dp.fechaLimiteDevolucion, dp.fechaDevolucion)
                WHEN dp.fechaDevolucion IS NULL AND @FechaCorte > dp.fechaLimiteDevolucion
                    THEN DATEDIFF(DAY, dp.fechaLimiteDevolucion, @FechaCorte)
                ELSE 0
            END AS diasAtraso,
            COALESCE(s.adeudo, 0) AS adeudoCalculado,
            CASE
                WHEN dp.fechaDevolucion IS NOT NULL THEN 'Devuelto'
                WHEN @FechaCorte > dp.fechaLimiteDevolucion THEN 'Vencido / Con multa'
                ELSE 'A tiempo'
            END AS estatusPlazo
        FROM dbo.Prestamos AS p
        INNER JOIN dbo.DetallesPrestamos AS dp
            ON dp.idPrestamos_FK = p.idPrestamos
        INNER JOIN dbo.Ejemplares AS e
            ON e.idEjemplar = dp.idEjemplar_FK
        LEFT JOIN dbo.Recursos AS r
            ON r.idEjemplar_FK = e.idEjemplar
        LEFT JOIN dbo.Sanciones AS s
            ON s.idDetallePrestamo_FK = dp.idDetallePrestamo
        WHERE p.idPrestamos = @IdPrestamo
        ORDER BY dp.idDetallePrestamo;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        THROW;
    END CATCH;
END;
GO

-- Ejemplo de invocación para el notebook:
-- EXEC dbo.spa_fecha_prestamo @IdPrestamo = 1, @NuevaFechaSalida = '2026-11-20';