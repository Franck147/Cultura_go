-- =============================================================================
-- Cultura Fit · 006 · Ventas (POS y Facturador), pagos mixtos y devoluciones
--
-- Ciclo de vida: BORRADOR -> COMPLETADA -> (ANULADA)
--   1. INSERT ventas (estado BORRADOR) + venta_detalles + venta_pagos
--   2. SELECT fn_confirmar_venta(id)  -> valida, descuenta stock (FEFO) y cierra
-- Una venta COMPLETADA es inmutable salvo pagos (abonos) y anulación.
-- El id lo puede generar el POS offline (UUIDv7) y actúa como llave de idempotencia.
-- =============================================================================

CREATE TABLE ventas (
    id                       uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id               uuid NOT NULL REFERENCES empresas (id),
    sucursal_id              uuid NOT NULL REFERENCES sucursales (id),
    caja_id                  uuid REFERENCES cajas (id),
    turno_caja_id            uuid REFERENCES turnos_caja (id),
    jornada_id               uuid REFERENCES jornadas (id),
    dispositivo_id           uuid REFERENCES dispositivos (id),
    usuario_id               uuid NOT NULL REFERENCES usuarios (id),
    vendedor_id              uuid REFERENCES usuarios (id),
    cliente_id               uuid REFERENCES clientes (id),
    cliente_tipo_documento   varchar(1) REFERENCES sunat_tipos_documento (codigo),
    cliente_numero_documento varchar(15),
    cliente_nombre           text,
    tipo_comprobante         varchar(10) NOT NULL CHECK (tipo_comprobante IN ('TICKET', 'BOLETA', 'FACTURA')),
    serie_id                 uuid REFERENCES series (id),
    serie                    varchar(4),
    numero                   integer CHECK (numero > 0),
    origen                   varchar(12) NOT NULL DEFAULT 'POS' CHECK (origen IN ('POS', 'FACTURADOR', 'WEB', 'API')),
    afecta_inventario        boolean NOT NULL DEFAULT true,
    afecta_caja              boolean NOT NULL DEFAULT true,
    es_offline               boolean NOT NULL DEFAULT false,
    fecha_emision            timestamptz NOT NULL DEFAULT now(),
    fecha_negocio            date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Lima')::date,
    moneda                   char(3) NOT NULL DEFAULT 'PEN',
    igv_porcentaje           numeric(5, 2) NOT NULL DEFAULT 18.00,
    op_gravadas              numeric(14, 2) NOT NULL DEFAULT 0 CHECK (op_gravadas >= 0),
    op_exoneradas            numeric(14, 2) NOT NULL DEFAULT 0 CHECK (op_exoneradas >= 0),
    op_inafectas             numeric(14, 2) NOT NULL DEFAULT 0 CHECK (op_inafectas >= 0),
    descuento_items          numeric(14, 2) NOT NULL DEFAULT 0 CHECK (descuento_items >= 0),
    descuento_global         numeric(14, 2) NOT NULL DEFAULT 0 CHECK (descuento_global >= 0),
    igv                      numeric(14, 2) NOT NULL DEFAULT 0 CHECK (igv >= 0),
    icbper                   numeric(14, 2) NOT NULL DEFAULT 0 CHECK (icbper >= 0),
    redondeo                 numeric(6, 2) NOT NULL DEFAULT 0,
    total                    numeric(14, 2) NOT NULL DEFAULT 0 CHECK (total >= 0),
    total_pagado             numeric(14, 2) NOT NULL DEFAULT 0 CHECK (total_pagado >= 0),
    vuelto                   numeric(14, 2) NOT NULL DEFAULT 0 CHECK (vuelto >= 0),
    saldo_pendiente          numeric(14, 2) GENERATED ALWAYS AS (greatest(total - total_pagado, 0)) STORED,
    estado_pago              varchar(10) GENERATED ALWAYS AS (
        CASE WHEN total_pagado >= total THEN 'PAGADO'
             WHEN total_pagado > 0 THEN 'PARCIAL'
             ELSE 'PENDIENTE' END) STORED,
    estado                   varchar(10) NOT NULL DEFAULT 'BORRADOR' CHECK (estado IN ('BORRADOR', 'COMPLETADA', 'ANULADA')),
    confirmada_en            timestamptz,
    anulada_en               timestamptz,
    anulada_por              uuid REFERENCES usuarios (id),
    motivo_anulacion         text,
    observaciones            text,
    sincronizado_en          timestamptz,
    created_at               timestamptz NOT NULL DEFAULT now(),
    updated_at               timestamptz NOT NULL DEFAULT now(),
    CHECK (tipo_comprobante <> 'FACTURA' OR cliente_tipo_documento = '6'),
    CHECK ((estado = 'ANULADA') = (anulada_en IS NOT NULL)),
    CHECK (serie_id IS NULL OR (serie IS NOT NULL AND numero IS NOT NULL))
);
CREATE UNIQUE INDEX ux_ventas_numeracion ON ventas (serie_id, numero) WHERE serie_id IS NOT NULL;
CREATE INDEX ix_ventas_sucursal_dia ON ventas (sucursal_id, fecha_negocio DESC) INCLUDE (total, estado);
CREATE INDEX ix_ventas_empresa_fecha ON ventas (empresa_id, fecha_emision DESC);
CREATE INDEX ix_ventas_turno ON ventas (turno_caja_id) WHERE turno_caja_id IS NOT NULL;
CREATE INDEX ix_ventas_jornada ON ventas (jornada_id) WHERE jornada_id IS NOT NULL;
CREATE INDEX ix_ventas_cliente ON ventas (cliente_id, fecha_emision DESC) WHERE cliente_id IS NOT NULL;
CREATE INDEX ix_ventas_usuario ON ventas (usuario_id, fecha_negocio);
CREATE INDEX ix_ventas_vendedor ON ventas (vendedor_id, fecha_negocio) WHERE vendedor_id IS NOT NULL;
CREATE INDEX ix_ventas_documento ON ventas (empresa_id, serie, numero);
CREATE INDEX ix_ventas_deuda ON ventas (empresa_id, cliente_id) WHERE saldo_pendiente > 0 AND estado = 'COMPLETADA';
CREATE INDEX ix_ventas_borrador ON ventas (sucursal_id, created_at) WHERE estado = 'BORRADOR';

