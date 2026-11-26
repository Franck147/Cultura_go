-- =============================================================================
-- Cultura Fit · 008 · Inventario multi-sucursal y Kardex
--
-- Regla de oro: `stock` y `stock_lotes` SOLO cambian a través de un INSERT en
-- `movimientos_stock`. Un trigger calcula saldo y costo promedio ponderado bajo
-- bloqueo de fila, valida stock negativo y actualiza stock/lotes en la misma
-- transacción. Cualquier escritura directa sobre stock es rechazada.
-- Kardex inmutable: los errores se corrigen con movimientos compensatorios.
-- =============================================================================

CREATE TABLE stock (
    id                   uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id           uuid NOT NULL REFERENCES empresas (id),
    sucursal_id          uuid NOT NULL REFERENCES sucursales (id),
    sku_id               uuid NOT NULL REFERENCES skus (id),
    cantidad             numeric(14, 3) NOT NULL DEFAULT 0,
    costo_promedio       numeric(18, 6) NOT NULL DEFAULT 0 CHECK (costo_promedio >= 0),
    stock_minimo         numeric(14, 3) NOT NULL DEFAULT 0 CHECK (stock_minimo >= 0),
    stock_maximo         numeric(14, 3),
    ubicacion            varchar(40),
    ultimo_movimiento_en timestamptz,
    version_sync         bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now(),
    UNIQUE (sucursal_id, sku_id),
    CHECK (stock_maximo IS NULL OR stock_maximo >= stock_minimo)
);
CREATE INDEX ix_stock_sku ON stock (sku_id);
CREATE INDEX ix_stock_reponer ON stock (sucursal_id) WHERE stock_minimo > 0 AND cantidad <= stock_minimo;
CREATE INDEX ix_stock_agotado ON stock (sucursal_id) WHERE cantidad <= 0;
COMMENT ON COLUMN stock.cantidad IS 'Saldo en unidad base del SKU. Fuente de verdad: suma de movimientos_stock.';
COMMENT ON COLUMN stock.costo_promedio IS 'Costo promedio ponderado (sin IGV) por unidad base en esta sucursal.';

CREATE TABLE stock_lotes (
    id          uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id  uuid NOT NULL REFERENCES empresas (id),
    sucursal_id uuid NOT NULL REFERENCES sucursales (id),
    sku_id      uuid NOT NULL,
    lote_id     uuid NOT NULL,
    cantidad    numeric(14, 3) NOT NULL DEFAULT 0 CHECK (cantidad >= 0),
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (lote_id, sku_id) REFERENCES lotes (id, sku_id),
    UNIQUE (sucursal_id, lote_id)
);
CREATE INDEX ix_stock_lotes_fefo ON stock_lotes (sucursal_id, sku_id) WHERE cantidad > 0;
CREATE INDEX ix_stock_lotes_lote ON stock_lotes (lote_id);

-- -----------------------------------------------------------------------------
-- Transferencias entre sucursales: BORRADOR -> EN_TRANSITO -> RECIBIDA[_PARCIAL]
-- -----------------------------------------------------------------------------
CREATE TABLE transferencias (
    id                  uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id          uuid NOT NULL REFERENCES empresas (id),
    numero              bigint GENERATED ALWAYS AS IDENTITY,
    sucursal_origen_id  uuid NOT NULL REFERENCES sucursales (id),
    sucursal_destino_id uuid NOT NULL REFERENCES sucursales (id),
    estado              varchar(16) NOT NULL DEFAULT 'BORRADOR'
        CHECK (estado IN ('BORRADOR', 'EN_TRANSITO', 'RECIBIDA', 'RECIBIDA_PARCIAL', 'ANULADA')),
    creado_por          uuid NOT NULL REFERENCES usuarios (id),
    enviado_por         uuid REFERENCES usuarios (id),
    enviado_en          timestamptz,
    recibido_por        uuid REFERENCES usuarios (id),
    recibido_en         timestamptz,
    observaciones       text,
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),
    UNIQUE (numero),
    CHECK (sucursal_origen_id <> sucursal_destino_id)
);
CREATE INDEX ix_transferencias_origen ON transferencias (sucursal_origen_id, created_at DESC);
CREATE INDEX ix_transferencias_destino_pendientes ON transferencias (sucursal_destino_id) WHERE estado = 'EN_TRANSITO';

