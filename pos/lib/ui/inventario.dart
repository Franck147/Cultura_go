import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';
import '../nucleo/fechas.dart';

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
  bool _todasSucursales = false;
  bool _soloConStock = false;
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
      if (_tab == 'stock' && _todasSucursales) {
        final r = await api.get(
          '/inventario/stock-global',
          sinSucursal: true,
          query: {
            if (_q.isNotEmpty) 'q': _q,
            if (_soloConStock) 'solo_con_stock': 'true',
            'limit': 60,
          },
        );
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
      var data = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      if (_tab == 'stock' && _soloConStock) {
        data = data.where((x) => (double.tryParse('${x['disponible'] ?? 0}') ?? 0) > 0).toList();
      }
      setState(() {
        _items = data;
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

  Future<void> _abrirNuevoAjuste(Sesion s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoNuevoAjuste(api: ref.read(apiProvider), sesion: s),
    );
    if (ok == true && mounted) _cargar();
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
              acciones: [
                if (s.puede('inventario.ajustar'))
                  FilledButton.icon(
                    onPressed: _offline ? null : () => _abrirNuevoAjuste(s),
                    icon: const Icon(Icons.tune, size: 17),
                    label: const Text('Nuevo ajuste'),
                  ),
              ],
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
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SegmentedButton<bool>(
                            segments: [
                              ButtonSegment(value: false, icon: const Icon(Icons.store_outlined, size: 16), label: Text(s.sucursal)),
                              const ButtonSegment(value: true, icon: Icon(Icons.domain_outlined, size: 16), label: Text('Todas las sucursales')),
                            ],
                            selected: {_todasSucursales},
                            onSelectionChanged: (sel) {
                              setState(() => _todasSucursales = sel.first);
                              _cargar();
                            },
                          ),
                          FilterChip(
                            label: const Text('Solo con stock'),
                            selected: _soloConStock,
                            onSelected: (v) {
                              setState(() => _soloConStock = v);
                              _cargar();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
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
                      const EsqueletoLista()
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
    final api = ref.read(apiProvider);
    switch (_tab) {
      case 'stock':
        final puedeAjustar = s.puede('inventario.ajustar');
        Future<void> verPorSucursal() async {
          final pid = '${it['producto_id'] ?? ''}';
          if (pid.isNotEmpty) {
            final cambio = await DialogoStockSucursales.abrir(
              context,
              api: api,
              productoId: pid,
              nombreInicial: '${it['producto'] ?? ''}',
              puedeAjustar: puedeAjustar,
              sucursalActivaId: s.sucursalId,
              alVerKardex: (skuId, _) {
                setState(() {
                  _skuIdKardex = skuId;
                  _tab = 'kardex';
                });
                _cargar();
              },
            );
            if (cambio == true && mounted) _cargar();
          } else if (it['sku_id'] != null) {
            setState(() {
              _skuIdKardex = '${it['sku_id']}';
              _tab = 'kardex';
            });
            _cargar();
          }
        }

        if (_todasSucursales) {
          final est = '${it['estado_global'] ?? ''}';
          final porSuc = (it['por_sucursal'] as List<dynamic>? ?? const []).whereType<Map>().toList();
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 6),
            onTap: verPorSucursal,
            leading: ImagenRed(api: api, url: it['imagen_url'] as String?, tamano: 44),
            title: Text('${it['producto'] ?? ''}${it['variante'] != null ? ' · ${it['variante']}' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SKU: ${it['sku'] ?? '—'} · Mín. total: ${it['stock_minimo_total'] ?? 0}'),
                if (porSuc.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final suc in porSuc)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: p.superficieAlt,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: p.borde),
                          ),
                          child: Text(
                            '${suc['sucursal']}: ${suc['disponible'] ?? 0}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: '${suc['estado_stock']}' == 'SIN_STOCK'
                                  ? p.rojoTexto
                                  : '${suc['estado_stock']}' == 'BAJO'
                                      ? p.ambarTexto
                                      : p.tinta,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: puedeAjustar ? 'Actualizar stock por sucursal' : 'Ver stock por sucursal',
                  icon: const Icon(Icons.warehouse_outlined, size: 19),
                  onPressed: verPorSucursal,
                ),
                InsigniaCultura(
                  texto: 'Total: ${it['total_disponible'] ?? 0}',
                  tono: (est == 'SIN_STOCK' || est == 'AGOTADO') ? TonoInsignia.rojo : est == 'BAJO' ? TonoInsignia.ambar : TonoInsignia.verde,
                ),
              ],
            ),
          );
        }

        final est = '${it['estado_stock'] ?? ''}';
        return ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: verPorSucursal,
          title: Text('${it['producto'] ?? ''}${it['variante'] != null ? ' · ${it['variante']}' : ''}'),
          subtitle: Text(
            'SKU: ${it['sku'] ?? '—'} · Mín: ${it['stock_minimo'] ?? 0} · '
            '${puedeAjustar ? 'Toca para actualizar stock por sucursal' : 'Toca para ver todas las sucursales'}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: puedeAjustar ? 'Actualizar stock por sucursal' : 'Ver stock por sucursal',
                icon: const Icon(Icons.warehouse_outlined, size: 19),
                onPressed: verPorSucursal,
              ),
              InsigniaCultura(
                texto: '${it['disponible'] ?? 0}',
                tono: est == 'SIN_STOCK' ? TonoInsignia.rojo : est == 'BAJO' ? TonoInsignia.ambar : TonoInsignia.verde,
              ),
            ],
          ),
        );
      case 'kardex':
        final fechaRaw = DateTime.tryParse('${it['fecha'] ?? ''}');
        final fechaTxt = fechaRaw != null ? _fmtFechaHora.format(fechaRaw.enLima) : '${it['fecha'] ?? ''}';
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

