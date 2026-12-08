USE BibliotecaFEI;
GO
/* TODO: crear tablas según el modelo normalizado y el diccionario.
1. Crear catálogos independientes antes que tablas con FK.
2. Tablas: plural PascalCase. Referencias: sufijo _FK.
3. Declarar PK, FK nombradas, NOT NULL, UNIQUE y CHECK pertinentes.
4. Justificar tipos, longitudes, precisión, valores predeterminados e índices.
5. Crear tablas puente para las relaciones que correspondan.
6. Verificar coincidencia con diagramas y probar cada restricción.
No se incluyen entidades resueltas: el diseño corresponde al equipo.
*/

-- Obligatorio: atributos camelCase, iniciando con minúscula.

/* 1. ENTIDADES BASE INDEPENDIENTES*/

CREATE TABLE dbo.Autores (
    idAutores INT IDENTITY(1,1) NOT NULL,
    nombreAutor NVARCHAR(100) NOT NULL,

    CONSTRAINT PK_Autores PRIMARY KEY CLUSTERED (idAutores)
);
GO

CREATE TABLE dbo.PersonasFEI (
    idPersonaFEI INT IDENTITY(1,1) NOT NULL,
    nombre NVARCHAR(100) NOT NULL,
    correo NVARCHAR(100) NOT NULL,

    CONSTRAINT PK_PersonasFEI PRIMARY KEY CLUSTERED (idPersonaFEI),
    CONSTRAINT UQ_PersonasFEI_correo UNIQUE (correo)
);
GO

CREATE TABLE dbo.Ejemplares (
    idEjemplar INT IDENTITY(1,1) NOT NULL,
    numCopia INT NOT NULL,
    estadoEjemplar NVARCHAR(50) NOT NULL
        CONSTRAINT DF_Ejemplares_estadoEjemplar DEFAULT (N'En existencia'),

    CONSTRAINT PK_Ejemplares PRIMARY KEY CLUSTERED (idEjemplar),
    CONSTRAINT CK_Ejemplares_numCopia CHECK (numCopia > 0),
    CONSTRAINT CK_Ejemplares_estadoEjemplar CHECK (
        estadoEjemplar IN (N'En existencia', N'No disponible')
    )
);
GO

/* 2. SUBTIPOS DE PERSONASFEI Y ENTIDAD RECURSOS */

CREATE TABLE dbo.Estudiantes (
    idMatricula NVARCHAR(9) NOT NULL,
    carrera NVARCHAR(100) NOT NULL,
    semestre INT NOT NULL,
    idPersonaFEI_FK INT NOT NULL,

    CONSTRAINT PK_Estudiantes PRIMARY KEY CLUSTERED (idMatricula),
    CONSTRAINT UQ_Estudiantes_idPersonaFEI_FK UNIQUE (idPersonaFEI_FK),
    CONSTRAINT FK_Estudiantes_PersonasFEI FOREIGN KEY (idPersonaFEI_FK)
        REFERENCES dbo.PersonasFEI (idPersonaFEI),
    CONSTRAINT CK_Estudiantes_semestre CHECK (semestre > 0)
);
GO

CREATE TABLE dbo.Maestro (
    idMaestro NVARCHAR(5) NOT NULL,
    area NVARCHAR(50) NOT NULL,
    idPersonaFEI_FK INT NOT NULL,

    CONSTRAINT PK_Maestro PRIMARY KEY CLUSTERED (idMaestro),
    CONSTRAINT UQ_Maestro_idPersonaFEI_FK UNIQUE (idPersonaFEI_FK),
    CONSTRAINT FK_Maestro_PersonasFEI FOREIGN KEY (idPersonaFEI_FK)
        REFERENCES dbo.PersonasFEI (idPersonaFEI)
);
GO

CREATE TABLE dbo.Recursos (
    idRecurso INT IDENTITY(1,1) NOT NULL,
    titulo NVARCHAR(50) NOT NULL,
    formato NVARCHAR(20) NOT NULL,
    cantidadRenovaciones TINYINT NOT NULL
        CONSTRAINT DF_Recursos_cantidadRenovaciones DEFAULT (0),
    añoPublicacion INT NOT NULL,
    idEjemplar_FK INT NOT NULL,

    CONSTRAINT PK_Recursos PRIMARY KEY CLUSTERED (idRecurso),
    CONSTRAINT FK_Recursos_Ejemplares FOREIGN KEY (idEjemplar_FK)
        REFERENCES dbo.Ejemplares (idEjemplar),
    CONSTRAINT CK_Recursos_cantidadRenovaciones CHECK (cantidadRenovaciones IN (0, 1)),
    CONSTRAINT CK_Recursos_anioPublicacion CHECK (
        añoPublicacion >= 1450 AND añoPublicacion <= YEAR(GETDATE()) + 1
    )
);
GO

