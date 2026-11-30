import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../estado/sincronizacion.dart';
import 'componentes.dart';
import 'tema.dart';
import '../nucleo/fechas.dart';

final _operacionesProvider = StreamProvider.autoDispose<List<OperacionLocal>>((ref) => ref.watch(baseLocalProvider).ultimasOperaciones());

final _fecha = DateFormat('d MMM HH:mm:ss', 'es_PE');

const _nombres = {
  'venta.crear': 'Venta',
  'venta.anular': 'Anulación',
  'venta.abonar': 'Abono al crédito',
  'devolucion.crear': 'Devolución',
  'jornada.abrir': 'Apertura de jornada',
  'jornada.cerrar': 'Cierre de jornada',
  'turno.abrir': 'Apertura de turno',
  'turno.cerrar': 'Cierre de turno',
  'movimiento_caja.crear': 'Movimiento de caja',
  'cliente.guardar': 'Cliente',
};

class PantallaSincronizar extends ConsumerWidget {
  const PantallaSincronizar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.paleta;
    final s = ref.watch(syncProvider);
    final pendientes = ref.watch(pendientesProvider).value ?? 0;
    final ops = ref.watch(_operacionesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Sincronización')),
      body: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TarjetaCultura(
              titulo: switch (s.enLinea) {
                true => 'En línea',
                false => 'Sin conexión',
                null => 'Conectando…',
              },
              acciones: InsigniaCultura(
                texto: pendientes == 0 ? 'Al día' : '$pendientes pendiente(s)',
                tono: s.enLinea == false ? TonoInsignia.rojo : pendientes > 0 ? TonoInsignia.ambar : TonoInsignia.verde,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.ultima == null ? 'Aún no se sincroniza en esta sesión.' : 'Última sincronización: ${_fecha.format(s.ultima!)}',
                    style: TextStyle(color: p.tenue),
                  ),
                  if (s.relojDesfasado) ...[
                    const SizedBox(height: 10),
                    const BannerAviso(
                      texto: 'La hora del equipo difiere más de 5 minutos de la del servidor: corrígela para evitar errores en tickets.',
                      tono: TonoInsignia.rojo,
                    ),
                  ],
                  if (s.error != null) ...[
                    const SizedBox(height: 10),
                    BannerAviso(texto: s.error!, tono: TonoInsignia.rojo),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: s.sincronizando ? null : () => ref.read(syncProvider.notifier).sincronizar(),
                    icon: s.sincronizando
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.sync),
                    label: Text(s.sincronizando ? 'Sincronizando…' : 'Sincronizar ahora'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _TarjetaProblemas(ops: ops.where((o) => o.estado == EstadoOperacion.rechazada || o.estado == EstadoOperacion.conflicto).toList()),
            TarjetaCultura(
              titulo: 'Cola de operaciones offline',
              child: ops.isEmpty
                  ? const EstadoVacio(texto: 'Nada pendiente de sincronizar')
                  : Column(
                      children: [
                        for (final o in ops) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(_nombres[o.tipo] ?? o.tipo),
                            subtitle: Text([_fecha.format(o.creadoEn.enLima), if (o.error != null) o.error!].join('\n')),
                            isThreeLine: o.error != null,
                            trailing: _Estado(o.estado),
                          ),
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

class _Estado extends StatelessWidget {
  const _Estado(this.estado);
  final String estado;

  @override
  Widget build(BuildContext context) {
    final (texto, tono) = switch (estado) {
      EstadoOperacion.aplicada || EstadoOperacion.duplicada => ('Enviada', TonoInsignia.verde),
      EstadoOperacion.rechazada || EstadoOperacion.conflicto => (estado, TonoInsignia.rojo),
      EstadoOperacion.omitida => ('En espera', TonoInsignia.ambar),
      EstadoOperacion.descartada => ('Descartada', TonoInsignia.gris),
      _ => ('Por enviar', TonoInsignia.gris),
    };
    return InsigniaCultura(texto: texto, tono: tono);
  }
}

/// Operaciones rechazadas o en conflicto: no se reenvían solas y bloquean el
/// cambio de cuenta o sucursal hasta que el cajero las reintente o descarte.
class _TarjetaProblemas extends ConsumerWidget {
  const _TarjetaProblemas({required this.ops});
  final List<OperacionLocal> ops;

  Future<void> _reintentar(BuildContext context, WidgetRef ref, OperacionLocal o) async {
    await ref.read(baseLocalProvider).reintentarOperacion(o.id);
    await ref.read(syncProvider.notifier).sincronizar();
    if (context.mounted) avisar(context, '${_nombres[o.tipo] ?? o.tipo}: reenviada');
  }

  Future<void> _descartar(BuildContext context, WidgetRef ref, OperacionLocal o) async {
    final esVenta = o.tipo == 'venta.crear';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Descartar ${(_nombres[o.tipo] ?? o.tipo).toLowerCase()}?'),
        content: Text(esVenta
            ? 'La venta no llegará al servidor: no contará en caja ni descontará stock. Si el cliente ya pagó, '
                'regístrala de nuevo con conexión. Esta acción no se puede deshacer.'
            : 'La operación no se enviará al servidor. Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.paleta.rojoTexto),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(baseLocalProvider).descartarOperacion(o.id);
    ref.read(syncProvider.notifier).catalogoActualizado();
    if (context.mounted) avisar(context, 'Operación descartada');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ops.isEmpty) return const SizedBox.shrink();
    final p = context.paleta;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TarjetaCultura(
        titulo: 'Requieren atención (${ops.length})',
        acciones: const InsigniaCultura(texto: 'No se enviaron', tono: TonoInsignia.rojo),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('El servidor las rechazó o dependen de una que falló. Corrige el motivo y reintenta, o descártalas.',
                style: TextStyle(color: p.tenue, fontSize: 13)),
            const SizedBox(height: 8),
            for (final o in ops) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(child: Text(_nombres[o.tipo] ?? o.tipo, style: const TextStyle(fontWeight: FontWeight.w600))),
                      _Estado(o.estado),
                    ]),
                    Text(_fecha.format(o.creadoEn.enLima), style: TextStyle(fontSize: 12, color: p.tenue)),
                    if (o.error != null) ...[
                      const SizedBox(height: 4),
                      Text(o.error!, style: TextStyle(fontSize: 13, color: p.rojoTexto)),
                    ],
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, children: [
                      OutlinedButton.icon(
                        onPressed: () => _reintentar(context, ref, o),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Reintentar'),
                      ),
                      TextButton.icon(
                        onPressed: () => _descartar(context, ref, o),
                        icon: Icon(Icons.delete_outline, size: 18, color: p.rojoTexto),
                        label: Text('Descartar', style: TextStyle(color: p.rojoTexto)),
                      ),
                    ]),
                  ],
                ),
              ),
              Divider(height: 1, color: p.borde),
            ],
          ],
        ),
      ),
    );
  }
}
