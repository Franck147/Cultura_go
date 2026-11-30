import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'productos.dart';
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
        LineaPreparado.postre => 'Postres listos para vender, con stock propio en cada sucursal',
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

/// Cantidad para un campo editable: sin separador de miles. Con «1,500» la coma
/// se leía como decimal al guardar y 1500 g pasaban a 1.5 (un factor de 1000).
String cantidadEditable(Object? v) {
  final n = double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;
  return NumberFormat('0.###', 'en_US').format(n);
}

double _num(Object? v) => double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;

String _soles(double v) => Dinero.mostrar((v * 100).round());

/// Datos de una variante del catálogo para mostrar el menú visual y estimar costos.
class InfoVariante {
  const InfoVariante({
    this.varianteId = '',
    required this.nombre,
    required this.unidad,
    required this.precio,
    this.costo,
    this.imagenUrl,
    this.categoria,
    this.linea = 'GENERAL',
    this.tipo = 'BIEN',
    this.stockDisponible,
    this.tieneSku = true,
    this.activo = true,
  });

  final String varianteId, nombre, unidad, linea, tipo;
  final double precio;
  final double? costo;
  final String? imagenUrl, categoria;
  final double? stockDisponible;
  final bool tieneSku, activo;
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
          final imgs = (p['imagenes'] as List<dynamic>? ?? const []).whereType<Map>().toList();
          final cat = (p['categoria'] as Map?)?['nombre']?.toString();
          final imgUrl = imgs.firstOrNull?['url']?.toString();
          for (final v in (p['variantes'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
            final vid = '${v['id']}';
            final stockVal = (v['stock'] as Map?)?['disponible'];
            mapa[vid] = InfoVariante(
              varianteId: vid,
              nombre: _nombreVariante(p, v),
              unidad: '${p['unidad_medida'] ?? 'UND'}',
              precio: _num(v['precio_sucursal'] ?? v['precio_venta']),
              costo: v['costo_referencial'] == null ? null : _num(v['costo_referencial']),
              imagenUrl: imgUrl,
              categoria: cat,
              linea: '${p['linea'] ?? 'GENERAL'}',
              tipo: '${p['tipo'] ?? 'BIEN'}',
              stockDisponible: stockVal == null ? null : _num(stockVal),
              tieneSku: v['sku_id'] != null,
              activo: p['activo'] != false && v['activo'] != false,
            );
          }
        }
        cursor = pag['next_cursor'] as String?;
        if (cursor == null) break;
      }
      if (!mounted) return;
      setState(() {
        _items = (lista['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _mapa = mapa;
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
        : widget.linea == LineaPreparado.postre
            // Los postres son productos con stock propio (sin receta)
            ? await showDialog<bool>(context: context, builder: (_) => DialogoProducto(productoInicial: producto, linea: 'POSTRE'))
            : await showDialog<bool>(context: context, builder: (_) => _DialogoPreparado(linea: widget.linea, producto: producto, mapa: _mapa));
    if (ok == true) _cargar();
  }


  void _verReceta(Map<String, dynamic> producto) {
    final v = (producto['variantes'] as List<dynamic>).first as Map<String, dynamic>;
    final items = ((widget.linea == LineaPreparado.postre ? v['receta'] : v['componentes']) as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    showDialog<void>(
      context: context,
      builder: (c) => DialogoCultura(
        maxAncho: 560,
        titulo: 'Receta · ${producto['nombre']}',
        cuerpo: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.linea == LineaPreparado.postre)
              Text('Rinde ${cantidadTexto(producto['rendimiento'])} unidades por tanda.'),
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
        acciones: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cerrar'))],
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
                    LineaPreparado.postre => 'Créalo con su precio y el stock con el que empieza cada sucursal. Luego se vende como cualquier producto.',
                    LineaPreparado.insumo => 'Por ejemplo almendras en gramos, leche en ml o proteína por scoop.',
                  },
                  accion: puedeCrear
                      ? FilledButton.icon(onPressed: _abrirFormulario, icon: const Icon(Icons.add, size: 17), label: Text('Nuevo ${l.singular}'))
                      : null,
                ),
              )
            else if (l == LineaPreparado.insumo)
              _TablaInsumos(
                items: _items,
                verCostos: s.puede('productos.ver_costos'),
                puedeAjustar: s.puede('inventario.ajustar'),
                alVerSedes: s.puede('inventario.ver')
                    ? (x) async {
                        final cambio = await DialogoStockSucursales.abrir(
                          context,
                          api: ref.read(apiProvider),
                          productoId: '${x['id']}',
                          nombreInicial: '${x['nombre'] ?? ''}',
                          puedeAjustar: s.puede('inventario.ajustar'),
                          sucursalActivaId: s.sucursalId,
                        );
                        if (cambio == true && mounted) _cargar();
                      }
                    : null,
              )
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
                          api: ref.read(apiProvider),
                          alEditar: s.puede('productos.editar') ? () => _abrirFormulario(p) : null,
                          alVerReceta: l == LineaPreparado.combo || l == LineaPreparado.postre ? null : () => _verReceta(p),
                          alVerSedes: l == LineaPreparado.postre && s.puede('inventario.ver')
                              ? () async {
                                  final cambio = await DialogoStockSucursales.abrir(
                                    context,
                                    api: ref.read(apiProvider),
                                    productoId: '${p['id']}',
                                    nombreInicial: '${p['nombre'] ?? ''}',
                                    puedeAjustar: s.puede('inventario.ajustar'),
                                    sucursalActivaId: s.sucursalId,
                                  );
                                  if (cambio == true && mounted) _cargar();
                                }
                              : null,
                        ),
                      ),
                  ],
                );
              }),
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
    this.alVerSedes,
    this.api,
  });
  final Api? api;
  final LineaPreparado linea;
  final Map<String, dynamic> producto;
  final Map<String, InfoVariante> mapa;
  final VoidCallback? alEditar, alVerReceta, alVerSedes;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final v = (producto['variantes'] as List<dynamic>).first as Map<String, dynamic>;
    // Los postres son productos con stock propio: sin receta ni producción
    final esPostre = linea == LineaPreparado.postre;
    final items = (esPostre ? const <dynamic>[] : (v['componentes'] as List<dynamic>? ?? const [])).cast<Map<String, dynamic>>();
    final precio = _num(v['precio_sucursal'] ?? v['precio_venta']);
    final disponible = _num((v['stock'] as Map?)?['disponible']);
    final costo = esPostre
        ? (v['costo_referencial'] == null || _num(v['costo_referencial']) <= 0 ? null : _num(v['costo_referencial']))
        : costoReceta(items, mapa);
    final imagen = ((producto['imagenes'] as List<dynamic>?) ?? const []).whereType<Map>().firstOrNull?['url']?.toString();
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
            LineaPreparado.postre => disponible <= 0
                ? ('Sin stock', TonoInsignia.rojo)
                : ('${cantidadTexto(disponible)} en stock', disponible < 5 ? TonoInsignia.ambar : TonoInsignia.verde),
            _ => disponible <= 0 ? ('Sin stock', TonoInsignia.rojo) : ('${cantidadTexto(disponible)} disp.', TonoInsignia.verde),
          };
    final descripcion = '${producto['descripcion'] ?? ''}'.trim();

    return TarjetaCultura(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (esPostre && api != null) ...[
                ImagenRed(api: api!, url: imagen, tamano: 48, radio: 10),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${producto['nombre']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.tinta)),
                    if (esPostre && descripcion.isNotEmpty)
                      Text(descripcion, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.tenue)),
                  ],
                ),
              ),
              InsigniaCultura(texto: textoStock, tono: tono),
            ],
          ),
          if (!esPostre) ...[
            const SizedBox(height: 10),
            if (items.isEmpty)
              Text('Sin receta: edítalo y agrega sus ingredientes.', style: TextStyle(color: p.rojoTexto, fontSize: 13))
            else
              _ListaIngredientes(items: items, mapa: mapa),
          ],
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
                      Text('Costo ${_soles(costo)}${m != null ? ' · margen $m%' : ''}', style: TextStyle(fontSize: 12, color: p.tenue)),
                  ],
                ),
              ),
              if (alVerSedes != null)
                IconButton(tooltip: 'Stock en cada sucursal', onPressed: alVerSedes, icon: const Icon(Icons.warehouse_outlined, size: 19)),
              if (alVerReceta != null)
                IconButton(tooltip: 'Ver receta', onPressed: alVerReceta, icon: const Icon(Icons.menu_book_outlined, size: 19)),
              if (alEditar != null) IconButton(tooltip: 'Editar', onPressed: alEditar, icon: const Icon(Icons.edit_outlined, size: 19)),
            ],
          ),
        ],
      ),
    );
  }
}

