import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import 'componentes.dart';
import 'reporte_productos_sucursales.dart';
import 'tema.dart';
import '../nucleo/fechas.dart';

final _fmtApi = DateFormat('yyyy-MM-dd');
final _fmtFechaHora = DateFormat('dd/MM/yy HH:mm');

enum _CatReporte {
  movimientos('Movimientos', Icons.swap_horiz_outlined),
  ventas('Ventas y Finanzas', Icons.trending_up_outlined),
  caja('Caja y Turnos', Icons.point_of_sale_outlined),
  inventario('Inventario', Icons.warehouse_outlined),
  compras('Compras y CxP', Icons.shopping_bag_outlined);

  const _CatReporte(this.titulo, this.icono);
  final String titulo;
  final IconData icono;
}

class _DefReporte {
  const _DefReporte(this.id, this.titulo, this.permiso, this.usaFechas, this.categoria);
  final String id, titulo, permiso;
  final bool usaFechas;
  final _CatReporte categoria;
}

const _reportes = [
  // 1. Movimientos (6)
  _DefReporte('bitacora-movimientos', 'Bitácora general', 'reportes.operativos', true, _CatReporte.movimientos),
  _DefReporte('movimientos-inventario', 'Movimientos de inventario', 'reportes.operativos', true, _CatReporte.movimientos),
  _DefReporte('movimientos-caja', 'Movimientos de caja', 'reportes.financieros', true, _CatReporte.movimientos),
  _DefReporte('devoluciones', 'Devoluciones', 'reportes.financieros', true, _CatReporte.movimientos),
  _DefReporte('ajustes-transferencias', 'Ajustes y transferencias', 'reportes.operativos', true, _CatReporte.movimientos),
  _DefReporte('producciones', 'Producción de recetas', 'reportes.operativos', true, _CatReporte.movimientos),
  // 2. Ventas y Finanzas (6)
  _DefReporte('resumen-financiero', 'Resumen financiero', 'reportes.financieros', true, _CatReporte.ventas),
  _DefReporte('ventas-diarias', 'Ventas diarias', 'reportes.financieros', true, _CatReporte.ventas),
  _DefReporte('ventas-por-producto', 'Ventas por producto', 'reportes.financieros', true, _CatReporte.ventas),
  _DefReporte('ventas-por-metodo', 'Ventas por método', 'reportes.financieros', true, _CatReporte.ventas),
  _DefReporte('ventas-por-empleado', 'Ventas por empleado', 'reportes.financieros', true, _CatReporte.ventas),
  _DefReporte('ventas-por-cliente', 'Ventas por cliente', 'reportes.financieros', true, _CatReporte.ventas),
  // 3. Caja y Turnos (2)
  _DefReporte('jornadas', 'Jornadas', 'reportes.financieros', true, _CatReporte.caja),
  _DefReporte('turnos-arqueos', 'Turnos y arqueos', 'reportes.financieros', true, _CatReporte.caja),
  // 4. Inventario (3)
  _DefReporte('inventario-valorizado', 'Inventario valorizado', 'reportes.operativos', false, _CatReporte.inventario),
  _DefReporte('bajo-stock', 'Bajo stock', 'reportes.operativos', false, _CatReporte.inventario),
  _DefReporte('lotes-por-vencer', 'Lotes por vencer', 'reportes.operativos', false, _CatReporte.inventario),
  // 5. Compras y CxP (2)
  _DefReporte('compras', 'Compras', 'reportes.operativos', true, _CatReporte.compras),
  _DefReporte('cuentas-por-pagar', 'Cuentas por pagar', 'reportes.financieros', true, _CatReporte.compras),
];

String _fechaCorta(Object? raw) {
  final t = '${raw ?? ''}';
  if (t.isEmpty) return '—';
  final dt = DateTime.tryParse(t);
  if (dt != null) return _fmtFechaHora.format(dt.enLima);
  return t.length >= 10 ? t.substring(0, 10) : t;
}

String _etiquetaDia(Object? raw) {
  final t = '${raw ?? ''}';
  return t.length >= 10 ? t.substring(5, 10) : t;
}

class PantallaReportes extends ConsumerStatefulWidget {
  const PantallaReportes({super.key});

  @override
  ConsumerState<PantallaReportes> createState() => _PantallaReportesState();
}

class _PantallaReportesState extends ConsumerState<PantallaReportes> {
  _CatReporte _cat = _CatReporte.movimientos;
  String? _tipo;
  bool _consolidado = false;
  DateTime _desde = ahoraLima().subtract(const Duration(days: 29));
  DateTime _hasta = ahoraLima();

  // Filtros dinámicos
  final _filtroQ = TextEditingController();
  String? _usuarioId;
  String? _metodoPagoId;
  String _catMov = 'TODOS';
  String _tipoCaja = '';
  String _estadoCaja = '';
  String _claseAjTr = 'TODOS';
  String _estadoCxp = '';
  String _tipoInvMov = '';