class _LineaAjuste {
  _LineaAjuste({required this.item})
      : valor = TextEditingController(),
        lote = TextEditingController();

  final Map<String, dynamic> item;
  final TextEditingController valor;
  final TextEditingController lote;

  void dispose() {
    valor.dispose();
    lote.dispose();
  }
}

class _DialogoNuevoAjuste extends StatefulWidget {
  const _DialogoNuevoAjuste({required this.api, required this.sesion});

  final Api api;
  final Sesion sesion;

  @override
  State<_DialogoNuevoAjuste> createState() => _DialogoNuevoAjusteState();
}

class _DialogoNuevoAjusteState extends State<_DialogoNuevoAjuste> {
  static const _tipos = [
    ('CONTEO_FISICO', 'Conteo físico', 'Escribe lo que contaste; el sistema calcula la diferencia'),
    ('AJUSTE', 'Ajuste manual', 'Positivo entra, negativo sale'),
    ('MERMA', 'Merma / daño', 'Unidades que salen del stock'),
    ('VENCIMIENTO', 'Vencimiento', 'Unidades vencidas que se retiran'),
    ('CONSUMO_INTERNO', 'Consumo interno', 'Muestras, degustaciones, uso de la tienda'),
  ];

  late String _sucursalId;
  late final List<Map<String, dynamic>> _sucursales;
  String _tipo = 'CONTEO_FISICO';
  final _motivo = TextEditingController();
  final _buscar = TextEditingController();
  final List<_LineaAjuste> _lineas = [];