CREATE TABLE venta_detalles (
    id                uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    venta_id          uuid NOT NULL REFERENCES ventas (id) ON DELETE CASCADE,
    item              smallint NOT NULL CHECK (item > 0),
    variante_id       uuid REFERENCES producto_variantes (id),
    producto_id       uuid REFERENCES productos (id),
    es_producto_libre boolean GENERATED ALWAYS AS (variante_id IS NULL) STORED,
    codigo            varchar(40),
    descripcion       text NOT NULL,
    unidad_medida     varchar(3) NOT NULL DEFAULT 'NIU' REFERENCES sunat_unidades_medida (codigo),
    cantidad          numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    precio_unitario   numeric(12, 4) NOT NULL CHECK (precio_unitario >= 0),
    valor_unitario    numeric(18, 6) NOT NULL CHECK (valor_unitario >= 0),
    descuento         numeric(12, 2) NOT NULL DEFAULT 0 CHECK (descuento >= 0),
    afectacion_igv    char(2) NOT NULL DEFAULT '10' REFERENCES sunat_afectaciones_igv (codigo),
    valor_venta       numeric(14, 2) NOT NULL CHECK (valor_venta >= 0),
    igv               numeric(14, 2) NOT NULL DEFAULT 0 CHECK (igv >= 0),
    icbper            numeric(14, 2) NOT NULL DEFAULT 0 CHECK (icbper >= 0),
    total             numeric(14, 2) NOT NULL CHECK (total >= 0),
    costo_unitario    numeric(18, 6),
    created_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (venta_id, item),
    CHECK (variante_id IS NOT NULL OR producto_id IS NULL)
);
CREATE INDEX ix_venta_detalles_variante ON venta_detalles (variante_id) WHERE variante_id IS NOT NULL;
CREATE INDEX ix_venta_detalles_producto ON venta_detalles (producto_id) WHERE producto_id IS NOT NULL;
COMMENT ON COLUMN venta_detalles.precio_unitario IS 'Precio de venta unitario con IGV (lo que ve el cliente).';
COMMENT ON COLUMN venta_detalles.valor_unitario IS 'Valor unitario sin IGV (UBL: PriceAmount sin impuestos).';
COMMENT ON COLUMN venta_detalles.costo_unitario IS 'Costo promedio aplicado por el Kardex al confirmar la venta (margen por línea).';

