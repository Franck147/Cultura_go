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

/// Línea de productos preparados que administra la pantalla.
enum LineaPreparado {
  combo('Combos', 'combo', Icons.inventory_2_outlined),
  batido('Batidos', 'batido', Icons.local_drink_outlined),
  postre('Postres', 'postre', Icons.cake_outlined),
  insumo('Insumos', 'insumo', Icons.grass_outlined);

  const LineaPreparado(this.titulo, this.singular, this.icono);
  final String titulo, singular;
  final IconData icono;

  /// Filtro del listado (GET /productos).
  Map<String, dynamic> get filtro => switch (this) {
        LineaPreparado.combo => {'linea': 'GENERAL', 'tipo': 'COMBO'},
        LineaPreparado.batido => {'linea': 'BATIDO'},
        LineaPreparado.postre => {'linea': 'POSTRE'},
        LineaPreparado.insumo => {'linea': 'INSUMO'},
      };

  String get descripcion => switch (this) {
        LineaPreparado.combo => 'Packs de productos a precio especial: al venderlos se descuenta el stock de cada producto',
        LineaPreparado.batido => 'Recetas con cantidades exactas: al vender un batido se descuentan sus ingredientes',
        LineaPreparado.postre => 'Recetas por tanda: registra lo que preparas y el stock se actualiza solo',
        LineaPreparado.insumo => 'Ingredientes de batidos y postres en g, ml o scoops. No aparecen en el punto de venta',
      };
}

String unidadCorta(String? u) => switch (u) {
      'G' => 'g',
      'KG' => 'kg',
      'ML' => 'ml',
      'L' => 'L',
      'SRV' => 'scoop',
      'PAQ' => 'paq.',
      _ => 'und.',
    };

/// "240.000" → "240"; "0.500" → "0.5".
String cantidadTexto(Object? v) {
  final n = double.tryParse('$v') ?? 0;
  return NumberFormat('#,##0.###', 'en_US').format(n);
}

double _num(Object? v) => double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;

String _soles(double v) => Dinero.mostrar((v * 100).round());

/// Datos de una variante del catálogo para mostrar ingredientes y estimar costos.
class InfoVariante {
  const InfoVariante({required this.nombre, required this.unidad, required this.precio, this.costo});
  final String nombre, unidad;
  final double precio;
  final double? costo;
}

String _nombreVariante(Map<String, dynamic> p, Map<String, dynamic> v) {
  final nv = '${v['nombre'] ?? ''}';
  return nv.isEmpty || nv == 'Principal' ? '${p['nombre']}' : '${p['nombre']} · $nv';
}

double? costoReceta(List<Map<String, dynamic>> items, Map<String, InfoVariante> mapa) {
  var total = 0.0;
  for (final it in items) {
    final info = mapa['${it['variante_id']}'];
    if (info?.costo == null) return null;
    total += info!.costo! * _num(it['cantidad']);
  }
  return total;
}

double? margen(double precio, double? costo) => costo == null || precio <= 0 ? null : ((precio - costo) / precio * 1000).round() / 10;

class PantallaPreparados extends ConsumerStatefulWidget {
  const PantallaPreparados({super.key, required this.linea});
  final LineaPreparado linea;

  @override
  ConsumerState<PantallaPreparados> createState() => _PantallaPreparadosState();
}

