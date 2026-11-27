import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'tema.dart';

class ModuloDestino {
  const ModuloDestino(this.id, this.titulo, this.subtitulo, this.icono);
  final String id, titulo, subtitulo;
  final IconData icono;
}

Future<void> abrirBuscadorGlobal(
  BuildContext context,
  WidgetRef ref, {
  required List<ModuloDestino> modulos,
  required void Function(String moduloId) alElegirModulo,
  required void Function(ItemCatalogo item) alElegirProducto,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _DialogoBuscador(
      modulos: modulos,
      alElegirModulo: alElegirModulo,
      alElegirProducto: alElegirProducto,
    ),
  );
}

class _DialogoBuscador extends ConsumerStatefulWidget {
  const _DialogoBuscador({
    required this.modulos,
    required this.alElegirModulo,
    required this.alElegirProducto,
  });

  final List<ModuloDestino> modulos;
  final void Function(String moduloId) alElegirModulo;
  final void Function(ItemCatalogo item) alElegirProducto;

  @override
  ConsumerState<_DialogoBuscador> createState() => _DialogoBuscadorState();
}

class _DialogoBuscadorState extends ConsumerState<_DialogoBuscador> {
  final _ctrl = TextEditingController();
  String _q = '';
  List<ItemCatalogo> _productos = const [];
  List<Map<String, dynamic>> _clientes = const [];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _buscar(String v) async {
    setState(() => _q = v.trim());
    if (_q.length < 2) {
      setState(() {
        _productos = const [];
        _clientes = const [];
      });
      return;
    }
    final db = ref.read(baseLocalProvider);
    final prods = await db.buscar(_q, limite: 6);
    final clis = await db.clientesLocales(_q, limite: 5);
    if (!mounted) return;
    setState(() {
      _productos = prods;
      _clientes = clis;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final mods = widget.modulos.where((m) {
      if (_q.isEmpty) return true;
      final lq = _q.toLowerCase();
      return m.titulo.toLowerCase().contains(lq) || m.subtitulo.toLowerCase().contains(lq);
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                onChanged: _buscar,
                decoration: InputDecoration(
                  hintText: 'Buscar módulo, producto o cliente…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: p.borde),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                shrinkWrap: true,
                children: [
                  if (mods.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Text('MÓDULOS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.tenue)),
                    ),
                    for (final m in mods.take(6))
                      ListTile(
                        dense: true,
                        leading: Icon(m.icono, color: p.marca, size: 20),
                        title: Text(m.titulo),
                        subtitle: Text(m.subtitulo, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          Navigator.pop(context);
                          widget.alElegirModulo(m.id);
                        },
                      ),
                  ],
                  if (_productos.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Text('PRODUCTOS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.tenue)),
                    ),
                    for (final item in _productos)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.inventory_2_outlined, color: p.tenue, size: 20),
                        title: Text(item.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Text(Dinero.mostrar(item.precio), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                        onTap: () {
                          Navigator.pop(context);
                          widget.alElegirProducto(item);
                        },
                      ),
                  ],
                  if (_clientes.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Text('CLIENTES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.tenue)),
                    ),
                    for (final c in _clientes)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.person_outline, color: p.tenue, size: 20),
                        title: Text('${c['nombre_razon_social'] ?? ''}'),
                        subtitle: c['numero_documento'] != null ? Text('${c['numero_documento']}') : null,
                        onTap: () {
                          Navigator.pop(context);
                          widget.alElegirModulo('clientes');
                        },
                      ),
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
