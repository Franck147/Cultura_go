import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _canalBt = MethodChannel('culturafit/escpos_bt');

class DispositivoBluetooth {
  const DispositivoBluetooth({required this.nombre, required this.mac});
  final String nombre;
  final String mac;
}

Future<void> enviarEscPosTcp(String direccion, Uint8List bytes) async {
  final limpia = direccion.trim();
  if (limpia.isEmpty) {
    throw Exception('Configura la IP de la impresora térmica (ej. 192.168.1.50:9100).');
  }
  final partes = limpia.split(':');
  final host = partes.first.trim();
  final puerto = partes.length > 1 ? (int.tryParse(partes[1].trim()) ?? 9100) : 9100;

  // Red: hasta 2 intentos de conexión y tope de envío para no colgar el cobro
  Socket? socket;
  for (var intento = 1; intento <= 2 && socket == null; intento++) {
    try {
      socket = await Socket.connect(host, puerto, timeout: const Duration(seconds: 4));
    } on SocketException {
      if (intento == 2) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
  }
  try {
    socket!.add(bytes);
    await socket.flush().timeout(const Duration(seconds: 10));
  } finally {
    await socket?.close();
  }
}

Future<List<DispositivoBluetooth>> listarImpresorasBluetooth() async {
  if (defaultTargetPlatform != TargetPlatform.android) return const [];
  final lista = await _canalBt.invokeListMethod<dynamic>('listarDispositivos') ?? const [];
  return lista
      .whereType<Map>()
      .map(
        (m) => DispositivoBluetooth(
          nombre: (m['nombre'] ?? 'Bluetooth').toString(),
          mac: (m['mac'] ?? '').toString(),
        ),
      )
      .where((d) => d.mac.isNotEmpty)
      .toList();
}

Future<void> enviarEscPosBluetooth(String mac, Uint8List bytes) async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    throw UnsupportedError('La impresión Bluetooth ESC/POS directa está disponible en Android.');
  }
  if (mac.trim().isEmpty) {
    throw Exception('Selecciona la dirección MAC de la impresora Bluetooth.');
  }
  // El nativo ya limita la conexión (8 s × 3 intentos y 3 métodos); este tope cubre
  // también la espera del diálogo de permiso y el envío por partes.
  try {
    await _canalBt.invokeMethod<void>('imprimirBytes', <String, dynamic>{
      'mac': mac.trim(),
      'bytes': bytes,
    }).timeout(const Duration(seconds: 90));
  } on TimeoutException {
    throw Exception('La impresora Bluetooth no respondió. Verifica que esté encendida y vuelve a intentar.');
  } on PlatformException catch (e) {
    throw Exception(e.message ?? 'No se pudo imprimir por Bluetooth (${e.code}).');
  }
}
