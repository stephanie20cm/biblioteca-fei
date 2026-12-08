USE BibliotecaFEI;
GO

/*
Procedimiento: dbo.sps_reporte_adeudos_alumnos
Objetivo: Adeudos de alumnos; definir corte, saldo y tratamiento de sanciones pagadas.
Autor: Domna Xanat Sampieri Hernandez
Requerimientos/RN:
  - Auditar multas y adeudos por alumno a una fecha de corte (@FechaCorte).
  - Distinguir entre saldo pendiente de pago y sanciones ya pagadas/saldadas (adeudo = 0 y sin bloqueo activo) sin perder el historial auditado.
  - Evitar duplicación de montos mediante agregaciones limpias y filtrar alumnos por adeudo mínimo o estado de bloqueo usando HAVING.

Parámetros, tipos y valores permitidos:
  - @FechaCorte DATE           : Obligatorio. Fecha límite de auditoría (no futura o según regla de negocio; no NULL).
  - @Matricula NVARCHAR(9)     : Opcional. Filtra un alumno específico (idMatricula). NULL = todos los alumnos.
  - @IncluirSaldados BIT       : Opcional. 0 = solo alumnos con saldo pendiente o bloqueo activo; 1 = incluye alumnos con historial ya saldado (por defecto 0).
  - @SaldoMinimo INT           : Opcional. Umbral mínimo de saldo pendiente para filtrar en HAVING (>= 0, por defecto 0).

Resultado/columnas de salida:
  - FechaCorte                 : Fecha de corte aplicada en la auditoría.
  - idMatricula                : Matrícula del estudiante.
  - NombreAlumno               : Nombre completo en dbo.PersonasFEI.
  - Carrera                    : Clave/código de carrera del estudiante.
  - Semestre                   : Semestre actual del estudiante.
  - TotalSanciones             : Cantidad de registros de sanción asociados al alumno.
  - MontoPagadoOSaldado        : Suma de multas ya saldadas/pagadas (adeudo = 0).
  - SaldoPendiente             : Suma de adeudo pendiente (adeudo > 0).
  - TieneBloqueoActivo         : 'Sí' si bloqueoSistema = 1 en alguna sanción, 'No' en caso contrario.

Validaciones, errores y permisos requeridos:
  - Requiere SET NOCOUNT ON.
  - Valida que @FechaCorte no sea NULL (Error 50001).
  - Valida que @SaldoMinimo no sea negativo (Error 50002).
  - Valida que @IncluirSaldados no sea NULL (Error 50003).
  - Permisos requeridos: EXECUTE sobre dbo.sps_reporte_adeudos_alumnos para roles de auditoría/administración.

Prueba válida, frontera e inválida:
  - Prueba Válida   : EXEC dbo.sps_reporte_adeudos_alumnos @FechaCorte = '2026-12-07', @IncluirSaldados = 0, @SaldoMinimo = 1;
  - Prueba Frontera : EXEC dbo.sps_reporte_adeudos_alumnos @FechaCorte = '2026-12-07', @IncluirSaldados = 1, @SaldoMinimo = 0;
  - Prueba Inválida : EXEC dbo.sps_reporte_adeudos_alumnos @FechaCorte = '2026-12-07', @SaldoMinimo = -50; -- Lanza THROW 50002
*/

CREATE OR ALTER PROCEDURE dbo.sps_reporte_adeudos_alumnos
    @FechaCorte      DATE,
    @Matricula       NVARCHAR(9) = NULL,
    @IncluirSaldados BIT         = 0,
    @SaldoMinimo     INT         = 0
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Validaciones
    IF @FechaCorte IS NULL
        THROW 50001, 'El parámetro @FechaCorte es obligatorio.', 1;

    IF @SaldoMinimo < 0
        THROW 50002, 'El parámetro @SaldoMinimo no puede ser negativo.', 1;

    IF @IncluirSaldados IS NULL
        THROW 50003, 'El parámetro @IncluirSaldados no puede ser NULL.', 1;

    -- 2. Auditoría de sanciones por alumno hasta la fecha de corte
    ;WITH SancionesAlumno AS (
        SELECT
            est.idMatricula,
            per.nombre AS NombreAlumno,
            est.carrera,
            est.semestre,
            s.idSancion,
            s.adeudo,
            s.bloqueoSistema,
            s.fechaBloqueo,
            dp.fechaDevolucion
        FROM dbo.Estudiantes AS est
        INNER JOIN dbo.PersonasFEI AS per
            ON per.idPersonaFEI = est.idPersonaFEI_FK
        INNER JOIN dbo.Prestamos AS p
            ON p.idPersonaFei_FK = per.idPersonaFEI
        INNER JOIN dbo.DetallesPrestamos AS dp
            ON dp.idPrestamos_FK = p.idPrestamos
        INNER JOIN dbo.Sanciones AS s
            ON s.idDetallePrestamo_FK = dp.idDetallePrestamo
        WHERE (@Matricula IS NULL OR est.idMatricula = @Matricula)
          AND (s.fechaBloqueo IS NULL OR s.fechaBloqueo < DATEADD(DAY, 1, @FechaCorte))
          AND p.fechaSalida < DATEADD(DAY, 1, @FechaCorte)
    )
    SELECT
        @FechaCorte AS FechaCorte,
        sa.idMatricula,
        sa.NombreAlumno,
        sa.carrera AS Carrera,
        sa.semestre AS Semestre,
        COUNT(DISTINCT sa.idSancion) AS TotalSanciones,
        -- Sanciones consideradas saldadas/pagadas: sin adeudo pendiente y sin bloqueo activo
        SUM(
            CASE
                WHEN sa.adeudo = 0 AND sa.bloqueoSistema = 0 THEN 1
                ELSE 0
            END
        ) AS SancionesSaldadas,
        -- Saldo pendiente de cobro
        SUM(
            CASE
                WHEN sa.adeudo > 0 THEN sa.adeudo
                ELSE 0
            END
        ) AS SaldoPendiente,
        CASE
            WHEN MAX(CAST(sa.bloqueoSistema AS INT)) = 1 THEN 'Sí'
            ELSE 'No'
        END AS TieneBloqueoActivo
    FROM SancionesAlumno AS sa
    GROUP BY
        sa.idMatricula,
        sa.NombreAlumno,
        sa.carrera,
        sa.semestre
    HAVING
        SUM(CASE WHEN sa.adeudo > 0 THEN sa.adeudo ELSE 0 END) >= @SaldoMinimo
        AND (
            @IncluirSaldados = 1
            OR SUM(CASE WHEN sa.adeudo > 0 THEN sa.adeudo ELSE 0 END) > 0
            OR MAX(CAST(sa.bloqueoSistema AS INT)) = 1
        )
    ORDER BY
        SaldoPendiente DESC,
        sa.idMatricula;
END;
GO