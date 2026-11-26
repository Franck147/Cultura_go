-- =============================================================================
-- Cultura Fit · 012 · Provisionamiento de empresas y operaciones transaccionales
--
-- Funciones que el backend invoca dentro de su transacción. Concentran las
-- reglas que deben ser atómicas sin importar el cliente (API online, sync
-- offline, panel web): confirmar/anular ventas, devoluciones, compras,
-- transferencias, ajustes y cierres de caja.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Provisionamiento: toda empresa nueva nace con configuración, métodos de
-- pago, roles base con permisos y conceptos de caja. Idempotente.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_provisionar_empresa(p_empresa_id uuid) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO empresa_configuracion (empresa_id) VALUES (p_empresa_id)
    ON CONFLICT (empresa_id) DO NOTHING;

    INSERT INTO metodos_pago (empresa_id, codigo, nombre, tipo, permite_vuelto, requiere_referencia, es_sistema, orden)
    VALUES (p_empresa_id, 'EFECTIVO', 'Efectivo', 'EFECTIVO', true, false, true, 1),
           (p_empresa_id, 'YAPE', 'Yape', 'BILLETERA', false, true, true, 2),
           (p_empresa_id, 'PLIN', 'Plin', 'BILLETERA', false, true, true, 3),
           (p_empresa_id, 'TARJETA', 'Tarjeta', 'TARJETA', false, true, true, 4),
           (p_empresa_id, 'TRANSFERENCIA', 'Transferencia bancaria', 'TRANSFERENCIA', false, true, true, 5)
    ON CONFLICT (empresa_id, codigo) DO NOTHING;

    INSERT INTO roles (empresa_id, codigo, nombre, descripcion, es_sistema)
    VALUES (p_empresa_id, 'ADMINISTRADOR', 'Administrador', 'Acceso total a la empresa', true),
           (p_empresa_id, 'SUPERVISOR', 'Supervisor', 'Gestión operativa de sucursales, caja e inventario', true),
           (p_empresa_id, 'CAJERO', 'Cajero', 'Ventas, cobros y turnos de caja', true),
           (p_empresa_id, 'ALMACENERO', 'Almacenero', 'Inventario, compras y transferencias', true),
           (p_empresa_id, 'VENDEDOR', 'Vendedor', 'Ventas y atención de clientes', true)
    ON CONFLICT (empresa_id, codigo) DO NOTHING;

    INSERT INTO rol_permisos (empresa_id, rol_id, permiso_id)
    SELECT p_empresa_id, r.id, p.id
      FROM permisos_rol_base b
      JOIN roles r ON r.empresa_id = p_empresa_id AND r.codigo = b.rol_codigo
      JOIN permisos p ON p.codigo = b.permiso_codigo
    ON CONFLICT (rol_id, permiso_id) DO NOTHING;

    INSERT INTO conceptos_caja (empresa_id, tipo, codigo, nombre, es_sistema)
    VALUES (p_empresa_id, 'INGRESO', 'FONDO_CAJA', 'Fondo / caja chica', true),
           (p_empresa_id, 'INGRESO', 'OTROS_INGRESOS', 'Otros ingresos', true),
           (p_empresa_id, 'EGRESO', 'GASTO_OPERATIVO', 'Gastos operativos', true),
           (p_empresa_id, 'EGRESO', 'PAGO_PROVEEDOR', 'Pago a proveedor', true),
           (p_empresa_id, 'EGRESO', 'RETIRO', 'Retiro de efectivo', true),
           (p_empresa_id, 'EGRESO', 'DEVOLUCION_CLIENTE', 'Devolución a cliente', true),
           (p_empresa_id, 'EGRESO', 'OTROS_EGRESOS', 'Otros egresos', true)
    ON CONFLICT DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION tg_empresa_provisionar() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM fn_provisionar_empresa(NEW.id);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_empresas_provisionar
    AFTER INSERT ON empresas
    FOR EACH ROW EXECUTE FUNCTION tg_empresa_provisionar();

