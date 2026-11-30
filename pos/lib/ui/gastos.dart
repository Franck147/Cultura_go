import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import 'caja.dart';
import 'componentes.dart';
import 'tema.dart';
import '../nucleo/fechas.dart';

final _dia = DateFormat('yyyy-MM-dd');
final _fechaHora = DateFormat('dd/MM HH:mm', 'es_PE');

/// Gastos y salidas de caja de la sucursal: egresos manuales, pagos y
/// descuentos a clientes (enlazados a su ticket). Requiere conexión.
class PantallaGastos extends ConsumerStatefulWidget {
  const PantallaGastos({super.key});

  @override
  ConsumerState<PantallaGastos> createState() => _PantallaGastosState();
}

class _PantallaGastosState extends ConsumerState<PantallaGastos> {
  String _periodo = 'mes';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _items = const [];
  String? _sucursalCargada;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  (String, String) get _rango {
    final hoy = ahoraLima();
    return switch (_periodo) {
      'hoy' => (_dia.format(hoy), _dia.format(hoy)),
      'semana' => (_dia.format(hoy.subtract(Duration(days: hoy.weekday - 1))), _dia.format(hoy)),
      _ => (_dia.format(DateTime(hoy.year, hoy.month)), _dia.format(hoy)),
    };
  }

