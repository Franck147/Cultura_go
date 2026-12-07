import 'package:cultura_pos/datos/base_local.dart';
import 'package:cultura_pos/estado/ventas.dart';
import 'package:cultura_pos/ui/tema.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _fila(String id, int v, Map<String, dynamic> datos) => {'id': id, 'version_sync': '$v', ...datos};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('reconstruirCatalogo respeta usar_nombre_corto, categoria, imagen y helpers locales', () async {
    final db = BaseLocal(NativeDatabase.memory());
    addTearDown(db.close);

    await db.aplicarPull({
      'empresa_configuracion': [
        _fila('cfg1', 1, {'usar_nombre_corto': true, 'permitir_venta_sin_stock': false}),
      ],
      'categorias': [
        _fila('cat1', 2, {'nombre': 'Proteinas', 'activo': true}),
        _fila('cat2', 3, {'nombre': 'Creatinas', 'activo': true}),
      ],
      'productos': [
        _fila('p1', 4, {'nombre': 'Proteína Whey Gold Standard 5 lb', 'nombre_corto': 'Whey Gold', 'categoria_id': 'cat1', 'activo': true, 'deleted_at': null}),
        _fila('p2', 5, {'nombre': 'Creatina Monohidratada 300g', 'nombre_corto': null, 'categoria_id': 'cat2', 'activo': true, 'deleted_at': null}),
      ],
      'producto_imagenes': [
        _fila('img2', 6, {'producto_id': 'p1', 'url': '/uploads/whey-2.webp', 'orden': 2}),
        _fila('img1', 7, {'producto_id': 'p1', 'url': '/uploads/whey-1.webp', 'orden': 1}),
      ],
      'producto_variantes': [
        _fila('v1', 8, {'producto_id': 'p1', 'nombre': 'Chocolate', 'codigo': 'WHEY-CH', 'precio_venta': 290.00, 'sku_id': 's1', 'factor_sku': 1.0, 'activo': true, 'deleted_at': null}),
        _fila('v2', 9, {'producto_id': 'p2', 'nombre': null, 'codigo': 'CREA-300', 'precio_venta': 95.00, 'sku_id': 's2', 'factor_sku': 1.0, 'activo': true, 'deleted_at': null}),
      ],
      'stock': [
        _fila('st1', 10, {'sku_id': 's1', 'sucursal_id': 'suc1', 'cantidad': 6.0}),
        _fila('st2', 11, {'sku_id': 's2', 'sucursal_id': 'suc1', 'cantidad': 12.0}),
      ],
      'clientes': [
        _fila('c1', 12, {'nombre_razon_social': 'Juan Perez', 'numero_documento': '44556677', 'tipo_documento': 'DNI', 'activo': true}),
        _fila('c2', 13, {'nombre_razon_social': 'Ana Gomez', 'numero_documento': '77889900', 'tipo_documento': 'DNI', 'activo': true}),
        _fila('c3', 14, {'nombre_razon_social': 'Cliente Inactivo', 'numero_documento': '11223344', 'tipo_documento': 'DNI', 'activo': false}),
      ],
      'conceptos_caja': [
        _fila('cc1', 14, {'codigo': 'GASTO_LIMPIEZA', 'nombre': 'Limpieza', 'tipo': 'EGRESO', 'activo': true}),
        _fila('cc2', 15, {'codigo': 'DEVOLUCION_CLIENTE', 'nombre': 'Devolución', 'tipo': 'EGRESO', 'activo': true}),
        _fila('cc3', 16, {'codigo': 'INGRESO_SENCILLO', 'nombre': 'Sencillo', 'tipo': 'INGRESO', 'activo': true}),
      ],
    }, const []);
    await db.reconstruirCatalogo('suc1');

    final cats = await db.categoriasLocales();
    expect(cats.map((c) => c.nombre).toList(), ['Creatinas', 'Proteinas']);

    final soloCat1 = await db.buscar('', categoriaId: 'cat1');
    expect(soloCat1.length, 1);
    expect(soloCat1.first.nombre, 'Whey Gold · Chocolate');
    expect(soloCat1.first.imagenUrl, '/uploads/whey-1.webp');
    expect(soloCat1.first.categoriaId, 'cat1');

    final buscaNombreLargo = await db.buscar('Standard');
    expect(buscaNombreLargo.length, 1);
    expect(buscaNombreLargo.first.varianteId, 'v1');

    // Offline se listan los clientes activos replicados (la deuda la calcula el servidor)
    final clientes = await db.clientesLocales('');
    expect(clientes.map((c) => c['nombre_razon_social']).toList(), ['Ana Gomez', 'Juan Perez']);
    final porDocumento = await db.clientesLocales('44556677');
    expect(porDocumento.single['nombre_razon_social'], 'Juan Perez');

    final egresos = await db.conceptosCajaLocales('EGRESO');
    expect(egresos.length, 1);
    expect(egresos.first.codigo, 'GASTO_LIMPIEZA');

    final ingresos = await db.conceptosCajaLocales('INGRESO');
    expect(ingresos.length, 1);
    expect(ingresos.first.codigo, 'INGRESO_SENCILLO');
  });

  test('LineaCarrito calcula precio editado, descuento por línea, producto libre y descuento global', () {
    const item = ItemCatalogo(
      varianteId: 'v1',
      nombre: 'Proteína Whey',
      nombreCorto: 'Whey',
      categoriaId: 'cat1',
      imagenUrl: null,
      codigo: 'WHEY-1',
      codigos: ' ',
      precio: 10000,
      skuId: 's1',
      factor: 1,
      stockSku: 5,
      busqueda: 'proteina whey',
    );
    const libreItem = ItemCatalogo(
      varianteId: '__libre__',
      nombre: 'Shaker',
      nombreCorto: null,
      categoriaId: null,
      imagenUrl: null,
      codigo: null,
      codigos: '',
      precio: 2500,
      skuId: null,
      factor: 1,
      stockSku: null,
      busqueda: 'shaker',
    );

    final l1 = const LineaCarrito(item, 2, precioUnitario: 9500, descuento: 1000);
    expect(l1.importe, 19000);
    expect(l1.total, 18000);

    final l2 = const LineaCarrito(libreItem, 1, descripcionLibre: 'Shaker promo', unidadMedidaLibre: 'UND');
    expect(l2.esLibre, true);
    expect(l2.total, 2500);

    expect(totalDe([l1, l2], descuentoGlobal: 500), 20000);
    expect(totalDe([l2], descuentoGlobal: 99999), 0);
  });

  test('PaletaCultura claro y oscuro coincide con tokens de diseño', () {
    expect(PaletaCultura.claro.fondo, const Color(0xFFF6F7F5));
    expect(PaletaCultura.claro.marca, const Color(0xFF0F8A5F));
    expect(PaletaCultura.oscuro.fondo, const Color(0xFF0B110D));
    expect(PaletaCultura.oscuro.marca, const Color(0xFF0F8A5F));
  });
}