  List<Map<String, dynamic>> _cajeros = const [];
  List<Map<String, dynamic>> _metodos = const [];
  bool _cargando = true;
  bool _exportando = false;
  bool _offline = false;
  Map<String, dynamic>? _datos;
  String? _sucursalCargada;
  int _reqId = 0;

  List<_DefReporte> _visibles(Sesion s) => [for (final r in _reportes) if (s.puede(r.permiso)) r];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await Future.wait([_cargarFiltros(), _cargar()]);
    });
  }

  @override
  void dispose() {
    _filtroQ.dispose();
    super.dispose();
  }

  Future<void> _cargarFiltros() async {
    final s = ref.read(sesionActivaProvider);
    final api = ref.read(apiProvider);
    try {
      final metRes = await api.get('/metodos-pago');
      final listaMet = (metRes['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      List<Map<String, dynamic>> listaEmp = const [];
      if (s.puede('empleados.gestionar')) {
        try {
          final empRes = await api.get('/empleados', sinSucursal: true);
          listaEmp = (empRes['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _metodos = listaMet;
        _cajeros = listaEmp;
      });
    } catch (_) {}
  }

  Map<String, dynamic> _armarQuery(_DefReporte def, {bool csv = false}) {
    final qTexto = _filtroQ.text.trim();
    return {
      if (csv) 'formato': 'csv',
      if (def.usaFechas) 'desde': _fmtApi.format(_desde),
      if (def.usaFechas) 'hasta': _fmtApi.format(_hasta),
      if (def.id == 'resumen-financiero' ||
          def.id == 'bitacora-movimientos' ||
          def.id == 'movimientos-inventario' ||
          def.id == 'movimientos-caja' ||
          def.id == 'devoluciones' ||
          def.id == 'producciones')
        'usuario_id': ?_usuarioId,
      if ((def.id == 'resumen-financiero' || def.id == 'movimientos-caja') && _metodoPagoId != null)
        'metodo_pago_id': _metodoPagoId!,
      if (def.id == 'bitacora-movimientos') ...{
        'categoria': _catMov,
        if (qTexto.isNotEmpty) 'q': qTexto,
      },
      if (def.id == 'movimientos-inventario') ...{
        if (_tipoInvMov.isNotEmpty) 'tipo': _tipoInvMov,
        if (qTexto.isNotEmpty) 'q': qTexto,
      },
      if (def.id == 'movimientos-caja') ...{
        if (_tipoCaja.isNotEmpty) 'tipo': _tipoCaja,
        if (_estadoCaja.isNotEmpty) 'estado': _estadoCaja,
      },
      if (def.id == 'ajustes-transferencias') 'clase': _claseAjTr,
      if (def.id == 'cuentas-por-pagar' && _estadoCxp.isNotEmpty) 'estado': _estadoCxp,
    };
  }

  Future<void> _cargar() async {
    final s = ref.read(sesionActivaProvider);
    _sucursalCargada = s.sucursalId;
    final vis = _visibles(s);
    if (vis.isEmpty) {
      setState(() => _cargando = false);
      return;
    }
    final enCat = vis.where((r) => r.categoria == _cat).toList();
    final pool = enCat.isNotEmpty ? enCat : vis;
    _tipo ??= pool.first.id;
    final def = pool.firstWhere((r) => r.id == _tipo, orElse: () => pool.first);
    _tipo = def.id;
    _cat = def.categoria;

    final reqActual = ++_reqId;
    setState(() {
      _cargando = true;
      _offline = false;
    });
    try {
      final r = await ref.read(apiProvider).get(
            '/reportes/${def.id}',
            sinSucursal: _consolidado,
            query: _armarQuery(def),
          );
      if (!mounted || reqActual != _reqId) return;
      setState(() {
        _datos = r;
        _cargando = false;
      });
    } on ErrorApi catch (e) {
      if (!mounted || reqActual != _reqId) return;
      setState(() {
        _offline = e.sinConexion;
        _cargando = false;
      });
      if (!e.sinConexion) avisarError(context, e);
    }
  }

  Future<void> _exportarCsv(_DefReporte def) async {
    setState(() => _exportando = true);
    try {
      final csv = await ref.read(apiProvider).getTexto(
        '/reportes/${def.id}',
        sinSucursal: _consolidado,
        query: _armarQuery(def, csv: true),
      );
      await Printing.sharePdf(bytes: utf8.encode(csv), filename: '${def.id}.csv');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _exportarPdf(_DefReporte def, Sesion s) async {
    if (_datos == null) return;
    setState(() => _exportando = true);
    try {
      final tabulado = _tablaParaPdf(def.id, _datos!);
      await imprimirReporteResumenPdf(
        titulo: def.titulo,
        periodo: def.usaFechas ? '${_fmtApi.format(_desde)} al ${_fmtApi.format(_hasta)}' : 'Corte actual (${_fmtApi.format(ahoraLima())})',
        empresa: _consolidado ? '${s.empresa} (Consolidado)' : '${s.empresa} · ${s.sucursal}',
        kpis: tabulado.$1,
        columnas: tabulado.$2,
        filas: tabulado.$3,
      );
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  (List<(String, String)>, List<String>, List<List<String>>) _tablaParaPdf(String id, Map<String, dynamic> d) {
    String soles(Object? v) {
      final c = Dinero.leer(v);
      return c != null ? Dinero.mostrar(c) : '—';
    }

    if (id == 'resumen-financiero') {
      final tickets = (d['tickets'] as List<dynamic>? ?? const []).whereType<Map>().toList();
      return (
        [
          ('Ventas netas', soles(d['ventas_netas'])),
          ('Utilidad neta', soles(d['utilidad_neta'])),
          ('Gastos totales', soles(d['total_gastos'])),
          ('Ticket promedio', soles(d['ticket_promedio'])),
        ],
        ['Ticket', 'Cliente', 'Cajero', 'Método', 'Art.', 'Total'],
        [
          for (final t in tickets)
            [
              '${t['numero_completo'] ?? ''}',
              '${t['cliente'] ?? ''}',
              '${t['cajero'] ?? ''}',
              '${t['metodo_pago'] ?? ''}',
              '${t['cantidad_articulos'] ?? 0}',
              soles(t['total']),
            ],
        ],
      );
    }

    final items = (d['items'] as List<dynamic>? ?? const []).whereType<Map>().toList();
    if (items.isEmpty) return (const [], ['Mensaje'], [['Sin registros en este filtro']]);
    final keys = items.first.keys.where((k) => k != 'id').take(7).map((k) => '$k').toList();
    return (
      [('Registros', '${items.length}')],
      [for (final k in keys) k.replaceAll('_', ' ').toUpperCase()],
      [
        for (final row in items.take(250))
          [for (final k in keys) '${row[k] ?? '—'}'],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    final vis = _visibles(s);
    if (vis.isEmpty) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a reportes'));
    }
    final catsVisibles = [
      for (final c in _CatReporte.values)
        if (vis.any((r) => r.categoria == c)) c,
    ];
    if (!catsVisibles.contains(_cat)) _cat = catsVisibles.first;
    final enCat = vis.where((r) => r.categoria == _cat).toList();
    final actual = enCat.firstWhere((r) => r.id == _tipo, orElse: () => enCat.first);
    final p = context.paleta;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Centro de reportes y movimientos',
              descripcion: '${vis.length} reportes clasificados por categoría (sucursal o consolidado)',
              acciones: [
                if (s.puede('inventario.ver'))
                  OutlinedButton.icon(
                    onPressed: () => abrirReporteProductosSucursales(context),
                    icon: const Icon(Icons.store_mall_directory_outlined, size: 17),
                    label: const Text('Productos por sucursal'),
                  ),
                OutlinedButton.icon(
                  onPressed: _exportando || _cargando || _datos == null ? null : () => _exportarPdf(actual, s),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: const Text('PDF'),
                ),
                FilledButton.icon(
                  onPressed: _exportando || _cargando ? null : () => _exportarCsv(actual),
                  icon: const Icon(Icons.download_outlined, size: 17),
                  label: Text(_exportando ? 'Exportando…' : 'CSV'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TarjetaCultura(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Categoría', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.tenue)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in catsVisibles)
                        ChoiceChip(
                          avatar: Icon(c.icono, size: 16),
                          label: Text(c.titulo),
                          selected: _cat == c,
                          onSelected: (_) {
                            final primero = vis.firstWhere((r) => r.categoria == c);
                            setState(() {
                              _cat = c;
                              _tipo = primero.id;
                            });
                            _cargar();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reporte en ${actual.categoria.titulo}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.tenue)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in enCat)
                        ChoiceChip(
                          label: Text(r.titulo),
                          selected: actual.id == r.id,
                          onSelected: (_) {
                            setState(() => _tipo = r.id);
                            _cargar();
                          },
                        ),
                    ],
                  ),
                  const Divider(height: 24),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Sucursal')),
                          ButtonSegment(value: true, label: Text('Consolidado')),
                        ],
                        selected: {_consolidado},
                        onSelectionChanged: (v) {
                          setState(() => _consolidado = v.first);
                          _cargar();
                        },
                      ),
                      if (actual.usaFechas) ...[
                        OutlinedButton.icon(
                          onPressed: () async {
                            final r = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(2024),
                              lastDate: DateTime.now().add(const Duration(days: 1)),
                              initialDateRange: DateTimeRange(start: _desde, end: _hasta),
                            );
                            if (r != null) {
                              setState(() {
                                _desde = r.start;
                                _hasta = r.end;
                              });
                              _cargar();
                            }
                          },
                          icon: const Icon(Icons.date_range, size: 17),
                          label: Text('${_fmtApi.format(_desde)} → ${_fmtApi.format(_hasta)}'),
                        ),
                        ActionChip(
                          label: const Text('Hoy'),
                          onPressed: () {
                            final hoy = ahoraLima();
                            setState(() {
                              _desde = hoy;
                              _hasta = hoy;
                            });
                            _cargar();
                          },
                        ),
                        ActionChip(
                          label: const Text('7 días'),
                          onPressed: () {
                            final hoy = ahoraLima();
                            setState(() {
                              _desde = hoy.subtract(const Duration(days: 6));
                              _hasta = hoy;
                            });
                            _cargar();
                          },
                        ),
                        ActionChip(
                          label: const Text('Este mes'),
                          onPressed: () {
                            final hoy = ahoraLima();
                            setState(() {
                              _desde = DateTime(hoy.year, hoy.month, 1);
                              _hasta = hoy;
                            });
                            _cargar();
                          },
                        ),
                        ActionChip(
                          label: const Text('Mes anterior'),
                          onPressed: () {
                            final hoy = ahoraLima();
                            setState(() {
                              _desde = DateTime(hoy.year, hoy.month - 1, 1);
                              _hasta = DateTime(hoy.year, hoy.month, 0);
                            });
                            _cargar();
                          },
                        ),
                      ],
                      if (actual.id == 'bitacora-movimientos')
                        SizedBox(
                          width: 210,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _catMov,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Módulo / categoría', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'TODOS', child: Text('Todos los módulos')),
                              DropdownMenuItem(value: 'VENTAS', child: Text('Ventas')),
                              DropdownMenuItem(value: 'CAJA', child: Text('Caja')),
                              DropdownMenuItem(value: 'INVENTARIO', child: Text('Inventario')),
                              DropdownMenuItem(value: 'COMPRAS', child: Text('Compras')),
                              DropdownMenuItem(value: 'PRODUCCION', child: Text('Producción')),
                            ],
                            onChanged: (v) {
                              setState(() => _catMov = v ?? 'TODOS');
                              _cargar();
                            },
                          ),
                        ),
                      if (actual.id == 'movimientos-inventario')
                        SizedBox(
                          width: 210,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _tipoInvMov,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Tipo mov.', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Todos los tipos')),
                              // Mismos tipos que movimientos_stock.tipo en la base de datos
                              DropdownMenuItem(value: 'STOCK_INICIAL', child: Text('Stock inicial')),
                              DropdownMenuItem(value: 'COMPRA', child: Text('Compra')),
                              DropdownMenuItem(value: 'DEVOLUCION_VENTA', child: Text('Devolución de venta')),
                              DropdownMenuItem(value: 'TRANSFERENCIA_ENTRADA', child: Text('Transferencia recibida')),
                              DropdownMenuItem(value: 'AJUSTE_ENTRADA', child: Text('Ajuste (entrada)')),
                              DropdownMenuItem(value: 'PRODUCCION', child: Text('Producción')),
                              DropdownMenuItem(value: 'VENTA', child: Text('Venta')),
                              DropdownMenuItem(value: 'DEVOLUCION_COMPRA', child: Text('Devolución a proveedor')),
                              DropdownMenuItem(value: 'TRANSFERENCIA_SALIDA', child: Text('Transferencia enviada')),
                              DropdownMenuItem(value: 'AJUSTE_SALIDA', child: Text('Ajuste (salida)')),
                              DropdownMenuItem(value: 'MERMA', child: Text('Merma')),
                              DropdownMenuItem(value: 'VENCIMIENTO', child: Text('Vencimiento')),
                              DropdownMenuItem(value: 'CONSUMO_INTERNO', child: Text('Consumo interno')),
                              DropdownMenuItem(value: 'CONSUMO_PRODUCCION', child: Text('Consumo en producción')),
                              DropdownMenuItem(value: 'ANULACION_COMPRA', child: Text('Anulación de compra')),
                            ],
                            onChanged: (v) {
                              setState(() => _tipoInvMov = v ?? '');
                              _cargar();
                            },
                          ),
                        ),
                      if (actual.id == 'movimientos-caja') ...[
                        SizedBox(
                          width: 170,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _tipoCaja,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Tipo', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Todos')),
                              DropdownMenuItem(value: 'INGRESO', child: Text('Ingresos')),
                              DropdownMenuItem(value: 'EGRESO', child: Text('Egresos')),
                            ],
                            onChanged: (v) {
                              setState(() => _tipoCaja = v ?? '');
                              _cargar();
                            },
                          ),
                        ),
                        SizedBox(
                          width: 170,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _estadoCaja,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Estado', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Todos')),
                              DropdownMenuItem(value: 'REGISTRADO', child: Text('Registrados')),
                              DropdownMenuItem(value: 'ANULADO', child: Text('Anulados')),
                            ],
                            onChanged: (v) {
                              setState(() => _estadoCaja = v ?? '');
                              _cargar();
                            },
                          ),
                        ),
                      ],
                      if (actual.id == 'ajustes-transferencias')
                        SizedBox(
                          width: 190,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _claseAjTr,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Clase', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'TODOS', child: Text('Ajustes + Transferencias')),
                              DropdownMenuItem(value: 'AJUSTES', child: Text('Solo ajustes')),
                              DropdownMenuItem(value: 'TRANSFERENCIAS', child: Text('Solo transferencias')),
                            ],
                            onChanged: (v) {
                              setState(() => _claseAjTr = v ?? 'TODOS');
                              _cargar();
                            },
                          ),
                        ),
                      if (actual.id == 'cuentas-por-pagar')
                        SizedBox(
                          width: 180,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _estadoCxp,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Estado CxP', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Todos')),
                              DropdownMenuItem(value: 'PENDIENTE', child: Text('Pendiente')),
                              DropdownMenuItem(value: 'PARCIAL', child: Text('Parcial')),
                              DropdownMenuItem(value: 'PAGADA', child: Text('Pagada')),
                            ],
                            onChanged: (v) {
                              setState(() => _estadoCxp = v ?? '');
                              _cargar();
                            },
                          ),
                        ),
                      if ((actual.id == 'bitacora-movimientos' || actual.id == 'movimientos-inventario'))
                        SizedBox(
                          width: 220,
                          child: TextField(
                            controller: _filtroQ,
                            onSubmitted: (_) => _cargar(),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Buscar referencia o producto',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(icon: const Icon(Icons.search, size: 18), onPressed: _cargar),
                            ),
                          ),
                        ),
                      if (_cajeros.isNotEmpty &&
                          (actual.id == 'resumen-financiero' ||
                              actual.id == 'bitacora-movimientos' ||
                              actual.id == 'movimientos-inventario' ||
                              actual.id == 'movimientos-caja' ||
                              actual.id == 'devoluciones' ||
                              actual.id == 'producciones'))
                        SizedBox(
                          width: 210,
                          child: DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue: _usuarioId,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Usuario / cajero', border: OutlineInputBorder()),
                            items: [
                              const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                              for (final emp in _cajeros)
                                if (emp['usuario'] is Map && emp['usuario']['id'] != null)
                                  DropdownMenuItem<String?>(
                                    value: '${emp['usuario']['id']}',
                                    child: Text(
                                      [emp['usuario']['nombres'], emp['usuario']['apellidos']]
                                          .where((x) => x != null && '$x'.trim().isNotEmpty)
                                          .join(' '),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                            ],
                            onChanged: (v) {
                              setState(() => _usuarioId = v);
                              _cargar();
                            },
                          ),
                        ),
                      if (_metodos.isNotEmpty && (actual.id == 'resumen-financiero' || actual.id == 'movimientos-caja'))
                        SizedBox(
                          width: 200,
                          child: DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue: _metodoPagoId,
                            isDense: true,
                            decoration: const InputDecoration(labelText: 'Método de pago', border: OutlineInputBorder()),
                            items: [
                              const DropdownMenuItem<String?>(value: null, child: Text('Todos los métodos')),
                              for (final m in _metodos)
                                DropdownMenuItem<String?>(
                                  value: '${m['id']}',
                                  child: Text('${m['nombre'] ?? ''}', overflow: TextOverflow.ellipsis),
                                ),
                            ],
                            onChanged: (v) {
                              setState(() => _metodoPagoId = v);
                              _cargar();
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_offline)
              const BannerAviso(texto: 'Los reportes analíticos requieren conexión al servidor.', tono: TonoInsignia.ambar)
            else if (_cargando)
              const EsqueletoLista()
            else if (_datos != null)
              _VistaReporte(tipo: actual.id, datos: _datos!, paleta: p),
          ],
        ),
      ),
    );
  }
}

