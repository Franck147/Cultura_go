-- =============================================================================
-- Cultura Fit · 019 · Correcciones de auditoría (caja, vistas, zona horaria y locks)
-- =============================================================================

-- 1. Anulación total: valida turno abierto en la sucursal, anula descuentos en
--    caja asociados al ticket (DESCUENTO_CLIENTE) y registra el reembolso.
CREATE OR REPLACE FUNCTION fn_anular_venta(
    p_venta_id      uuid,
    p_usuario_id    uuid,
    p_motivo        text,
    p_turno_caja_id uuid DEFAULT NULL
) RETURNS ventas
LANGUAGE plpgsql AS $$
DECLARE
    v           ventas%ROWTYPE;
    v_dev_id    uuid;
    v_concepto  uuid;
    v_desc_caja numeric(14, 2) := 0;
BEGIN
    SELECT * INTO v FROM ventas WHERE id = p_venta_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Venta % no existe', p_venta_id USING ERRCODE = 'CF404';
    END IF;
    IF v.estado <> 'COMPLETADA' THEN
        RAISE EXCEPTION 'Solo se anulan ventas COMPLETADAS (venta % está %)', p_venta_id, v.estado USING ERRCODE = 'CF004';
    END IF;
    IF EXISTS (SELECT 1 FROM devoluciones WHERE venta_id = p_venta_id AND estado = 'REGISTRADA') THEN
        RAISE EXCEPTION 'La venta tiene devoluciones parciales; registre una devolución por el saldo' USING ERRCODE = 'CF004';
    END IF;

    IF p_turno_caja_id IS NOT NULL THEN
        PERFORM 1
          FROM turnos_caja t
         WHERE t.id = p_turno_caja_id
           AND t.empresa_id = v.empresa_id
           AND t.sucursal_id = v.sucursal_id
           AND t.estado = 'ABIERTO';
        IF NOT FOUND THEN
            RAISE EXCEPTION 'El turno de caja % no existe, está cerrado o no pertenece a la sucursal', p_turno_caja_id
                USING ERRCODE = 'CF004';
        END IF;
    END IF;

    -- Anular descuentos en caja ligados al ticket para no dejar gastos fantasma ni descuadrar la caja
    WITH anulados AS (
        UPDATE movimientos_caja
           SET estado = 'ANULADO',
               anulado_en = now(),
               anulado_por = p_usuario_id,
               motivo_anulacion = 'Anulación de venta ' || v.serie || '-' || v.numero
         WHERE venta_id = p_venta_id
           AND estado = 'REGISTRADO'
         RETURNING monto
    )
    SELECT coalesce(sum(monto), 0) INTO v_desc_caja FROM anulados;

    INSERT INTO devoluciones (empresa_id, sucursal_id, venta_id, turno_caja_id, usuario_id, tipo,
                              motivo, reintegra_stock, total, monto_reembolsado)
    VALUES (v.empresa_id, v.sucursal_id, v.id, p_turno_caja_id, p_usuario_id, 'ANULACION',
            p_motivo, true, v.total,
            CASE WHEN p_turno_caja_id IS NULL THEN 0 ELSE greatest(least(v.total_pagado, v.total) - v_desc_caja, 0) END)
    RETURNING id INTO v_dev_id;

    INSERT INTO devolucion_detalles (empresa_id, devolucion_id, venta_detalle_id, cantidad, monto, reintegra_stock)
    SELECT v.empresa_id, v_dev_id, d.id, d.cantidad, d.total, true
      FROM venta_detalles d
     WHERE d.venta_id = p_venta_id;

    PERFORM fn_aplicar_inventario_devolucion(v_dev_id);

    IF p_turno_caja_id IS NOT NULL THEN
        SELECT id INTO v_concepto FROM conceptos_caja
         WHERE empresa_id = v.empresa_id AND codigo = 'DEVOLUCION_CLIENTE';

        INSERT INTO movimientos_caja (empresa_id, sucursal_id, turno_caja_id, jornada_id, tipo, concepto_id,
                                      metodo_pago_id, monto, descripcion, devolucion_id, usuario_id)
        SELECT v.empresa_id, t.sucursal_id, t.id, t.jornada_id, 'EGRESO', v_concepto,
               p.metodo_pago_id, sum(p.monto), format('Anulación %s-%s', v.serie, v.numero), v_dev_id, p_usuario_id
          FROM venta_pagos p
          JOIN turnos_caja t ON t.id = p_turno_caja_id
                            AND t.empresa_id = v.empresa_id
                            AND t.sucursal_id = v.sucursal_id
                            AND t.estado = 'ABIERTO'
         WHERE p.venta_id = p_venta_id
         GROUP BY t.sucursal_id, t.id, t.jornada_id, p.metodo_pago_id;
    END IF;

    UPDATE ventas
       SET estado = 'ANULADA', anulada_en = now(), anulada_por = p_usuario_id, motivo_anulacion = p_motivo
     WHERE id = p_venta_id
    RETURNING * INTO v;
    RETURN v;