class _PantallaPreparadosState extends ConsumerState<PantallaPreparados> {
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _producciones = const [];
  Map<String, InfoVariante> _mapa = const {};
  String? _sucursalCargada;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  @override
  void didUpdateWidget(covariant PantallaPreparados old) {
    super.didUpdateWidget(old);
    if (old.linea != widget.linea) Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    _sucursalCargada = ref.read(sesionActivaProvider).sucursalId;
    setState(() {
      _cargando = true;
      _offline = false;
    });
    final api = ref.read(apiProvider);
    try {
      final lista = await api.get('/productos', query: {...widget.linea.filtro, 'limit': 200});
      final mapa = <String, InfoVariante>{};
      String? cursor;
      for (var i = 0; i < 10; i++) {
        final pag = await api.get('/productos', query: {'limit': 200, 'cursor': ?cursor});
        for (final p in (pag['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
          for (final v in (p['variantes'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
            mapa['${v['id']}'] = InfoVariante(
              nombre: _nombreVariante(p, v),
              unidad: '${p['unidad_medida'] ?? 'UND'}',
              precio: _num(v['precio_sucursal'] ?? v['precio_venta']),
              costo: v['costo_referencial'] == null ? null : _num(v['costo_referencial']),
            );
          }
        }
        cursor = pag['next_cursor'] as String?;
        if (cursor == null) break;
      }
      List<Map<String, dynamic>> prods = const [];
      if (widget.linea == LineaPreparado.postre && ref.read(sesionActivaProvider).puede('inventario.ver')) {
        final r = await api.get('/producciones', query: {'limit': 20});
        prods = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      }
      if (!mounted) return;
      setState(() {
        _items = (lista['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _mapa = mapa;
        _producciones = prods;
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

  Future<void> _abrirFormulario([Map<String, dynamic>? producto]) async {
    final ok = widget.linea == LineaPreparado.insumo
        ? await showDialog<bool>(context: context, builder: (_) => const _DialogoInsumo())
        : await showDialog<bool>(context: context, builder: (_) => _DialogoPreparado(linea: widget.linea, producto: producto, mapa: _mapa));
    if (ok == true) _cargar();
  }

  Future<void> _producir(Map<String, dynamic> producto) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogoProduccion(producto: producto, mapa: _mapa));
    if (ok == true) _cargar();
  }

  void _verReceta(Map<String, dynamic> producto) {
    final v = (producto['variantes'] as List<dynamic>).first as Map<String, dynamic>;
    final items = ((widget.linea == LineaPreparado.postre ? v['receta'] : v['componentes']) as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Receta · ${producto['nombre']}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.linea == LineaPreparado.postre) Text('Rinde ${cantidadTexto(producto['rendimiento'])} unidades por tanda.'),
                const SizedBox(height: 10),
                const Text('INGREDIENTES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                const SizedBox(height: 4),
                _ListaIngredientes(items: items, mapa: _mapa),
                if ('${producto['preparacion'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text('PREPARACIÓN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                  const SizedBox(height: 4),
                  Text('${producto['preparacion']}', style: const TextStyle(height: 1.45)),
                ],
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cerrar'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('productos.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso al catálogo'));
    }
    final l = widget.linea;
    final puedeCrear = s.puede('productos.crear');

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: l.titulo,
              descripcion: l.descripcion,
              acciones: [
                if (puedeCrear)
                  FilledButton.icon(onPressed: _offline ? null : _abrirFormulario, icon: const Icon(Icons.add, size: 17), label: Text('Nuevo ${l.singular}')),
              ],
            ),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Esta sección requiere conexión con el servidor.', tono: TonoInsignia.ambar)
            else if (_cargando)
              const EsqueletoLista()
            else if (_items.isEmpty)
              TarjetaCultura(
                child: EstadoVacio(
                  icono: l.icono,
                  titulo: switch (l) {
                    LineaPreparado.combo => 'Arma tu primer combo',
                    LineaPreparado.batido => 'Crea la receta de tu primer batido',
                    LineaPreparado.postre => 'Registra tu primer postre',
                    LineaPreparado.insumo => 'Registra tus insumos',
                  },
                  texto: switch (l) {
                    LineaPreparado.combo => 'Junta productos (por ejemplo creatina + proteína) con un precio especial.',
                    LineaPreparado.batido => 'Primero registra los insumos (frutos secos en g, leche en ml…) y luego arma la receta.',
                    LineaPreparado.postre => 'Define su receta por tanda (por ejemplo 12 alfajores) y registra cada producción.',
                    LineaPreparado.insumo => 'Por ejemplo almendras en gramos, leche en ml o proteína por scoop.',
                  },
                  accion: puedeCrear
                      ? FilledButton.icon(onPressed: _abrirFormulario, icon: const Icon(Icons.add, size: 17), label: Text('Nuevo ${l.singular}'))
                      : null,
                ),
              )
            else if (l == LineaPreparado.insumo)
              _TablaInsumos(items: _items, verCostos: s.puede('productos.ver_costos'))
            else
              LayoutBuilder(builder: (_, box) {
                final cols = box.maxWidth >= 1100 ? 3 : box.maxWidth >= 680 ? 2 : 1;
                final ancho = (box.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final p in _items)
                      SizedBox(
                        width: ancho,
                        child: _TarjetaPreparado(
                          linea: l,
                          producto: p,
                          mapa: _mapa,
                          alEditar: s.puede('productos.editar') ? () => _abrirFormulario(p) : null,
                          alVerReceta: l == LineaPreparado.combo ? null : () => _verReceta(p),
                          alProducir: l == LineaPreparado.postre && s.puede('inventario.ajustar') ? () => _producir(p) : null,
                        ),
                      ),
                  ],
                );
              }),
            if (l == LineaPreparado.postre && !_cargando && !_offline && s.puede('inventario.ver')) ...[
              const SizedBox(height: 16),
              TarjetaCultura(
                titulo: 'Producciones recientes',
                child: _producciones.isEmpty
                    ? const EstadoVacio(texto: 'Aún no se registran producciones en esta sucursal', icono: Icons.soup_kitchen_outlined)
                    : Column(
                        children: [
                          for (final x in _producciones)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.soup_kitchen_outlined),
                              title: Text('${cantidadTexto(x['cantidad'])} × ${x['producto']}'),
                              subtitle: Text(
                                '${DateFormat('dd/MM/yyyy HH:mm', 'es_PE').format(DateTime.parse('${x['fecha']}').toLocal())} · ${x['usuario']}'
                                '${x['observacion'] != null ? ' · ${x['observacion']}' : ''}',
                              ),
                              trailing: x['costo_unitario'] == null ? null : Text('${_soles(_num(x['costo_unitario']))} c/u'),
                            ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ListaIngredientes extends StatelessWidget {
  const _ListaIngredientes({required this.items, required this.mapa});
  final List<Map<String, dynamic>> items;
  final Map<String, InfoVariante> mapa;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Column(
      children: [
        for (final c in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(child: Text('${c['descripcion']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.tinta))),
              Text('${cantidadTexto(c['cantidad'])} ${unidadCorta(mapa['${c['variante_id']}']?.unidad)}', style: TextStyle(color: p.tenue)),
            ]),
          ),
      ],
    );
  }
}

class _TarjetaPreparado extends StatelessWidget {
  const _TarjetaPreparado({
    required this.linea,
    required this.producto,
    required this.mapa,
    this.alEditar,
    this.alVerReceta,
    this.alProducir,
  });
  final LineaPreparado linea;
  final Map<String, dynamic> producto;
  final Map<String, InfoVariante> mapa;
  final VoidCallback? alEditar, alVerReceta, alProducir;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final v = (producto['variantes'] as List<dynamic>).first as Map<String, dynamic>;
    final esPostre = linea == LineaPreparado.postre;
    final items = ((esPostre ? v['receta'] : v['componentes']) as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final precio = _num(v['precio_sucursal'] ?? v['precio_venta']);
    final disponible = _num((v['stock'] as Map?)?['disponible']);
    final rendimiento = _num(producto['rendimiento']) <= 0 ? 1.0 : _num(producto['rendimiento']);
    final costoTanda = costoReceta(items, mapa);
    final costo = costoTanda == null ? null : (esPostre ? costoTanda / rendimiento : costoTanda);
    final m = margen(precio, costo);
    final normal = linea == LineaPreparado.combo
        ? items.fold<double>(0, (s, c) => s + (mapa['${c['variante_id']}']?.precio ?? 0) * _num(c['cantidad']))
        : 0.0;
    final activo = producto['activo'] != false;

    final (textoStock, tono) = !activo
        ? ('Inactivo', TonoInsignia.gris)
        : switch (linea) {
            LineaPreparado.batido => disponible <= 0
                ? ('Faltan insumos', TonoInsignia.rojo)
                : ('Alcanza para ${cantidadTexto(disponible)}', disponible < 5 ? TonoInsignia.ambar : TonoInsignia.verde),
            LineaPreparado.postre => ('${cantidadTexto(disponible)} en stock', disponible <= 0 ? TonoInsignia.rojo : TonoInsignia.verde),
            _ => disponible <= 0 ? ('Sin stock', TonoInsignia.rojo) : ('${cantidadTexto(disponible)} disp.', TonoInsignia.verde),
          };

    return TarjetaCultura(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${producto['nombre']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.tinta)),
                    if (esPostre) Text('Receta para ${cantidadTexto(producto['rendimiento'])} unidades', style: TextStyle(fontSize: 12, color: p.tenue)),
                  ],
                ),
              ),
              InsigniaCultura(texto: textoStock, tono: tono),
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Text('Sin receta: edítalo y agrega sus ingredientes.', style: TextStyle(color: p.rojoTexto, fontSize: 13))
          else
            _ListaIngredientes(items: items, mapa: mapa),
          const Divider(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_soles(precio), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: p.marca)),
                    if (normal > precio)
                      Text('Normal ${_soles(normal)} · ahorra ${_soles(normal - precio)}', style: TextStyle(fontSize: 12, color: p.verdeTexto))
                    else if (costo != null)
                      Text('Costo ${_soles(costo)}${esPostre ? ' c/u' : ''}${m != null ? ' · margen $m%' : ''}',
                          style: TextStyle(fontSize: 12, color: p.tenue)),
                  ],
                ),
              ),
              if (alVerReceta != null)
                IconButton(tooltip: 'Ver receta', onPressed: alVerReceta, icon: const Icon(Icons.menu_book_outlined, size: 19)),
              if (alEditar != null) IconButton(tooltip: 'Editar', onPressed: alEditar, icon: const Icon(Icons.edit_outlined, size: 19)),
            ],
          ),
          if (alProducir != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: items.isEmpty ? null : alProducir,
              icon: const Icon(Icons.soup_kitchen_outlined, size: 18),
              label: const Text('Registrar producción'),
            ),
          ],
        ],
      ),
    );
  }
}

