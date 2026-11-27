import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../estado/sincronizacion.dart';

final _operacionesProvider = StreamProvider<List<OperacionLocal>>((ref) => ref.watch(baseLocalProvider).ultimasOperaciones());

final _fecha = DateFormat('d MMM HH:mm:ss', 'es_PE');

const _nombres = {
  'venta.crear': 'Venta',
  'venta.anular': 'Anulación',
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
    final s = ref.watch(syncProvider);
    final pendientes = ref.watch(pendientesProvider).value ?? 0;
    final ops = ref.watch(_operacionesProvider).value ?? const [];
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Sincronización')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card.filled(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(s.enLinea == false ? Icons.cloud_off : Icons.cloud_done,
                    color: s.enLinea == false ? t.colorScheme.error : t.colorScheme.primary),
                const SizedBox(width: 8),
                Text(switch (s.enLinea) { true => 'En línea', false => 'Sin conexión', null => 'Conectando…' },
                    style: t.textTheme.titleLarge),
              ]),
              const SizedBox(height: 8),
              Text(s.ultima == null ? 'Aún no se sincroniza' : 'Última sincronización: ${_fecha.format(s.ultima!)}'),
              Text(pendientes == 0 ? 'Todo enviado' : '$pendientes operaciones por enviar'),
              if (s.relojDesfasado)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('La hora del equipo difiere más de 5 minutos de la del servidor: corrígela, la fecha de los tickets depende de ella.',
                      style: TextStyle(color: t.colorScheme.error)),
                ),
              if (s.error != null)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.error!, style: TextStyle(color: t.colorScheme.error))),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: s.sincronizando ? null : () => ref.read(syncProvider.notifier).sincronizar(),
                icon: s.sincronizando
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync),
                label: Text(s.sincronizando ? 'Sincronizando…' : 'Sincronizar ahora'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        Text('Operaciones del equipo', style: t.textTheme.titleMedium),
        if (ops.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Nada guardado sin conexión.')),
        for (final o in ops)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_nombres[o.tipo] ?? o.tipo),
            subtitle: Text([_fecha.format(o.creadoEn.toLocal()), if (o.error != null) o.error!].join('\n')),
            isThreeLine: o.error != null,
            trailing: _Estado(o.estado),
          ),
      ]),
    );
  }
}

class _Estado extends StatelessWidget {
  const _Estado(this.estado);
  final String estado;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (texto, color) = switch (estado) {
      EstadoOperacion.aplicada || EstadoOperacion.duplicada => ('Enviada', c.primary),
      EstadoOperacion.rechazada => ('Rechazada', c.error),
      EstadoOperacion.conflicto => ('Conflicto', c.error),
      EstadoOperacion.omitida => ('En espera', c.tertiary),
      _ => ('Por enviar', c.onSurfaceVariant),
    };
    return Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w600));
  }
}
