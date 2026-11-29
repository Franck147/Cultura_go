import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/caja.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';

final _hora = DateFormat('HH:mm', 'es_PE');

Future<bool> abrirDialogoMovimientoCaja(BuildContext context, {String tipoInicial = 'INGRESO'}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogoMovimiento(tipoInicial: tipoInicial),
  );
  return res == true;
}

/// Descuento a cliente: la venta queda a precio de lista y lo rebajado se
/// registra en Gastos enlazado al ticket, en el método con el que se cobró.
/// [detalle] es la venta (API o detalle local offline): id, numero_completo, total y pagos.
Future<bool> abrirDialogoDescuentoGastos(BuildContext context, Map<String, dynamic> detalle) async {
  final res = await showDialog<bool>(context: context, builder: (_) => _DialogoDescuento(detalle: detalle));
  return res == true;
}

const _motivosDescuento = ['Cliente frecuente', 'Promoción', 'Producto dañado', 'Redondeo'];

class _DialogoDescuento extends ConsumerStatefulWidget {
  const _DialogoDescuento({required this.detalle});
  final Map<String, dynamic> detalle;

  @override
  ConsumerState<_DialogoDescuento> createState() => _DialogoDescuentoState();
}

class _DialogoDescuentoState extends ConsumerState<_DialogoDescuento> {
  final _monto = TextEditingController();
  final _motivo = TextEditingController();
  String? _conceptoId;
  bool _cargado = false;
  bool _enviando = false;

  Map<String, dynamic>? get _pagoPrincipal {
    final pagos = (widget.detalle['pagos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    if (pagos.isEmpty) return null;
    return pagos.reduce((a, b) => (Dinero.leer('${b['monto']}') ?? 0) > (Dinero.leer('${a['monto']}') ?? 0) ? b : a);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final id = await ref.read(baseLocalProvider).conceptoDescuentoId();
      if (!mounted) return;
      setState(() {
        _conceptoId = id;
        _cargado = true;
      });
    });
  }

  @override
  void dispose() {
    _monto.dispose();
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final total = Dinero.leer('${widget.detalle['total']}') ?? 0;
    final mon = Dinero.leer(_monto.text);
    if (mon == null || mon <= 0 || mon > total) {
      avisar(context, 'El descuento debe ser mayor que cero y no superar ${Dinero.mostrar(total)}', error: true);
      return;
    }
    if (_motivo.text.trim().length < 3) {
      avisar(context, 'Indica el motivo del descuento', error: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      final enCola = await ref.read(ventasProvider).registrarMovimientoCaja(
            tipo: 'EGRESO',
            conceptoId: _conceptoId!,
            montoCentimos: mon,
            metodoPagoId: _pagoPrincipal?['metodo_pago_id'] as String?,
            descripcion: _motivo.text,
            ventaId: widget.detalle['id'] as String,
          );
      if (!mounted) return;
      avisar(context, enCola ? 'Descuento guardado offline; se enviará al reconectar' : 'Descuento registrado en Gastos');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final pago = _pagoPrincipal;
    return AlertDialog(
      title: Text('Descuento en ticket ${widget.detalle['numero_completo'] ?? ''}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('El ticket queda con su precio de lista; el descuento se registra en Gastos enlazado a esta venta.',
                  style: TextStyle(fontSize: 13, color: p.tenue)),
              const SizedBox(height: 12),
              if (_cargado && _conceptoId == null)
                const BannerAviso(texto: 'Sincroniza para cargar el concepto «Descuento a cliente».')
              else ...[
                Text('Total ${Dinero.mostrar(Dinero.leer('${widget.detalle['total']}') ?? 0)} · sale de ${pago?['metodo'] ?? 'Efectivo'}',
                    style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta)),
                const SizedBox(height: 12),
                TextField(
                  controller: _monto,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Monto del descuento', prefixText: 'S/ '),
                ),
                const SizedBox(height: 12),
                TextField(controller: _motivo, decoration: const InputDecoration(labelText: 'Motivo')),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in _motivosDescuento)
                    ActionChip(label: Text(m), onPressed: () => setState(() => _motivo.text = m)),
                ]),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _enviando || _conceptoId == null ? null : _guardar, child: const Text('Registrar descuento')),
      ],
    );
  }
}

