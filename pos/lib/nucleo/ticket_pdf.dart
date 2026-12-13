import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../datos/api.dart';

import 'dinero.dart';
import 'escpos.dart';
import 'escpos_transporte.dart';
import 'fechas.dart';

final _fmtFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');

String _moneda(Object? valor) {
  final c = Dinero.leer(valor);
  return c != null ? Dinero.mostrar(c) : 'S/ 0.00';
}

Future<void> imprimirTicketPdf(Map<String, dynamic> venta, {String empresa = 'Cultura Fit', String? notaPie, int anchoMm = 80}) async {
  final numero = '${venta['numero_completo'] ?? ''}';
  await Printing.layoutPdf(
    name: 'Ticket_${numero}_${anchoMm}mm',
    onLayout: (_) => ticketPdfBytes(venta, empresa: empresa, notaPie: notaPie, anchoMm: anchoMm),
  );
}

/// El ticket en PDF (rollo de 58 u 80 mm), para imprimir o enviar por WhatsApp.
Future<Uint8List> ticketPdfBytes(Map<String, dynamic> venta, {String empresa = 'Cultura Fit', String? notaPie, int anchoMm = 80}) async {
  final doc = pw.Document();
  final formato = anchoMm <= 58 ? PdfPageFormat.roll57 : PdfPageFormat.roll80;
  final numero = '${venta['numero_completo'] ?? ''}';
  final fechaRaw = DateTime.tryParse('${venta['fecha_emision'] ?? ''}');
  final fechaTxt = fechaRaw != null ? _fmtFechaHora.format(fechaRaw.enLima) : _fmtFechaHora.format(ahoraLima());
  final sucursalMap = venta['sucursal'] is Map ? venta['sucursal'] as Map : null;
  final sucursal = sucursalMap?['nombre']?.toString().trim() ?? '';
  final sucDir = sucursalMap?['direccion']?.toString().trim() ?? '';
  final sucTel = sucursalMap?['telefono']?.toString().trim() ?? '';
  final sucLocalidad = sucursalMap?['localidad']?.toString().trim() ?? '';
  final sucEmail = sucursalMap?['email']?.toString().trim() ?? '';
  final usuario = (venta['usuario'] as Map?)?['nombre']?.toString() ?? '';
  final clienteMap = venta['cliente'] is Map ? venta['cliente'] as Map : null;
  final cliente = clienteMap?['nombre']?.toString() ?? 'Público general';
  final clienteDoc = clienteMap?['numero_documento']?.toString().trim() ?? '';
  final lineas = (venta['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final pagos = (venta['pagos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final totalArticulos = lineas.fold<double>(0, (s, l) => s + (double.tryParse('${l['cantidad'] ?? 0}') ?? 0));
  final artTxt = totalArticulos % 1 == 0 ? totalArticulos.toInt().toString() : totalArticulos.toStringAsFixed(2);
  final descItems = Dinero.leer(venta['descuento_items']) ?? 0;
  final descGlobal = Dinero.leer(venta['descuento_global']) ?? 0;
  final descTotal = descItems + descGlobal;

  doc.addPage(
    pw.Page(
      pageFormat: formato,
      margin: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      // Todo en negrita y un punto más grande: las térmicas imprimen más legible
      theme: pw.ThemeData.withFont(base: pw.Font.helveticaBold(), bold: pw.Font.helveticaBold()),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(
            child: pw.Text(empresa.toUpperCase(), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ),
          if (sucursal.isNotEmpty)
            pw.Center(
              child: pw.Text(sucursal.toUpperCase(), style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
            ),
          if (sucDir.isNotEmpty)
            pw.Center(
              child: pw.Text(sucDir, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8.5)),
            ),
          if (sucLocalidad.isNotEmpty)
            pw.Center(
              child: pw.Text(sucLocalidad, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8.5)),
            ),
          if (sucTel.isNotEmpty) pw.Center(child: pw.Text('Tel: $sucTel', style: const pw.TextStyle(fontSize: 8.5))),
          if (sucEmail.isNotEmpty) pw.Center(child: pw.Text(sucEmail, style: const pw.TextStyle(fontSize: 8.5))),
          pw.SizedBox(height: 2),
          pw.Center(
            child: pw.Text('NOTA DE VENTA · $numero', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 4),
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          pw.Text('Fecha: $fechaTxt', style: const pw.TextStyle(fontSize: 9)),
          if (sucursal.isNotEmpty) pw.Text('Sucursal: $sucursal', style: const pw.TextStyle(fontSize: 9)),
          if (usuario.isNotEmpty) pw.Text('Cajero: $usuario', style: const pw.TextStyle(fontSize: 9)),
          pw.Text('Cliente: $cliente', style: const pw.TextStyle(fontSize: 9)),
          if (clienteDoc.isNotEmpty) pw.Text('DNI/Doc: $clienteDoc', style: const pw.TextStyle(fontSize: 9)),
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          for (final l in lineas) ...[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('${l['descripcion']}', style: const pw.TextStyle(fontSize: 9)),
                      pw.Text('${l['cantidad']} x ${_moneda(l['precio_unitario'])}', style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.Text(_moneda(l['total']), style: const pw.TextStyle(fontSize: 9)),
              ],
            ),
            pw.SizedBox(height: 2),
          ],
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('ARTICULOS:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              pw.Text(artTxt, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          if (descTotal > 0) ...[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Subtotal', style: const pw.TextStyle(fontSize: 9)),
                pw.Text(_moneda(venta['subtotal']), style: const pw.TextStyle(fontSize: 9)),
              ],
            ),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Descuento', style: const pw.TextStyle(fontSize: 9)),
                pw.Text('- ${_moneda(Dinero.api(descTotal))}', style: const pw.TextStyle(fontSize: 9)),
              ],
            ),
          ],
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('TOTAL', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
              pw.Text(_moneda(venta['total']), style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.SizedBox(height: 3),
          for (final p in pagos) ...[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('${p['metodo'] ?? p['nombre'] ?? ''}', style: const pw.TextStyle(fontSize: 9)),
                pw.Text(_moneda(p['monto']), style: const pw.TextStyle(fontSize: 9)),
              ],
            ),
            if ('${p['tipo'] ?? ''}'.toUpperCase() == 'EFECTIVO' && (Dinero.leer(p['monto_recibido']) ?? 0) > 0)
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Pagó con', style: const pw.TextStyle(fontSize: 8.5)),
                  pw.Text(_moneda(p['monto_recibido']), style: const pw.TextStyle(fontSize: 8.5)),
                ],
              ),
          ],
          if ((Dinero.leer(venta['vuelto']) ?? 0) > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Vuelto', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                pw.Text(_moneda(venta['vuelto']), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          if ((Dinero.leer(venta['saldo_pendiente']) ?? 0) > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Saldo pendiente', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                pw.Text(_moneda(venta['saldo_pendiente']), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.6),
          pw.Center(
            child: pw.Text(
              (notaPie != null && notaPie.trim().isNotEmpty) ? notaPie : '¡Gracias por tu compra!',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.SizedBox(height: 2),
          pw.Center(child: pw.Text('N° $numero', style: const pw.TextStyle(fontSize: 8.5))),
        ],
      ),
    ),
  );

  return doc.save();
}

