-- =============================================================================
-- Cultura Fit · 021 · Correcciones críticas y altas de auditoría técnica
--
-- 1. fn_explotar_variante: excluye componentes de combos eliminados (soft-delete).
-- 2. tg_kardex_aplicar: impide stock negativo fantasma en salidas internas
--    (TRANSFERENCIA_SALIDA, ANULACION_COMPRA, CONSUMO_PRODUCCION) y recompone el
--    costo promedio ponderado al anular compras con su costo original.
-- 3. fn_confirmar_venta: respeta el flag p_permitir_negativo resuelto por backend.
-- 4. fn_anular_compra: bloquea si hay pagos en CxP, enlaza compra_detalle_id y
--    costo_unitario en el Kardex y anula CxP abiertas vinculadas.
-- 5. fn_registrar_produccion: evita interbloqueo AB-BA bloqueando todos los SKU
--    en orden determinístico, evita consumo 0.000 en tandas parciales y soporta
--    postres cuyo SKU controla lotes.
-- 6. v_kardex: expone documento_tipo = 'PRODUCCION' y produccion_id.
-- 7. tg_venta_pagos_totalizar: bloquea abonos concurrentes que excedan total.
-- =============================================================================

-- 1. Explotar variante excluyendo componentes eliminados de combos
CREATE OR REPLACE FUNCTION fn_explotar_variante(p_variante_id uuid, p_cantidad numeric)
RETURNS TABLE (sku_id uuid, cantidad_base numeric, variante_origen_id uuid)
LANGUAGE sql STABLE AS $$
    SELECT v.sku_id, p_cantidad * v.factor_sku, v.id
      FROM producto_variantes v
     WHERE v.id = p_variante_id
       AND v.sku_id IS NOT NULL
    UNION ALL
    SELECT c.sku_id, p_cantidad * cc.cantidad * c.factor_sku, c.id
      FROM combo_componentes cc
      JOIN producto_variantes c ON c.id = cc.componente_variante_id
     WHERE cc.combo_variante_id = p_variante_id
       AND c.sku_id IS NOT NULL
       AND c.deleted_at IS NULL;
$$;

-- 2. Kardex: sin stock negativo en salidas internas y recálculo de costo en ANULACION_COMPRA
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
        IF NEW.tipo IN ('TRANSFERENCIA_SALIDA', 'ANULACION_COMPRA', 'CONSUMO_PRODUCCION') THEN
            v_permite_neg := false;
        ELSE
            SELECT permitir_stock_negativo INTO v_permite_neg
              FROM empresa_configuracion WHERE empresa_id = NEW.empresa_id;
        END IF;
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
        IF NEW.tipo = 'ANULACION_COMPRA' AND NEW.costo_unitario IS NOT NULL THEN
            IF v_saldo > 0 THEN
                v_nuevo_prom := greatest(round((v_cantidad * v_costo_prom + NEW.cantidad * NEW.costo_unitario) / v_saldo, 6), 0);
            ELSE
                v_nuevo_prom := 0;
            END IF;
        ELSE
            NEW.costo_unitario := v_costo_prom;
            v_nuevo_prom := v_costo_prom;
        END IF;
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

-- 3. Confirmación de venta: delega la política de stock negativo a p_permitir_negativo
CREATE OR REPLACE FUNCTION fn_confirmar_venta(p_venta_id uuid, p_permitir_negativo boolean DEFAULT false)
RETURNS ventas
LANGUAGE plpgsql AS $$
DECLARE
    v          ventas%ROWTYPE;
    s          series%ROWTYPE;
    v_lineas   integer;
    v_suma     numeric;
    r          record;
