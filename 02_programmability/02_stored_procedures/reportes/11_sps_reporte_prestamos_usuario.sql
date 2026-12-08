USE BibliotecaFEI;
GO
/* Procedimiento: dbo.sps_reporte_prestamos_usuario
Objetivo: Préstamos por usuario; definir filtros y tratamiento de usuarios sin préstamos.
Autor: Stephanie Cruz Murrieta | Requerimientos/RN: RN-01, RN-03, RN-04, RN-08, RN-09, RN-10
Parámetros, tipos y valores permitidos:
  @identificador VARCHAR(20) = NULL (opcional; si se envía no debe ser vacío ni solo espacios; admite idMatricula o idMaestro)
  @incluirSinPrestamos BIT = 1 (1 = incluye usuarios sin préstamos; 0 = solo usuarios con préstamos)
Resultado/columnas o identificador de salida:
  idPersonaFEI, claveUsuario, tipoUsuario, nombre, correo,
  totalTransaccionesPrestamo, totalEjemplaresPrestados, ejemplaresActivos,
  ultimoPrestamo, estadoHistorial
Validaciones, errores y permisos requeridos:
  Valida @identificador no vacío/espacios (THROW 50011); manejo de errores con TRY...CATCH;
  permiso EXECUTE asignado según RN-10 (usrBiblioteca y roles autorizados)
Prueba válida, frontera e inválida:
  Válida: EXEC dbo.sps_reporte_prestamos_usuario @incluirSinPrestamos = 1;
  Frontera: EXEC dbo.sps_reporte_prestamos_usuario @identificador = NULL, @incluirSinPrestamos = 0;
  Inválida: EXEC dbo.sps_reporte_prestamos_usuario @identificador = '   '; (lanza error 50011)
*/

-- Requisito oficial: Historial y conteo de préstamos por usuario.
CREATE OR ALTER PROCEDURE dbo.sps_reporte_prestamos_usuario
    @identificador VARCHAR(20) = NULL,
    @incluirSinPrestamos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF @identificador IS NOT NULL AND LTRIM(RTRIM(@identificador)) = ''
        BEGIN;
            THROW 50011, 'El parámetro @identificador no puede estar vacío o contener solo espacios.', 1;
        END;

        SELECT
            pf.idPersonaFEI,
            COALESCE(e.idMatricula, m.idMaestro) AS claveUsuario,
            CASE
                WHEN e.idMatricula IS NOT NULL THEN 'Estudiante'
                WHEN m.idMaestro IS NOT NULL THEN 'Maestro'
                ELSE 'Sin rol asignado'
            END AS tipoUsuario,
            pf.nombre,
            pf.correo,
            COUNT(DISTINCT p.idPrestamos) AS totalTransaccionesPrestamo,
            COUNT(dp.idDetallePrestamo) AS totalEjemplaresPrestados,
            SUM(CASE WHEN dp.idDetallePrestamo IS NOT NULL AND dp.fechaDevolucion IS NULL THEN 1 ELSE 0 END) AS ejemplaresActivos,
            MAX(p.fechaSalida) AS ultimoPrestamo,
            CASE
                WHEN COUNT(DISTINCT p.idPrestamos) = 0 THEN 'Sin préstamos'
                ELSE 'Con préstamos'
            END AS estadoHistorial
        FROM dbo.PersonasFEI AS pf
        LEFT JOIN dbo.Estudiantes AS e
            ON e.idPersonaFEI_FK = pf.idPersonaFEI
        LEFT JOIN dbo.Maestro AS m
            ON m.idPersonaFEI_FK = pf.idPersonaFEI
        LEFT JOIN dbo.Prestamos AS p
            ON p.idPersonaFei_FK = pf.idPersonaFEI
        LEFT JOIN dbo.DetallesPrestamos AS dp
            ON dp.idPrestamos_FK = p.idPrestamos
        WHERE (
            @identificador IS NULL
            OR e.idMatricula = @identificador
            OR m.idMaestro = @identificador
        )
        GROUP BY
            pf.idPersonaFEI,
            e.idMatricula,
            m.idMaestro,
            pf.nombre,
            pf.correo
        HAVING (@incluirSinPrestamos = 1 OR COUNT(DISTINCT p.idPrestamos) > 0)
        ORDER BY
            totalTransaccionesPrestamo DESC,
            claveUsuario ASC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() >= 50000
            THROW;

        DECLARE @MensajeError NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @Severidad INT = ERROR_SEVERITY();
        DECLARE @Estado INT = ERROR_STATE();
        RAISERROR (@MensajeError, @Severidad, @Estado);
    END CATCH;
END;
GO