class _VistaReporte extends StatelessWidget {
  const _VistaReporte({required this.tipo, required this.datos, required this.paleta});
  final String tipo;
  final Map<String, dynamic> datos;
  final PaletaCultura paleta;

  String _soles(Object? v) {
    final c = Dinero.leer(v);
    return c != null ? Dinero.mostrar(c) : '—';
  }

  List<(String, String, String?)> _kpisResumen() => switch (tipo) {
        'bitacora-movimientos' => [
            ('Total registros', '${datos['total_registros'] ?? 0}', null),
            for (final r in (datos['resumen_categorias'] as List<dynamic>? ?? const []).whereType<Map>().take(3))
              ('${r['categoria'] ?? ''}', '${r['cantidad'] ?? 0} mov.', _soles(r['monto_total'])),
          ],
        'movimientos-inventario' => [
            ('Entradas', '${datos['total_entradas'] ?? 0}', 'Unidades ingresadas'),
            ('Salidas', '${datos['total_salidas'] ?? 0}', 'Unidades retiradas'),
            ('Valorizado mov.', _soles(datos['total_valorizado']), 'Costo total del movimiento'),
          ],
        'movimientos-caja' => [
            ('Ingresos caja', _soles(datos['total_ingresos']), null),
            ('Egresos caja', _soles(datos['total_egresos']), null),
            ('Flujo neto', _soles(datos['neto']), 'Ingresos - Egresos'),
          ],
        'devoluciones' => [
            ('Devoluciones', '${datos['cantidad'] ?? 0}', null),
            ('Total devuelto', _soles(datos['total_devuelto']), null),
            ('Monto reembolsado', _soles(datos['total_reembolsado']), null),
          ],
        'ajustes-transferencias' => [
            ('Ajustes', '${datos['total_ajustes'] ?? 0}', null),
            ('Transferencias', '${datos['total_transferencias'] ?? 0}', null),
          ],
        'producciones' => [
            ('Tandas producidas', '${datos['total_tandas'] ?? 0}', null),
            ('Unidades totales', '${datos['total_unidades'] ?? 0}', null),
            ('Costo total', _soles(datos['costo_total']), null),
          ],
        'cuentas-por-pagar' => [
            ('Facturado', _soles(datos['total_facturado']), null),
            ('Pagado', _soles(datos['total_pagado']), null),
            ('Saldo pendiente', _soles(datos['saldo_pendiente']), null),
          ],
        _ => const [],
      };