CREATE TABLE transferencia_detalles (
    id                uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    transferencia_id  uuid NOT NULL REFERENCES transferencias (id) ON DELETE CASCADE,
    sku_id            uuid NOT NULL REFERENCES skus (id),
    lote_id           uuid,
    cantidad_enviada  numeric(14, 3) NOT NULL CHECK (cantidad_enviada > 0),
    cantidad_recibida numeric(14, 3) CHECK (cantidad_recibida >= 0),
    costo_unitario    numeric(18, 6),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (lote_id, sku_id) REFERENCES lotes (id, sku_id),
    CHECK (cantidad_recibida IS NULL OR cantidad_recibida <= cantidad_enviada)
);
CREATE INDEX ix_transferencia_detalles_transferencia ON transferencia_detalles (transferencia_id);

-- -----------------------------------------------------------------------------
-- Ajustes de inventario: conteo físico, mermas, vencidos, consumo interno, stock inicial
-- -----------------------------------------------------------------------------
CREATE TABLE ajustes_inventario (
    id          uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id  uuid NOT NULL REFERENCES empresas (id),
    sucursal_id uuid NOT NULL REFERENCES sucursales (id),
    numero      bigint GENERATED ALWAYS AS IDENTITY,
    tipo        varchar(16) NOT NULL
        CHECK (tipo IN ('STOCK_INICIAL', 'CONTEO_FISICO', 'AJUSTE', 'MERMA', 'VENCIMIENTO', 'CONSUMO_INTERNO')),
    estado      varchar(10) NOT NULL DEFAULT 'BORRADOR' CHECK (estado IN ('BORRADOR', 'APLICADO', 'ANULADO')),
    motivo      text,
    usuario_id  uuid NOT NULL REFERENCES usuarios (id),
    aplicado_por uuid REFERENCES usuarios (id),
    aplicado_en timestamptz,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (numero)
);
CREATE INDEX ix_ajustes_sucursal ON ajustes_inventario (sucursal_id, created_at DESC);

CREATE TABLE ajuste_detalles (
    id               uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id       uuid NOT NULL REFERENCES empresas (id),
    ajuste_id        uuid NOT NULL REFERENCES ajustes_inventario (id) ON DELETE CASCADE,
    sku_id           uuid NOT NULL REFERENCES skus (id),
    lote_id          uuid,
    cantidad_sistema numeric(14, 3),
    cantidad_fisica  numeric(14, 3),
    diferencia       numeric(14, 3) NOT NULL CHECK (diferencia <> 0),
    costo_unitario   numeric(18, 6) CHECK (costo_unitario >= 0),
    observacion      text,
    created_at       timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (lote_id, sku_id) REFERENCES lotes (id, sku_id),
    CHECK (cantidad_fisica IS NULL OR cantidad_sistema IS NULL OR diferencia = cantidad_fisica - cantidad_sistema)
);
CREATE INDEX ix_ajuste_detalles_ajuste ON ajuste_detalles (ajuste_id);
COMMENT ON COLUMN ajuste_detalles.diferencia IS 'Positiva = entra stock, negativa = sale. En unidad base del SKU.';

