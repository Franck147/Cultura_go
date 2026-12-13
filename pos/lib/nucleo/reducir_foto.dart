import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Lado máximo con que se envía una foto: el servidor la deja en 500 px, así
/// que 1000 px sobra para que se vea nítida y pesa pocos cientos de KB.
const ladoMaximoFoto = 1000;

/// Achica y recomprime una foto antes de subirla (en un isolate para no
/// trabar la pantalla). Respeta la orientación de la cámara (EXIF). Si ya es
/// pequeña o no se puede leer, devuelve los bytes tal cual.
Future<Uint8List> reducirFoto(Uint8List bytes) => compute(_reducir, bytes);

Uint8List _reducir(Uint8List bytes) {
  try {
    final original = img.decodeImage(bytes);
    if (original == null) return bytes;
    final lado = original.width > original.height ? original.width : original.height;
    if (lado <= ladoMaximoFoto && bytes.length <= 400 * 1024) return bytes;
    var foto = img.bakeOrientation(original);
    if (lado > ladoMaximoFoto) {
      foto = foto.width >= foto.height
          ? img.copyResize(foto, width: ladoMaximoFoto, interpolation: img.Interpolation.average)
          : img.copyResize(foto, height: ladoMaximoFoto, interpolation: img.Interpolation.average);
    }
    // PNG con transparencia (logos) se mantiene en PNG; lo demás a JPEG
    if (foto.hasAlpha && img.findFormatForData(bytes) == img.ImageFormat.png) {
      return Uint8List.fromList(img.encodePng(foto, level: 9));
    }
    return Uint8List.fromList(img.encodeJpg(foto, quality: 80));
  } catch (_) {
    return bytes;
  }
}