CREATE TABLE venta_pagos (
    id             uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id     uuid NOT NULL REFERENCES empresas (id),
    venta_id       uuid NOT NULL REFERENCES ventas (id) ON DELETE CASCADE,
    sucursal_id    uuid NOT NULL REFERENCES sucursales (id),
    metodo_pago_id uuid NOT NULL REFERENCES metodos_pago (id),
    turno_caja_id  uuid REFERENCES turnos_caja (id),
    monto          numeric(12, 2) NOT NULL CHECK (monto > 0),
    monto_recibido numeric(12, 2),
    vuelto         numeric(12, 2) GENERATED ALWAYS AS (greatest(coalesce(monto_recibido, monto) - monto, 0)) STORED,
    referencia     varchar(60),
    usuario_id     uuid NOT NULL REFERENCES usuarios (id),
    fecha          timestamptz NOT NULL DEFAULT now(),
    fecha_negocio  date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Lima')::date,
    created_at     timestamptz NOT NULL DEFAULT now(),
    CHECK (monto_recibido IS NULL OR monto_recibido >= monto)
);
CREATE INDEX ix_venta_pagos_venta ON venta_pagos (venta_id);
CREATE INDEX ix_venta_pagos_turno ON venta_pagos (turno_caja_id, metodo_pago_id) WHERE turno_caja_id IS NOT NULL;
CREATE INDEX ix_venta_pagos_sucursal_dia ON venta_pagos (sucursal_id, fecha_negocio) INCLUDE (metodo_pago_id, monto);
COMMENT ON COLUMN venta_pagos.monto IS 'Importe aplicado a la venta (neto de vuelto). Pago mixto = varias filas.';

-- Devoluciones / anulaciones (respaldo de la Nota de Crédito electrónica si aplica)
CREATE TABLE devoluciones (
    id                  uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id          uuid NOT NULL REFERENCES empresas (id),
    sucursal_id         uuid NOT NULL REFERENCES sucursales (id),
    venta_id            uuid NOT NULL REFERENCES ventas (id),
    turno_caja_id       uuid REFERENCES turnos_caja (id),
    usuario_id          uuid NOT NULL REFERENCES usuarios (id),
    tipo                varchar(20) NOT NULL
        CHECK (tipo IN ('ANULACION', 'DEVOLUCION_TOTAL', 'DEVOLUCION_PARCIAL', 'DESCUENTO')),
    motivo_codigo       char(2),
    motivo              text NOT NULL,
    reintegra_stock     boolean NOT NULL DEFAULT true,
    total               numeric(14, 2) NOT NULL CHECK (total >= 0),
    metodo_reembolso_id uuid REFERENCES metodos_pago (id),
    monto_reembolsado   numeric(14, 2) NOT NULL DEFAULT 0 CHECK (monto_reembolsado >= 0),
    estado              varchar(10) NOT NULL DEFAULT 'REGISTRADA' CHECK (estado IN ('REGISTRADA', 'ANULADA')),
    fecha               timestamptz NOT NULL DEFAULT now(),
    fecha_negocio       date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Lima')::date,
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),
    CHECK (monto_reembolsado <= total)
);
CREATE INDEX ix_devoluciones_venta ON devoluciones (venta_id);
CREATE INDEX ix_devoluciones_sucursal_dia ON devoluciones (sucursal_id, fecha_negocio);

CREATE TABLE devolucion_detalles (
    id               uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id       uuid NOT NULL REFERENCES empresas (id),
    devolucion_id    uuid NOT NULL REFERENCES devoluciones (id) ON DELETE CASCADE,
    venta_detalle_id uuid NOT NULL REFERENCES venta_detalles (id),
    cantidad         numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    monto            numeric(14, 2) NOT NULL CHECK (monto >= 0),
    reintegra_stock  boolean NOT NULL DEFAULT true,
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (devolucion_id, venta_detalle_id)
);
CREATE INDEX ix_devolucion_detalles_venta_detalle ON devolucion_detalles (venta_detalle_id);

-- -----------------------------------------------------------------------------
-- Integridad de ventas
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tg_ventas_proteger() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_cambios text[];
    c_editables CONSTANT text[] := ARRAY[
        'estado', 'confirmada_en', 'anulada_en', 'anulada_por', 'motivo_anulacion',
        'total_pagado', 'vuelto', 'saldo_pendiente', 'estado_pago',
        'observaciones', 'sincronizado_en', 'updated_at'];
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.estado <> 'BORRADOR' THEN
            RAISE EXCEPTION 'Solo se pueden eliminar ventas en BORRADOR (venta %)', OLD.id USING ERRCODE = 'CF001';
        END IF;
        RETURN OLD;
    END IF;

    IF OLD.estado = 'BORRADOR' THEN
        RETURN NEW;
    END IF;

    IF NEW.estado NOT IN (OLD.estado, 'ANULADA') THEN
        RAISE EXCEPTION 'Transición de estado inválida: % -> %', OLD.estado, NEW.estado USING ERRCODE = 'CF001';
    END IF;

    SELECT array_agg(n.key) INTO v_cambios
      FROM jsonb_each(to_jsonb(NEW)) n
     WHERE n.value IS DISTINCT FROM (to_jsonb(OLD) -> n.key)
       AND n.key <> ALL (c_editables);

    IF v_cambios IS NOT NULL THEN
        RAISE EXCEPTION 'La venta % ya fue emitida; no se puede modificar: %', OLD.id, v_cambios
            USING ERRCODE = 'CF001', HINT = 'Use una devolución o nota de crédito.';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_ventas_proteger
    BEFORE UPDATE OR DELETE ON ventas
    FOR EACH ROW EXECUTE FUNCTION tg_ventas_proteger();

