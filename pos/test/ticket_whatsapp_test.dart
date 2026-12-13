import 'dart:convert';

import 'package:cultura_pos/nucleo/ticket_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es_PE'));

  test('celulares peruanos válidos para WhatsApp', () {
    expect(telefonoWhatsApp('986 597 674'), '51986597674');
    expect(telefonoWhatsApp('+51 986597674'), '51986597674');
    expect(telefonoWhatsApp('014567890'), isNull);
    expect(telefonoWhatsApp(null), isNull);
  });

  test('el ticket se genera como PDF para adjuntarlo', () async {
    final bytes = await ticketPdfBytes({
      'numero_completo': 'T001-000001',
      'fecha_emision': '2026-12-12T17:35:00Z',
      'total': '200.00',
      'cliente': {'nombre': 'CLIENTE PRUEBA', 'telefono': '986597674'},
      'lineas': [
        {'descripcion': 'ISO WEY GOLD 1kg', 'cantidad': '1', 'precio_unitario': '200.00', 'total': '200.00'},
      ],
      'pagos': [
        {'metodo': 'Efectivo', 'monto': '200.00'},
      ],
    }, empresa: 'CULTURA FIT');
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
