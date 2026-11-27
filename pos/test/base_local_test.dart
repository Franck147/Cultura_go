import 'package:cultura_pos/datos/base_local.dart';
import 'package:cultura_pos/estado/ventas.dart';
import 'package:cultura_pos/nucleo/dinero.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const s1 = 'suc-1', s2 = 'suc-2', caja = 'caja-1';

Map<String, dynamic> fila(String id, int v, Map<String, dynamic> datos) => {'id': id, 'version_sync': '$v', ...datos};

/// Lo que devolvería GET /sync/pull para un catálogo mínimo.
Map<String, dynamic> cambios() => {
      'productos': [
        fila('p1', 1, {'nombre': 'Proteína Whey', 'aplica_icbper': false, 'activo': true, 'deleted_at': null}),
        fila('p2', 2, {'nombre': 'Bolsa', 'aplica_icbper': true, 'activo': true, 'deleted_at': null}),
        fila('p3', 3, {'nombre': 'Descontinuado', 'aplica_icbper': false, 'activo': false, 'deleted_at': null}),
      ],
      'producto_variantes': [
        fila('v1', 4, {'producto_id': 'p1', 'nombre': 'Pote 5 lb', 'codigo': 'WHEY-5', 'precio_venta': 280.00, 'sku_id': 'sku1',
            'factor_sku': 74.0, 'activo': true, 'deleted_at': null}),
        fila('v1b', 5, {'producto_id': 'p1', 'nombre': 'Scoop', 'codigo': 'WHEY-S', 'precio_venta': 5.00, 'sku_id': 'sku1',
            'factor_sku': 1.0, 'activo': true, 'deleted_at': null}),
        fila('v2', 6, {'producto_id': 'p2', 'nombre': null, 'codigo': 'BOLSA', 'precio_venta': 0.10, 'sku_id': null,
            'factor_sku': 1.0, 'activo': true, 'deleted_at': null}),
        fila('v3', 7, {'producto_id': 'p3', 'nombre': null, 'codigo': 'X', 'precio_venta': 1.00, 'sku_id': null,
            'factor_sku': 1.0, 'activo': true, 'deleted_at': null}),
      ],
      'variante_precios_sucursal': [
        fila('vp1', 8, {'variante_id': 'v1', 'sucursal_id': s1, 'precio_venta': 270.00}),
        fila('vp2', 9, {'variante_id': 'v1', 'sucursal_id': s2, 'precio_venta': 290.00}),
      ],
      'stock': [fila('st1', 10, {'sucursal_id': s1, 'sku_id': 'sku1', 'cantidad': 740.000})],
      'codigos_barra': [fila('cb1', 11, {'variante_id': 'v1', 'codigo': '7750000000011'})],
      'series': [
        fila('se1', 12, {'caja_id': caja, 'tipo_comprobante': 'TICKET', 'serie': 'T001', 'correlativo_actual': 41, 'activo': true}),
      ],
      'metodos_pago': [
        fila('m1', 13, {'codigo': 'EFECTIVO', 'nombre': 'Efectivo', 'tipo': 'EFECTIVO', 'requiere_referencia': false,
            'permite_vuelto': true, 'activo': true, 'deleted_at': null, 'orden': 1}),
        fila('m2', 14, {'codigo': 'YAPE', 'nombre': 'Yape', 'tipo': 'BILLETERA', 'requiere_referencia': true,
            'permite_vuelto': false, 'activo': true, 'deleted_at': null, 'orden': 2}),
        fila('m3', 15, {'codigo': 'PLIN', 'nombre': 'Plin', 'tipo': 'BILLETERA', 'requiere_referencia': true,
            'permite_vuelto': false, 'activo': true, 'deleted_at': null, 'orden': 3}),
      ],
      'sucursal_metodos_pago': [fila('sm1', 16, {'sucursal_id': s1, 'metodo_pago_id': 'm3', 'habilitado': false})],
    };

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BaseLocal db;

  setUp(() async {
    db = BaseLocal(NativeDatabase.memory());
    await db.aplicarPull(cambios(), const []);
    await db.reconstruirCatalogo(s1);
  });
  tearDown(() => db.close());

  test('catálogo de la sucursal: precio propio, stock por factor, inactivos fuera', () async {
    final todo = await db.buscar('');
    expect(todo.map((i) => i.varianteId), unorderedEquals(['v1', 'v1b', 'v2']));
    final pote = todo.firstWhere((i) => i.varianteId == 'v1');
    expect(pote.nombre, 'Proteína Whey · Pote 5 lb');
    expect(pote.precio, 27000, reason: 'precio de la sucursal 1 sobre el de lista');
    expect((pote.stockSku! / pote.factor).floor(), 10);
    expect(todo.firstWhere((i) => i.varianteId == 'v2').stockSku, isNull, reason: 'sin SKU no controla stock');
  });

  test('búsqueda sin tildes por palabras y código exacto', () async {
    expect((await db.buscar('proteina pote')).single.varianteId, 'v1');
    expect((await db.buscar('WHEY-S')).single.varianteId, 'v1b');
    expect((await db.porCodigo('7750000000011'))?.varianteId, 'v1');
    expect((await db.porCodigo('BOLSA'))?.varianteId, 'v2');
    expect(await db.porCodigo('77500'), isNull, reason: 'un prefijo no es el código');
  });

  test('métodos habilitados en la sucursal', () async {
    expect((await db.metodosPago(s1)).map((m) => m.codigo), ['EFECTIVO', 'YAPE']);
    expect((await db.metodosPago(s2)).map((m) => m.codigo), ['EFECTIVO', 'YAPE', 'PLIN']);
  });

  test('las ventas en cola siguen descontando stock tras un nuevo pull', () async {
    final venta = {
      'lineas': [
        {'variante_id': 'v1', 'cantidad': '2', 'precio_unitario': '270.00'},
        {'variante_id': 'v1b', 'cantidad': '4', 'precio_unitario': '5.00'},
      ],
    };
    await db.encolar('op1', 'venta.crear', venta);
    await db.descontarStock(venta);
    var pote = (await db.porCodigo('WHEY-5'))!;
    expect(pote.stockSku, 740 - 148 - 4);
    await db.reconstruirCatalogo(s1);
    pote = (await db.porCodigo('WHEY-5'))!;
    expect(pote.stockSku, 740 - 148 - 4, reason: 'el pull trae el stock del servidor, que aún no conoce la venta');
    await db.marcarResultado('op1', EstadoOperacion.aplicada);
    await db.reconstruirCatalogo(s1);
    expect((await db.porCodigo('WHEY-5'))!.stockSku, 740);
  });

  test('numeración offline continúa el correlativo y lo usado en el equipo', () async {
    final serie = (await db.serie(caja, 'TICKET'))!;
    expect(serie.serie, 'T001');
    expect(await db.siguienteNumero(serie), 42);
    expect(await db.siguienteNumero(serie), 43);
    await db.registrarNumeroUsado(serie.id, 50); // venta online numerada por el servidor
    expect(await db.siguienteNumero(serie), 51);
  });

  test('cola en orden de secuencia y conteo de pendientes', () async {
    await db.encolar('a', 'jornada.abrir', {'id': 'j'});
    await db.encolar('b', 'turno.abrir', {'id': 't'}, dependeDe: ['a']);
    expect((await db.porEnviar()).map((o) => o.id), ['a', 'b']);
    expect(await db.pendientes().first, 2);
    await db.marcarResultado('a', EstadoOperacion.aplicada);
    await db.marcarResultado('b', EstadoOperacion.omitida);
    expect((await db.porEnviar()).map((o) => o.id), ['b'], reason: 'OMITIDA se reintenta');
  });

  test('eliminaciones del pull borran la fila local', () async {
    await db.aplicarPull({}, [
      {'tabla': 'codigos_barra', 'id': 'cb1'},
    ]);
    await db.reconstruirCatalogo(s1);
    expect(await db.porCodigo('7750000000011'), isNull);
  });

  test('total del carrito igual que el backend (ICBPER por bolsa)', () async {
    final pote = (await db.porCodigo('WHEY-5'))!;
    final bolsa = (await db.porCodigo('BOLSA'))!;
    final lineas = [LineaCarrito(pote, 2), LineaCarrito(bolsa, 2)];
    expect(totalDe(lineas), 54000 + 20 + 100);
    expect(Dinero.api(totalDe(lineas)), '541.20');
  });
}