-- Sucursal nueva hereda todos los métodos de pago; método nuevo se habilita en todas las sucursales
CREATE OR REPLACE FUNCTION tg_habilitar_metodos_sucursal() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_TABLE_NAME = 'sucursales' THEN
        INSERT INTO sucursal_metodos_pago (empresa_id, sucursal_id, metodo_pago_id)
        SELECT NEW.empresa_id, NEW.id, m.id FROM metodos_pago m
         WHERE m.empresa_id = NEW.empresa_id AND m.activo AND m.deleted_at IS NULL
        ON CONFLICT (sucursal_id, metodo_pago_id) DO NOTHING;
    ELSE
        INSERT INTO sucursal_metodos_pago (empresa_id, sucursal_id, metodo_pago_id)
        SELECT NEW.empresa_id, s.id, NEW.id FROM sucursales s
         WHERE s.empresa_id = NEW.empresa_id AND s.deleted_at IS NULL
        ON CONFLICT (sucursal_id, metodo_pago_id) DO NOTHING;
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_sucursales_metodos
    AFTER INSERT ON sucursales
    FOR EACH ROW EXECUTE FUNCTION tg_habilitar_metodos_sucursal();

CREATE TRIGGER trg_metodos_pago_sucursales
    AFTER INSERT ON metodos_pago
    FOR EACH ROW EXECUTE FUNCTION tg_habilitar_metodos_sucursal();

-- -----------------------------------------------------------------------------
-- VENTAS
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_confirmar_venta(p_venta_id uuid, p_permitir_negativo boolean DEFAULT false)
RETURNS ventas
LANGUAGE plpgsql AS $$
DECLARE
    v          ventas%ROWTYPE;
    s          series%ROWTYPE;
    v_lineas   integer;
    v_suma     numeric;
    v_umbral   numeric;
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
    IF NOT FOUND OR s.tipo_comprobante <> v.tipo_comprobante OR s.serie <> v.serie OR s.sucursal_id <> v.sucursal_id THEN
        RAISE EXCEPTION 'Serie inválida para la venta % (%/%)', p_venta_id, v.tipo_comprobante, v.serie USING ERRCODE = 'CF003';
    END IF;

    SELECT count(*), coalesce(sum(total), 0) INTO v_lineas, v_suma FROM venta_detalles WHERE venta_id = p_venta_id;
    IF v_lineas = 0 THEN
        RAISE EXCEPTION 'La venta no tiene líneas' USING ERRCODE = 'CF004';
    END IF;
    IF v_suma - v.descuento_global + v.redondeo <> v.total THEN
        RAISE EXCEPTION 'El total (%) no cuadra con las líneas (% - descuento % + redondeo %)',
            v.total, v_suma, v.descuento_global, v.redondeo USING ERRCODE = 'CF004';
    END IF;
    IF v.total_pagado < v.total AND v.cliente_id IS NULL THEN
        RAISE EXCEPTION 'Una venta con saldo pendiente requiere cliente' USING ERRCODE = 'CF004';
    END IF;

    SELECT monto_boleta_identificar INTO v_umbral FROM empresa_configuracion WHERE empresa_id = v.empresa_id;
    IF v.tipo_comprobante = 'BOLETA' AND v.total > coalesce(v_umbral, 700) AND v.cliente_numero_documento IS NULL THEN
        RAISE EXCEPTION 'Boletas mayores a S/ % deben identificar al cliente', v_umbral USING ERRCODE = 'CF004';
    END IF;

    IF v.afecta_inventario THEN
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
                p_permitir_negativo => p_permitir_negativo OR v.es_offline);
        END LOOP;

        UPDATE venta_detalles d
           SET costo_unitario = round(k.costo / d.cantidad, 6)
          FROM (SELECT m.venta_detalle_id, -sum(m.costo_total) AS costo
                  FROM movimientos_stock m
                  JOIN venta_detalles vd ON vd.id = m.venta_detalle_id
                 WHERE vd.venta_id = p_venta_id
                 GROUP BY m.venta_detalle_id) k
         WHERE d.id = k.venta_detalle_id;
    END IF;

    UPDATE series SET correlativo_actual = v.numero
     WHERE id = v.serie_id AND correlativo_actual < v.numero;

    UPDATE ventas SET estado = 'COMPLETADA', confirmada_en = now()
     WHERE id = p_venta_id
    RETURNING * INTO v;
    RETURN v;
