import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/caja.dart';
import '../estado/sesion.dart';
import '../estado/sincronizacion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';

class PantallaDashboard extends ConsumerStatefulWidget {
  const PantallaDashboard({
    super.key,
    required this.irAVender,
    required this.irACaja,
    required this.irAVentas,
    required this.abrirMovimiento,
  });

  final VoidCallback irAVender;
  final VoidCallback irACaja;
  final VoidCallback irAVentas;
  final void Function(String tipo) abrirMovimiento;

  @override
  ConsumerState<PantallaDashboard> createState() => _PantallaDashboardState();
}

/// Compara lo vendido hoy con ayer. Como el día aún no termina, si va por debajo
/// se muestra en tono neutro («62% de lo vendido ayer») en vez de marcarlo como caída.
VariacionKpi? variacionVsAyer(double hoy, double ayer) {
  if (ayer <= 0) return null;
  if (hoy >= ayer) {
    final pct = ((hoy - ayer) / ayer * 100).round();
    return pct == 0 ? const VariacionKpi('Igual que ayer', TonoVariacion.neutro) : VariacionKpi('$pct% sobre ayer', TonoVariacion.sube);
  }
  return VariacionKpi('${(hoy / ayer * 100).round()}% de lo vendido ayer', TonoVariacion.neutro);
}

String _haceCuanto(Duration d) {
  if (d.inSeconds < 30) return 'hace un momento';
  if (d.inMinutes < 1) return 'hace menos de 1 min';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  return 'hace ${d.inHours} h';
}

class _PantallaDashboardState extends ConsumerState<PantallaDashboard> {
  /// El resumen se refresca solo mientras la app está en primer plano.
  static const _intervaloRefresco = Duration(seconds: 60);

