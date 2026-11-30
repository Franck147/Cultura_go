import 'dart:convert';

import 'package:cultura_pos/datos/base_local.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BaseLocal db;

  setUp(() => db = BaseLocal(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<String> estado(String id) async => (await db.operacion(id))!.estado;

  test('lo que depende de una operación rechazada pasa a conflicto y no frena la cola', () async {
    await db.encolar('turno', 'turno.abrir', {'id': 't1'});
    await db.encolar('venta1', 'venta.crear', {'id': 'v1'}, dependeDe: ['turno']);
    await db.encolar('venta2', 'venta.crear', {'id': 'v2'}, dependeDe: ['venta1']);
    await db.encolar('mov', 'movimiento_caja.crear', {'id': 'm1'});
    await db.marcarResultado('turno', EstadoOperacion.rechazada, error: 'VALIDACION: caja inactiva');

    expect(await db.bloquearDependientes(), 2, reason: 'venta1 y, en cadena, venta2');
    expect(await estado('venta1'), EstadoOperacion.conflicto);
    expect(await estado('venta2'), EstadoOperacion.conflicto);
    expect((await db.operacion('venta1'))!.error, startsWith('DEPENDENCIA: '));
    expect((await db.porEnviar()).map((o) => o.id), ['mov'], reason: 'lo independiente sigue saliendo');

    // Reintentar la rechazada reactiva también las que esperaban por ella
    await db.reintentarOperacion('turno');
    expect((await db.porEnviar()).map((o) => o.id), ['turno', 'venta1', 'venta2', 'mov']);
  });

  test('descartar una venta la saca de la cola y la marca como descartada', () async {
    await db.encolar('op', 'venta.crear', {'id': 'v9'});
    await db.marcarResultado('op', EstadoOperacion.rechazada, error: 'STOCK_INSUFICIENTE');
    await db.descartarOperacion('op');
    expect(await estado('op'), EstadoOperacion.descartada);
    expect(await db.operacionesSinResolver(), 0, reason: 'ya no bloquea el cambio de cuenta');
  });

  test('cliente creado offline: la venta depende de su alta y se reasigna al id del servidor', () async {
    await db.encolar('op-cli', 'cliente.guardar', {'id': 'cli-local', 'numero_documento': '45678912'});
    expect(await db.operacionPendienteCliente('cli-local'), 'op-cli');
    await db.encolar('op-venta', 'venta.crear', {'id': 'v1', 'cliente_id': 'cli-local'}, dependeDe: ['op-cli']);
    await db.encolar('op-otra', 'venta.crear', {'id': 'v2', 'cliente_id': 'otro'});

    expect(await db.reasignarCliente('cli-local', 'cli-real'), 1);
    final venta = jsonDecode((await db.operacion('op-venta'))!.datos) as Map<String, dynamic>;
    expect(venta['cliente_id'], 'cli-real');
    final otra = jsonDecode((await db.operacion('op-otra'))!.datos) as Map<String, dynamic>;
    expect(otra['cliente_id'], 'otro');
  });

  test('serie: la de la caja y, si no tiene, la general de la sucursal', () async {
    Map<String, dynamic> serie(String id, String s, String? caja, String suc) =>
        {'id': id, 'version_sync': '1', 'serie': s, 'caja_id': caja, 'sucursal_id': suc, 'correlativo_actual': 5, 'activo': true};
    await db.aplicarPull({
      'series': [serie('sg', 'B001', null, 'suc-1'), serie('sc', 'T001', 'caja-1', 'suc-1'), serie('so', 'B002', null, 'suc-2')],
    }, const []);
    expect((await db.serie('caja-1', sucursalId: 'suc-1'))!.serie, 'T001', reason: 'la propia de la caja tiene prioridad');
    expect((await db.serie('caja-sin-serie', sucursalId: 'suc-1'))!.serie, 'B001', reason: 'general de su sucursal');
    expect(await db.serie('caja-sin-serie', sucursalId: 'suc-3'), isNull);
  });
}
