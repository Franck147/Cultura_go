import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import 'caja.dart';
import 'componentes.dart';
import 'tema.dart';

final _fmtFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');
final _fmtApi = DateFormat('yyyy-MM-dd');

class PantallaVentas extends ConsumerStatefulWidget {
  const PantallaVentas({super.key, required this.irAVender});
  final VoidCallback irAVender;

  @override
  ConsumerState<PantallaVentas> createState() => _PantallaVentasState();
}

class _PantallaVentasState extends ConsumerState<PantallaVentas> {
  final _buscar = TextEditingController();
  DateTime _desde = DateTime.now().subtract(const Duration(days: 6));
  DateTime _hasta = DateTime.now();
  String _estado = '';
  String _q = '';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _ventas = const [];
  Map<String, dynamic>? _resumen;
  String? _sucursalCargada;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    _sucursalCargada = ref.read(sesionActivaProvider).sucursalId;
    setState(() {
      _cargando = true;
      _offline = false;
    });
    final api = ref.read(apiProvider);
    final dStr = _fmtApi.format(_desde);
    final hStr = _fmtApi.format(_hasta);
    try {
      final res = await Future.wait([
        api.get('/ventas/resumen', query: {'desde': dStr, 'hasta': hStr}),
        api.get('/ventas', query: {
          'desde': dStr,
          'hasta': hStr,
          if (_estado.isNotEmpty) 'estado': _estado,
          if (_q.isNotEmpty) 'q': _q,
          'limit': 40,
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _resumen = res[0];
        _ventas = (res[1]['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _cargando = false;
      });
    } on ErrorApi catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = e.sinConexion;
        _cargando = false;
      });
      if (!e.sinConexion) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('ventas.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso al historial de ventas'));
    }

