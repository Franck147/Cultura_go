-- =============================================================================
-- Cultura Fit · Seed 001 · Catálogos SUNAT, ubigeo, planes y permisos RBAC
-- Idempotente: se puede ejecutar varias veces.
-- =============================================================================

-- Catálogo 06 · Documentos de identidad
INSERT INTO sunat_tipos_documento (codigo, abreviatura, descripcion, longitud) VALUES
    ('0', 'S/D',  'Documento tributario no domiciliado sin RUC', NULL),
    ('1', 'DNI',  'Documento Nacional de Identidad', 8),
    ('4', 'CE',   'Carnet de extranjería', 12),
    ('6', 'RUC',  'Registro Único de Contribuyentes', 11),
    ('7', 'PAS',  'Pasaporte', 12),
    ('A', 'CDI',  'Cédula diplomática de identidad', 15)
ON CONFLICT (codigo) DO NOTHING;

-- Catálogo 03 · Unidades de medida (subconjunto usado en retail)
INSERT INTO sunat_unidades_medida (codigo, descripcion) VALUES
    ('NIU', 'Unidad (bienes)'),
    ('ZZ',  'Unidad (servicios)'),
    ('KGM', 'Kilogramo'),
    ('GRM', 'Gramo'),
    ('LTR', 'Litro'),
    ('MLT', 'Mililitro'),
    ('BX',  'Caja'),
    ('PK',  'Paquete')
ON CONFLICT (codigo) DO NOTHING;

-- Catálogo 07 · Afectación del IGV (tributo según catálogo 05)
INSERT INTO sunat_afectaciones_igv (codigo, descripcion, tributo_codigo, tributo_nombre, es_gravada) VALUES
    ('10', 'Gravado - Operación onerosa',   '1000', 'IGV', true),
    ('20', 'Exonerado - Operación onerosa', '9997', 'EXO', false),
    ('30', 'Inafecto - Operación onerosa',  '9998', 'INA', false),
    ('40', 'Exportación de bienes o servicios', '9995', 'EXP', false)
ON CONFLICT (codigo) DO NOTHING;

-- Catálogos 09 (NC) y 10 (ND)
INSERT INTO sunat_motivos_nota (tipo_nota, codigo, descripcion) VALUES
    ('07', '01', 'Anulación de la operación'),
    ('07', '02', 'Anulación por error en el RUC'),
    ('07', '03', 'Corrección por error en la descripción'),
    ('07', '04', 'Descuento global'),
    ('07', '05', 'Descuento por ítem'),
    ('07', '06', 'Devolución total'),
    ('07', '07', 'Devolución por ítem'),
    ('07', '08', 'Bonificación'),
    ('07', '09', 'Disminución en el valor'),
    ('07', '10', 'Otros conceptos'),
    ('08', '01', 'Intereses por mora'),
    ('08', '02', 'Aumento en el valor'),
    ('08', '03', 'Penalidades / otros conceptos')
ON CONFLICT (tipo_nota, codigo) DO NOTHING;

-- Ubigeo INEI · distritos urbanos de Huamanga (Ayacucho).
-- Cargar el catálogo nacional completo (≈1 890 distritos) desde la fuente oficial INEI.
INSERT INTO ubigeos (codigo, departamento, provincia, distrito) VALUES
    ('050101', 'Ayacucho', 'Huamanga', 'Ayacucho'),
    ('050104', 'Ayacucho', 'Huamanga', 'Carmen Alto'),
    ('050110', 'Ayacucho', 'Huamanga', 'San Juan Bautista'),
    ('050115', 'Ayacucho', 'Huamanga', 'Jesús Nazareno'),
    ('050116', 'Ayacucho', 'Huamanga', 'Andrés Avelino Cáceres Dorregaray')
ON CONFLICT (codigo) DO NOTHING;

INSERT INTO planes (codigo, nombre, precio_mensual, max_sucursales, max_usuarios, max_productos, caracteristicas) VALUES
    ('BASICO',      'Básico',      0,   1, 3,  500,   '{"facturacion_electronica": false, "reportes_avanzados": false}'),
    ('EMPRESARIAL', 'Empresarial', 0,   5, 25, 10000, '{"facturacion_electronica": true, "reportes_avanzados": true, "offline": true}')
ON CONFLICT (codigo) DO NOTHING;

