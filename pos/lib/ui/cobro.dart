import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import 'caja.dart';
import 'componentes.dart';
import 'tema.dart';

Future<void> cobrar(
  BuildContext context,
  WidgetRef ref, {
  String? clienteId,
  String? clienteNombre,
  String? clienteTelefono,
  int descuentoGlobal = 0,
  String? observaciones,
  bool volverAlInicio = false,
}) async {
  final venta = await showModalBottomSheet<VentaRegistrada>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _HojaCobro(
      clienteId: clienteId,
      clienteNombre: clienteNombre,
      descuentoGlobal: descuentoGlobal,
      observaciones: observaciones,
    ),
  );
  if (venta == null || !context.mounted) return;
  final db = ref.read(baseLocalProvider);
  final cfg = await db.configuracion();
  final imp = await db.impresoraPredeterminada();
  final sesion = ref.read(sesionActivaProvider);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VentaHecha(
      venta: venta,
      empresa: sesion.empresa,
      notaPie: cfg?['ticket_nota_pie'] as String?,
      anchoMm: (imp?['ancho_papel_mm'] as int?) ?? 80,
      impresora: imp,
      clienteTelefono: clienteTelefono,
    ),
  );
  ref.read(carritoProvider.notifier).vaciar();
  if (volverAlInicio && context.mounted) {
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

class _FilaPago {
  _FilaPago({required this.metodo, required String montoInicial})
      : monto = TextEditingController(text: montoInicial),
        recibido = TextEditingController(text: montoInicial),
        referencia = TextEditingController();

  MetodoPago metodo;
  final TextEditingController monto;
  final TextEditingController recibido;
  final TextEditingController referencia;

  void dispose() {
    monto.dispose();
    recibido.dispose();
    referencia.dispose();
  }
}

class _HojaCobro extends ConsumerStatefulWidget {
  const _HojaCobro({
    this.clienteId,
    this.clienteNombre,
    this.descuentoGlobal = 0,
    this.observaciones,
  });

  final String? clienteId, clienteNombre, observaciones;
  final int descuentoGlobal;

  @override
  ConsumerState<_HojaCobro> createState() => _HojaCobroState();
}

class _HojaCobroState extends ConsumerState<_HojaCobro> {
  final List<_FilaPago> _pagos = [];
  bool _esCredito = false;
  bool _enviando = false;

  @override
  void dispose() {
    for (final f in _pagos) {
      f.dispose();
    }
    super.dispose();
  }

  void _asegurarInicial(List<MetodoPago> metodos, int total) {
    if (_pagos.isNotEmpty || metodos.isEmpty) return;
    final ef = metodos.where((m) => m.esEfectivo).firstOrNull ?? metodos.first;
    _pagos.add(_FilaPago(metodo: ef, montoInicial: Dinero.api(total)));
  }

  Future<void> _confirmar(int total) async {
    if (_esCredito && widget.clienteId == null) {
      avisar(context, 'Selecciona un cliente antes de vender al crédito', error: true);
      return;
    }
    final cobros = <Cobro>[];
    var suma = 0;
    for (final f in _pagos) {
      final mon = Dinero.leer(f.monto.text) ?? 0;
      if (mon <= 0) continue;
      final rec = Dinero.leer(f.recibido.text);
      if (f.metodo.permiteVuelto && f.recibido.text.isNotEmpty && (rec == null || rec < mon)) {
        avisar(context, 'El monto recibido en ${f.metodo.nombre} no alcanza', error: true);
        return;
      }
      if (f.metodo.requiereReferencia && f.referencia.text.trim().isEmpty) {
        avisar(context, 'Ingresa la referencia de ${f.metodo.nombre}', error: true);
        return;
      }
      suma += mon;
      cobros.add(Cobro(metodo: f.metodo, monto: mon, recibido: rec, referencia: f.referencia.text.trim()));
    }
    if (!_esCredito && (suma - total).abs() > 0) {
      avisar(context, 'La suma de cobros (${Dinero.mostrar(suma)}) debe igualar al total', error: true);
      return;
    }

    setState(() => _enviando = true);
    try {
      final venta = await ref.read(ventasProvider).registrar(
            ref.read(carritoProvider),
            cobros,
            clienteId: widget.clienteId,
            clienteNombre: widget.clienteNombre,
            descuentoGlobal: widget.descuentoGlobal,
            observaciones: widget.observaciones,
            esCredito: _esCredito,
          );
      if (mounted) Navigator.pop(context, venta);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final sesion = ref.watch(sesionActivaProvider);
    final total = totalDe(ref.watch(carritoProvider), descuentoGlobal: widget.descuentoGlobal);
    final metodos = ref.watch(metodosPagoProvider).value ?? const <MetodoPago>[];
    _asegurarInicial(metodos, total);

    final pagado = _pagos.fold<int>(0, (s, f) => s + (Dinero.leer(f.monto.text) ?? 0));
    final vuelto = _pagos.fold<int>(0, (s, f) {
      if (!f.metodo.permiteVuelto) return s;
      final mon = Dinero.leer(f.monto.text) ?? 0;
      final rec = Dinero.leer(f.recibido.text) ?? 0;
      return s + (rec > mon ? rec - mon : 0);
    });
    final pendiente = (total - pagado).clamp(0, total);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Cobrar venta', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: p.tinta)),
                  if (widget.clienteNombre != null)
                    Text('Cliente: ${widget.clienteNombre}', style: TextStyle(fontSize: 12, color: p.tenue)),
                ]),
                Text(
                  Dinero.mostrar(total),
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.marca, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (sesion.puede('ventas.credito'))
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Contado')),
                  ButtonSegment(value: true, label: Text('Al crédito')),
                ],
                selected: {_esCredito},
                onSelectionChanged: (v) => setState(() => _esCredito = v.first),
              ),
            const SizedBox(height: 12),
            if (metodos.isEmpty)
              const BannerAviso(texto: 'No hay métodos de pago configurados: sincroniza primero.')
            else ...[
              for (var i = 0; i < _pagos.length; i++) ...[
                _TarjetaPago(
                  fila: _pagos[i],
                  metodos: metodos,
                  totalVenta: total,
                  puedeQuitar: _pagos.length > 1 || _esCredito,
                  alCambiar: () => setState(() {}),
                  alQuitar: () => setState(() {
                    _pagos[i].dispose();
                    _pagos.removeAt(i);
                  }),
                ),
                const SizedBox(height: 10),
              ],
              if (metodos.length > 1)
                OutlinedButton.icon(
                  onPressed: () {
                    final otro = metodos.firstWhere((m) => m.id != _pagos.firstOrNull?.metodo.id, orElse: () => metodos.first);
                    setState(() => _pagos.add(_FilaPago(metodo: otro, montoInicial: Dinero.api(pendiente))));
                  },
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('Agregar otro método (mixto)'),
                ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: p.superficieAlt, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borde)),
              child: Column(
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('Pagado', style: TextStyle(color: p.tenue)),
                    Text(Dinero.mostrar(pagado), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                  if (vuelto > 0) ...[
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('Vuelto', style: TextStyle(color: p.verdeTexto, fontWeight: FontWeight.w600)),
                      Text(Dinero.mostrar(vuelto), style: TextStyle(color: p.verdeTexto, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                    ]),
                  ],
                  if (_esCredito) ...[
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('Saldo pendiente', style: TextStyle(color: p.ambarTexto, fontWeight: FontWeight.w600)),
                      Text(Dinero.mostrar(pendiente), style: TextStyle(color: p.ambarTexto, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                    ]),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: metodos.isEmpty || _enviando ? null : () => _confirmar(total),
              child: _enviando
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Text(_esCredito ? 'Registrar venta al crédito' : 'Confirmar ${Dinero.mostrar(total)}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaPago extends StatelessWidget {
  const _TarjetaPago({
    required this.fila,
    required this.metodos,
    required this.totalVenta,
    required this.puedeQuitar,
    required this.alCambiar,
    required this.alQuitar,
  });

  final _FilaPago fila;
  final List<MetodoPago> metodos;
  final int totalVenta;
  final bool puedeQuitar;
  final VoidCallback alCambiar;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borde)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: fila.metodo.id,
                decoration: const InputDecoration(labelText: 'Método'),
                items: [for (final m in metodos) DropdownMenuItem(value: m.id, child: Text(m.nombre))],
                onChanged: (id) {
                  if (id == null) return;
                  fila.metodo = metodos.firstWhere((m) => m.id == id);
                  alCambiar();
                },
              ),
            ),
            if (puedeQuitar)
              IconButton(
                onPressed: alQuitar,
                icon: Icon(Icons.delete_outline, color: p.rojoTexto),
              ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: fila.monto,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: const InputDecoration(labelText: 'Monto aplicado', prefixText: 'S/ '),
                onChanged: (_) => alCambiar(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: fila.metodo.permiteVuelto
                  ? TextField(
                      controller: fila.recibido,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                      decoration: const InputDecoration(labelText: 'Recibido', prefixText: 'S/ '),
                      onChanged: (_) => alCambiar(),
                    )
                  : TextField(
                      controller: fila.referencia,
                      maxLength: 60,
                      decoration: InputDecoration(
                        labelText: fila.metodo.requiereReferencia ? 'N.º operación *' : 'Referencia',
                        counterText: '',
                      ),
                    ),
            ),
          ]),
          if (fila.metodo.permiteVuelto) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Exacto'),
                  onPressed: () {
                    fila.recibido.text = fila.monto.text;
                    alCambiar();
                  },
                ),
                for (final b in [1000, 2000, 5000, 10000])
                  if (b >= (Dinero.leer(fila.monto.text) ?? totalVenta))
                    ActionChip(
                      label: Text(Dinero.mostrar(b)),
                      onPressed: () {
                        fila.recibido.text = Dinero.api(b);
                        alCambiar();
                      },
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VentaHecha extends ConsumerWidget {
  const _VentaHecha({
    required this.venta,
    required this.empresa,
    this.notaPie,
    this.anchoMm = 80,
    this.impresora,
    this.clienteTelefono,
  });

  final VentaRegistrada venta;
  final String empresa;
  final String? notaPie;
  final int anchoMm;
  final Map<String, dynamic>? impresora;
  final String? clienteTelefono;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.paleta;
    final puedeDescuento = ref.watch(sesionActivaProvider).puede('caja.egreso');
    final detalle = venta.detalleApi ??
        {
          'numero_completo': venta.numero,
          'total': Dinero.api(venta.total),
          'vuelto': Dinero.api(venta.vuelto),
          'lineas': const [],
          'pagos': const [],
        };

    return AlertDialog(
      icon: Icon(venta.offline ? Icons.cloud_off : Icons.check_circle_outline, color: p.marca, size: 42),
      title: Text(venta.numero, style: const TextStyle(fontFamily: 'monospace')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Dinero.mostrar(venta.total),
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          if (venta.vuelto > 0) ...[
            const SizedBox(height: 6),
            Text('Vuelto: ${Dinero.mostrar(venta.vuelto)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.verdeTexto)),
          ],
          if (venta.offline) ...[
            const SizedBox(height: 10),
            const InsigniaCultura(texto: 'Guardada offline · Se enviará al reconectar', tono: TonoInsignia.azul),
          ],
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final msg = await imprimirTicketSegunImpresora(
                      detalle,
                      impresora: impresora,
                      empresa: empresa,
                      notaPie: notaPie,
                      anchoMm: anchoMm,
                    );
                    if (context.mounted) avisar(context, msg);
                  } catch (e) {
                    if (context.mounted) avisarError(context, e);
                  }
                },
                icon: const Icon(Icons.print_outlined, size: 17),
                label: Text(impresora != null && impresora!['tipo_conexion'] != 'SISTEMA' ? 'Imprimir ESC/POS' : 'Imprimir PDF'),
              ),
              OutlinedButton.icon(
                onPressed: () => abrirWhatsAppTicket(detalle, empresa: empresa, telefono: clienteTelefono),
                icon: Icon(Icons.chat_outlined, size: 17, color: p.verdeTexto),
                label: const Text('WhatsApp'),
              ),
            ],
          ),
        ],
      ),
      actions: [
        if (puedeDescuento)
          TextButton.icon(
            onPressed: () async {
              final base = {'id': venta.id, 'numero_completo': venta.numero, 'total': Dinero.api(venta.total), ...detalle};
              await abrirDialogoDescuentoGastos(context, base);
            },
            icon: const Icon(Icons.percent, size: 17),
            label: const Text('Descuento en gastos'),
          ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Nueva venta')),
      ],
    );
  }
}
