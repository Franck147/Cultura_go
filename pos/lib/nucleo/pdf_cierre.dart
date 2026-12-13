import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../datos/api.dart';
import 'dinero.dart';
import 'fechas.dart';

final _fFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');
final _fHora = DateFormat('HH:mm', 'es_PE');
const _verde = PdfColor.fromInt(0xFF0F7B56);
const _gris = PdfColor.fromInt(0xFF6E6E6E);
const _rojo = PdfColor.fromInt(0xFFB91C1C);

double _n(Object? v) => (Dinero.leer(v) ?? 0) / 100;
String _s(num v) => Dinero.mostrar((v * 100).round());
String _fh(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '-' : _fFechaHora.format(d.enLima);
}

String _h(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '-' : _fHora.format(d.enLima);
}

Future<List<Map<String, dynamic>>> _todas(Api api, String ruta, Map<String, dynamic> query) async {
  final items = <Map<String, dynamic>>[];
  String? cursor;
  for (var i = 0; i < 50; i++) {
    final r = await api.get(ruta, query: {...query, 'limit': 200, 'cursor': ?cursor});
    items.addAll((r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>());
    cursor = r['next_cursor'] as String?;
    if (cursor == null || cursor.isEmpty) break;
  }
  return items;
}

/// Genera el PDF de todo lo que pasó en una apertura de caja (arqueo, ventas,
/// productos, devoluciones y movimientos) y abre el menú para guardarlo o
/// enviarlo al administrador (WhatsApp, correo, Drive...).
Future<void> compartirPdfCierre(Api api, String turnoId, {required String empresa, required String sucursal}) async {
  final turno = await api.get('/turnos/$turnoId');
  final resumen = await api.get('/turnos/$turnoId/resumen');
  final lista = await _todas(api, '/ventas', {'turno_id': turnoId});
  final movs = (await _todas(api, '/movimientos-caja', {'turno_id': turnoId})).where((m) => m['estado'] == 'REGISTRADO').toList()
    ..sort((a, b) => '${a['fecha']}'.compareTo('${b['fecha']}'));
  final ventas = <Map<String, dynamic>>[];
  for (var i = 0; i < lista.length; i += 8) {
    ventas.addAll(await Future.wait(lista.skip(i).take(8).map((v) => api.get('/ventas/${v['id']}'))));
  }
  ventas.sort((a, b) => '${a['fecha_emision']}'.compareTo('${b['fecha_emision']}'));

  final validas = ventas.where((v) => v['estado'] != 'ANULADA').toList();
  final anuladas = ventas.length - validas.length;
  final vendido = validas.fold<double>(0, (s, v) => s + _n(v['total']));
  final dif = _n(turno['diferencia']);

  // Arqueo por método
  final arqueos = {for (final a in (turno['arqueos'] as List<dynamic>? ?? const [])) '${(a as Map)['metodo_pago_id']}': a};
  final metodos = (resumen['metodos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final filasArq = <List<String>>[];
  final tot = List<double>.filled(7, 0);
  for (final m in metodos) {
    final a = arqueos['${m['metodo_pago_id']}'];
    final vals = [
      _n(m['monto_inicial']), _n(m['cobros']), _n(m['ingresos']), _n(m['egresos']),
      _n(a?['monto_esperado'] ?? m['esperado']), _n(a?['monto_declarado']), _n(a?['diferencia']),
    ];
    for (var i = 0; i < 7; i++) {
      tot[i] += vals[i];
    }
    filasArq.add(['${m['metodo']}', ...vals.map(_s)]);
  }

  // Productos vendidos
  final prods = <String, ({String desc, String um, double cant, double total})>{};
  for (final v in validas) {
    for (final l in (v['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
      final k = '${l['descripcion']}|${l['unidad_medida']}';
      final p = prods[k];
      final cant = (double.tryParse('${l['cantidad']}') ?? 0) - (double.tryParse('${l['cantidad_devuelta'] ?? 0}') ?? 0);
      prods[k] = (
        desc: '${l['descripcion']}',
        um: '${l['unidad_medida']}',
        cant: (p?.cant ?? 0) + cant,
        total: (p?.total ?? 0) + _n(l['total']),
      );
    }
  }
  final listaProd = prods.values.toList()..sort((a, b) => b.total.compareTo(a.total));

  final devs = [
    for (final v in ventas)
      for (final d in (v['devoluciones'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        if (d['estado'] == 'REGISTRADA' && d['tipo'] != 'ANULACION') (v: v, d: d),
  ];

  final cab = pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 7.5);
  const celda = pw.TextStyle(fontSize: 7.5);
  pw.Widget titulo(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12, bottom: 4),
        child: pw.Text(t.toUpperCase(), style: pw.TextStyle(color: _verde, fontWeight: pw.FontWeight.bold, fontSize: 10)),
      );
  pw.Widget tabla(List<String> cols, List<List<String>> filas, {Set<int> derecha = const {}, List<String>? total, Map<int, double>? anchos}) {
    if (filas.isEmpty) return pw.Text('Sin registros', style: pw.TextStyle(fontSize: 8, color: _gris, fontStyle: pw.FontStyle.italic));
    return pw.TableHelper.fromTextArray(
      headers: cols,
      data: [...filas, ?total],
      headerStyle: cab,
      headerDecoration: const pw.BoxDecoration(color: _verde),
      cellStyle: celda,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
      oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF4F6F5)),
      border: null,
      columnWidths: anchos?.map((k, v) => MapEntry(k, pw.FlexColumnWidth(v))),
      cellAlignments: {for (final i in derecha) i: pw.Alignment.centerRight},
      headerAlignments: {for (final i in derecha) i: pw.Alignment.centerRight},
    );
  }

  pw.Widget kpi(String k, String v, {PdfColor color = PdfColors.black}) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 2),
          padding: const pw.EdgeInsets.all(6),
          decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF0F7F4), borderRadius: pw.BorderRadius.all(pw.Radius.circular(4))),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(k, style: const pw.TextStyle(fontSize: 7.5, color: _gris)),
            pw.SizedBox(height: 2),
            pw.Text(v, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: color)),
          ]),
        ),
      );
  pw.Widget dato(String k, String v) => pw.Row(children: [
        pw.SizedBox(width: 78, child: pw.Text('$k:', style: const pw.TextStyle(fontSize: 9, color: _gris))),
        pw.Expanded(child: pw.Text(v, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
      ]);

  final cajero = '${(turno['abierto_por'] as Map?)?['nombre'] ?? ''}';
  final caja = '${(turno['caja'] as Map?)?['nombre'] ?? ''}';
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('$empresa · $caja · Generado ${_fFechaHora.format(DateTime.now().enLima)}', style: const pw.TextStyle(fontSize: 7, color: _gris)),
      pw.Text('Página ${c.pageNumber} de ${c.pagesCount}', style: const pw.TextStyle(fontSize: 7, color: _gris)),
    ]),
    build: (c) => [
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Reporte de cierre de caja', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.Text(empresa, style: const pw.TextStyle(fontSize: 9, color: _gris)),
      ]),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        pw.Expanded(child: pw.Column(children: [
          dato('Sucursal', sucursal),
          dato('Cajero (apertura)', cajero),
          dato('Apertura', _fh(turno['abierto_en'])),
        ])),
        pw.Expanded(child: pw.Column(children: [
          dato('Caja', caja),
          dato('Cerrado por', '${(turno['cerrado_por'] as Map?)?['nombre'] ?? '-'}'),
          dato('Cierre', _fh(turno['cerrado_en'])),
        ])),
      ]),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        kpi('Ventas', '${validas.length}'),
        kpi('Total vendido', _s(vendido)),
        kpi('Ticket promedio', _s(validas.isEmpty ? 0 : vendido / validas.length)),
        kpi('Anuladas', '$anuladas'),
        kpi('Diferencia', '${dif > 0 ? '+' : ''}${_s(dif)}', color: dif < 0 ? _rojo : dif > 0 ? PdfColors.orange800 : PdfColors.black),
      ]),
      titulo('Arqueo por método de pago'),
      tabla(['Método', 'Inicial', 'Cobros', 'Ingresos', 'Egresos', 'Esperado', 'Contado', 'Diferencia'], filasArq,
          derecha: {1, 2, 3, 4, 5, 6, 7}, total: ['Total', ...tot.map(_s)], anchos: {0: 2}),
      titulo('Ventas (${ventas.length})'),
      tabla(
        ['Ticket', 'Hora', 'Cliente', 'Vendió', 'Pago', 'Estado', 'Total'],
        [
          for (final v in ventas)
            [
              '${v['numero_completo']}',
              _h(v['fecha_emision']),
              '${(v['cliente'] as Map?)?['nombre'] ?? 'Cliente varios'}',
              '${(v['usuario'] as Map?)?['nombre'] ?? ''}',
              (v['pagos'] as List<dynamic>? ?? const []).isEmpty
                  ? 'Crédito'
                  : {for (final p in v['pagos'] as List<dynamic>) '${(p as Map)['metodo']}'}.join(', '),
              v['estado'] == 'ANULADA' ? 'Anulada' : _n(v['saldo_pendiente']) > 0 ? 'Debe' : 'Pagada',
              _s(_n(v['total'])),
            ],
        ],
        derecha: {6},
        total: ['Total', '', '', '', '', '', _s(vendido)],
        anchos: {0: 1.4, 1: 0.7, 2: 2, 3: 1.4, 4: 1.6, 5: 0.9, 6: 1.1},
      ),
      titulo('Productos vendidos'),
      tabla(['Producto', 'Unidad', 'Cantidad', 'Importe'],
          [for (final p in listaProd) [p.desc, p.um, NumberFormat('#,##0.###', 'es_PE').format(p.cant), _s(p.total)]],
          derecha: {2, 3}, anchos: {0: 4, 1: 1, 2: 1, 3: 1.3}),
      if (devs.isNotEmpty) ...[
        titulo('Devoluciones'),
        tabla(['Ticket', 'Hora', 'Tipo', 'Motivo', 'Reembolsado'], [
          for (final r in devs)
            ['${r.v['numero_completo']}', _h(r.d['fecha']), '${r.d['tipo']}'.replaceAll('DEVOLUCION_', 'Devolución ').toLowerCase(), '${r.d['motivo']}', _s(_n(r.d['monto_reembolsado']))],
        ], derecha: {4}, anchos: {0: 1.3, 1: 0.7, 2: 1.4, 3: 3, 4: 1.2}),
      ],
      titulo('Ingresos y egresos de caja'),
      tabla(['Hora', 'Tipo', 'Concepto', 'Método', 'Detalle', 'Monto'], [
        for (final m in movs)
          [
            _h(m['fecha']),
            m['tipo'] == 'INGRESO' ? 'Ingreso' : 'Egreso',
            '${(m['concepto'] as Map?)?['nombre'] ?? ''}',
            '${(m['metodo_pago'] as Map?)?['nombre'] ?? ''}',
            [m['descripcion'], if (m['venta_numero'] != null) 'Ticket ${m['venta_numero']}', (m['usuario'] as Map?)?['nombre']]
                .where((x) => x != null && '$x'.isNotEmpty)
                .join(' · '),
            '${m['tipo'] == 'EGRESO' ? '-' : '+'}${_s(_n(m['monto']))}',
          ],
      ], derecha: {5}, anchos: {0: 0.7, 1: 0.9, 2: 1.8, 3: 1.2, 4: 3, 5: 1.2}),
      pw.SizedBox(height: 50),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
        for (final f in ['Cajero', 'Administrador'])
          pw.Container(
            width: 180,
            padding: const pw.EdgeInsets.only(top: 4),
            decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.6))),
            child: pw.Center(child: pw.Text(f, style: const pw.TextStyle(fontSize: 8.5))),
          ),
      ]),
    ],
  ));

  String limpio(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '');
  final cierre = DateTime.tryParse('${turno['cerrado_en'] ?? turno['abierto_en']}')?.enLima ?? DateTime.now();
  await Printing.sharePdf(
    bytes: await doc.save(),
    filename: 'Cierre_${limpio(sucursal)}_${limpio(cajero)}_${DateFormat('yyyy-MM-dd_HHmm').format(cierre)}.pdf',
  );
}
