-- =============================================================================
-- Cultura Fit · 020 · Correcciones de caja, arqueo, anulaciones y permisos
-- =============================================================================

-- 1. Solo ADMINISTRADOR puede anular ventas o registrar devoluciones
DELETE FROM permisos_rol_base
 WHERE rol_codigo <> 'ADMINISTRADOR'
   AND permiso_codigo IN ('ventas.anular', 'ventas.devolucion');

DELETE FROM rol_permisos rp
 USING roles r, permisos p
 WHERE rp.rol_id = r.id
   AND rp.permiso_id = p.id
   AND r.es_sistema
   AND r.codigo <> 'ADMINISTRADOR'
   AND p.codigo IN ('ventas.anular', 'ventas.devolucion');

-- 2. fn_anular_venta:
--    - Nunca muta movimientos de turnos ya cerrados.
--    - Solo anula DESCUENTO_CLIENTE si pertenece al mismo turno abierto del reembolso.
--    - Cuando el descuento quedó en un turno previo, deduce ese descuento del
--      egreso DEVOLUCION_CLIENTE para que coincida con monto_reembolsado.
--    - Cuando reembolsar = false (p_turno_caja_id IS NULL), no anula descuentos ni
--      genera egresos de caja.
CREATE OR REPLACE FUNCTION fn_anular_venta(
    p_venta_id      uuid,
    p_usuario_id    uuid,
    p_motivo        text,
    p_turno_caja_id uuid DEFAULT NULL
) RETURNS ventas
LANGUAGE plpgsql AS $$
DECLARE
    v                ventas%ROWTYPE;
    v_dev_id         uuid;
    v_concepto       uuid;
    v_turno_id       uuid;
    v_jornada_id     uuid;
    v_desc_anulado   numeric(14, 2) := 0;
    v_desc_previo    numeric(14, 2) := 0;
    v_neto_reemb     numeric(14, 2) := 0;
    v_restante_desc  numeric(14, 2) := 0;
    v_descontar      numeric(14, 2) := 0;
    v_egreso         numeric(14, 2) := 0;
    r_pago           record;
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
        SELECT t.id, t.jornada_id
          INTO v_turno_id, v_jornada_id
          FROM turnos_caja t
         WHERE t.id = p_turno_caja_id
           AND t.empresa_id = v.empresa_id
           AND t.sucursal_id = v.sucursal_id
           AND t.estado = 'ABIERTO';
        IF NOT FOUND THEN
            RAISE EXCEPTION 'El turno de caja % no existe, está cerrado o no pertenece a la sucursal', p_turno_caja_id
                USING ERRCODE = 'CF004';
        END IF;

        WITH anulados AS (
            UPDATE movimientos_caja
               SET estado = 'ANULADO',
                   anulado_en = now(),
                   anulado_por = p_usuario_id,
                   motivo_anulacion = 'Anulación de venta ' || v.serie || '-' || v.numero
             WHERE venta_id = p_venta_id
               AND turno_caja_id = p_turno_caja_id
               AND estado = 'REGISTRADO'
             RETURNING monto
        )
        SELECT coalesce(sum(monto), 0) INTO v_desc_anulado FROM anulados;

        SELECT coalesce(sum(monto), 0) INTO v_desc_previo
          FROM movimientos_caja
         WHERE venta_id = p_venta_id
           AND estado = 'REGISTRADO';

        v_neto_reemb := greatest(least(v.total_pagado, v.total) - (v_desc_anulado + v_desc_previo), 0);
    END IF;

    INSERT INTO devoluciones (empresa_id, sucursal_id, venta_id, turno_caja_id, usuario_id, tipo,
                              motivo, reintegra_stock, total, monto_reembolsado)
    VALUES (v.empresa_id, v.sucursal_id, v.id, p_turno_caja_id, p_usuario_id, 'ANULACION',
            p_motivo, true, v.total, v_neto_reemb)
    RETURNING id INTO v_dev_id;

    INSERT INTO devolucion_detalles (empresa_id, devolucion_id, venta_detalle_id, cantidad, monto, reintegra_stock)
    SELECT v.empresa_id, v_dev_id, d.id, d.cantidad, d.total, true
      FROM venta_detalles d
     WHERE d.venta_id = p_venta_id;

    PERFORM fn_aplicar_inventario_devolucion(v_dev_id);

    IF p_turno_caja_id IS NOT NULL THEN
        SELECT id INTO v_concepto FROM conceptos_caja
         WHERE empresa_id = v.empresa_id AND codigo = 'DEVOLUCION_CLIENTE';

        v_restante_desc := v_desc_previo;
        FOR r_pago IN
            WITH pagos_met AS (
                SELECT p.metodo_pago_id, sum(p.monto) AS monto_pago
                  FROM venta_pagos p
                 WHERE p.venta_id = p_venta_id
                 GROUP BY p.metodo_pago_id
            ), desc_met AS (
                SELECT mc.metodo_pago_id, sum(mc.monto) AS monto_desc
                  FROM movimientos_caja mc
                 WHERE mc.venta_id = p_venta_id
                   AND mc.estado = 'REGISTRADO'
                 GROUP BY mc.metodo_pago_id
            )
            SELECT pm.metodo_pago_id,
                   pm.monto_pago,
                   coalesce(dm.monto_desc, 0) AS monto_desc
              FROM pagos_met pm
              LEFT JOIN desc_met dm ON dm.metodo_pago_id = pm.metodo_pago_id
             ORDER BY coalesce(dm.monto_desc, 0) DESC, pm.monto_pago DESC, pm.metodo_pago_id
        LOOP
            v_descontar := 0;
            IF v_restante_desc > 0 THEN
                v_descontar := least(r_pago.monto_pago, v_restante_desc);
                v_restante_desc := v_restante_desc - v_descontar;
            END IF;
            v_egreso := r_pago.monto_pago - v_descontar;
            IF v_egreso > 0 THEN
                INSERT INTO movimientos_caja (empresa_id, sucursal_id, turno_caja_id, jornada_id, tipo, concepto_id,
                                              metodo_pago_id, monto, descripcion, devolucion_id, usuario_id)
                VALUES (v.empresa_id, v.sucursal_id, v_turno_id, v_jornada_id, 'EGRESO', v_concepto,
                        r_pago.metodo_pago_id, v_egreso, format('Anulación %s-%s', v.serie, v.numero), v_dev_id, p_usuario_id);
            END IF;
        END LOOP;
    END IF;

    UPDATE ventas
       SET estado = 'ANULADA', anulada_en = now(), anulada_por = p_usuario_id, motivo_anulacion = p_motivo
     WHERE id = p_venta_id
    RETURNING * INTO v;

    RETURN v;