    final p = context.paleta;
    final locales = ref.watch(ventasTurnoProvider).value ?? const [];
    final pendientes = locales.where((v) => v.estado == 'PENDIENTE').toList();
    final ancho = MediaQuery.sizeOf(context).width;
    final cols = ancho >= 1024 ? 4 : ancho >= 640 ? 2 : 1;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Ventas',
              descripcion: 'Historial de tickets, abonos al crédito, devoluciones y anulaciones',
              acciones: [
                if (s.puede('ventas.crear'))
                  FilledButton.icon(
                    onPressed: widget.irAVender,
                    icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                    label: const Text('Nueva venta'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (pendientes.isNotEmpty) ...[
              BannerAviso(
                texto: 'Hay ${pendientes.length} venta(s) offline pendientes de sincronizar en este turno.',
                tono: TonoInsignia.azul,
                icono: Icons.cloud_upload_outlined,
              ),
              const SizedBox(height: 12),
            ],
            if (_offline) ...[
              const BannerAviso(texto: 'Sin conexión para consultar historial remoto.', tono: TonoInsignia.ambar),
              const SizedBox(height: 12),
            ],
            if (_resumen != null) ...[
              LayoutBuilder(builder: (_, box) {
                final w = cols == 1 ? box.maxWidth : (box.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Ventas', valor: '${_resumen!['cantidad_ventas'] ?? 0}')),
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Ingresos', valor: Dinero.mostrar(Dinero.leer(_resumen!['ingresos']) ?? 0))),
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Ticket promedio', valor: Dinero.mostrar(Dinero.leer(_resumen!['ticket_promedio']) ?? 0))),
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Ventas netas', valor: Dinero.mostrar(Dinero.leer(_resumen!['ventas_netas']) ?? 0))),
                  ],
                );
              }),
              const SizedBox(height: 16),
            ],
            TarjetaCultura(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final r = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2024),
                            lastDate: DateTime.now().add(const Duration(days: 1)),
                            initialDateRange: DateTimeRange(start: _desde, end: _hasta),
                          );
                          if (r != null) {
                            setState(() {
                              _desde = r.start;
                              _hasta = r.end;
                            });
                            _cargar();
                          }
                        },
                        icon: const Icon(Icons.date_range, size: 17),
                        label: Text('${_fmtApi.format(_desde)} → ${_fmtApi.format(_hasta)}'),
                      ),
                      DropdownButton<String>(
                        value: _estado,
                        items: const [
                          DropdownMenuItem(value: '', child: Text('Todos')),
                          DropdownMenuItem(value: 'COMPLETADA', child: Text('Completadas')),
                          DropdownMenuItem(value: 'ANULADA', child: Text('Anuladas')),
                        ],
                        onChanged: (v) {
                          setState(() => _estado = v ?? '');
                          _cargar();
                        },
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 200, maxWidth: 300),
                        child: TextField(
                          controller: _buscar,
                          onSubmitted: (v) {
                            _q = v.trim();
                            _cargar();
                          },
                          decoration: InputDecoration(
                            hintText: 'Ticket o cliente…',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.arrow_forward),
                              onPressed: () {
                                _q = _buscar.text.trim();
                                _cargar();
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_cargando)
                    const EsqueletoLista()
                  else if (_ventas.isEmpty)
                    const EstadoVacio(texto: 'Sin ventas en ese rango')
                  else
                    for (final v in _ventas) ...[
                      Builder(builder: (_) {
                        final fec = DateTime.tryParse('${v['fecha_emision'] ?? ''}');
                        final est = '${v['estado'] ?? ''}';
                        final estPago = '${v['estado_pago'] ?? ''}';
                        final saldo = Dinero.leer(v['saldo_pendiente']) ?? 0;
                        final esParcial = saldo > 0 || estPago == 'PARCIAL';
                        final esCredito = estPago == 'CREDITO';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () async {
                            final cambio = await showDialog<bool>(
                              context: context,
                              builder: (_) => _DetalleVentaDialog(ventaId: '${v['id']}'),
                            );
                            if (cambio == true) _cargar();
                          },
                          title: Row(children: [
                            Text('${v['numero_completo']}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                            const SizedBox(width: 8),
                            InsigniaCultura(
                              texto: est == 'ANULADA'
                                  ? 'Anulada'
                                  : esCredito
                                      ? 'Crédito'
                                      : esParcial
                                          ? 'Parcial'
                                          : 'Pagada',
                              tono: est == 'ANULADA'
                                  ? TonoInsignia.rojo
                                  : (esCredito || esParcial)
                                      ? TonoInsignia.ambar
                                      : TonoInsignia.verde,
                            ),
                          ]),
                          subtitle: Text([
                            if (fec != null) _fmtFechaHora.format(fec.toLocal()),
                            '${v['cliente_nombre'] ?? 'Público general'}',
                            '${v['cantidad_items'] ?? 0} ítem(s)',
                          ].join(' · ')),
                          trailing: Text(
                            Dinero.mostrar(Dinero.leer(v['total']) ?? 0),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                        );
                      }),
                      Divider(height: 1, color: p.borde),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetalleVentaDialog extends ConsumerStatefulWidget {
  const _DetalleVentaDialog({required this.ventaId});
  final String ventaId;

  @override
  ConsumerState<_DetalleVentaDialog> createState() => _DetalleVentaDialogState();
}

class _DetalleVentaDialogState extends ConsumerState<_DetalleVentaDialog> {
  Map<String, dynamic>? _venta;
  bool _cargando = true;
  bool _huboCambio = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final v = await ref.read(apiProvider).get('/ventas/${widget.ventaId}');
      if (mounted) setState(() { _venta = v; _cargando = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        avisarError(context, e);
      }
    }
  }

  Future<void> _abonar(Map<String, dynamic> v) async {
    final metodos = await ref.read(metodosPagoProvider.future);
    if (!mounted || metodos.isEmpty) return;
    final montoCtrl = TextEditingController(text: '${v['saldo_pendiente'] ?? ''}');
    final refCtrl = TextEditingController();
    var mSel = metodos.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text('Registrar abono · ${v['numero_completo']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: mSel.id,
              decoration: const InputDecoration(labelText: 'Método de pago'),
              items: [for (final m in metodos) DropdownMenuItem(value: m.id, child: Text(m.nombre))],
              onChanged: (id) => setSt(() => mSel = metodos.firstWhere((m) => m.id == id)),
            ),
            const SizedBox(height: 10),
            TextField(controller: montoCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Monto S/')),
            if (!mSel.esEfectivo) ...[
              const SizedBox(height: 10),
              TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Referencia / operación')),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final mon = Dinero.leer(montoCtrl.text);
                  if (mon == null || mon <= 0) return;
                  await ref.read(apiProvider).post('/ventas/${widget.ventaId}/pagos', {
                    'id': const Uuid().v7(),
                    'metodo_pago_id': mSel.id,
                    'monto': Dinero.api(mon),
                    if (mSel.esEfectivo) 'monto_recibido': Dinero.api(mon),
                    if (refCtrl.text.trim().isNotEmpty) 'referencia': refCtrl.text.trim(),
                  });
                  if (c.mounted) Navigator.pop(c, true);
                } catch (e) {
                  if (c.mounted) avisarError(c, e);
                }
              },
              child: const Text('Registrar'),
            ),
          ],
        ),
      ),
    );
    montoCtrl.dispose();
    refCtrl.dispose();
    if (ok == true) {
      _huboCambio = true;
      await _cargar();
    }
  }

  Future<void> _anular() async {
    final motivo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Anular venta'),
        content: TextField(controller: motivo, decoration: const InputDecoration(labelText: 'Motivo de anulación')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (motivo.text.trim().length < 3) return;
              try {
                await ref.read(apiProvider).post('/ventas/${widget.ventaId}/anular', {'motivo': motivo.text.trim(), 'reembolsar': true});
                if (c.mounted) Navigator.pop(c, true);
              } catch (e) {
                if (c.mounted) avisarError(c, e);
              }
            },
            child: const Text('Confirmar anulación'),
          ),
        ],
      ),
    );
    motivo.dispose();
    if (ok == true) {
      _huboCambio = true;
      await _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final sesion = ref.watch(sesionActivaProvider);
    final v = _venta;
    final saldo = Dinero.leer(v?['saldo_pendiente']) ?? 0;

    return AlertDialog(
      title: Text('${v?['numero_completo'] ?? 'Venta'}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 520),
        child: _cargando || v == null
            ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (sesion.puede('ventas.reimprimir'))
                        OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              final imp = await ref.read(baseLocalProvider).impresoraPredeterminada();
                              final msg = await imprimirTicketSegunImpresora(v, impresora: imp, empresa: sesion.empresa);
                              if (context.mounted) avisar(context, msg);
                            } catch (e) {
                              if (context.mounted) avisarError(context, e);
                            }
                          },
                          icon: const Icon(Icons.print_outlined, size: 17),
                          label: const Text('Imprimir'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => abrirWhatsAppTicket(v, empresa: sesion.empresa),
                        icon: Icon(Icons.chat_outlined, size: 17, color: p.verdeTexto),
                        label: const Text('WhatsApp'),
                      ),
                      if (v['estado'] == 'COMPLETADA' && saldo > 0 && sesion.puede('ventas.credito'))
                        FilledButton.icon(
                          onPressed: () => _abonar(v),
                          icon: const Icon(Icons.payments_outlined, size: 17),
                          label: const Text('Abonar'),
                        ),
                      if (v['estado'] == 'COMPLETADA' && sesion.puede('caja.egreso'))
                        OutlinedButton.icon(
                          onPressed: () => abrirDialogoDescuentoGastos(context, Map<String, dynamic>.from(v)),
                          icon: const Icon(Icons.percent, size: 17),
                          label: const Text('Descuento en gastos'),
                        ),
                      if (v['estado'] == 'COMPLETADA' && sesion.puede('ventas.anular'))
                        OutlinedButton(onPressed: _anular, child: Text('Anular', style: TextStyle(color: p.rojoTexto))),
                    ]),
                    const SizedBox(height: 14),
                    Text('Cliente: ${(v['cliente'] as Map?)?['nombre'] ?? 'Público general'}'),
                    Text('Cajero: ${(v['usuario'] as Map?)?['nombre'] ?? ''} · Estado: ${v['estado']}'),
                    const Divider(),
                    for (final l in (v['lineas'] as List<dynamic>? ?? const []))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${(l as Map)['descripcion']}'),
                        subtitle: Text('${l['cantidad']} × ${Dinero.mostrar(Dinero.leer(l['precio_unitario']) ?? 0)}'),
                        trailing: Text(Dinero.mostrar(Dinero.leer(l['total']) ?? 0), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                    const Divider(),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('Total', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(Dinero.mostrar(Dinero.leer(v['total']) ?? 0), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                    ]),
                    if (saldo > 0) ...[
                      const SizedBox(height: 4),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text('Saldo pendiente', style: TextStyle(color: p.ambarTexto, fontWeight: FontWeight.w600)),
                        Text(Dinero.mostrar(saldo), style: TextStyle(color: p.ambarTexto, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                      ]),
                    ],
                  ],
                ),
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context, _huboCambio), child: const Text('Cerrar'))],
    );
  }
}
