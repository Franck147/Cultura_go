import 'package:intl/intl.dart';

/// El POS maneja importes en céntimos (enteros) para no arrastrar errores de
/// coma flotante; la API los recibe como texto con 2 decimales.
abstract final class Dinero {
  // Como en los comprobantes peruanos: símbolo delante, punto decimal y coma de miles.
  static final _formato = NumberFormat('#,##0.00', 'en_US');

  /// Costo con hasta 6 decimales en formato del contrato (Decimal): "0.0125".
  /// Los costos por gramo o por scoop no se pueden llevar a céntimos sin
  /// perder precisión. Acepta coma o punto decimal; null si no es válido.
  static String? costoApi(String texto) {
    var t = texto.replaceAll('S/', '').replaceAll(' ', '').trim();
    if (t.isEmpty) return null;
    if (t.contains(',') && t.contains('.')) {
      t = t.lastIndexOf(',') > t.lastIndexOf('.') ? t.replaceAll('.', '').replaceAll(',', '.') : t.replaceAll(',', '');
    } else {
      t = t.replaceAll(',', '.');
    }
    final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,6}))?$').firstMatch(t);
    if (m == null) return null;
    final dec = (m.group(2) ?? '').replaceFirst(RegExp(r'0+$'), '');
    return '${int.parse(m.group(1)!)}.${dec.padRight(2, '0')}';
  }

  /// "S/ 1,234.50"
  static String mostrar(int centimos) =>
      centimos < 0 ? '-S/ ${_formato.format(-centimos / 100)}' : 'S/ ${_formato.format(centimos / 100)}';

  /// "1234.50" (formato del contrato)
  static String api(int centimos) {
    final signo = centimos < 0 ? '-' : '';
    final a = centimos.abs();
    return '$signo${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
  }

  /// Lee "12.5", "12,50", "1,234.50", "1.234,50", 12.5 o "S/ 12.50" → 1250. Devuelve null si no es un importe.
  static int? leer(Object? valor) {
    if (valor == null) return null;
    if (valor is num) return (valor * 100).round();
    var t = valor.toString().replaceAll('S/', '').replaceAll(' ', '').trim();
    if (t.isEmpty) return null;
    final tieneComa = t.contains(',');
    final tienePunto = t.contains('.');
    if (tieneComa && tienePunto) {
      if (t.lastIndexOf(',') > t.lastIndexOf('.')) {
        // Formato 1.234,56 -> eliminar miles '.' y usar ',' como decimal
        t = t.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // Formato 1,234.56 -> eliminar miles ','
        t = t.replaceAll(',', '');
      }
    } else if (tieneComa) {
      final partesComa = t.split(',');
      if (partesComa.length > 2) {
        t = partesComa.join('');
      } else if (partesComa.length == 2) {
        final decLen = partesComa[1].length;
        // 1,250 sin decimales vs 12,50: si tiene exactamente 3 digitos y no parece precio unitario? En Perú ',' suele ser miles si son 3 dígitos > 0, salvo decimales de 1-2 o 4 dígitos
        t = decLen == 3 && partesComa[0].replaceAll('-', '').isNotEmpty && int.tryParse(partesComa[0].replaceAll('-', '')) != 0
            ? partesComa.join('')
            : '${partesComa[0]}.${partesComa[1]}';
      }
    }
    if (!RegExp(r'^-?\d+(\.\d{1,4})?$').hasMatch(t)) return null;
    final partes = t.split('.');
    final negativo = partes[0].startsWith('-');
    final entero = int.parse(partes[0].replaceAll('-', ''));
    var c = entero * 100;
    if (partes.length > 1) {
      final decStr = partes[1].padRight(4, '0');
      final primerosDos = int.parse(decStr.substring(0, 2));
      final resto = int.parse(decStr.substring(2, 4));
      c += primerosDos + (resto >= 50 ? 1 : 0);
    }
    return negativo ? -c : c;
  }
}
