import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:cultura_pos/nucleo/escpos.dart';

void main() {
  test('normaliza caracteres latinos a ASCII imprimible', () {
    expect(
      GeneradorEscPos.normalizarTexto('Proteína Whey – 5lb Ñandú 100°'),
      'Proteina Whey - 5lb Nandu 100o',
    );
  });

  test(
    'genera ticket 58mm y 80mm con comandos ESC/POS de init, corte y gaveta',
    () {
      final venta = <String, dynamic>{
        'numero_completo': 'T001-000123',
        'tipo_comprobante': 'TICKET',
        'total': '189.90',
        'vuelto': '10.10',
        'sucursal': {'nombre': 'Sucursal Centro Ayacucho'},
        'cliente': {'nombre': 'María Pérez'},
        'lineas': [
          {
            'descripcion': 'Creapure 300g',
            'cantidad': '1',
            'precio_unitario': '189.90',
            'total': '189.90',
          },
        ],
        'pagos': [
          {'metodo': 'Efectivo', 'monto': '200.00'},
        ],
      };

      final g80 = GeneradorEscPos(anchoMm: 80);
      expect(g80.columnas, 48);
      final b80 = g80.construirTicketVenta(
        venta,
        abrirGaveta: true,
        cortarPapel: true,
      );
      expect(b80.take(2), [0x1B, 0x40]);
      expect(b80.skip(2).take(5), [0x1B, 0x70, 0x00, 0x19, 0xFA]);
      expect(b80.sublist(b80.length - 4), [0x1D, 0x56, 0x42, 0x00]);
      final texto = ascii.decode(b80, allowInvalid: true);
      expect(texto, contains('CULTURA FIT'));
      expect(texto, contains('Maria Perez'));
      expect(texto, contains('Creapure 300g'));
      expect(texto, contains('S/ 189.90'));

      final g58 = GeneradorEscPos(anchoMm: 58);
      expect(g58.columnas, 32);
      final b58 = g58.construirPrueba(nombreImpresora: 'Térmica BT');
      final pruebaTxt = ascii.decode(b58, allowInvalid: true);
      expect(pruebaTxt, contains('58 mm (32 cols)'));
      expect(pruebaTxt, contains('Termica BT'));
    },
  );

  test("el ticket imprime todos los datos de la sucursal (dirección, distrito, teléfono y correo)", () {
    final venta = <String, dynamic>{
      "numero_completo": "T001-000124",
      "total": "20.00",
      "sucursal": {
        "nombre": "Cultura Fit Centro",
        "direccion": "Jr. 28 de Julio 245",
        "localidad": "Carmen Alto - Huamanga - Ayacucho",
        "telefono": "966 123 456",
        "email": "centro@culturafit.pe",
      },
      "lineas": const [],
      "pagos": const [],
    };
    final texto = ascii.decode(
      GeneradorEscPos(anchoMm: 80).construirTicketVenta(venta),
      allowInvalid: true,
    );
    for (final linea in [
      "Cultura Fit Centro",
      "Jr. 28 de Julio 245",
      "Carmen Alto - Huamanga - Ayacucho",
      "Tel: 966 123 456",
      "centro@culturafit.pe",
    ]) {
      expect(texto, contains(linea));
    }
    // Sin datos opcionales no se imprimen líneas vacías de la sede
    final minimo = ascii.decode(
      GeneradorEscPos().construirTicketVenta({
        "numero_completo": "T1",
        "total": "1.00",
        "sucursal": {"nombre": "Sede"},
      }),
      allowInvalid: true,
    );
    expect(minimo, isNot(contains("Tel:")));
  });
}