END;
$$;

-- 3. fn_cerrar_turno: permite declarar sobrantes (> 0) en métodos digitales que
--    no tuvieron movimientos durante el turno (esperado = 0, declarado = monto).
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
    t                turnos_caja%ROWTYPE;
    r                record;
    r_extra          record;
    v_declarado      numeric;
    v_final          numeric := 0;
    v_esperado_total numeric := 0;
    v_mp_id          uuid;
    v_mp_tipo        text;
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

    FOR r_extra IN SELECT key, value FROM jsonb_each_text(coalesce(p_declarado, '{}'::jsonb))
    LOOP
        SELECT id, tipo INTO v_mp_id, v_mp_tipo
          FROM metodos_pago
         WHERE id = r_extra.key::uuid AND empresa_id = t.empresa_id AND deleted_at IS NULL;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Método de pago % no pertenece a la empresa', r_extra.key USING ERRCODE = 'CF004';
        END IF;

        IF NOT EXISTS (SELECT 1 FROM turno_arqueos WHERE turno_id = p_turno_id AND metodo_pago_id = v_mp_id) THEN
            v_declarado := r_extra.value::numeric;
            IF v_declarado < 0 THEN
                RAISE EXCEPTION 'Monto declarado negativo' USING ERRCODE = 'CF004';
            END IF;
            IF v_declarado > 0 THEN
                INSERT INTO turno_arqueos (empresa_id, turno_id, metodo_pago_id, monto_esperado, monto_declarado)
                VALUES (t.empresa_id, p_turno_id, v_mp_id, 0, v_declarado);

                IF v_mp_tipo = 'EFECTIVO' THEN
                    v_final := v_final + v_declarado;
                END IF;
            END IF;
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

-- 4. fn_cerrar_jornada: no duplica la penalización de ventas anuladas en la misma jornada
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
           (SELECT coalesce(sum(mc.monto) FILTER (WHERE mc.tipo = 'INGRESO'), 0) AS ingresos,
                   coalesce(sum(mc.monto) FILTER (
                       WHERE mc.tipo = 'EGRESO'
                         AND NOT EXISTS (
                             SELECT 1
                               FROM devoluciones dv
                               JOIN ventas va ON va.id = dv.venta_id
                              WHERE dv.id = mc.devolucion_id
                                AND dv.tipo = 'ANULACION'
                                AND va.jornada_id = p_jornada_id
                         )
                   ), 0) AS egresos
              FROM movimientos_caja mc
             WHERE mc.jornada_id = p_jornada_id AND mc.estado = 'REGISTRADO') m
     WHERE jo.id = p_jornada_id
    RETURNING jo.* INTO j;
    RETURN j;
END;
$$;
