import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dinero.dart';
import 'escpos.dart';
import 'escpos_transporte.dart';

final _fmtFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');

String _moneda(Object? valor) {
  final c = Dinero.leer(valor);
  return c != null ? Dinero.mostrar(c) : 'S/ 0.00';
}

Future<void> imprimirTicketPdf(
  Map<String, dynamic> venta, {
  String empresa = 'Cultura Fit',
  String? notaPie,
  int anchoMm = 80,
}) async {
  final doc = pw.Document();
  final formato = anchoMm <= 58 ? PdfPageFormat.roll57 : PdfPageFormat.roll80;
  final numero = '${venta['numero_completo'] ?? ''}';
  final fechaRaw = DateTime.tryParse('${venta['fecha_emision'] ?? ''}');
  final fechaTxt = fechaRaw != null ? _fmtFechaHora.format(fechaRaw.toLocal()) : _fmtFechaHora.format(DateTime.now());
  final sucursal = (venta['sucursal'] as Map?)?['nombre']?.toString() ?? '';
  final usuario = (venta['usuario'] as Map?)?['nombre']?.toString() ?? '';
  final cliente = (venta['cliente'] as Map?)?['nombre']?.toString() ?? 'Público general';
  final lineas = (venta['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final pagos = (venta['pagos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

  doc.addPage(
    pw.Page(
      pageFormat: formato,
      margin: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(child: pw.Text(empresa.toUpperCase(), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold))),
          pw.Center(child: pw.Text('TICKET DE VENTA · $numero', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(height: 4),
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          pw.Text('Fecha: $fechaTxt', style: const pw.TextStyle(fontSize: 8)),
          if (sucursal.isNotEmpty) pw.Text('Sucursal: $sucursal', style: const pw.TextStyle(fontSize: 8)),
          if (usuario.isNotEmpty) pw.Text('Cajero: $usuario', style: const pw.TextStyle(fontSize: 8)),
          pw.Text('Cliente: $cliente', style: const pw.TextStyle(fontSize: 8)),
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          for (final l in lineas) ...[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Text('${l['cantidad']} x ${l['descripcion']}', style: const pw.TextStyle(fontSize: 8)),
                ),
                pw.SizedBox(width: 6),
                pw.Text(_moneda(l['total']), style: const pw.TextStyle(fontSize: 8)),
              ],
            ),
            pw.SizedBox(height: 2),
          ],
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('TOTAL', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.Text(_moneda(venta['total']), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.SizedBox(height: 3),
          for (final p in pagos)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('${p['metodo'] ?? p['nombre'] ?? ''}', style: const pw.TextStyle(fontSize: 8)),
                pw.Text(_moneda(p['monto']), style: const pw.TextStyle(fontSize: 8)),
              ],
            ),
          if ((Dinero.leer(venta['vuelto']) ?? 0) > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Vuelto', style: const pw.TextStyle(fontSize: 8)),
                pw.Text(_moneda(venta['vuelto']), style: const pw.TextStyle(fontSize: 8)),
              ],
            ),
          if ((Dinero.leer(venta['saldo_pendiente']) ?? 0) > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Saldo pendiente', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                pw.Text(_moneda(venta['saldo_pendiente']), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          pw.Center(
            child: pw.Text(
              (notaPie != null && notaPie.trim().isNotEmpty) ? notaPie : '¡Gracias por tu compra!',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 8),
            ),
          ),
        ],
      ),
    ),
  );

  await Printing.layoutPdf(name: 'Ticket_$numero', onLayout: (_) async => doc.save());
}