END;
$$;

-- Reingresa el stock de una devolución en los mismos lotes y al mismo costo de
-- la venta original (descontando lo ya devuelto antes por línea y lote).
CREATE OR REPLACE FUNCTION fn_aplicar_inventario_devolucion(p_devolucion_id uuid) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    dv         devoluciones%ROWTYPE;
    r          record;
    l          record;
    v_restante numeric;
    v_tomar    numeric;
BEGIN
    SELECT * INTO dv FROM devoluciones WHERE id = p_devolucion_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Devolución % no existe', p_devolucion_id USING ERRCODE = 'CF404';
    END IF;
    IF dv.estado <> 'REGISTRADA' THEN
        RETURN;
    END IF;
    IF EXISTS (SELECT 1 FROM movimientos_stock m
                 JOIN devolucion_detalles dd ON dd.id = m.devolucion_detalle_id
                WHERE dd.devolucion_id = p_devolucion_id) THEN
        RAISE EXCEPTION 'El inventario de la devolución % ya fue aplicado', p_devolucion_id USING ERRCODE = 'CF005';
    END IF;

    FOR r IN
        SELECT dd.id AS devolucion_detalle_id, dd.venta_detalle_id, dd.cantidad, vd.cantidad AS vendida,
               vd.variante_id, m.sku_id, -sum(m.cantidad) AS consumido
          FROM devolucion_detalles dd
          JOIN venta_detalles vd ON vd.id = dd.venta_detalle_id
          JOIN movimientos_stock m ON m.venta_detalle_id = dd.venta_detalle_id
         WHERE dd.devolucion_id = p_devolucion_id
           AND dd.reintegra_stock
           AND dv.reintegra_stock
         GROUP BY dd.id, dd.venta_detalle_id, dd.cantidad, vd.cantidad, vd.variante_id, m.sku_id
         ORDER BY m.sku_id
    LOOP
        v_restante := round(r.consumido * r.cantidad / r.vendida, 3);

        FOR l IN
            WITH consumo AS (
                SELECT m.lote_id, -sum(m.cantidad) AS cantidad, sum(m.costo_total) / sum(m.cantidad) AS costo
                  FROM movimientos_stock m
                 WHERE m.venta_detalle_id = r.venta_detalle_id AND m.sku_id = r.sku_id
                 GROUP BY m.lote_id),
            devuelto AS (
                SELECT m.lote_id, sum(m.cantidad) AS cantidad
                  FROM movimientos_stock m
                  JOIN devolucion_detalles x ON x.id = m.devolucion_detalle_id
                 WHERE x.venta_detalle_id = r.venta_detalle_id AND m.sku_id = r.sku_id
                 GROUP BY m.lote_id)
            SELECT c.lote_id, c.cantidad - coalesce(d.cantidad, 0) AS disponible, c.costo
              FROM consumo c
              LEFT JOIN devuelto d ON d.lote_id IS NOT DISTINCT FROM c.lote_id
              LEFT JOIN lotes lo ON lo.id = c.lote_id
             WHERE c.cantidad - coalesce(d.cantidad, 0) > 0
             ORDER BY lo.fecha_vencimiento DESC NULLS FIRST
        LOOP
            EXIT WHEN v_restante <= 0;
            v_tomar := least(v_restante, l.disponible);

            INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, costo_unitario,
                                           variante_id, devolucion_detalle_id, usuario_id, fecha)
            VALUES (dv.empresa_id, dv.sucursal_id, r.sku_id, l.lote_id, 'DEVOLUCION_VENTA', v_tomar, l.costo,
                    r.variante_id, r.devolucion_detalle_id, dv.usuario_id, dv.fecha);

            v_restante := v_restante - v_tomar;
        END LOOP;
    END LOOP;
