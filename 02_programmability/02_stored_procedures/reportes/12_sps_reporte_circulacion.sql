USE BibliotecaFEI;
GO

/* 
Procedimiento: dbo.sps_reporte_circulacion
Objetivo: Circulación de materiales; definir periodo, agrupación por formato de recurso y conteos sin duplicados.
Autor: Domna Xanat Sampieri Hernández
Requerimientos/RN:
  - Generar informe de circulación e inventario de ejemplares por formato de recurso (clasificación).
  - Preagregar existencias de ejemplares y préstamos en CTEs independientes para evitar duplicación de existencias por JOIN.
  - Filtrar préstamos en un rango de fechas especificado.
  - Soportar agrupación dinámica por 'CLASIFICACION', 'MES' o 'CLASIFICACION_MES'.
  - Filtrar el resultado final mediante HAVING basado en el umbral @MinPrestamos.

Parámetros, tipos y valores permitidos:
  - @FechaInicio DATE        : Obligatorio. Fecha inicial del periodo (@FechaInicio <= @FechaFin).
  - @FechaFin DATE           : Obligatorio. Fecha final del periodo (@FechaFin >= @FechaInicio).
  - @Clasificacion VARCHAR(50): Opcional. Nombre del formato/clasificación (e.g., 'Libro', 'Tesis'). NULL = Todos.
  - @Agrupacion VARCHAR(20)   : Opcional. 'CLASIFICACION' (por defecto), 'MES' o 'CLASIFICACION_MES'.
  - @MinPrestamos INT        : Opcional. Número mínimo de préstamos para incluir en reporte (>= 0, por defecto 0).

Resultado/columnas de salida:
  - Periodo                  : Rango de fechas analizado o mes específico ('YYYY-MM').
  - Clasificacion            : Formato/clasificación del recurso.
  - TotalEjemplares          : Conteo total de ejemplares físicos registrados.
  - EjemplaresDisponibles    : Conteo de ejemplares con estadoEjemplar = 'Disponible'.
  - TotalPrestamos           : Cantidad total de registros de préstamo realizados en el periodo.
  - EjemplaresPrestadosUnicos: Cantidad de ejemplares distintos prestados en el periodo.

Validaciones, errores y permisos requeridos:
  - Requiere SET NOCOUNT ON.
  - Valida que @FechaInicio y @FechaFin no sean NULL (Error 50001).
  - Valida que @FechaInicio no sea posterior a @FechaFin (Error 50002).
  - Valida que @MinPrestamos no sea negativo (Error 50003).
  - Valida que @Agrupacion pertenezca a los valores permitidos (Error 50004).
  - Permisos requeridos: EXECUTE sobre el procedimiento para roles de reporte/consulta.

Prueba válida, frontera e inválida:
  - Prueba Válida   : EXEC dbo.sps_reporte_circulacion @FechaInicio = '2026-01-01', @FechaFin = '2026-12-31', @Agrupacion = 'CLASIFICACION', @MinPrestamos = 1;
  - Prueba Frontera : EXEC dbo.sps_reporte_circulacion @FechaInicio = '2026-12-01', @FechaFin = '2026-12-01', @MinPrestamos = 0;
  - Prueba Inválida : EXEC dbo.sps_reporte_circulacion @FechaInicio = '2026-12-31', @FechaFin = '2026-01-01'; -- Lanza THROW 50002
*/