  Timer? _debounce;
  bool _buscando = false;
  List<Map<String, dynamic>> _resultados = const [];
  bool _enviando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sucursales = widget.sesion.sucursales.where((s) => s['activo'] != false).toList();
    _sucursalId = widget.sesion.sucursalId.isNotEmpty
        ? widget.sesion.sucursalId
        : (_sucursales.isNotEmpty ? '${_sucursales.first['id']}' : '');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _motivo.dispose();
    _buscar.dispose();
    for (final l in _lineas) {
      l.dispose();
    }
    super.dispose();
  }

  bool get _soloSalida => _tipo == 'MERMA' || _tipo == 'VENCIMIENTO' || _tipo == 'CONSUMO_INTERNO';

  void _alBuscar(String txt) {
    _debounce?.cancel();
    final q = txt.trim();
    if (q.length < 2) {
      setState(() {
        _resultados = const [];
        _buscando = false;
      });
      return;
    }
    setState(() => _buscando = true);
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final r = await widget.api.get(
          '/inventario/stock',
          sucursal: _sucursalId,
          query: {'q': q, 'limit': 8},
        );
        if (!mounted) return;
        final lista = (r['data'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .where((x) => x['sku_id'] != null)
            .toList();
        setState(() {
          _resultados = lista;
          _buscando = false;
        });
      } catch (_) {
        if (mounted) setState(() => _buscando = false);
      }
    });
  }

  void _agregarLinea(Map<String, dynamic> item) {
    final skuId = '${item['sku_id']}';
    if (_lineas.any((l) => '${l.item['sku_id']}' == skuId)) return;
    setState(() {
      _lineas.add(_LineaAjuste(item: item));
      _buscar.clear();
      _resultados = const [];
      _error = null;
    });
  }

  String _fmtCant(double v) {
    final r = (v * 1000).round() / 1000;
    var s = r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(3);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  Future<void> _enviar() async {
    if (_lineas.isEmpty) {
      setState(() => _error = 'Agrega al menos un producto.');
      return;
    }
    final detalles = <Map<String, dynamic>>[];
    for (final l in _lineas) {
      final raw = l.valor.text.trim().replaceAll(',', '.');
      final n = double.tryParse(raw);
      if (n == null || !n.isFinite) {
        setState(() => _error = 'Ingresa una cantidad válida para ${l.item['producto'] ?? 'el SKU'}.');
        return;
      }
      final loteTxt = l.lote.text.trim();
      final loteObj = loteTxt.isNotEmpty ? {'codigo': loteTxt} : null;
      if (_tipo == 'CONTEO_FISICO') {
        if (n < 0) {
          setState(() => _error = 'La cantidad contada no puede ser negativa.');
          return;
        }
        detalles.add({
          'sku_id': '${l.item['sku_id']}',
          'cantidad_fisica': _fmtCant(n),
          'lote': ?loteObj,
        });
      } else {
        final mag = n.abs();
        if (mag == 0) {
          setState(() => _error = 'La diferencia no puede ser 0.');
          return;
        }
        final esNeg = _soloSalida || raw.startsWith('-');
        detalles.add({
          'sku_id': '${l.item['sku_id']}',
          'diferencia': esNeg ? '-${_fmtCant(mag)}' : _fmtCant(mag),
          'lote': ?loteObj,
        });
      }
    }

    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final res = await widget.api.post(
        '/inventario/ajustes',
        {
          'id': const Uuid().v7(),
          'tipo': _tipo,
          if (_motivo.text.trim().isNotEmpty) 'motivo': _motivo.text.trim(),
          'aplicar': true,
          'detalles': detalles,
        },
        sucursal: _sucursalId,
      );
      if (!mounted) return;
      avisar(context, 'Ajuste AJ-${res['numero'] ?? ''} aplicado');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = ErrorApi.de(e).mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final infoTipo = _tipos.firstWhere((t) => t.$1 == _tipo);

    return DialogoCultura(
      maxAncho: 720,
      titulo: 'Ajuste de inventario',
      subtitulo: 'Las cantidades van en la unidad base del SKU (p. ej. servicios/scoops)',
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (_sucursales.isNotEmpty)
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(_sucursalId),
                    initialValue: _sucursales.any((s) => '${s['id']}' == _sucursalId)
                        ? _sucursalId
                        : '${_sucursales.first['id']}',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sucursal'),
                    items: [
                      for (final s in _sucursales)
                        DropdownMenuItem(
                          value: '${s['id']}',
                          child: Text(
                            '${s['nombre']}${s['id'] == widget.sesion.sucursalId ? ' (actual)' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null || v == _sucursalId) return;
                      setState(() {
                        _sucursalId = v;
                        for (final l in _lineas) {
                          l.dispose();
                        }
                        _lineas.clear();
                        _resultados = const [];
                        _buscar.clear();
                        _error = null;
                      });
                    },
                  ),
                ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  initialValue: _tipo,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: 'Tipo', helperText: infoTipo.$3, helperMaxLines: 2),
                  items: [
                    for (final t in _tipos) DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                  ],
                  onChanged: (v) => setState(() => _tipo = v ?? 'CONTEO_FISICO'),
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _motivo,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Motivo (opcional)', counterText: ''),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _buscar,
            onChanged: _alBuscar,
            decoration: InputDecoration(
              labelText: 'Buscar producto o SKU',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _buscando
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
          ),
          if (_resultados.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: p.superficieAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.borde),
              ),
              child: Column(
                children: [
                  for (final r in _resultados)
                    ListTile(
                      dense: true,
                      onTap: () => _agregarLinea(r),
                      title: Text('${r['producto'] ?? ''}${r['variante'] != null ? ' · ${r['variante']}' : ''}'),
                      subtitle: Text('SKU: ${r['sku'] ?? '—'}'),
                      trailing: Text('${r['disponible'] ?? 0} und.', style: TextStyle(fontSize: 12, color: p.tenue)),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (_lineas.isNotEmpty)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.borde),
              ),
              child: Column(
                children: [
                  for (final (i, l) in _lineas.indexed)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        border: i == _lineas.length - 1 ? null : Border(bottom: BorderSide(color: p.borde)),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 240,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${l.item['producto'] ?? ''}${l.item['variante'] != null ? ' · ${l.item['variante']}' : ''}',
                                  style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta),
                                ),
                                Text(
                                  'SKU: ${l.item['sku'] ?? '—'} · En sistema: ${l.item['cantidad_base'] ?? l.item['disponible'] ?? 0}',
                                  style: TextStyle(fontSize: 11.5, color: p.tenue),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              controller: l.valor,
                              textAlign: TextAlign.right,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: true,
                                signed: _tipo == 'AJUSTE',
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: _tipo == 'CONTEO_FISICO'
                                    ? 'Contado'
                                    : _soloSalida
                                        ? 'Sale'
                                        : 'Diferencia (±)',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              controller: l.lote,
                              maxLength: 40,
                              decoration: const InputDecoration(isDense: true, labelText: 'Lote (opcional)', counterText: ''),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Quitar línea',
                            onPressed: () {
                              setState(() {
                                final removida = _lineas.removeAt(i);
                                removida.dispose();
                              });
                            },
                            icon: Icon(Icons.delete_outline, size: 19, color: p.rojoTexto),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            BannerAviso(texto: _error!, tono: TonoInsignia.rojo, icono: Icons.error_outline),
          ],
        ],
      ),
      acciones: [
        TextButton(onPressed: _enviando ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _enviando ? null : _enviar,
          child: Text(_enviando ? 'Aplicando…' : 'Aplicar ajuste'),
        ),
      ],
    );
  }
}
