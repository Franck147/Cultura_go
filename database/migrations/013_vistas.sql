-- =============================================================================
-- Cultura Fit · 013 · Vistas para dashboard, POS y reportes
-- Agregan por (empresa, sucursal, fecha_negocio): filtrar por esas columnas
-- empuja el predicado hasta los índices de las tablas base.
-- =============================================================================

-- Stock disponible por variante y sucursal (resuelve factor de SKU compartido y combos)
CREATE OR REPLACE VIEW v_stock_variantes AS
WITH base AS (
    SELECT v.empresa_id, s.id AS sucursal_id, v.id AS variante_id, v.producto_id, v.sku_id,
           CASE WHEN v.factor_sku = 1 THEN coalesce(st.cantidad, 0)
                ELSE floor(coalesce(st.cantidad, 0) / v.factor_sku) END AS disponible,
           coalesce(st.cantidad, 0)     AS cantidad_base,
           coalesce(st.stock_minimo, 0) AS stock_minimo,
           coalesce(st.costo_promedio, 0) * v.factor_sku AS costo_promedio
      FROM producto_variantes v
      JOIN sucursales s ON s.empresa_id = v.empresa_id AND s.deleted_at IS NULL
      LEFT JOIN stock st ON st.sku_id = v.sku_id AND st.sucursal_id = s.id
     WHERE v.sku_id IS NOT NULL AND v.deleted_at IS NULL
    UNION ALL
    SELECT v.empresa_id, s.id, v.id, v.producto_id, NULL,
           coalesce((SELECT min(floor(coalesce(st.cantidad, 0) / (cc.cantidad * c.factor_sku)))
                       FROM combo_componentes cc
                       JOIN producto_variantes c ON c.id = cc.componente_variante_id
                       LEFT JOIN stock st ON st.sku_id = c.sku_id AND st.sucursal_id = s.id
                      WHERE cc.combo_variante_id = v.id AND c.sku_id IS NOT NULL), 0),
           NULL, 0, NULL
      FROM producto_variantes v
      JOIN productos p ON p.id = v.producto_id AND p.tipo = 'COMBO'
      JOIN sucursales s ON s.empresa_id = v.empresa_id AND s.deleted_at IS NULL
     WHERE v.deleted_at IS NULL
)
SELECT b.*,
       CASE WHEN b.disponible <= 0 THEN 'SIN_STOCK'
            WHEN b.stock_minimo > 0 AND b.cantidad_base <= b.stock_minimo THEN 'BAJO'
            ELSE 'OK' END AS estado_stock
  FROM base b;

-- "Reponer pronto": SKUs en o bajo su mínimo por sucursal
CREATE OR REPLACE VIEW v_reponer_pronto AS
SELECT st.empresa_id, st.sucursal_id, su.nombre AS sucursal,
       sk.id AS sku_id, sk.codigo AS sku, sk.nombre, sk.unidad_base,
       st.cantidad, st.stock_minimo, st.stock_maximo,
       greatest(coalesce(st.stock_maximo, st.stock_minimo * 2) - st.cantidad, 0) AS cantidad_sugerida
  FROM stock st
  JOIN skus sk ON sk.id = st.sku_id
  JOIN sucursales su ON su.id = st.sucursal_id
 WHERE st.stock_minimo > 0
   AND st.cantidad <= st.stock_minimo
   AND sk.activo AND sk.deleted_at IS NULL;

CREATE OR REPLACE VIEW v_lotes_por_vencer AS
SELECT sl.empresa_id, sl.sucursal_id, l.id AS lote_id, l.codigo AS lote, l.fecha_vencimiento,
       l.fecha_vencimiento - current_date AS dias_restantes,
       sk.id AS sku_id, sk.codigo AS sku, sk.nombre, sl.cantidad,
       CASE WHEN l.fecha_vencimiento < current_date THEN 'VENCIDO'
            WHEN l.fecha_vencimiento - current_date <= cfg.dias_alerta_vencimiento THEN 'POR_VENCER'
            ELSE 'VIGENTE' END AS estado
  FROM stock_lotes sl
  JOIN lotes l ON l.id = sl.lote_id
  JOIN skus sk ON sk.id = sl.sku_id
  JOIN empresa_configuracion cfg ON cfg.empresa_id = sl.empresa_id
 WHERE sl.cantidad > 0 AND l.fecha_vencimiento IS NOT NULL;

