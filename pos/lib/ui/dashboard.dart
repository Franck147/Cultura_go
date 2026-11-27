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

class _PantallaDashboardState extends ConsumerState<PantallaDashboard> {
  Map<String, dynamic>? _dash;
  bool _cargando = true;
  bool _offline = false;
  String? _sucursalCargada;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    final s = ref.read(sesionActivaProvider);
    _sucursalCargada = s.sucursalId;
    if (!s.puede('dashboard.ver')) {
      setState(() => _cargando = false);
      return;
    }
    setState(() {
      _cargando = true;
      _offline = false;
    });
    try {
      final r = await ref.read(apiProvider).get('/dashboard');
      if (!mounted) return;
      setState(() {
        _dash = r;
        _cargando = false;
      });
    } on ErrorApi catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = e.sinConexion;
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

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Inicio',
              descripcion: 'Resumen operativo en ${s.sucursal}',
              acciones: [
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
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: ancho >= 960 ? (ancho - 320) * 0.42 : double.infinity,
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
                  width: ancho >= 960 ? (ancho - 320) * 0.56 : double.infinity,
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
            ),
            const SizedBox(height: 16),
            if (_cargando && d == null)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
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
                        detalle: d != null ? '${d['cantidad_ventas'] ?? 0} ventas' : '${ventasLocales.length} en este turno',
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: KpiCultura(
                        etiqueta: 'Ticket promedio',
                        icono: Icons.receipt_long_outlined,
                        valor: d != null ? _solesTexto(d['ticket_promedio']) : '—',
                        detalle: 'Sucursal ${s.sucursal}',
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
              const SizedBox(height: 16),
              if (d != null) ...[
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    SizedBox(
                      width: ancho >= 1024 ? (ancho - 300) * 0.6 : double.infinity,
                      child: TarjetaCultura(
                        titulo: 'Tendencia de ventas (7 días)',
                        child: GraficoColumnas(datos: tendencia),
                      ),
                    ),
                    SizedBox(
                      width: ancho >= 1024 ? (ancho - 300) * 0.37 : double.infinity,
                      child: TarjetaCultura(
                        titulo: 'Cómo te pagan hoy',
                        child: GraficoBarras(datos: metodos),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    SizedBox(
                      width: ancho >= 1024 ? (ancho - 300) * 0.48 : double.infinity,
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
                      width: ancho >= 1024 ? (ancho - 300) * 0.48 : double.infinity,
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
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
