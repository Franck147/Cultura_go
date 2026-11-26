-- =============================================================================
-- Cultura Fit · Prueba de humo del modelo (requiere seeds 001 y 002)
-- Ejecuta un día completo de operación en la Sucursal 1 y verifica stock,
-- Kardex, FEFO, costos, caja, reglas de integridad y vistas. Todo dentro de
-- una transacción que termina en ROLLBACK: la base queda intacta.
-- =============================================================================
BEGIN;

CREATE FUNCTION pg_temp.ok(p_cond boolean, p_msg text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    IF p_cond IS NOT TRUE THEN
        RAISE EXCEPTION 'FALLO: %', p_msg;
    END IF;
    RAISE NOTICE 'OK  %', p_msg;
END;
$$;

CREATE FUNCTION pg_temp.cerca(a numeric, b numeric) RETURNS boolean
LANGUAGE sql AS $$ SELECT abs(a - b) < 0.0001 $$;

CREATE FUNCTION pg_temp.nueva_venta(p_tipo text, p_serie text, p_turno uuid, p_cliente uuid DEFAULT NULL) RETURNS uuid
LANGUAGE plpgsql AS $$
DECLARE
    t turnos_caja%ROWTYPE;
    s series%ROWTYPE;
    c clientes%ROWTYPE;
    v_id uuid;
BEGIN
    SELECT * INTO t FROM turnos_caja WHERE id = p_turno;
    SELECT * INTO s FROM series WHERE empresa_id = t.empresa_id AND serie = p_serie AND tipo_comprobante = p_tipo;
    IF p_cliente IS NOT NULL THEN
        SELECT * INTO c FROM clientes WHERE id = p_cliente;
    END IF;
    INSERT INTO ventas (empresa_id, sucursal_id, caja_id, turno_caja_id, jornada_id, usuario_id, cliente_id,
                        cliente_tipo_documento, cliente_numero_documento, cliente_nombre,
                        tipo_comprobante, serie_id, serie, numero)
    VALUES (t.empresa_id, t.sucursal_id, t.caja_id, t.id, t.jornada_id, t.abierto_por, c.id,
            c.tipo_documento, c.numero_documento, c.nombre_razon_social,
            p_tipo, s.id, s.serie, fn_siguiente_correlativo(s.id))
    RETURNING id INTO v_id;
    RETURN v_id;
END;
$$;

CREATE FUNCTION pg_temp.linea(p_venta uuid, p_item int, p_codigo text, p_cantidad numeric, p_precio numeric) RETURNS uuid
LANGUAGE plpgsql AS $$
DECLARE
    v_total numeric := round(p_cantidad * p_precio, 2);
    v_valor numeric := round(v_total / 1.18, 2);
    v_id    uuid;
BEGIN
    INSERT INTO venta_detalles (empresa_id, venta_id, item, variante_id, producto_id, codigo, descripcion, unidad_medida,
                                cantidad, precio_unitario, valor_unitario, valor_venta, igv, total)
    SELECT pv.empresa_id, p_venta, p_item, pv.id, p.id, pv.codigo, p.nombre || coalesce(' ' || pv.nombre, ''), p.unidad_medida,
           p_cantidad, p_precio, round(p_precio / 1.18, 6), v_valor, v_total - v_valor, v_total
      FROM producto_variantes pv
      JOIN productos p ON p.id = pv.producto_id
      JOIN ventas v ON v.id = p_venta AND v.empresa_id = pv.empresa_id
     WHERE pv.codigo = p_codigo
    RETURNING id INTO v_id;
    RETURN v_id;
END;
$$;

CREATE FUNCTION pg_temp.totalizar(p_venta uuid) RETURNS void
LANGUAGE sql AS $$
    UPDATE ventas v
       SET op_gravadas = s.valor, igv = s.igv, total = s.total
      FROM (SELECT sum(valor_venta) AS valor, sum(igv) AS igv, sum(total) AS total
              FROM venta_detalles WHERE venta_id = p_venta) s
     WHERE v.id = p_venta;
$$;

CREATE FUNCTION pg_temp.pagar(p_venta uuid, p_metodo text, p_monto numeric, p_recibido numeric DEFAULT NULL) RETURNS void
LANGUAGE sql AS $$
    INSERT INTO venta_pagos (empresa_id, venta_id, sucursal_id, metodo_pago_id, turno_caja_id, monto, monto_recibido, referencia, usuario_id)
    SELECT v.empresa_id, v.id, v.sucursal_id, m.id, v.turno_caja_id, p_monto, p_recibido,
           CASE WHEN m.requiere_referencia THEN 'OP-0001' END, v.usuario_id
      FROM ventas v
      JOIN metodos_pago m ON m.empresa_id = v.empresa_id AND m.codigo = p_metodo
     WHERE v.id = p_venta;
$$;

CREATE FUNCTION pg_temp.stock(p_sucursal uuid, p_sku text) RETURNS numeric
LANGUAGE sql AS $$
    SELECT coalesce((SELECT st.cantidad FROM stock st JOIN skus s ON s.id = st.sku_id
                      WHERE st.sucursal_id = p_sucursal AND s.codigo = p_sku), 0)
$$;

CREATE FUNCTION pg_temp.stock_lote(p_sucursal uuid, p_lote text) RETURNS numeric
LANGUAGE sql AS $$
    SELECT coalesce((SELECT sl.cantidad FROM stock_lotes sl JOIN lotes l ON l.id = sl.lote_id
                      WHERE sl.sucursal_id = p_sucursal AND l.codigo = p_lote), 0)
$$;

DO $$
DECLARE
    e uuid; s1 uuid; s2 uuid; s3 uuid; caja1 uuid; admin uuid; cajero uuid; prov uuid;
    efectivo uuid; jornada uuid; turno uuid;
    v1 uuid; v2 uuid; v4 uuid; v5 uuid; vx uuid;
    d_scoop uuid; d_choc5 uuid; d_combo uuid; d_v5 uuid;
    dev uuid; tr uuid; compra uuid; n numeric; t record;
BEGIN
    SELECT id INTO e FROM empresas WHERE ruc = '20000000001';
    SELECT id INTO s1 FROM sucursales WHERE empresa_id = e AND codigo = 'S01';
    SELECT id INTO s2 FROM sucursales WHERE empresa_id = e AND codigo = 'S02';
    SELECT id INTO s3 FROM sucursales WHERE empresa_id = e AND codigo = 'S03';
    SELECT id INTO caja1 FROM cajas WHERE sucursal_id = s1;
    SELECT id INTO admin FROM usuarios WHERE email = 'admin@culturafit.test';
    SELECT id INTO cajero FROM usuarios WHERE email = 'cajero1@culturafit.test';
    SELECT id INTO prov FROM proveedores WHERE empresa_id = e LIMIT 1;
    SELECT id INTO efectivo FROM metodos_pago WHERE empresa_id = e AND codigo = 'EFECTIVO';
    PERFORM set_config('app.usuario_id', admin::text, true);
    PERFORM set_config('app.empresa_id', e::text, true);

    -- 1. Provisionamiento automático -------------------------------------------------
    PERFORM pg_temp.ok((SELECT count(*) FROM roles WHERE empresa_id = e) = 5, 'provisionamiento: 5 roles base');
    PERFORM pg_temp.ok((SELECT count(*) FROM metodos_pago WHERE empresa_id = e) = 5, 'provisionamiento: 5 métodos de pago');
    PERFORM pg_temp.ok((SELECT count(*) FROM sucursal_metodos_pago WHERE empresa_id = e) = 15, 'métodos habilitados en las 3 sucursales');
    PERFORM pg_temp.ok((SELECT count(*) FROM rol_permisos rp JOIN roles r ON r.id = rp.rol_id
                         WHERE r.empresa_id = e AND r.codigo = 'CAJERO') = 17, 'matriz RBAC del cajero');
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'WHEY-GS-CHOC') = 592 AND pg_temp.stock(s2, 'WHEY-GS-CHOC') = 148,
                       'stock inicial cargado vía Kardex');

    -- 2. Jornada y turno ---------------------------------------------------------------
    INSERT INTO jornadas (empresa_id, sucursal_id, fecha_operacion, monto_inicial, abierta_por)
    VALUES (e, s1, current_date, 100, admin) RETURNING id INTO jornada;
    INSERT INTO turnos_caja (empresa_id, sucursal_id, caja_id, jornada_id, monto_inicial, abierto_por)
    VALUES (e, s1, caja1, jornada, 100, cajero) RETURNING id INTO turno;
    BEGIN
        INSERT INTO turnos_caja (empresa_id, sucursal_id, caja_id, jornada_id, abierto_por) VALUES (e, s1, caja1, jornada, admin);
        RAISE EXCEPTION 'FALLO: se permitió un segundo turno abierto en la misma caja';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'OK  un solo turno abierto por caja';
    END;

    -- 3. Venta con SKU compartido, combo, servicio y pago mixto ----------------------------
    v1 := pg_temp.nueva_venta('TICKET', 'T001', turno);
    d_choc5 := pg_temp.linea(v1, 1, 'ON-GS-CHOC-5LB', 1, 389.00);
    d_scoop := pg_temp.linea(v1, 2, 'ON-GS-CHOC-SCOOP', 3, 6.00);
    PERFORM pg_temp.linea(v1, 3, 'SRV-BATIDO', 1, 12.00);
    d_combo := pg_temp.linea(v1, 4, 'COMBO-VOLUMEN', 1, 479.00);
    PERFORM pg_temp.totalizar(v1);
    PERFORM pg_temp.pagar(v1, 'YAPE', 500);
    PERFORM pg_temp.pagar(v1, 'EFECTIVO', 398, 400);
    PERFORM fn_confirmar_venta(v1);

    SELECT * INTO t FROM ventas WHERE id = v1;
    PERFORM pg_temp.ok(t.estado = 'COMPLETADA' AND t.total = 898 AND t.total_pagado = 898 AND t.vuelto = 2
                       AND t.estado_pago = 'PAGADO', 'venta confirmada: total 898, pago mixto, vuelto 2');
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'WHEY-GS-CHOC') = 441, 'SKU compartido: 592 - 74 (pote) - 3 (scoops) - 74 (combo) = 441');
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'CREA-MT-PLAT-400') = 9, 'combo descuenta componente creatina');
    PERFORM pg_temp.ok(pg_temp.stock_lote(s1, 'GSC-2703') = 219 AND pg_temp.stock_lote(s1, 'GSC-2709') = 222,
                       'FEFO: consume primero el lote que vence antes');
    PERFORM pg_temp.ok((SELECT round(costo_unitario, 2) FROM venta_detalles WHERE id = d_choc5) = 250.00,
                       'costo de venta del pote = 250.00 (promedio Kardex)');
    PERFORM pg_temp.ok((SELECT round(costo_unitario, 2) FROM venta_detalles WHERE id = d_combo) = 320.00,
                       'costo del combo = whey 250 + creatina 70');
    PERFORM pg_temp.ok((SELECT correlativo_actual FROM series WHERE empresa_id = e AND serie = 'T001') = 1,
                       'correlativo T001 = 1');

    -- 4. Stock insuficiente ------------------------------------------------------------
    BEGIN
        v2 := pg_temp.nueva_venta('TICKET', 'T001', turno);
        PERFORM pg_temp.linea(v2, 1, 'ON-GS-VAIN-5LB', 10, 389.00);
        PERFORM pg_temp.totalizar(v2);
        PERFORM pg_temp.pagar(v2, 'EFECTIVO', 3890);
        PERFORM fn_confirmar_venta(v2);
        RAISE EXCEPTION 'FALLO: se vendió sin stock';
    EXCEPTION WHEN SQLSTATE 'CF002' THEN
        RAISE NOTICE 'OK  venta sin stock rechazada (CF002)';
    END;

    -- 5. Inmutabilidad -------------------------------------------------------------------
    BEGIN
        UPDATE movimientos_stock SET observacion = 'x' WHERE sucursal_id = s1;
        RAISE EXCEPTION 'FALLO: se modificó el Kardex';
    EXCEPTION WHEN SQLSTATE 'CF001' THEN RAISE NOTICE 'OK  Kardex inmutable';
    END;
    BEGIN
        UPDATE stock SET cantidad = 999 WHERE sucursal_id = s1;
        RAISE EXCEPTION 'FALLO: se escribió stock fuera del Kardex';
    EXCEPTION WHEN SQLSTATE 'CF001' THEN RAISE NOTICE 'OK  stock solo cambia vía Kardex';
    END;
    BEGIN
        UPDATE ventas SET total = 1 WHERE id = v1;
        RAISE EXCEPTION 'FALLO: se modificó una venta emitida';
    EXCEPTION WHEN SQLSTATE 'CF001' THEN RAISE NOTICE 'OK  venta emitida inmutable';
    END;
    BEGIN
        UPDATE venta_detalles SET cantidad = 9 WHERE id = d_choc5;
        RAISE EXCEPTION 'FALLO: se modificó una línea de venta emitida';
    EXCEPTION WHEN SQLSTATE 'CF001' THEN RAISE NOTICE 'OK  líneas de venta emitida inmutables';
    END;
    BEGIN
        DELETE FROM ventas WHERE id = v1;
        RAISE EXCEPTION 'FALLO: se eliminó una venta emitida';
    EXCEPTION WHEN SQLSTATE 'CF001' THEN RAISE NOTICE 'OK  venta emitida no se elimina';
    END;
    UPDATE stock SET stock_minimo = 400
     WHERE sucursal_id = s1 AND sku_id = (SELECT id FROM skus WHERE empresa_id = e AND codigo = 'WHEY-GS-CHOC');
    PERFORM pg_temp.ok(true, 'stock mínimo sí es editable');

    -- 6. Devolución parcial (reingresa al mismo lote y costo) ---------------------------
    INSERT INTO devoluciones (empresa_id, sucursal_id, venta_id, usuario_id, tipo, motivo_codigo, motivo, total)
    VALUES (e, s1, v1, admin, 'DEVOLUCION_PARCIAL', '07', 'Devuelve 2 scoops', 12.00) RETURNING id INTO dev;
    INSERT INTO devolucion_detalles (empresa_id, devolucion_id, venta_detalle_id, cantidad, monto)
    VALUES (e, dev, d_scoop, 2, 12.00);
    PERFORM fn_aplicar_inventario_devolucion(dev);
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'WHEY-GS-CHOC') = 443 AND pg_temp.stock_lote(s1, 'GSC-2703') = 221,
                       'devolución parcial reingresa 2 scoops al lote de origen');
    BEGIN
        PERFORM fn_aplicar_inventario_devolucion(dev);
        RAISE EXCEPTION 'FALLO: devolución aplicada dos veces';
    EXCEPTION WHEN SQLSTATE 'CF005' THEN RAISE NOTICE 'OK  devolución idempotente (CF005)';
    END;
    BEGIN
        INSERT INTO devoluciones (empresa_id, sucursal_id, venta_id, usuario_id, tipo, motivo, total)
        VALUES (e, s1, v1, admin, 'DEVOLUCION_PARCIAL', 'Exceso', 12.00) RETURNING id INTO vx;
        INSERT INTO devolucion_detalles (empresa_id, devolucion_id, venta_detalle_id, cantidad, monto)
        VALUES (e, vx, d_scoop, 2, 12.00);
        RAISE EXCEPTION 'FALLO: se devolvió más de lo vendido';
    EXCEPTION WHEN SQLSTATE 'CF004' THEN RAISE NOTICE 'OK  no se devuelve más de lo vendido';
    END;

    -- 7. Transferencia S1 -> S2 ---------------------------------------------------------
    INSERT INTO transferencias (empresa_id, sucursal_origen_id, sucursal_destino_id, creado_por)
    VALUES (e, s1, s2, admin) RETURNING id INTO tr;
    INSERT INTO transferencia_detalles (empresa_id, transferencia_id, sku_id, cantidad_enviada)
    SELECT e, tr, id, CASE codigo WHEN 'WHEY-GS-CHOC' THEN 74 ELSE 1 END
      FROM skus WHERE empresa_id = e AND codigo IN ('WHEY-GS-CHOC', 'CREA-MT-PLAT-400');
    PERFORM fn_despachar_transferencia(tr, admin);
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'WHEY-GS-CHOC') = 369 AND pg_temp.stock_lote(s1, 'GSC-2703') = 147
                       AND pg_temp.stock(s1, 'CREA-MT-PLAT-400') = 8, 'despacho descuenta origen con FEFO');
    PERFORM pg_temp.ok(pg_temp.stock(s2, 'WHEY-GS-CHOC') = 148, 'destino no cambia mientras está EN_TRANSITO');
    PERFORM fn_recibir_transferencia(tr, admin);
    PERFORM pg_temp.ok(pg_temp.stock(s2, 'WHEY-GS-CHOC') = 222 AND pg_temp.stock_lote(s2, 'GSC-2703') = 74
                       AND pg_temp.stock(s2, 'CREA-MT-PLAT-400') = 6, 'recepción ingresa al destino con el mismo lote');
    PERFORM pg_temp.ok(pg_temp.cerca((SELECT costo_promedio FROM stock st JOIN skus k ON k.id = st.sku_id
                                       WHERE st.sucursal_id = s2 AND k.codigo = 'WHEY-GS-CHOC'), 250.0 / 74),
                       'la transferencia traslada el costo promedio');
    PERFORM pg_temp.ok((SELECT estado FROM transferencias WHERE id = tr) = 'RECIBIDA', 'transferencia RECIBIDA');

    -- 8. Venta que cruza dos lotes (FEFO con reparto) -----------------------------------
    v5 := pg_temp.nueva_venta('TICKET', 'T001', turno);
    d_v5 := pg_temp.linea(v5, 1, 'ON-GS-CHOC-5LB', 3, 389.00);
    PERFORM pg_temp.totalizar(v5);
    PERFORM pg_temp.pagar(v5, 'TARJETA', 1167);
    PERFORM fn_confirmar_venta(v5);
    PERFORM pg_temp.ok(pg_temp.stock_lote(s1, 'GSC-2703') = 0 AND pg_temp.stock_lote(s1, 'GSC-2709') = 147
                       AND (SELECT count(*) FROM movimientos_stock WHERE venta_detalle_id = d_v5) = 2,
                       'FEFO reparte 222 scoops: 147 del lote 2703 + 75 del lote 2709');

    -- 9. Compra con lote nuevo: costo promedio ponderado ---------------------------------
    INSERT INTO compras (empresa_id, sucursal_id, proveedor_id, tipo_documento, serie, numero, subtotal, igv, total, usuario_id)
    VALUES (e, s1, prov, 'FACTURA', 'F001', '000123', 540, 97.20, 637.20, admin) RETURNING id INTO compra;
    INSERT INTO compra_detalles (empresa_id, compra_id, item, variante_id, cantidad, costo_unitario, subtotal, igv, total,
                                 codigo_lote, fecha_vencimiento)
    SELECT e, compra, 1, id, 2, 270, 540, 97.20, 637.20, 'gsv-2712', DATE '2027-12-31'
      FROM producto_variantes WHERE empresa_id = e AND codigo = 'ON-GS-VAIN-5LB';
    PERFORM fn_registrar_compra(compra, admin);
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'WHEY-GS-VAIN-5LB') = 6 AND pg_temp.stock_lote(s1, 'GSV-2712') = 2,
                       'compra suma stock y crea el lote');
    PERFORM pg_temp.ok(pg_temp.cerca((SELECT costo_promedio FROM stock st JOIN skus k ON k.id = st.sku_id
                                       WHERE st.sucursal_id = s1 AND k.codigo = 'WHEY-GS-VAIN-5LB'), 260),
                       'costo promedio ponderado (4 x 255 + 2 x 270) / 6 = 260');
    PERFORM pg_temp.ok((SELECT costo_referencial FROM producto_variantes WHERE empresa_id = e AND codigo = 'ON-GS-VAIN-5LB') = 270,
                       'la compra actualiza el costo referencial de la variante');
    PERFORM fn_anular_compra(compra, admin, 'Prueba de anulación');
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'WHEY-GS-VAIN-5LB') = 4, 'anular compra revierte el stock');

    -- 10. Reglas tributarias ---------------------------------------------------------------
    BEGIN
        vx := pg_temp.nueva_venta('BOLETA', 'B001', turno);
        PERFORM pg_temp.linea(vx, 1, 'COMBO-VOLUMEN', 2, 479.00);
        PERFORM pg_temp.totalizar(vx);
        PERFORM pg_temp.pagar(vx, 'EFECTIVO', 958);
        PERFORM fn_confirmar_venta(vx);
        RAISE EXCEPTION 'FALLO: boleta > S/ 700 sin identificar cliente';
    EXCEPTION WHEN SQLSTATE 'CF004' THEN RAISE NOTICE 'OK  boleta > S/ 700 exige documento del cliente';
    END;
    BEGIN
        INSERT INTO ventas (empresa_id, sucursal_id, usuario_id, tipo_comprobante, cliente_tipo_documento, cliente_numero_documento)
        VALUES (e, s1, admin, 'FACTURA', '1', '12345678');
        RAISE EXCEPTION 'FALLO: factura con DNI';
    EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK  factura exige RUC';
    END;
    BEGIN
        INSERT INTO clientes (empresa_id, tipo_documento, numero_documento, nombre_razon_social)
        VALUES (e, '6', '20000000002', 'RUC inválido');
        RAISE EXCEPTION 'FALLO: RUC con dígito verificador inválido';
    EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK  RUC validado con módulo 11';
    END;

    -- 11. Anulación ---------------------------------------------------------------------
    BEGIN
        PERFORM fn_anular_venta(v1, admin, 'No procede', turno);
        RAISE EXCEPTION 'FALLO: se anuló una venta con devolución parcial';
    EXCEPTION WHEN SQLSTATE 'CF004' THEN RAISE NOTICE 'OK  venta con devolución parcial no se anula entera';
    END;
    v4 := pg_temp.nueva_venta('TICKET', 'T001', turno);
    PERFORM pg_temp.linea(v4, 1, 'CF-SHAKER-600', 2, 25.00);
    PERFORM pg_temp.totalizar(v4);
    PERFORM pg_temp.pagar(v4, 'EFECTIVO', 50, 50);
    PERFORM fn_confirmar_venta(v4);
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'SHAKER-CF-600') = 18, 'venta de shakers descuenta stock');
    PERFORM fn_anular_venta(v4, admin, 'Cliente desistió', turno);
    PERFORM pg_temp.ok(pg_temp.stock(s1, 'SHAKER-CF-600') = 20 AND (SELECT estado FROM ventas WHERE id = v4) = 'ANULADA',
                       'anulación reingresa stock y marca ANULADA');
    PERFORM pg_temp.ok((SELECT sum(monto) FROM movimientos_caja WHERE turno_caja_id = turno AND tipo = 'EGRESO') = 50,
                       'anulación registra el egreso de caja por lo cobrado');

    -- 12. Caja: ingresos/egresos y cierre ciego -------------------------------------------
    INSERT INTO movimientos_caja (empresa_id, sucursal_id, turno_caja_id, jornada_id, tipo, concepto_id, metodo_pago_id, monto, descripcion, usuario_id)
    SELECT e, s1, turno, jornada, tipo, id, efectivo, CASE tipo WHEN 'INGRESO' THEN 50 ELSE 20 END, nombre, cajero
      FROM conceptos_caja WHERE empresa_id = e AND codigo IN ('FONDO_CAJA', 'GASTO_OPERATIVO');
    PERFORM fn_cerrar_turno(turno, cajero, 'CIEGO', jsonb_build_object(efectivo::text, 525));
    SELECT * INTO t FROM turnos_caja WHERE id = turno;
    PERFORM pg_temp.ok(t.monto_esperado = 528 AND t.monto_final = 525 AND t.diferencia = -3,
                       'arqueo: esperado 100 + 398 + 50 + 50 - 20 - 50 = 528; contado 525; faltante -3');
    PERFORM pg_temp.ok((SELECT count(*) FROM turno_arqueos WHERE turno_id = turno) = 3, 'arqueo por método (efectivo, Yape, tarjeta)');
    PERFORM fn_cerrar_jornada(jornada, admin);
    SELECT * INTO t FROM jornadas WHERE id = jornada;
    PERFORM pg_temp.ok(t.estado = 'CERRADA' AND t.cantidad_ventas = 2 AND t.total_ventas = 2065
                       AND t.total_ingresos = 50 AND t.total_egresos = 70, 'cierre de jornada consolida 2 ventas por S/ 2065');

    -- 13. Vistas ------------------------------------------------------------------------
    PERFORM pg_temp.ok((SELECT disponible FROM v_stock_variantes sv JOIN producto_variantes pv ON pv.id = sv.variante_id
                         WHERE sv.sucursal_id = s1 AND pv.codigo = 'ON-GS-CHOC-5LB') = 1,
                       'v_stock_variantes: 147 scoops = 1 pote cerrado disponible');
    PERFORM pg_temp.ok((SELECT disponible FROM v_stock_variantes sv JOIN producto_variantes pv ON pv.id = sv.variante_id
                         WHERE sv.sucursal_id = s1 AND pv.codigo = 'COMBO-VOLUMEN') = 1,
                       'v_stock_variantes: combos armables = min(componentes)');
    PERFORM pg_temp.ok((SELECT estado_stock FROM v_stock_variantes sv JOIN producto_variantes pv ON pv.id = sv.variante_id
                         WHERE sv.sucursal_id = s3 AND pv.codigo = 'ON-GS-CHOC-5LB') = 'SIN_STOCK',
                       'v_stock_variantes: Sucursal 3 sin stock');
    SELECT * INTO t FROM v_ventas_diarias WHERE sucursal_id = s1 AND fecha_negocio = (now() AT TIME ZONE 'America/Lima')::date;
    PERFORM pg_temp.ok(t.total_ventas = 2065 AND t.devoluciones = 12 AND t.ventas_netas = 2053 AND t.ventas_anuladas = 1,
                       'v_ventas_diarias: 2065 brutas - 12 devueltas = 2053 netas, 1 anulada');
    PERFORM pg_temp.ok((SELECT string_agg(metodo || '=' || total, ',' ORDER BY metodo) FROM v_cobros_por_metodo
                         WHERE sucursal_id = s1) = 'Efectivo=398.00,Tarjeta=1167.00,Yape=500.00',
                       'v_cobros_por_metodo: cómo te pagan hoy');
    PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM v_reponer_pronto WHERE sucursal_id = s1 AND sku = 'WHEY-GS-CHOC'),
                       'v_reponer_pronto detecta stock bajo el mínimo');
    PERFORM pg_temp.ok((SELECT count(*) FROM v_kardex WHERE sucursal_id = s1) > 0
                       AND (SELECT count(*) FROM v_lotes_por_vencer) > 0
                       AND (SELECT count(*) FROM v_inventario_valorizado) > 0
                       AND (SELECT count(*) FROM v_clientes_metricas) > 0
                       AND (SELECT count(*) FROM v_turnos_resumen) > 0
                       AND (SELECT count(*) FROM v_jornadas_resumen) > 0
                       AND (SELECT count(*) FROM v_ventas_por_producto) > 0
                       AND (SELECT count(*) FROM v_ventas_por_empleado) > 0, 'vistas de reportes responden');

    -- 14. Invariantes globales del inventario --------------------------------------------
    PERFORM pg_temp.ok(NOT EXISTS (
        SELECT 1 FROM stock st
         WHERE st.cantidad <> coalesce((SELECT sum(m.cantidad) FROM movimientos_stock m
                                         WHERE m.sucursal_id = st.sucursal_id AND m.sku_id = st.sku_id), 0)),
        'invariante: stock = suma del Kardex en cada sucursal/SKU');
    PERFORM pg_temp.ok(NOT EXISTS (
        SELECT 1 FROM stock_lotes sl
         WHERE sl.cantidad <> coalesce((SELECT sum(m.cantidad) FROM movimientos_stock m
                                         WHERE m.sucursal_id = sl.sucursal_id AND m.lote_id = sl.lote_id), 0)),
        'invariante: stock por lote = suma del Kardex por lote');
    PERFORM pg_temp.ok(NOT EXISTS (
        SELECT 1 FROM stock st
          JOIN LATERAL (SELECT m.saldo_cantidad FROM movimientos_stock m
                         WHERE m.sucursal_id = st.sucursal_id AND m.sku_id = st.sku_id
                         ORDER BY m.secuencia DESC LIMIT 1) ult ON true
         WHERE ult.saldo_cantidad <> st.cantidad),
        'invariante: el último saldo del Kardex coincide con el stock');

    -- 15. Auditoría y sincronización -------------------------------------------------------
    PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM auditoria WHERE tabla = 'ventas' AND registro_id = v4 AND usuario_id = admin
                                 AND cambios_despues ->> 'estado' = 'ANULADA'), 'auditoría registra quién anuló la venta');
    PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM auditoria WHERE cambios_despues ? 'password_hash'),
                       'auditoría no guarda secretos');
    DELETE FROM codigos_barra WHERE empresa_id = e AND codigo = '2000000000042';
    PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM sync_eliminaciones WHERE tabla = 'codigos_barra'),
                       'sync: borrado físico deja tombstone para el POS offline');
    BEGIN
        UPDATE series SET activo = false WHERE empresa_id = e AND serie = 'T003';
        PERFORM fn_siguiente_correlativo((SELECT id FROM series WHERE empresa_id = e AND serie = 'T003'));
        RAISE EXCEPTION 'FALLO: correlativo de serie inactiva';
    EXCEPTION WHEN SQLSTATE 'CF003' THEN RAISE NOTICE 'OK  serie inactiva no numera (CF003)';
    END;

    RAISE NOTICE '== PRUEBA DE HUMO COMPLETA ==';
END;
$$;

ROLLBACK;