CREATE OR REPLACE VIEW v_inventario_valorizado AS
SELECT st.empresa_id, st.sucursal_id, sk.id AS sku_id, sk.codigo AS sku, sk.nombre, sk.unidad_base,
       st.cantidad, st.costo_promedio, round(st.cantidad * st.costo_promedio, 2) AS valor_total
  FROM stock st
  JOIN skus sk ON sk.id = st.sku_id
 WHERE st.cantidad <> 0;

-- Kardex legible (formato Entradas / Salidas / Saldo)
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
            WHEN m.ajuste_detalle_id IS NOT NULL THEN 'AJUSTE' END AS documento_tipo,
       coalesce(m.venta_detalle_id, m.devolucion_detalle_id, m.compra_detalle_id,
                m.transferencia_detalle_id, m.ajuste_detalle_id) AS documento_detalle_id,
       trim(u.nombres || ' ' || coalesce(u.apellidos, '')) AS usuario,
       m.observacion
  FROM movimientos_stock m
  JOIN skus sk ON sk.id = m.sku_id
  LEFT JOIN lotes l ON l.id = m.lote_id
  LEFT JOIN usuarios u ON u.id = m.usuario_id;

-- Ventas por día (KPI "Total vendido hoy", tendencia semanal, ticket promedio)
CREATE OR REPLACE VIEW v_ventas_diarias AS
WITH ve AS (
    SELECT empresa_id, sucursal_id, fecha_negocio,
           count(*) FILTER (WHERE estado = 'COMPLETADA')               AS cantidad_ventas,
           coalesce(sum(total) FILTER (WHERE estado = 'COMPLETADA'), 0) AS total_ventas,
           count(*) FILTER (WHERE estado = 'ANULADA')                   AS ventas_anuladas,
           coalesce(sum(saldo_pendiente) FILTER (WHERE estado = 'COMPLETADA'), 0) AS total_credito
      FROM ventas
     WHERE estado <> 'BORRADOR'
     GROUP BY empresa_id, sucursal_id, fecha_negocio
), de AS (
    SELECT empresa_id, sucursal_id, fecha_negocio, sum(total) AS devoluciones
      FROM devoluciones
     WHERE estado = 'REGISTRADA' AND tipo <> 'ANULACION'
     GROUP BY empresa_id, sucursal_id, fecha_negocio
)
SELECT ve.empresa_id, ve.sucursal_id, ve.fecha_negocio, ve.cantidad_ventas, ve.total_ventas,
       coalesce(de.devoluciones, 0)                   AS devoluciones,
       ve.total_ventas - coalesce(de.devoluciones, 0) AS ventas_netas,
       CASE WHEN ve.cantidad_ventas > 0 THEN round(ve.total_ventas / ve.cantidad_ventas, 2) ELSE 0 END AS ticket_promedio,
       ve.ventas_anuladas, ve.total_credito
  FROM ve
  LEFT JOIN de USING (empresa_id, sucursal_id, fecha_negocio);

-- "Cómo te pagan hoy": cobros por método (incluye abonos de ventas al crédito)
CREATE OR REPLACE VIEW v_cobros_por_metodo AS
SELECT p.empresa_id, p.sucursal_id, p.fecha_negocio, mp.id AS metodo_pago_id, mp.nombre AS metodo, mp.tipo,
       count(*) AS operaciones, sum(p.monto) AS total
  FROM venta_pagos p
  JOIN ventas v ON v.id = p.venta_id AND v.estado = 'COMPLETADA'
  JOIN metodos_pago mp ON mp.id = p.metodo_pago_id
 GROUP BY p.empresa_id, p.sucursal_id, p.fecha_negocio, mp.id, mp.nombre, mp.tipo;

-- Top productos / ventas por producto con utilidad bruta (base sin IGV - costo Kardex)
CREATE OR REPLACE VIEW v_ventas_por_producto AS
SELECT v.empresa_id, v.sucursal_id, v.fecha_negocio, d.producto_id, d.variante_id,
       max(d.descripcion) AS descripcion,
       sum(d.cantidad)    AS cantidad,
       sum(d.total)       AS total_vendido,
       sum(d.valor_venta) AS valor_venta,
       sum(d.cantidad * coalesce(d.costo_unitario, 0)) AS costo,
       sum(d.valor_venta) - sum(d.cantidad * coalesce(d.costo_unitario, 0)) AS utilidad_bruta
  FROM venta_detalles d
  JOIN ventas v ON v.id = d.venta_id AND v.estado = 'COMPLETADA'
 GROUP BY v.empresa_id, v.sucursal_id, v.fecha_negocio, d.producto_id, d.variante_id;

