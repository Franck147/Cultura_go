import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/caja.dart';
import '../estado/sesion.dart';
import '../estado/sincronizacion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'tema.dart';

final _hora = DateFormat('HH:mm', 'es_PE');

class PantallaCaja extends ConsumerWidget {
  const PantallaCaja({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(sesionActivaProvider);
    final turno = ref.watch(cajaProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Caja'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'salir') await _cerrarSesion(context, ref);
            },
            itemBuilder: (_) => [const PopupMenuItem(value: 'salir', child: Text('Cerrar sesión'))],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card.outlined(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(sesion.usuario),
            subtitle: Text('${sesion.rol} · ${sesion.sucursal} · ${sesion.empresa}'),
          ),
        ),
        const SizedBox(height: 12),
        switch (turno) {
          AsyncData(value: null) => const _AbrirCaja(),
          AsyncData(:final value?) => _TurnoAbierto(value),
          AsyncError(:final error) => Text('$error'),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ]),
    );
  }

  Future<void> _cerrarSesion(BuildContext context, WidgetRef ref) async {
    final pendientes = ref.read(pendientesProvider).value ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: Text(pendientes > 0
            ? 'Hay $pendientes operaciones sin enviar. Quedan guardadas en el equipo y se enviarán cuando vuelvas a ingresar.'
            : 'El catálogo y las ventas quedan guardados en el equipo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (ok == true) {
      ref.read(syncProvider.notifier).detener();
      await ref.read(sesionProvider.notifier).cerrar();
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
    final t = Theme.of(context);
    return Card.filled(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.lock_outline, color: t.colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text('Caja cerrada', style: t.textTheme.titleLarge),
          ]),
          const SizedBox(height: 4),
          const Text('Abre un turno para empezar a vender. Si la jornada del día no existe, se abre también.'),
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
            label: const Text('Abrir caja'),
          ),
        ]),
      ),
    );
  }
}

class _TurnoAbierto extends ConsumerWidget {
  const _TurnoAbierto(this.turno);
  final TurnoLocal turno;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final ventas = ref.watch(ventasTurnoProvider).value ?? const <VentaLocal>[];
    final validas = ventas.where((v) => v.estado != 'RECHAZADA');
    final total = validas.fold(0, (s, v) => s + v.total);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card.filled(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.lock_open, color: t.colorScheme.primary),
              const SizedBox(width: 8),
              Text('Turno abierto', style: t.textTheme.titleLarge),
              const Spacer(),
              if (turno.pendiente) const Chip(avatar: Icon(Icons.cloud_off, size: 16), label: Text('Sin confirmar')),
            ]),
            const SizedBox(height: 8),
            Text('Desde las ${_hora.format(turno.abiertoEn)} · inicial ${Dinero.mostrar(turno.montoInicial)}'),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _Dato('Ventas', '${validas.length}')),
              Expanded(child: _Dato('Vendido', Dinero.mostrar(total))),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _cerrar(context, ref, ventas),
        icon: const Icon(Icons.lock),
        label: const Text('Cerrar turno'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
      ),
      const SizedBox(height: 20),
      Text('Ventas del turno', style: t.textTheme.titleMedium),
      const SizedBox(height: 4),
      if (ventas.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Aún no hay ventas en este turno.')),
      for (final v in ventas)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(switch (v.estado) {
            'SINCRONIZADA' => Icons.cloud_done_outlined,
            'RECHAZADA' => Icons.error_outline,
            _ => Icons.cloud_upload_outlined,
          }, color: v.estado == 'RECHAZADA' ? t.colorScheme.error : null),
          title: Text(v.numero),
          subtitle: Text('${_hora.format(v.fecha)} · ${_metodos(v)}'),
          trailing: Text(Dinero.mostrar(v.total), style: t.textTheme.titleMedium),
        ),
    ]);
  }

  String _metodos(VentaLocal v) =>
      (jsonDecode(v.pagos) as List<dynamic>).map((p) => (p as Map)['nombre']).join(' + ');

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
      if (txt.isEmpty && !m.esEfectivo) continue; // digital omitido: se toma el esperado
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
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Cierre de turno', style: t.textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Cuenta el dinero y declara lo que hay. El sistema compara con lo esperado al cerrar.'),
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
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Cerrar turno'),
          ),
        ]),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor);
  final String etiqueta, valor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(etiqueta, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      Text(valor, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
    ]);
  }
}

class _Linea extends StatelessWidget {
  const _Linea(this.etiqueta, this.centimos, {this.fuerte = false});
  final String etiqueta;
  final int centimos;
  final bool fuerte;

  @override
  Widget build(BuildContext context) {
    final estilo = fuerte ? Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [Text(etiqueta, style: estilo), const Spacer(), Text(Dinero.mostrar(centimos), style: estilo)]),
    );
  }
}
