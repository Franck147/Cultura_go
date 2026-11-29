-- =============================================================================
-- Cultura Fit · 018 · Combos, batidos, postres e insumos
--
--   linea GENERAL  productos de tienda (los combos son tipo COMBO de esta línea)
--   linea BATIDO   se preparan al momento: tipo COMBO cuyos componentes son
--                  insumos (g, ml, scoop). Al venderse, fn_explotar_variante
--                  descuenta cada insumo del Kardex.
--   linea POSTRE   alfajores, carlota fit…: tipo BIEN con stock propio. Su receta
--                  (receta_componentes) se consume al registrar una PRODUCCIÓN por
--                  lote, que suma las unidades al stock con su costo real.
--   linea INSUMO   frutos secos, leche, avena…: tipo BIEN; no se ofrecen en el POS.
-- =============================================================================

ALTER TABLE productos
    ADD COLUMN linea varchar(10) NOT NULL DEFAULT 'GENERAL'
        CHECK (linea IN ('GENERAL', 'BATIDO', 'POSTRE', 'INSUMO')),
    ADD COLUMN preparacion text,
    ADD COLUMN rendimiento numeric(10, 3) NOT NULL DEFAULT 1 CHECK (rendimiento > 0),
    ADD CONSTRAINT ck_productos_linea_tipo CHECK (
        (linea <> 'BATIDO' OR tipo = 'COMBO') AND (linea NOT IN ('POSTRE', 'INSUMO') OR tipo = 'BIEN'));

CREATE INDEX ix_productos_linea ON productos (empresa_id, linea) WHERE deleted_at IS NULL;

COMMENT ON COLUMN productos.linea IS 'GENERAL, BATIDO (receta que se descuenta al vender), POSTRE (producción por lote) o INSUMO (no se vende en el POS).';
COMMENT ON COLUMN productos.preparacion IS 'Pasos de preparación de la receta (batidos y postres).';
COMMENT ON COLUMN productos.rendimiento IS 'Unidades que rinde la receta de un postre (las cantidades de receta_componentes son por tanda).';

-- -----------------------------------------------------------------------------
-- Receta de producción de un postre (por tanda de `productos.rendimiento` unidades)
-- -----------------------------------------------------------------------------
CREATE TABLE receta_componentes (
    id                  uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id          uuid NOT NULL REFERENCES empresas (id),
    variante_id         uuid NOT NULL REFERENCES producto_variantes (id) ON DELETE CASCADE,
    insumo_variante_id  uuid NOT NULL REFERENCES producto_variantes (id),
    cantidad            numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    version_sync        bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),
    UNIQUE (variante_id, insumo_variante_id),
    CHECK (variante_id <> insumo_variante_id)
);
CREATE INDEX ix_receta_componentes_insumo ON receta_componentes (insumo_variante_id);

CREATE OR REPLACE FUNCTION tg_validar_receta() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM producto_variantes v JOIN productos p ON p.id = v.producto_id
                    WHERE v.id = NEW.variante_id AND p.linea = 'POSTRE' AND p.empresa_id = NEW.empresa_id) THEN
        RAISE EXCEPTION 'Solo los postres tienen receta de producción' USING ERRCODE = 'CF004';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM producto_variantes v JOIN productos p ON p.id = v.producto_id
                    WHERE v.id = NEW.insumo_variante_id AND p.tipo = 'BIEN' AND v.sku_id IS NOT NULL
                      AND p.empresa_id = NEW.empresa_id) THEN
        RAISE EXCEPTION 'Un ingrediente de la receta debe ser un producto con stock' USING ERRCODE = 'CF004';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_receta_componentes_validar
    BEFORE INSERT OR UPDATE ON receta_componentes
    FOR EACH ROW EXECUTE FUNCTION tg_validar_receta();

CREATE TRIGGER trg_receta_componentes_updated
    BEFORE UPDATE ON receta_componentes
    FOR EACH ROW EXECUTE FUNCTION tg_set_updated_at();

