import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../estado/sincronizacion.dart';
import 'caja.dart';
import 'sincronizar.dart';
import 'vender.dart';

class PantallaInicio extends ConsumerStatefulWidget {
  const PantallaInicio({super.key});

  @override
  ConsumerState<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends ConsumerState<PantallaInicio> {
  int _pestana = 0;

  @override
  void initState() {
    super.initState();
    final sync = ref.read(syncProvider.notifier);
    Future.microtask(() {
      sync.sincronizar();
      sync.iniciarAutomatico();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pendientes = ref.watch(pendientesProvider).value ?? 0;
    final enLinea = ref.watch(syncProvider.select((s) => s.enLinea));
    return Scaffold(
      body: IndexedStack(
        index: _pestana,
        children: [
          PantallaVender(irASincronizar: () => setState(() => _pestana = 2)),
          const PantallaCaja(),
          const PantallaSincronizar(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _pestana,
        onDestinationSelected: (i) => setState(() => _pestana = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.shopping_cart_outlined), selectedIcon: Icon(Icons.shopping_cart), label: 'Vender'),
          const NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale), label: 'Caja'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: pendientes > 0,
              label: Text('$pendientes'),
              child: Icon(enLinea == false ? Icons.cloud_off_outlined : Icons.cloud_sync_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: pendientes > 0,
              label: Text('$pendientes'),
              child: Icon(enLinea == false ? Icons.cloud_off : Icons.cloud_sync),
            ),
            label: 'Sincronizar',
          ),
        ],
      ),
    );
  }
}

/// Icono compacto del estado de conexión para las barras superiores.
class IndicadorConexion extends ConsumerWidget {
  const IndicadorConexion({super.key, this.alTocar});
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncProvider);
    final pendientes = ref.watch(pendientesProvider).value ?? 0;
    final c = Theme.of(context).colorScheme;
    final (icono, color, texto) = switch (s) {
      EstadoSync(sincronizando: true) => (Icons.sync, c.primary, 'Sincronizando…'),
      EstadoSync(enLinea: false) => (Icons.cloud_off, c.error, 'Sin conexión: las ventas se guardan en el equipo'),
      EstadoSync(enLinea: true) => (Icons.cloud_done, c.primary, 'En línea'),
      _ => (Icons.cloud_queue, c.onSurfaceVariant, 'Conectando…'),
    };
    return IconButton(
      tooltip: pendientes > 0 ? '$texto · $pendientes por enviar' : texto,
      onPressed: alTocar,
      icon: Badge(isLabelVisible: pendientes > 0, label: Text('$pendientes'), child: Icon(icono, color: color)),
    );
  }
}