class PantallaCaja extends ConsumerWidget {
  const PantallaCaja({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.paleta;
    final sesion = ref.watch(sesionActivaProvider);
    final turno = ref.watch(cajaProvider);

    return Scaffold(
      appBar: AppBar(title: Text('Caja · ${sesion.sucursal}')),
      body: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TarjetaCultura(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: p.marcaSuave,
                    child: Icon(Icons.person_outline, color: p.marca),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sesion.usuario, style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta)),
                        Text('${sesion.rol} · ${sesion.sucursal}', style: TextStyle(fontSize: 12, color: p.tenue)),
                      ],
                    ),
                  ),
                  if (sesion.puede('jornadas.cerrar'))
                    TextButton.icon(
                      onPressed: () => _cerrarJornada(context, ref),
                      icon: const Icon(Icons.event_busy_outlined, size: 17),
                      label: const Text('Cerrar jornada'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            switch (turno) {
              AsyncData(value: null) => const _AbrirCaja(),
              AsyncData(:final value?) => _TurnoAbierto(value),
              AsyncError(:final error) => BannerAviso(texto: '$error', tono: TonoInsignia.rojo),
              _ => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
            },
          ],
        ),
      ),
    );
  }

  Future<void> _cerrarJornada(BuildContext context, WidgetRef ref) async {
    try {
      final actual = await ref.read(apiProvider).get('/jornadas/actual');
      if (!context.mounted) return;
      final obs = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Cerrar jornada'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ventas hoy: ${actual['cantidad_ventas'] ?? 0} · S/ ${actual['total_ventas'] ?? '0.00'}'),
              const SizedBox(height: 10),
              TextField(controller: obs, decoration: const InputDecoration(labelText: 'Observaciones (opcional)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(apiProvider).post('/jornadas/${actual['id']}/cerrar', {
                    if (obs.text.trim().isNotEmpty) 'observaciones': obs.text.trim(),
                  });
                  if (c.mounted) Navigator.pop(c, true);
                } catch (e) {
                  if (c.mounted) avisarError(c, e);
                }
              },
              child: const Text('Cerrar jornada'),
            ),
          ],
        ),
      );
      obs.dispose();
      if (ok == true && context.mounted) avisar(context, 'Jornada cerrada');
    } catch (e) {
      if (context.mounted) avisarError(context, e);
    }
  }
}

class _AbrirCaja extends ConsumerStatefulWidget {
  const _AbrirCaja();

  @override
  ConsumerState<_AbrirCaja> createState() => _AbrirCajaState();
}

class _AbrirCajaState extends ConsumerState<_AbrirCaja> {
  final _monto = TextEditingController();
  bool _enviando = false;

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  Future<void> _abrir() async {
    final monto = _monto.text.isEmpty ? 0 : Dinero.leer(_monto.text);
    if (monto == null || monto < 0) {
      avisar(context, 'Monto inicial inválido', error: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      await ref.read(cajaProvider.notifier).abrir(monto);
      if (mounted) avisar(context, 'Caja abierta');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return TarjetaCultura(
      titulo: 'Caja cerrada',
      acciones: const InsigniaCultura(texto: 'Cerrada', tono: TonoInsignia.ambar),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Abre un turno para empezar a vender. Si la jornada del día no existe, se abre automáticamente.',
              style: TextStyle(color: p.tenue)),
          const SizedBox(height: 16),
          TextField(
            controller: _monto,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(labelText: 'Monto inicial en efectivo', prefixText: 'S/ ', hintText: '0.00'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _enviando ? null : _abrir,
            icon: const Icon(Icons.lock_open),
            label: const Text('Abrir turno de caja'),
          ),
        ],
      ),
    );
  }
}