-- -----------------------------------------------------------------------------
-- Producciones por lote (postres): consumen insumos y suman unidades al stock
-- -----------------------------------------------------------------------------
CREATE TABLE producciones (
    id              uuid PRIMARY KEY,
    empresa_id      uuid NOT NULL REFERENCES empresas (id),
    sucursal_id     uuid NOT NULL REFERENCES sucursales (id),
    variante_id     uuid NOT NULL REFERENCES producto_variantes (id),
    cantidad        numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    costo_total     numeric(16, 4) NOT NULL DEFAULT 0,
    costo_unitario  numeric(18, 6) NOT NULL DEFAULT 0,
    observacion     text,
    usuario_id      uuid NOT NULL REFERENCES usuarios (id),
    fecha           timestamptz NOT NULL DEFAULT now(),
    fecha_negocio   date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Lima')::date,
    created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_producciones_sucursal_fecha ON producciones (sucursal_id, fecha DESC);

-- Kardex: nuevos tipos y enlace a la producción
ALTER TABLE movimientos_stock ADD COLUMN produccion_id uuid REFERENCES producciones (id);
CREATE INDEX ix_kardex_produccion ON movimientos_stock (produccion_id) WHERE produccion_id IS NOT NULL;

ALTER TABLE movimientos_stock DROP CONSTRAINT movimientos_stock_tipo_check;
ALTER TABLE movimientos_stock ADD CONSTRAINT movimientos_stock_tipo_check CHECK (tipo IN (
    'STOCK_INICIAL', 'COMPRA', 'DEVOLUCION_VENTA', 'TRANSFERENCIA_ENTRADA', 'AJUSTE_ENTRADA', 'PRODUCCION',
    'VENTA', 'DEVOLUCION_COMPRA', 'TRANSFERENCIA_SALIDA', 'AJUSTE_SALIDA', 'MERMA', 'VENCIMIENTO', 'CONSUMO_INTERNO',
    'ANULACION_COMPRA', 'CONSUMO_PRODUCCION'));

ALTER TABLE movimientos_stock DROP CONSTRAINT movimientos_stock_check;
ALTER TABLE movimientos_stock ADD CONSTRAINT movimientos_stock_check CHECK (
    CASE WHEN tipo IN ('STOCK_INICIAL', 'COMPRA', 'DEVOLUCION_VENTA', 'TRANSFERENCIA_ENTRADA', 'AJUSTE_ENTRADA', 'PRODUCCION')
         THEN cantidad > 0 ELSE cantidad < 0 END);

ALTER TABLE movimientos_stock DROP CONSTRAINT movimientos_stock_check1;
ALTER TABLE movimientos_stock ADD CONSTRAINT movimientos_stock_check1 CHECK (
    num_nonnulls(venta_detalle_id, devolucion_detalle_id, compra_detalle_id, transferencia_detalle_id,
                 ajuste_detalle_id, produccion_id) <= 1);

-- La salida FEFO acepta ahora el enlace a la producción (parámetro final con valor por defecto)
DROP FUNCTION fn_kardex_salida(uuid, uuid, uuid, numeric, text, uuid, uuid, uuid, uuid, uuid, uuid, timestamptz, boolean, text);

CREATE FUNCTION fn_kardex_salida(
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
    p_observacion              text DEFAULT NULL,
    p_produccion_id            uuid DEFAULT NULL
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
                                           usuario_id, fecha, permitir_negativo, observacion, produccion_id)
            VALUES (p_empresa_id, p_sucursal_id, p_sku_id, r.lote_id, p_tipo, -v_tomar, p_variante_id,
                    p_venta_detalle_id, p_transferencia_detalle_id, p_ajuste_detalle_id,
                    p_usuario_id, p_fecha, p_permitir_negativo, p_observacion, p_produccion_id)
            RETURNING costo_total INTO v_costo_mov;

            v_costo    := v_costo - v_costo_mov;
            v_restante := v_restante - v_tomar;
        END LOOP;
    END IF;

    IF v_restante > 0 THEN
        INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, variante_id,
                                       venta_detalle_id, transferencia_detalle_id, ajuste_detalle_id,
                                       usuario_id, fecha, permitir_negativo, observacion, produccion_id)
        VALUES (p_empresa_id, p_sucursal_id, p_sku_id, p_lote_id, p_tipo, -v_restante, p_variante_id,
                p_venta_detalle_id, p_transferencia_detalle_id, p_ajuste_detalle_id,
                p_usuario_id, p_fecha, p_permitir_negativo, p_observacion, p_produccion_id)
        RETURNING costo_total INTO v_costo_mov;

        v_costo := v_costo - v_costo_mov;
    END IF;

    RETURN v_costo;