END;
$$;

-- 2. v_ventas_diarias: FULL OUTER JOIN para no perder devoluciones en días sin ventas
CREATE OR REPLACE VIEW v_ventas_diarias AS
WITH ve AS (
    SELECT empresa_id, sucursal_id, fecha_negocio,
           count(*) FILTER (WHERE estado = 'COMPLETADA')                          AS cantidad_ventas,
           coalesce(sum(total) FILTER (WHERE estado = 'COMPLETADA'), 0)            AS total_ventas,
           count(*) FILTER (WHERE estado = 'ANULADA')                              AS ventas_anuladas,
           coalesce(sum(saldo_pendiente) FILTER (WHERE estado = 'COMPLETADA'), 0)  AS total_credito
      FROM ventas
     WHERE estado <> 'BORRADOR'
     GROUP BY empresa_id, sucursal_id, fecha_negocio
), de AS (
    SELECT empresa_id, sucursal_id, fecha_negocio, sum(total) AS devoluciones
      FROM devoluciones
     WHERE estado = 'REGISTRADA' AND tipo <> 'ANULACION'
     GROUP BY empresa_id, sucursal_id, fecha_negocio
)
SELECT coalesce(ve.empresa_id, de.empresa_id)     AS empresa_id,
       coalesce(ve.sucursal_id, de.sucursal_id)   AS sucursal_id,
       coalesce(ve.fecha_negocio, de.fecha_negocio) AS fecha_negocio,
       coalesce(ve.cantidad_ventas, 0)            AS cantidad_ventas,
       coalesce(ve.total_ventas, 0)               AS total_ventas,
       coalesce(de.devoluciones, 0)               AS devoluciones,
       coalesce(ve.total_ventas, 0) - coalesce(de.devoluciones, 0) AS ventas_netas,
       CASE WHEN coalesce(ve.cantidad_ventas, 0) > 0
            THEN round(ve.total_ventas / ve.cantidad_ventas, 2)
            ELSE 0 END AS ticket_promedio,
       coalesce(ve.ventas_anuladas, 0)            AS ventas_anuladas,
       coalesce(ve.total_credito, 0)              AS total_credito
  FROM ve
  FULL OUTER JOIN de USING (empresa_id, sucursal_id, fecha_negocio);

-- 3. v_lotes_por_vencer: usa fecha de Lima y descarta SKUs eliminados
CREATE OR REPLACE VIEW v_lotes_por_vencer AS
SELECT sl.empresa_id, sl.sucursal_id, l.id AS lote_id, l.codigo AS lote, l.fecha_vencimiento,
       l.fecha_vencimiento - (now() AT TIME ZONE 'America/Lima')::date AS dias_restantes,
       sk.id AS sku_id, sk.codigo AS sku, sk.nombre, sl.cantidad,
       CASE WHEN l.fecha_vencimiento < (now() AT TIME ZONE 'America/Lima')::date THEN 'VENCIDO'
            WHEN l.fecha_vencimiento - (now() AT TIME ZONE 'America/Lima')::date <= cfg.dias_alerta_vencimiento THEN 'POR_VENCER'
            ELSE 'VIGENTE' END AS estado
  FROM stock_lotes sl
  JOIN lotes l ON l.id = sl.lote_id
  JOIN skus sk ON sk.id = sl.sku_id AND sk.deleted_at IS NULL
  JOIN empresa_configuracion cfg ON cfg.empresa_id = sl.empresa_id
 WHERE sl.cantidad > 0 AND l.fecha_vencimiento IS NOT NULL;

