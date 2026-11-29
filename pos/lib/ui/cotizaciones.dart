import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import 'componentes.dart';
import 'tema.dart';

final _fmtFecha = DateFormat('dd/MM/yyyy', 'es_PE');
final _fmtFechaHora = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');
final _fmtApi = DateFormat('yyyy-MM-dd');

TonoInsignia _tonoCotizacion(String estado) => switch (estado) {
      'CONVERTIDA' || 'ACEPTADA' => TonoInsignia.verde,
      'ENVIADA' => TonoInsignia.azul,
      'VENCIDA' => TonoInsignia.ambar,
      'RECHAZADA' || 'ANULADA' => TonoInsignia.rojo,
      _ => TonoInsignia.gris,
    };

class PantallaCotizaciones extends ConsumerStatefulWidget {
  const PantallaCotizaciones({super.key, this.irAVentas});
  final VoidCallback? irAVentas;

  @override
  ConsumerState<PantallaCotizaciones> createState() => _PantallaCotizacionesState();
}

class _PantallaCotizacionesState extends ConsumerState<PantallaCotizaciones> {
  final _buscar = TextEditingController();
  String _estado = '';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _items = const [];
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
    try {
      final r = await ref.read(apiProvider).get('/cotizaciones', query: {
        if (_buscar.text.trim().isNotEmpty) 'q': _buscar.text.trim(),
        if (_estado.isNotEmpty) 'estado': _estado,
        'limit': 50,
      });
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

  Future<void> _nuevaCotizacion() async {
    final catalogo = await ref.read(baseLocalProvider).buscar('', limite: 80);
    if (!mounted) return;
    final creada = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _HojaNuevaCotizacion(catalogo: catalogo),
    );
    if (creada == true) await _cargar();
  }

