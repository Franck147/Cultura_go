-- =============================================================================
-- Cultura Fit · 010 · Facturación electrónica SUNAT (vía APIsPERU) y WhatsApp
-- =============================================================================

-- Comprobante electrónico emitido: 01 Factura, 03 Boleta, 07 NC, 08 ND.
-- `payload` guarda exactamente lo enviado al proveedor (documento autocontenido).
CREATE TABLE comprobantes_electronicos (
    id                       uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id               uuid NOT NULL REFERENCES empresas (id),
    sucursal_id              uuid NOT NULL REFERENCES sucursales (id),
    venta_id                 uuid REFERENCES ventas (id),
    devolucion_id            uuid REFERENCES devoluciones (id),
    comprobante_ref_id       uuid REFERENCES comprobantes_electronicos (id),
    tipo_documento           char(2) NOT NULL CHECK (tipo_documento IN ('01', '03', '07', '08')),
    serie_id                 uuid NOT NULL REFERENCES series (id),
    serie                    varchar(4) NOT NULL,
    numero                   integer NOT NULL CHECK (numero BETWEEN 1 AND 99999999),
    fecha_emision            timestamptz NOT NULL,
    moneda                   char(3) NOT NULL DEFAULT 'PEN',
    cliente_tipo_documento   varchar(1) NOT NULL REFERENCES sunat_tipos_documento (codigo),
    cliente_numero_documento varchar(15) NOT NULL,
    cliente_razon_social     text NOT NULL,
    cliente_direccion        text,
    forma_pago               varchar(7) NOT NULL DEFAULT 'Contado' CHECK (forma_pago IN ('Contado', 'Credito')),
    op_gravadas              numeric(14, 2) NOT NULL DEFAULT 0,
    op_exoneradas            numeric(14, 2) NOT NULL DEFAULT 0,
    op_inafectas             numeric(14, 2) NOT NULL DEFAULT 0,
    op_gratuitas             numeric(14, 2) NOT NULL DEFAULT 0,
    igv                      numeric(14, 2) NOT NULL DEFAULT 0,
    icbper                   numeric(14, 2) NOT NULL DEFAULT 0,
    total                    numeric(14, 2) NOT NULL CHECK (total >= 0),
    motivo_codigo            char(2),
    motivo_descripcion       text,
    estado                   varchar(12) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE', 'ENVIADO', 'ACEPTADO', 'OBSERVADO', 'RECHAZADO', 'ERROR', 'POR_ANULAR', 'ANULADO')),
    envio_via                varchar(8) NOT NULL DEFAULT 'DIRECTO' CHECK (envio_via IN ('DIRECTO', 'RESUMEN')),
    hash                     text,
    xml_url                  text,
    cdr_url                  text,
    pdf_url                  text,
    sunat_codigo             varchar(10),
    sunat_mensaje            text,
    sunat_observaciones      jsonb,
    payload                  jsonb NOT NULL,
    intentos                 smallint NOT NULL DEFAULT 0,
    proximo_intento_en       timestamptz,
    enviado_en               timestamptz,
    aceptado_en              timestamptz,
    anulado_en               timestamptz,
    usuario_id               uuid REFERENCES usuarios (id),
    created_at               timestamptz NOT NULL DEFAULT now(),
    updated_at               timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, tipo_documento, serie, numero),
    CHECK (tipo_documento NOT IN ('01', '03') OR venta_id IS NOT NULL),
    CHECK (tipo_documento NOT IN ('07', '08') OR (comprobante_ref_id IS NOT NULL AND motivo_codigo IS NOT NULL)),
    CHECK (tipo_documento <> '01' OR cliente_tipo_documento = '6'),
    CHECK (substr(serie, 1, 1) = CASE tipo_documento WHEN '01' THEN 'F' WHEN '03' THEN 'B' ELSE substr(serie, 1, 1) END)
);
CREATE UNIQUE INDEX ux_comprobantes_venta ON comprobantes_electronicos (venta_id) WHERE tipo_documento IN ('01', '03');
CREATE INDEX ix_comprobantes_fecha ON comprobantes_electronicos (empresa_id, fecha_emision DESC);
CREATE INDEX ix_comprobantes_cola ON comprobantes_electronicos (proximo_intento_en NULLS FIRST)
    WHERE estado IN ('PENDIENTE', 'ERROR', 'POR_ANULAR');
