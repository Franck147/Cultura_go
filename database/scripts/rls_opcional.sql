-- =============================================================================
-- Cultura Fit · Script opcional de Row-Level Security (RLS)
--
-- Opt-in: ejecutar manualmente solo si se requiere aislamiento estricto a nivel
-- de PostgreSQL además del aislamiento en el backend.
-- El backend fija `app.empresa_id` al inicio de cada transacción en `tx.go`.
-- =============================================================================

DO $$
DECLARE
    t text;
    tablas CONSTANT text[] := ARRAY[
        'empresa_configuracion', 'empresa_integraciones', 'suscripciones',
        'sucursales', 'roles', 'rol_permisos', 'empleados', 'empleado_sucursales',
        'cajas', 'dispositivos', 'impresoras', 'cuentas_cobro', 'metodos_pago',
        'sucursal_metodos_pago', 'series', 'sesiones',
        'categorias', 'marcas', 'atributos', 'atributo_valores', 'skus',
        'productos', 'producto_variantes', 'variante_valores', 'codigos_barra',
        'producto_imagenes', 'combo_componentes', 'variante_precios_sucursal',
        'proveedores', 'clientes', 'jornadas', 'turnos_caja',
        'ventas', 'venta_detalles', 'venta_pagos', 'devoluciones', 'devolucion_detalles',
        'compras', 'compra_detalles', 'lotes', 'stock', 'stock_lotes',
        'transferencias', 'transferencia_detalles', 'ajustes_inventario', 'ajuste_detalles',
        'movimientos_stock', 'conceptos_caja', 'movimientos_caja',
        'cotizaciones', 'cotizacion_detalles', 'cuentas_por_pagar', 'cuenta_por_pagar_pagos',
        'invitaciones_empleado', 'sync_lotes', 'sync_operaciones', 'sync_eliminaciones'
    ];
BEGIN
    FOREACH t IN ARRAY tablas LOOP
        EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
        EXECUTE format('DROP POLICY IF EXISTS pol_empresa_aislamiento ON %I', t);
        EXECUTE format(
            'CREATE POLICY pol_empresa_aislamiento ON %I USING (fn_ctx_empresa() IS NULL OR empresa_id = fn_ctx_empresa()) WITH CHECK (fn_ctx_empresa() IS NULL OR empresa_id = fn_ctx_empresa())',
            t
        );
    END LOOP;
END;
$$;
