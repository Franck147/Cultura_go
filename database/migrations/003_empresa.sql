-- =============================================================================
-- Cultura Fit · 003 · Empresa, sucursales, seguridad (RBAC), cajas y dispositivos
-- =============================================================================

CREATE TABLE empresas (
    id               uuid PRIMARY KEY DEFAULT uuid_v7(),
    ruc              char(11) CHECK (ruc IS NULL OR fn_ruc_valido(ruc)),
    razon_social     text NOT NULL,
    nombre_comercial text NOT NULL,
    rubro            text,
    descripcion      text,
    logo_url         text,
    pais             char(2) NOT NULL DEFAULT 'PE',
    moneda           char(3) NOT NULL DEFAULT 'PEN',
    simbolo_moneda   varchar(4) NOT NULL DEFAULT 'S/',
    zona_horaria     text NOT NULL DEFAULT 'America/Lima',
    whatsapp         varchar(20),
    email            citext,
    sitio_web        text,
    direccion_fiscal text,
    ubigeo           char(6) REFERENCES ubigeos (codigo),
    activo           boolean NOT NULL DEFAULT true,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    deleted_at       timestamptz
);
CREATE UNIQUE INDEX ux_empresas_ruc ON empresas (ruc) WHERE ruc IS NOT NULL AND deleted_at IS NULL;

CREATE TABLE suscripciones (
    id                    uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id            uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    plan_id               uuid NOT NULL REFERENCES planes (id),
    estado                varchar(15) NOT NULL DEFAULT 'PRUEBA'
        CHECK (estado IN ('PRUEBA', 'ACTIVA', 'VENCIDA', 'SUSPENDIDA', 'CANCELADA')),
    inicio                date NOT NULL DEFAULT current_date,
    fin                   date,
    renovacion_automatica boolean NOT NULL DEFAULT true,
    precio                numeric(10, 2) NOT NULL DEFAULT 0,
    observaciones         text,
    created_at            timestamptz NOT NULL DEFAULT now(),
    updated_at            timestamptz NOT NULL DEFAULT now(),
    CHECK (fin IS NULL OR fin >= inicio)
);
CREATE UNIQUE INDEX ux_suscripcion_vigente ON suscripciones (empresa_id) WHERE estado IN ('PRUEBA', 'ACTIVA');

-- Reglas operativas (Módulo 2 · Ajustes). Una fila por empresa.
CREATE TABLE empresa_configuracion (
    id                         uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id                 uuid NOT NULL UNIQUE REFERENCES empresas (id) ON DELETE CASCADE,
    modo_operacion             varchar(10) NOT NULL DEFAULT 'CON_CAJA' CHECK (modo_operacion IN ('CON_CAJA', 'LIBRE')),
    requiere_caja_abierta      boolean NOT NULL DEFAULT true,
    permitir_stock_negativo    boolean NOT NULL DEFAULT false,
    tipo_comprobante_defecto   varchar(10) NOT NULL DEFAULT 'TICKET' CHECK (tipo_comprobante_defecto IN ('TICKET', 'BOLETA', 'FACTURA')),
    usar_nombre_corto          boolean NOT NULL DEFAULT false,
    usar_variantes             boolean NOT NULL DEFAULT true,
    facturador_habilitado      boolean NOT NULL DEFAULT false,
    igv_porcentaje             numeric(5, 2) NOT NULL DEFAULT 18.00 CHECK (igv_porcentaje BETWEEN 0 AND 100),
    icbper_monto               numeric(6, 2) NOT NULL DEFAULT 0.50 CHECK (icbper_monto >= 0),
    monto_boleta_identificar   numeric(10, 2) NOT NULL DEFAULT 700.00,
    dias_alerta_vencimiento    smallint NOT NULL DEFAULT 30 CHECK (dias_alerta_vencimiento >= 0),
    ticket_nota_pie            text,
    ticket_mostrar_terminos    boolean NOT NULL DEFAULT false,
    ticket_terminos            text,
    version_sync               bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at                 timestamptz NOT NULL DEFAULT now(),
    updated_at                 timestamptz NOT NULL DEFAULT now()
);
COMMENT ON COLUMN empresa_configuracion.monto_boleta_identificar IS
    'SUNAT exige identificar al adquiriente en boletas cuyo importe supere este monto.';