  @override
  Widget build(BuildContext context) {
    if (tipo == 'resumen-financiero') {
      return _vistaResumenFinanciero(context);
    }
    final kpis = _kpisResumen();
    final items = (datos['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kpis.isNotEmpty) ...[
          LayoutBuilder(builder: (_, box) {
            final cols = box.maxWidth >= 900 ? 4 : box.maxWidth >= 540 ? 2 : 1;
            final w = cols == 1 ? box.maxWidth : (box.maxWidth - (cols - 1) * 12) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final k in kpis)
                  SizedBox(width: w, child: KpiCultura(etiqueta: k.$1, valor: k.$2, detalle: k.$3)),
              ],
            );
          }),
          const SizedBox(height: 14),
        ],
        if (tipo == 'ventas-diarias' && items.isNotEmpty) ...[
          TarjetaCultura(
            titulo: 'Evolución de ventas netas',
            child: GraficoColumnas(datos: [
              for (final x in items.take(14))
                DatoGrafico(etiqueta: _etiquetaDia(x['fecha']), valor: double.tryParse('${x['ventas_netas'] ?? 0}') ?? 0),
            ]),
          ),
          const SizedBox(height: 14),
        ],
        if ((tipo == 'ventas-por-producto' || tipo == 'ventas-por-metodo' || tipo == 'ventas-por-empleado') && items.isNotEmpty) ...[
          TarjetaCultura(
            titulo: 'Distribución',
            child: GraficoBarras(datos: [
              for (final x in items.take(8))
                DatoGrafico(
                  etiqueta: '${x['descripcion'] ?? x['metodo'] ?? x['empleado'] ?? ''}',
                  valor: double.tryParse('${x['total_vendido'] ?? x['total'] ?? x['total_ventas'] ?? 0}') ?? 0,
                ),
            ]),
          ),
          const SizedBox(height: 14),
        ],
        TarjetaCultura(
          titulo: 'Detalle (${items.length} registro(s))',
          child: items.isEmpty
              ? const EstadoVacio(texto: 'Sin datos para este filtro')
              : Column(
                  children: [
                    for (final x in items) ...[
                      _fila(x),
                      Divider(height: 1, color: paleta.borde),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _fila(Map<String, dynamic> x) {
    return switch (tipo) {
      'bitacora-movimientos' => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: InsigniaCultura(
            texto: '${x['categoria'] ?? ''}',
            tono: '${x['categoria']}' == 'VENTAS'
                ? TonoInsignia.verde
                : '${x['categoria']}' == 'CAJA'
                    ? TonoInsignia.azul
                    : '${x['categoria']}' == 'INVENTARIO'
                        ? TonoInsignia.ambar
                        : TonoInsignia.gris,
          ),
          title: Text('${x['referencia'] ?? ''} · ${x['descripcion'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text('${_fechaCorta(x['fecha'])} · ${x['sucursal'] ?? ''} · ${x['usuario'] ?? ''}${x['estado'] != null ? ' · ${x['estado']}' : ''}'),
          trailing: x['monto'] != null
              ? Text(_soles(x['monto']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]))
              : (x['cantidad'] != null ? Text('${x['cantidad']}', style: const TextStyle(fontWeight: FontWeight.w600)) : null),
        ),
      'movimientos-inventario' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['producto'] ?? ''} (${x['sku'] ?? '—'}) · ${x['tipo'] ?? ''}'),
          subtitle: Text('${_fechaCorta(x['fecha'])} · ${x['sucursal'] ?? ''}${x['lote'] != null ? ' · Lote ${x['lote']}' : ''}${x['usuario'] != null ? ' · ${x['usuario']}' : ''}'),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                (double.tryParse('${x['entrada'] ?? 0}') ?? 0) > 0 ? '+${x['entrada']}' : '-${x['salida'] ?? 0}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: (double.tryParse('${x['entrada'] ?? 0}') ?? 0) > 0 ? paleta.verdeTexto : paleta.rojoTexto,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text('Saldo: ${x['saldo_cantidad'] ?? 0}', style: TextStyle(fontSize: 11, color: paleta.tenue)),
            ],
          ),
        ),
      'movimientos-caja' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['concepto'] ?? ''} · ${x['metodo_pago'] ?? ''}'),
          subtitle: Text('${_fechaCorta(x['fecha'])} · ${x['sucursal'] ?? ''} · ${x['usuario'] ?? ''}${x['descripcion'] != null ? ' · ${x['descripcion']}' : ''}'),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${x['tipo'] == 'EGRESO' ? '-' : '+'}${_soles(x['monto'])}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: x['tipo'] == 'EGRESO' ? paleta.rojoTexto : paleta.verdeTexto,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (x['estado'] == 'ANULADO') const InsigniaCultura(texto: 'ANULADO', tono: TonoInsignia.rojo),
            ],
          ),
        ),
      'devoluciones' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['tipo'] ?? ''} · Ticket ${x['numero_venta'] ?? ''} (${x['cliente'] ?? 'Público'})'),
          subtitle: Text('${_fechaCorta(x['fecha'])} · ${x['sucursal'] ?? ''} · ${x['motivo'] ?? ''} · ${x['usuario'] ?? ''}'),
          trailing: Text(_soles(x['monto_reembolsado'] ?? x['total']), style: TextStyle(fontWeight: FontWeight.w700, color: paleta.rojoTexto, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      'ajustes-transferencias' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['clase']}: ${x['numero'] ?? ''} · ${x['subtipo'] ?? ''}'),
          subtitle: Text(
            '${_fechaCorta(x['fecha'])} · ${x['sucursal_origen'] ?? ''}${x['sucursal_destino'] != null ? ' → ${x['sucursal_destino']}' : ''} · ${x['cantidad_lineas'] ?? 0} líns. · ${x['motivo'] ?? ''}',
          ),
          trailing: InsigniaCultura(
            texto: '${x['estado'] ?? ''}',
            tono: '${x['estado']}' == 'APLICADO' || '${x['estado']}' == 'RECIBIDA' ? TonoInsignia.verde : TonoInsignia.azul,
          ),
        ),
      'producciones' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['producto'] ?? ''} (${x['cantidad'] ?? 0} und.)'),
          subtitle: Text('${_fechaCorta(x['fecha'])} · ${x['sucursal'] ?? ''} · ${x['usuario'] ?? ''}${x['observacion'] != null ? ' · ${x['observacion']}' : ''}'),
          trailing: x['costo_total'] != null
              ? Text(_soles(x['costo_total']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]))
              : null,
        ),
      'cuentas-por-pagar' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['proveedor'] ?? ''} · ${x['documento'] ?? ''}'),
          subtitle: Text('${x['sucursal'] ?? ''} · Emisión ${_fechaCorta(x['fecha_emision'])} · Vence ${_fechaCorta(x['fecha_vencimiento'])}'),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Saldo: ${_soles(x['saldo'])}', style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
              InsigniaCultura(
                texto: '${x['estado'] ?? ''}',
                tono: '${x['estado']}' == 'PAGADA' ? TonoInsignia.verde : '${x['estado']}' == 'PARCIAL' ? TonoInsignia.ambar : TonoInsignia.rojo,
              ),
            ],
          ),
        ),
      'ventas-diarias' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['fecha']} · ${x['sucursal'] ?? 'Consolidado'}'),
          subtitle: Text('${x['cantidad_ventas']} ventas · Prom: ${_soles(x['ticket_promedio'])}'),
          trailing: Text(_soles(x['ventas_netas']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'ventas-por-producto' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['descripcion']}'),
          subtitle: Text('Cant: ${x['cantidad']}${x['utilidad_bruta'] != null ? ' · Utilidad: ${_soles(x['utilidad_bruta'])}' : ''}'),
          trailing: Text(_soles(x['total_vendido']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'ventas-por-metodo' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['metodo']}'),
          subtitle: Text('${x['tipo']} · ${x['operaciones']} operaciones'),
          trailing: Text(_soles(x['total']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'ventas-por-empleado' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['empleado']}'),
          subtitle: Text('${x['cantidad_ventas']} ventas · Prom: ${_soles(x['ticket_promedio'])}'),
          trailing: Text(_soles(x['total_ventas']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'ventas-por-cliente' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['cliente']}'),
          subtitle: Text('${x['compras']} compras · Saldo: ${_soles(x['saldo_pendiente'])}'),
          trailing: Text(_soles(x['total_comprado']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'jornadas' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['fecha_operacion']} · ${x['sucursal']}'),
          subtitle: Text('${x['estado']} · ${x['cantidad_ventas']} ventas · Inicial ${_soles(x['monto_inicial'])}'),
          trailing: Text(_soles(x['total_ventas']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'turnos-arqueos' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['caja']} · ${x['abierto_por']}'),
          subtitle: Text('${x['sucursal']} · ${x['estado']} · Dif: ${_soles(x['diferencia'])}'),
          trailing: Text(_soles(x['monto_final'] ?? x['monto_inicial']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      'inventario-valorizado' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['nombre']} (${x['sku']})'),
          subtitle: Text('${x['sucursal']} · Stock: ${x['cantidad']} ${x['unidad_base']}'),
          trailing: x['valor_total'] != null
              ? Text(_soles(x['valor_total']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]))
              : Text('${x['cantidad']}'),
        ),
      'bajo-stock' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['nombre']} (${x['sku']})'),
          subtitle: Text('${x['sucursal']} · Hay ${x['cantidad']} / Mín ${x['stock_minimo']}'),
          trailing: InsigniaCultura(texto: 'Pedir ${x['cantidad_sugerida']}', tono: TonoInsignia.ambar),
        ),
      'lotes-por-vencer' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['nombre']} · Lote ${x['lote']}'),
          subtitle: Text('${x['sucursal']} · Vence ${x['fecha_vencimiento']} (${x['dias_restantes']}d)'),
          trailing: InsigniaCultura(texto: '${x['estado']}', tono: x['estado'] == 'VENCIDO' ? TonoInsignia.rojo : TonoInsignia.ambar),
        ),
      _ => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${x['tipo_documento']} ${(x['serie'] ?? '')}-${(x['numero'] ?? '')}'),
          subtitle: Text('${x['sucursal']} · ${x['proveedor'] ?? 'Sin proveedor'} · ${x['fecha_emision']}'),
          trailing: Text(_soles(x['total']), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
    };
  }

  Widget _vistaResumenFinanciero(BuildContext context) {
    final tendencia = (datos['tendencia_diaria'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final porMetodo = (datos['por_metodo'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final porCajero = (datos['por_cajero'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final tickets = (datos['tickets'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final margen = (datos['margen_rentabilidad'] as num?)?.toStringAsFixed(1) ?? '0.0';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (_, box) {
          final cols = box.maxWidth >= 900 ? 4 : box.maxWidth >= 540 ? 2 : 1;
          final w = cols == 1 ? box.maxWidth : (box.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: w,
                child: KpiCultura(
                  etiqueta: 'Ventas netas',
                  icono: Icons.trending_up,
                  valor: _soles(datos['ventas_netas']),
                  detalle: 'Bruto ${_soles(datos['ventas_brutas'])} · Desc. ${_soles(datos['total_descuentos'])}',
                ),
              ),
              SizedBox(
                width: w,
                child: KpiCultura(
                  etiqueta: 'Utilidad neta',
                  icono: Icons.account_balance_wallet_outlined,
                  valor: _soles(datos['utilidad_neta']),
                  detalle: 'Margen $margen%',
                ),
              ),
              SizedBox(
                width: w,
                child: KpiCultura(
                  etiqueta: 'Gastos totales',
                  icono: Icons.payments_outlined,
                  valor: _soles(datos['total_gastos']),
                  detalle: 'Oper. ${_soles(datos['gastos_operativos'])} · Desc. ${_soles(datos['gastos_descuentos'])}',
                ),
              ),
              SizedBox(
                width: w,
                child: KpiCultura(
                  etiqueta: 'Ticket promedio',
                  icono: Icons.receipt_long_outlined,
                  valor: _soles(datos['ticket_promedio']),
                  detalle: '${datos['cantidad_ventas'] ?? 0} ventas · ${datos['clientes_activos'] ?? 0} clientes',
                ),
              ),
            ],
          );
        }),
        const SizedBox(height: 14),
        if (tendencia.isNotEmpty) ...[
          TarjetaCultura(
            titulo: 'Evolución diaria',
            child: GraficoColumnas(datos: [
              for (final x in tendencia.take(14))
                DatoGrafico(etiqueta: _etiquetaDia(x['fecha']), valor: double.tryParse('${x['total'] ?? 0}') ?? 0),
            ]),
          ),
          const SizedBox(height: 14),
        ],
        if (porMetodo.isNotEmpty) ...[
          TarjetaCultura(
            titulo: 'Recaudado por método',
            child: GraficoBarras(datos: [
              for (final m in porMetodo)
                DatoGrafico(
                  etiqueta: '${m['metodo'] ?? ''}',
                  nota: '${m['operaciones'] ?? 0} op.',
                  valor: double.tryParse('${m['total'] ?? 0}') ?? 0,
                ),
            ]),
          ),
          const SizedBox(height: 14),
        ],
        TarjetaCultura(
          titulo: 'Rendimiento por cajero (${porCajero.length})',
          child: porCajero.isEmpty
              ? const EstadoVacio(texto: 'Sin cajeros en este periodo')
              : Column(
                  children: [
                    for (final c in porCajero) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${c['nombre']} (${c['rol']})'),
                        subtitle: Text(
                          '${c['cantidad_ventas']} ventas · ${(c['participacion_porc'] as num?)?.toStringAsFixed(1) ?? '0.0'}% · '
                          'Efec ${_soles(c['efectivo'])} · Tarj ${_soles(c['tarjeta'])} · Yape ${_soles(c['yape_plin'])}',
                        ),
                        trailing: Text(
                          _soles(c['total_recaudado']),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                      ),
                      Divider(height: 1, color: paleta.borde),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 14),
        TarjetaCultura(
          titulo: 'Detalle de tickets (${tickets.length})',
          child: tickets.isEmpty
              ? const EstadoVacio(texto: 'Sin tickets para este filtro')
              : Column(
                  children: [
                    for (final t in tickets) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${t['numero_completo']} · ${t['cliente']}'),
                        subtitle: Text('${t['cajero']} · ${t['metodo_pago']} · ${t['cantidad_articulos']} art.'),
                        trailing: Text(
                          _soles(t['total']),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                      ),
                      Divider(height: 1, color: paleta.borde),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