CREATE OR REPLACE VIEW v_ventas_por_empleado AS
SELECT v.empresa_id, v.sucursal_id, v.fecha_negocio, coalesce(v.vendedor_id, v.usuario_id) AS usuario_id,
       trim(u.nombres || ' ' || coalesce(u.apellidos, '')) AS empleado,
       count(*) AS cantidad_ventas, sum(v.total) AS total_ventas
  FROM ventas v
  JOIN usuarios u ON u.id = coalesce(v.vendedor_id, v.usuario_id)
 WHERE v.estado = 'COMPLETADA'
 GROUP BY v.empresa_id, v.sucursal_id, v.fecha_negocio, coalesce(v.vendedor_id, v.usuario_id), u.nombres, u.apellidos;

-- CRM: recurrencia y deuda por cliente
CREATE OR REPLACE VIEW v_clientes_metricas AS
SELECT c.id AS cliente_id, c.empresa_id, c.tipo_documento, c.numero_documento, c.nombre_razon_social,
       c.telefono, c.created_at,
       count(v.id)                         AS compras,
       coalesce(sum(v.total), 0)           AS total_comprado,
       max(v.fecha_emision)                AS ultima_compra,
       coalesce(sum(v.saldo_pendiente), 0) AS deuda,
       count(v.id) >= 2                    AS es_recurrente
  FROM clientes c
  LEFT JOIN ventas v ON v.cliente_id = c.id AND v.estado = 'COMPLETADA'
 WHERE c.deleted_at IS NULL
 GROUP BY c.id;

-- Turnos con esperado en vivo (abiertos) o consolidado (cerrados)
CREATE OR REPLACE VIEW v_turnos_resumen AS
SELECT t.id AS turno_id, t.empresa_id, t.sucursal_id, t.caja_id, c.nombre AS caja,
       trim(u.nombres || ' ' || coalesce(u.apellidos, '')) AS abierto_por,
       t.monto_inicial, t.monto_final,
       coalesce(t.monto_esperado,
                (SELECT sum(r.esperado) FROM fn_resumen_turno(t.id) r WHERE r.tipo = 'EFECTIVO')) AS monto_esperado,
       t.diferencia, t.tipo_cierre, t.estado, t.abierto_en, t.cerrado_en
  FROM turnos_caja t
  JOIN cajas c ON c.id = t.caja_id
  JOIN usuarios u ON u.id = t.abierto_por;

-- Jornadas con totales en vivo mientras están abiertas
CREATE OR REPLACE VIEW v_jornadas_resumen AS
SELECT j.id AS jornada_id, j.empresa_id, j.sucursal_id, s.nombre AS sucursal, j.fecha_operacion, j.estado,
       trim(ua.nombres || ' ' || coalesce(ua.apellidos, '')) AS abierta_por,
       trim(uc.nombres || ' ' || coalesce(uc.apellidos, '')) AS cerrada_por,
       j.abierta_en, j.cerrada_en, coalesce(j.duracion, now() - j.abierta_en) AS duracion,
       j.monto_inicial,
       coalesce(j.cantidad_ventas, vv.cantidad) AS cantidad_ventas,
       coalesce(j.total_ventas, vv.total)       AS total_ventas
  FROM jornadas j
  JOIN sucursales s ON s.id = j.sucursal_id
  JOIN usuarios ua ON ua.id = j.abierta_por
  LEFT JOIN usuarios uc ON uc.id = j.cerrada_por
  LEFT JOIN LATERAL (
      SELECT count(*) AS cantidad, coalesce(sum(v.total), 0) AS total
        FROM ventas v
       WHERE v.jornada_id = j.id AND v.estado = 'COMPLETADA' AND j.estado = 'ABIERTA'
  ) vv ON true;

-- Documentos SUNAT con problemas (reporte "errores de envío")
CREATE OR REPLACE VIEW v_comprobantes_con_error AS
SELECT ce.id, ce.empresa_id, ce.sucursal_id, ce.tipo_documento, ce.serie || '-' || ce.numero AS documento,
       ce.fecha_emision, ce.total, ce.estado, ce.sunat_codigo, ce.sunat_mensaje, ce.intentos, ce.proximo_intento_en
  FROM comprobantes_electronicos ce
 WHERE ce.estado IN ('ERROR', 'RECHAZADO', 'OBSERVADO', 'PENDIENTE', 'POR_ANULAR');