  Map<String, dynamic>? _dash;
  bool _cargando = true;
  bool _offline = false;
  String? _error;
  bool _consolidado = false;
  String _vistaTendencia = '7d';
  String? _sucursalCargada;
  DateTime? _actualizadoEn;
  Timer? _refresco;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
    _refresco = Timer.periodic(_intervaloRefresco, (_) {
      final enPrimerPlano = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      if (mounted && enPrimerPlano && !_cargando) _cargar();
    });
  }

  @override
  void dispose() {
    _refresco?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    final s = ref.read(sesionActivaProvider);
    _sucursalCargada = s.sucursalId;
    if (!s.puede('dashboard.ver')) {
      setState(() => _cargando = false);
      return;
    }
    // `_offline` se conserva hasta saber el resultado, para que el aviso no parpadee en cada refresco automático.
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiProvider).get('/dashboard', sinSucursal: _consolidado);
      if (!mounted) return;
      setState(() {
        _dash = r;
        _cargando = false;
        _offline = false;
        _error = null;
        _actualizadoEn = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      final errApi = ErrorApi.de(e);
      setState(() {
        _offline = errApi.sinConexion;
        _error = errApi.sinConexion ? null : errApi.mensaje;
        _cargando = false;
      });
    }
  }

  String _solesTexto(Object? valor) {
    final c = Dinero.leer(valor);
    return c != null ? Dinero.mostrar(c) : 'S/ 0.00';
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    final p = context.paleta;
    final api = ref.watch(apiProvider);
    final turnoLocal = ref.watch(cajaProvider).value;
    final ventasLocales = ref.watch(ventasTurnoProvider).value ?? const [];
    final sync = ref.watch(syncProvider);

    if (!s.puede('dashboard.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso al resumen de inicio'));
    }

    final ancho = MediaQuery.sizeOf(context).width;
    final colsKpi = ancho >= 1024 ? 4 : ancho >= 640 ? 2 : 1;
    final d = _dash;
    final jornada = d?['jornada'] as Map<String, dynamic>?;

    final tendencia = [
      for (final x in (d?['tendencia'] as List<dynamic>? ?? const []))
        DatoGrafico(
          etiqueta: '${(x as Map)['fecha'] ?? ''}'.length >= 10 ? '${x['fecha']}'.substring(5, 10) : '${x['fecha']}',
          valor: double.tryParse('${x['total'] ?? 0}') ?? 0,
        ),
    ];
    final tendenciaMensual = [
      for (final x in (d?['tendencia_mensual'] as List<dynamic>? ?? const []))
        DatoGrafico(
          etiqueta: '${(x as Map)['etiqueta'] ?? x['mes'] ?? ''}',
          valor: double.tryParse('${x['total'] ?? 0}') ?? 0,
        ),
    ];
    final resumenMes = d?['resumen_mes'] as Map<String, dynamic>?;
    final metodos = [
      for (final x in (d?['cobros_por_metodo'] as List<dynamic>? ?? const []))
        DatoGrafico(
          etiqueta: '${(x as Map)['metodo'] ?? ''}',
          nota: '${x['operaciones'] ?? 0} op.',
          valor: double.tryParse('${x['total'] ?? 0}') ?? 0,
        ),
    ];
    final top = (d?['top_productos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final reponer = (d?['reponer_pronto'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

    final totalLocal = ventasLocales.where((v) => v.estado != 'RECHAZADA').fold<int>(0, (acc, v) => acc + v.total);
    // `tendencia` trae exactamente 7 días terminando hoy (el backend completa los días sin ventas con 0).
    final serieVentas = [for (final t in tendencia) t.valor];
    final vsAyer = serieVentas.length >= 2 ? variacionVsAyer(serieVentas.last, serieVentas[serieVentas.length - 2]) : null;
    final actualizado = _actualizadoEn;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Inicio',
              descripcion: _consolidado
                  ? 'Resumen consolidado (${s.sucursales.length} sucursales)'
                  : 'Resumen operativo en ${s.sucursal}',
              acciones: [
                if (s.sucursales.length > 1)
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
                TextButton.icon(
                  onPressed: _cargando ? null : _cargar,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(
                    _cargando
                        ? 'Actualizando…'
                        : actualizado != null
                            ? 'Actualizado ${_haceCuanto(DateTime.now().difference(actualizado))}'
                            : 'Actualizar',
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: TextButton.styleFrom(foregroundColor: p.tenue),
                ),
                if (s.puede('caja.ingreso') && turnoLocal != null)
                  OutlinedButton.icon(
                    onPressed: () => widget.abrirMovimiento('INGRESO'),
                    icon: Icon(Icons.arrow_downward, size: 16, color: p.verdeTexto),
                    label: const Text('Ingreso'),
                  ),
                if (s.puede('caja.egreso') && turnoLocal != null)
                  OutlinedButton.icon(
                    onPressed: () => widget.abrirMovimiento('EGRESO'),
                    icon: Icon(Icons.arrow_upward, size: 16, color: p.rojoTexto),
                    label: const Text('Egreso'),
                  ),
                if (s.puede('ventas.crear'))
                  FilledButton.icon(
                    onPressed: widget.irAVender,
                    icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                    label: const Text('Nueva venta'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_offline || sync.enLinea == false) ...[
              const BannerAviso(
                texto: 'Modo sin conexión: mostrando datos locales del turno activo. Se sincronizará al volver la red.',
                tono: TonoInsignia.azul,
                icono: Icons.cloud_off_outlined,
              ),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              BannerAviso(
                texto: 'No se pudo cargar el resumen: $_error',
                tono: TonoInsignia.rojo,
                icono: Icons.error_outline,
                accion: TextButton(onPressed: _cargar, child: const Text('Reintentar')),
              ),
              const SizedBox(height: 12),
            ],
            if (_consolidado && (d?['consolidado'] == true || s.sucursales.length > 1)) ...[
              BannerAviso(
                texto: 'Vista global activa: combinando ventas, gastos y stock de todas las sucursales.',
                tono: TonoInsignia.verde,
                icono: Icons.store_mall_directory_outlined,
              ),
              const SizedBox(height: 12),
            ],
            LayoutBuilder(builder: (_, box) {
              final dosCols = box.maxWidth >= 700;
              final wEmp = dosCols ? (box.maxWidth - 12) * 0.42 : box.maxWidth;
              final wJor = dosCols ? (box.maxWidth - 12) * 0.58 : box.maxWidth;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: wEmp,
                    child: TarjetaCultura(
                      child: Row(
                        children: [
                          ImagenRed(api: api, url: s.logoUrl, tamano: 48, radio: 10),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Flexible(child: Text(s.empresa, style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta), overflow: TextOverflow.ellipsis)),
                                  const SizedBox(width: 8),
                                  const InsigniaCultura(texto: 'PEN · S/', tono: TonoInsignia.verde),
                                ]),
                                const SizedBox(height: 2),
                                Text('${s.sucursal} · ${s.sucursales.length} sede(s)', style: TextStyle(fontSize: 12, color: p.tenue)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: wJor,
                    child: BannerAviso(
                      tono: (jornada?['estado'] == 'ABIERTA' || turnoLocal != null) ? TonoInsignia.verde : TonoInsignia.ambar,
                      icono: Icons.calendar_today_outlined,
                      texto: jornada != null
                          ? (jornada['estado'] == 'ABIERTA'
                              ? 'Jornada abierta por ${(jornada['abierta_por'] as Map?)?['nombre'] ?? ''} · Inicial ${_solesTexto(jornada['monto_inicial'])}'
                              : 'Jornada cerrada · ${jornada['cantidad_ventas'] ?? 0} ventas (${_solesTexto(jornada['total_ventas'])})')
                          : (turnoLocal != null ? 'Turno local abierto · Inicial ${Dinero.mostrar(turnoLocal.montoInicial)}' : 'Sin jornada ni turno abierto hoy.'),
                      accion: TextButton(onPressed: widget.irACaja, child: const Text('Caja')),
                    ),
                  ),
                ],
              );
            }),
            const SizedBox(height: 16),
            if (_cargando && d == null)
              LayoutBuilder(builder: (_, box) {
                final w = colsKpi == 1 ? box.maxWidth : (box.maxWidth - (colsKpi - 1) * 12) / colsKpi;
                return PulsoEsqueleto(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (var i = 0; i < 4; i++)
                            Container(
                              width: w,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(color: p.superficie, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  BloqueEsqueleto(ancho: w * 0.45, alto: 12),
                                  const SizedBox(height: 12),
                                  BloqueEsqueleto(ancho: w * 0.6, alto: 22),
                                  const SizedBox(height: 10),
                                  BloqueEsqueleto(ancho: w * 0.35, alto: 10),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        height: 200,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: p.superficie, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final h in const [0.45, 0.7, 0.55, 0.85, 0.6, 0.95, 0.4])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: FractionallySizedBox(heightFactor: h, alignment: Alignment.bottomCenter, child: const BloqueEsqueleto(alto: double.infinity, radio: 4)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              })
            else ...[
              LayoutBuilder(builder: (_, box) {
                final w = colsKpi == 1 ? box.maxWidth : (box.maxWidth - (colsKpi - 1) * 12) / colsKpi;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: w,
                      child: KpiCultura(
                        etiqueta: 'Vendido hoy',
                        icono: Icons.trending_up,
                        valor: d != null ? _solesTexto(d['total_vendido']) : Dinero.mostrar(totalLocal),
                        variacion: d != null ? vsAyer : null,
                        serie: d != null && serieVentas.length > 1 ? serieVentas : null,
                        detalle: d != null ? '${d['cantidad_ventas'] ?? 0} ventas' : '${ventasLocales.length} en este turno',
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: KpiCultura(
                        etiqueta: 'Ticket promedio',
                        icono: Icons.receipt_long_outlined,
                        valor: d != null ? _solesTexto(d['ticket_promedio']) : '—',
                        detalle: s.sucursal,
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: KpiCultura(
                        etiqueta: 'Clientes nuevos',
                        icono: Icons.person_add_outlined,
                        valor: '${d?['clientes_nuevos'] ?? 0}',
                        detalle: 'Registrados hoy',
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: KpiCultura(
                        etiqueta: 'Sin stock',
                        icono: Icons.inventory_2_outlined,
                        valor: '${d?['sin_stock'] ?? 0}',
                        detalle: '${reponer.length} por reponer',
                      ),
                    ),
                  ],
                );
              }),
              if (resumenMes != null) ...[
                const SizedBox(height: 12),
                LayoutBuilder(builder: (_, box) {
                  final w = colsKpi == 1 ? box.maxWidth : (box.maxWidth - (colsKpi - 1) * 12) / colsKpi;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: w,
                        child: KpiCultura(
                          etiqueta: 'Ingresos del mes',
                          icono: Icons.calendar_month_outlined,
                          valor: _solesTexto(resumenMes['ingresos']),
                          detalle: 'Acumulado mes actual',
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: KpiCultura(
                          etiqueta: 'Gastos operativos (mes)',
                          icono: Icons.payments_outlined,
                          valor: _solesTexto(resumenMes['gastos_operativos']),
                          detalle: 'Descuentos: ${_solesTexto(resumenMes['descuentos'])}',
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: KpiCultura(
                          etiqueta: 'Utilidad neta (mes)',
                          icono: Icons.account_balance_wallet_outlined,
                          valor: _solesTexto(resumenMes['utilidad']),
                          detalle: _consolidado ? 'Todas las sedes' : s.sucursal,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: KpiCultura(
                          etiqueta: 'Clientes activos (mes)',
                          icono: Icons.groups_outlined,
                          valor: '${resumenMes['clientes_activos'] ?? 0}',
                          detalle: 'Con compras este mes',
                        ),
                      ),
                    ],
                  );
                }),
              ],
              const SizedBox(height: 16),
              if (d != null) ...[
                LayoutBuilder(builder: (_, box) {
                  final dos = box.maxWidth >= 760;
                  final wTend = dos ? (box.maxWidth - 16) * 0.60 : box.maxWidth;
                  final wPagos = dos ? (box.maxWidth - 16) * 0.40 : box.maxWidth;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: wTend,
                        child: TarjetaCultura(
                          titulo: _vistaTendencia == '6m' ? 'Tendencia de ventas (6 meses)' : 'Tendencia de ventas (7 días)',
                          acciones: SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(value: '7d', label: Text('7 días')),
                              ButtonSegment(value: '6m', label: Text('6 meses')),
                            ],
                            selected: {_vistaTendencia},
                            onSelectionChanged: (v) => setState(() => _vistaTendencia = v.first),
                          ),
                          child: GraficoColumnas(datos: _vistaTendencia == '6m' ? tendenciaMensual : tendencia),
                        ),
                      ),
                      SizedBox(
                        width: wPagos,
                        child: TarjetaCultura(
                          titulo: 'Cómo te pagan hoy',
                          child: GraficoBarras(datos: metodos),
                        ),
                      ),
                    ],
                  );
                }),
                const SizedBox(height: 16),
                LayoutBuilder(builder: (_, box) {
                  final dos = box.maxWidth >= 760;
                  final wMitad = dos ? (box.maxWidth - 16) / 2 : box.maxWidth;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: wMitad,
                        child: TarjetaCultura(
                          titulo: 'Top productos hoy',
                          acciones: TextButton(onPressed: widget.irAVentas, child: const Text('Ver ventas')),
                          child: top.isEmpty
                              ? const EstadoVacio(texto: 'Sin ventas hoy')
                              : Column(
                                  children: [
                                    for (var i = 0; i < top.length; i++)
                                      ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: CircleAvatar(
                                          radius: 13,
                                          backgroundColor: p.superficieAlt,
                                          child: Text('${i + 1}', style: TextStyle(fontSize: 12, color: p.tenue)),
                                        ),
                                        title: Text('${top[i]['descripcion'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                        subtitle: Text('${top[i]['cantidad'] ?? 0} und.'),
                                        trailing: Text(_solesTexto(top[i]['total']), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                      SizedBox(
                        width: wMitad,
                        child: TarjetaCultura(
                          titulo: 'Reponer pronto',
                          child: reponer.isEmpty
                              ? const EstadoVacio(texto: 'Todo el stock sobre el mínimo')
                              : Column(
                                  children: [
                                    for (final r in reponer)
                                      ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text('${r['nombre'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                        subtitle: Text('Hay ${r['cantidad'] ?? 0} · mín. ${r['stock_minimo'] ?? 0}'),
                                        trailing: InsigniaCultura(
                                          texto: 'Pedir ${r['cantidad_sugerida'] ?? 0}',
                                          tono: (double.tryParse('${r['cantidad'] ?? 0}') ?? 0) <= 0 ? TonoInsignia.rojo : TonoInsignia.ambar,
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  );
                }),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
