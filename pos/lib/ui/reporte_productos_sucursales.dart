import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import '../nucleo/xlsx.dart';
import 'componentes.dart';
import 'tema.dart';

/// Abre el reporte de productos por sucursal a pantalla completa.
Future<void> abrirReporteProductosSucursales(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PantallaReporteProductosSucursales()),
    );

const _lineas = {'PRODUCTO': 'Producto', 'COMBO': 'Combo', 'SERVICIO': 'Servicio', 'BATIDO': 'Batido', 'POSTRE': 'Postre', 'INSUMO': 'Insumo'};
const _estados = {'OK': 'Con stock', 'BAJO': 'Stock bajo', 'SIN_STOCK': 'Sin stock'};

double _n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
String _cant(num v) => NumberFormat('#,##0.###', 'es_PE').format(v);
String _norm(String s) {
  const de = 'áéíóúüñÁÉÍÓÚÜÑ';
  const a = 'aeiouunaeiouun';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i >= 0 ? a[i] : c);
  }
  return b.toString().toLowerCase();
}

class _Sede {
  _Sede(this.id, this.nombre, this.disponible, this.minimo, this.estado, this.precio, this.costo, this.ubicacion);
  final String id, nombre, estado, ubicacion;
  final double disponible, minimo;
  final double? precio, costo;
}

class _Fila {
  _Fila(this.it, this.nombre, this.linea, this.sedes, this.total, this.estado, this.valor);
  final Map<String, dynamic> it;
  final String nombre, linea, estado;
  final List<_Sede> sedes;
  final double total;
  final double? valor;
  bool get calculado => it['tipo'] == 'COMBO';
  String get codigo => '${it['codigo'] ?? it['sku'] ?? ''}';
  double? get precio => it['precio_venta'] == null ? null : _n(it['precio_venta']);
}

/// Todos los productos con su stock y precio en cada sucursal; se filtra en
/// pantalla y se exporta a Excel (con autofiltro) o PDF.
class PantallaReporteProductosSucursales extends ConsumerStatefulWidget {
  const PantallaReporteProductosSucursales({super.key});

  @override
  ConsumerState<PantallaReporteProductosSucursales> createState() => _EstadoReporte();
}

