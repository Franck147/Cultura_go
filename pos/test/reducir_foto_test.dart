import 'dart:typed_data';

import 'package:cultura_pos/nucleo/reducir_foto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('una foto grande de cámara se achica a 1000 px y pesa mucho menos', () async {
    final foto = img.Image(width: 4000, height: 3000);
    for (final p in foto) {
      p
        ..r = (p.x * 7 + p.y * 3) % 256
        ..g = (p.x * p.y) % 256
        ..b = (p.y * 5) % 256;
    }
    final original = Uint8List.fromList(img.encodeJpg(foto, quality: 95));
    final reducida = await reducirFoto(original);
    final r = img.decodeImage(reducida)!;
    expect(r.width, 1000);
    expect(r.height, 750);
    expect(reducida.length, lessThan(original.length ~/ 4));
  });

  test('una imagen pequeña se envía tal cual', () async {
    final chica = Uint8List.fromList(img.encodeJpg(img.Image(width: 400, height: 400)));
    expect(await reducirFoto(chica), equals(chica));
  });
}
