import 'package:flutter_test/flutter_test.dart';
import 'package:cultura_pos/ui/preparados.dart';

void main() {
  test('unidades de receta legibles', () {
    expect(unidadCorta('G'), 'g');
    expect(unidadCorta('ML'), 'ml');
    expect(unidadCorta('SRV'), 'scoop');
    expect(unidadCorta(null), 'und.');
  });

  test('cantidades sin ceros sobrantes', () {
    expect(cantidadTexto('240.000'), '240');
    expect(cantidadTexto('0.500'), '0.5');
    expect(cantidadTexto(1500), '1,500');
  });

  test('costo de receta con los costos de referencia', () {
    const mapa = {
      'avena': InfoVariante(nombre: 'Avena', unidad: 'G', precio: 0, costo: 0.01),
      'leche': InfoVariante(nombre: 'Leche', unidad: 'ML', precio: 0, costo: 0.005),
      'sin-costo': InfoVariante(nombre: 'Miel', unidad: 'G', precio: 0),
    };
    // 50 g × 0.01 + 300 ml × 0.005 = 2.00
    expect(costoReceta([{'variante_id': 'avena', 'cantidad': '50'}, {'variante_id': 'leche', 'cantidad': '300'}], mapa), closeTo(2.0, 1e-9));
    // Si falta el costo de un ingrediente no se estima
    expect(costoReceta([{'variante_id': 'sin-costo', 'cantidad': '10'}], mapa), isNull);
    expect(margen(12, 2), 83.3);
    expect(margen(12, null), isNull);
  });
}
