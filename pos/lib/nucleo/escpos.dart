import 'dart:typed_data';
import 'fechas.dart';

class GeneradorEscPos {
  GeneradorEscPos({this.anchoMm = 80});

  final int anchoMm;

  int get columnas => anchoMm <= 60 ? 32 : 48;

  static const List<int> _cmdInit = [0x1B, 0x40];
  static const List<int> _cmdCentro = [0x1B, 0x61, 0x01];
  static const List<int> _cmdIzq = [0x1B, 0x61, 0x00];
  static const List<int> _cmdNegritaOn = [0x1B, 0x45, 0x01];
  static const List<int> _cmdNegritaOff = [0x1B, 0x45, 0x00];
  static const List<int> _cmdDobleAltoOn = [0x1D, 0x21, 0x01];
  static const List<int> _cmdTamNormal = [0x1D, 0x21, 0x00];
  static const List<int> _cmdCorteParcial = [0x1D, 0x56, 0x42, 0x00];
  static const List<int> _cmdGaveta = [0x1B, 0x70, 0x00, 0x19, 0xFA];

  Uint8List construirTicketVenta(
    Map<String, dynamic> venta, {
    String empresa = 'Cultura Fit',
    String? notaPie,
    bool cortarPapel = true,
    bool abrirGaveta = false,
  }) {
    final buf = BytesBuilder();
    buf.add(_cmdInit);
    if (abrirGaveta) buf.add(_cmdGaveta);

    buf.add(_cmdCentro);
    buf.add(_cmdNegritaOn);
    buf.add(_cmdDobleAltoOn);
    _linea(buf, empresa.toUpperCase());
    buf.add(_cmdTamNormal);
    buf.add(_cmdNegritaOff);

    final sucursalMap = venta['sucursal'] is Map ? venta['sucursal'] as Map : null;
    final sucursal = (sucursalMap?['nombre'] ?? venta['sucursal_nombre'] ?? '').toString().trim();
    final sucDir = (sucursalMap?['direccion'] ?? '').toString().trim();
    final sucTel = (sucursalMap?['telefono'] ?? '').toString().trim();
    final sucLocalidad = (sucursalMap?['localidad'] ?? '').toString().trim();
    final sucEmail = (sucursalMap?['email'] ?? '').toString().trim();
    if (sucursal.isNotEmpty) _linea(buf, sucursal);
    if (sucDir.isNotEmpty) _linea(buf, sucDir);
    if (sucLocalidad.isNotEmpty) _linea(buf, sucLocalidad);
    if (sucTel.isNotEmpty) _linea(buf, 'Tel: $sucTel');
    if (sucEmail.isNotEmpty) _linea(buf, sucEmail);

    final numero = (venta['numero_completo'] ?? venta['numero'] ?? venta['numero_ticket'] ?? 'TICKET').toString();
    final ventaId = (venta['id'] ?? numero).toString();
    _linea(buf, 'NOTA DE VENTA #$numero');

    final fecha = _fmtFecha(venta['fecha_emision'] ?? venta['creado_en'] ?? venta['fecha']);
    if (fecha.isNotEmpty) _linea(buf, fecha);

    buf.add(_cmdIzq);
    _separador(buf);

    final cliMap = venta['cliente'] is Map ? venta['cliente'] as Map : null;
    final cliente = (cliMap?['nombre'] ?? venta['cliente_nombre'] ?? (venta['cliente'] is String ? venta['cliente'] : '') ?? '').toString().trim();
    final cliDoc = (cliMap?['numero_documento'] ?? '').toString().trim();
    if (cliente.isNotEmpty) {
      _linea(buf, 'Cliente: $cliente');
      if (cliDoc.isNotEmpty) _linea(buf, 'DNI/Doc: $cliDoc');
      _separador(buf);
    }

    final rawItems = (venta['lineas'] as List?) ?? (venta['items'] as List?);
    final items = rawItems?.whereType<Map>().toList() ?? const <Map>[];
    var totalArt = 0.0;
    for (final it in items) {
      final nombre = (it['descripcion'] ?? it['producto_nombre'] ?? it['nombre'] ?? 'Producto').toString();
      final cant = _num(it['cantidad'] ?? 1);
      totalArt += cant;
      final cantTxt = cant % 1 == 0 ? cant.toInt().toString() : cant.toStringAsFixed(2);
      final sub = _num(it['total'] ?? it['subtotal'] ?? (_num(it['precio_unitario']) * cant));
      final pu = _num(it['precio_unitario']) > 0 ? _num(it['precio_unitario']) : (cant > 0 ? sub / cant : 0);
      _linea(buf, nombre);
      _fila(buf, '  $cantTxt x S/ ${pu.toStringAsFixed(2)}', 'S/ ${sub.toStringAsFixed(2)}');
    }

    _separador(buf);
    final artTxt = totalArt % 1 == 0 ? totalArt.toInt().toString() : totalArt.toStringAsFixed(2);
    _fila(buf, 'Articulos:', artTxt);

    final descDirecto = _num(venta['descuento_total'] ?? venta['descuento']);
    final descuento = descDirecto > 0
        ? descDirecto
        : _num(venta['descuento_items']) + _num(venta['descuento_global']);
    if (descuento > 0) {
      _fila(buf, 'Descuento:', '-S/ ${descuento.toStringAsFixed(2)}');
    }

    final total = _num(venta['total']);
    buf.add(_cmdNegritaOn);
    _fila(buf, 'TOTAL:', 'S/ ${total.toStringAsFixed(2)}');
    buf.add(_cmdNegritaOff);

    final pagos = (venta['pagos'] as List?)?.whereType<Map>().toList() ?? const <Map>[];
    if (pagos.isNotEmpty) {
      _separador(buf);
      for (final p in pagos) {
        final metodo = (p['metodo'] ?? p['metodo_nombre'] ?? p['nombre'] ?? 'Pago').toString();
        final monto = _num(p['monto']);
        _fila(buf, metodo, 'S/ ${monto.toStringAsFixed(2)}');
        if ('${p['tipo'] ?? ''}'.toUpperCase() == 'EFECTIVO' && _num(p['monto_recibido']) > 0) {
          _fila(buf, '  Pago con:', 'S/ ${_num(p['monto_recibido']).toStringAsFixed(2)}');
        }
      }
      final vuelto = _num(venta['vuelto']);
      if (vuelto > 0) {
        _fila(buf, 'Vuelto:', 'S/ ${vuelto.toStringAsFixed(2)}');
      }
    }
    final saldo = _num(venta['saldo_pendiente']);
    if (saldo > 0) {
      if (pagos.isEmpty) {
        _separador(buf);
        _fila(buf, 'Pago:', 'A CREDITO');
      }
      _fila(buf, 'Saldo pendiente:', 'S/ ${saldo.toStringAsFixed(2)}');
    }

    _separador(buf);
    buf.add(_cmdCentro);
    _linea(buf, notaPie?.trim().isNotEmpty == true ? notaPie!.trim() : 'Gracias por su compra');
    _qr(buf, 'CULTURAFIT:$ventaId:$numero');
    _linea(buf, 'N° $numero');
    _linea(buf, '');
    _linea(buf, '');

    if (cortarPapel) buf.add(_cmdCorteParcial);
    return buf.toBytes();
  }