-- 4. v_stock_variantes: filtra productos eliminados, agrupa componentes por SKU compartido y tolera combos de servicio
CREATE OR REPLACE VIEW v_stock_variantes AS
WITH base AS (
    SELECT v.empresa_id, s.id AS sucursal_id, v.id AS variante_id, v.producto_id, v.sku_id,
           CASE WHEN v.factor_sku = 1 THEN coalesce(st.cantidad, 0)
                ELSE floor(coalesce(st.cantidad, 0) / v.factor_sku) END AS disponible,
           coalesce(st.cantidad, 0)     AS cantidad_base,
           coalesce(st.stock_minimo, 0) AS stock_minimo,
           coalesce(st.costo_promedio, 0) * v.factor_sku AS costo_promedio
      FROM producto_variantes v
      JOIN productos p ON p.id = v.producto_id AND p.deleted_at IS NULL
      JOIN sucursales s ON s.empresa_id = v.empresa_id AND s.deleted_at IS NULL
      LEFT JOIN stock st ON st.sku_id = v.sku_id AND st.sucursal_id = s.id
     WHERE v.sku_id IS NOT NULL AND v.deleted_at IS NULL
    UNION ALL
    SELECT v.empresa_id, s.id AS sucursal_id, v.id AS variante_id, v.producto_id, NULL::uuid AS sku_id,
           CASE
               WHEN NOT EXISTS (
                   SELECT 1 FROM combo_componentes cc WHERE cc.combo_variante_id = v.id
               ) THEN 0::numeric
               WHEN NOT EXISTS (
                   SELECT 1 FROM combo_componentes cc
                   JOIN producto_variantes c ON c.id = cc.componente_variante_id AND c.deleted_at IS NULL
                   WHERE cc.combo_variante_id = v.id AND c.sku_id IS NOT NULL
               ) THEN 999999::numeric
               ELSE coalesce((
                   SELECT min(floor(coalesce(st.cantidad, 0) / req.req_cant))
                     FROM (
                         SELECT c.sku_id, sum(cc.cantidad * c.factor_sku) AS req_cant
                           FROM combo_componentes cc
                           JOIN producto_variantes c ON c.id = cc.componente_variante_id AND c.deleted_at IS NULL
                          WHERE cc.combo_variante_id = v.id AND c.sku_id IS NOT NULL
                          GROUP BY c.sku_id
                     ) req
                     LEFT JOIN stock st ON st.sku_id = req.sku_id AND st.sucursal_id = s.id
               ), 0)
           END AS disponible,
           NULL::numeric AS cantidad_base, 0::numeric AS stock_minimo, NULL::numeric AS costo_promedio
      FROM producto_variantes v
      JOIN productos p ON p.id = v.producto_id AND p.tipo = 'COMBO' AND p.deleted_at IS NULL
      JOIN sucursales s ON s.empresa_id = v.empresa_id AND s.deleted_at IS NULL
     WHERE v.deleted_at IS NULL
)
SELECT b.*,
       CASE WHEN b.disponible <= 0 THEN 'SIN_STOCK'
            WHEN b.stock_minimo > 0 AND b.cantidad_base <= b.stock_minimo THEN 'BAJO'
            ELSE 'OK' END AS estado_stock
  FROM base b;

-- 5. v_clientes_metricas: descuenta monto_devuelto en total_comprado
CREATE OR REPLACE VIEW v_clientes_metricas AS
SELECT c.id AS cliente_id, c.empresa_id, c.tipo_documento, c.numero_documento, c.nombre_razon_social,
       c.telefono, c.created_at,
       count(v.id)                         AS compras,
       coalesce(sum(greatest(v.total - v.monto_devuelto, 0)), 0) AS total_comprado,
       max(v.fecha_emision)                AS ultima_compra,
       coalesce(sum(v.saldo_pendiente), 0) AS deuda,
       count(v.id) >= 2                    AS es_recurrente
  FROM clientes c
  LEFT JOIN ventas v ON v.cliente_id = c.id AND v.estado = 'COMPLETADA'
 WHERE c.deleted_at IS NULL
 GROUP BY c.id;

-- 6. Locks previos en triggers de totalización para evitar carreras bajo READ COMMITTED
CREATE OR REPLACE FUNCTION tg_cxp_pagos_totalizar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_cxp_id    uuid := coalesce(NEW.cuenta_por_pagar_id, OLD.cuenta_por_pagar_id);
    v_compra_id uuid;
    v_pagado    numeric;
    v_total     numeric;
    v_estado    varchar(12);
