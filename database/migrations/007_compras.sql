-- =============================================================================
-- Cultura Fit · 007 · Compras / abastecimiento (preparado para OCR de facturas)
-- Ciclo: BORRADOR -> REGISTRADA (fn_registrar_compra suma stock) -> ANULADA
-- Costos SIN IGV: el IGV de compras es crédito fiscal.
-- =============================================================================

CREATE TABLE compras (
    id                uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    sucursal_id       uuid NOT NULL REFERENCES sucursales (id),
    proveedor_id      uuid REFERENCES proveedores (id),
    tipo_documento    varchar(15) NOT NULL DEFAULT 'FACTURA'
        CHECK (tipo_documento IN ('FACTURA', 'BOLETA', 'NOTA_VENTA', 'GUIA_REMISION', 'SIN_DOCUMENTO')),
    serie             varchar(4),
    numero            varchar(20),
    fecha_emision     date NOT NULL DEFAULT current_date,
    fecha_vencimiento date,
    moneda            char(3) NOT NULL DEFAULT 'PEN',
    tipo_cambio       numeric(10, 4) NOT NULL DEFAULT 1 CHECK (tipo_cambio > 0),
    condicion_pago    varchar(8) NOT NULL DEFAULT 'CONTADO' CHECK (condicion_pago IN ('CONTADO', 'CREDITO')),
    subtotal          numeric(14, 2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
    igv               numeric(14, 2) NOT NULL DEFAULT 0 CHECK (igv >= 0),
    otros_cargos      numeric(14, 2) NOT NULL DEFAULT 0 CHECK (otros_cargos >= 0),
    total             numeric(14, 2) NOT NULL DEFAULT 0 CHECK (total >= 0),
    monto_pagado      numeric(14, 2) NOT NULL DEFAULT 0 CHECK (monto_pagado >= 0),
    estado            varchar(10) NOT NULL DEFAULT 'BORRADOR' CHECK (estado IN ('BORRADOR', 'REGISTRADA', 'ANULADA')),
    origen            varchar(8) NOT NULL DEFAULT 'MANUAL' CHECK (origen IN ('MANUAL', 'ESCANEO', 'OCR')),
    archivo_url       text,
    datos_ocr         jsonb,
    usuario_id        uuid NOT NULL REFERENCES usuarios (id),
    registrada_en     timestamptz,
    anulada_en        timestamptz,
    anulada_por       uuid REFERENCES usuarios (id),
    motivo_anulacion  text,
    observaciones     text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    CHECK (fecha_vencimiento IS NULL OR fecha_vencimiento >= fecha_emision),
    CHECK ((estado = 'ANULADA') = (anulada_en IS NOT NULL))
);
CREATE UNIQUE INDEX ux_compras_documento ON compras (empresa_id, proveedor_id, tipo_documento, serie, numero)
    WHERE estado <> 'ANULADA' AND numero IS NOT NULL;
CREATE INDEX ix_compras_sucursal_fecha ON compras (sucursal_id, fecha_emision DESC);
CREATE INDEX ix_compras_proveedor ON compras (proveedor_id, fecha_emision DESC);
CREATE INDEX ix_compras_por_pagar ON compras (empresa_id) WHERE estado = 'REGISTRADA' AND monto_pagado < total;
COMMENT ON COLUMN compras.datos_ocr IS 'Resultado crudo del OCR/IA (líneas detectadas, confianza) para revisión antes de registrar.';

CREATE TABLE compra_detalles (
    id                    uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id            uuid NOT NULL REFERENCES empresas (id),
    compra_id             uuid NOT NULL REFERENCES compras (id) ON DELETE CASCADE,
    item                  smallint NOT NULL CHECK (item > 0),
    variante_id           uuid NOT NULL REFERENCES producto_variantes (id),
    descripcion           text,
    cantidad              numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    costo_unitario        numeric(18, 6) NOT NULL CHECK (costo_unitario >= 0),
    descuento             numeric(12, 2) NOT NULL DEFAULT 0 CHECK (descuento >= 0),
    subtotal              numeric(14, 2) NOT NULL CHECK (subtotal >= 0),
    igv                   numeric(14, 2) NOT NULL DEFAULT 0 CHECK (igv >= 0),
    total                 numeric(14, 2) NOT NULL CHECK (total >= 0),
    codigo_lote           varchar(40),
    fecha_vencimiento     date,
    lote_id               uuid REFERENCES lotes (id),
    actualizar_costo      boolean NOT NULL DEFAULT true,
    precio_venta_sugerido numeric(12, 2) CHECK (precio_venta_sugerido >= 0),
    created_at            timestamptz NOT NULL DEFAULT now(),
    UNIQUE (compra_id, item)
);
CREATE INDEX ix_compra_detalles_variante ON compra_detalles (variante_id);
COMMENT ON COLUMN compra_detalles.costo_unitario IS 'Costo sin IGV por unidad de la variante comprada (p. ej. por pote). El Kardex lo convierte a unidad base del SKU.';