  /// Imprime un QR nativo ESC/POS (GS ( k, modelo 2, tamaño 5, nivel M).
  void _qr(BytesBuilder buf, String contenido) {
    final datos = contenido.codeUnits.where((c) => c >= 32 && c <= 126).toList();
    if (datos.isEmpty) return;
    final len = datos.length + 3;
    final pL = len & 0xFF;
    final pH = (len >> 8) & 0xFF;
    // Seleccionar modelo 2
    buf.add([0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]);
    // Tamaño de módulo (5)
    buf.add([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 0x05]);
    // Nivel de corrección M (49)
    buf.add([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]);
    // Almacenar datos
    buf.add([0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]);
    buf.add(datos);
    // Imprimir QR
    buf.add([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]);
    buf.addByte(0x0A);
  }

  Uint8List construirPrueba({String empresa = 'Cultura Fit', String nombreImpresora = 'Impresora'}) {
    final buf = BytesBuilder();
    buf.add(_cmdInit);
    buf.add(_cmdCentro);
    buf.add(_cmdNegritaOn);
    _linea(buf, empresa.toUpperCase());
    buf.add(_cmdNegritaOff);
    _linea(buf, 'PRUEBA DE IMPRESION ESC/POS');
    buf.add(_cmdIzq);
    _separador(buf);
    _fila(buf, 'Impresora:', nombreImpresora);
    _fila(buf, 'Ancho:', '$anchoMm mm ($columnas cols)');
    _fila(buf, 'Moneda:', 'S/ PEN');
    _separador(buf);
    buf.add(_cmdCentro);
    _linea(buf, 'Caracteres OK: aeiou nN');
    _linea(buf, '');
    _linea(buf, '');
    _linea(buf, '');
    buf.add(_cmdCorteParcial);
    return buf.toBytes();
  }

