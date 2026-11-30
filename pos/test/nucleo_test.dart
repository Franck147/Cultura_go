import 'package:cultura_pos/nucleo/dinero.dart';
import 'package:cultura_pos/nucleo/texto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Dinero.leer acepta coma, punto, número y prefijo S/', () {
    expect(Dinero.leer('12.5'), 1250);
    expect(Dinero.leer('12,50'), 1250);
    expect(Dinero.leer('S/ 7'), 700);
    expect(Dinero.leer(280.0), 28000);
    expect(Dinero.leer(0.1), 10);
    expect(Dinero.leer('1.999'), 200);
    expect(Dinero.leer('1.99999'), isNull);
    expect(Dinero.leer('abc'), isNull);
    expect(Dinero.leer(''), isNull);
  });

  test('Dinero.api con dos decimales', () {
    expect(Dinero.api(0), '0.00');
    expect(Dinero.api(5), '0.05');
    expect(Dinero.api(54120), '541.20');
    expect(Dinero.api(-500), '-5.00');
  });

  test('normalizar quita tildes y espacios repetidos', () {
    expect(normalizar('  Proteína   WHEY Ñandú '), 'proteina whey nandu');
  });
}
