import 'dart:typed_data';

class DispositivoBluetooth {
  const DispositivoBluetooth({required this.nombre, required this.mac});
  final String nombre;
  final String mac;
}

Future<void> enviarEscPosTcp(String direccion, Uint8List bytes) async {
  throw UnsupportedError('La impresión TCP ESC/POS directa requiere app Android o Windows Desktop.');
}

Future<List<DispositivoBluetooth>> listarImpresorasBluetooth() async => const [];

Future<void> enviarEscPosBluetooth(String mac, Uint8List bytes) async {
  throw UnsupportedError('La impresión Bluetooth ESC/POS directa requiere app Android.');
}