/* 3. TABLA PUENTE Y SUBTIPOS DE RECURSOS */

CREATE TABLE dbo.AutoresRecursos (
    idAutoresRecursos INT IDENTITY(1,1) NOT NULL,
    idAutores_FK INT NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_AutoresRecursos PRIMARY KEY CLUSTERED (idAutoresRecursos),
    CONSTRAINT UQ_AutoresRecursos_autor_recurso UNIQUE (idAutores_FK, idRecurso_FK),
    CONSTRAINT FK_AutoresRecursos_Autores FOREIGN KEY (idAutores_FK)
        REFERENCES dbo.Autores (idAutores),
    CONSTRAINT FK_AutoresRecursos_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso)
);
GO

CREATE TABLE dbo.Tesis (
    idItem INT IDENTITY(1,1) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_Tesis PRIMARY KEY CLUSTERED (idItem),
    CONSTRAINT UQ_Tesis_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_Tesis_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso)
);
GO

CREATE TABLE dbo.Videos (
    idVideo INT IDENTITY(1,1) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_Videos PRIMARY KEY CLUSTERED (idVideo),
    CONSTRAINT UQ_Videos_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_Videos_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso)
);
GO

CREATE TABLE dbo.MaterialesComplementarios (
    idMaterialComplementario INT IDENTITY(1,1) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_MaterialesComplementarios PRIMARY KEY CLUSTERED (idMaterialComplementario),
    CONSTRAINT UQ_MaterialesComplementarios_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_MaterialesComplementarios_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso)
);
GO

CREATE TABLE dbo.RecursosElectronicos (
    idRecursoElectronico INT IDENTITY(1,1) NOT NULL,
    link NVARCHAR(150) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_RecursosElectronicos PRIMARY KEY CLUSTERED (idRecursoElectronico),
    CONSTRAINT UQ_RecursosElectronicos_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_RecursosElectronicos_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso)
);
GO

CREATE TABLE dbo.LibrosLiteratura (
    ISBN NVARCHAR(20) NOT NULL,
    edicion INT NOT NULL,
    editorial NVARCHAR(50) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_LibrosLiteratura PRIMARY KEY CLUSTERED (ISBN),
    CONSTRAINT UQ_LibrosLiteratura_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_LibrosLiteratura_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso),
    CONSTRAINT CK_LibrosLiteratura_edicion CHECK (edicion > 0)
);
GO

CREATE TABLE dbo.LibrosGenerales (
    ISBN NVARCHAR(20) NOT NULL,
    edicion INT NOT NULL,
    editorial NVARCHAR(50) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_LibrosGenerales PRIMARY KEY CLUSTERED (ISBN),
    CONSTRAINT UQ_LibrosGenerales_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_LibrosGenerales_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso),
    CONSTRAINT CK_LibrosGenerales_edicion CHECK (edicion > 0)
);
GO

CREATE TABLE dbo.LibrosReferencia (
    ISBN NVARCHAR(20) NOT NULL,
    edicion INT NOT NULL,
    editorial NVARCHAR(50) NOT NULL,
    idRecurso_FK INT NOT NULL,

    CONSTRAINT PK_LibrosReferencia PRIMARY KEY CLUSTERED (ISBN),
    CONSTRAINT UQ_LibrosReferencia_idRecurso_FK UNIQUE (idRecurso_FK),
    CONSTRAINT FK_LibrosReferencia_Recursos FOREIGN KEY (idRecurso_FK)
        REFERENCES dbo.Recursos (idRecurso),
    CONSTRAINT CK_LibrosReferencia_edicion CHECK (edicion > 0)
);
GO

/* 4. PRÉSTAMOS, DETALLES Y SANCIONES */