-- -----------------------------------------------------------------------------
-- KARDEX: bitácora inmutable de todos los movimientos de stock
-- -----------------------------------------------------------------------------
CREATE TABLE movimientos_stock (
    id                       uuid PRIMARY KEY DEFAULT uuid_v7(),
    secuencia                bigint NOT NULL,
    empresa_id               uuid NOT NULL REFERENCES empresas (id),
    sucursal_id              uuid NOT NULL REFERENCES sucursales (id),
    sku_id                   uuid NOT NULL REFERENCES skus (id),
    lote_id                  uuid,
    tipo                     varchar(22) NOT NULL CHECK (tipo IN (
                                 'STOCK_INICIAL', 'COMPRA', 'DEVOLUCION_VENTA', 'TRANSFERENCIA_ENTRADA', 'AJUSTE_ENTRADA',
                                 'VENTA', 'DEVOLUCION_COMPRA', 'TRANSFERENCIA_SALIDA', 'AJUSTE_SALIDA',
                                 'MERMA', 'VENCIMIENTO', 'CONSUMO_INTERNO', 'ANULACION_COMPRA')),
    cantidad                 numeric(14, 3) NOT NULL,
    costo_unitario           numeric(18, 6),
    costo_total              numeric(16, 4),
    saldo_cantidad           numeric(14, 3),
    saldo_costo_promedio     numeric(18, 6),
    saldo_valorizado         numeric(16, 4),
    variante_id              uuid REFERENCES producto_variantes (id),
    venta_detalle_id         uuid REFERENCES venta_detalles (id),
    devolucion_detalle_id    uuid REFERENCES devolucion_detalles (id),
    compra_detalle_id        uuid REFERENCES compra_detalles (id),
    transferencia_detalle_id uuid REFERENCES transferencia_detalles (id),
    ajuste_detalle_id        uuid REFERENCES ajuste_detalles (id),
    usuario_id               uuid REFERENCES usuarios (id),
    dispositivo_id           uuid REFERENCES dispositivos (id),
    permitir_negativo        boolean NOT NULL DEFAULT false,
    observacion              text,
    fecha                    timestamptz NOT NULL DEFAULT now(),
    created_at               timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (lote_id, sku_id) REFERENCES lotes (id, sku_id),
    CHECK (CASE WHEN tipo IN ('STOCK_INICIAL', 'COMPRA', 'DEVOLUCION_VENTA', 'TRANSFERENCIA_ENTRADA', 'AJUSTE_ENTRADA')
                THEN cantidad > 0 ELSE cantidad < 0 END),
    CHECK (num_nonnulls(venta_detalle_id, devolucion_detalle_id, compra_detalle_id,
                        transferencia_detalle_id, ajuste_detalle_id) <= 1)
);
CREATE UNIQUE INDEX ux_kardex_secuencia ON movimientos_stock (sucursal_id, sku_id, secuencia);
CREATE INDEX ix_kardex_sucursal_fecha ON movimientos_stock (sucursal_id, fecha DESC);
CREATE INDEX ix_kardex_empresa_fecha ON movimientos_stock (empresa_id, fecha DESC);
CREATE INDEX ix_kardex_lote ON movimientos_stock (lote_id) WHERE lote_id IS NOT NULL;
CREATE INDEX ix_kardex_venta_detalle ON movimientos_stock (venta_detalle_id) WHERE venta_detalle_id IS NOT NULL;
CREATE INDEX ix_kardex_devolucion_detalle ON movimientos_stock (devolucion_detalle_id) WHERE devolucion_detalle_id IS NOT NULL;
CREATE INDEX ix_kardex_compra_detalle ON movimientos_stock (compra_detalle_id) WHERE compra_detalle_id IS NOT NULL;
CREATE INDEX ix_kardex_transferencia_detalle ON movimientos_stock (transferencia_detalle_id) WHERE transferencia_detalle_id IS NOT NULL;
CREATE INDEX ix_kardex_ajuste_detalle ON movimientos_stock (ajuste_detalle_id) WHERE ajuste_detalle_id IS NOT NULL;
COMMENT ON COLUMN movimientos_stock.cantidad IS 'Con signo, en unidad base del SKU: + entrada, - salida.';
COMMENT ON COLUMN movimientos_stock.secuencia IS 'Orden real de aplicación por (sucursal, SKU), asignado bajo bloqueo. El saldo sigue este orden.';
COMMENT ON COLUMN movimientos_stock.fecha IS 'Momento del hecho (una venta offline puede llegar después).';

-- -----------------------------------------------------------------------------
-- Trigger del Kardex: saldo, costo promedio ponderado, validación y lotes
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tg_kardex_aplicar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_stock_id     uuid;
    v_cantidad     numeric;
    v_costo_prom   numeric;
    v_saldo        numeric;
    v_nuevo_prom   numeric;
    v_lote_cant    numeric;
    v_permite_neg  boolean;