END;
$$;

-- -----------------------------------------------------------------------------
-- Registra una producción: consume la receta (FEFO, al costo promedio) y suma
-- las unidades del postre con el costo resultante. Todo o nada; idempotente por id.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_registrar_produccion(
    p_id          uuid,
    p_empresa_id  uuid,
    p_sucursal_id uuid,
    p_variante_id uuid,
    p_cantidad    numeric,
    p_usuario_id  uuid,
    p_observacion text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql AS $$
DECLARE
    v_sku         uuid;
    v_factor      numeric;
    v_rendimiento numeric;
    v_nombre      text;
    v_costo       numeric := 0;
    v_tandas      numeric;
    v_unidades    numeric;
    v_obs         text;
    r             record;
BEGIN
    IF EXISTS (SELECT 1 FROM producciones WHERE id = p_id) THEN
        RETURN p_id;
    END IF;
    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad producida debe ser mayor que cero' USING ERRCODE = 'CF004';
    END IF;

    SELECT v.sku_id, v.factor_sku, p.rendimiento, p.nombre
      INTO v_sku, v_factor, v_rendimiento, v_nombre
      FROM producto_variantes v JOIN productos p ON p.id = v.producto_id
     WHERE v.id = p_variante_id AND v.empresa_id = p_empresa_id AND p.linea = 'POSTRE'
       AND v.deleted_at IS NULL AND p.deleted_at IS NULL;
    IF NOT FOUND OR v_sku IS NULL THEN
        RAISE EXCEPTION 'La variante no es un postre con stock' USING ERRCODE = 'CF004';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM receta_componentes WHERE variante_id = p_variante_id) THEN
        RAISE EXCEPTION 'El postre % no tiene receta: agrégale sus ingredientes', v_nombre USING ERRCODE = 'CF004';
    END IF;

    INSERT INTO producciones (id, empresa_id, sucursal_id, variante_id, cantidad, observacion, usuario_id)
    VALUES (p_id, p_empresa_id, p_sucursal_id, p_variante_id, p_cantidad, p_observacion, p_usuario_id);

    v_tandas := p_cantidad / v_rendimiento;
    v_obs := 'Producción de ' || p_cantidad::text || ' ' || v_nombre;

    FOR r IN
        SELECT c.id AS insumo_id, c.sku_id, rc.cantidad * c.factor_sku AS base
          FROM receta_componentes rc
          JOIN producto_variantes c ON c.id = rc.insumo_variante_id
         WHERE rc.variante_id = p_variante_id AND c.sku_id IS NOT NULL
         ORDER BY c.sku_id  -- orden estable de bloqueo entre producciones simultáneas
    LOOP
        v_costo := v_costo + fn_kardex_salida(p_empresa_id, p_sucursal_id, r.sku_id, round(r.base * v_tandas, 3),
                                              'CONSUMO_PRODUCCION', r.insumo_id, NULL, NULL, NULL, NULL,
                                              p_usuario_id, now(), false, v_obs, p_id);
    END LOOP;

    v_unidades := p_cantidad * v_factor;
    INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, tipo, cantidad, costo_unitario, variante_id,
                                   usuario_id, observacion, produccion_id)
    VALUES (p_empresa_id, p_sucursal_id, v_sku, 'PRODUCCION', v_unidades, round(v_costo / v_unidades, 6),
            p_variante_id, p_usuario_id, v_obs, p_id);

    UPDATE producciones
       SET costo_total = round(v_costo, 4), costo_unitario = round(v_costo / p_cantidad, 6)
     WHERE id = p_id;
    RETURN p_id;
END;
$$;
