import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'tema.dart';

/// Abre el cobro del carrito; si la venta se registra, muestra el comprobante y vuelve a Vender.
Future<void> cobrar(BuildContext context, WidgetRef ref) async {
  final venta = await showModalBottomSheet<VentaRegistrada>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _HojaCobro(),
  );
  if (venta == null || !context.mounted) return;
  await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _VentaHecha(venta));
  ref.read(carritoProvider.notifier).vaciar();
  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
}

class _HojaCobro extends ConsumerStatefulWidget {
  const _HojaCobro();

  @override
  ConsumerState<_HojaCobro> createState() => _HojaCobroState();
}

class _HojaCobroState extends ConsumerState<_HojaCobro> {
  MetodoPago? _metodo;
  final _recibido = TextEditingController();
  final _referencia = TextEditingController();
  bool _enviando = false;

  @override
  void dispose() {
    _recibido.dispose();
    _referencia.dispose();
    super.dispose();
  }

  Future<void> _confirmar(int total) async {
    final m = _metodo!;
    final recibido = Dinero.leer(_recibido.text);
    if (m.permiteVuelto && _recibido.text.isNotEmpty && (recibido == null || recibido < total)) {
      avisar(context, 'El monto recibido no alcanza el total', error: true);
      return;
    }
    if (m.requiereReferencia && _referencia.text.trim().isEmpty) {
      avisar(context, 'Ingresa el número de operación', error: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      final venta = await ref.read(ventasProvider).registrar(
            ref.read(carritoProvider),
            Cobro(metodo: m, recibido: recibido, referencia: _referencia.text.trim()),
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
    final t = Theme.of(context);
    final total = totalDe(ref.watch(carritoProvider));
    final metodos = ref.watch(metodosPagoProvider).value ?? const [];
    _metodo ??= metodos.where((m) => m.esEfectivo).firstOrNull ?? metodos.firstOrNull;
    final m = _metodo;
    final recibido = Dinero.leer(_recibido.text);
    final vuelto = m != null && m.permiteVuelto && recibido != null && recibido > total ? recibido - total : 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Cobrar', style: t.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(Dinero.mostrar(total), style: t.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          if (metodos.isEmpty)
            const Text('No hay métodos de pago: sincroniza con conexión.')
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in metodos)
                ChoiceChip(
                  label: Text(x.nombre),
                  selected: x.id == m?.id,
                  onSelected: (_) => setState(() => _metodo = x),
                ),
            ]),
          const SizedBox(height: 16),
          if (m != null && m.permiteVuelto) ...[
            TextField(
              controller: _recibido,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: const InputDecoration(labelText: 'Recibido (opcional)', prefixText: 'S/ '),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final b in _billetes(total))
                ActionChip(
                  label: Text(Dinero.mostrar(b)),
                  onPressed: () => setState(() => _recibido.text = Dinero.api(b)),
                ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Text('Vuelto', style: t.textTheme.titleMedium),
              const Spacer(),
              Text(Dinero.mostrar(vuelto), style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ],
          if (m != null && m.requiereReferencia)
            TextField(
              controller: _referencia,
              decoration: InputDecoration(labelText: 'N.º de operación ${m.nombre}'),
              maxLength: 60,
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: m == null || _enviando ? null : () => _confirmar(total),
            child: _enviando
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text('Confirmar ${Dinero.mostrar(total)}'),
          ),
        ]),
      ),
    );
  }

  /// Exacto y los billetes que lo superan (10, 20, 50, 100, 200).
  List<int> _billetes(int total) {
    final r = <int>{total};
    for (final b in [1000, 2000, 5000, 10000, 20000]) {
      if (b > total) r.add(b);
      if (r.length >= 4) break;
    }
    return r.toList();
  }
}

class _VentaHecha extends StatelessWidget {
  const _VentaHecha(this.venta);
  final VentaRegistrada venta;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AlertDialog(
      icon: Icon(venta.offline ? Icons.cloud_off : Icons.check_circle, color: t.colorScheme.primary, size: 40),
      title: Text('Ticket ${venta.numero}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(Dinero.mostrar(venta.total), style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
        if (venta.vuelto > 0) ...[
          const SizedBox(height: 8),
          Text('Vuelto: ${Dinero.mostrar(venta.vuelto)}', style: t.textTheme.titleLarge),
        ],
        if (venta.offline) ...[
          const SizedBox(height: 12),
          const Text('Venta guardada sin conexión. Se enviará al servidor al sincronizar.', textAlign: TextAlign.center),
        ],
      ]),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Nueva venta'))],
    );
  }
}