  void _separador(BytesBuilder buf) => _linea(buf, '-' * columnas);

  void _fila(BytesBuilder buf, String izq, String der) {
    final l = normalizarTexto(izq);
    final r = normalizarTexto(der);
    final espacios = columnas - l.length - r.length;
    if (espacios >= 1) {
      _lineaRaw(buf, '$l${' ' * espacios}$r');
    } else {
      final maxIzq = (columnas - r.length - 1).clamp(4, columnas);
      final recorte = l.length > maxIzq ? l.substring(0, maxIzq) : l;
      final gap = (columnas - recorte.length - r.length).clamp(1, columnas);
      _lineaRaw(buf, '$recorte${' ' * gap}$r');
    }
  }

  void _linea(BytesBuilder buf, String texto) {
    final limpio = normalizarTexto(texto);
    if (limpio.isEmpty) {
      buf.addByte(0x0A);
      return;
    }
    for (var i = 0; i < limpio.length; i += columnas) {
      final fin = (i + columnas) < limpio.length ? (i + columnas) : limpio.length;
      _lineaRaw(buf, limpio.substring(i, fin));
    }
  }

  void _lineaRaw(BytesBuilder buf, String ascii) {
    buf.add(ascii.codeUnits.map((c) => (c >= 32 && c <= 126) ? c : 63).toList());
    buf.addByte(0x0A);
  }

  static String normalizarTexto(String entrada) {
    const mapa = <String, String>{
      'á': 'a',
      'à': 'a',
      'ä': 'a',
      'â': 'a',
      'Á': 'A',
      'À': 'A',
      'Ä': 'A',
      'Â': 'A',
      'é': 'e',
      'è': 'e',
      'ë': 'e',
      'ê': 'e',
      'É': 'E',
      'È': 'E',
      'Ë': 'E',
      'Ê': 'E',
      'í': 'i',
      'ì': 'i',
      'ï': 'i',
      'î': 'i',
      'Í': 'I',
      'Ì': 'I',
      'Ï': 'I',
      'Î': 'I',
      'ó': 'o',
      'ò': 'o',
      'ö': 'o',
      'ô': 'o',
      'Ó': 'O',
      'Ò': 'O',
      'Ö': 'O',
      'Ô': 'O',
      'ú': 'u',
      'ù': 'u',
      'ü': 'u',
      'û': 'u',
      'Ú': 'U',
      'Ù': 'U',
      'Ü': 'U',
      'Û': 'U',
      'ñ': 'n',
      'Ñ': 'N',
      '°': 'o',
      'º': 'o',
      'ª': 'a',
      '–': '-',
      '—': '-',
      '·': '-',
      '•': '-',
      '¡': '!',
      '¿': '?',
    };
    final sb = StringBuffer();
    for (final rune in entrada.runes) {
      final ch = String.fromCharCode(rune);
      final rep = mapa[ch] ?? ch;
      for (final c in rep.codeUnits) {
        sb.writeCharCode((c >= 32 && c <= 126) ? c : 63);
      }
    }
    return sb.toString();
  }

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;

  static String _fmtFecha(dynamic raw) {
    final s = raw?.toString() ?? '';
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s)?.enLima;
    if (dt == null) return s.length > 19 ? s.substring(0, 19) : s;
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${p2(dt.day)}/${p2(dt.month)}/${dt.year} ${p2(dt.hour)}:${p2(dt.minute)}';
  }
}
