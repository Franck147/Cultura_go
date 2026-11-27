import 'package:intl/intl.dart';

/// El POS maneja importes en céntimos (enteros) para no arrastrar errores de
/// coma flotante; la API los recibe como texto con 2 decimales.
abstract final class Dinero {
  // Como en los comprobantes peruanos: símbolo delante, punto decimal y coma de miles.
  static final _formato = NumberFormat('#,##0.00', 'en_US');

  /// "S/ 1,234.50"
  static String mostrar(int centimos) =>
      centimos < 0 ? '-S/ ${_formato.format(-centimos / 100)}' : 'S/ ${_formato.format(centimos / 100)}';

  /// "1234.50" (formato del contrato)
  static String api(int centimos) {
    final signo = centimos < 0 ? '-' : '';
    final a = centimos.abs();
    return '$signo${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
  }

  /// Lee "12.5", "12,50", 12.5 o "S/ 12.50" → 1250. Devuelve null si no es un importe.
  static int? leer(Object? valor) {
    if (valor == null) return null;
    if (valor is num) return (valor * 100).round();
    final t = valor.toString().replaceAll('S/', '').replaceAll(' ', '').replaceAll(',', '.').trim();
    if (t.isEmpty || !RegExp(r'^-?\d+(\.\d{0,2})?$').hasMatch(t)) return null;
    final partes = t.split('.');
    final negativo = partes[0].startsWith('-');
    final entero = int.parse(partes[0].replaceAll('-', ''));
    final dec = partes.length > 1 ? int.parse(partes[1].padRight(2, '0')) : 0;
    final c = entero * 100 + dec;
    return negativo ? -c : c;
  }
}

/// ICBPER por bolsa plástica (S/ 0.50 desde 2023), igual que el backend.
const icbperPorUnidad = 50;
