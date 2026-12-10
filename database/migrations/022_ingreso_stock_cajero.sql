-- =============================================================================
-- Cultura Fit · 022 · Ingreso de stock por el cajero
--   * inventario.ingresar: registrar entradas de stock (solo sumar).
--   * inventario.ajustar sigue siendo el que permite retirar (mermas, conteos a
--     la baja): administrador, supervisor y almacenero.
--   * El cajero ingresa stock y recibe transferencias, pero no puede quitar.
-- =============================================================================

INSERT INTO permisos (codigo, modulo, accion, descripcion, orden) VALUES
    ('inventario.ingresar', 'inventario', 'ingresar', 'Ingresar stock (solo entradas, sin retirar)', 50),
    ('inventario.recibir',  'inventario', 'recibir',  'Recibir transferencias', 53)
ON CONFLICT (codigo) DO NOTHING;

INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo) VALUES
    ('ADMINISTRADOR', 'inventario.ingresar'),
    ('SUPERVISOR',    'inventario.ingresar'),
    ('ALMACENERO',    'inventario.ingresar'),
    ('CAJERO',        'inventario.ingresar'),
    ('CAJERO',        'inventario.recibir')
ON CONFLICT DO NOTHING;

-- Roles de sistema ya provisionados
INSERT INTO rol_permisos (empresa_id, rol_id, permiso_id)
SELECT r.empresa_id, r.id, p.id
  FROM roles r
  JOIN permisos_rol_base b ON b.rol_codigo = r.codigo
  JOIN permisos p ON p.codigo = b.permiso_codigo
 WHERE r.es_sistema
   AND p.codigo IN ('inventario.ingresar', 'inventario.recibir')
ON CONFLICT (rol_id, permiso_id) DO NOTHING;

-- Cualquier rol (también los personalizados) que ya podía ajustar conserva
-- el acceso: crear un ajuste ahora exige inventario.ingresar.
INSERT INTO rol_permisos (empresa_id, rol_id, permiso_id)
SELECT rp.empresa_id, rp.rol_id, ing.id
  FROM rol_permisos rp
  JOIN permisos aj  ON aj.id = rp.permiso_id AND aj.codigo = 'inventario.ajustar'
  JOIN permisos ing ON ing.codigo = 'inventario.ingresar'
ON CONFLICT (rol_id, permiso_id) DO NOTHING;