class _EstadoReporte extends ConsumerState<PantallaReporteProductosSucursales> {
  bool _cargando = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  final _buscar = TextEditingController();
  String _categoria = '', _marca = '', _linea = '', _estado = '';
  final Set<String> _ocultas = {};
  bool _exportando = false;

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
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final todos = <Map<String, dynamic>>[];
      String? cursor;
      for (var i = 0; i < 50; i++) {
        final pag = await api.get('/inventario/stock-global', query: {'limit': 200, 'cursor': ?cursor}, sinSucursal: true);
        todos.addAll((pag['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>());
        cursor = pag['next_cursor'] as String?;
        if (cursor == null) break;
      }
      if (!mounted) return;
      setState(() {
        _items = todos;
        _cargando = false;
      });
    } on ErrorApi catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.sinConexion ? 'Este reporte necesita conexión con el servidor.' : e.mensaje;
      });
    }
  }

  List<(String, String)> get _sucursales {
    final vistas = <String, String>{};
    for (final it in _items) {
      for (final s in (it['por_sucursal'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
        vistas.putIfAbsent('${s['sucursal_id']}', () => '${s['sucursal']}');
      }
    }
    return [for (final e in vistas.entries) (e.key, e.value)];
  }

  List<(String, String)> get _elegidas => _sucursales.where((s) => !_ocultas.contains(s.$1)).toList();

  static String _lineaDe(Map<String, dynamic> it) {
    final l = '${it['linea'] ?? 'GENERAL'}';
    if (l != 'GENERAL') return l;
    return it['tipo'] == 'COMBO' ? 'COMBO' : it['tipo'] == 'SERVICIO' ? 'SERVICIO' : 'PRODUCTO';
  }

  List<_Fila> _filas(bool verCostos) {
    final q = _norm(_buscar.text.trim());
    final ids = {for (final s in _elegidas) s.$1};
    final res = <_Fila>[];
    for (final it in _items) {
      final linea = _lineaDe(it);
      if (_categoria.isNotEmpty && '${it['categoria'] ?? ''}' != _categoria) continue;
      if (_marca.isNotEmpty && '${it['marca'] ?? ''}' != _marca) continue;
      if (_linea.isNotEmpty && linea != _linea) continue;
      final variante = '${it['variante'] ?? ''}';
      final nombre = variante.isNotEmpty && variante != 'Principal' ? '${it['producto']} · $variante' : '${it['producto']}';
      if (q.isNotEmpty) {
        final campos = _norm([nombre, it['codigo'] ?? '', it['sku'] ?? '', ...(it['codigos_barra'] as List<dynamic>? ?? const [])].join(' '));
        if (!campos.contains(q)) continue;
      }
      final sedes = [
        for (final s in (it['por_sucursal'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
          if (ids.contains('${s['sucursal_id']}'))
            _Sede('${s['sucursal_id']}', '${s['sucursal']}', _n(s['disponible']), _n(s['stock_minimo']), '${s['estado_stock']}',
                s['precio_venta'] == null ? null : _n(s['precio_venta']), s['costo_promedio'] == null ? null : _n(s['costo_promedio']),
                '${s['ubicacion'] ?? ''}'),
      ];
      final total = sedes.fold<double>(0, (t, s) => t + s.disponible);
      final minimo = sedes.fold<double>(0, (t, s) => t + s.minimo);
      final estado = total <= 0 ? 'SIN_STOCK' : (minimo > 0 && total <= minimo ? 'BAJO' : 'OK');
      if (_estado.isNotEmpty && estado != _estado) continue;
      final valor = verCostos && it['tipo'] != 'COMBO' ? sedes.fold<double>(0, (t, s) => t + (s.costo ?? 0) * s.disponible) : null;
      res.add(_Fila(it, nombre, linea, sedes, total, estado, valor));
    }
    return res;
  }

  double _unidades(List<_Fila> filas) => filas.where((f) => !f.calculado && f.linea != 'INSUMO').fold(0, (t, f) => t + f.total);

  String _resumenFiltros() {
    final partes = [
      if (_buscar.text.trim().isNotEmpty) 'búsqueda «${_buscar.text.trim()}»',
      if (_categoria.isNotEmpty) 'categoría $_categoria',
      if (_marca.isNotEmpty) 'marca $_marca',
      if (_linea.isNotEmpty) 'línea ${_lineas[_linea]}',
      if (_estado.isNotEmpty) _estados[_estado]!.toLowerCase(),
      if (_ocultas.isNotEmpty) 'sucursales: ${_elegidas.map((s) => s.$2).join(', ')}',
    ];
    return partes.isEmpty ? 'Todos los productos y sucursales' : 'Filtros: ${partes.join(' · ')}';
  }

  String get _fecha => DateFormat('yyyy-MM-dd').format(DateTime.now());

  Future<void> _exportarExcel(List<_Fila> filas, bool verCostos) async {
    setState(() => _exportando = true);
    try {
      final elegidas = _elegidas;
      List<Object?> base(_Fila f) => [
            f.nombre,
            f.codigo,
            (f.it['codigos_barra'] as List<dynamic>? ?? const []).join(', '),
            '${f.it['categoria'] ?? ''}',
            '${f.it['marca'] ?? ''}',
            _lineas[f.linea],
          ];
      const columnasBase = [
        ColumnaXlsx('Producto', ancho: 38),
        ColumnaXlsx('Código', ancho: 16),
        ColumnaXlsx('Códigos de barra', ancho: 18),
        ColumnaXlsx('Categoría', ancho: 22),
        ColumnaXlsx('Marca', ancho: 18),
        ColumnaXlsx('Línea', ancho: 11),
      ];
      final bytes = crearXlsx([
        HojaXlsx(
          nombre: 'Resumen por producto',
          columnas: [
            ...columnasBase,
            const ColumnaXlsx('Precio de venta', ancho: 15, formato: FormatoCelda.soles),
            for (final s in elegidas) ColumnaXlsx('Stock ${s.$2}', ancho: (s.$2.length + 7).clamp(12, 40).toDouble(), formato: FormatoCelda.cantidad),
            const ColumnaXlsx('Stock total', ancho: 12, formato: FormatoCelda.cantidad),
            const ColumnaXlsx('Estado', ancho: 12),
            if (verCostos) const ColumnaXlsx('Valor al costo', ancho: 15, formato: FormatoCelda.soles),
          ],
          filas: [
            for (final f in filas)
              [
                ...base(f),
                f.precio,
                for (final s in elegidas) f.sedes.where((x) => x.id == s.$1).firstOrNull?.disponible ?? 0,
                f.calculado ? null : f.total,
                _estados[f.estado],
                if (verCostos) f.valor,
              ],
          ],
        ),
        HojaXlsx(
          nombre: 'Detalle por sucursal',
          columnas: [
            ...columnasBase,
            const ColumnaXlsx('Sucursal', ancho: 24),
            const ColumnaXlsx('Precio en sucursal', ancho: 16, formato: FormatoCelda.soles),
            const ColumnaXlsx('Stock', ancho: 10, formato: FormatoCelda.cantidad),
            const ColumnaXlsx('Stock mínimo', ancho: 13, formato: FormatoCelda.cantidad),
            const ColumnaXlsx('Estado', ancho: 12),
            const ColumnaXlsx('Ubicación', ancho: 14),
            if (verCostos) ...const [
              ColumnaXlsx('Costo promedio', ancho: 15, formato: FormatoCelda.soles),
              ColumnaXlsx('Valor al costo', ancho: 15, formato: FormatoCelda.soles),
            ],
          ],
          filas: [
            for (final f in filas)
              for (final s in f.sedes)
                [
                  ...base(f),
                  s.nombre,
                  s.precio,
                  s.disponible,
                  s.minimo,
                  _estados[s.estado] ?? s.estado,
                  s.ubicacion,
                  if (verCostos) ...[s.costo, s.costo == null || f.calculado ? null : (s.costo! * s.disponible * 100).round() / 100],
                ],
          ],
        ),
      ]);
      await Printing.sharePdf(bytes: bytes, filename: 'productos-por-sucursal-$_fecha.xlsx');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _exportarPdf(List<_Fila> filas, Sesion s) async {
    setState(() => _exportando = true);
    try {
      final elegidas = _elegidas;
      await imprimirReporteResumenPdf(
        titulo: 'Productos por sucursal',
        periodo: '${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())} · ${_resumenFiltros()}',
        empresa: s.empresa,
        kpis: [('Productos', '${filas.length}'), ('Unidades en stock', _cant(_unidades(filas)))],
        columnas: ['Producto', 'Código', 'Categoría', 'Precio', for (final x in elegidas) x.$2, 'Total', 'Estado'],
        filas: [
          for (final f in filas)
            [
              f.nombre,
              f.codigo.isEmpty ? '-' : f.codigo,
              '${f.it['categoria'] ?? '-'}',
              f.precio == null ? '-' : Dinero.mostrar((f.precio! * 100).round()),
              for (final x in elegidas) _cant(f.sedes.where((y) => y.id == x.$1).firstOrNull?.disponible ?? 0),
              f.calculado ? 'calc.' : _cant(f.total),
              _estados[f.estado]!,
            ],
        ],
      );
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Widget _selector(String etiqueta, String valor, Map<String, String> opciones, ValueChanged<String> alCambiar) => SizedBox(
        width: 190,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: opciones.containsKey(valor) ? valor : '',
          decoration: InputDecoration(labelText: etiqueta, isDense: true),
          items: [
            const DropdownMenuItem(value: '', child: Text('Todas')),
            for (final e in opciones.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => alCambiar(v ?? '')),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    final p = context.paleta;
    final verCostos = s.puede('productos.ver_costos');
    final filas = _cargando || _error != null ? const <_Fila>[] : _filas(verCostos);
    final elegidas = _elegidas;
    final categorias = {for (final it in _items) if ('${it['categoria'] ?? ''}'.isNotEmpty) '${it['categoria']}': '${it['categoria']}'};
    final marcas = {for (final it in _items) if ('${it['marca'] ?? ''}'.isNotEmpty) '${it['marca']}': '${it['marca']}'};
    final hayFiltros = _buscar.text.isNotEmpty || _categoria.isNotEmpty || _marca.isNotEmpty || _linea.isNotEmpty || _estado.isNotEmpty || _ocultas.isNotEmpty;
    final valor = filas.fold<double>(0, (t, f) => t + (f.valor ?? 0));
    final tab = const [FontFeature.tabularFigures()];

    return Scaffold(
      backgroundColor: p.fondo,
      appBar: AppBar(
        title: const Text('Productos por sucursal'),
        actions: [
          TextButton.icon(
            onPressed: _exportando || filas.isEmpty ? null : () => _exportarPdf(filas, s),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: const Text('PDF'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _exportando || filas.isEmpty ? null : () => _exportarExcel(filas, verCostos),
              icon: const Icon(Icons.grid_on_outlined, size: 18),
              label: Text(_exportando ? 'Exportando…' : 'Excel'),
            ),
          ),
        ],
      ),
      body: !s.puede('inventario.ver')
          ? const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso al inventario'))
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Todos tus productos con su stock y precio en cada sucursal. Filtra aquí y exporta lo que ves.',
                      style: TextStyle(color: p.tenue)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Productos', valor: _cargando ? '…' : '${filas.length}', detalle: hayFiltros && !_cargando ? 'de ${_items.length}' : null)),
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Unidades en stock', valor: _cargando ? '…' : _cant(_unidades(filas)), detalle: 'sin insumos')),
                    SizedBox(width: 170, child: KpiCultura(etiqueta: 'Sin stock', valor: _cargando ? '…' : '${filas.where((f) => f.estado == 'SIN_STOCK').length}')),
                    if (verCostos) SizedBox(width: 170, child: KpiCultura(etiqueta: 'Valor al costo', valor: _cargando ? '…' : Dinero.mostrar((valor * 100).round()))),
                  ]),
                  const SizedBox(height: 14),
                  TarjetaCultura(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
                          SizedBox(
                            width: 240,
                            child: TextField(
                              controller: _buscar,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(labelText: 'Nombre o código', prefixIcon: Icon(Icons.search), isDense: true),
                            ),
                          ),
                          _selector('Categoría', _categoria, categorias, (v) => _categoria = v),
                          _selector('Marca', _marca, marcas, (v) => _marca = v),
                          _selector('Línea', _linea, _lineas, (v) => _linea = v),
                          _selector('Estado', _estado, _estados, (v) => _estado = v),
                        ]),
                        if (_sucursales.length > 1) ...[
                          const SizedBox(height: 12),
                          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            Text('Sucursales:', style: TextStyle(fontSize: 12, color: p.tenue)),
                            for (final x in _sucursales)
                              FilterChip(
                                label: Text(x.$2),
                                selected: !_ocultas.contains(x.$1),
                                onSelected: (sel) => setState(() {
                                  if (sel) {
                                    _ocultas.remove(x.$1);
                                  } else if (elegidas.length > 1) {
                                    _ocultas.add(x.$1);
                                  }
                                }),
                              ),
                            if (hayFiltros)
                              TextButton(
                                onPressed: () => setState(() {
                                  _buscar.clear();
                                  _categoria = _marca = _linea = _estado = '';
                                  _ocultas.clear();
                                }),
                                child: const Text('Limpiar filtros'),
                              ),
                          ]),
                        ],
                        const SizedBox(height: 12),
                        if (_cargando)
                          const EsqueletoLista()
                        else if (_error != null)
                          BannerAviso(texto: _error!, tono: TonoInsignia.ambar)
                        else if (filas.isEmpty)
                          EstadoVacio(icono: Icons.inventory_2_outlined, texto: hayFiltros ? 'No hay productos con esos filtros' : 'Aún no tienes productos')
                        else
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              headingRowHeight: 40,
                              dataRowMinHeight: 44,
                              dataRowMaxHeight: 60,
                              columnSpacing: 18,
                              columns: [
                                const DataColumn(label: Text('Producto')),
                                const DataColumn(label: Text('Categoría')),
                                const DataColumn(label: Text('Precio'), numeric: true),
                                for (final x in elegidas) DataColumn(label: Text(x.$2), numeric: true),
                                const DataColumn(label: Text('Total'), numeric: true),
                                const DataColumn(label: Text('Estado')),
                              ],
                              rows: [
                                for (final f in filas)
                                  DataRow(cells: [
                                    DataCell(ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 260),
                                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(f.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
                                        Text(
                                          [f.codigo, '${f.it['marca'] ?? ''}', if (f.linea != 'PRODUCTO') _lineas[f.linea]!].where((e) => e.isNotEmpty).join(' · '),
                                          style: TextStyle(fontSize: 11.5, color: p.tenue),
                                        ),
                                      ]),
                                    )),
                                    DataCell(Text('${f.it['categoria'] ?? '—'}', style: TextStyle(color: p.tenue))),
                                    DataCell(Text(f.precio == null ? '—' : Dinero.mostrar((f.precio! * 100).round()), style: TextStyle(fontFeatures: tab))),
                                    for (final x in elegidas)
                                      DataCell(Builder(builder: (_) {
                                        final sd = f.sedes.where((y) => y.id == x.$1).firstOrNull;
                                        final disp = sd?.disponible ?? 0;
                                        return Text(
                                          _cant(disp),
                                          style: TextStyle(
                                            fontFeatures: tab,
                                            color: disp <= 0 ? p.rojoTexto : (sd?.estado == 'BAJO' ? Colors.orange.shade800 : p.tinta),
                                          ),
                                        );
                                      })),
                                    DataCell(Text(f.calculado ? 'calculado' : _cant(f.total),
                                        style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tab, color: f.calculado ? p.tenue : p.tinta))),
                                    DataCell(InsigniaCultura(
                                      texto: _estados[f.estado]!,
                                      tono: f.estado == 'OK' ? TonoInsignia.verde : f.estado == 'BAJO' ? TonoInsignia.ambar : TonoInsignia.rojo,
                                    )),
                                  ]),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