BEGIN
    INSERT INTO stock (empresa_id, sucursal_id, sku_id)
    VALUES (NEW.empresa_id, NEW.sucursal_id, NEW.sku_id)
    ON CONFLICT (sucursal_id, sku_id) DO NOTHING;

    SELECT id, cantidad, costo_promedio
      INTO v_stock_id, v_cantidad, v_costo_prom
      FROM stock
     WHERE sucursal_id = NEW.sucursal_id AND sku_id = NEW.sku_id
       FOR UPDATE;

    v_saldo := v_cantidad + NEW.cantidad;

    IF v_saldo < 0 AND NOT NEW.permitir_negativo THEN
        SELECT permitir_stock_negativo INTO v_permite_neg
          FROM empresa_configuracion WHERE empresa_id = NEW.empresa_id;
        IF NOT coalesce(v_permite_neg, false) THEN
            RAISE EXCEPTION 'Stock insuficiente: disponible %, requerido %', v_cantidad, -NEW.cantidad
                USING ERRCODE = 'CF002',
                      DETAIL = format('sku_id=%s sucursal_id=%s', NEW.sku_id, NEW.sucursal_id);
        END IF;
    END IF;

    IF NEW.cantidad > 0 THEN
        NEW.costo_unitario := coalesce(NEW.costo_unitario, v_costo_prom);
        IF v_cantidad <= 0 THEN
            v_nuevo_prom := NEW.costo_unitario;
        ELSE
            v_nuevo_prom := round((v_cantidad * v_costo_prom + NEW.cantidad * NEW.costo_unitario) / v_saldo, 6);
        END IF;
    ELSE
        NEW.costo_unitario := v_costo_prom;
        v_nuevo_prom := v_costo_prom;
    END IF;

    NEW.secuencia            := nextval('seq_kardex');
    NEW.costo_total          := round(NEW.cantidad * NEW.costo_unitario, 4);
    NEW.saldo_cantidad       := v_saldo;
    NEW.saldo_costo_promedio := v_nuevo_prom;
    NEW.saldo_valorizado     := round(v_saldo * v_nuevo_prom, 4);

    PERFORM set_config('cultura_fit.kardex', 'on', true);

    UPDATE stock
       SET cantidad             = v_saldo,
           costo_promedio       = v_nuevo_prom,
           ultimo_movimiento_en = greatest(coalesce(ultimo_movimiento_en, NEW.fecha), NEW.fecha)
     WHERE id = v_stock_id;

    IF NEW.lote_id IS NOT NULL THEN
        INSERT INTO stock_lotes (empresa_id, sucursal_id, sku_id, lote_id)
        VALUES (NEW.empresa_id, NEW.sucursal_id, NEW.sku_id, NEW.lote_id)
        ON CONFLICT (sucursal_id, lote_id) DO NOTHING;

        SELECT cantidad INTO v_lote_cant
          FROM stock_lotes
         WHERE sucursal_id = NEW.sucursal_id AND lote_id = NEW.lote_id
           FOR UPDATE;

        IF v_lote_cant + NEW.cantidad < 0 THEN
            RAISE EXCEPTION 'Stock insuficiente en el lote: disponible %, requerido %', v_lote_cant, -NEW.cantidad
                USING ERRCODE = 'CF002',
                      DETAIL = format('lote_id=%s sucursal_id=%s', NEW.lote_id, NEW.sucursal_id);
        END IF;

        UPDATE stock_lotes SET cantidad = v_lote_cant + NEW.cantidad
         WHERE sucursal_id = NEW.sucursal_id AND lote_id = NEW.lote_id;
    END IF;

    PERFORM set_config('cultura_fit.kardex', 'off', true);
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_kardex_aplicar
    BEFORE INSERT ON movimientos_stock
    FOR EACH ROW EXECUTE FUNCTION tg_kardex_aplicar();

CREATE TRIGGER trg_kardex_inmutable
    BEFORE UPDATE OR DELETE ON movimientos_stock
    FOR EACH ROW EXECUTE FUNCTION tg_inmutable();

CREATE TRIGGER trg_kardex_inmutable_truncate
    BEFORE TRUNCATE ON movimientos_stock
    FOR EACH STATEMENT EXECUTE FUNCTION tg_inmutable();

-- Bloquea escrituras directas de cantidades/costos fuera del Kardex
CREATE OR REPLACE FUNCTION tg_stock_proteger() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF coalesce(current_setting('cultura_fit.kardex', true), 'off') = 'on' THEN
        RETURN coalesce(NEW, OLD);
    END IF;

    IF TG_OP = 'DELETE' THEN
        IF OLD.cantidad <> 0 THEN
            RAISE EXCEPTION 'No se puede eliminar % con saldo distinto de cero', TG_TABLE_NAME USING ERRCODE = 'CF001';
        END IF;
        RETURN OLD;
    END IF;

    IF (TG_OP = 'INSERT' AND (NEW.cantidad <> 0 OR coalesce((to_jsonb(NEW) ->> 'costo_promedio')::numeric, 0) <> 0))
       OR (TG_OP = 'UPDATE' AND (NEW.cantidad IS DISTINCT FROM OLD.cantidad
                                 OR (to_jsonb(NEW) -> 'costo_promedio') IS DISTINCT FROM (to_jsonb(OLD) -> 'costo_promedio')))
    THEN
        RAISE EXCEPTION '% solo se modifica registrando movimientos en el Kardex', TG_TABLE_NAME
            USING ERRCODE = 'CF001', HINT = 'INSERT INTO movimientos_stock (...)';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_stock_proteger
    BEFORE INSERT OR UPDATE OR DELETE ON stock
    FOR EACH ROW EXECUTE FUNCTION tg_stock_proteger();