class _TurnoAbierto extends ConsumerWidget {
  const _TurnoAbierto(this.turno);
  final TurnoLocal turno;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.paleta;
    final sesion = ref.watch(sesionActivaProvider);
    final ventas = ref.watch(ventasTurnoProvider).value ?? const <VentaLocal>[];
    final validas = ventas.where((v) => v.estado != 'RECHAZADA');
    final total = validas.fold(0, (s, v) => s + v.total);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TarjetaCultura(
          titulo: 'Turno abierto',
          acciones: turno.pendiente
              ? const InsigniaCultura(texto: 'Offline', tono: TonoInsignia.azul)
              : const InsigniaCultura(texto: 'Abierto', tono: TonoInsignia.verde),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Desde las ${_hora.format(turno.abiertoEn)} · Inicial ${Dinero.mostrar(turno.montoInicial)}',
                  style: TextStyle(fontSize: 13, color: p.tenue)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: KpiCultura(etiqueta: 'Ventas turno', valor: '${validas.length}', icono: Icons.receipt_outlined)),
                  const SizedBox(width: 12),
                  Expanded(child: KpiCultura(etiqueta: 'Total vendido', valor: Dinero.mostrar(total), icono: Icons.payments_outlined)),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (sesion.puede('caja.ingreso'))
                    OutlinedButton.icon(
                      onPressed: () => abrirDialogoMovimientoCaja(context, tipoInicial: 'INGRESO'),
                      icon: Icon(Icons.arrow_downward, size: 16, color: p.verdeTexto),
                      label: const Text('Ingreso'),
                    ),
                  if (sesion.puede('caja.egreso'))
                    OutlinedButton.icon(
                      onPressed: () => abrirDialogoMovimientoCaja(context, tipoInicial: 'EGRESO'),
                      icon: Icon(Icons.arrow_upward, size: 16, color: p.rojoTexto),
                      label: const Text('Egreso'),
                    ),
                  if (sesion.puede('turnos.cerrar'))
                    FilledButton.icon(
                      onPressed: () => _cerrar(context, ref, ventas),
                      icon: const Icon(Icons.lock_outline, size: 17),
                      label: const Text('Cerrar turno'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TarjetaCultura(
          titulo: 'Ventas del turno',
          child: ventas.isEmpty
              ? const EstadoVacio(texto: 'Aún no hay ventas en este turno')
              : Column(
                  children: [
                    for (final v in ventas) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          switch (v.estado) {
                            'SINCRONIZADA' => Icons.cloud_done_outlined,
                            'RECHAZADA' => Icons.error_outline,
                            _ => Icons.cloud_upload_outlined,
                          },
                          color: v.estado == 'RECHAZADA' ? p.rojoTexto : p.marca,
                        ),
                        title: Text(v.numero, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                        subtitle: Text('${_hora.format(v.fecha)} · ${_metodos(v)}'),
                        trailing: Text(Dinero.mostrar(v.total), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                      Divider(height: 1, color: p.borde),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  String _metodos(VentaLocal v) => (jsonDecode(v.pagos) as List<dynamic>).map((p) => (p as Map)['nombre']).join(' + ');

  Future<void> _cerrar(BuildContext context, WidgetRef ref, List<VentaLocal> ventas) async {
    final metodos = await ref.read(metodosPagoProvider.future);
    final usados = <String>{
      for (final v in ventas.where((v) => v.estado != 'RECHAZADA'))
        for (final p in jsonDecode(v.pagos) as List<dynamic>) (p as Map)['metodo_pago_id'] as String,
    };
    if (!context.mounted) return;
    final resultado = await showModalBottomSheet<CierreTurno>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _HojaCierre(
        metodos: [
          ...metodos.where((m) => m.esEfectivo).take(1),
          ...metodos.where((m) => !m.esEfectivo && usados.contains(m.id)),
        ],
      ),
    );
    if (resultado == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Turno cerrado'),
        content: resultado.enCola
            ? const Text('Cierre guardado sin conexión. El servidor calculará el arqueo al sincronizar.')
            : Column(mainAxisSize: MainAxisSize.min, children: [
                _Linea('Esperado', resultado.esperado!),
                _Linea('Declarado', resultado.declarado ?? 0),
                const Divider(),
                _Linea('Diferencia', resultado.diferencia ?? 0, fuerte: true),
              ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Aceptar'))],
      ),
    );
  }
}

class _DialogoMovimiento extends ConsumerStatefulWidget {
  const _DialogoMovimiento({required this.tipoInicial});
  final String tipoInicial;

  @override
  ConsumerState<_DialogoMovimiento> createState() => _DialogoMovimientoState();
}

class _DialogoMovimientoState extends ConsumerState<_DialogoMovimiento> {
  late String _tipo;
  String? _conceptoId;
  String _metodoId = '';
  final _monto = TextEditingController();
  final _desc = TextEditingController();
  final _doc = TextEditingController();
  List<({String id, String codigo, String nombre})> _conceptos = const [];
  List<MetodoPago> _metodos = const [];
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _tipo = widget.tipoInicial;
    Future.microtask(_cargar);
  }

  @override
  void dispose() {
    _monto.dispose();
    _desc.dispose();
    _doc.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final db = ref.read(baseLocalProvider);
    final sesion = ref.read(sesionActivaProvider);
    final cons = await db.conceptosCajaLocales(_tipo);
    final mets = await db.metodosPago(sesion.sucursalId);
    if (!mounted) return;
    setState(() {
      _conceptos = cons;
      _conceptoId = cons.firstOrNull?.id;
      _metodos = mets;
    });
  }

  Future<void> _guardar() async {
    final mon = Dinero.leer(_monto.text);
    if (_conceptoId == null || mon == null || mon <= 0) {
      avisar(context, 'Selecciona concepto y un monto válido', error: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      final enCola = await ref.read(ventasProvider).registrarMovimientoCaja(
            tipo: _tipo,
            conceptoId: _conceptoId!,
            montoCentimos: mon,
            metodoPagoId: _metodoId.isEmpty ? null : _metodoId,
            descripcion: _desc.text,
            documentoRef: _doc.text,
          );
      if (!mounted) return;
      avisar(context, enCola ? 'Movimiento guardado offline' : 'Movimiento registrado');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sesionActivaProvider);
    return AlertDialog(
      title: const Text('Movimiento de caja'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<String>(
                segments: [
                  const ButtonSegment(value: 'INGRESO', label: Text('Ingreso')),
                  ButtonSegment(value: 'EGRESO', label: const Text('Egreso'), enabled: sesion.puede('caja.egreso')),
                ],
                selected: {_tipo},
                onSelectionChanged: (v) {
                  setState(() => _tipo = v.first);
                  _cargar();
                },
              ),
              const SizedBox(height: 12),
              if (_conceptos.isEmpty)
                const BannerAviso(texto: 'Sincroniza para cargar conceptos de caja.')
              else
                DropdownButtonFormField<String>(
                  initialValue: _conceptoId,
                  decoration: const InputDecoration(labelText: 'Concepto'),
                  items: [for (final c in _conceptos) DropdownMenuItem(value: c.id, child: Text(c.nombre))],
                  onChanged: (v) => setState(() => _conceptoId = v),
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _metodoId,
                decoration: const InputDecoration(labelText: 'Método'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Efectivo (por defecto)')),
                  for (final m in _metodos.where((x) => !x.esEfectivo)) DropdownMenuItem(value: m.id, child: Text(m.nombre)),
                ],
                onChanged: (v) => setState(() => _metodoId = v ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _monto,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monto', prefixText: 'S/ '),
              ),
              const SizedBox(height: 12),
              TextField(controller: _desc, decoration: const InputDecoration(labelText: 'Descripción (opcional)')),
              const SizedBox(height: 12),
              TextField(controller: _doc, decoration: const InputDecoration(labelText: 'N.º comprobante')),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _enviando || _conceptos.isEmpty ? null : _guardar, child: const Text('Registrar')),
      ],
    );
  }
}

class _HojaCierre extends ConsumerStatefulWidget {
  const _HojaCierre({required this.metodos});
  final List<MetodoPago> metodos;

  @override
  ConsumerState<_HojaCierre> createState() => _HojaCierreState();
}

class _HojaCierreState extends ConsumerState<_HojaCierre> {
  late final _montos = {for (final m in widget.metodos) m.id: TextEditingController()};
  final _obs = TextEditingController();
  bool _enviando = false;

  @override
  void dispose() {
    for (final c in _montos.values) {
      c.dispose();
    }
    _obs.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    final declarado = <String, int>{};
    for (final m in widget.metodos) {
      final txt = _montos[m.id]!.text;
      if (txt.isEmpty && !m.esEfectivo) continue;
      final v = Dinero.leer(txt.isEmpty ? '0' : txt);
      if (v == null || v < 0) {
        avisar(context, 'Monto inválido en ${m.nombre}', error: true);
        return;
      }
      declarado[m.id] = v;
    }
    setState(() => _enviando = true);
    try {
      final r = await ref.read(cajaProvider.notifier).cerrar(declarado, observaciones: _obs.text.trim());
      if (mounted) Navigator.pop(context, r);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Cierre de turno', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: p.tinta)),
            const SizedBox(height: 4),
            Text('Cuenta el dinero y declara lo que hay. El servidor compara con lo esperado al cerrar.', style: TextStyle(color: p.tenue)),
            const SizedBox(height: 16),
            for (final m in widget.metodos) ...[
              TextField(
                controller: _montos[m.id],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: InputDecoration(
                  labelText: m.esEfectivo ? '${m.nombre} contado' : '${m.nombre} (opcional)',
                  prefixText: 'S/ ',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(controller: _obs, decoration: const InputDecoration(labelText: 'Observaciones (opcional)'), maxLength: 500),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _enviando ? null : _confirmar,
              child: _enviando
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : const Text('Cerrar turno'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea(this.etiqueta, this.centimos, {this.fuerte = false});
  final String etiqueta;
  final int centimos;
  final bool fuerte;

  @override
  Widget build(BuildContext context) {
    final estilo = fuerte ? const TextStyle(fontSize: 16, fontWeight: FontWeight.w700) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Text(etiqueta, style: estilo),
        const Spacer(),
        Text(Dinero.mostrar(centimos), style: estilo?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}