BEGIN
    SELECT * INTO v FROM ventas WHERE id = p_venta_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Venta % no existe', p_venta_id USING ERRCODE = 'CF404';
    END IF;
    IF v.estado <> 'BORRADOR' THEN
        RAISE EXCEPTION 'La venta % ya está %', p_venta_id, v.estado USING ERRCODE = 'CF005';
    END IF;

    SELECT * INTO s FROM series WHERE id = v.serie_id;
    IF NOT FOUND OR s.serie <> v.serie OR s.sucursal_id <> v.sucursal_id THEN
        RAISE EXCEPTION 'Serie inválida para la venta % (%)', p_venta_id, v.serie USING ERRCODE = 'CF003';
    END IF;

    SELECT count(*), coalesce(sum(total), 0) INTO v_lineas, v_suma FROM venta_detalles WHERE venta_id = p_venta_id;
    IF v_lineas = 0 THEN
        RAISE EXCEPTION 'La venta no tiene líneas' USING ERRCODE = 'CF004';
    END IF;
    IF v.subtotal <> v_suma THEN
        RAISE EXCEPTION 'El subtotal (%) no cuadra con las líneas (%)', v.subtotal, v_suma USING ERRCODE = 'CF004';
    END IF;
    IF v_suma - v.descuento_global + v.redondeo <> v.total THEN
        RAISE EXCEPTION 'El total (%) no cuadra con las líneas (% - descuento % + redondeo %)',
            v.total, v_suma, v.descuento_global, v.redondeo USING ERRCODE = 'CF004';
    END IF;
    IF v.total_pagado < v.total AND v.cliente_id IS NULL THEN
        RAISE EXCEPTION 'Una venta con saldo pendiente requiere cliente' USING ERRCODE = 'CF004';
    END IF;

    FOR r IN
        SELECT d.id AS detalle_id, d.variante_id, e.sku_id, e.cantidad_base
          FROM venta_detalles d
         CROSS JOIN LATERAL fn_explotar_variante(d.variante_id, d.cantidad) e
         WHERE d.venta_id = p_venta_id
           AND d.variante_id IS NOT NULL
         ORDER BY e.sku_id, d.item
    LOOP
        PERFORM fn_kardex_salida(
            v.empresa_id, v.sucursal_id, r.sku_id, r.cantidad_base, 'VENTA',
            p_variante_id       => r.variante_id,
            p_venta_detalle_id  => r.detalle_id,
            p_usuario_id        => v.usuario_id,
            p_fecha             => v.fecha_emision,
            p_permitir_negativo => p_permitir_negativo);
    END LOOP;

    UPDATE venta_detalles d
       SET costo_unitario = round(k.costo / d.cantidad, 6)
      FROM (SELECT m.venta_detalle_id, -sum(m.costo_total) AS costo
              FROM movimientos_stock m
              JOIN venta_detalles vd ON vd.id = m.venta_detalle_id
             WHERE vd.venta_id = p_venta_id
             GROUP BY m.venta_detalle_id) k
     WHERE d.id = k.venta_detalle_id;

    UPDATE series SET correlativo_actual = v.numero
     WHERE id = v.serie_id AND correlativo_actual < v.numero;

    UPDATE ventas SET estado = 'COMPLETADA', confirmada_en = now()
     WHERE id = p_venta_id
    RETURNING * INTO v;
    RETURN v;
END;
$$;

-- 4. Anulación de compra: protege CxP pagadas, enlaza compra_detalle_id y costo_unitario
CREATE OR REPLACE FUNCTION fn_anular_compra(p_compra_id uuid, p_usuario_id uuid, p_motivo text) RETURNS compras
LANGUAGE plpgsql AS $$
DECLARE
    c compras%ROWTYPE;
    m record;
BEGIN
    SELECT * INTO c FROM compras WHERE id = p_compra_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Compra % no existe', p_compra_id USING ERRCODE = 'CF404';
    END IF;
    IF c.estado <> 'REGISTRADA' THEN
        RAISE EXCEPTION 'Solo se anulan compras REGISTRADAS (compra % está %)', p_compra_id, c.estado USING ERRCODE = 'CF004';
    END IF;

    PERFORM 1 FROM cuentas_por_pagar
     WHERE compra_id = p_compra_id AND estado <> 'ANULADA'
       FOR UPDATE;
    IF EXISTS (
        SELECT 1 FROM cuentas_por_pagar
         WHERE compra_id = p_compra_id AND estado <> 'ANULADA' AND monto_pagado > 0
    ) THEN
        RAISE EXCEPTION 'No se puede anular la compra porque tiene pagos registrados en cuentas por pagar'
            USING ERRCODE = 'CF004';
    END IF;

    FOR m IN
        SELECT k.* FROM movimientos_stock k
          JOIN compra_detalles cd ON cd.id = k.compra_detalle_id
         WHERE cd.compra_id = p_compra_id AND k.tipo = 'COMPRA'
         ORDER BY k.sku_id, k.secuencia
    LOOP
        INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, costo_unitario,
                                       variante_id, compra_detalle_id, usuario_id, observacion)
        VALUES (m.empresa_id, m.sucursal_id, m.sku_id, m.lote_id, 'ANULACION_COMPRA', -m.cantidad, m.costo_unitario,
                m.variante_id, m.compra_detalle_id, p_usuario_id, format('Anulación de compra %s', p_compra_id));
    END LOOP;

    UPDATE cuentas_por_pagar
       SET estado = 'ANULADA',
           anulada_en = now(),
           anulada_por = p_usuario_id,
           motivo_anulacion = coalesce(nullif(btrim(p_motivo), ''), 'Compra anulada')
     WHERE compra_id = p_compra_id AND estado <> 'ANULADA';

    UPDATE compras SET estado = 'ANULADA', anulada_en = now(), anulada_por = p_usuario_id, motivo_anulacion = p_motivo
     WHERE id = p_compra_id
    RETURNING * INTO c;
    RETURN c;