END;
$$;

-- Anulación total: devolución tipo ANULACION, reingreso de stock y, si se
-- indica el turno, egreso de caja por lo cobrado (por método de pago).
-- La NC o comunicación de baja SUNAT la gestiona el backend aparte.
CREATE OR REPLACE FUNCTION fn_anular_venta(
    p_venta_id      uuid,
    p_usuario_id    uuid,
    p_motivo        text,
    p_turno_caja_id uuid DEFAULT NULL,
    p_motivo_codigo char(2) DEFAULT '01'
) RETURNS ventas
LANGUAGE plpgsql AS $$
DECLARE
    v          ventas%ROWTYPE;
    v_dev_id   uuid;
    v_concepto uuid;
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

    INSERT INTO devoluciones (empresa_id, sucursal_id, venta_id, turno_caja_id, usuario_id, tipo, motivo_codigo,
                              motivo, reintegra_stock, total, monto_reembolsado)
    VALUES (v.empresa_id, v.sucursal_id, v.id, p_turno_caja_id, p_usuario_id, 'ANULACION', p_motivo_codigo,
            p_motivo, v.afecta_inventario, v.total,
            CASE WHEN p_turno_caja_id IS NULL THEN 0 ELSE least(v.total_pagado, v.total) END)
    RETURNING id INTO v_dev_id;

    INSERT INTO devolucion_detalles (empresa_id, devolucion_id, venta_detalle_id, cantidad, monto, reintegra_stock)
    SELECT v.empresa_id, v_dev_id, d.id, d.cantidad, d.total, v.afecta_inventario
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
          JOIN turnos_caja t ON t.id = p_turno_caja_id AND t.estado = 'ABIERTO'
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

-- -----------------------------------------------------------------------------
-- COMPRAS
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_registrar_compra(p_compra_id uuid, p_usuario_id uuid) RETURNS compras
LANGUAGE plpgsql AS $$
DECLARE
    c       compras%ROWTYPE;
    d       record;
    v_lote  uuid;
    v_costo numeric;
