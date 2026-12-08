USE BibliotecaFEI;
GO
SELECT object_id('dbo.sps_reporte_adeudos_alumnos') AS ID_Procedimiento;

/* ============================================================================
   PERMISOS SOBRE PROCEDIMIENTOS Y PRUEBAS EFECTIVAS (EXECUTE AS USER / REVERT)
   - Aclaración: usrBiblioteca, usrAlumno y usrDocente son USUARIOS de BD
     asociados a roles de BD; no se incluyen contraseñas en el repositorio.
   - Si ocurre un error dentro del bloque, siempre se ejecuta REVERT para no
     dejar la sesión suplantada.
   ============================================================================ */

-- 1. Conceder/denegar EXECUTE únicamente en procedimientos autorizados
IF OBJECT_ID(N'dbo.sps_reporte_circulacion', N'P') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.sps_reporte_circulacion TO [rol_biblioteca_operacion], [rol_docente_consulta];
    DENY EXECUTE ON OBJECT::dbo.sps_reporte_circulacion TO [rol_alumno_consulta];
END
ELSE
    PRINT 'Aviso: dbo.sps_reporte_circulacion no existe aún; créalo antes de ejecutar esta sección.';

IF OBJECT_ID(N'dbo.sps_reporte_adeudos_alumnos', N'P') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.sps_reporte_adeudos_alumnos TO [rol_biblioteca_operacion];
    DENY EXECUTE ON OBJECT::dbo.sps_reporte_adeudos_alumnos TO [rol_alumno_consulta], [rol_docente_consulta];
END
ELSE
    PRINT 'Aviso: dbo.sps_reporte_adeudos_alumnos no existe aún; créalo antes de ejecutar esta sección.';
GO

-- 2. Pruebas efectivas por perfil (positivas y negativas con REVERT garantizado)

-- 2.1 usrBiblioteca: positiva (SP circulación y SP adeudos) y negativa (SELECT directo en tabla)
BEGIN TRY
    EXECUTE AS USER = N'usrBiblioteca';
        EXEC dbo.sps_reporte_circulacion @FechaInicio = '2026-11-15', @FechaFin = '2026-12-15';
        EXEC dbo.sps_reporte_adeudos_alumnos @FechaCorte = '2026-12-07';
    REVERT;
    PRINT 'OK usrBiblioteca (positiva): ejecución de SPs permitida.';
END TRY
BEGIN CATCH
    IF (SELECT USER_NAME()) <> N'dbo' REVERT;
    THROW;
END CATCH;
GO

BEGIN TRY
    EXECUTE AS USER = N'usrBiblioteca';
        SELECT TOP (1) * FROM dbo.Sanciones;
    REVERT;
    THROW 50100, 'Fallo de seguridad: usrBiblioteca no debería tener SELECT directo en tablas.', 1;
END TRY
BEGIN CATCH
    IF (SELECT USER_NAME()) <> N'dbo' REVERT;
    IF ERROR_NUMBER() = 50100 THROW;
    PRINT 'OK usrBiblioteca (negativa): SELECT directo denegado -> ' + ERROR_MESSAGE();
END CATCH;
GO

-- 2.2 usrAlumno: negativa (no puede ejecutar SP circulación ni SP adeudos)
BEGIN TRY
    EXECUTE AS USER = N'usrAlumno';
        EXEC dbo.sps_reporte_circulacion @FechaInicio = '2026-11-15', @FechaFin = '2026-12-15';
    REVERT;
    THROW 50101, 'Fallo de seguridad: usrAlumno no debería ejecutar sps_reporte_circulacion.', 1;
END TRY
BEGIN CATCH
    IF (SELECT USER_NAME()) <> N'dbo' REVERT;
    IF ERROR_NUMBER() = 50101 THROW;
    PRINT 'OK usrAlumno (negativa): EXECUTE en sps_reporte_circulacion denegado -> ' + ERROR_MESSAGE();
END CATCH;
GO

BEGIN TRY
    EXECUTE AS USER = N'usrAlumno';
        EXEC dbo.sps_reporte_adeudos_alumnos @FechaCorte = '2026-12-07';
    REVERT;
    THROW 50102, 'Fallo de seguridad: usrAlumno no debería ejecutar sps_reporte_adeudos_alumnos.', 1;
END TRY
BEGIN CATCH
    IF (SELECT USER_NAME()) <> N'dbo' REVERT;
    IF ERROR_NUMBER() = 50102 THROW;
    PRINT 'OK usrAlumno (negativa): EXECUTE en sps_reporte_adeudos_alumnos denegado -> ' + ERROR_MESSAGE();
END CATCH;
GO

-- 2.3 usrDocente: positiva (SP circulación) y negativa (SP adeudos)
BEGIN TRY
    EXECUTE AS USER = N'usrDocente';
        EXEC dbo.sps_reporte_circulacion @FechaInicio = '2026-11-15', @FechaFin = '2026-12-15';
    REVERT;
    PRINT 'OK usrDocente (positiva): EXECUTE en sps_reporte_circulacion permitido.';
END TRY
BEGIN CATCH
    IF (SELECT USER_NAME()) <> N'dbo' REVERT;
    THROW;
END CATCH;
GO

BEGIN TRY
    EXECUTE AS USER = N'usrDocente';
        EXEC dbo.sps_reporte_adeudos_alumnos @FechaCorte = '2026-12-07';
    REVERT;
    THROW 50103, 'Fallo de seguridad: usrDocente no debería ejecutar sps_reporte_adeudos_alumnos.', 1;
END TRY
BEGIN CATCH
    IF (SELECT USER_NAME()) <> N'dbo' REVERT;
    IF ERROR_NUMBER() = 50103 THROW;
    PRINT 'OK usrDocente (negativa): EXECUTE en sps_reporte_adeudos_alumnos denegado -> ' + ERROR_MESSAGE();
END CATCH;
GO