END;
$$;

-- 5. Producción de postres: orden de bloqueo determinístico, mínimos de consumo y lotes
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
    v_sku            uuid;
    v_controla_lotes boolean := false;
    v_factor         numeric;
    v_rendimiento    numeric;
    v_nombre         text;
    v_costo          numeric := 0;
    v_tandas         numeric;
    v_unidades       numeric;
    v_consumo        numeric;
    v_lote_id        uuid;
    v_fecha_lima     date;
    v_obs            text;
    r                record;
BEGIN
    IF EXISTS (SELECT 1 FROM producciones WHERE id = p_id) THEN
        RETURN p_id;
    END IF;
    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad producida debe ser mayor que cero' USING ERRCODE = 'CF004';
    END IF;

    SELECT v.sku_id, coalesce(sk.controla_lotes, false), v.factor_sku, p.rendimiento, p.nombre
      INTO v_sku, v_controla_lotes, v_factor, v_rendimiento, v_nombre
      FROM producto_variantes v
      JOIN productos p ON p.id = v.producto_id
      LEFT JOIN skus sk ON sk.id = v.sku_id
     WHERE v.id = p_variante_id AND v.empresa_id = p_empresa_id AND p.linea = 'POSTRE'
       AND v.deleted_at IS NULL AND p.deleted_at IS NULL;
    IF NOT FOUND OR v_sku IS NULL THEN
        RAISE EXCEPTION 'La variante no es un postre con stock' USING ERRCODE = 'CF004';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM receta_componentes WHERE variante_id = p_variante_id) THEN
        RAISE EXCEPTION 'El postre % no tiene receta: agrégale sus ingredientes', v_nombre USING ERRCODE = 'CF004';
    END IF;

    -- Bloqueo previo en orden estable de todos los SKUs implicados (producto + insumos)
    INSERT INTO stock (empresa_id, sucursal_id, sku_id)
    SELECT DISTINCT p_empresa_id, p_sucursal_id, s_id
      FROM (
          SELECT v_sku AS s_id
          UNION ALL
          SELECT c.sku_id
            FROM receta_componentes rc
            JOIN producto_variantes c ON c.id = rc.insumo_variante_id
           WHERE rc.variante_id = p_variante_id AND c.sku_id IS NOT NULL
      ) todos
    ON CONFLICT (sucursal_id, sku_id) DO NOTHING;

    PERFORM 1
       FROM stock
      WHERE sucursal_id = p_sucursal_id
        AND sku_id IN (
            SELECT v_sku
            UNION ALL
            SELECT c.sku_id
              FROM receta_componentes rc
              JOIN producto_variantes c ON c.id = rc.insumo_variante_id
             WHERE rc.variante_id = p_variante_id AND c.sku_id IS NOT NULL
        )
      ORDER BY sku_id
      FOR UPDATE;

    INSERT INTO producciones (id, empresa_id, sucursal_id, variante_id, cantidad, observacion, usuario_id)
    VALUES (p_id, p_empresa_id, p_sucursal_id, p_variante_id, p_cantidad, p_observacion, p_usuario_id);

    v_tandas := p_cantidad / v_rendimiento;
    v_obs := 'Producción de ' || p_cantidad::text || ' ' || v_nombre;

    FOR r IN
        SELECT c.id AS insumo_id, c.sku_id, rc.cantidad * c.factor_sku AS base
          FROM receta_componentes rc
          JOIN producto_variantes c ON c.id = rc.insumo_variante_id
         WHERE rc.variante_id = p_variante_id AND c.sku_id IS NOT NULL
         ORDER BY c.sku_id
    LOOP
        v_consumo := round(r.base * v_tandas, 3);
        IF v_consumo <= 0 AND (r.base * v_tandas) > 0 THEN
            v_consumo := 0.001;
        END IF;
        IF v_consumo > 0 THEN
            v_costo := v_costo + fn_kardex_salida(p_empresa_id, p_sucursal_id, r.sku_id, v_consumo,
                                                  'CONSUMO_PRODUCCION', r.insumo_id, NULL, NULL, NULL, NULL,
                                                  p_usuario_id, now(), false, v_obs, p_id);
        END IF;
    END LOOP;

    IF v_controla_lotes THEN
        v_fecha_lima := (now() AT TIME ZONE 'America/Lima')::date;
        INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_fabricacion)
        VALUES (p_empresa_id, v_sku, 'PROD-' || to_char(v_fecha_lima, 'YYYYMMDD'), v_fecha_lima)
        ON CONFLICT (sku_id, codigo) DO UPDATE
            SET fecha_fabricacion = coalesce(lotes.fecha_fabricacion, EXCLUDED.fecha_fabricacion)
        RETURNING id INTO v_lote_id;
    END IF;

    v_unidades := p_cantidad * v_factor;
    INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, costo_unitario, variante_id,
                                   usuario_id, observacion, produccion_id)
    VALUES (p_empresa_id, p_sucursal_id, v_sku, v_lote_id, 'PRODUCCION', v_unidades, round(v_costo / v_unidades, 6),
            p_variante_id, p_usuario_id, v_obs, p_id);

    UPDATE producciones
       SET costo_total = round(v_costo, 4), costo_unitario = round(v_costo / p_cantidad, 6)
     WHERE id = p_id;
    RETURN p_id;