BEGIN
    SELECT * INTO c FROM compras WHERE id = p_compra_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Compra % no existe', p_compra_id USING ERRCODE = 'CF404';
    END IF;
    IF c.estado <> 'BORRADOR' THEN
        RAISE EXCEPTION 'La compra % ya está %', p_compra_id, c.estado USING ERRCODE = 'CF005';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM compra_detalles WHERE compra_id = p_compra_id) THEN
        RAISE EXCEPTION 'La compra no tiene líneas' USING ERRCODE = 'CF004';
    END IF;

    FOR d IN
        SELECT cd.*, v.sku_id, v.factor_sku, s.controla_lotes
          FROM compra_detalles cd
          JOIN producto_variantes v ON v.id = cd.variante_id
          LEFT JOIN skus s ON s.id = v.sku_id
         WHERE cd.compra_id = p_compra_id
         ORDER BY v.sku_id, cd.item
    LOOP
        v_costo := round((d.cantidad * d.costo_unitario - d.descuento) / d.cantidad * c.tipo_cambio, 6);

        IF d.actualizar_costo THEN
            UPDATE producto_variantes
               SET costo_referencial = v_costo,
                   precio_venta      = coalesce(d.precio_venta_sugerido, precio_venta)
             WHERE id = d.variante_id;
        END IF;

        CONTINUE WHEN d.sku_id IS NULL;

        v_lote := d.lote_id;
        IF v_lote IS NULL AND d.codigo_lote IS NOT NULL THEN
            INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_vencimiento, proveedor_id)
            VALUES (c.empresa_id, d.sku_id, upper(btrim(d.codigo_lote)), d.fecha_vencimiento, c.proveedor_id)
            ON CONFLICT (sku_id, codigo) DO UPDATE
               SET fecha_vencimiento = coalesce(lotes.fecha_vencimiento, EXCLUDED.fecha_vencimiento)
            RETURNING id INTO v_lote;

            UPDATE compra_detalles SET lote_id = v_lote WHERE id = d.id;
        ELSIF v_lote IS NULL AND d.controla_lotes THEN
            RAISE EXCEPTION 'La línea % es de un SKU con lotes: indique el código de lote', d.item USING ERRCODE = 'CF004';
        END IF;

        INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, costo_unitario,
                                       variante_id, compra_detalle_id, usuario_id)
        VALUES (c.empresa_id, c.sucursal_id, d.sku_id, v_lote, 'COMPRA', d.cantidad * d.factor_sku,
                round(v_costo / d.factor_sku, 6), d.variante_id, d.id, p_usuario_id);
    END LOOP;

    UPDATE compras SET estado = 'REGISTRADA', registrada_en = now()
     WHERE id = p_compra_id
    RETURNING * INTO c;
    RETURN c;
END;
$$;

-- Revierte una compra registrada (falla con CF002 si ese stock ya se vendió)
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

    FOR m IN
        SELECT k.* FROM movimientos_stock k
          JOIN compra_detalles cd ON cd.id = k.compra_detalle_id
         WHERE cd.compra_id = p_compra_id AND k.tipo = 'COMPRA'
         ORDER BY k.sku_id, k.secuencia
    LOOP
        INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, variante_id,
                                       usuario_id, observacion)
        VALUES (m.empresa_id, m.sucursal_id, m.sku_id, m.lote_id, 'ANULACION_COMPRA', -m.cantidad, m.variante_id,
                p_usuario_id, format('Anulación de compra %s', p_compra_id));
    END LOOP;

    UPDATE compras SET estado = 'ANULADA', anulada_en = now(), anulada_por = p_usuario_id, motivo_anulacion = p_motivo
     WHERE id = p_compra_id
    RETURNING * INTO c;
    RETURN c;
END;
$$;

-- -----------------------------------------------------------------------------
-- TRANSFERENCIAS ENTRE SUCURSALES
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_despachar_transferencia(p_transferencia_id uuid, p_usuario_id uuid) RETURNS transferencias
LANGUAGE plpgsql AS $$
DECLARE
    t       transferencias%ROWTYPE;
    d       record;
    v_costo numeric;
BEGIN
    SELECT * INTO t FROM transferencias WHERE id = p_transferencia_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Transferencia % no existe', p_transferencia_id USING ERRCODE = 'CF404';
    END IF;
    IF t.estado <> 'BORRADOR' THEN
        RAISE EXCEPTION 'La transferencia % ya está %', p_transferencia_id, t.estado USING ERRCODE = 'CF005';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM transferencia_detalles WHERE transferencia_id = p_transferencia_id) THEN
        RAISE EXCEPTION 'La transferencia no tiene líneas' USING ERRCODE = 'CF004';
    END IF;

    FOR d IN
        SELECT * FROM transferencia_detalles WHERE transferencia_id = p_transferencia_id ORDER BY sku_id, id
    LOOP
        v_costo := fn_kardex_salida(
            t.empresa_id, t.sucursal_origen_id, d.sku_id, d.cantidad_enviada, 'TRANSFERENCIA_SALIDA',
            p_transferencia_detalle_id => d.id,
            p_lote_id                  => d.lote_id,
            p_usuario_id               => p_usuario_id);

        UPDATE transferencia_detalles SET costo_unitario = round(v_costo / d.cantidad_enviada, 6) WHERE id = d.id;
    END LOOP;

    UPDATE transferencias SET estado = 'EN_TRANSITO', enviado_por = p_usuario_id, enviado_en = now()
     WHERE id = p_transferencia_id
    RETURNING * INTO t;
    RETURN t;
