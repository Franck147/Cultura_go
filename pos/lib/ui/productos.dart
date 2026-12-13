import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'escaner_camara.dart';
import 'tema.dart';

class PantallaProductos extends ConsumerStatefulWidget {
  const PantallaProductos({super.key});

  @override
  ConsumerState<PantallaProductos> createState() => _PantallaProductosState();
}

class _PantallaProductosState extends ConsumerState<PantallaProductos> {
  final _buscar = TextEditingController();
  String _tab = 'productos';
  String _q = '';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic>? _kpis;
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
      if (_tab == 'productos') {
        final res = await Future.wait([
          api.get('/productos/kpis'),
          api.get('/productos', query: {if (_q.isNotEmpty) 'q': _q, 'limit': 50}),
        ]);
        if (!mounted) return;
        setState(() {
          _kpis = res[0];
          _items = (res[1]['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
          _cargando = false;
        });
      } else {
        final r = await api.get('/$_tab');
        if (!mounted) return;
        setState(() {
          _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
          _cargando = false;
        });
      }
    } on ErrorApi catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = e.sinConexion;
        _cargando = false;
      });
      if (!e.sinConexion) avisarError(context, e);
    }
  }

  Future<void> _crearSimple({required String ruta, required String titulo}) async {
    final nombre = TextEditingController();
    final codigo = TextEditingController();
    final esSku = ruta == '/skus';
    var enviando = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => DialogoCultura(
          maxAncho: 480,
          titulo: titulo,
          cuerpo: Column(mainAxisSize: MainAxisSize.min, children: [
            if (esSku) ...[
              TextField(controller: codigo, decoration: const InputDecoration(labelText: 'Código SKU (ej. WHEY-5LB)')),
              const SizedBox(height: 12),
            ],
            TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre')),
          ]),
          acciones: [
            TextButton(onPressed: enviando ? null : () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: enviando
                  ? null
                  : () async {
                      if (nombre.text.trim().length < 2) return;
                      setSt(() => enviando = true);
                      try {
                        await ref.read(apiProvider).post(ruta, {
                          'nombre': nombre.text.trim(),
                          if (esSku) 'codigo': codigo.text.trim().toUpperCase(),
                        });
                        if (c.mounted) Navigator.pop(c, true);
                      } catch (e) {
                        if (c.mounted) avisarError(c, e);
                      } finally {
                        if (c.mounted) setSt(() => enviando = false);
                      }
                    },
              child: Text(enviando ? 'Creando…' : 'Crear'),
            ),
          ],
        ),
      ),
    );
    nombre.dispose();
    codigo.dispose();
    if (ok == true) _cargar();
  }

  Future<void> _crearProducto() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const DialogoProducto(),
    );
    if (ok == true) _cargar();
  }

  Future<void> _editarProducto(Map<String, dynamic> prod) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoProducto(productoInicial: prod),
    );
    if (ok == true) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('productos.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a productos'));
    }

    final p = context.paleta;
    final api = ref.watch(apiProvider);
    final gestiona = s.puede('catalogo.gestionar');

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Productos y catálogo',
              descripcion: 'Catálogo maestro, variantes, precios por sucursal y maestros',
              acciones: [
                if (_tab == 'productos' && s.puede('productos.crear'))
                  FilledButton.icon(onPressed: _crearProducto, icon: const Icon(Icons.add, size: 17), label: const Text('Nuevo producto')),
                if (_tab != 'productos' && gestiona)
                  FilledButton.icon(
                    onPressed: () => _crearSimple(ruta: '/$_tab', titulo: 'Nuevo registro ($_tab)'),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Nuevo'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in [
                  ('productos', 'Productos'),
                  if (gestiona) ...[
                    ('categorias', 'Categorías'),
                    ('marcas', 'Marcas'),
                    ('atributos', 'Atributos'),
                    ('skus', 'SKUs'),
                  ],
                ])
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
              const BannerAviso(texto: 'Esta administración completa requiere conexión. Usa Vender para consultar el catálogo local.', tono: TonoInsignia.ambar)
            else ...[
              if (_tab == 'productos' && _kpis != null) ...[
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Total', valor: '${_kpis!['total'] ?? 0}')),
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Activos', valor: '${_kpis!['activos'] ?? 0}')),
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Stock bajo', valor: '${_kpis!['stock_bajo'] ?? 0}')),
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Sin stock', valor: '${_kpis!['sin_stock'] ?? 0}')),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              TarjetaCultura(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_tab == 'productos') ...[
                      TextField(
                        controller: _buscar,
                        onSubmitted: (v) {
                          _q = v.trim();
                          _cargar();
                        },
                        decoration: InputDecoration(
                          hintText: 'Nombre, código o código de barras…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Escanear con cámara',
                                icon: const Icon(Icons.qr_code_scanner),
                                onPressed: () async {
                                  final cod = await escanearCodigoConCamara(context);
                                  if (cod != null && cod.isNotEmpty) {
                                    _buscar.text = cod;
                                    _q = cod;
                                    await _cargar();
                                  }
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.arrow_forward),
                                onPressed: () {
                                  _q = _buscar.text.trim();
                                  _cargar();
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_cargando)
                      const EsqueletoLista()
                    else if (_items.isEmpty)
                      _tab == 'productos' && _q.isEmpty
                          ? EstadoVacio(
                              icono: Icons.category_outlined,
                              titulo: 'Registra tu primer producto',
                              texto: 'Crea tu catálogo con precios, variantes y stock por sucursal para empezar a vender.',
                              accion: s.puede('productos.crear')
                                  ? FilledButton.icon(onPressed: _crearProducto, icon: const Icon(Icons.add, size: 17), label: const Text('Nuevo producto'))
                                  : null,
                            )
                          : EstadoVacio(texto: _tab == 'productos' && _q.isNotEmpty ? 'Sin productos para «$_q»' : 'Sin registros')
                    else if (_tab == 'productos')
                      for (final prod in _items) ...[
                        Builder(builder: (_) {
                          final imgs = (prod['imagenes'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
                          final vars = (prod['variantes'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
                          final pr = vars.firstOrNull;
                          final precio = pr?['precio_sucursal'] ?? pr?['precio_venta'];
                          final stock = (pr?['stock'] as Map?)?['disponible'];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            onTap: s.puede('productos.editar') ? () => _editarProducto(prod) : null,
                            leading: ImagenRed(api: api, url: imgs.firstOrNull?['url'] as String?, tamano: 44),
                            title: Text('${prod['nombre'] ?? ''}'),
                            subtitle: Text('${(prod['marca'] as Map?)?['nombre'] ?? 'Sin marca'} · ${vars.length} var.${stock != null ? ' · Stock: $stock' : ''}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (s.puede('inventario.ver'))
                                  IconButton(
                                    tooltip: s.puede('inventario.ajustar') ? 'Ver y actualizar stock por sucursal' : 'Ver stock por sucursal',
                                    icon: const Icon(Icons.warehouse_outlined, size: 19),
                                    onPressed: () async {
                                      final cambio = await DialogoStockSucursales.abrir(
                                        context,
                                        api: api,
                                        productoId: '${prod['id']}',
                                        nombreInicial: '${prod['nombre'] ?? ''}',
                                        puedeAjustar: s.puede('inventario.ajustar'),
                                        sucursalActivaId: s.sucursalId,
                                      );
                                      if (cambio == true && mounted) _cargar();
                                    },
                                  ),
                                Text(Dinero.mostrar(Dinero.leer(precio) ?? 0), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                              ],
                            ),
                          );
                        }),
                        Divider(height: 1, color: p.borde),
                      ]
                    else
                      for (final it in _items) ...[
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${it['nombre'] ?? it['codigo'] ?? ''}'),
                          subtitle: it['codigo'] != null ? Text('${it['codigo']}') : null,
                          trailing: InsigniaCultura(
                            texto: it['activo'] == false ? 'Inactivo' : 'Activo',
                            tono: it['activo'] == false ? TonoInsignia.gris : TonoInsignia.verde,
                          ),
                        ),
                        Divider(height: 1, color: p.borde),
                      ],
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

class DialogoProducto extends ConsumerStatefulWidget {
  const DialogoProducto({super.key, this.productoInicial, this.linea});
  final Map<String, dynamic>? productoInicial;

  /// Línea del catálogo al crear (p. ej. POSTRE: producto con stock propio, sin receta).
  final String? linea;

  @override
  ConsumerState<DialogoProducto> createState() => DialogoProductoState();
}

class DialogoProductoState extends ConsumerState<DialogoProducto> {
  final _nombre = TextEditingController();
  final _corto = TextEditingController();
  final _precio = TextEditingController();
  final _costo = TextEditingController();
  final _codigo = TextEditingController();
  // Stock de apertura independiente por sucursal: id -> (cantidad, mínimo)
  final Map<String, (TextEditingController, TextEditingController)> _stockSede = {};

  bool _cargandoMaestros = true;
  bool _enviando = false;
  bool _activo = true;
  bool _stockActualizado = false;
  String _unidad = 'UND';
  String? _categoriaId;
  String? _marcaId;
  String? _varianteId;
  List<Map<String, dynamic>> _categorias = const [];
  List<Map<String, dynamic>> _marcas = const [];
  List<ImagenGuardada> _imagenesGuardadas = const [];
  List<ImagenPendiente> _imagenesPendientes = const [];

  bool get _esEdicion => widget.productoInicial != null;

  // Los postres antiguos tenían receta de producción: al editarlos se quita
  bool _teniaReceta = false;
  bool get _esPostre => widget.linea == 'POSTRE' || widget.productoInicial?['linea'] == 'POSTRE';
  String get _singular => _esPostre ? 'postre' : 'producto';

  @override
  void initState() {
    super.initState();
    final init = widget.productoInicial;
    if (init != null) {
      _nombre.text = '${init['nombre'] ?? ''}';
      _corto.text = '${init['nombre_corto'] ?? ''}';
      _unidad = '${init['unidad_medida'] ?? 'UND'}';
      _activo = init['activo'] != false;
      _categoriaId = (init['categoria'] as Map?)?['id']?.toString() ?? init['categoria_id']?.toString();
      _marcaId = (init['marca'] as Map?)?['id']?.toString() ?? init['marca_id']?.toString();
      final vars = (init['variantes'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList();
      final pr = vars.firstOrNull;
      if (pr != null) {
        _varianteId = '${pr['id']}';
        _teniaReceta = (pr['receta'] as List?)?.isNotEmpty == true;
        _precio.text = '${pr['precio_venta'] ?? ''}';
        _costo.text = '${pr['costo_referencial'] ?? ''}';
        _codigo.text = '${pr['codigo'] ?? ''}';
      }
      _imagenesGuardadas = _mapearImagenes(init['imagenes']);
    }
    Future.microtask(_cargarDatos);
  }

  /// Crea una categoría o marca (en mayúsculas) sin salir del formulario y la deja elegida.
  Future<void> _nuevoMaestro({required bool esMarca}) async {
    final etiqueta = esMarca ? 'marca' : 'categoría';
    final lista = esMarca ? _marcas : _categorias;
    final ctrl = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Nueva $etiqueta'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [_Mayusculas()],
          decoration: InputDecoration(labelText: 'Nombre', hintText: esMarca ? 'Ej.: OPTIMUM NUTRITION' : 'Ej.: PROTEÍNAS', helperText: 'Se guarda en mayúsculas'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text('Crear $etiqueta')),
        ],
      ),
    );
    final limpio = (nombre ?? '').trim().toUpperCase();
    if (!mounted || nombre == null) return;
    if (limpio.length < 2) {
      avisar(context, 'El nombre debe tener al menos 2 letras', error: true);
      return;
    }
    // Si ya existe con ese nombre, se usa la existente en vez de duplicarla
    final existente = lista.where((x) => '${x['nombre']}'.trim().toUpperCase() == limpio).firstOrNull;
    if (existente != null) {
      setState(() => esMarca ? _marcaId = '${existente['id']}' : _categoriaId = '${existente['id']}');
      avisar(context, 'Ya existía «${existente['nombre']}»: quedó elegida');
      return;
    }
    try {
      final nueva = await ref.read(apiProvider).post(esMarca ? '/marcas' : '/categorias', {'nombre': limpio});
      if (!mounted) return;
      setState(() {
        if (esMarca) {
          _marcas = [..._marcas, nueva]..sort((a, b) => '${a['nombre']}'.compareTo('${b['nombre']}'));
          _marcaId = '${nueva['id']}';
        } else {
          _categorias = [..._categorias, nueva]..sort((a, b) => '${a['nombre']}'.compareTo('${b['nombre']}'));
          _categoriaId = '${nueva['id']}';
        }
      });
      avisar(context, '${esMarca ? 'Marca' : 'Categoría'} «$limpio» creada');
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  Widget _conBotonNuevo(Widget selector, {required bool esMarca, required bool puede}) {
    if (!puede) return selector;
    return Row(
      children: [
        Expanded(child: selector),
        const SizedBox(width: 6),
        IconButton.filledTonal(
          tooltip: esMarca ? 'Nueva marca' : 'Nueva categoría',
          onPressed: _cargandoMaestros ? null : () => _nuevoMaestro(esMarca: esMarca),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }

  List<ImagenGuardada> _mapearImagenes(Object? raw) {
    final list = (raw as List<dynamic>? ?? const []).whereType<Map>();
    return [
      for (final img in list)
        ImagenGuardada(
          id: '${img['id'] ?? ''}',
          url: '${img['url'] ?? ''}',
          esPrincipal: img['es_principal'] == true,
          orden: (img['orden'] as int?) ?? 1,
        ),
    ];
  }

  Future<void> _cargarDatos() async {
    final api = ref.read(apiProvider);
    try {
      final futuros = <Future<Map<String, dynamic>>>[
        api.get('/categorias'),
        api.get('/marcas'),
        if (_esEdicion) api.get('/productos/${widget.productoInicial!['id']}'),
      ];
      final res = await Future.wait(futuros);
      if (!mounted) return;
      final cats = (res[0]['data'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList();
      final marcas = (res[1]['data'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList();
      setState(() {
        _categorias = cats;
        _marcas = marcas;
        if (_esEdicion && res.length > 2) {
          final d = res[2];
          _nombre.text = '${d['nombre'] ?? _nombre.text}';
          _corto.text = '${d['nombre_corto'] ?? ''}';
          _unidad = '${d['unidad_medida'] ?? _unidad}';
          _activo = d['activo'] != false;
          _categoriaId = (d['categoria'] as Map?)?['id']?.toString() ?? _categoriaId;
          _marcaId = (d['marca'] as Map?)?['id']?.toString() ?? _marcaId;
          final vars = (d['variantes'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList();
          final pr = vars.firstOrNull;
          if (pr != null) {
            _varianteId = '${pr['id']}';
            _teniaReceta = (pr['receta'] as List?)?.isNotEmpty == true;
            _precio.text = '${pr['precio_venta'] ?? ''}';
            _costo.text = '${pr['costo_referencial'] ?? ''}';
            _codigo.text = '${pr['codigo'] ?? ''}';
          }
          _imagenesGuardadas = _mapearImagenes(d['imagenes']);
        }
        _cargandoMaestros = false;
      });
    } catch (_) {
      if (mounted) setState(() => _cargandoMaestros = false);
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _corto.dispose();
    _precio.dispose();
    _costo.dispose();
    _codigo.dispose();
    for (final (c, m) in _stockSede.values) {
      c.dispose();
      m.dispose();
    }
    super.dispose();
  }

  /// Sucursales activas del usuario: la actual primero, luego la principal.
  List<Map<String, dynamic>> _sedes(Sesion sesion) {
    final l = sesion.sucursales.where((s) => s['activo'] != false).toList();
    int peso(Map<String, dynamic> s) => s['id'] == sesion.sucursalId ? 0 : (s['es_principal'] == true ? 1 : 2);
    l.sort((a, b) {
      final p = peso(a).compareTo(peso(b));
      return p != 0 ? p : '${a['codigo'] ?? ''}'.compareTo('${b['codigo'] ?? ''}');
    });
    return l;
  }

  (TextEditingController, TextEditingController) _controlesSede(String id) =>
      _stockSede.putIfAbsent(id, () => (TextEditingController(), TextEditingController()));

  static double? _numero(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

  Future<void> _guardar() async {
    final n = _nombre.text.trim();
    final pr = Dinero.leer(_precio.text);
    if (n.length < 2) {
      avisar(context, 'Ingresa un nombre de al menos 2 caracteres', error: true);
      return;
    }
    if (pr == null || pr < 0) {
      avisar(context, 'Ingresa un precio de venta válido', error: true);
      return;
    }
    // El costo conserva hasta 6 decimales (p. ej. S/ 0.0125 por gramo): no pasa por céntimos
    final costoTxt = _costo.text.trim();
    final co = costoTxt.isEmpty ? null : Dinero.costoApi(costoTxt);
    if (costoTxt.isNotEmpty && co == null) {
      avisar(context, 'Ingresa un costo válido (hasta 6 decimales)', error: true);
      return;
    }
    final sesion = ref.read(sesionActivaProvider);
    final api = ref.read(apiProvider);
    setState(() => _enviando = true);
    try {
      if (!_esEdicion) {
        final iniciales = <Map<String, dynamic>>[];
        for (final s in _sedes(sesion)) {
          final (c, m) = _controlesSede('${s['id']}');
          final cant = _numero(c.text) ?? 0;
          final min = _numero(m.text) ?? 0;
          if (cant < 0 || min < 0) {
            avisar(context, 'El stock de ${s['nombre']} no puede ser negativo', error: true);
            setState(() => _enviando = false);
            return;
          }
          if (cant <= 0 && min <= 0) continue;
          iniciales.add({
            'sucursal_id': '${s['id']}',
            'cantidad': cant.toString(),
            if (min > 0) 'stock_minimo': min.toString(),
            'costo_unitario': ?co,
          });
        }
        final cuerpo = <String, dynamic>{
          'nombre': n,
          if (_corto.text.trim().isNotEmpty) 'nombre_corto': _corto.text.trim(),
          'tipo': 'BIEN',
          if (widget.linea != null) 'linea': widget.linea,
          'unidad_medida': _unidad,
          if (_categoriaId != null && _categoriaId!.isNotEmpty) 'categoria_id': _categoriaId,
          if (_marcaId != null && _marcaId!.isNotEmpty) 'marca_id': _marcaId,
          'variantes': [
            {
              'precio_venta': Dinero.api(pr),
              'costo_referencial': ?co,
              if (_codigo.text.trim().isNotEmpty) 'codigo': _codigo.text.trim(),
              if (iniciales.isNotEmpty) 'inventario_inicial': iniciales,
              'es_principal': true,
            },
          ],
        };
        final creado = await api.post('/productos', cuerpo);
        final nuevoId = '${creado['id'] ?? ''}';
        if (nuevoId.isNotEmpty && _imagenesPendientes.isNotEmpty) {
          final fallidas = await SelectorImagenesProducto.subirPendientes(api, nuevoId, _imagenesPendientes);
          if (fallidas > 0 && mounted) {
            avisar(context, 'Producto creado, pero $fallidas foto(s) no se pudieron subir', error: true);
          }
        }
      } else {
        final pid = '${widget.productoInicial!['id']}';
        final cuerpo = <String, dynamic>{
          'nombre': n,
          'nombre_corto': _corto.text.trim(),
          'activo': _activo,
          if (_categoriaId != null && _categoriaId!.isNotEmpty) 'categoria_id': _categoriaId else 'quitar_categoria': true,
          if (_marcaId != null && _marcaId!.isNotEmpty) 'marca_id': _marcaId else 'quitar_marca': true,
          if (_varianteId != null)
            'variantes': [
              {
                'id': _varianteId,
                'precio_venta': Dinero.api(pr),
                'costo_referencial': ?co,
                if (_codigo.text.trim().isNotEmpty) 'codigo': _codigo.text.trim(),
                if (_teniaReceta) 'receta': <dynamic>[],
              },
            ],
        };
        await api.patch('/productos/$pid', cuerpo);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(apiProvider);
    final sesion = ref.watch(sesionActivaProvider);
    const unidades = [
      ('UND', 'Unidad (UND)'),
      ('G', 'Gramos (g)'),
      ('KG', 'Kilogramos (kg)'),
      ('ML', 'Mililitros (ml)'),
      ('L', 'Litros (L)'),
      ('SRV', 'Scoop / porción (SRV)'),
      ('PAQ', 'Paquete (PAQ)'),
    ];

    return DialogoCultura(
      maxAncho: 760,
      titulo: _esEdicion ? 'Editar $_singular · ${widget.productoInicial!['nombre']}' : 'Nuevo $_singular',
      subtitulo: _esEdicion ? 'Actualiza datos, categoría, precio y fotografías' : 'Completa la ficha del producto y adjunta sus fotos',
      alCerrar: () => Navigator.pop(context, _stockActualizado),
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FilaResponsiva(
            hijos: [
              TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre completo *')),
              TextField(controller: _corto, decoration: const InputDecoration(labelText: 'Nombre corto (ticket)')),
            ],
          ),
          const SizedBox(height: 12),
          FilaResponsiva(
            hijos: [
              _conBotonNuevo(puede: sesion.puede('catalogo.gestionar'), esMarca: false, DropdownButtonFormField<String?>(
                key: ValueKey('cat-$_categoriaId-${_categorias.length}'),
                isExpanded: true,
                initialValue: _categorias.any((c) => '${c['id']}' == _categoriaId) ? _categoriaId : null,
                decoration: InputDecoration(
                  labelText: 'Categoría',
                  suffixIcon: _cargandoMaestros ? const SizedBox(width: 14, height: 14, child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))) : null,
                ),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Sin categoría')),
                  for (final c in _categorias) DropdownMenuItem<String?>(value: '${c['id']}', child: Text('${c['nombre']}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _categoriaId = v),
              )),
              _conBotonNuevo(puede: sesion.puede('catalogo.gestionar'), esMarca: true, DropdownButtonFormField<String?>(
                key: ValueKey('mar-$_marcaId-${_marcas.length}'),
                isExpanded: true,
                initialValue: _marcas.any((m) => '${m['id']}' == _marcaId) ? _marcaId : null,
                decoration: const InputDecoration(labelText: 'Marca'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Sin marca')),
                  for (final m in _marcas) DropdownMenuItem<String?>(value: '${m['id']}', child: Text('${m['nombre']}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _marcaId = v),
              )),
            ],
          ),
          const SizedBox(height: 12),
          FilaResponsiva(
            hijos: [
              TextField(
                controller: _precio,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Precio venta S/ *'),
              ),
              TextField(
                controller: _costo,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Costo referencial S/'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilaResponsiva(
            hijos: [
              TextField(
                controller: _codigo,
                decoration: InputDecoration(
                  labelText: 'Código / código de barras',
                  suffixIcon: IconButton(
                    tooltip: 'Escanear con cámara',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: () async {
                      final cod = await escanearCodigoConCamara(context);
                      if (cod != null && cod.isNotEmpty) _codigo.text = cod;
                    },
                  ),
                ),
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: unidades.any((u) => u.$1 == _unidad) ? _unidad : 'UND',
                decoration: const InputDecoration(labelText: 'Unidad de medida'),
                items: [
                  for (final u in unidades) DropdownMenuItem(value: u.$1, child: Text(u.$2)),
                ],
                onChanged: _esEdicion ? null : (v) => setState(() => _unidad = v ?? 'UND'),
              ),
            ],
          ),
          if (!_esEdicion) ...[
            const SizedBox(height: 16),
            _StockPorSucursal(
              sedes: _sedes(sesion),
              actualId: sesion.sucursalId,
              controles: _controlesSede,
              numero: _numero,
            ),
          ],
          if (_esEdicion) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Activo en catálogo'),
              value: _activo,
              onChanged: (v) => setState(() => _activo = v),
            ),
          ],
          const SizedBox(height: 12),
          SelectorImagenesProducto(
            api: api,
            productoId: _esEdicion ? '${widget.productoInicial!['id']}' : null,
            iniciales: _imagenesGuardadas,
            pendientes: _imagenesPendientes,
            onCambioGuardadas: (l) => _imagenesGuardadas = l,
            onCambioPendientes: (l) => _imagenesPendientes = l,
          ),
        ],
      ),
      acciones: [
        if (_esEdicion &&
            sesion.puede('inventario.ver') &&
            widget.productoInicial?['tipo'] != 'SERVICIO' &&
            widget.productoInicial?['tipo'] != 'COMBO')
          OutlinedButton.icon(
            onPressed: _enviando
                ? null
                : () async {
                    final cambio = await DialogoStockSucursales.abrir(
                      context,
                      api: api,
                      productoId: '${widget.productoInicial!['id']}',
                      nombreInicial: '${widget.productoInicial!['nombre'] ?? ''}',
                      puedeAjustar: sesion.puede('inventario.ajustar'),
                      sucursalActivaId: sesion.sucursalId,
                    );
                    if (cambio == true && mounted) {
                      _stockActualizado = true;
                      await _cargarDatos();
                    }
                  },
            icon: const Icon(Icons.warehouse_outlined, size: 17),
            label: const Text('Stock por sucursal'),
          ),
        TextButton(onPressed: _enviando ? null : () => Navigator.pop(context, _stockActualizado), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _enviando ? null : _guardar,
          child: Text(_enviando ? 'Guardando…' : _esEdicion ? 'Guardar cambios' : 'Crear $_singular'),
        ),
      ],
    );
  }
}

/// Stock inicial y mínimo de cada sucursal (independientes). El producto queda
/// en el catálogo de todas las sucursales; las que se dejan vacías empiezan en 0.
class _StockPorSucursal extends StatelessWidget {
  const _StockPorSucursal({required this.sedes, required this.actualId, required this.controles, required this.numero});

  final List<Map<String, dynamic>> sedes;
  final String actualId;
  final (TextEditingController, TextEditingController) Function(String id) controles;
  final double? Function(String) numero;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final tenue = tema.colorScheme.onSurfaceVariant;
    final borde = tema.colorScheme.outlineVariant;
    final cantidades = [for (final s in sedes) controles('${s['id']}').$1];
    // La columna lleva el encabezado; el campo solo muestra "0" de guía
    InputDecoration deco(String _) => const InputDecoration(hintText: '0', isDense: true);
    final cabecera = tema.textTheme.labelSmall?.copyWith(color: tenue, fontWeight: FontWeight.w600);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: borde), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Stock inicial por sucursal', style: tema.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'El producto queda disponible en todas tus sucursales. Indica cuánto entra en cada una; las vacías empiezan en 0.',
            style: tema.textTheme.bodySmall?.copyWith(color: tenue),
          ),
          const SizedBox(height: 12),
          if (sedes.isEmpty)
            Text('No tienes sucursales asignadas.', style: tema.textTheme.bodySmall?.copyWith(color: tenue))
          else ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text('Sucursal', style: cabecera)),
                  const SizedBox(width: 8),
                  SizedBox(width: 96, child: Text('Cantidad', style: cabecera, textAlign: TextAlign.right)),
                  const SizedBox(width: 8),
                  SizedBox(width: 96, child: Text('Stock mín.', style: cabecera, textAlign: TextAlign.right)),
                ],
              ),
            ),
            for (final s in sedes) ...[
              Builder(builder: (context) {
                final (cant, min) = controles('${s['id']}');
                final etiquetas = [
                  '${s['codigo'] ?? ''}',
                  if (s['id'] == actualId) 'actual',
                  if (s['es_principal'] == true) 'principal',
                ].where((e) => e.isNotEmpty).join(' · ');
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s['nombre']}', style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                          if (etiquetas.isNotEmpty) Text(etiquetas, style: tema.textTheme.bodySmall?.copyWith(color: tenue)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 96,
                      child: TextField(
                        controller: cant,
                        textAlign: TextAlign.right,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: deco('Cantidad'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 96,
                      child: TextField(
                        controller: min,
                        textAlign: TextAlign.right,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: deco('Stock mín.'),
                      ),
                    ),
                  ],
                );
              }),
              const SizedBox(height: 10),
            ],
          ],
          if (sedes.length > 1)
            ListenableBuilder(
              listenable: Listenable.merge(cantidades),
              builder: (context, _) {
                final total = cantidades.fold<double>(0, (t, c) => t + (numero(c.text) ?? 0));
                final txt = total == total.roundToDouble() ? total.toStringAsFixed(0) : total.toStringAsFixed(3);
                return Row(
                  children: [
                    Expanded(child: Text('Total inicial', style: tema.textTheme.bodySmall?.copyWith(color: tenue))),
                    Text(txt, style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Convierte a mayúsculas mientras se escribe.
class _Mayusculas extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) =>
      nuevo.copyWith(text: nuevo.text.toUpperCase());
}
