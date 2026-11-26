-- =============================================================================
-- Cultura Fit · 002 · Catálogos globales de plataforma
-- Tablas compartidas por todas las empresas (sin empresa_id).
-- =============================================================================

CREATE TABLE ubigeos (
    codigo       char(6) PRIMARY KEY CHECK (codigo ~ '^[0-9]{6}$'),
    departamento text NOT NULL,
    provincia    text NOT NULL,
    distrito     text NOT NULL
);
CREATE INDEX ix_ubigeos_busqueda ON ubigeos
    USING gin (f_normalizar(distrito || ' ' || provincia || ' ' || departamento) gin_trgm_ops);

-- Catálogo 06: tipos de documento de identidad
CREATE TABLE sunat_tipos_documento (
    codigo      varchar(1) PRIMARY KEY,
    abreviatura varchar(10) NOT NULL,
    descripcion text NOT NULL,
    longitud    smallint
);

-- Catálogo 03: unidades de medida comercial
CREATE TABLE sunat_unidades_medida (
    codigo      varchar(3) PRIMARY KEY,
    descripcion text NOT NULL,
    activo      boolean NOT NULL DEFAULT true
);

-- Catálogo 07: tipo de afectación del IGV (+ tributo del catálogo 05)
CREATE TABLE sunat_afectaciones_igv (
    codigo         char(2) PRIMARY KEY,
    descripcion    text NOT NULL,
    tributo_codigo varchar(4) NOT NULL,
    tributo_nombre varchar(10) NOT NULL,
    es_gravada     boolean NOT NULL
);

-- Catálogos 09 (nota de crédito) y 10 (nota de débito)
CREATE TABLE sunat_motivos_nota (
    tipo_nota   char(2) NOT NULL CHECK (tipo_nota IN ('07', '08')),
    codigo      char(2) NOT NULL,
    descripcion text NOT NULL,
    PRIMARY KEY (tipo_nota, codigo)
);

-- Caché de consultas RENIEC / SUNAT (ahorra créditos del proveedor de API)
CREATE TABLE consultas_documentos (
    tipo_documento       varchar(1)  NOT NULL REFERENCES sunat_tipos_documento (codigo),
    numero               varchar(15) NOT NULL,
    nombre_razon_social  text,
    direccion            text,
    ubigeo               char(6),
    estado_contribuyente text,
    condicion_domicilio  text,
    proveedor            text NOT NULL,
    respuesta            jsonb NOT NULL,
    consultado_en        timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (tipo_documento, numero)
);

-- Planes de suscripción SaaS
CREATE TABLE planes (
    id              uuid PRIMARY KEY DEFAULT uuid_v7(),
    codigo          varchar(30) NOT NULL UNIQUE,
    nombre          text NOT NULL,
    precio_mensual  numeric(10, 2) NOT NULL DEFAULT 0 CHECK (precio_mensual >= 0),
    max_sucursales  smallint CHECK (max_sucursales > 0),
    max_usuarios    smallint CHECK (max_usuarios > 0),
    max_productos   integer CHECK (max_productos > 0),
    caracteristicas jsonb NOT NULL DEFAULT '{}',
    activo          boolean NOT NULL DEFAULT true,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- RBAC: catálogo global de permisos y plantilla de roles base
-- -----------------------------------------------------------------------------
CREATE TABLE permisos (
    id          uuid PRIMARY KEY DEFAULT uuid_v7(),
    codigo      varchar(60) NOT NULL UNIQUE CHECK (codigo ~ '^[a-z_]+(\.[a-z_]+)+$'),
    modulo      varchar(30) NOT NULL,
    accion      varchar(30) NOT NULL,
    descripcion text NOT NULL,
    orden       smallint NOT NULL DEFAULT 0
);
CREATE INDEX ix_permisos_modulo ON permisos (modulo, orden);

CREATE TABLE permisos_rol_base (
    rol_codigo     varchar(30) NOT NULL
        CHECK (rol_codigo IN ('ADMINISTRADOR', 'SUPERVISOR', 'CAJERO', 'ALMACENERO', 'VENDEDOR')),
    permiso_codigo varchar(60) NOT NULL REFERENCES permisos (codigo) ON UPDATE CASCADE ON DELETE CASCADE,
    PRIMARY KEY (rol_codigo, permiso_codigo)
);

-- -----------------------------------------------------------------------------
-- Usuarios (identidad global; un usuario puede pertenecer a varias empresas)
-- -----------------------------------------------------------------------------
CREATE TABLE usuarios (
    id                  uuid PRIMARY KEY DEFAULT uuid_v7(),
    email               citext NOT NULL,
    password_hash       text NOT NULL,
    nombres             text NOT NULL,
    apellidos           text,
    telefono            varchar(20),
    tipo_documento      varchar(1) REFERENCES sunat_tipos_documento (codigo),
    numero_documento    varchar(15),
    avatar_url          text,
    preferencias        jsonb NOT NULL DEFAULT '{"modo_oscuro": false}',
    es_superadmin       boolean NOT NULL DEFAULT false,
    activo              boolean NOT NULL DEFAULT true,
    email_verificado_en timestamptz,
    ultimo_acceso_en    timestamptz,
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),
    deleted_at          timestamptz,
    CHECK (numero_documento IS NULL OR fn_documento_valido(tipo_documento, numero_documento))
);
CREATE UNIQUE INDEX ux_usuarios_email ON usuarios (email) WHERE deleted_at IS NULL;
