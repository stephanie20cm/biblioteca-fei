USE BibliotecaFEI;
GO
/* Procedimiento: dbo.spi_sanciones
Objetivo: Alta de sanciones; calcular o validar importe, causa y restricciones.
Autor: Stephanie Cruz Murrieta | Requerimientos/RN: RN-06, RN-07, RN-10
Parámetros, tipos y valores permitidos:
  @idDetallePrestamo INT (obligatorio, > 0 y existente en DetallesPrestamos)
  @fechaCorte DATE (obligatorio, fecha de evaluación/corte)
  @diasUmbralBloqueo INT = 5 (obligatorio, > 0; umbral de días de retraso para bloqueo)
Resultado/columnas o identificador de salida:
  Devuelve una fila con diasRetraso, adeudoMXN, bloqueoSistema y fechaBloqueo (sin fechaBloqueo cuando no hay retraso).
Validaciones, errores y permisos requeridos:
  Valida parámetros y existencia del detalle de préstamo (THROW 50020, 50021);
  revierte transacción si @@TRANCOUNT > 0; requiere permiso EXECUTE según RN-10.
Prueba válida, frontera e inválida:
  Válida: EXEC dbo.spi_sanciones @idDetallePrestamo = 1, @fechaCorte = '2026-12-06', @diasUmbralBloqueo = 5;
  Frontera: @diasRetraso = 0 (sin sanción/adeudo) o @diasRetraso = @diasUmbralBloqueo (activa bloqueo).
  Inválida: @idDetallePrestamo inexistente o @diasUmbralBloqueo <= 0 (lanza error y hace ROLLBACK).
*/

CREATE OR ALTER PROCEDURE dbo.spi_sanciones
    @idDetallePrestamo INT,
    @fechaCorte DATE,
    @diasUmbralBloqueo INT = 5 -- Ajusta si tu docente definió un umbral específico
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        -- Valida parámetros de entrada antes de abrir la transacción
        IF @idDetallePrestamo IS NULL OR @idDetallePrestamo <= 0
            THROW 50021, 'El parámetro @idDetallePrestamo debe ser un identificador válido.', 1;

        IF @fechaCorte IS NULL
            THROW 50021, 'El parámetro @fechaCorte es obligatorio.', 1;

        IF @diasUmbralBloqueo IS NULL OR @diasUmbralBloqueo <= 0
            THROW 50021, 'El parámetro @diasUmbralBloqueo debe ser mayor que 0.', 1;

        BEGIN TRANSACTION;

        -- Obtiene la fecha límite y la fecha real de devolución (si ya fue devuelto)
        DECLARE @fechaLimite DATE, @fechaDev DATE;
        SELECT @fechaLimite = fechaLimiteDevolucion, @fechaDev = fechaDevolucion
        FROM dbo.DetallesPrestamos
        WHERE idDetallePrestamo = @idDetallePrestamo;

        IF @fechaLimite IS NULL
            THROW 50020, 'El detalle de préstamo especificado no existe.', 1;

        -- Usa la fecha de devolución si existe; de lo contrario evalúa contra @fechaCorte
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

        -- Inserta o actualiza la sanción asociada al detalle de préstamo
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