CREATE OR ALTER PROCEDURE dbo.sps_reporte_circulacion
    @FechaInicio   DATE,
    @FechaFin      DATE,
    @Clasificacion VARCHAR(50) = NULL,
    @Agrupacion    VARCHAR(20) = 'CLASIFICACION',
    @MinPrestamos  INT         = 0
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Validaciones
    IF @FechaInicio IS NULL OR @FechaFin IS NULL
        THROW 50001, 'Las fechas @FechaInicio y @FechaFin son obligatorias.', 1;

    IF @FechaInicio > @FechaFin
        THROW 50002, 'La @FechaInicio no puede ser posterior a @FechaFin.', 1;

    IF @MinPrestamos < 0
        THROW 50003, 'El parámetro @MinPrestamos no puede ser negativo.', 1;

    IF @Agrupacion NOT IN ('CLASIFICACION', 'MES', 'CLASIFICACION_MES')
        THROW 50004, 'Parámetro @Agrupacion no válido. Use CLASIFICACION, MES o CLASIFICACION_MES.', 1;

    -- 2. Inventario de ejemplares preagregado por formato/clasificación
    WITH InventarioPorClasificacion AS (
        SELECT
            r.formato AS Clasificacion,
            COUNT(DISTINCT e.idEjemplar) AS TotalEjemplares,
            SUM(CASE WHEN e.estadoEjemplar = 'Disponible' THEN 1 ELSE 0 END) AS EjemplaresDisponibles
        FROM dbo.Recursos AS r
        INNER JOIN dbo.Ejemplares AS e
            ON e.idEjemplar = r.idEjemplar_FK
        WHERE (@Clasificacion IS NULL OR r.formato = @Clasificacion)
        GROUP BY
            r.formato
    ),
    -- 3. Circulación y préstamos en el periodo solicitado
    PrestamosPeriodo AS (
        SELECT
            r.formato AS Clasificacion,
            FORMAT(p.fechaSalida, 'yyyy-MM') AS PeriodoMes,
            COUNT(DISTINCT dp.idDetallePrestamo) AS TotalPrestamos,
            COUNT(DISTINCT dp.idEjemplar_FK)     AS EjemplaresPrestadosUnicos
        FROM dbo.Prestamos AS p
        INNER JOIN dbo.DetallesPrestamos AS dp
            ON dp.idPrestamos_FK = p.idPrestamos
        INNER JOIN dbo.Ejemplares AS e
            ON e.idEjemplar = dp.idEjemplar_FK
        INNER JOIN dbo.Recursos AS r
            ON r.idEjemplar_FK = e.idEjemplar
        WHERE p.fechaSalida >= @FechaInicio
          AND p.fechaSalida < DATEADD(DAY, 1, @FechaFin)
          AND (@Clasificacion IS NULL OR r.formato = @Clasificacion)
        GROUP BY
            r.formato,
            FORMAT(p.fechaSalida, 'yyyy-MM')
    )
    -- 4. Unión final de inventario y circulación
    SELECT
        CASE
            WHEN @Agrupacion = 'CLASIFICACION' THEN CONCAT(CONVERT(VARCHAR(10), @FechaInicio, 23), ' a ', CONVERT(VARCHAR(10), @FechaFin, 23))
            ELSE COALESCE(pp.PeriodoMes, 'Sin movimientos')
        END AS Periodo,
        CASE
            WHEN @Agrupacion = 'MES' THEN 'Todas'
            ELSE inv.Clasificacion
        END AS Clasificacion,
        CASE
            WHEN @Agrupacion = 'MES' THEN SUM(inv.TotalEjemplares)
            ELSE MAX(inv.TotalEjemplares)
        END AS TotalEjemplares,
        CASE
            WHEN @Agrupacion = 'MES' THEN SUM(inv.EjemplaresDisponibles)
            ELSE MAX(inv.EjemplaresDisponibles)
        END AS EjemplaresDisponibles,
        COALESCE(SUM(pp.TotalPrestamos), 0) AS TotalPrestamos,
        COALESCE(SUM(pp.EjemplaresPrestadosUnicos), 0) AS EjemplaresPrestadosUnicos
    FROM InventarioPorClasificacion AS inv
    LEFT JOIN PrestamosPeriodo AS pp
        ON pp.Clasificacion = inv.Clasificacion
    GROUP BY
        CASE
            WHEN @Agrupacion = 'CLASIFICACION' THEN CONCAT(CONVERT(VARCHAR(10), @FechaInicio, 23), ' a ', CONVERT(VARCHAR(10), @FechaFin, 23))
            ELSE COALESCE(pp.PeriodoMes, 'Sin movimientos')
        END,
        CASE
            WHEN @Agrupacion = 'MES' THEN 'Todas'
            ELSE inv.Clasificacion
        END
    HAVING COALESCE(SUM(pp.TotalPrestamos), 0) >= @MinPrestamos
    ORDER BY
        Periodo,
        Clasificacion;
END;
GO