CREATE TRIGGER trg_stock_lotes_proteger
    BEFORE INSERT OR UPDATE OR DELETE ON stock_lotes
    FOR EACH ROW EXECUTE FUNCTION tg_stock_proteger();

-- -----------------------------------------------------------------------------
-- Salida con asignación FEFO (First Expired, First Out) para SKUs con lotes.
-- Bloquea primero la fila de stock (mismo orden que el trigger) para evitar
-- interbloqueos, reparte la cantidad entre los lotes que vencen antes y deja
-- el remanente sin lote (que solo pasa si hay stock sin lote o se permite negativo).
-- Devuelve el costo total de la salida (positivo).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_kardex_salida(
    p_empresa_id               uuid,
    p_sucursal_id              uuid,
    p_sku_id                   uuid,
    p_cantidad                 numeric,
    p_tipo                     text,
    p_variante_id              uuid DEFAULT NULL,
    p_venta_detalle_id         uuid DEFAULT NULL,
    p_transferencia_detalle_id uuid DEFAULT NULL,
    p_ajuste_detalle_id        uuid DEFAULT NULL,
    p_lote_id                  uuid DEFAULT NULL,
    p_usuario_id               uuid DEFAULT NULL,
    p_fecha                    timestamptz DEFAULT now(),
    p_permitir_negativo        boolean DEFAULT false,
    p_observacion              text DEFAULT NULL
) RETURNS numeric
LANGUAGE plpgsql AS $$
DECLARE
    v_controla_lotes boolean;
    v_restante       numeric := p_cantidad;
    v_tomar          numeric;
    v_costo          numeric := 0;
    v_costo_mov      numeric;
    r                record;
BEGIN
    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad de salida debe ser positiva' USING ERRCODE = 'CF004';
    END IF;

    SELECT controla_lotes INTO v_controla_lotes FROM skus WHERE id = p_sku_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'SKU % no existe', p_sku_id USING ERRCODE = 'CF404';
    END IF;

    PERFORM 1 FROM stock WHERE sucursal_id = p_sucursal_id AND sku_id = p_sku_id FOR UPDATE;

    IF v_controla_lotes AND p_lote_id IS NULL THEN
        FOR r IN
            SELECT sl.lote_id, sl.cantidad
              FROM stock_lotes sl
              JOIN lotes l ON l.id = sl.lote_id
             WHERE sl.sucursal_id = p_sucursal_id
               AND sl.sku_id = p_sku_id
               AND sl.cantidad > 0
             ORDER BY l.fecha_vencimiento NULLS LAST, l.created_at
        LOOP
            EXIT WHEN v_restante <= 0;
            v_tomar := least(v_restante, r.cantidad);

            INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, variante_id,
                                           venta_detalle_id, transferencia_detalle_id, ajuste_detalle_id,
                                           usuario_id, fecha, permitir_negativo, observacion)
            VALUES (p_empresa_id, p_sucursal_id, p_sku_id, r.lote_id, p_tipo, -v_tomar, p_variante_id,
                    p_venta_detalle_id, p_transferencia_detalle_id, p_ajuste_detalle_id,
                    p_usuario_id, p_fecha, p_permitir_negativo, p_observacion)
            RETURNING costo_total INTO v_costo_mov;

            v_costo    := v_costo - v_costo_mov;
            v_restante := v_restante - v_tomar;
        END LOOP;
    END IF;

    IF v_restante > 0 THEN
        INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, variante_id,
                                       venta_detalle_id, transferencia_detalle_id, ajuste_detalle_id,
                                       usuario_id, fecha, permitir_negativo, observacion)
        VALUES (p_empresa_id, p_sucursal_id, p_sku_id, p_lote_id, p_tipo, -v_restante, p_variante_id,
                p_venta_detalle_id, p_transferencia_detalle_id, p_ajuste_detalle_id,
                p_usuario_id, p_fecha, p_permitir_negativo, p_observacion)
        RETURNING costo_total INTO v_costo_mov;

        v_costo := v_costo - v_costo_mov;
    END IF;

    RETURN v_costo;
END;
$$;