-- Credenciales de terceros (APIsPERU, consulta DNI/RUC, WhatsApp, R2).
-- Los secretos se cifran en la aplicación (AES-256-GCM); la clave nunca vive en la BD.
CREATE TABLE empresa_integraciones (
    id                    uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id            uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    proveedor             varchar(30) NOT NULL
        CHECK (proveedor IN ('APISPERU', 'CONSULTA_DOCUMENTOS', 'WHATSAPP', 'CLOUDFLARE_R2')),
    ambiente              varchar(12) NOT NULL DEFAULT 'BETA' CHECK (ambiente IN ('BETA', 'PRODUCCION')),
    credenciales_cifradas bytea,
    configuracion         jsonb NOT NULL DEFAULT '{}',
    activo                boolean NOT NULL DEFAULT true,
    created_at            timestamptz NOT NULL DEFAULT now(),
    updated_at            timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, proveedor)
);

CREATE TABLE sucursales (
    id                           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id                   uuid NOT NULL REFERENCES empresas (id),
    codigo                       varchar(10) NOT NULL,
    nombre                       text NOT NULL,
    codigo_establecimiento_sunat char(4) NOT NULL DEFAULT '0000' CHECK (codigo_establecimiento_sunat ~ '^[0-9]{4}$'),
    direccion                    text,
    ubigeo                       char(6) REFERENCES ubigeos (codigo),
    telefono                     varchar(20),
    email                        citext,
    es_principal                 boolean NOT NULL DEFAULT false,
    activo                       boolean NOT NULL DEFAULT true,
    version_sync                 bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at                   timestamptz NOT NULL DEFAULT now(),
    updated_at                   timestamptz NOT NULL DEFAULT now(),
    deleted_at                   timestamptz,
    UNIQUE (empresa_id, codigo)
);
CREATE UNIQUE INDEX ux_sucursales_principal ON sucursales (empresa_id) WHERE es_principal AND deleted_at IS NULL;
COMMENT ON COLUMN sucursales.codigo_establecimiento_sunat IS
    'Código de establecimiento anexo registrado en SUNAT (0000 = domicilio fiscal). Va en el XML UBL.';

-- -----------------------------------------------------------------------------
-- RBAC por empresa
-- -----------------------------------------------------------------------------
CREATE TABLE roles (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    codigo       varchar(30) NOT NULL CHECK (codigo ~ '^[A-Z0-9_]+$'),
    nombre       text NOT NULL,
    descripcion  text,
    es_sistema   boolean NOT NULL DEFAULT false,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, codigo)
);

CREATE TABLE rol_permisos (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    rol_id       uuid NOT NULL REFERENCES roles (id) ON DELETE CASCADE,
    permiso_id   uuid NOT NULL REFERENCES permisos (id) ON DELETE CASCADE,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (rol_id, permiso_id)
);
CREATE INDEX ix_rol_permisos_permiso ON rol_permisos (permiso_id);

-- Empleado = pertenencia de un usuario a una empresa con un rol y sucursales permitidas
CREATE TABLE empleados (
    id                         uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id                 uuid NOT NULL REFERENCES empresas (id),
    usuario_id                 uuid NOT NULL REFERENCES usuarios (id),
    rol_id                     uuid NOT NULL REFERENCES roles (id),
    codigo                     varchar(20),
    cargo                      text,
    sucursal_predeterminada_id uuid REFERENCES sucursales (id),
    pin_hash                   text,
    es_propietario             boolean NOT NULL DEFAULT false,
    todas_sucursales           boolean NOT NULL DEFAULT false,
    activo                     boolean NOT NULL DEFAULT true,
    version_sync               bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at                 timestamptz NOT NULL DEFAULT now(),
    updated_at                 timestamptz NOT NULL DEFAULT now(),
    deleted_at                 timestamptz,
    UNIQUE (empresa_id, usuario_id)
);
CREATE INDEX ix_empleados_usuario ON empleados (usuario_id) WHERE deleted_at IS NULL;
CREATE INDEX ix_empleados_rol ON empleados (rol_id);
COMMENT ON COLUMN empleados.pin_hash IS 'Hash bcrypt del PIN de 4-6 dígitos para cambio rápido de cajero en el POS (también offline).';

CREATE TABLE empleado_sucursales (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    empleado_id  uuid NOT NULL REFERENCES empleados (id) ON DELETE CASCADE,
    sucursal_id  uuid NOT NULL REFERENCES sucursales (id) ON DELETE CASCADE,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empleado_id, sucursal_id)
);
CREATE INDEX ix_empleado_sucursales_sucursal ON empleado_sucursales (sucursal_id);