class _TablaInsumos extends StatelessWidget {
  const _TablaInsumos({required this.items, required this.verCostos});
  final List<Map<String, dynamic>> items;
  final bool verCostos;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return TarjetaCultura(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, x) in items.indexed)
            Builder(builder: (_) {
              final v = (x['variantes'] as List<dynamic>).first as Map<String, dynamic>;
              final stock = v['stock'] as Map<String, dynamic>?;
              final estado = stock?['estado'];
              final u = unidadCorta('${x['unidad_medida']}');
              return Container(
                decoration: BoxDecoration(border: i == items.length - 1 ? null : Border(bottom: BorderSide(color: p.borde))),
                child: ListTile(
                  title: Text('${x['nombre']}', style: const TextStyle(fontWeight: FontWeight.w500)),
                  subtitle: Text([
                    'Se mide en $u',
                    if (verCostos && v['costo_referencial'] != null) 'S/ ${_num(v['costo_referencial']).toStringAsFixed(4)} por $u',
                  ].join(' · ')),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${cantidadTexto(stock?['disponible'])} $u', style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      InsigniaCultura(
                        texto: estado == 'SIN_STOCK' ? 'Agotado' : estado == 'BAJO' ? 'Por reponer' : 'Con stock',
                        tono: estado == 'SIN_STOCK' ? TonoInsignia.rojo : estado == 'BAJO' ? TonoInsignia.ambar : TonoInsignia.verde,
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Formularios

class _Ingrediente {
  _Ingrediente({required this.varianteId, required this.descripcion, required String cantidad})
      : cantidad = TextEditingController(text: cantidad);
  final String varianteId, descripcion;
  final TextEditingController cantidad;
}

class _DialogoPreparado extends ConsumerStatefulWidget {
  const _DialogoPreparado({required this.linea, required this.mapa, this.producto});
  final LineaPreparado linea;
  final Map<String, dynamic>? producto;
  final Map<String, InfoVariante> mapa;

  @override
  ConsumerState<_DialogoPreparado> createState() => _DialogoPreparadoState();
}

class _DialogoPreparadoState extends ConsumerState<_DialogoPreparado> {
  late final TextEditingController _nombre, _precio, _rendimiento, _preparacion;
  final _buscar = TextEditingController();
  final List<_Ingrediente> _items = [];
  List<Map<String, dynamic>> _resultados = const [];
  Timer? _espera;
  bool _enviando = false;

  bool get _esPostre => widget.linea == LineaPreparado.postre;
  Map<String, dynamic>? get _variante => (widget.producto?['variantes'] as List<dynamic>?)?.first as Map<String, dynamic>?;

  @override
  void initState() {
    super.initState();
    final p = widget.producto;
    _nombre = TextEditingController(text: '${p?['nombre'] ?? ''}');
    _precio = TextEditingController(text: _variante == null ? '' : _num(_variante!['precio_venta']).toStringAsFixed(2));
    _rendimiento = TextEditingController(text: cantidadTexto(p?['rendimiento'] ?? 1));
    _preparacion = TextEditingController(text: '${p?['preparacion'] ?? ''}');
    final variante = _variante ?? const <String, dynamic>{};
    final origen = _esPostre ? variante['receta'] : variante['componentes'];
    final iniciales = (origen as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    for (final c in iniciales) {
      _items.add(_Ingrediente(varianteId: '${c['variante_id']}', descripcion: '${c['descripcion']}', cantidad: cantidadTexto(c['cantidad'])));
    }
  }

  @override
  void dispose() {
    for (final c in [_nombre, _precio, _rendimiento, _preparacion, _buscar]) {
      c.dispose();
    }
    for (final i in _items) {
      i.cantidad.dispose();
    }
    _espera?.cancel();
    super.dispose();
  }

  void _alBuscar(String texto) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 250), () async {
      final q = texto.trim();
      if (q.length < 2) {
        if (mounted) setState(() => _resultados = const []);
        return;
      }
      try {
        final r = await ref.read(apiProvider).get('/inventario/stock', query: {'q': q, 'limit': 8});
        if (!mounted) return;
        setState(() => _resultados =
            (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>().where((x) => x['sku_id'] != null).toList());
      } catch (_) {}
    });
  }

  double? get _costoEstimado {
    if (_items.isEmpty) return null;
    var total = 0.0;
    for (final i in _items) {
      final c = widget.mapa[i.varianteId]?.costo;
      if (c == null) return null;
      total += c * _num(i.cantidad.text);
    }
    return _esPostre ? total / (_num(_rendimiento.text) <= 0 ? 1 : _num(_rendimiento.text)) : total;
  }

  Future<void> _guardar() async {
    final precio = Dinero.leer(_precio.text);
    if (_nombre.text.trim().length < 2 || precio == null || _items.isEmpty) {
      avisar(context, 'Completa el nombre, el precio y al menos un ${widget.linea == LineaPreparado.combo ? 'producto' : 'ingrediente'}',
          error: true);
      return;
    }
    if (_items.any((i) => _num(i.cantidad.text) <= 0)) {
      avisar(context, 'Las cantidades deben ser mayores que cero', error: true);
      return;
    }
    final lista = [for (final i in _items) {'variante_id': i.varianteId, 'cantidad': i.cantidad.text.trim().replaceAll(',', '.')}];
    final variante = {
      if (_variante != null) 'id': _variante!['id'],
      'precio_venta': Dinero.api(precio),
      _esPostre ? 'receta' : 'componentes': lista,
    };
    final conReceta = widget.linea != LineaPreparado.combo;
    setState(() => _enviando = true);
    try {
      final api = ref.read(apiProvider);
      if (widget.producto != null) {
        await api.patch('/productos/${widget.producto!['id']}', {
          'nombre': _nombre.text.trim(),
          if (conReceta) 'preparacion': _preparacion.text.trim(),
          if (_esPostre) 'rendimiento': _rendimiento.text.trim().replaceAll(',', '.'),
          'variantes': [variante],
        });
      } else {
        await api.post('/productos', {
          'nombre': _nombre.text.trim(),
          'unidad_medida': 'UND',
          'tipo': _esPostre ? 'BIEN' : 'COMBO',
          'linea': switch (widget.linea) {
            LineaPreparado.batido => 'BATIDO',
            LineaPreparado.postre => 'POSTRE',
            _ => 'GENERAL',
          },
          if (conReceta && _preparacion.text.trim().isNotEmpty) 'preparacion': _preparacion.text.trim(),
          if (_esPostre) 'rendimiento': _rendimiento.text.trim().replaceAll(',', '.'),
          'variantes': [variante],
        });
      }
      if (!mounted) return;
      avisar(context, '«${_nombre.text.trim()}» guardado');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final l = widget.linea;
    final costo = _costoEstimado;
    final precio = (Dinero.leer(_precio.text) ?? 0) / 100;
    final m = margen(precio, costo);
    return AlertDialog(
      title: Text(widget.producto == null ? 'Nuevo ${l.singular}' : 'Editar ${l.singular}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _precio,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Precio de venta', prefixText: 'S/ '),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (_esPostre) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _rendimiento,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'La receta rinde (und.)'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 16),
              Text(l == LineaPreparado.combo ? 'Productos del combo' : 'Ingredientes',
                  style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta)),
              const SizedBox(height: 6),
              TextField(
                controller: _buscar,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar ingrediente o producto…', isDense: true),
                onChanged: _alBuscar,
              ),
              if (_resultados.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(border: Border.all(color: p.borde), borderRadius: BorderRadius.circular(8)),
                  child: Column(
                    children: [
                      for (final r in _resultados)
                        ListTile(
                          dense: true,
                          title: Text('${r['producto']}${r['variante'] != null ? ' · ${r['variante']}' : ''}'),
                          trailing: Text('${cantidadTexto(r['disponible'])} disp.', style: TextStyle(color: p.tenue, fontSize: 12)),
                          onTap: () {
                            if (!_items.any((i) => i.varianteId == '${r['variante_id']}')) {
                              _items.add(_Ingrediente(
                                varianteId: '${r['variante_id']}',
                                descripcion: '${r['producto']}${r['variante'] != null ? ' · ${r['variante']}' : ''}',
                                cantidad: '1',
                              ));
                            }
                            _buscar.clear();
                            setState(() => _resultados = const []);
                          },
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              for (final (idx, i) in _items.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(i.descripcion, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    SizedBox(
                      width: 84,
                      child: TextField(
                        controller: i.cantidad,
                        textAlign: TextAlign.right,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(isDense: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    SizedBox(width: 48, child: Text(' ${unidadCorta(widget.mapa[i.varianteId]?.unidad)}', style: TextStyle(color: p.tenue))),
                    IconButton(
                      tooltip: 'Quitar',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => setState(() => _items.removeAt(idx).cantidad.dispose()),
                    ),
                  ]),
                ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: p.superficieAlt, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  costo == null
                      ? (_items.isEmpty ? 'Costo estimado: —' : 'Costo estimado: — (falta el costo de algún ingrediente)')
                      : 'Costo ${_esPostre ? 'por unidad' : 'estimado'}: ${_soles(costo)}${m != null ? ' · margen $m%' : ''}',
                  style: TextStyle(color: p.tinta, fontWeight: FontWeight.w500),
                ),
              ),
              if (l != LineaPreparado.combo) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _preparacion,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Preparación (pasos de la receta)', alignLabelWithHint: true),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _enviando ? null : _guardar, child: Text(widget.producto == null ? 'Crear' : 'Guardar')),
      ],
    );
  }
}

class _DialogoProduccion extends ConsumerStatefulWidget {
  const _DialogoProduccion({required this.producto, required this.mapa});
  final Map<String, dynamic> producto;
  final Map<String, InfoVariante> mapa;

  @override
  ConsumerState<_DialogoProduccion> createState() => _DialogoProduccionState();
}

class _DialogoProduccionState extends ConsumerState<_DialogoProduccion> {
  late final TextEditingController _unidades = TextEditingController(text: cantidadTexto(widget.producto['rendimiento']));
  final _nota = TextEditingController();
  bool _enviando = false;

  @override
  void dispose() {
    _unidades.dispose();
    _nota.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final unidades = _num(_unidades.text);
    if (unidades <= 0) {
      avisar(context, 'Indica cuántas unidades preparaste', error: true);
      return;
    }
    final v = (widget.producto['variantes'] as List<dynamic>).first as Map<String, dynamic>;
    setState(() => _enviando = true);
    try {
      await ref.read(apiProvider).post('/producciones', {
        'id': const Uuid().v7(),
        'variante_id': v['id'],
        'cantidad': _unidades.text.trim().replaceAll(',', '.'),
        if (_nota.text.trim().isNotEmpty) 'observacion': _nota.text.trim(),
      });
      if (!mounted) return;
      avisar(context, 'Producción registrada: ${cantidadTexto(unidades)} ${widget.producto['nombre']}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final v = (widget.producto['variantes'] as List<dynamic>).first as Map<String, dynamic>;
    final receta = (v['receta'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final rendimiento = _num(widget.producto['rendimiento']) <= 0 ? 1.0 : _num(widget.producto['rendimiento']);
    final factor = _num(_unidades.text) / rendimiento;
    return AlertDialog(
      title: Text('Producir ${widget.producto['nombre']}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Se descuentan los insumos de la receta y se suman las unidades al stock.', style: TextStyle(color: p.tenue, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(
                controller: _unidades,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Unidades preparadas',
                  helperText: 'La receta rinde ${cantidadTexto(widget.producto['rendimiento'])} por tanda',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              const Text('SE CONSUMIRÁ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
              const SizedBox(height: 4),
              for (final c in receta)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text('${c['descripcion']}')),
                    Text('${cantidadTexto(_num(c['cantidad']) * factor)} ${unidadCorta(widget.mapa['${c['variante_id']}']?.unidad)}',
                        style: TextStyle(color: p.tenue)),
                  ]),
                ),
              const SizedBox(height: 12),
              TextField(controller: _nota, decoration: const InputDecoration(labelText: 'Nota (opcional)', hintText: 'Ej.: Tanda de la mañana')),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton.icon(
          onPressed: _enviando ? null : _guardar,
          icon: const Icon(Icons.soup_kitchen_outlined, size: 18),
          label: const Text('Registrar producción'),
        ),
      ],
    );
  }
}

class _DialogoInsumo extends ConsumerStatefulWidget {
  const _DialogoInsumo();

  @override
  ConsumerState<_DialogoInsumo> createState() => _DialogoInsumoState();
}

class _DialogoInsumoState extends ConsumerState<_DialogoInsumo> {
  final _nombre = TextEditingController();
  final _precio = TextEditingController();
  final _contenido = TextEditingController();
  final _stock = TextEditingController();
  String _unidad = 'G';
  bool _enviando = false;

  static const _unidades = {'G': 'Gramos (g)', 'ML': 'Mililitros (ml)', 'SRV': 'Scoops', 'UND': 'Unidades', 'KG': 'Kilogramos', 'L': 'Litros'};

  @override
  void dispose() {
    for (final c in [_nombre, _precio, _contenido, _stock]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _costoUnidad {
    final precio = _num(_precio.text), contenido = _num(_contenido.text);
    return precio > 0 && contenido > 0 ? precio / contenido : 0;
  }

  Future<void> _guardar() async {
    if (_nombre.text.trim().length < 2) {
      avisar(context, 'Indica el nombre del insumo', error: true);
      return;
    }
    final costo = _costoUnidad.toStringAsFixed(6);
    final stock = _num(_stock.text);
    final sucursal = ref.read(sesionActivaProvider).sucursalId;
    setState(() => _enviando = true);
    try {
      await ref.read(apiProvider).post('/productos', {
        'nombre': _nombre.text.trim(),
        'tipo': 'BIEN',
        'linea': 'INSUMO',
        'unidad_medida': _unidad,
        'variantes': [
          {
            'precio_venta': '0.00',
            'costo_referencial': costo,
            if (stock > 0)
              'inventario_inicial': [
                {'sucursal_id': sucursal, 'cantidad': _stock.text.trim().replaceAll(',', '.'), 'costo_unitario': costo},
              ],
          },
        ],
      });
      if (!mounted) return;
      avisar(context, 'Insumo «${_nombre.text.trim()}» creado');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final u = unidadCorta(_unidad);
    return AlertDialog(
      title: const Text('Nuevo insumo'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Ej.: Almendras')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _unidad,
                decoration: const InputDecoration(labelText: 'Se mide en'),
                items: [for (final e in _unidades.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _unidad = v ?? 'G'),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _precio,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Precio del paquete', prefixText: 'S/ '),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _contenido,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Contenido ($u)'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ]),
              if (_costoUnidad > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Costo por $u: S/ ${_costoUnidad.toStringAsFixed(4)}', style: TextStyle(color: p.tenue, fontSize: 12)),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _stock,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Stock inicial en esta sucursal ($u, opcional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _enviando ? null : _guardar, child: const Text('Crear insumo')),
      ],
    );
  }
}
