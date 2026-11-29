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
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (esSku) ...[
            TextField(controller: codigo, decoration: const InputDecoration(labelText: 'Código SKU (ej. WHEY-5LB)')),
            const SizedBox(height: 10),
          ],
          TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (nombre.text.trim().length < 2) return;
              try {
                await ref.read(apiProvider).post(ruta, {
                  'nombre': nombre.text.trim(),
                  if (esSku) 'codigo': codigo.text.trim().toUpperCase(),
                });
                if (c.mounted) Navigator.pop(c, true);
              } catch (e) {
                if (c.mounted) avisarError(c, e);
              }
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    nombre.dispose();
    codigo.dispose();
    if (ok == true) _cargar();
  }

  Future<void> _crearProducto() async {
    final nombre = TextEditingController();
    final corto = TextEditingController();
    final precio = TextEditingController();
    final costo = TextEditingController();
    final codigo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nuevo producto'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre')),
            const SizedBox(height: 10),
            TextField(controller: corto, decoration: const InputDecoration(labelText: 'Nombre corto (opcional)')),
            const SizedBox(height: 10),
            TextField(controller: precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio venta S/')),
            const SizedBox(height: 10),
            TextField(controller: costo, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Costo referencial S/')),
            const SizedBox(height: 10),
            TextField(
              controller: codigo,
              decoration: InputDecoration(
                labelText: 'Código / barras',
                suffixIcon: IconButton(
                  tooltip: 'Escanear',
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () async {
                    final cod = await escanearCodigoConCamara(c);
                    if (cod != null && cod.isNotEmpty) codigo.text = cod;
                  },
                ),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              final pr = Dinero.leer(precio.text);
              if (nombre.text.trim().length < 2 || pr == null) return;
              final co = Dinero.leer(costo.text);
              try {
                await ref.read(apiProvider).post('/productos', {
                  'nombre': nombre.text.trim(),
                  if (corto.text.trim().isNotEmpty) 'nombre_corto': corto.text.trim(),
                  'tipo': 'BIEN',
                  'unidad_medida': 'UND',
                  'variantes': [
                    {
                      'precio_venta': Dinero.api(pr),
                      if (co != null) 'costo_referencial': Dinero.api(co),
                      if (codigo.text.trim().isNotEmpty) 'codigo': codigo.text.trim(),
                      'es_principal': true,
                    },
                  ],
                });
                if (c.mounted) Navigator.pop(c, true);
              } catch (e) {
                if (c.mounted) avisarError(c, e);
              }
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    nombre.dispose();
    corto.dispose();
    precio.dispose();
    costo.dispose();
    codigo.dispose();
    if (ok == true) _cargar();
  }

  Future<void> _editarProducto(Map<String, dynamic> prod) async {
    final variantes = (prod['variantes'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final principal = variantes.firstOrNull;
    final nombre = TextEditingController(text: '${prod['nombre'] ?? ''}');
    final corto = TextEditingController(text: '${prod['nombre_corto'] ?? ''}');
    final precio = TextEditingController(text: '${principal?['precio_venta'] ?? ''}');
    final urlImg = TextEditingController();
    var activo = prod['activo'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text('Editar · ${prod['nombre']}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre')),
              const SizedBox(height: 10),
              TextField(controller: corto, decoration: const InputDecoration(labelText: 'Nombre corto')),
              const SizedBox(height: 10),
              if (principal != null)
                TextField(controller: precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio base S/')),
              const SizedBox(height: 10),
              TextField(controller: urlImg, decoration: const InputDecoration(labelText: 'Agregar URL de imagen (opcional)')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activo en catálogo'),
                value: activo,
                onChanged: (v) => setSt(() => activo = v),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final pr = Dinero.leer(precio.text);
                  await ref.read(apiProvider).patch('/productos/${prod['id']}', {
                    'nombre': nombre.text.trim(),
                    if (corto.text.trim().isNotEmpty) 'nombre_corto': corto.text.trim(),
                    'activo': activo,
                    if (principal != null && pr != null)
                      'variantes': [
                        {'id': principal['id'], 'precio_venta': Dinero.api(pr)},
                      ],
                  });
                  if (urlImg.text.trim().isNotEmpty) {
                    await ref.read(apiProvider).post('/productos/${prod['id']}/imagenes', {'url': urlImg.text.trim()});
                  }
                  if (c.mounted) Navigator.pop(c, true);
                } catch (e) {
                  if (c.mounted) avisarError(c, e);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    nombre.dispose();
    corto.dispose();
    precio.dispose();
    urlImg.dispose();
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
                          hintText: 'Buscar producto o código…',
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
                            leading: ImagenRed(api: api, url: imgs.firstOrNull?['url'] as String?, tamano: 42),
                            title: Text('${prod['nombre'] ?? ''}'),
                            subtitle: Text('${(prod['marca'] as Map?)?['nombre'] ?? 'Sin marca'} · ${vars.length} var.${stock != null ? ' · Stock: $stock' : ''}'),
                            trailing: Text(Dinero.mostrar(Dinero.leer(precio) ?? 0), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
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