-- -----------------------------------------------------------------------------
-- Cajas registradoras, dispositivos POS, impresoras y sesiones
-- -----------------------------------------------------------------------------
CREATE TABLE cajas (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    sucursal_id  uuid NOT NULL REFERENCES sucursales (id),
    codigo       varchar(10) NOT NULL,
    nombre       text NOT NULL,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    deleted_at   timestamptz,
    UNIQUE (sucursal_id, codigo)
);

CREATE TABLE dispositivos (
    id                 uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id         uuid NOT NULL REFERENCES empresas (id),
    sucursal_id        uuid NOT NULL REFERENCES sucursales (id),
    caja_id            uuid REFERENCES cajas (id),
    nombre             text NOT NULL,
    plataforma         varchar(10) NOT NULL CHECK (plataforma IN ('ANDROID', 'IOS', 'WINDOWS', 'MACOS', 'LINUX', 'WEB')),
    identificador      text NOT NULL,
    version_app        varchar(20),
    ultimo_cursor_sync bigint NOT NULL DEFAULT 0,
    ultimo_sync_en     timestamptz,
    activo             boolean NOT NULL DEFAULT true,
    registrado_por     uuid REFERENCES usuarios (id),
    created_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, identificador)
);
CREATE INDEX ix_dispositivos_sucursal ON dispositivos (sucursal_id);

CREATE TABLE impresoras (
    id                   uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id           uuid NOT NULL REFERENCES empresas (id),
    sucursal_id          uuid NOT NULL REFERENCES sucursales (id),
    dispositivo_id       uuid REFERENCES dispositivos (id) ON DELETE CASCADE,
    nombre               text NOT NULL,
    tipo_conexion        varchar(20) NOT NULL
        CHECK (tipo_conexion IN ('BLUETOOTH_BLE', 'BLUETOOTH_SERIAL', 'USB', 'RED', 'SISTEMA')),
    direccion            text,
    ancho_papel_mm       smallint NOT NULL DEFAULT 80 CHECK (ancho_papel_mm IN (58, 80)),
    caracteres_por_linea smallint CHECK (caracteres_por_linea BETWEEN 24 AND 64),
    es_predeterminada    boolean NOT NULL DEFAULT false,
    opciones             jsonb NOT NULL DEFAULT '{"cortar_papel": true, "abrir_gaveta": false, "codepage": "CP850"}',
    activo               boolean NOT NULL DEFAULT true,
    version_sync         bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now(),
    CHECK (tipo_conexion = 'SISTEMA' OR direccion IS NOT NULL)
);
CREATE UNIQUE INDEX ux_impresoras_predeterminada ON impresoras (dispositivo_id) WHERE es_predeterminada AND activo;
COMMENT ON COLUMN impresoras.direccion IS 'MAC Bluetooth, VID:PID USB, IP:puerto o nombre de la impresora del sistema operativo.';

CREATE TABLE sesiones (
    id                 uuid PRIMARY KEY DEFAULT uuid_v7(),
    usuario_id         uuid NOT NULL REFERENCES usuarios (id) ON DELETE CASCADE,
    empresa_id         uuid REFERENCES empresas (id) ON DELETE CASCADE,
    dispositivo_id     uuid REFERENCES dispositivos (id) ON DELETE SET NULL,
    refresh_token_hash text NOT NULL UNIQUE,
    ip                 inet,
    user_agent         text,
    expira_en          timestamptz NOT NULL,
    ultimo_uso_en      timestamptz,
    revocada_en        timestamptz,
    created_at         timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_sesiones_usuario_activas ON sesiones (usuario_id) WHERE revocada_en IS NULL;

-- -----------------------------------------------------------------------------
-- Cuentas de cobro, métodos de pago y series de comprobantes
-- -----------------------------------------------------------------------------
CREATE TABLE cuentas_cobro (
    id                      uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id              uuid NOT NULL REFERENCES empresas (id),
    tipo                    varchar(10) NOT NULL CHECK (tipo IN ('BANCARIA', 'BILLETERA')),
    entidad                 varchar(40) NOT NULL,
    titular                 text NOT NULL,
    numero_cuenta           varchar(30),
    cci                     char(20) CHECK (cci ~ '^[0-9]{20}$'),
    telefono                varchar(20),
    moneda                  char(3) NOT NULL DEFAULT 'PEN',
    qr_url                  text,
    mostrar_en_comprobantes boolean NOT NULL DEFAULT true,
    orden                   smallint NOT NULL DEFAULT 0,
    activo                  boolean NOT NULL DEFAULT true,
    version_sync            bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now(),
    CHECK (tipo <> 'BANCARIA' OR numero_cuenta IS NOT NULL OR cci IS NOT NULL),
    CHECK (tipo <> 'BILLETERA' OR telefono IS NOT NULL)
);

CREATE TABLE metodos_pago (
    id                  uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id          uuid NOT NULL REFERENCES empresas (id),
    codigo              varchar(30) NOT NULL CHECK (codigo ~ '^[A-Z0-9_]+$'),
    nombre              text NOT NULL,
    tipo                varchar(15) NOT NULL CHECK (tipo IN ('EFECTIVO', 'TARJETA', 'BILLETERA', 'TRANSFERENCIA', 'OTRO')),
    requiere_referencia boolean NOT NULL DEFAULT false,
    permite_vuelto      boolean NOT NULL DEFAULT false,
    cuenta_cobro_id     uuid REFERENCES cuentas_cobro (id),
    comision_porcentaje numeric(5, 2) NOT NULL DEFAULT 0 CHECK (comision_porcentaje BETWEEN 0 AND 100),
    es_sistema          boolean NOT NULL DEFAULT false,
    orden               smallint NOT NULL DEFAULT 0,
    activo              boolean NOT NULL DEFAULT true,
    version_sync        bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),
    deleted_at          timestamptz,
    UNIQUE (empresa_id, codigo),
    CHECK (NOT permite_vuelto OR tipo = 'EFECTIVO')
);