-- -----------------------------------------------------------------------------
-- Permisos (modulo.recurso.accion)
-- -----------------------------------------------------------------------------
INSERT INTO permisos (codigo, modulo, accion, descripcion, orden) VALUES
    ('dashboard.ver',                    'dashboard',     'ver',        'Ver panel de inicio y KPIs', 10),
    ('jornadas.ver',                     'jornadas',      'ver',        'Ver jornadas', 20),
    ('jornadas.abrir',                   'jornadas',      'abrir',      'Abrir jornada de sucursal', 21),
    ('jornadas.cerrar',                  'jornadas',      'cerrar',     'Cerrar jornada de sucursal', 22),
    ('empresa.configurar',               'empresa',       'configurar', 'Editar datos de empresa y ajustes operativos', 30),
    ('empresa.integraciones',            'empresa',       'integrar',   'Gestionar credenciales SUNAT, WhatsApp y R2', 31),
    ('sucursales.gestionar',             'sucursales',    'gestionar',  'Crear y editar sucursales', 32),
    ('metodos_pago.gestionar',           'metodos_pago',  'gestionar',  'Gestionar métodos de pago y cuentas de cobro', 33),
    ('impresoras.configurar',            'impresoras',    'configurar', 'Configurar impresoras del dispositivo', 34),
    ('series.gestionar',                 'series',        'gestionar',  'Gestionar series y correlativos', 35),
    ('productos.ver',                    'productos',     'ver',        'Ver catálogo de productos', 40),
    ('productos.crear',                  'productos',     'crear',      'Crear productos', 41),
    ('productos.editar',                 'productos',     'editar',     'Editar productos y precios', 42),
    ('productos.eliminar',               'productos',     'eliminar',   'Desactivar o eliminar productos', 43),
    ('productos.ver_costos',             'productos',     'ver_costos', 'Ver costos y márgenes', 44),
    ('catalogo.gestionar',               'catalogo',      'gestionar',  'Gestionar categorías, marcas, atributos y SKUs', 45),
    ('proveedores.gestionar',            'proveedores',   'gestionar',  'Gestionar proveedores', 46),
    ('inventario.ver',                   'inventario',    'ver',        'Ver stock y Kardex', 50),
    ('inventario.ajustar',               'inventario',    'ajustar',    'Registrar ajustes, mermas y conteos', 51),
    ('inventario.transferir',            'inventario',    'transferir', 'Enviar transferencias entre sucursales', 52),
    ('inventario.recibir',               'inventario',    'recibir',    'Recibir transferencias', 53),
    ('ventas.crear',                     'ventas',        'crear',      'Vender en el POS', 60),
    ('ventas.descuento',                 'ventas',        'descuento',  'Aplicar descuentos', 61),
    ('ventas.precio_libre',              'ventas',        'precio',     'Vender producto libre o modificar precio', 62),
    ('ventas.ver',                       'ventas',        'ver',        'Ver historial de ventas', 63),
    ('ventas.reimprimir',                'ventas',        'reimprimir', 'Reimprimir y reenviar comprobantes', 64),
    ('ventas.anular',                    'ventas',        'anular',     'Anular ventas', 65),
    ('ventas.devolucion',                'ventas',        'devolucion', 'Registrar devoluciones y notas de crédito', 66),
    ('ventas.credito',                   'ventas',        'credito',    'Vender al crédito y registrar abonos', 67),
    ('facturador.emitir',                'facturador',    'emitir',     'Emitir comprobantes desde el facturador', 68),
    ('cajas.gestionar',                  'cajas',         'gestionar',  'Crear y editar cajas registradoras', 70),
    ('turnos.ver',                       'turnos',        'ver',        'Ver turnos y arqueos', 71),
    ('turnos.abrir',                     'turnos',        'abrir',      'Abrir turno de caja', 72),
    ('turnos.cerrar',                    'turnos',        'cerrar',     'Cerrar turno de caja (arqueo)', 73),
    ('caja.ingreso',                     'caja',          'ingreso',    'Registrar ingresos de caja', 74),
    ('caja.egreso',                      'caja',          'egreso',     'Registrar egresos de caja', 75),
    ('caja.anular_movimiento',           'caja',          'anular',     'Anular movimientos de caja', 76),
    ('compras.ver',                      'compras',       'ver',        'Ver compras', 80),
    ('compras.crear',                    'compras',       'crear',      'Registrar compras', 81),
    ('compras.anular',                   'compras',       'anular',     'Anular compras', 82),
    ('clientes.ver',                     'clientes',      'ver',        'Ver clientes', 90),
    ('clientes.crear',                   'clientes',      'crear',      'Crear clientes', 91),
    ('clientes.editar',                  'clientes',      'editar',     'Editar clientes', 92),
    ('empleados.gestionar',              'empleados',     'gestionar',  'Gestionar empleados', 100),
    ('roles.gestionar',                  'roles',         'gestionar',  'Gestionar roles y permisos', 101),
    ('reportes.financieros',             'reportes',      'financieros','Ver reportes financieros', 110),
    ('reportes.operativos',              'reportes',      'operativos', 'Ver reportes de inventario', 111),
    ('suscripcion.gestionar',            'suscripcion',   'gestionar',  'Gestionar suscripción', 120)
ON CONFLICT (codigo) DO NOTHING;

-- Matriz base de roles
INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo)
SELECT 'ADMINISTRADOR', codigo FROM permisos
ON CONFLICT DO NOTHING;

INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo)
SELECT 'SUPERVISOR', codigo FROM permisos
 WHERE codigo NOT IN ('empresa.configurar', 'empresa.integraciones', 'sucursales.gestionar',
                      'roles.gestionar', 'suscripcion.gestionar', 'series.gestionar')
ON CONFLICT DO NOTHING;

INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo)
SELECT 'CAJERO', unnest(ARRAY[
    'dashboard.ver', 'jornadas.ver', 'jornadas.abrir', 'productos.ver', 'inventario.ver',
    'ventas.crear', 'ventas.ver', 'ventas.reimprimir', 'ventas.credito',
    'turnos.ver', 'turnos.abrir', 'turnos.cerrar', 'caja.ingreso', 'caja.egreso',
    'clientes.ver', 'clientes.crear', 'impresoras.configurar'])
ON CONFLICT DO NOTHING;

INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo)
SELECT 'ALMACENERO', unnest(ARRAY[
    'dashboard.ver', 'productos.ver', 'productos.crear', 'productos.editar', 'productos.ver_costos',
    'catalogo.gestionar', 'proveedores.gestionar', 'inventario.ver', 'inventario.ajustar',
    'inventario.transferir', 'inventario.recibir', 'compras.ver', 'compras.crear', 'reportes.operativos'])
ON CONFLICT DO NOTHING;

INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo)
SELECT 'VENDEDOR', unnest(ARRAY[
    'dashboard.ver', 'productos.ver', 'inventario.ver', 'ventas.crear', 'ventas.ver',
    'clientes.ver', 'clientes.crear'])
ON CONFLICT DO NOTHING;