  Future<void> _cargar() async {
    _sucursalCargada = ref.read(sesionActivaProvider).sucursalId;
    setState(() {
      _cargando = true;
      _offline = false;
    });
    final (desde, hasta) = _rango;
    try {
      final r = await ref.read(apiProvider).get('/movimientos-caja', query: {'tipo': 'EGRESO', 'desde': desde, 'hasta': hasta, 'limit': 200});
      if (!mounted) return;
      setState(() {
        _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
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

  /// Descuento a cliente: se elige el ticket y lo rebajado sale como egreso enlazado a esa venta.
  Future<void> _registrarDescuento() async {
    final elegida = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _SelectorVenta());
    if (elegida == null || !mounted) return;
    try {
      final detalle = await ref.read(apiProvider).get('/ventas/${elegida['id']}');
      if (!mounted) return;
      if (await abrirDialogoDescuentoGastos(context, detalle)) _cargar();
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
    if (!s.puede('turnos.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a los movimientos de caja'));
    }
    final p = context.paleta;
    final vigentes = _items.where((m) => m['estado'] == 'REGISTRADO').toList();
    int monto(Map<String, dynamic> m) => Dinero.leer(m['monto']) ?? 0;
    final total = vigentes.fold<int>(0, (a, m) => a + monto(m));
    final descuentos = vigentes.where((m) => m['venta_id'] != null).fold<int>(0, (a, m) => a + monto(m));

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Gastos y salidas',
              descripcion: 'Pagos operativos, retiros y descuentos a clientes enlazados a su ticket',
              acciones: [
                if (s.puede('caja.egreso'))
                  OutlinedButton.icon(
                    onPressed: _offline ? null : _registrarDescuento,
                    icon: const Icon(Icons.percent, size: 17),
                    label: const Text('Registrar descuento'),
                  ),
                if (s.puede('caja.egreso'))
                  FilledButton.icon(
                    onPressed: _offline
                        ? null
                        : () async {
                            if (await abrirDialogoMovimientoCaja(context, tipoInicial: 'EGRESO')) _cargar();
                          },
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Registrar gasto'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'hoy', label: Text('Hoy')),
                ButtonSegment(value: 'semana', label: Text('Semana')),
                ButtonSegment(value: 'mes', label: Text('Mes')),
              ],
              selected: {_periodo},
              onSelectionChanged: (v) {
                setState(() => _periodo = v.first);
                _cargar();
              },
            ),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Los gastos se consultan con conexión. Puedes registrar un egreso offline desde Caja.')
            else if (_cargando)
              const EsqueletoLista()
            else ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(width: 200, child: KpiCultura(etiqueta: 'Total de salidas', valor: Dinero.mostrar(total), icono: Icons.outbox_outlined)),
                  SizedBox(width: 200, child: KpiCultura(etiqueta: 'Descuentos a clientes', valor: Dinero.mostrar(descuentos), icono: Icons.percent)),
                  SizedBox(width: 200, child: KpiCultura(etiqueta: 'Otros gastos', valor: Dinero.mostrar(total - descuentos), icono: Icons.receipt_outlined)),
                ],
              ),
              const SizedBox(height: 14),
              TarjetaCultura(
                padding: EdgeInsets.zero,
                child: _items.isEmpty
                    ? const EstadoVacio(texto: 'Sin salidas en el período', icono: Icons.outbox_outlined)
                    : Column(
                        children: [
                          for (final (i, m) in _items.indexed)
                            Container(
                              decoration: BoxDecoration(border: i == _items.length - 1 ? null : Border(bottom: BorderSide(color: p.borde))),
                              child: ListTile(
                                title: Row(children: [
                                  Flexible(child: Text('${(m['concepto'] as Map?)?['nombre'] ?? ''}', overflow: TextOverflow.ellipsis)),
                                  if (m['venta_numero'] != null) ...[
                                    const SizedBox(width: 6),
                                    InsigniaCultura(texto: 'Ticket ${m['venta_numero']}', tono: TonoInsignia.ambar),
                                  ],
                                ]),
                                subtitle: Text([
                                  _fechaHora.format(DateTime.parse('${m['fecha']}').enLima),
                                  '${(m['metodo_pago'] as Map?)?['nombre'] ?? ''}',
                                  '${(m['usuario'] as Map?)?['nombre'] ?? ''}',
                                  if (m['descripcion'] != null) '${m['descripcion']}',
                                ].join(' · ')),
                                trailing: Text(
                                  '− ${Dinero.mostrar(monto(m))}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: m['estado'] == 'ANULADO' ? p.tenue : p.rojoTexto,
                                    decoration: m['estado'] == 'ANULADO' ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                              ),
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

/// Busca la venta (ticket o cliente, últimos 7 días) a la que se asigna un descuento.
class _SelectorVenta extends ConsumerStatefulWidget {
  const _SelectorVenta();

  @override
  ConsumerState<_SelectorVenta> createState() => _SelectorVentaState();
}

class _SelectorVentaState extends ConsumerState<_SelectorVenta> {
  final _buscar = TextEditingController();
  List<Map<String, dynamic>> _ventas = const [];
  bool _cargando = true;
  String? _error;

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
    final hoy = ahoraLima();
    try {
      final r = await ref.read(apiProvider).get('/ventas', query: {
        'desde': _dia.format(hoy.subtract(const Duration(days: 6))),
        'hasta': _dia.format(hoy),
        'estado': 'COMPLETADA',
        if (_buscar.text.trim().isNotEmpty) 'q': _buscar.text.trim(),
        'limit': 30,
      });
      if (!mounted) return;
      setState(() {
        _ventas = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ErrorApi.de(e).toString();
        _cargando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return AlertDialog(
      title: const Text('¿A qué venta corresponde el descuento?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _buscar,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _cargar(),
              decoration: InputDecoration(
                hintText: 'N.º de ticket o cliente',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _cargar),
              ),
            ),
            const SizedBox(height: 4),
            Text('Ventas de los últimos 7 días', style: TextStyle(fontSize: 12, color: p.tenue)),
            const SizedBox(height: 8),
            Flexible(
              child: _cargando
                  ? const EsqueletoLista(filas: 4)
                  : _error != null
                      ? BannerAviso(texto: _error!, tono: TonoInsignia.rojo)
                      : _ventas.isEmpty
                          ? const EstadoVacio(texto: 'Sin ventas con esa búsqueda', icono: Icons.receipt_long_outlined)
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: _ventas.length,
                              separatorBuilder: (_, _) => Divider(height: 1, color: p.borde),
                              itemBuilder: (_, i) {
                                final v = _ventas[i];
                                final fecha = DateTime.tryParse('${v['fecha_emision'] ?? ''}');
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text('${v['numero_completo']}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                                  subtitle: Text([
                                    if (fecha != null) _fechaHora.format(fecha.enLima),
                                    '${v['cliente_nombre'] ?? 'Público general'}',
                                  ].join(' · ')),
                                  trailing: Text(Dinero.mostrar(Dinero.leer(v['total']) ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  onTap: () => Navigator.pop(context, v),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))],
    );
  }
}
