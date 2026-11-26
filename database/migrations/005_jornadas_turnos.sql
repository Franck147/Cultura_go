-- =============================================================================
-- Cultura Fit · 005 · Jornadas (apertura/cierre diario por sucursal) y turnos
-- de caja (arqueo por cajero)
-- =============================================================================

CREATE TABLE jornadas (
    id              uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id      uuid NOT NULL REFERENCES empresas (id),
    sucursal_id     uuid NOT NULL REFERENCES sucursales (id),
    fecha_operacion date NOT NULL,
    estado          varchar(8) NOT NULL DEFAULT 'ABIERTA' CHECK (estado IN ('ABIERTA', 'CERRADA')),
    monto_inicial   numeric(12, 2) NOT NULL DEFAULT 0 CHECK (monto_inicial >= 0),
    abierta_por     uuid NOT NULL REFERENCES usuarios (id),
    abierta_en      timestamptz NOT NULL DEFAULT now(),
    cerrada_por     uuid REFERENCES usuarios (id),
    cerrada_en      timestamptz,
    duracion        interval GENERATED ALWAYS AS (cerrada_en - abierta_en) STORED,
    cantidad_ventas integer,
    total_ventas    numeric(14, 2),
    total_ingresos  numeric(14, 2),
    total_egresos   numeric(14, 2),
    observaciones   text,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    CHECK ((estado = 'CERRADA') = (cerrada_en IS NOT NULL)),
    CHECK (cerrada_en IS NULL OR cerrada_en >= abierta_en)
);
CREATE UNIQUE INDEX ux_jornadas_abierta ON jornadas (sucursal_id) WHERE estado = 'ABIERTA';
CREATE INDEX ix_jornadas_sucursal_fecha ON jornadas (sucursal_id, fecha_operacion DESC);
COMMENT ON COLUMN jornadas.total_ventas IS 'Consolidado al cerrar (fn_cerrar_jornada). Mientras está abierta se calcula en v_jornadas_resumen.';

CREATE TABLE turnos_caja (
    id                    uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id            uuid NOT NULL REFERENCES empresas (id),
    sucursal_id           uuid NOT NULL REFERENCES sucursales (id),
    caja_id               uuid NOT NULL REFERENCES cajas (id),
    jornada_id            uuid REFERENCES jornadas (id),
    dispositivo_id        uuid REFERENCES dispositivos (id),
    estado                varchar(8) NOT NULL DEFAULT 'ABIERTO' CHECK (estado IN ('ABIERTO', 'CERRADO')),
    monto_inicial         numeric(12, 2) NOT NULL DEFAULT 0 CHECK (monto_inicial >= 0),
    abierto_por           uuid NOT NULL REFERENCES usuarios (id),
    abierto_en            timestamptz NOT NULL DEFAULT now(),
    cerrado_por           uuid REFERENCES usuarios (id),
    cerrado_en            timestamptz,
    tipo_cierre           varchar(10) CHECK (tipo_cierre IN ('CIEGO', 'DECLARADO')),
    monto_final           numeric(12, 2) CHECK (monto_final >= 0),
    monto_esperado        numeric(12, 2),
    diferencia            numeric(12, 2) GENERATED ALWAYS AS (monto_final - monto_esperado) STORED,
    conteo_denominaciones jsonb,
    observaciones         text,
    created_at            timestamptz NOT NULL DEFAULT now(),
    updated_at            timestamptz NOT NULL DEFAULT now(),
    CHECK ((estado = 'CERRADO') = (cerrado_en IS NOT NULL)),
    CHECK (estado = 'ABIERTO' OR (monto_final IS NOT NULL AND monto_esperado IS NOT NULL AND tipo_cierre IS NOT NULL)),
    CHECK (cerrado_en IS NULL OR cerrado_en >= abierto_en)
);
CREATE UNIQUE INDEX ux_turnos_abierto_por_caja ON turnos_caja (caja_id) WHERE estado = 'ABIERTO';
CREATE INDEX ix_turnos_jornada ON turnos_caja (jornada_id);
CREATE INDEX ix_turnos_sucursal_fecha ON turnos_caja (sucursal_id, abierto_en DESC);
COMMENT ON COLUMN turnos_caja.monto_final IS 'Efectivo contado por el cajero. En cierre CIEGO el cajero no ve el esperado antes de declarar.';
COMMENT ON COLUMN turnos_caja.conteo_denominaciones IS 'Conteo por billete/moneda, p. ej. {"200": 1, "50": 4, "0.50": 6}.';

-- Arqueo por método de pago al cierre del turno
CREATE TABLE turno_arqueos (
    id              uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id      uuid NOT NULL REFERENCES empresas (id),
    turno_id        uuid NOT NULL REFERENCES turnos_caja (id) ON DELETE CASCADE,
    metodo_pago_id  uuid NOT NULL REFERENCES metodos_pago (id),
    monto_esperado  numeric(12, 2) NOT NULL,
    monto_declarado numeric(12, 2) NOT NULL,
    diferencia      numeric(12, 2) GENERATED ALWAYS AS (monto_declarado - monto_esperado) STORED,
    created_at      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (turno_id, metodo_pago_id)
);

-- Conceptos para ingresos/egresos manuales (caja chica, gastos, retiros...)
CREATE TABLE conceptos_caja (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    tipo         varchar(7) NOT NULL CHECK (tipo IN ('INGRESO', 'EGRESO')),
    codigo       varchar(30) CHECK (codigo ~ '^[A-Z0-9_]+$'),
    nombre       text NOT NULL,
    es_sistema   boolean NOT NULL DEFAULT false,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    deleted_at   timestamptz
);
CREATE UNIQUE INDEX ux_conceptos_caja_nombre ON conceptos_caja (empresa_id, tipo, f_normalizar(nombre)) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX ux_conceptos_caja_codigo ON conceptos_caja (empresa_id, codigo) WHERE codigo IS NOT NULL;