CREATE TABLE dbo.Prestamos (
    idPrestamos INT IDENTITY(1,1) NOT NULL,
    fechaSalida DATE NOT NULL,
    idPersonaFei_FK INT NOT NULL,

    CONSTRAINT PK_Prestamos PRIMARY KEY CLUSTERED (idPrestamos),
    CONSTRAINT FK_Prestamos_PersonasFEI FOREIGN KEY (idPersonaFei_FK)
        REFERENCES dbo.PersonasFEI (idPersonaFEI),
    CONSTRAINT CK_Prestamos_fechaSalida_RN08 CHECK (
        fechaSalida >= '2026-11-15' AND fechaSalida <= '2026-12-15'
    )
);
GO

CREATE TABLE dbo.DetallesPrestamos (
    idDetallePrestamo INT IDENTITY(1,1) NOT NULL,
    fechaDevolucion DATE NULL,
    fechaLimiteDevolucion DATE NOT NULL,
    prorrogasUsadas TINYINT NOT NULL
        CONSTRAINT DF_DetallesPrestamos_prorrogasUsadas DEFAULT (0),
    idEjemplar_FK INT NOT NULL,
    idPrestamos_FK INT NOT NULL,

    CONSTRAINT PK_DetallesPrestamos PRIMARY KEY CLUSTERED (idDetallePrestamo),
    CONSTRAINT FK_DetallesPrestamos_Ejemplares FOREIGN KEY (idEjemplar_FK)
        REFERENCES dbo.Ejemplares (idEjemplar),
    CONSTRAINT FK_DetallesPrestamos_Prestamos FOREIGN KEY (idPrestamos_FK)
        REFERENCES dbo.Prestamos (idPrestamos),
    CONSTRAINT CK_DetallesPrestamos_prorrogasUsadas CHECK (prorrogasUsadas IN (0, 1))
);
GO

CREATE TABLE dbo.Sanciones (
    idSancion INT IDENTITY(1,1) NOT NULL,
    adeudo INT NOT NULL
        CONSTRAINT DF_Sanciones_adeudo DEFAULT (0),
    bloqueoSistema BIT NOT NULL
        CONSTRAINT DF_Sanciones_bloqueoSistema DEFAULT (0),
    fechaBloqueo DATE NULL,
    idDetallePrestamo_FK INT NOT NULL,

    CONSTRAINT PK_Sanciones PRIMARY KEY CLUSTERED (idSancion),
    CONSTRAINT UQ_Sanciones_idDetallePrestamo_FK UNIQUE (idDetallePrestamo_FK),
    CONSTRAINT FK_Sanciones_DetallesPrestamos FOREIGN KEY (idDetallePrestamo_FK)
        REFERENCES dbo.DetallesPrestamos (idDetallePrestamo),
    CONSTRAINT CK_Sanciones_adeudo CHECK (adeudo >= 0),
    CONSTRAINT CK_Sanciones_bloqueoFecha CHECK (
        (bloqueoSistema = 0) OR (bloqueoSistema = 1 AND fechaBloqueo IS NOT NULL)
    )
);
GO

/* 5. ÍNDICES ADICIONALES
Crea índices no agrupados (NONCLUSTERED INDEX) sobre las columnas de llave foránea (_FK) de las tablas en SQL Server.*/

CREATE NONCLUSTERED INDEX IX_Estudiantes_idPersonaFEI_FK
ON dbo.Estudiantes (idPersonaFEI_FK);
CREATE NONCLUSTERED INDEX IX_Maestro_idPersonaFEI_FK
ON dbo.Maestro (idPersonaFEI_FK);
CREATE NONCLUSTERED INDEX IX_Recursos_idEjemplar_FK
ON dbo.Recursos (idEjemplar_FK);
CREATE NONCLUSTERED INDEX IX_AutoresRecursos_idAutores_FK
ON dbo.AutoresRecursos (idAutores_FK);
CREATE NONCLUSTERED INDEX IX_AutoresRecursos_idRecurso_FK
ON dbo.AutoresRecursos (idRecurso_FK);
CREATE NONCLUSTERED INDEX IX_Prestamos_idPersonaFei_FK
ON dbo.Prestamos (idPersonaFei_FK);
CREATE NONCLUSTERED INDEX IX_DetallesPrestamos_idEjemplar_FK
ON dbo.DetallesPrestamos (idEjemplar_FK);
CREATE NONCLUSTERED INDEX IX_DetallesPrestamos_idPrestamos_FK
ON dbo.DetallesPrestamos (idPrestamos_FK);
GO