END;
$$;

-- 6. Vista Kardex con produccion_id
CREATE OR REPLACE VIEW v_kardex AS
SELECT m.id, m.empresa_id, m.sucursal_id, m.sku_id, m.secuencia, m.fecha, m.tipo,
       sk.codigo AS sku, sk.nombre AS sku_nombre, l.codigo AS lote, l.fecha_vencimiento,
       CASE WHEN m.cantidad > 0 THEN m.cantidad END  AS entrada,
       CASE WHEN m.cantidad < 0 THEN -m.cantidad END AS salida,
       m.costo_unitario, m.costo_total, m.saldo_cantidad, m.saldo_costo_promedio, m.saldo_valorizado,
       CASE WHEN m.venta_detalle_id IS NOT NULL THEN 'VENTA'
            WHEN m.devolucion_detalle_id IS NOT NULL THEN 'DEVOLUCION'
            WHEN m.compra_detalle_id IS NOT NULL THEN 'COMPRA'
            WHEN m.transferencia_detalle_id IS NOT NULL THEN 'TRANSFERENCIA'
            WHEN m.ajuste_detalle_id IS NOT NULL THEN 'AJUSTE'
            WHEN m.produccion_id IS NOT NULL THEN 'PRODUCCION' END AS documento_tipo,
       coalesce(m.venta_detalle_id, m.devolucion_detalle_id, m.compra_detalle_id,
                m.transferencia_detalle_id, m.ajuste_detalle_id, m.produccion_id) AS documento_detalle_id,
       trim(u.nombres || ' ' || coalesce(u.apellidos, '')) AS usuario,
       m.observacion
  FROM movimientos_stock m
  JOIN skus sk ON sk.id = m.sku_id
  LEFT JOIN lotes l ON l.id = m.lote_id
  LEFT JOIN usuarios u ON u.id = m.usuario_id;

-- 7. Evitar sobre-abonos concurrentes a ventas al crédito
CREATE OR REPLACE FUNCTION tg_venta_pagos_totalizar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_venta_id uuid := coalesce(NEW.venta_id, OLD.venta_id);
    v_total    numeric;
    v_pagado   numeric;
    v_vuelto   numeric;
BEGIN
    SELECT total INTO v_total FROM ventas WHERE id = v_venta_id FOR UPDATE;
    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    SELECT coalesce(sum(monto), 0), coalesce(sum(vuelto), 0)
      INTO v_pagado, v_vuelto
      FROM venta_pagos
     WHERE venta_id = v_venta_id;

    IF v_pagado > v_total THEN
        RAISE EXCEPTION 'El total pagado (%) supera el total de la venta (%)', v_pagado, v_total
            USING ERRCODE = 'CF004';
    END IF;

    UPDATE ventas v
       SET total_pagado = v_pagado,
           vuelto       = v_vuelto
     WHERE v.id = v_venta_id
       AND (v.total_pagado, v.vuelto) IS DISTINCT FROM (v_pagado, v_vuelto);
    RETURN NULL;
END;
$$;
