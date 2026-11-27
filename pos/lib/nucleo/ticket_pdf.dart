import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dinero.dart';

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