  Future<void> _verDetalle(String id) async {
    final cambio = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoDetalleCotizacion(cotizacionId: id, irAVentas: widget.irAVentas),
    );
    if (cambio == true) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('cotizaciones.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a cotizaciones'));
    }

    final p = context.paleta;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Cotizaciones',
              descripcion: 'Presupuestos por sucursal con cuentas de cobro y conversión a venta',
              acciones: [
                if (s.puede('cotizaciones.crear'))
                  FilledButton.icon(
                    onPressed: _nuevaCotizacion,
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Nueva cotización'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Cotizaciones requiere conexión con la API.', tono: TonoInsignia.ambar)
            else
              TarjetaCultura(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 260,
                          child: TextField(
                            controller: _buscar,
                            onSubmitted: (_) => _cargar(),
                            decoration: InputDecoration(
                              hintText: 'Buscar número o cliente',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _cargar),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 190,
                          child: DropdownButtonFormField<String>(
                            initialValue: _estado,
                            decoration: const InputDecoration(labelText: 'Estado'),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Todos')),
                              DropdownMenuItem(value: 'BORRADOR', child: Text('Borrador')),
                              DropdownMenuItem(value: 'ENVIADA', child: Text('Enviada')),
                              DropdownMenuItem(value: 'ACEPTADA', child: Text('Aceptada')),
                              DropdownMenuItem(value: 'CONVERTIDA', child: Text('Convertida')),
                              DropdownMenuItem(value: 'RECHAZADA', child: Text('Rechazada')),
                              DropdownMenuItem(value: 'VENCIDA', child: Text('Vencida')),
                              DropdownMenuItem(value: 'ANULADA', child: Text('Anulada')),
                            ],
                            onChanged: (v) {
                              setState(() => _estado = v ?? '');
                              _cargar();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_cargando)
                      const EsqueletoLista()
                    else if (_items.isEmpty)
                      _buscar.text.trim().isEmpty && _estado.isEmpty
                          ? EstadoVacio(
                              icono: Icons.request_quote_outlined,
                              titulo: 'Crea tu primera cotización',
                              texto: 'Arma un presupuesto, compártelo en PDF o por WhatsApp y conviértelo en venta cuando el cliente acepte.',
                              accion: s.puede('cotizaciones.crear')
                                  ? FilledButton.icon(onPressed: _nuevaCotizacion, icon: const Icon(Icons.add, size: 17), label: const Text('Nueva cotización'))
                                  : null,
                            )
                          : const EstadoVacio(texto: 'Sin cotizaciones con esos filtros', icono: Icons.request_quote_outlined)
                    else
                      Column(
                        children: [
                          for (final c in _items) ...[
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              onTap: () => _verDetalle('${c['id']}'),
                              title: Row(
                                children: [
                                  Text('${c['numero'] ?? ''}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${c['cliente_nombre'] ?? (c['cliente'] as Map?)?['nombre'] ?? 'Público general'}',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: p.tenue, fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                'Emisión: ${DateTime.tryParse('${c['fecha_emision'] ?? ''}') != null ? _fmtFecha.format(DateTime.parse('${c['fecha_emision']}').toLocal()) : '—'}'
                                '${c['fecha_vencimiento'] != null ? ' · Vence: ${DateTime.tryParse('${c['fecha_vencimiento']}') != null ? _fmtFecha.format(DateTime.parse('${c['fecha_vencimiento']}').toLocal()) : c['fecha_vencimiento']}' : ''}',
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    Dinero.mostrar(Dinero.leer(c['total']) ?? 0),
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                                  ),
                                  const SizedBox(height: 2),
                                  InsigniaCultura(texto: '${c['estado']}', tono: _tonoCotizacion('${c['estado']}')),
                                ],
                              ),
                            ),
                            Divider(height: 1, color: p.borde),
                          ],
                        ],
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

class _LineaCotizacionTemp {
  _LineaCotizacionTemp({this.varianteId, required this.descripcion, required this.precioCent})
      : cantidad = 1,
        descuentoCent = 0;
  final String? varianteId;
  final String descripcion;
  double cantidad;
  int precioCent;
  int descuentoCent;

  int get subtotalCent {
    final bruto = (cantidad * precioCent).round() - descuentoCent;
    return bruto > 0 ? bruto : 0;
  }
}

class _HojaNuevaCotizacion extends ConsumerStatefulWidget {
  const _HojaNuevaCotizacion({required this.catalogo});
  final List<ItemCatalogo> catalogo;

  @override
  ConsumerState<_HojaNuevaCotizacion> createState() => _HojaNuevaCotizacionState();
}

class _HojaNuevaCotizacionState extends ConsumerState<_HojaNuevaCotizacion> {
  final _clienteNombre = TextEditingController();
  final _clienteDoc = TextEditingController();
  final _clienteTel = TextEditingController();
  final _descGlobal = TextEditingController(text: '0');
  final _obs = TextEditingController();
  final _terminos = TextEditingController(text: 'Precios sujetos a disponibilidad de stock.');
  final _filtro = TextEditingController();
  DateTime? _vence;
  bool _guardando = false;
  final List<_LineaCotizacionTemp> _lineas = [];

  @override
  void dispose() {
    _clienteNombre.dispose();
    _clienteDoc.dispose();
    _clienteTel.dispose();
    _descGlobal.dispose();
    _obs.dispose();
    _terminos.dispose();
    _filtro.dispose();
    super.dispose();
  }

  int get _totalCent {
    final suma = _lineas.fold<int>(0, (acc, l) => acc + l.subtotalCent);
    final dg = Dinero.leer(_descGlobal.text) ?? 0;
    return (suma - dg) > 0 ? (suma - dg) : 0;
  }

  Future<void> _agregarDesdeCatalogo() async {
    var q = '';
    final elegido = await showDialog<ItemCatalogo>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) {
          final filtrados = widget.catalogo.where((it) {
            if (q.isEmpty) return true;
            final lower = q.toLowerCase();
            return it.nombre.toLowerCase().contains(lower) || (it.codigo ?? '').toLowerCase().contains(lower);
          }).take(30).toList();
          return AlertDialog(
            title: const Text('Agregar producto'),
            content: SizedBox(
              width: 420,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Filtrar producto…', prefixIcon: Icon(Icons.search)),
                    onChanged: (v) => setSt(() => q = v.trim()),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtrados.isEmpty
                        ? const EstadoVacio(texto: 'Sin coincidencias en catálogo local')
                        : ListView.builder(
                            itemCount: filtrados.length,
                            itemBuilder: (_, i) {
                              final it = filtrados[i];
                              return ListTile(
                                title: Text(it.nombre),
                                subtitle: (it.codigo ?? '').isNotEmpty ? Text(it.codigo!) : null,
                                trailing: Text(Dinero.mostrar(it.precio), style: const TextStyle(fontWeight: FontWeight.w600)),
                                onTap: () => Navigator.pop(c, it),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cerrar'))],
          );
        },
      ),
    );
    if (elegido == null) return;
    setState(() {
      final idx = _lineas.indexWhere((l) => l.varianteId == elegido.varianteId);
      if (idx >= 0) {
        _lineas[idx].cantidad += 1;
      } else {
        _lineas.add(_LineaCotizacionTemp(
          varianteId: elegido.varianteId,
          descripcion: elegido.nombre,
          precioCent: elegido.precio,
        ));
      }
    });
  }

  Future<void> _agregarLibre() async {
    final desc = TextEditingController();
    final precio = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Concepto libre'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: desc, decoration: const InputDecoration(labelText: 'Descripción')),
          const SizedBox(height: 10),
          TextField(controller: precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio unitario S/')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final pr = Dinero.leer(precio.text);
              if (desc.text.trim().length < 2 || pr == null || pr <= 0) return;
              _lineas.add(_LineaCotizacionTemp(descripcion: desc.text.trim(), precioCent: pr));
              Navigator.pop(c, true);
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
    desc.dispose();
    precio.dispose();
    if (ok == true && mounted) setState(() {});
  }

  Future<void> _guardar() async {
    if (_lineas.isEmpty) {
      avisar(context, 'Agrega al menos un producto o concepto', error: true);
      return;
    }
    setState(() => _guardando = true);
    try {
      final dg = Dinero.leer(_descGlobal.text) ?? 0;
      await ref.read(apiProvider).post('/cotizaciones', {
        if (_clienteNombre.text.trim().isNotEmpty)
          'cliente': {
            'tipo_documento': _clienteDoc.text.trim().length == 8
                ? '1'
                : _clienteDoc.text.trim().length == 11
                    ? '6'
                    : '0',
            'numero_documento': _clienteDoc.text.trim().isEmpty ? '0' : _clienteDoc.text.trim(),
            'nombre': _clienteNombre.text.trim(),
            'guardar': false,
          },
        if (_clienteTel.text.trim().isNotEmpty) 'cliente_telefono': _clienteTel.text.trim(),
        if (_vence != null) 'fecha_vencimiento': _fmtApi.format(_vence!),
        'descuento_global': Dinero.api(dg),
        if (_obs.text.trim().isNotEmpty) 'observaciones': _obs.text.trim(),
        if (_terminos.text.trim().isNotEmpty) 'terminos': _terminos.text.trim(),
        'lineas': [
          for (final l in _lineas)
            {
              if (l.varianteId != null) 'variante_id': l.varianteId else 'descripcion': l.descripcion,
              'cantidad': l.cantidad.toStringAsFixed(2),
              'precio_unitario': Dinero.api(l.precioCent),
              'descuento': Dinero.api(l.descuentoCent),
            },
        ],
      });
      if (mounted) {
        avisar(context, 'Cotización creada');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Nueva cotización', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
                Text(Dinero.mostrar(_totalCent), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.marca)),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                children: [
                  Row(children: [
                    Expanded(child: TextField(controller: _clienteNombre, decoration: const InputDecoration(labelText: 'Cliente (opcional)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _clienteDoc, decoration: const InputDecoration(labelText: 'DNI / RUC'))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextField(controller: _clienteTel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'WhatsApp / Teléfono'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final elegida = await showDatePicker(
                            context: context,
                            initialDate: _vence ?? DateTime.now().add(const Duration(days: 7)),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (elegida != null) setState(() => _vence = elegida);
                        },
                        icon: const Icon(Icons.event_outlined, size: 17),
                        label: Text(_vence != null ? 'Vence ${_fmtFecha.format(_vence!)}' : 'Vencimiento'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: OutlinedButton.icon(onPressed: _agregarDesdeCatalogo, icon: const Icon(Icons.add_shopping_cart, size: 17), label: const Text('Del catálogo'))),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton.icon(onPressed: _agregarLibre, icon: const Icon(Icons.edit_note, size: 17), label: const Text('Concepto libre'))),
                  ]),
                  const SizedBox(height: 10),
                  if (_lineas.isEmpty)
                    const EstadoVacio(texto: 'Agrega productos a la cotización')
                  else
                    for (var i = 0; i < _lineas.length; i++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_lineas[i].descripcion),
                        subtitle: Text('${_lineas[i].cantidad.toStringAsFixed(0)} x ${Dinero.mostrar(_lineas[i].precioCent)}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                              onPressed: () => setState(() {
                                if (_lineas[i].cantidad > 1) {
                                  _lineas[i].cantidad -= 1;
                                } else {
                                  _lineas.removeAt(i);
                                }
                              }),
                            ),
                            Text(Dinero.mostrar(_lineas[i].subtotalCent), style: const TextStyle(fontWeight: FontWeight.w600)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline, size: 20),
                              onPressed: () => setState(() => _lineas[i].cantidad += 1),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _descGlobal,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Descuento global S/'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _obs, decoration: const InputDecoration(labelText: 'Observaciones'))),
                  ]),
                  const SizedBox(height: 10),
                  TextField(controller: _terminos, decoration: const InputDecoration(labelText: 'Términos y condiciones')),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _guardando ? null : _guardar,
              child: Text(_guardando ? 'Guardando…' : 'Guardar cotización · ${Dinero.mostrar(_totalCent)}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogoDetalleCotizacion extends ConsumerStatefulWidget {
  const _DialogoDetalleCotizacion({required this.cotizacionId, this.irAVentas});
  final String cotizacionId;
  final VoidCallback? irAVentas;

  @override
  ConsumerState<_DialogoDetalleCotizacion> createState() => _DialogoDetalleCotizacionState();
}

class _DialogoDetalleCotizacionState extends ConsumerState<_DialogoDetalleCotizacion> {
  Map<String, dynamic>? _cot;
  List<Map<String, dynamic>> _cuentas = const [];
  bool _cargando = true;
  bool _cambio = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.get('/cotizaciones/${widget.cotizacionId}'),
        api.get('/cuentas-cobro'),
      ]);
      if (!mounted) return;
      setState(() {
        _cot = res[0];
        _cuentas = (res[1]['data'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>()
            .where((c) => c['activo'] != false)
            .toList();
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        avisarError(context, e);
      }
    }
  }

  Future<void> _cambiarEstado(String nuevo) async {
    try {
      await ref.read(apiProvider).patch('/cotizaciones/${widget.cotizacionId}', {'estado': nuevo});
      _cambio = true;
      await _cargar();
      if (mounted) avisar(context, 'Estado actualizado a $nuevo');
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  Future<void> _convertirAVenta() async {
    final s = ref.read(sesionActivaProvider);
    final c = _cot!;
    List<Map<String, dynamic>> metodos = const [];
    try {
      final r = await ref.read(apiProvider).get('/sucursales/${s.sucursalId}/metodos-pago');
      metodos = (r['data'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()
          .where((m) => m['habilitado'] != false)
          .toList();
    } catch (_) {}

    if (!mounted) return;
    var metodoSel = metodos.isNotEmpty ? '${metodos.first['id']}' : '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => StatefulBuilder(
        builder: (dlg, setSt) => AlertDialog(
          title: Text('Convertir ${c['numero']} en venta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Total: ${Dinero.mostrar(Dinero.leer(c['total']) ?? 0)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (metodos.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: metodoSel,
                  decoration: const InputDecoration(labelText: 'Método de pago'),
                  items: [for (final m in metodos) DropdownMenuItem(value: '${m['id']}', child: Text('${m['nombre']}'))],
                  onChanged: (v) => setSt(() => metodoSel = v ?? metodoSel),
                )
              else
                const Text('Se generará con las condiciones disponibles en sucursal.'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dlg, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(apiProvider).post('/cotizaciones/${widget.cotizacionId}/convertir-venta', {
                    'pagos': metodoSel.isNotEmpty ? [{'metodo_pago_id': metodoSel, 'monto': '${c['total']}'}] : const [],
                  });
                  if (dlg.mounted) Navigator.pop(dlg, true);
                } catch (e) {
                  if (dlg.mounted) avisarError(dlg, e);
                }
              },
              child: const Text('Generar venta'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      _cambio = true;
      await _cargar();
      if (mounted) {
        avisar(context, 'Venta generada desde cotización');
        widget.irAVentas?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final s = ref.watch(sesionActivaProvider);
    final c = _cot;
    final estado = '${c?['estado'] ?? ''}';
    final editable = estado == 'BORRADOR' || estado == 'ENVIADA' || estado == 'ACEPTADA';

    return AlertDialog(
      title: Text('${c?['numero'] ?? 'Cotización'}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 540),
        child: _cargando || c == null
            ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => imprimirCotizacionPdf(c, empresa: s.empresa, cuentasCobro: _cuentas),
                          icon: const Icon(Icons.print_outlined, size: 17),
                          label: const Text('PDF A4'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => abrirWhatsAppCotizacion(
                            c,
                            empresa: s.empresa,
                            telefono: '${c['cliente_telefono'] ?? (c['cliente'] as Map?)?['telefono'] ?? ''}',
                            cuentasCobro: _cuentas,
                          ),
                          icon: Icon(Icons.chat_outlined, size: 17, color: p.verdeTexto),
                          label: const Text('WhatsApp'),
                        ),
                        if (editable && s.puede('cotizaciones.convertir'))
                          FilledButton.icon(
                            onPressed: _convertirAVenta,
                            icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                            label: const Text('Convertir en venta'),
                          ),
                        if (estado == 'BORRADOR' && s.puede('cotizaciones.crear'))
                          OutlinedButton(onPressed: () => _cambiarEstado('ENVIADA'), child: const Text('Marcar enviada')),
                        if (estado == 'ENVIADA' && s.puede('cotizaciones.crear'))
                          OutlinedButton(onPressed: () => _cambiarEstado('ACEPTADA'), child: const Text('Marcar aceptada')),
                        if (editable && s.puede('cotizaciones.crear'))
                          OutlinedButton(onPressed: () => _cambiarEstado('ANULADA'), child: const Text('Anular')),
                      ],
                    ),
                    const SizedBox(height: 12),
                    InsigniaCultura(texto: estado, tono: _tonoCotizacion(estado)),
                    const SizedBox(height: 8),
                    Text('Cliente: ${(c['cliente'] as Map?)?['nombre'] ?? 'Público general'}'),
                    if (c['fecha_emision'] != null)
                      Text(
                        'Emisión: ${_fmtFechaHora.format(DateTime.parse('${c['fecha_emision']}').toLocal())}',
                        style: TextStyle(color: p.tenue, fontSize: 12),
                      ),
                    const Divider(),
                    for (final l in (c['lineas'] as List<dynamic>? ?? const []))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${l['descripcion']}'),
                        subtitle: Text('${l['cantidad']} x ${Dinero.mostrar(Dinero.leer(l['precio_unitario']) ?? 0)}'),
                        trailing: Text(Dinero.mostrar(Dinero.leer(l['total']) ?? 0), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    const Divider(),
                    if (((Dinero.leer(c['descuento_items']) ?? 0) + (Dinero.leer(c['descuento_global']) ?? 0)) > 0) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Subtotal', style: TextStyle(color: p.tenue)),
                          Text(Dinero.mostrar(Dinero.leer(c['subtotal']) ?? 0)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Descuento', style: TextStyle(color: p.tenue)),
                          Text('-${Dinero.mostrar((Dinero.leer(c['descuento_items']) ?? 0) + (Dinero.leer(c['descuento_global']) ?? 0))}',
                              style: TextStyle(color: p.verdeTexto)),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(Dinero.mostrar(Dinero.leer(c['total']) ?? 0), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    if (_cuentas.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Cuentas de cobro', style: TextStyle(fontWeight: FontWeight.w600, color: p.tenue, fontSize: 12)),
                      for (final cta in _cuentas)
                        Text('• ${cta['entidad']}: ${cta['numero_cuenta'] ?? cta['telefono'] ?? ''}', style: const TextStyle(fontSize: 12)),
                    ],
                  ],
                ),
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context, _cambio), child: const Text('Cerrar'))],
    );
  }
}
