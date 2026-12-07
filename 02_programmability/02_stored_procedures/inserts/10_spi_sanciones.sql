USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_sanciones
Objetivo: Alta de sanciones; calcular o validar importe, causa y restricciones.
Autor: [Completar] | Requerimientos/RN: [Completar]
Parámetros, tipos y valores permitidos: TODO
Resultado/columnas o identificador de salida: TODO
Validaciones, errores y permisos requeridos: TODO
Prueba válida, frontera e inválida: TODO
*/

CREATE OR ALTER PROCEDURE dbo.spi_sanciones
    @idDetallePrestamo INT,
    @fechaCorte DATE,
    @diasUmbralBloqueo INT = 5 -- Ajusta si tu docente definió un umbral específico
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @fechaLimite DATE, @fechaDev DATE;
        SELECT @fechaLimite = fechaLimiteDevolucion, @fechaDev = fechaDevolucion
        FROM dbo.DetallesPrestamos
        WHERE idDetallePrestamo = @idDetallePrestamo;

        IF @fechaLimite IS NULL
            THROW 50020, 'El detalle de préstamo especificado no existe.', 1;

        DECLARE @fechaReferencia DATE = ISNULL(@fechaDev, @fechaCorte);
        DECLARE @diasRetraso INT = DATEDIFF(DAY, @fechaLimite, @fechaReferencia);

        -- RN-06: Si no hay retraso, no se genera sanción ni adeudo
        IF @diasRetraso <= 0
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0 AS diasRetraso, 0 AS adeudoMXN, CAST(0 AS BIT) AS bloqueoSistema;
            RETURN;
        END

        -- RN-06 y RN-07: $1.00 MXN por día natural de retraso y bloqueo si supera umbral
        DECLARE @adeudo INT = @diasRetraso * 1;
        DECLARE @bloquear BIT = CASE WHEN @diasRetraso >= @diasUmbralBloqueo THEN 1 ELSE 0 END;
        DECLARE @fechaBloqueo DATE = CASE WHEN @bloquear = 1 THEN @fechaReferencia ELSE NULL END;

        IF EXISTS (SELECT 1 FROM dbo.Sanciones WHERE idDetallePrestamo_FK = @idDetallePrestamo)
        BEGIN
            UPDATE dbo.Sanciones
            SET adeudo = @adeudo,
                bloqueoSistema = @bloquear,
                fechaBloqueo = ISNULL(fechaBloqueo, @fechaBloqueo)
            WHERE idDetallePrestamo_FK = @idDetallePrestamo;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.Sanciones (adeudo, bloqueoSistema, fechaBloqueo, idDetallePrestamo_FK)
            VALUES (@adeudo, @bloquear, @fechaBloqueo, @idDetallePrestamo);
        END

        COMMIT TRANSACTION;
        SELECT @diasRetraso AS diasRetraso, @adeudo AS adeudoMXN, @bloquear AS bloqueoSistema, @fechaBloqueo AS fechaBloqueo;
    END TRY
    BEGIN CATCH
    --Revisa el contador de transacciones abiertas. Si es mayor que 0, significa que hay una transacción activa sin cerrar.
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    --ROLLBACK TRANSACTION: Cancela y revierte todo lo que se haya insertado, actualizado o borrado dentro de esa transacción desde que inició.
        THROW;
    END CATCH
END
GO