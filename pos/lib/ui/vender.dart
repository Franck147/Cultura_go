import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'cobro.dart';
import 'inicio.dart';

final _totalCatalogoProvider = StreamProvider<int>((ref) => ref.watch(baseLocalProvider).totalCatalogo());

class PantallaVender extends ConsumerStatefulWidget {
  const PantallaVender({super.key, required this.irASincronizar});
  final VoidCallback irASincronizar;

  @override
  ConsumerState<PantallaVender> createState() => _PantallaVenderState();
}

class _PantallaVenderState extends ConsumerState<PantallaVender> {
  final _buscar = TextEditingController();
  final _foco = FocusNode();
  String _texto = '';

  @override
  void dispose() {
    _buscar.dispose();
    _foco.dispose();
    super.dispose();
  }

  /// El contador junto al precio y la barra del carrito confirman la acción (sin avisos que tapen la barra).
  void _agregar(ItemCatalogo item) {
    ref.read(carritoProvider.notifier).agregar(item);
    HapticFeedback.selectionClick();
  }

  /// Enter en el buscador: un lector de códigos (USB/Bluetooth) escribe el código y envía Enter.
  Future<void> _codigo(String valor) async {
    if (valor.trim().isEmpty) return;
    final item = await ref.read(baseLocalProvider).porCodigo(valor);
    if (!mounted) return;
    if (item != null) {
      _agregar(item);
      _buscar.clear();
      setState(() => _texto = '');
    }
    _foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sesionActivaProvider);
    final resultados = ref.watch(busquedaProvider(_texto));
    final hayCatalogo = (ref.watch(_totalCatalogoProvider).value ?? 0) > 0;
    final carrito = ref.watch(carritoProvider);
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Vender'),
          Text(sesion.sucursal, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ]),
        actions: [IndicadorConexion(alTocar: widget.irASincronizar), const SizedBox(width: 4)],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SearchBar(
            controller: _buscar,
            focusNode: _foco,
            hintText: 'Buscar producto o escanear código',
            leading: const Icon(Icons.search),
            trailing: [
              if (_texto.isNotEmpty)
                IconButton(
                  tooltip: 'Limpiar',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _buscar.clear();
                    setState(() => _texto = '');
                  },
                ),
            ],
            onChanged: (v) => setState(() => _texto = v),
            onSubmitted: _codigo,
            elevation: const WidgetStatePropertyAll(0),
          ),
        ),
        Expanded(
          child: !hayCatalogo
              ? const _SinCatalogo()
              : switch (resultados) {
                  AsyncData(:final value) when value.isEmpty =>
                    Center(child: Text('Sin resultados para "$_texto"', style: t.textTheme.bodyLarge)),
                  AsyncData(:final value) => ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: value.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                      itemBuilder: (_, i) => _FilaProducto(
                        item: value[i],
                        enCarrito: carrito.where((l) => l.item.varianteId == value[i].varianteId).firstOrNull?.cantidad ?? 0,
                        alTocar: () => _agregar(value[i]),
                      ),
                    ),
                  AsyncError(:final error) => Center(child: Text('$error')),
                  _ => const Center(child: CircularProgressIndicator()),
                },
        ),
      ]),
      bottomSheet: carrito.isEmpty ? null : const _BarraCarrito(),
    );
  }
}

class _SinCatalogo extends StatelessWidget {
  const _SinCatalogo();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.inventory_2_outlined, size: 48),
            const SizedBox(height: 12),
            Text('Aún no hay catálogo en este equipo', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('Se descarga en la primera sincronización con conexión.', textAlign: TextAlign.center),
          ]),
        ),
      );
}

class _FilaProducto extends StatelessWidget {
  const _FilaProducto({required this.item, required this.enCarrito, required this.alTocar});
  final ItemCatalogo item;
  final int enCarrito;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final stock = item.stockSku == null ? null : (item.stockSku! / item.factor).floor();
    final sinStock = stock != null && stock <= 0;
    return ListTile(
      onTap: alTocar,
      title: Text(item.nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (stock != null) sinStock ? 'Sin stock' : 'Stock: $stock',
          if (item.codigo != null) item.codigo!,
        ].join(' · '),
        style: sinStock ? TextStyle(color: t.colorScheme.error) : null,
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(Dinero.mostrar(item.precio), style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        if (enCarrito > 0) ...[
          const SizedBox(width: 8),
          CircleAvatar(radius: 13, backgroundColor: t.colorScheme.primary,
              child: Text('$enCarrito', style: TextStyle(fontSize: 12, color: t.colorScheme.onPrimary))),
        ],
      ]),
    );
  }
}

class _BarraCarrito extends ConsumerWidget {
  const _BarraCarrito();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final carrito = ref.watch(carritoProvider);
    final unidades = carrito.fold(0, (s, l) => s + l.cantidad);
    final t = Theme.of(context);
    return Material(
      elevation: 8,
      color: t.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('$unidades ${unidades == 1 ? 'unidad' : 'unidades'}', style: t.textTheme.bodySmall),
                Text(Dinero.mostrar(totalDe(carrito)), style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ]),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PantallaCarrito())),
              icon: const Icon(Icons.shopping_cart_checkout),
              label: const Text('Ver carrito'),
            ),
          ]),
        ),
      ),
    );
  }
}

class PantallaCarrito extends ConsumerWidget {
  const PantallaCarrito({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final carrito = ref.watch(carritoProvider);
    final n = ref.read(carritoProvider.notifier);
    final t = Theme.of(context);
    final icbper = carrito.fold(0, (s, l) => s + l.icbper);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Carrito'),
        actions: [
          if (carrito.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('¿Vaciar el carrito?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Vaciar')),
                    ],
                  ),
                );
                if (ok == true) {
                  n.vaciar();
                  if (context.mounted) Navigator.pop(context);
                }
              },
              child: const Text('Vaciar'),
            ),
        ],
      ),
      body: carrito.isEmpty
          ? const Center(child: Text('El carrito está vacío'))
          : ListView.separated(
              itemCount: carrito.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final l = carrito[i];
                return ListTile(
                  title: Text(l.item.nombre),
                  subtitle: Text('${Dinero.mostrar(l.item.precio)} c/u${l.icbper > 0 ? ' + ICBPER ${Dinero.mostrar(l.icbper)}' : ''}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton.outlined(
                      tooltip: l.cantidad == 1 ? 'Quitar' : 'Menos',
                      icon: Icon(l.cantidad == 1 ? Icons.delete_outline : Icons.remove),
                      onPressed: () => n.cambiar(l.item.varianteId, l.cantidad - 1),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text('${l.cantidad}', textAlign: TextAlign.center, style: t.textTheme.titleMedium),
                    ),
                    IconButton.outlined(
                      tooltip: 'Más',
                      icon: const Icon(Icons.add),
                      onPressed: () => n.cambiar(l.item.varianteId, l.cantidad + 1),
                    ),
                  ]),
                );
              },
            ),
      bottomNavigationBar: carrito.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (icbper > 0)
                    Row(children: [const Text('ICBPER (bolsas)'), const Spacer(), Text(Dinero.mostrar(icbper))]),
                  Row(children: [
                    Text('Total', style: t.textTheme.titleLarge),
                    const Spacer(),
                    Text(Dinero.mostrar(totalDe(carrito)), style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => cobrar(context, ref),
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Cobrar'),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }
}
