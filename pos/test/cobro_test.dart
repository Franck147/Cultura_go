import 'package:flutter_test/flutter_test.dart';
import 'package:cultura_pos/ui/cobro.dart';

void main() {
  group('repartirMontos (pago mixto)', () {
    test('un solo método automático cobra el total', () {
      expect(repartirMontos(montos: [0], manuales: [false], total: 10000), [10000]);
    });

    test('al agregar Yape el efectivo conserva el total hasta que se escriba algo', () {
      expect(repartirMontos(montos: [10000, 0], manuales: [false, false], total: 10000), [10000, 0]);
    });

    test('escribir 40 en Yape deja 60 en efectivo', () {
      expect(repartirMontos(montos: [10000, 4000], manuales: [false, true], total: 10000), [6000, 4000]);
    });

    test('escribir 70 en efectivo deja 30 en Yape', () {
      expect(repartirMontos(montos: [7000, 0], manuales: [true, false], total: 10000), [7000, 3000]);
    });

    test('tres métodos: la primera automática completa', () {
      expect(repartirMontos(montos: [0, 2500, 0], manuales: [false, true, false], total: 10000), [7500, 2500, 0]);
    });

    test('si lo escrito supera el total, las automáticas quedan en 0', () {
      expect(repartirMontos(montos: [0, 12000], manuales: [false, true], total: 10000), [0, 12000]);
    });

    test('todo manual se respeta tal cual', () {
      expect(repartirMontos(montos: [3000, 5000], manuales: [true, true], total: 10000), [3000, 5000]);
    });
  });
}
