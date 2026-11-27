import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';

final _fmtApi = DateFormat('yyyy-MM-dd');

class _DefReporte {
  const _DefReporte(this.id, this.titulo, this.permiso, this.usaFechas);
  final String id, titulo, permiso;
  final bool usaFechas;
}

const _reportes = [
  _DefReporte('ventas-diarias', 'Ventas diarias', 'reportes.financieros', true),
  _DefReporte('ventas-por-producto', 'Ventas por producto', 'reportes.financieros', true),
  _DefReporte('ventas-por-metodo', 'Ventas por método', 'reportes.financieros', true),
  _DefReporte('ventas-por-empleado', 'Ventas por empleado', 'reportes.financieros', true),
  _DefReporte('ventas-por-cliente', 'Ventas por cliente', 'reportes.financieros', true),
  _DefReporte('jornadas', 'Jornadas', 'reportes.financieros', true),
  _DefReporte('turnos-arqueos', 'Turnos y arqueos', 'reportes.financieros', true),
  _DefReporte('inventario-valorizado', 'Inventario valorizado', 'reportes.operativos', false),
  _DefReporte('bajo-stock', 'Bajo stock', 'reportes.operativos', false),
  _DefReporte('lotes-por-vencer', 'Lotes por vencer', 'reportes.operativos', false),
  _DefReporte('compras', 'Compras', 'reportes.operativos', true),
];

class PantallaReportes extends ConsumerStatefulWidget {
  const PantallaReportes({super.key});

  @override
  ConsumerState<PantallaReportes> createState() => _PantallaReportesState();
}

class _PantallaReportesState extends ConsumerState<PantallaReportes> {
  String? _tipo;
  bool _consolidado = false;
  DateTime _desde = DateTime.now().subtract(const Duration(days: 29));
  DateTime _hasta = DateTime.now();
  bool _cargando = true;
  bool _exportando = false;
  bool _offline = false;
  Map<String, dynamic>? _datos;
  String? _sucursalCargada;

  List<_DefReporte> _visibles(Sesion s) => [for (final r in _reportes) if (s.puede(r.permiso)) r];

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    final s = ref.read(sesionActivaProvider);
    _sucursalCargada = s.sucursalId;
    final vis = _visibles(s);
    if (vis.isEmpty) {
      setState(() => _cargando = false);
      return;
    }
    _tipo ??= vis.first.id;
    final def = vis.firstWhere((r) => r.id == _tipo, orElse: () => vis.first);
    _tipo = def.id;

    setState(() {
      _cargando = true;
      _offline = false;
    });
    try {
      final r = await ref.read(apiProvider).get(
            '/reportes/${def.id}',
            sinSucursal: _consolidado,
            query: {
              if (def.usaFechas) 'desde': _fmtApi.format(_desde),
              if (def.usaFechas) 'hasta': _fmtApi.format(_hasta),
            },
          );
      if (!mounted) return;
      setState(() {
        _datos = r;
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

  Future<void> _exportarCsv(_DefReporte def) async {
    setState(() => _exportando = true);
    try {
      final csv = await ref.read(apiProvider).getTexto(
        '/reportes/${def.id}',
        sinSucursal: _consolidado,
        query: {
          'formato': 'csv',
          if (def.usaFechas) 'desde': _fmtApi.format(_desde),
          if (def.usaFechas) 'hasta': _fmtApi.format(_hasta),
        },
      );
      await Printing.sharePdf(bytes: utf8.encode(csv), filename: '${def.id}.csv');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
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
    final actual = vis.firstWhere((r) => r.id == _tipo, orElse: () => vis.first);
    final p = context.paleta;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Reportes',
              descripcion: '11 reportes financieros y operativos por sucursal o consolidado',
              acciones: [
                FilledButton.icon(
                  onPressed: _exportando || _cargando ? null : () => _exportarCsv(actual),
                  icon: const Icon(Icons.download_outlined, size: 17),
                  label: Text(_exportando ? 'Exportando…' : 'Exportar CSV'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TarjetaCultura(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in vis)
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
                            setState(() {
                              _desde = DateTime.now();
                              _hasta = DateTime.now();
                            });
                            _cargar();
                          },
                        ),
                        ActionChip(
                          label: const Text('7 días'),
                          onPressed: () {
                            setState(() {
                              _desde = DateTime.now().subtract(const Duration(days: 6));
                              _hasta = DateTime.now();
                            });
                            _cargar();
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_offline)
              const BannerAviso(texto: 'Los reportes analíticos requieren conexión al servidor.', tono: TonoInsignia.ambar)
            else if (_cargando)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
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

  @override
  Widget build(BuildContext context) {
    final items = (datos['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tipo == 'ventas-diarias' && items.isNotEmpty) ...[
          TarjetaCultura(
            titulo: 'Evolución de ventas netas',
            child: GraficoColumnas(datos: [
              for (final x in items.take(14))
                DatoGrafico(etiqueta: '${x['fecha']}'.substring(5, 10), valor: double.tryParse('${x['ventas_netas'] ?? 0}') ?? 0),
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
}