END;
$$;

-- p_recibidos: {"<transferencia_detalle_id>": cantidad_recibida, ...}; NULL = todo completo
CREATE OR REPLACE FUNCTION fn_recibir_transferencia(
    p_transferencia_id uuid,
    p_usuario_id       uuid,
    p_recibidos        jsonb DEFAULT NULL
) RETURNS transferencias
LANGUAGE plpgsql AS $$
DECLARE
    t          transferencias%ROWTYPE;
    d          record;
    l          record;
    v_restante numeric;
    v_tomar    numeric;
BEGIN
    SELECT * INTO t FROM transferencias WHERE id = p_transferencia_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Transferencia % no existe', p_transferencia_id USING ERRCODE = 'CF404';
    END IF;
    IF t.estado <> 'EN_TRANSITO' THEN
        RAISE EXCEPTION 'La transferencia % no está EN_TRANSITO (está %)', p_transferencia_id, t.estado USING ERRCODE = 'CF004';
    END IF;

    UPDATE transferencia_detalles td
       SET cantidad_recibida = CASE WHEN p_recibidos ? td.id::text
                                    THEN (p_recibidos ->> td.id::text)::numeric
                                    ELSE td.cantidad_enviada END
     WHERE td.transferencia_id = p_transferencia_id;

    FOR d IN
        SELECT * FROM transferencia_detalles
         WHERE transferencia_id = p_transferencia_id AND cantidad_recibida > 0
         ORDER BY sku_id, id
    LOOP
        v_restante := d.cantidad_recibida;
        FOR l IN
            SELECT m.lote_id, -sum(m.cantidad) AS cantidad, sum(m.costo_total) / sum(m.cantidad) AS costo
              FROM movimientos_stock m
              LEFT JOIN lotes lo ON lo.id = m.lote_id
             WHERE m.transferencia_detalle_id = d.id AND m.cantidad < 0
             GROUP BY m.lote_id, lo.fecha_vencimiento
             ORDER BY lo.fecha_vencimiento NULLS LAST
        LOOP
            EXIT WHEN v_restante <= 0;
            v_tomar := least(v_restante, l.cantidad);

            INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, costo_unitario,
                                           transferencia_detalle_id, usuario_id)
            VALUES (t.empresa_id, t.sucursal_destino_id, d.sku_id, l.lote_id, 'TRANSFERENCIA_ENTRADA', v_tomar, l.costo,
                    d.id, p_usuario_id);

            v_restante := v_restante - v_tomar;
        END LOOP;
    END LOOP;

    UPDATE transferencias
       SET estado = CASE WHEN EXISTS (SELECT 1 FROM transferencia_detalles
                                       WHERE transferencia_id = p_transferencia_id
                                         AND cantidad_recibida < cantidad_enviada)
                         THEN 'RECIBIDA_PARCIAL' ELSE 'RECIBIDA' END,
           recibido_por = p_usuario_id,
           recibido_en  = now()
     WHERE id = p_transferencia_id
    RETURNING * INTO t;
    RETURN t;
END;
$$;

-- -----------------------------------------------------------------------------
-- AJUSTES DE INVENTARIO (stock inicial, conteos, mermas, vencidos)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_aplicar_ajuste(p_ajuste_id uuid, p_usuario_id uuid) RETURNS ajustes_inventario
LANGUAGE plpgsql AS $$
DECLARE
    a ajustes_inventario%ROWTYPE;
    d record;