Future<bool> abrirWhatsAppTicket(Map<String, dynamic> venta, {required String empresa, String? telefono, String? enlaceTicket}) async {
  final numero = '${venta['numero_completo'] ?? ''}';
  final fechaRaw = DateTime.tryParse('${venta['fecha_emision'] ?? ''}');
  final fechaTxt = fechaRaw != null ? _fmtFechaHora.format(fechaRaw.enLima) : '';
  final sucursal = (venta['sucursal'] as Map?)?['nombre']?.toString() ?? '';
  final clienteMap = venta['cliente'] is Map ? venta['cliente'] as Map : null;
  final clienteNombre = clienteMap?['nombre']?.toString() ?? '';
  final clienteTel = clienteMap?['telefono']?.toString();
  final lineas = (venta['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final pagos = (venta['pagos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final pagosTxt = pagos.isEmpty ? 'Crédito' : pagos.map((p) => '${p['metodo'] ?? p['nombre'] ?? ''}').where((s) => s.isNotEmpty).join(', ');
  final descTotal = (Dinero.leer(venta['descuento_items']) ?? 0) + (Dinero.leer(venta['descuento_global']) ?? 0);

  final partes = <String>[
    clienteNombre.isNotEmpty ? 'Hola $clienteNombre, gracias por tu compra en $empresa.' : 'Gracias por tu compra en $empresa.',
    '',
    '*Nota de venta N° $numero*',
    if (fechaTxt.isNotEmpty) 'Fecha: $fechaTxt',
    if (sucursal.isNotEmpty) 'Tienda: $sucursal',
    '',
    for (final l in lineas) '- ${l['cantidad']} x ${l['descripcion']}: ${_moneda(l['total'])}',
    '',
    if (descTotal > 0) 'Descuento: - ${_moneda(Dinero.api(descTotal))}',
    '*Total: ${_moneda(venta['total'])}*',
    'Forma de pago: $pagosTxt',
    if ((Dinero.leer(venta['vuelto']) ?? 0) > 0) 'Vuelto: ${_moneda(venta['vuelto'])}',
    if ((Dinero.leer(venta['saldo_pendiente']) ?? 0) > 0) '*Saldo pendiente:* ${_moneda(venta['saldo_pendiente'])}',
    if (enlaceTicket != null) ...['', 'Tu ticket en PDF: $enlaceTicket'],
  ];
  final destino = telefonoWhatsApp(telefono ?? clienteTel) ?? '';
  final texto = Uri.encodeComponent(partes.join('\n'));
  final uri = Uri.parse(destino.isNotEmpty ? 'https://wa.me/$destino?text=$texto' : 'https://wa.me/?text=$texto');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Celular peruano en formato internacional (51 + 9 dígitos) o null si no es válido.
String? telefonoWhatsApp(String? telefono) {
  final t = (telefono ?? '').replaceAll(RegExp(r'[^\d]'), '');
  if (t.length == 9 && t.startsWith('9')) return '51$t';
  if (t.length == 11 && t.startsWith('519')) return t;
  return null;
}

/// Enlace público del ticket (/t/{token}) en el panel web: el cliente lo abre sin cuenta.
Future<String?> enlacePublicoTicket(Api api, String? ventaId) async {
  if (ventaId == null || ventaId.isEmpty) return null;
  try {
    final r = await api.get('/ventas/$ventaId/enlace-publico');
    final token = '${r['token'] ?? ''}';
    if (token.isEmpty) return null;
    final base = Uri.parse(api.servidor);
    // En producción la API va en /servidor/api/v1 del mismo dominio que el panel;
    // en desarrollo el panel corre en el puerto 3000.
    final panel = base.path.contains('/servidor/') ? base.origin : base.replace(port: 3000, path: '').origin;
    return '$panel/t/$token';
  } catch (_) {
    return null;
  }
}

const _canalCompartir = MethodChannel('culturafit/compartir');

/// Envía el ticket al WhatsApp del cliente. En Android abre directo su chat con
/// el PDF adjunto (solo falta tocar Enviar); si no se puede, abre el chat con el
/// resumen y el enlace para descargar el PDF.
Future<void> enviarTicketWhatsApp(
  Api api,
  Map<String, dynamic> venta, {
  required String empresa,
  String? telefono,
  String? notaPie,
  int anchoMm = 80,
}) async {
  final cliente = venta['cliente'] is Map ? venta['cliente'] as Map : null;
  final destino = telefonoWhatsApp(telefono ?? cliente?['telefono']?.toString());
  final enlace = await enlacePublicoTicket(api, venta['id']?.toString());
  final lineas = (venta['lineas'] as List<dynamic>? ?? const []);
  if (!kIsWeb && Platform.isAndroid && destino != null && lineas.isNotEmpty) {
    try {
      final numero = '${venta['numero_completo'] ?? 'ticket'}'.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final dir = Directory('${(await getTemporaryDirectory()).path}/tickets');
      await dir.create(recursive: true);
      final archivo = File('${dir.path}/Ticket_$numero.pdf');
      await archivo.writeAsBytes(await ticketPdfBytes(venta, empresa: empresa, notaPie: notaPie, anchoMm: anchoMm));
      final nombre = cliente?['nombre']?.toString().trim() ?? '';
      final texto = [
        nombre.isNotEmpty ? 'Hola $nombre, gracias por tu compra en $empresa.' : 'Gracias por tu compra en $empresa.',
        'Te enviamos tu ticket N° ${venta['numero_completo'] ?? ''} por ${_moneda(venta['total'])}.',
      ].join('\n');
      final ok = await _canalCompartir.invokeMethod<bool>('whatsappPdf', {'ruta': archivo.path, 'telefono': destino, 'texto': texto});
      if (ok == true) return;
    } catch (_) {
      // Sin WhatsApp instalado u otro fallo: se usa el enlace
    }
  }
  await abrirWhatsAppTicket(venta, empresa: empresa, telefono: telefono, enlaceTicket: enlace);
}

Future<String> imprimirTicketSegunImpresora(
  Map<String, dynamic> venta, {
  Map<String, dynamic>? impresora,
  String empresa = 'Cultura Fit',
  String? notaPie,
  int? anchoMm,
}) async {
  final tipo = '${impresora?['tipo_conexion'] ?? 'SISTEMA'}'.toUpperCase();
  final direccion = '${impresora?['direccion'] ?? ''}'.trim();
  final ancho = anchoMm ?? (impresora?['ancho_papel_mm'] as int?) ?? 80;
  final opciones = (impresora?['opciones'] as Map?) ?? const {};
  final cortar = opciones['cortar_papel'] != false;
  final gaveta = opciones['abrir_gaveta'] == true;

  if ((tipo == 'RED' || tipo == 'BLUETOOTH' || tipo == 'BLUETOOTH_SERIAL' || tipo == 'BLUETOOTH_BLE') && direccion.isNotEmpty) {
    final gen = GeneradorEscPos(anchoMm: ancho);
    final bytes = gen.construirTicketVenta(venta, empresa: empresa, notaPie: notaPie, cortarPapel: cortar, abrirGaveta: gaveta);
    if (tipo == 'RED') {
      await enviarEscPosTcp(direccion, bytes);
      return 'Ticket enviado por TCP a $direccion';
    }
    try {
      await enviarEscPosBluetooth(direccion, bytes);
      return 'Ticket enviado por Bluetooth a $direccion';
    } on UnsupportedError {
      await imprimirTicketPdf(venta, empresa: empresa, notaPie: notaPie, anchoMm: ancho);
      return 'Bluetooth ESC/POS no disponible en esta plataforma; se abrió vista PDF';
    }
  }

  await imprimirTicketPdf(venta, empresa: empresa, notaPie: notaPie, anchoMm: ancho);
  return 'Vista PDF generada';
}

Future<void> imprimirReporteResumenPdf({
  required String titulo,
  required String periodo,
  required String empresa,
  List<(String, String)> kpis = const [],
  required List<String> columnas,
  required List<List<String>> filas,
}) async {
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '$empresa · $titulo · Página ${ctx.pageNumber} de ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
      build: (_) => [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(empresa.toUpperCase(), style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                pw.Text(titulo, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              ],
            ),
            pw.Text(periodo, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ],
        ),
        pw.SizedBox(height: 10),
        if (kpis.isNotEmpty) ...[
          pw.Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final k in kpis)
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(k.$1, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                      pw.Text(k.$2, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 12),
        ],
        if (columnas.isNotEmpty)
          pw.TableHelper.fromTextArray(
            headers: columnas,
            data: filas,
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.4),
          ),
      ],
    ),
  );
  await Printing.layoutPdf(name: 'Reporte_${titulo.replaceAll(' ', '_')}', onLayout: (_) async => doc.save());
}
