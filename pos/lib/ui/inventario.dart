import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';

final _fmtFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');

class PantallaInventario extends ConsumerStatefulWidget {
  const PantallaInventario({super.key});

  @override
  ConsumerState<PantallaInventario> createState() => _PantallaInventarioState();
}

class _PantallaInventarioState extends ConsumerState<PantallaInventario> {
  final _buscar = TextEditingController();
  String _tab = 'stock';
  String _q = '';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _skus = const [];
  String? _skuIdKardex;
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
    final api = ref.read(apiProvider);
    try {
      if (_tab == 'kardex') {
        if (_skus.isEmpty) {
          final skusRes = await api.get('/skus', query: {'limit': 100});
          _skus = (skusRes['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
          _skuIdKardex ??= _skus.isNotEmpty ? '${_skus.first['id']}' : null;
        }
        if (_skuIdKardex == null) {
          if (!mounted) return;
          setState(() {
            _items = const [];
            _cargando = false;
          });
          return;
        }
        final r = await api.get('/inventario/kardex', query: {'sku_id': _skuIdKardex, 'limit': 50});
        if (!mounted) return;
        setState(() {
          _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
          _cargando = false;
        });
        return;
      }
      final ruta = switch (_tab) {
        'stock' => '/inventario/stock',
        'reposicion' => '/inventario/reposicion',
        'lotes' => '/inventario/lotes-por-vencer',
        'ajustes' => '/inventario/ajustes',
        'transferencias' => '/inventario/transferencias',
        'compras' => '/compras',
        _ => '/inventario/stock',
      };
      final r = await api.get(ruta, query: {if (_q.isNotEmpty && _tab == 'stock') 'q': _q, 'limit': 50});
      if (!mounted) return;
      setState(() {
        _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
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

  Future<void> _operarTransferencia(String id, String accion) async {
    try {
      await ref.read(apiProvider).post('/inventario/transferencias/$id/$accion', {});
      if (mounted) {
        avisar(context, accion == 'despachar' ? 'Transferencia despachada' : 'Transferencia recibida');
        _cargar();
      }
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('inventario.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a inventario'));
    }

    final p = context.paleta;
    final tabs = [
      ('stock', 'Stock'),
      ('kardex', 'Kardex'),
      ('reposicion', 'Por reponer'),
      ('lotes', 'Lotes por vencer'),
      ('ajustes', 'Ajustes'),
      ('transferencias', 'Transferencias'),
      if (s.puede('compras.ver')) ('compras', 'Compras'),
    ];

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Inventario',
              descripcion: 'Stock por variante, Kardex, lotes, transferencias y compras en ${s.sucursal}',
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in tabs)
                  ChoiceChip(
                    label: Text(t.$2),
                    selected: _tab == t.$1,
                    onSelected: (_) {
                      setState(() => _tab = t.$1);
                      _cargar();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Inventario completo requiere conexión con el servidor.', tono: TonoInsignia.ambar)
            else
              TarjetaCultura(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_tab == 'stock') ...[
                      TextField(
                        controller: _buscar,
                        onSubmitted: (v) {
                          _q = v.trim();
                          _cargar();
                        },
                        decoration: InputDecoration(
                          hintText: 'Buscar SKU o producto…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: () {
                              _q = _buscar.text.trim();
                              _cargar();
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_tab == 'kardex') ...[
                      if (_skus.isNotEmpty)
                        DropdownButtonFormField<String>(
                          key: ValueKey(_skuIdKardex),
                          isExpanded: true,
                          initialValue: _skus.any((k) => '${k['id']}' == _skuIdKardex) ? _skuIdKardex : '${_skus.first['id']}',
                          decoration: const InputDecoration(labelText: 'SKU para consultar Kardex'),
                          items: [
                            for (final k in _skus)
                              DropdownMenuItem(value: '${k['id']}', child: Text('${k['codigo'] ?? ''} · ${k['nombre'] ?? ''}', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) {
                            setState(() => _skuIdKardex = v);
                            _cargar();
                          },
                        )
                      else
                        const Text('No hay SKUs registrados.'),
                      const SizedBox(height: 12),
                    ],
                    if (_cargando)
                      const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                    else if (_items.isEmpty)
                      const EstadoVacio(texto: 'Sin movimientos o registros en esta vista')
                    else
                      for (final it in _items) ...[
                        _fila(context, s, it),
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

  Widget _fila(BuildContext context, Sesion s, Map<String, dynamic> it) {
    final p = context.paleta;
    switch (_tab) {
      case 'stock':
        final est = '${it['estado_stock'] ?? ''}';
        return ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: it['sku_id'] == null
              ? null
              : () {
                  setState(() {
                    _skuIdKardex = '${it['sku_id']}';
                    _tab = 'kardex';
                  });
                  _cargar();
                },
          title: Text('${it['producto'] ?? ''}${it['variante'] != null ? ' · ${it['variante']}' : ''}'),
          subtitle: Text('SKU: ${it['sku'] ?? '—'} · Mín: ${it['stock_minimo'] ?? 0}'),
          trailing: InsigniaCultura(
            texto: '${it['disponible'] ?? 0}',
            tono: est == 'SIN_STOCK' ? TonoInsignia.rojo : est == 'BAJO' ? TonoInsignia.ambar : TonoInsignia.verde,
          ),
        );
      case 'kardex':
        final fechaRaw = DateTime.tryParse('${it['fecha'] ?? ''}');
        final fechaTxt = fechaRaw != null ? _fmtFechaHora.format(fechaRaw.toLocal()) : '${it['fecha'] ?? ''}';
        final entrada = double.tryParse('${it['entrada'] ?? 0}') ?? 0;
        final salida = double.tryParse('${it['salida'] ?? 0}') ?? 0;
        final deltaTxt = entrada > 0 ? '+${it['entrada']}' : '-${it['salida'] ?? 0}';
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${it['tipo'] ?? ''}${it['lote'] != null ? ' · Lote ${it['lote']}' : ''}'),
          subtitle: Text('$fechaTxt${it['usuario'] != null ? ' · ${it['usuario']}' : ''}'),
          trailing: Text(
            '$deltaTxt · Saldo: ${it['saldo_cantidad'] ?? 0}',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: entrada > 0 ? p.verdeTexto : (salida > 0 ? p.rojoTexto : p.tinta),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
      case 'reposicion':
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${it['nombre'] ?? ''}'),
          subtitle: Text('${it['sku'] ?? ''} · Actual ${it['cantidad']} / Mín ${it['stock_minimo']}'),
          trailing: InsigniaCultura(texto: 'Pedir ${it['cantidad_sugerida']}', tono: TonoInsignia.ambar),
        );
      case 'lotes':
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${it['nombre'] ?? ''} · Lote ${it['lote'] ?? ''}'),
          subtitle: Text('Vence: ${it['fecha_vencimiento']} · ${it['dias_restantes']} días · Cant: ${it['cantidad']}'),
          trailing: InsigniaCultura(
            texto: '${it['estado']}',
            tono: it['estado'] == 'VENCIDO' ? TonoInsignia.rojo : TonoInsignia.ambar,
          ),
        );
      case 'ajustes':
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('AJ-${it['numero'] ?? ''} · ${it['tipo'] ?? ''}'),
          subtitle: Text('${it['motivo'] ?? it['usuario'] ?? ''}'),
          trailing: InsigniaCultura(texto: '${it['estado'] ?? ''}', tono: it['estado'] == 'APLICADO' ? TonoInsignia.verde : TonoInsignia.gris),
        );
      case 'transferencias':
        final est = '${it['estado'] ?? ''}';
        final orig = (it['sucursal_origen'] as Map?)?['id'];
        final dest = (it['sucursal_destino'] as Map?)?['id'];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('TR-${it['numero'] ?? ''} · ${(it['sucursal_origen'] as Map?)?['nombre'] ?? ''} → ${(it['sucursal_destino'] as Map?)?['nombre'] ?? ''}'),
          subtitle: Text('Estado: $est'),
          trailing: est == 'BORRADOR' && orig == s.sucursalId && s.puede('inventario.transferir')
              ? OutlinedButton(onPressed: () => _operarTransferencia('${it['id']}', 'despachar'), child: const Text('Despachar'))
              : est == 'EN_TRANSITO' && dest == s.sucursalId && s.puede('inventario.recibir')
                  ? FilledButton(onPressed: () => _operarTransferencia('${it['id']}', 'recibir'), child: const Text('Recibir'))
                  : InsigniaCultura(texto: est, tono: est == 'RECIBIDA' ? TonoInsignia.verde : TonoInsignia.azul),
        );
      case 'compras':
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${it['tipo_documento'] ?? ''} ${(it['serie'] ?? '')}-${(it['numero'] ?? '')}'),
          subtitle: Text('${(it['proveedor'] as Map?)?['nombre'] ?? 'Sin proveedor'} · ${it['fecha_emision'] ?? ''}'),
          trailing: Text(
            Dinero.mostrar(Dinero.leer(it['total']) ?? 0),
            style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