BEGIN
    SELECT * INTO a FROM ajustes_inventario WHERE id = p_ajuste_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ajuste % no existe', p_ajuste_id USING ERRCODE = 'CF404';
    END IF;
    IF a.estado <> 'BORRADOR' THEN
        RAISE EXCEPTION 'El ajuste % ya está %', p_ajuste_id, a.estado USING ERRCODE = 'CF005';
    END IF;

    FOR d IN SELECT * FROM ajuste_detalles WHERE ajuste_id = p_ajuste_id ORDER BY sku_id, id
    LOOP
        IF d.diferencia > 0 THEN
            INSERT INTO movimientos_stock (empresa_id, sucursal_id, sku_id, lote_id, tipo, cantidad, costo_unitario,
                                           ajuste_detalle_id, usuario_id, observacion)
            VALUES (a.empresa_id, a.sucursal_id, d.sku_id, d.lote_id,
                    CASE WHEN a.tipo = 'STOCK_INICIAL' THEN 'STOCK_INICIAL' ELSE 'AJUSTE_ENTRADA' END,
                    d.diferencia, d.costo_unitario, d.id, p_usuario_id, d.observacion);
        ELSIF a.tipo = 'STOCK_INICIAL' THEN
            RAISE EXCEPTION 'El stock inicial no admite cantidades negativas' USING ERRCODE = 'CF004';
        ELSE
            PERFORM fn_kardex_salida(
                a.empresa_id, a.sucursal_id, d.sku_id, -d.diferencia,
                CASE a.tipo WHEN 'MERMA' THEN 'MERMA'
                            WHEN 'VENCIMIENTO' THEN 'VENCIMIENTO'
                            WHEN 'CONSUMO_INTERNO' THEN 'CONSUMO_INTERNO'
                            ELSE 'AJUSTE_SALIDA' END,
                p_ajuste_detalle_id => d.id,
                p_lote_id           => d.lote_id,
                p_usuario_id        => p_usuario_id,
                p_observacion       => d.observacion);
        END IF;
    END LOOP;

    UPDATE ajustes_inventario SET estado = 'APLICADO', aplicado_por = p_usuario_id, aplicado_en = now()
     WHERE id = p_ajuste_id
    RETURNING * INTO a;
    RETURN a;
END;
$$;

-- -----------------------------------------------------------------------------
-- CAJA: resumen y cierre de turno, cierre de jornada
-- -----------------------------------------------------------------------------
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
    )
    SELECT mp.id, mp.nombre, mp.tipo,
           CASE WHEN mp.tipo = 'EFECTIVO' THEN t.monto_inicial ELSE 0 END,
           coalesce(c.monto, 0),
           coalesce(m.ingresos, 0),
           coalesce(m.egresos, 0),
           CASE WHEN mp.tipo = 'EFECTIVO' THEN t.monto_inicial ELSE 0 END
             + coalesce(c.monto, 0) + coalesce(m.ingresos, 0) - coalesce(m.egresos, 0)
      FROM t
      JOIN metodos_pago mp ON mp.empresa_id = t.empresa_id
      LEFT JOIN cobros c ON c.metodo_pago_id = mp.id
      LEFT JOIN manuales m ON m.metodo_pago_id = mp.id
     WHERE (mp.tipo = 'EFECTIVO' AND mp.activo) OR c.monto IS NOT NULL OR m.metodo_pago_id IS NOT NULL
     ORDER BY mp.orden;
$$;

-- p_declarado: {"<metodo_pago_id>": monto_contado, ...}. El efectivo es obligatorio;
-- los métodos digitales no declarados se asumen conciliados (= esperado).
CREATE OR REPLACE FUNCTION fn_cerrar_turno(
    p_turno_id      uuid,
    p_usuario_id    uuid,
    p_tipo_cierre   text,
    p_declarado     jsonb,
    p_conteo        jsonb DEFAULT NULL,
    p_observaciones text DEFAULT NULL
) RETURNS turnos_caja
LANGUAGE plpgsql AS $$
DECLARE
    t   turnos_caja%ROWTYPE;
    r   record;
    v_declarado      numeric;
    v_final          numeric := 0;
    v_esperado_total numeric := 0;
