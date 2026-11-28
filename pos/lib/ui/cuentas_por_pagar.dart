import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';

final _fmtFecha = DateFormat('dd/MM/yyyy', 'es_PE');
final _fmtFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');
final _fmtApi = DateFormat('yyyy-MM-dd');

TonoInsignia _tonoCxp(String estado) => switch (estado) {
      'PAGADA' => TonoInsignia.verde,
      'PARCIAL' => TonoInsignia.ambar,
      'PENDIENTE' => TonoInsignia.rojo,
      _ => TonoInsignia.gris,
    };

class PantallaCuentasPorPagar extends ConsumerStatefulWidget {
  const PantallaCuentasPorPagar({super.key});

  @override
  ConsumerState<PantallaCuentasPorPagar> createState() => _PantallaCuentasPorPagarState();
}

class _PantallaCuentasPorPagarState extends ConsumerState<PantallaCuentasPorPagar> {
  final _buscar = TextEditingController();
  String _estado = '';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _items = const [];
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
    try {
      final r = await ref.read(apiProvider).get('/cuentas-por-pagar', query: {
        if (_buscar.text.trim().isNotEmpty) 'q': _buscar.text.trim(),
        if (_estado.isNotEmpty) 'estado': _estado,
        'limit': 50,
      });
      if (!mounted) return;
      setState(() {
        _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _resumen = r['resumen'] as Map<String, dynamic>?;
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

  Future<void> _nuevaCuenta() async {
    List<Map<String, dynamic>> provs = const [];
    try {
      final r = await ref.read(apiProvider).get('/proveedores', query: {'activo': true, 'limit': 100});
      provs = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    } catch (e) {
      if (mounted) avisarError(context, e);
      return;
    }
    if (!mounted) return;
    if (provs.isEmpty) {
      avisar(context, 'Primero registra al menos un proveedor', error: true);
      return;
    }

    var provSel = '${provs.first['id']}';
    final concepto = TextEditingController();
    final doc = TextEditingController();
    final monto = TextEditingController();
    final obs = TextEditingController();
    DateTime emision = DateTime.now();
    DateTime? vence;

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('Nueva cuenta por pagar'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: provSel,
                  decoration: const InputDecoration(labelText: 'Proveedor'),
                  items: [for (final pr in provs) DropdownMenuItem(value: '${pr['id']}', child: Text('${pr['razon_social']}'))],
                  onChanged: (v) => setSt(() => provSel = v ?? provSel),
                ),
                const SizedBox(height: 10),
                TextField(controller: concepto, decoration: const InputDecoration(labelText: 'Concepto')),
                const SizedBox(height: 10),
                TextField(controller: doc, decoration: const InputDecoration(labelText: 'Documento ref. (opcional)')),
                const SizedBox(height: 10),
                TextField(
                  controller: monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Monto total S/'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: c,
                            initialDate: emision,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 30)),
                          );
                          if (d != null) setSt(() => emision = d);
                        },
                        child: Text('Emisión: ${_fmtFecha.format(emision)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: c,
                            initialDate: vence ?? emision.add(const Duration(days: 30)),
                            firstDate: emision,
                            lastDate: DateTime.now().add(const Duration(days: 730)),
                          );
                          if (d != null) setSt(() => vence = d);
                        },
                        child: Text(vence != null ? 'Vence: ${_fmtFecha.format(vence!)}' : 'Vencimiento'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: obs, decoration: const InputDecoration(labelText: 'Observaciones (opcional)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                final m = Dinero.leer(monto.text);
                if (concepto.text.trim().length < 2 || m == null || m <= 0) return;
                try {
                  await ref.read(apiProvider).post('/cuentas-por-pagar', {
                    'proveedor_id': provSel,
                    'concepto': concepto.text.trim(),
                    if (doc.text.trim().isNotEmpty) 'documento_referencia': doc.text.trim(),
                    'fecha_emision': _fmtApi.format(emision),
                    if (vence != null) 'fecha_vencimiento': _fmtApi.format(vence!),
                    'monto_total': Dinero.api(m),
                    if (obs.text.trim().isNotEmpty) 'observaciones': obs.text.trim(),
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
    concepto.dispose();
    doc.dispose();
    monto.dispose();
    obs.dispose();
    if (ok == true) await _cargar();
  }

  Future<void> _verDetalle(String id) async {
    final cambio = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoDetalleCxp(cxpId: id),
    );
    if (cambio == true) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('cxp.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a cuentas por pagar'));
    }

    final p = context.paleta;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Cuentas por pagar',
              descripcion: 'Obligaciones con proveedores, compras al crédito y pagos parciales',
              acciones: [
                if (s.puede('cxp.gestionar'))
                  FilledButton.icon(onPressed: _nuevaCuenta, icon: const Icon(Icons.add, size: 17), label: const Text('Nueva cuenta')),
              ],
            ),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Cuentas por pagar requiere conexión con la API.', tono: TonoInsignia.ambar)
            else ...[
              if (_resumen != null) ...[
                LayoutBuilder(
                  builder: (_, box) {
                    final cols = box.maxWidth >= 720 ? 4 : 2;
                    final w = (box.maxWidth - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(width: w, child: KpiCultura(etiqueta: 'Saldo pendiente', valor: Dinero.mostrar(Dinero.leer(_resumen!['total_pendiente']) ?? 0))),
                        SizedBox(width: w, child: KpiCultura(etiqueta: 'Vencido', valor: Dinero.mostrar(Dinero.leer(_resumen!['total_vencido']) ?? 0))),
                        SizedBox(width: w, child: KpiCultura(etiqueta: 'Pagado', valor: Dinero.mostrar(Dinero.leer(_resumen!['total_pagado']) ?? 0))),
                        SizedBox(width: w, child: KpiCultura(etiqueta: 'Abiertas', valor: '${_resumen!['cantidad_abiertas'] ?? 0}')),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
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
                        SizedBox(
                          width: 260,
                          child: TextField(
                            controller: _buscar,
                            onSubmitted: (_) => _cargar(),
                            decoration: InputDecoration(
                              hintText: 'Proveedor o concepto',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _cargar),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 180,
                          child: DropdownButtonFormField<String>(
                            initialValue: _estado,
                            decoration: const InputDecoration(labelText: 'Estado'),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Todos')),
                              DropdownMenuItem(value: 'PENDIENTE', child: Text('Pendiente')),
                              DropdownMenuItem(value: 'PARCIAL', child: Text('Parcial')),
                              DropdownMenuItem(value: 'PAGADA', child: Text('Pagada')),
                              DropdownMenuItem(value: 'ANULADA', child: Text('Anulada')),
                            ],
                            onChanged: (v) {
                              setState(() => _estado = v ?? '');
                              _cargar();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_cargando)
                      const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                    else if (_items.isEmpty)
                      const EstadoVacio(texto: 'Sin cuentas por pagar registradas', icono: Icons.account_balance_wallet_outlined)
                    else
                      Column(
                        children: [
                          for (final c in _items) ...[
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              onTap: () => _verDetalle('${c['id']}'),
                              title: Text('${(c['proveedor'] as Map?)?['nombre'] ?? 'Proveedor'} · ${c['concepto'] ?? ''}'),
                              subtitle: Text(
                                '${c['documento_referencia'] ?? 'Sin doc.'}'
                                '${c['fecha_vencimiento'] != null ? ' · Vence ${DateTime.tryParse('${c['fecha_vencimiento']}') != null ? _fmtFecha.format(DateTime.parse('${c['fecha_vencimiento']}').toLocal()) : c['fecha_vencimiento']}' : ''}',
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Saldo ${Dinero.mostrar(Dinero.leer(c['saldo_pendiente']) ?? 0)}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                                  ),
                                  const SizedBox(height: 2),
                                  InsigniaCultura(texto: '${c['estado']}', tono: _tonoCxp('${c['estado']}')),
                                ],
                              ),
                            ),
                            Divider(height: 1, color: p.borde),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DialogoDetalleCxp extends ConsumerStatefulWidget {
  const _DialogoDetalleCxp({required this.cxpId});
  final String cxpId;

  @override
  ConsumerState<_DialogoDetalleCxp> createState() => _DialogoDetalleCxpState();
}

class _DialogoDetalleCxpState extends ConsumerState<_DialogoDetalleCxp> {
  Map<String, dynamic>? _cxp;
  bool _cargando = true;
  bool _cambio = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final r = await ref.read(apiProvider).get('/cuentas-por-pagar/${widget.cxpId}');
      if (!mounted) return;
      setState(() {
        _cxp = r;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        avisarError(context, e);
      }
    }
  }

  Future<void> _registrarPago() async {
    final s = ref.read(sesionActivaProvider);
    final c = _cxp!;
    List<Map<String, dynamic>> metodos = const [];
    try {
      final r = await ref.read(apiProvider).get('/sucursales/${s.sucursalId}/metodos-pago');
      metodos = (r['data'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()
          .where((m) => m['habilitado'] != false)
          .toList();
    } catch (_) {}
    if (!mounted || metodos.isEmpty) {
      if (mounted) avisar(context, 'No hay métodos de pago activos', error: true);
      return;
    }
    var mSel = '${metodos.first['id']}';
    final montoCtrl = TextEditingController(text: '${c['saldo_pendiente']}');
    final refCtrl = TextEditingController();
    var egresoCaja = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => StatefulBuilder(
        builder: (dlg, setSt) => AlertDialog(
          title: const Text('Registrar pago de deuda'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: mSel,
                decoration: const InputDecoration(labelText: 'Método de pago'),
                items: [for (final m in metodos) DropdownMenuItem(value: '${m['id']}', child: Text('${m['nombre']}'))],
                onChanged: (v) => setSt(() => mSel = v ?? mSel),
              ),
              const SizedBox(height: 10),
              TextField(controller: montoCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Monto S/')),
              const SizedBox(height: 10),
              TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Referencia / operación (opcional)')),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Registrar egreso en turno de caja abierto'),
                value: egresoCaja,
                onChanged: (v) => setSt(() => egresoCaja = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dlg, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                final m = Dinero.leer(montoCtrl.text);
                if (m == null || m <= 0) return;
                try {
                  await ref.read(apiProvider).post('/cuentas-por-pagar/${widget.cxpId}/pagos', {
                    'metodo_pago_id': mSel,
                    'monto': Dinero.api(m),
                    if (refCtrl.text.trim().isNotEmpty) 'referencia': refCtrl.text.trim(),
                    'registrar_egreso_caja': egresoCaja,
                  });
                  if (dlg.mounted) Navigator.pop(dlg, true);
                } catch (e) {
                  if (dlg.mounted) avisarError(dlg, e);
                }
              },
              child: const Text('Confirmar pago'),
            ),
          ],
        ),
      ),
    );
    montoCtrl.dispose();
    refCtrl.dispose();
    if (ok == true) {
      _cambio = true;
      await _cargar();
      if (mounted) avisar(context, 'Abono registrado');
    }
  }

  Future<void> _anular() async {
    final motivo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: const Text('Anular cuenta por pagar'),
        content: TextField(controller: motivo, decoration: const InputDecoration(labelText: 'Motivo (opcional)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlg, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              try {
                await ref.read(apiProvider).post('/cuentas-por-pagar/${widget.cxpId}/anular', {
                  if (motivo.text.trim().isNotEmpty) 'motivo': motivo.text.trim(),
                });
                if (dlg.mounted) Navigator.pop(dlg, true);
              } catch (e) {
                if (dlg.mounted) avisarError(dlg, e);
              }
            },
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    motivo.dispose();
    if (ok == true) {
      _cambio = true;
      await _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    final c = _cxp;
    final estado = '${c?['estado'] ?? ''}';
    final pagable = estado == 'PENDIENTE' || estado == 'PARCIAL';

    return AlertDialog(
      title: Text('${(c?['proveedor'] as Map?)?['nombre'] ?? 'Cuenta por pagar'}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 520),
        child: _cargando || c == null
            ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${c['concepto'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (c['documento_referencia'] != null) Text('Documento: ${c['documento_referencia']}'),
                    const SizedBox(height: 8),
                    InsigniaCultura(texto: estado, tono: _tonoCxp(estado)),
                    const SizedBox(height: 10),
                    Text('Total: ${Dinero.mostrar(Dinero.leer(c['monto_total']) ?? 0)}'),
                    Text('Pagado: ${Dinero.mostrar(Dinero.leer(c['monto_pagado']) ?? 0)}'),
                    Text('Saldo pendiente: ${Dinero.mostrar(Dinero.leer(c['saldo_pendiente']) ?? 0)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    if (s.puede('cxp.gestionar') && pagable)
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(onPressed: _registrarPago, icon: const Icon(Icons.payments_outlined, size: 17), label: const Text('Registrar pago')),
                        if ((Dinero.leer(c['monto_pagado']) ?? 0) == 0)
                          OutlinedButton(onPressed: _anular, child: const Text('Anular')),
                      ]),
                    const Divider(),
                    const Text('Pagos realizados', style: TextStyle(fontWeight: FontWeight.w600)),
                    if ((c['pagos'] as List? ?? const []).isEmpty)
                      const Padding(padding: EdgeInsets.only(top: 6), child: Text('Sin abonos registrados.'))
                    else
                      for (final pg in (c['pagos'] as List<dynamic>? ?? const []))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${pg['metodo'] ?? ''} ${pg['referencia'] != null ? '· ${pg['referencia']}' : ''}'),
                          subtitle: Text(
                            '${DateTime.tryParse('${pg['fecha'] ?? ''}') != null ? _fmtFechaHora.format(DateTime.parse('${pg['fecha']}').toLocal()) : ''} · ${pg['usuario'] ?? ''}',
                          ),
                          trailing: Text(Dinero.mostrar(Dinero.leer(pg['monto']) ?? 0), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                  ],
                ),
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context, _cambio), child: const Text('Cerrar'))],
    );
  }
}