class _TablaInsumos extends StatelessWidget {
  const _TablaInsumos({required this.items, required this.verCostos, this.alVerSedes, this.puedeAjustar = false});
  final List<Map<String, dynamic>> items;
  final bool verCostos;
  final void Function(Map<String, dynamic> item)? alVerSedes;
  final bool puedeAjustar;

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
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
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
                      if (alVerSedes != null) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: puedeAjustar ? 'Actualizar stock por sucursal' : 'Stock por sucursal',
                          icon: const Icon(Icons.warehouse_outlined, size: 19),
                          onPressed: () => alVerSedes!(x),
                        ),
                      ],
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
  String _categoriaSel = 'TODAS';
  bool _enviando = false;
  List<ImagenGuardada> _imagenesGuardadas = const [];
  List<ImagenPendiente> _imagenesPendientes = const [];

  bool get _esPostre => widget.linea == LineaPreparado.postre;
  bool get _esCombo => widget.linea == LineaPreparado.combo;
  Map<String, dynamic>? get _variante => (widget.producto?['variantes'] as List<dynamic>?)?.first as Map<String, dynamic>?;

  @override
  void initState() {
    super.initState();
    final p = widget.producto;
    _nombre = TextEditingController(text: '${p?['nombre'] ?? ''}');
    _precio = TextEditingController(text: _variante == null ? '' : _num(_variante!['precio_venta']).toStringAsFixed(2));
    _rendimiento = TextEditingController(text: cantidadEditable(p?['rendimiento'] ?? 1));
    _preparacion = TextEditingController(text: '${p?['preparacion'] ?? ''}');
    final variante = _variante ?? const <String, dynamic>{};
    final origen = _esPostre ? variante['receta'] : variante['componentes'];
    final iniciales = (origen as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    for (final c in iniciales) {
      _items.add(_Ingrediente(varianteId: '${c['variante_id']}', descripcion: '${c['descripcion']}', cantidad: cantidadEditable(c['cantidad'])));
    }
    final imgs = (p?['imagenes'] as List<dynamic>? ?? const []).whereType<Map>();
    _imagenesGuardadas = [
      for (final img in imgs)
        ImagenGuardada(
          id: '${img['id'] ?? ''}',
          url: '${img['url'] ?? ''}',
          esPrincipal: img['es_principal'] == true,
          orden: (img['orden'] as int?) ?? 1,
        ),
    ];
  }

  @override
  void dispose() {
    for (final c in [_nombre, _precio, _rendimiento, _preparacion, _buscar]) {
      c.dispose();
    }
    for (final i in _items) {
      i.cantidad.dispose();
    }
    super.dispose();
  }

  List<InfoVariante> get _catalogoElegible {
    final lista = <InfoVariante>[];
    for (final v in widget.mapa.values) {
      if (!v.activo || !v.tieneSku || v.tipo == 'COMBO') continue;
      // Para combos priorizamos productos vendibles; para batidos/postres priorizamos insumos + bienes.
      if (_esCombo && v.linea == 'INSUMO') continue;
      lista.add(v);
    }
    lista.sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
    return lista;
  }

  List<String> get _categoriasDisponibles {
    final cats = <String>{};
    for (final v in _catalogoElegible) {
      if (v.linea == 'INSUMO') {
        cats.add('Insumos');
      } else if (v.categoria != null && v.categoria!.trim().isNotEmpty) {
        cats.add(v.categoria!.trim());
      }
    }
    final ord = cats.toList()..sort();
    return ['TODAS', ...ord];
  }

  List<InfoVariante> get _catalogoFiltrado {
    final q = _buscar.text.trim().toLowerCase();
    return _catalogoElegible.where((v) {
      if (_categoriaSel != 'TODAS') {
        if (_categoriaSel == 'Insumos' && v.linea != 'INSUMO') return false;
        if (_categoriaSel != 'Insumos' && v.categoria?.trim() != _categoriaSel) return false;
      }
      if (q.isEmpty) return true;
      return v.nombre.toLowerCase().contains(q) || (v.categoria ?? '').toLowerCase().contains(q);
    }).toList();
  }

  void _incrementar(InfoVariante v, {double delta = 1}) {
    final idx = _items.indexWhere((i) => i.varianteId == v.varianteId);
    setState(() {
      if (idx < 0) {
        if (delta > 0) {
          _items.add(_Ingrediente(varianteId: v.varianteId, descripcion: v.nombre, cantidad: cantidadTexto(delta)));
        }
      } else {
        final actual = _num(_items[idx].cantidad.text);
        final nuevo = actual + delta;
        if (nuevo <= 0) {
          _items.removeAt(idx).cantidad.dispose();
        } else {
          _items[idx].cantidad.text = cantidadEditable(nuevo);
        }
      }
    });
  }

  double _cantidadEnSeleccion(String varianteId) {
    final idx = _items.indexWhere((i) => i.varianteId == varianteId);
    if (idx < 0) return 0;
    return _num(_items[idx].cantidad.text);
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

  double get _precioNormalCombo => _items.fold<double>(
        0,
        (s, i) => s + (widget.mapa[i.varianteId]?.precio ?? 0) * _num(i.cantidad.text),
      );

  Future<void> _guardar() async {
    final precio = Dinero.leer(_precio.text);
    if (_nombre.text.trim().length < 2 || precio == null || _items.isEmpty) {
      avisar(context, 'Completa el nombre, el precio y al menos un ${_esCombo ? 'producto' : 'ingrediente'}',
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
    final conReceta = !_esCombo;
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
        final creado = await api.post('/productos', {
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
        final nuevoId = '${creado['id'] ?? ''}';
        if (nuevoId.isNotEmpty && _imagenesPendientes.isNotEmpty) {
          await SelectorImagenesProducto.subirPendientes(api, nuevoId, _imagenesPendientes);
        }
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

  Widget _panelCatalogo(PaletaCultura p, Api api, {required bool expandirGrid}) {
    final categorias = _categoriasDisponibles;
    final filtrados = _catalogoFiltrado;

    final grid = filtrados.isEmpty
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: EstadoVacio(texto: 'No hay productos o insumos que coincidan'),
          )
        : GridView.builder(
            shrinkWrap: !expandirGrid,
            physics: expandirGrid ? null : const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 195,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.88,
            ),
            itemCount: filtrados.length,
            itemBuilder: (_, idx) {
              final v = filtrados[idx];
              final cant = _cantidadEnSeleccion(v.varianteId);
              final seleccionado = cant > 0;
              return Material(
                color: seleccionado ? p.marcaSuave : p.superficie,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _incrementar(v, delta: 1),
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: seleccionado ? p.marca : p.borde, width: seleccionado ? 2 : 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Center(child: ImagenRed(api: api, url: v.imagenUrl, tamano: 64, radio: 10)),
                              ),
                              if (seleccionado)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: p.marca, borderRadius: BorderRadius.circular(99)),
                                    child: Text(
                                      cantidadTexto(cant),
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          v.nombre,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.tinta, height: 1.2),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              v.linea == 'INSUMO' ? unidadCorta(v.unidad) : _soles(v.precio),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.marca),
                            ),
                            if (v.stockDisponible != null)
                              Text(
                                cantidadTexto(v.stockDisponible),
                                style: TextStyle(fontSize: 10.5, color: v.stockDisponible! <= 0 ? p.rojoTexto : p.tenue),
                              ),
                          ],
                        ),
                        if (seleccionado) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _botonPaso(p, Icons.remove, () => _incrementar(v, delta: -1)),
                              Text(cantidadTexto(cant), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.tinta)),
                              _botonPaso(p, Icons.add, () => _incrementar(v, delta: 1)),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _esCombo ? 'Catálogo visual · toca para armar el combo' : 'Menú de ingredientes y productos',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.tinta),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _buscar,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, size: 19),
            hintText: _esCombo ? 'Buscar producto por nombre…' : 'Buscar insumo o producto…',
            isDense: true,
            suffixIcon: _buscar.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close, size: 17),
                    onPressed: () {
                      _buscar.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        // Categorías en varias líneas (sin desplazamiento lateral); si son muchas, se deslizan hacia abajo
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 76),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cat in categorias)
                  ChoiceChip(
                    label: Text(cat == 'TODAS' ? 'Todos' : cat),
                    selected: _categoriaSel == cat,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _categoriaSel = cat),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (expandirGrid) Expanded(child: grid) else grid,
      ],
    );
  }

  Widget _botonPaso(PaletaCultura p, IconData icono, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 26,
        height: 24,
        decoration: BoxDecoration(
          color: p.superficie,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: p.borde),
        ),
        child: Icon(icono, size: 15, color: p.tinta),
      ),
    );
  }

  Widget _panelFormulario(PaletaCultura p, Api api, {required Widget catalogo}) {
    final l = widget.linea;
    final costo = _costoEstimado;
    final precio = (Dinero.leer(_precio.text) ?? 0) / 100;
    final m = margen(precio, costo);
    final normal = _esCombo ? _precioNormalCombo : 0.0;
    final ahorro = normal > precio && precio > 0 ? normal - precio : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(controller: _nombre, decoration: InputDecoration(labelText: 'Nombre del ${l.singular} *')),
        const SizedBox(height: 12),
        FilaResponsiva(
          umbral: 360,
          hijos: [
            TextField(
              controller: _precio,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Precio de venta *', prefixText: 'S/ '),
              onChanged: (_) => setState(() {}),
            ),
            if (_esPostre)
              TextField(
                controller: _rendimiento,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'La receta rinde (und.)'),
                onChanged: (_) => setState(() {}),
              ),
          ],
        ),
        const SizedBox(height: 14),
        catalogo,
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _esCombo ? 'Seleccionados (${_items.length})' : 'Ingredientes (${_items.length})',
              style: TextStyle(fontWeight: FontWeight.w700, color: p.tinta),
            ),
            if (_esCombo && normal > 0)
              TextButton(
                onPressed: () {
                  _precio.text = normal.toStringAsFixed(2);
                  setState(() {});
                },
                child: Text('Usar suma ${_soles(normal)}'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (_items.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.superficieAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.borde),
            ),
            child: Text(
              _esCombo
                  ? 'Toca los productos del catálogo visual para armar el combo.'
                  : 'Toca los ingredientes o productos del menú para armar la receta.',
              style: TextStyle(color: p.tenue, fontSize: 13),
            ),
          )
        else
          for (final (idx, i) in _items.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: p.superficieAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.borde),
              ),
              child: Row(
                children: [
                  ImagenRed(api: api, url: widget.mapa[i.varianteId]?.imagenUrl, tamano: 34, radio: 6),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      i.descripcion,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 68,
                    child: TextField(
                      controller: i.cantidad,
                      textAlign: TextAlign.right,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  SizedBox(width: 44, child: Text(' ${unidadCorta(widget.mapa[i.varianteId]?.unidad)}', style: TextStyle(color: p.tenue, fontSize: 12))),
                  IconButton(
                    tooltip: 'Quitar',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => setState(() => _items.removeAt(idx).cantidad.dispose()),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.superficieAlt, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borde)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_esCombo && normal > 0) ...[
                Text(
                  'Precio individual sumado: ${_soles(normal)}${ahorro > 0 ? ' · cliente ahorra ${_soles(ahorro)}' : ''}',
                  style: TextStyle(color: ahorro > 0 ? p.verdeTexto : p.tinta, fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 3),
              ],
              Text(
                costo == null
                    ? (_items.isEmpty ? 'Costo estimado: —' : 'Costo estimado: — (falta costo de un componente)')
                    : 'Costo ${_esPostre ? 'por unidad' : 'estimado'}: ${_soles(costo)}${m != null ? ' · margen $m%' : ''}',
                style: TextStyle(color: p.tenue, fontSize: 12.5),
              ),
            ],
          ),
        ),
        if (!_esCombo) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _preparacion,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Preparación (pasos de la receta)', alignLabelWithHint: true),
          ),
        ],
        const SizedBox(height: 12),
        SelectorImagenesProducto(
          api: api,
          productoId: widget.producto?['id']?.toString(),
          iniciales: _imagenesGuardadas,
          pendientes: _imagenesPendientes,
          onCambioGuardadas: (l) => _imagenesGuardadas = l,
          onCambioPendientes: (l) => _imagenesPendientes = l,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final api = ref.watch(apiProvider);
    final l = widget.linea;
    // Menú del catálogo en una caja de alto fijo que se desliza hacia abajo
    final altoMenu = (MediaQuery.sizeOf(context).height * 0.6).clamp(360.0, 540.0);

    return DialogoCultura(
      maxAncho: 760,
      desplazable: true,
      titulo: widget.producto == null ? 'Nuevo ${l.singular}' : 'Editar ${l.singular} · ${widget.producto!['nombre']}',
      subtitulo: _esCombo
          ? 'Ponle nombre y precio, y toca los productos del menú para armar el combo'
          : 'Ponle nombre y precio, y toca los ingredientes del menú',
      cuerpo: _panelFormulario(
        p,
        api,
        catalogo: Container(
          height: altoMenu,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
          child: _panelCatalogo(p, api, expandirGrid: true),
        ),
      ),
      acciones: [
        TextButton(onPressed: _enviando ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _enviando ? null : _guardar,
          child: Text(_enviando ? 'Guardando…' : widget.producto == null ? 'Crear ${l.singular}' : 'Guardar cambios'),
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
    return DialogoCultura(
      maxAncho: 640,
      titulo: 'Nuevo insumo',
      subtitulo: 'Se mide en peso, volumen o porciones y no aparece en el punto de venta',
      cuerpo: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilaResponsiva(
            hijos: [
              TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Ej.: Almendras')),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _unidad,
                decoration: const InputDecoration(labelText: 'Se mide en'),
                items: [for (final e in _unidades.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _unidad = v ?? 'G'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilaResponsiva(
            hijos: [
              TextField(
                controller: _precio,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Precio del paquete', prefixText: 'S/ '),
                onChanged: (_) => setState(() {}),
              ),
              TextField(
                controller: _contenido,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Contenido del paquete ($u)'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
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
      acciones: [
        TextButton(onPressed: _enviando ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _enviando ? null : _guardar, child: const Text('Crear insumo')),
      ],
    );
  }
}
