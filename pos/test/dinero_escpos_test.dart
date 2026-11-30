import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:cultura_pos/nucleo/dinero.dart';
import 'package:cultura_pos/nucleo/escpos.dart';

void main() {
  group('Dinero.leer', () {
    test('redondea hasta 4 decimales a céntimos', () {
      expect(Dinero.leer('10.1255'), 1013);
      expect(Dinero.leer('10.1249'), 1012);
      expect(Dinero.leer('0.0250'), 3);
    });

    test('soporta separadores de miles y moneda', () {
      expect(Dinero.leer('1,234.50'), 123450);
      expect(Dinero.leer('1.234,50'), 123450);
      expect(Dinero.leer('1,250'), 125000);
      expect(Dinero.leer('S/ 25.50'), 2550);
      expect(Dinero.leer('12,5'), 1250);
      expect(Dinero.leer('-12.50'), -1250);
    });

    test('rechaza cadenas inválidas', () {
      expect(Dinero.leer('abc'), isNull);
      expect(Dinero.leer(''), isNull);
      expect(Dinero.leer(null), isNull);
    });
  });

  group('GeneradorEscPos', () {
    test('suma descuento_items + descuento_global e imprime saldo pendiente a crédito', () {
      final gen = GeneradorEscPos(anchoMm: 80);
      final bytes = gen.construirTicketVenta(
        {
          'numero_completo': 'T001-000010',
          'descuento_items': '5.00',
          'descuento_global': '2.50',
          'total': '92.50',
          'saldo_pendiente': '92.50',
          'lineas': [
            {'cantidad': 1, 'descripcion': 'Proteína · ¡Oferta!', 'total': '100.00'},
          ],
          'pagos': const [],
        },
        empresa: 'Cultura Fit',
        cortarPapel: false,
      );
      final texto = latin1.decode(bytes, allowInvalid: true);
      expect(texto, contains('Descuento:'));
      expect(texto, contains('-S/ 7.50'));
      expect(texto, contains('A CREDITO'));
      expect(texto, contains('Saldo pendiente:'));
      expect(texto, contains('S/ 92.50'));
      expect(texto, contains('!Oferta!'));
    });

    test('normalizarTexto reemplaza símbolos no CP437', () {
      expect(GeneradorEscPos.normalizarTexto('A·B • ¿Precio? ¡Sí!'), 'A-B - ?Precio? !Si!');
    });
  });
}