CREATE INDEX ix_comprobantes_ref ON comprobantes_electronicos (comprobante_ref_id) WHERE comprobante_ref_id IS NOT NULL;
CREATE INDEX ix_comprobantes_devolucion ON comprobantes_electronicos (devolucion_id) WHERE devolucion_id IS NOT NULL;

-- Bitácora de cada intento de envío (reporte "errores de envío")
CREATE TABLE comprobante_envios (
    id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    comprobante_id uuid NOT NULL REFERENCES comprobantes_electronicos (id) ON DELETE CASCADE,
    intento        smallint NOT NULL,
    endpoint       text,
    http_status    smallint,
    exito          boolean NOT NULL,
    sunat_codigo   varchar(10),
    mensaje        text,
    respuesta      jsonb,
    duracion_ms    integer,
    created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_comprobante_envios_comprobante ON comprobante_envios (comprobante_id, intento);
CREATE INDEX ix_comprobante_envios_fallidos ON comprobante_envios (created_at DESC) WHERE NOT exito;

-- Resumen diario de boletas (RC) y comunicación de baja de facturas (RA)
CREATE TABLE sunat_resumenes (
    id               uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id       uuid NOT NULL REFERENCES empresas (id),
    tipo             char(2) NOT NULL CHECK (tipo IN ('RC', 'RA')),
    fecha_referencia date NOT NULL,
    fecha_generacion date NOT NULL DEFAULT current_date,
    correlativo      smallint NOT NULL CHECK (correlativo > 0),
    identificador    varchar(30) GENERATED ALWAYS AS (
        tipo || '-'
        || ((extract(year FROM fecha_generacion) * 10000
             + extract(month FROM fecha_generacion) * 100
             + extract(day FROM fecha_generacion))::int)::text
        || '-' || correlativo::text) STORED,
    ticket           varchar(60),
    estado           varchar(12) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE', 'ENVIADO', 'ACEPTADO', 'RECHAZADO', 'ERROR')),
    sunat_codigo     varchar(10),
    sunat_mensaje    text,
    xml_url          text,
    cdr_url          text,
    payload          jsonb,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, tipo, fecha_generacion, correlativo)
);

CREATE TABLE sunat_resumen_detalles (
    id             uuid PRIMARY KEY DEFAULT uuid_v7(),
    resumen_id     uuid NOT NULL REFERENCES sunat_resumenes (id) ON DELETE CASCADE,
    comprobante_id uuid NOT NULL REFERENCES comprobantes_electronicos (id),
    estado_item    char(1) NOT NULL CHECK (estado_item IN ('1', '2', '3')),
    motivo         text,
    UNIQUE (resumen_id, comprobante_id)
);
CREATE INDEX ix_sunat_resumen_detalles_comprobante ON sunat_resumen_detalles (comprobante_id);
COMMENT ON COLUMN sunat_resumen_detalles.estado_item IS '1 = adicionar, 2 = modificar, 3 = anular.';

-- Envío de comprobantes (PDF) por WhatsApp
CREATE TABLE envios_whatsapp (
    id                    uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id            uuid NOT NULL REFERENCES empresas (id),
    venta_id              uuid REFERENCES ventas (id),
    comprobante_id        uuid REFERENCES comprobantes_electronicos (id),
    telefono              varchar(20) NOT NULL CHECK (telefono ~ '^\+?[0-9]{9,15}$'),
    plantilla             varchar(60),
    archivo_url           text,
    estado                varchar(10) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE', 'ENVIADO', 'ENTREGADO', 'LEIDO', 'FALLIDO')),
    proveedor_mensaje_id  text,
    error                 text,
    intentos              smallint NOT NULL DEFAULT 0,
    usuario_id            uuid REFERENCES usuarios (id),
    enviado_en            timestamptz,
    created_at            timestamptz NOT NULL DEFAULT now(),
    updated_at            timestamptz NOT NULL DEFAULT now(),
    CHECK (venta_id IS NOT NULL OR comprobante_id IS NOT NULL)
);
CREATE INDEX ix_envios_whatsapp_venta ON envios_whatsapp (venta_id) WHERE venta_id IS NOT NULL;
CREATE INDEX ix_envios_whatsapp_pendientes ON envios_whatsapp (created_at) WHERE estado = 'PENDIENTE';
CREATE UNIQUE INDEX ux_envios_whatsapp_proveedor ON envios_whatsapp (proveedor_mensaje_id) WHERE proveedor_mensaje_id IS NOT NULL;