BEGIN
    SELECT * INTO t FROM turnos_caja WHERE id = p_turno_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Turno % no existe', p_turno_id USING ERRCODE = 'CF404';
    END IF;
    IF t.estado <> 'ABIERTO' THEN
        RAISE EXCEPTION 'El turno % ya está cerrado', p_turno_id USING ERRCODE = 'CF005';
    END IF;

    FOR r IN SELECT * FROM fn_resumen_turno(p_turno_id)
    LOOP
        IF p_declarado ? r.metodo_pago_id::text THEN
            v_declarado := (p_declarado ->> r.metodo_pago_id::text)::numeric;
        ELSIF r.tipo = 'EFECTIVO' THEN
            RAISE EXCEPTION 'Debe declarar el efectivo contado (%)', r.metodo USING ERRCODE = 'CF004';
        ELSE
            v_declarado := r.esperado;
        END IF;

        INSERT INTO turno_arqueos (empresa_id, turno_id, metodo_pago_id, monto_esperado, monto_declarado)
        VALUES (t.empresa_id, p_turno_id, r.metodo_pago_id, r.esperado, v_declarado);

        IF r.tipo = 'EFECTIVO' THEN
            v_final := v_final + v_declarado;
            v_esperado_total := v_esperado_total + r.esperado;
        END IF;
    END LOOP;

    UPDATE turnos_caja
       SET estado                = 'CERRADO',
           cerrado_por           = p_usuario_id,
           cerrado_en            = now(),
           tipo_cierre           = p_tipo_cierre,
           monto_final           = v_final,
           monto_esperado        = v_esperado_total,
           conteo_denominaciones = p_conteo,
           observaciones         = coalesce(p_observaciones, observaciones)
     WHERE id = p_turno_id
    RETURNING * INTO t;
    RETURN t;
END;
$$;

CREATE OR REPLACE FUNCTION fn_cerrar_jornada(p_jornada_id uuid, p_usuario_id uuid) RETURNS jornadas
LANGUAGE plpgsql AS $$
DECLARE
    j jornadas%ROWTYPE;
BEGIN
    SELECT * INTO j FROM jornadas WHERE id = p_jornada_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Jornada % no existe', p_jornada_id USING ERRCODE = 'CF404';
    END IF;
    IF j.estado <> 'ABIERTA' THEN
        RAISE EXCEPTION 'La jornada % ya está cerrada', p_jornada_id USING ERRCODE = 'CF005';
    END IF;
    IF EXISTS (SELECT 1 FROM turnos_caja WHERE jornada_id = p_jornada_id AND estado = 'ABIERTO') THEN
        RAISE EXCEPTION 'Cierre primero los turnos de caja abiertos' USING ERRCODE = 'CF004';
    END IF;

    UPDATE jornadas jo
       SET estado          = 'CERRADA',
           cerrada_por     = p_usuario_id,
           cerrada_en      = now(),
           cantidad_ventas = v.cantidad,
           total_ventas    = v.total,
           total_ingresos  = m.ingresos,
           total_egresos   = m.egresos
      FROM (SELECT count(*) AS cantidad, coalesce(sum(total), 0) AS total
              FROM ventas WHERE jornada_id = p_jornada_id AND estado = 'COMPLETADA') v,
           (SELECT coalesce(sum(monto) FILTER (WHERE tipo = 'INGRESO'), 0) AS ingresos,
                   coalesce(sum(monto) FILTER (WHERE tipo = 'EGRESO'), 0) AS egresos
              FROM movimientos_caja WHERE jornada_id = p_jornada_id AND estado = 'REGISTRADO') m
     WHERE jo.id = p_jornada_id
    RETURNING jo.* INTO j;
    RETURN j;
END;
$$;