-- Detalles y pagos solo se alteran mientras la venta es BORRADOR.
-- Excepciones: el Kardex fija costo_unitario y se aceptan nuevos pagos (abonos).
CREATE OR REPLACE FUNCTION tg_venta_hijos_proteger() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_estado text;
BEGIN
    SELECT estado INTO v_estado FROM ventas WHERE id = coalesce(NEW.venta_id, OLD.venta_id);

    IF v_estado IS NULL OR v_estado = 'BORRADOR' THEN
        RETURN coalesce(NEW, OLD);
    END IF;

    IF TG_TABLE_NAME = 'venta_pagos' AND TG_OP = 'INSERT' AND v_estado = 'COMPLETADA' THEN
        RETURN NEW;
    END IF;

    IF TG_TABLE_NAME = 'venta_detalles' AND TG_OP = 'UPDATE'
       AND (to_jsonb(NEW) - ARRAY['costo_unitario', 'es_producto_libre'])
         = (to_jsonb(OLD) - ARRAY['costo_unitario', 'es_producto_libre']) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION '% de una venta % no se puede % ', TG_TABLE_NAME, v_estado, lower(TG_OP) USING ERRCODE = 'CF001';
END;
$$;

CREATE TRIGGER trg_venta_detalles_proteger
    BEFORE INSERT OR UPDATE OR DELETE ON venta_detalles
    FOR EACH ROW EXECUTE FUNCTION tg_venta_hijos_proteger();

CREATE TRIGGER trg_venta_pagos_proteger
    BEFORE INSERT OR UPDATE OR DELETE ON venta_pagos
    FOR EACH ROW EXECUTE FUNCTION tg_venta_hijos_proteger();

-- total_pagado / vuelto de la cabecera siempre cuadran con venta_pagos
CREATE OR REPLACE FUNCTION tg_venta_pagos_totalizar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_venta_id uuid := coalesce(NEW.venta_id, OLD.venta_id);
BEGIN
    UPDATE ventas v
       SET total_pagado = p.monto,
           vuelto       = p.vuelto
      FROM (SELECT coalesce(sum(monto), 0) AS monto, coalesce(sum(vuelto), 0) AS vuelto
              FROM venta_pagos WHERE venta_id = v_venta_id) p
     WHERE v.id = v_venta_id
       AND (v.total_pagado, v.vuelto) IS DISTINCT FROM (p.monto, p.vuelto);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_venta_pagos_totalizar
    AFTER INSERT OR UPDATE OR DELETE ON venta_pagos
    FOR EACH ROW EXECUTE FUNCTION tg_venta_pagos_totalizar();

-- No se puede devolver más de lo vendido (acumulando devoluciones previas)
CREATE OR REPLACE FUNCTION tg_validar_devolucion_detalle() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_vendido   numeric;
    v_venta_det uuid;
    v_venta_dev uuid;
    v_devuelto  numeric;
BEGIN
    SELECT d.cantidad, d.venta_id INTO v_vendido, v_venta_det
      FROM venta_detalles d WHERE d.id = NEW.venta_detalle_id
       FOR UPDATE;

    SELECT venta_id INTO v_venta_dev FROM devoluciones WHERE id = NEW.devolucion_id;

    IF v_venta_det IS DISTINCT FROM v_venta_dev THEN
        RAISE EXCEPTION 'La línea % no pertenece a la venta de la devolución', NEW.venta_detalle_id USING ERRCODE = 'CF004';
    END IF;

    SELECT coalesce(sum(dd.cantidad), 0) INTO v_devuelto
      FROM devolucion_detalles dd
      JOIN devoluciones d ON d.id = dd.devolucion_id
     WHERE dd.venta_detalle_id = NEW.venta_detalle_id
       AND d.estado = 'REGISTRADA'
       AND dd.id <> NEW.id;

    IF v_devuelto + NEW.cantidad > v_vendido THEN
        RAISE EXCEPTION 'Devolución excede lo vendido (vendido %, ya devuelto %, solicitado %)', v_vendido, v_devuelto, NEW.cantidad
            USING ERRCODE = 'CF004';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_devolucion_detalles_validar
    BEFORE INSERT OR UPDATE ON devolucion_detalles
    FOR EACH ROW EXECUTE FUNCTION tg_validar_devolucion_detalle();
