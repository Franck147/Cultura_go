-- =============================================================================
-- Cultura Fit · 023 · El almacenero solo controla el stock entre sucursales
--   * Conserva: ver productos (para elegirlos), ver inventario, ingresar,
--     ajustar (sumar y restar), transferir y recibir.
--   * Pierde: dashboard de ventas, crear/editar productos y catálogo, costos,
--     proveedores, compras, cuentas por pagar y reportes.
--   * Solo cambia el rol de sistema ALMACENERO; los roles personalizados no se tocan.
-- =============================================================================

DELETE FROM permisos_rol_base
 WHERE rol_codigo = 'ALMACENERO'
   AND permiso_codigo NOT IN ('productos.ver', 'inventario.ver', 'inventario.ingresar',
                              'inventario.ajustar', 'inventario.transferir', 'inventario.recibir');

DELETE FROM rol_permisos rp
 USING roles r, permisos p
 WHERE rp.rol_id = r.id
   AND rp.permiso_id = p.id
   AND r.es_sistema
   AND r.codigo = 'ALMACENERO'
   AND p.codigo NOT IN ('productos.ver', 'inventario.ver', 'inventario.ingresar',
                        'inventario.ajustar', 'inventario.transferir', 'inventario.recibir');