CREATE TABLE sucursal_metodos_pago (
    id             uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id     uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    sucursal_id    uuid NOT NULL REFERENCES sucursales (id) ON DELETE CASCADE,
    metodo_pago_id uuid NOT NULL REFERENCES metodos_pago (id) ON DELETE CASCADE,
    habilitado     boolean NOT NULL DEFAULT true,
    version_sync   bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now(),
    UNIQUE (sucursal_id, metodo_pago_id)
);
CREATE INDEX ix_sucursal_metodos_pago_metodo ON sucursal_metodos_pago (metodo_pago_id);

-- Series y correlativos. caja_id liga una serie a una caja/dispositivo para que el
-- POS offline numere localmente sin colisiones (p. ej. B002 solo la usa la Caja 2).
CREATE TABLE series (
    id                 uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id         uuid NOT NULL REFERENCES empresas (id),
    sucursal_id        uuid NOT NULL REFERENCES sucursales (id),
    caja_id            uuid REFERENCES cajas (id),
    tipo_comprobante   varchar(12) NOT NULL
        CHECK (tipo_comprobante IN ('TICKET', 'BOLETA', 'FACTURA', 'NOTA_CREDITO', 'NOTA_DEBITO')),
    codigo_sunat       char(2) GENERATED ALWAYS AS (
        CASE tipo_comprobante
            WHEN 'FACTURA' THEN '01'
            WHEN 'BOLETA' THEN '03'
            WHEN 'NOTA_CREDITO' THEN '07'
            WHEN 'NOTA_DEBITO' THEN '08'
        END) STORED,
    serie              varchar(4) NOT NULL,
    correlativo_actual integer NOT NULL DEFAULT 0 CHECK (correlativo_actual BETWEEN 0 AND 99999999),
    activo             boolean NOT NULL DEFAULT true,
    version_sync       bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, tipo_comprobante, serie),
    CHECK (CASE tipo_comprobante
               WHEN 'FACTURA' THEN serie ~ '^F[A-Z0-9]{3}$'
               WHEN 'BOLETA' THEN serie ~ '^B[A-Z0-9]{3}$'
               WHEN 'TICKET' THEN serie ~ '^[A-Z0-9]{1,4}$'
               ELSE serie ~ '^[FB][A-Z0-9]{3}$'
           END)
);
CREATE INDEX ix_series_sucursal ON series (sucursal_id, tipo_comprobante) WHERE activo;

-- Reserva atómica del siguiente número (la fila queda bloqueada hasta el COMMIT).
CREATE OR REPLACE FUNCTION fn_siguiente_correlativo(p_serie_id uuid) RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE
    v_numero integer;
BEGIN
    UPDATE series
       SET correlativo_actual = correlativo_actual + 1
     WHERE id = p_serie_id AND activo
    RETURNING correlativo_actual INTO v_numero;

    IF v_numero IS NULL THEN
        RAISE EXCEPTION 'Serie % inexistente o inactiva', p_serie_id USING ERRCODE = 'CF003';
    END IF;
    RETURN v_numero;
END;
$$;