BEGIN
    SELECT monto_total, estado, compra_id INTO v_total, v_estado, v_compra_id
      FROM cuentas_por_pagar WHERE id = v_cxp_id FOR UPDATE;

    IF v_estado IS NULL THEN
        RETURN NULL;
    END IF;
    IF v_estado = 'ANULADA' THEN
        RAISE EXCEPTION 'No se pueden registrar pagos sobre una cuenta por pagar ANULADA' USING ERRCODE = 'CF004';
    END IF;

    SELECT coalesce(sum(monto), 0) INTO v_pagado
      FROM cuenta_por_pagar_pagos WHERE cuenta_por_pagar_id = v_cxp_id;

    UPDATE cuentas_por_pagar
       SET monto_pagado = v_pagado,
           estado       = CASE WHEN v_pagado >= v_total THEN 'PAGADA'
                               WHEN v_pagado > 0 THEN 'PARCIAL'
                               ELSE 'PENDIENTE' END
     WHERE id = v_cxp_id;

    IF v_compra_id IS NOT NULL THEN
        UPDATE compras SET monto_pagado = least(total, v_pagado) WHERE id = v_compra_id;
    END IF;
    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tg_venta_pagos_totalizar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_venta_id uuid := coalesce(NEW.venta_id, OLD.venta_id);
BEGIN
    PERFORM 1 FROM ventas WHERE id = v_venta_id FOR UPDATE;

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

-- 7. fn_resumen_turno: evita duplicar monto_inicial si existen múltiples métodos EFECTIVO y filtra eliminados
CREATE OR REPLACE FUNCTION fn_resumen_turno(p_turno_id uuid)
RETURNS TABLE (metodo_pago_id uuid, metodo text, tipo text, monto_inicial numeric,
               cobros numeric, ingresos numeric, egresos numeric, esperado numeric)
LANGUAGE sql STABLE AS $$
    WITH t AS (
        SELECT * FROM turnos_caja WHERE id = p_turno_id
    ), cobros AS (
        SELECT p.metodo_pago_id, sum(p.monto) AS monto
          FROM venta_pagos p
          JOIN ventas v ON v.id = p.venta_id
         WHERE p.turno_caja_id = p_turno_id AND v.estado <> 'BORRADOR'
         GROUP BY p.metodo_pago_id
    ), manuales AS (
        SELECT mc.metodo_pago_id,
               coalesce(sum(mc.monto) FILTER (WHERE mc.tipo = 'INGRESO'), 0) AS ingresos,
               coalesce(sum(mc.monto) FILTER (WHERE mc.tipo = 'EGRESO'), 0) AS egresos
          FROM movimientos_caja mc
         WHERE mc.turno_caja_id = p_turno_id AND mc.estado = 'REGISTRADO'
         GROUP BY mc.metodo_pago_id
    ), metodos_filtrados AS (
        SELECT mp.id, mp.nombre, mp.tipo, mp.orden, t.monto_inicial,
               coalesce(c.monto, 0) AS cobros,
               coalesce(m.ingresos, 0) AS ingresos,
               coalesce(m.egresos, 0) AS egresos,
               row_number() OVER (PARTITION BY mp.tipo ORDER BY mp.orden, mp.id) AS rn_tipo
          FROM t
          JOIN metodos_pago mp ON mp.empresa_id = t.empresa_id AND mp.deleted_at IS NULL
          LEFT JOIN cobros c ON c.metodo_pago_id = mp.id
          LEFT JOIN manuales m ON m.metodo_pago_id = mp.id
         WHERE (mp.tipo = 'EFECTIVO' AND mp.activo) OR c.monto IS NOT NULL OR m.metodo_pago_id IS NOT NULL
    )
    SELECT mf.id, mf.nombre, mf.tipo,
           CASE WHEN mf.tipo = 'EFECTIVO' AND mf.rn_tipo = 1 THEN mf.monto_inicial ELSE 0 END,
           mf.cobros,
           mf.ingresos,
           mf.egresos,
           CASE WHEN mf.tipo = 'EFECTIVO' AND mf.rn_tipo = 1 THEN mf.monto_inicial ELSE 0 END
             + mf.cobros + mf.ingresos - mf.egresos
      FROM metodos_filtrados mf
     ORDER BY mf.orden;
$$;