Future<bool> abrirWhatsAppTicket(
  Map<String, dynamic> venta, {
  required String empresa,
  String? telefono,
}) async {
  final numero = '${venta['numero_completo'] ?? ''}';
  final lineas = (venta['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final partes = <String>[
    '*$empresa*',
    'Ticket: *$numero*',
    if (venta['cliente'] is Map && (venta['cliente'] as Map)['nombre'] != null)
      'Cliente: ${(venta['cliente'] as Map)['nombre']}',
    '',
    '*Detalle:*',
    for (final l in lineas) '• ${l['cantidad']}x ${l['descripcion']} — ${_moneda(l['total'])}',
    '',
    '*Total:* ${_moneda(venta['total'])}',
    if ((Dinero.leer(venta['saldo_pendiente']) ?? 0) > 0) '*Saldo:* ${_moneda(venta['saldo_pendiente'])}',
    '',
    '¡Gracias por tu compra!',
  ];
  final telLimpio = (telefono ?? '').replaceAll(RegExp(r'[^\d]'), '');
  final destino = telLimpio.length == 9 ? '51$telLimpio' : telLimpio;
  final texto = Uri.encodeComponent(partes.join('\n'));
  final uri = Uri.parse(destino.isNotEmpty ? 'https://wa.me/$destino?text=$texto' : 'https://wa.me/?text=$texto');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<String> imprimirTicketSegunImpresora(
  Map<String, dynamic> venta, {
  Map<String, dynamic>? impresora,
  String empresa = 'Cultura Fit',
  String? notaPie,
  int anchoMm = 80,
}) async {
  final tipo = '${impresora?['tipo_conexion'] ?? 'SISTEMA'}'.toUpperCase();
  final direccion = '${impresora?['direccion'] ?? ''}'.trim();
  final ancho = (impresora?['ancho_papel_mm'] as int?) ?? anchoMm;
  final opciones = (impresora?['opciones'] as Map?) ?? const {};
  final cortar = opciones['cortar_papel'] != false;
  final gaveta = opciones['abrir_gaveta'] == true;

  if ((tipo == 'RED' || tipo == 'BLUETOOTH') && direccion.isNotEmpty) {
    final gen = GeneradorEscPos(anchoMm: ancho);
    final bytes = gen.construirTicketVenta(
      venta,
      empresa: empresa,
      notaPie: notaPie,
      cortarPapel: cortar,
      abrirGaveta: gaveta,
    );
    if (tipo == 'RED') {
      await enviarEscPosTcp(direccion, bytes);
      return 'Ticket enviado por TCP a $direccion';
    }
    await enviarEscPosBluetooth(direccion, bytes);
    return 'Ticket enviado por Bluetooth a $direccion';
  }

  await imprimirTicketPdf(venta, empresa: empresa, notaPie: notaPie, anchoMm: ancho);
  return 'Vista PDF generada';
}

Future<void> imprimirCotizacionPdf(
  Map<String, dynamic> cot, {
  String empresa = 'Cultura Fit',
  List<Map<String, dynamic>> cuentasCobro = const [],
}) async {
  final doc = pw.Document();
  final numero = '${cot['numero_completo'] ?? cot['codigo'] ?? 'COTIZACION'}';
  final fechaRaw = DateTime.tryParse('${cot['fecha_emision'] ?? cot['creado_en'] ?? ''}');
  final fechaTxt = fechaRaw != null ? _fmtFechaHora.format(fechaRaw.toLocal()) : _fmtFechaHora.format(DateTime.now());
  final venceRaw = DateTime.tryParse('${cot['fecha_vencimiento'] ?? ''}');
  final venceTxt = venceRaw != null ? _fmtFechaHora.format(venceRaw.toLocal()) : '';
  final cliente = (cot['cliente'] as Map?)?['nombre']?.toString() ?? '${cot['cliente_nombre'] ?? 'Cliente'}';
  final sucursal = (cot['sucursal'] as Map?)?['nombre']?.toString() ?? '';
  final lineas = (cot['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(empresa.toUpperCase(), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                if (sucursal.isNotEmpty) pw.Text('Sucursal: $sucursal', style: const pw.TextStyle(fontSize: 10)),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('COTIZACIÓN $numero', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                pw.Text('Fecha: $fechaTxt', style: const pw.TextStyle(fontSize: 10)),
                if (venceTxt.isNotEmpty) pw.Text('Vence: $venceTxt', style: const pw.TextStyle(fontSize: 10)),
              ]),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text('Cliente: $cliente', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('Producto', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('Cant.', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('P. Unit.', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('Total', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))),
                ],
              ),
              for (final l in lineas)
                pw.TableRow(children: [
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('${l['descripcion'] ?? ''}', style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('${l['cantidad'] ?? 1}', style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(_moneda(l['precio_unitario']), style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(_moneda(l['total']), style: const pw.TextStyle(fontSize: 9))),
                ]),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              if ((Dinero.leer(cot['descuento_total']) ?? 0) > 0)
                pw.Text('Descuento: -${_moneda(cot['descuento_total'])}', style: const pw.TextStyle(fontSize: 10)),
              pw.Text('TOTAL: ${_moneda(cot['total'])}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
          if (cuentasCobro.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Divider(color: PdfColors.grey400),
            pw.Text('Cuentas para pagos y transferencias', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            for (final cta in cuentasCobro)
              pw.Text(
                '• ${cta['entidad'] ?? ''} · ${cta['titular'] ?? ''}: ${cta['numero_cuenta'] ?? cta['telefono'] ?? ''} ${cta['cci'] != null ? '(CCI: ${cta['cci']})' : ''}',
                style: const pw.TextStyle(fontSize: 9),
              ),
          ],
          if ((cot['observaciones'] ?? '').toString().trim().isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Observaciones: ${cot['observaciones']}', style: const pw.TextStyle(fontSize: 9)),
          ],
        ],
      ),
    ),
  );

  await Printing.layoutPdf(name: 'Cotizacion_$numero', onLayout: (_) async => doc.save());
}

Future<bool> abrirWhatsAppCotizacion(
  Map<String, dynamic> cot, {
  required String empresa,
  String? telefono,
  List<Map<String, dynamic>> cuentasCobro = const [],
}) async {
  final numero = '${cot['numero_completo'] ?? cot['codigo'] ?? 'COT'}';
  final lineas = (cot['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final partes = <String>[
    '*$empresa*',
    'Cotización: *$numero*',
    if (cot['cliente'] is Map && (cot['cliente'] as Map)['nombre'] != null)
      'Cliente: ${(cot['cliente'] as Map)['nombre']}',
    '',
    '*Productos:*',
    for (final l in lineas) '• ${l['cantidad']}x ${l['descripcion']} — ${_moneda(l['total'])}',
    '',
    '*Total:* ${_moneda(cot['total'])}',
    if (cuentasCobro.isNotEmpty) ...[
      '',
      '*Cuentas de cobro:*',
      for (final c in cuentasCobro)
        '• ${c['entidad']}: ${c['numero_cuenta'] ?? c['telefono'] ?? ''} (${c['titular'] ?? ''})',
    ],
  ];
  final telLimpio = (telefono ?? '').replaceAll(RegExp(r'[^\d]'), '');
  final destino = telLimpio.length == 9 ? '51$telLimpio' : telLimpio;
  final texto = Uri.encodeComponent(partes.join('\n'));
  final uri = Uri.parse(destino.isNotEmpty ? 'https://wa.me/$destino?text=$texto' : 'https://wa.me/?text=$texto');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
