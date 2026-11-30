import 'package:cultura_pos/datos/base_local.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('cuenta pendientes, omitidas, rechazadas y en conflicto; no las aplicadas', () async {
    final db = BaseLocal(NativeDatabase.memory());
    addTearDown(db.close);
    expect(await db.operacionesSinResolver(), 0);

    final a = await db.encolar('a', 'venta.crear', {'id': 'a'});
    final b = await db.encolar('b', 'venta.crear', {'id': 'b'});
    final c = await db.encolar('c', 'cliente.guardar', {'id': 'c'});
    await db.encolar('d', 'venta.crear', {'id': 'd'});
    await db.marcarResultado(a, EstadoOperacion.aplicada);
    await db.marcarResultado(b, EstadoOperacion.rechazada, error: 'Stock insuficiente');
    await db.marcarResultado(c, EstadoOperacion.conflicto, error: 'Versión desactualizada');

    // b (rechazada), c (conflicto) y d (pendiente): no se pueden perder al cambiar de cuenta
    expect(await db.operacionesSinResolver(), 3);

    // Vaciar la base (cambio de cuenta sin pendientes) no deja nada de la anterior
    await db.vaciar();
    expect(await db.operacionesSinResolver(), 0);
    expect(await db.ajuste('sesion'), isNull);
  });
}
