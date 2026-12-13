import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import 'componentes.dart';
import 'tema.dart';
import 'vender.dart' show elegirClienteDialog;

Future<void> cobrar(
  BuildContext context,
  WidgetRef ref, {
  String? clienteId,
  String? clienteNombre,
  String? clienteTelefono,
  int descuentoGlobal = 0,
  String? observaciones,
  bool volverAlInicio = false,
  void Function(String? id, String? nombre, String? telefono)? alCambiarCliente,
}) async {
  var telefono = clienteTelefono;
  final venta = await showModalBottomSheet<VentaRegistrada>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // No se cierra por accidente (deslizar o tocar fuera): solo con «Cancelar» o al cobrar
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _HojaCobro(
      clienteId: clienteId,
      clienteNombre: clienteNombre,
      clienteTelefono: clienteTelefono,
      descuentoGlobal: descuentoGlobal,
      observaciones: observaciones,
      alCambiarCliente: (id, nombre, tel) {
        telefono = tel;
        alCambiarCliente?.call(id, nombre, tel);
      },
    ),
  );
  if (venta == null) return;
  // La venta ya quedó registrada (o en cola offline): el carrito se vacía de inmediato
  ref.read(carritoProvider.notifier).vaciar();
  if (!context.mounted) return;
  final db = ref.read(baseLocalProvider);
  final cfg = await db.configuracion();
  final sesion = ref.read(sesionActivaProvider);
  final imp = await db.impresoraPredeterminada(dispositivoId: sesion.dispositivoId, sucursalId: sesion.sucursalId);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VentaHecha(
      venta: venta,
      empresa: sesion.empresa,
      notaPie: cfg?['ticket_nota_pie'] as String?,
      anchoMm: (imp?['ancho_papel_mm'] as int?) ?? 80,
      impresora: imp,
      clienteTelefono: telefono,
    ),
  );
  if (volverAlInicio && context.mounted) {
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

/// Reparto del pago mixto (en céntimos): los montos escritos a mano se
/// respetan; la primera forma de pago automática recibe lo que falta para el
/// total y las demás automáticas quedan en 0. Si lo manual ya supera el total,
/// las automáticas quedan en 0 (la diferencia se muestra como «Sobra»).
List<int> repartirMontos({required List<int> montos, required List<bool> manuales, required int total}) {
  var resto = total;
  for (var i = 0; i < montos.length; i++) {
    if (manuales[i]) resto -= montos[i];
  }
  return [
    for (var i = 0; i < montos.length; i++)
      if (manuales[i])
        montos[i]
      else
        () {
          final asignado = resto > 0 ? resto : 0;
          resto -= asignado;
          return asignado;
        }(),
  ];
}

/// Una forma de pago del cobro. [manual] indica que el cajero escribió el
/// monto; las filas no manuales absorben automáticamente lo que falta.
class _FilaPago {
  _FilaPago({required this.metodo, required int monto})
    : monto = TextEditingController(text: monto > 0 ? Dinero.api(monto) : ''),
      recibido = TextEditingController(),
      referencia = TextEditingController();

  MetodoPago metodo;
  bool manual = false;
  final TextEditingController monto;
  final TextEditingController recibido; // "Paga con" (solo efectivo); vacío = exacto
  final TextEditingController referencia;

  int get centimos => Dinero.leer(monto.text) ?? 0;

  void dispose() {
    monto.dispose();
    recibido.dispose();
    referencia.dispose();
  }
}

class _HojaCobro extends ConsumerStatefulWidget {
  const _HojaCobro({this.clienteId, this.clienteNombre, this.clienteTelefono, this.descuentoGlobal = 0, this.observaciones, this.alCambiarCliente});

  final String? clienteId, clienteNombre, clienteTelefono, observaciones;
  final int descuentoGlobal;
  final void Function(String? id, String? nombre, String? telefono)? alCambiarCliente;

  @override
  ConsumerState<_HojaCobro> createState() => _HojaCobroState();
}

class _HojaCobroState extends ConsumerState<_HojaCobro> {
  final List<_FilaPago> _pagos = [];
  bool _enviando = false;
  late String? _clienteId = widget.clienteId;
  late String? _clienteNombre = widget.clienteNombre;
  late String? _clienteTel = widget.clienteTelefono;
  int _totalAnterior = -1;

  @override
  void dispose() {
    for (final f in _pagos) {
      f.dispose();
    }
    super.dispose();
  }

  /// Reparte lo que falta: las filas escritas a mano se respetan y la primera
  /// fila automática recibe el resto (las demás automáticas quedan en 0).
  void _rebalancear(int total) {
    final nuevos = repartirMontos(montos: [for (final f in _pagos) f.centimos], manuales: [for (final f in _pagos) f.manual], total: total);
    for (var i = 0; i < _pagos.length; i++) {
      if (_pagos[i].manual) continue;
      _pagos[i].monto.text = nuevos[i] > 0 ? Dinero.api(nuevos[i]) : '';
    }
  }

  void _asegurarInicial(List<MetodoPago> metodos, int total) {
    if (metodos.isEmpty) return;
    if (_pagos.isEmpty) {
      final ef = metodos.where((m) => m.esEfectivo).firstOrNull ?? metodos.first;
      _pagos.add(_FilaPago(metodo: ef, monto: total));
    } else if (total != _totalAnterior) {
      _rebalancear(total);
    }
    _totalAnterior = total;
  }

  void _agregarMetodo(List<MetodoPago> metodos, int total) {
    final usados = {for (final f in _pagos) f.metodo.id};
    final libre = metodos.where((m) => !usados.contains(m.id)).firstOrNull;
    if (libre == null) return;
    setState(() {
      // El efectivo suele ser el que completa: lo que ya estaba escrito se respeta
      _pagos.add(_FilaPago(metodo: libre, monto: 0));
      _rebalancear(total);
    });
  }

  Future<void> _elegirCliente() async {
    final c = await elegirClienteDialog(context);
    if (c == null || !mounted) return;
    setState(() {
      _clienteId = c['id'] as String?;
      _clienteNombre = c['nombre_razon_social'] as String?;
      _clienteTel = c['telefono'] as String?;
    });
    widget.alCambiarCliente?.call(_clienteId, _clienteNombre, _clienteTel);
  }

  void _quitarCliente() {
    setState(() {
      _clienteId = null;
      _clienteNombre = null;
      _clienteTel = null;
    });
    widget.alCambiarCliente?.call(null, null, null);
  }

  /// Sin métodos de pago (cargando, error o ninguno habilitado): no se puede cobrar.
  Widget _sinMetodos(PaletaCultura p, AsyncValue<List<MetodoPago>> estado) {
    final error = estado.hasError;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (estado.isLoading && !error)
            const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())
          else ...[
            Icon(error ? Icons.error_outline : Icons.payments_outlined, size: 40, color: error ? p.rojoTexto : p.tenue),
            const SizedBox(height: 10),
            Text(
              error
                  ? 'No se pudieron cargar los métodos de pago.\n${estado.error}'
                  : 'No hay métodos de pago habilitados en esta sucursal. Sincroniza o revisa la configuración.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.tinta),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(metodosPagoProvider),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Cerrar sin cobrar: nunca mientras se envía; si ya se cargó algún dato, se confirma.
  Future<void> _intentarCerrar() async {
    if (_enviando) return;
    final conDatos = _pagos.any((f) => f.manual || f.recibido.text.trim().isNotEmpty || f.referencia.text.trim().isNotEmpty);
    if (conDatos) {
      final salir = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('¿Cancelar el cobro?'),
          content: const Text('Se perderán los montos ingresados. El carrito se mantiene.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir cobrando')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancelar cobro')),
          ],
        ),
      );
      if (salir != true) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _confirmar(int total) async {
    final cobros = <Cobro>[];
    var suma = 0;
    for (final f in _pagos) {
      final mon = f.centimos;
      if (mon <= 0) continue;
      final rec = f.metodo.permiteVuelto && f.recibido.text.trim().isNotEmpty ? Dinero.leer(f.recibido.text) : null;
      if (f.metodo.permiteVuelto && f.recibido.text.trim().isNotEmpty && (rec == null || rec < mon)) {
        avisar(context, 'Con lo que paga el cliente en ${f.metodo.nombre} no alcanza para ${Dinero.mostrar(mon)}', error: true);
        return;
      }
      if (f.metodo.requiereReferencia && f.referencia.text.trim().isEmpty) {
        avisar(context, 'Ingresa el N.º de operación de ${f.metodo.nombre}', error: true);
        return;
      }
      suma += mon;
      cobros.add(Cobro(metodo: f.metodo, monto: mon, recibido: rec, referencia: f.referencia.text.trim()));
    }
    if (suma != total) {
      avisar(context, suma < total ? 'Falta cobrar ${Dinero.mostrar(total - suma)}' : 'Sobran ${Dinero.mostrar(suma - total)}: ajusta los montos', error: true);
      return;
    }

    setState(() => _enviando = true);
    try {
      final venta = await ref
          .read(ventasProvider)
          .registrar(
            ref.read(carritoProvider),
            cobros,
            clienteId: _clienteId,
            clienteNombre: _clienteNombre,
            descuentoGlobal: widget.descuentoGlobal,
            observaciones: widget.observaciones,
          );
      if (mounted) Navigator.pop(context, venta);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final total = totalDe(ref.watch(carritoProvider), descuentoGlobal: widget.descuentoGlobal);
    final metodosAsync = ref.watch(metodosPagoProvider);
    final metodos = metodosAsync.value ?? const <MetodoPago>[];
    if (metodos.isEmpty) return _sinMetodos(p, metodosAsync);
    _asegurarInicial(metodos, total);

    final cobrado = _pagos.fold<int>(0, (s, f) => s + f.centimos);
    final vuelto = _pagos.fold<int>(0, (s, f) {
      if (!f.metodo.permiteVuelto || f.recibido.text.trim().isEmpty) return s;
      final rec = Dinero.leer(f.recibido.text) ?? 0;
      return s + (rec > f.centimos ? rec - f.centimos : 0);
    });
    final diferencia = total - cobrado; // > 0 falta, < 0 sobra
    final usados = {for (final f in _pagos) f.metodo.id};
    final quedanMetodos = metodos.any((m) => !usados.contains(m.id));

    return PopScope(
      // El botón Atrás del sistema pasa por la misma confirmación
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _intentarCerrar();
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(tooltip: 'Cancelar cobro', onPressed: _enviando ? null : _intentarCerrar, icon: const Icon(Icons.close)),
                  Expanded(
                    child: Text(
                      'Cobrar venta',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: p.tinta),
                    ),
                  ),
                  Text(
                    Dinero.mostrar(total),
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.marca, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Cliente al que se cobra: siempre visible y editable desde aquí
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                decoration: BoxDecoration(
                  color: p.superficieAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.borde),
                ),
                child: Row(
                  children: [
                    Icon(_clienteId == null ? Icons.person_outline : Icons.person, color: _clienteId == null ? p.tenue : p.marca),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CLIENTE',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: p.tenue),
                          ),
                          Text(
                            _clienteNombre ?? 'Público general',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w600, color: p.tinta),
                          ),
                        ],
                      ),
                    ),
                    TextButton(onPressed: _enviando ? null : _elegirCliente, child: Text(_clienteId == null ? 'Elegir' : 'Cambiar')),
                    if (_clienteId != null)
                      IconButton(tooltip: 'Venta a público general', onPressed: _enviando ? null : _quitarCliente, icon: const Icon(Icons.close, size: 18)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (metodos.isEmpty)
                const BannerAviso(texto: 'No hay métodos de pago configurados: sincroniza primero.')
              else ...[
                for (var i = 0; i < _pagos.length; i++) ...[
                  _TarjetaPago(
                    key: ObjectKey(_pagos[i]),
                    fila: _pagos[i],
                    metodos: metodos,
                    usadosEnOtras: {
                      for (final f in _pagos)
                        if (!identical(f, _pagos[i])) f.metodo.id,
                    },
                    puedeQuitar: _pagos.length > 1,
                    alCambiarMetodo: () => setState(() {}),
                    alEditarMonto: () => setState(() {
                      _pagos[i].manual = true;
                      // Si todas quedaron manuales, la última vuelve a ser la que completa
                      if (_pagos.every((f) => f.manual) && _pagos.length > 1) {
                        _pagos.lastWhere((f) => !identical(f, _pagos[i])).manual = false;
                      }
                      _rebalancear(total);
                    }),
                    alEditarOtro: () => setState(() {}),
                    alQuitar: () => setState(() {
                      _pagos.removeAt(i).dispose();
                      if (_pagos.length == 1) _pagos.first.manual = false;
                      _rebalancear(total);
                    }),
                  ),
                  const SizedBox(height: 10),
                ],
                if (quedanMetodos)
                  OutlinedButton.icon(
                    onPressed: () => _agregarMetodo(metodos, total),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Agregar otro método de pago'),
                  ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.superficieAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.borde),
                ),
                child: Column(
                  children: [
                    _FilaResumen(etiqueta: 'Total de la venta', valor: Dinero.mostrar(total)),
                    const SizedBox(height: 4),
                    _FilaResumen(etiqueta: 'Cobrado', valor: Dinero.mostrar(cobrado)),
                    if (diferencia != 0) ...[
                      const SizedBox(height: 4),
                      _FilaResumen(etiqueta: diferencia > 0 ? 'Falta' : 'Sobra', valor: Dinero.mostrar(diferencia.abs()), color: p.rojoTexto, fuerte: true),
                    ],
                    if (vuelto > 0) ...[
                      const SizedBox(height: 4),
                      _FilaResumen(etiqueta: 'Vuelto', valor: Dinero.mostrar(vuelto), color: p.verdeTexto, fuerte: true),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: metodos.isEmpty || _enviando || diferencia != 0 ? null : () => _confirmar(total),
                child: _enviando
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : Text(
                        diferencia > 0
                            ? 'Falta ${Dinero.mostrar(diferencia)}'
                            : diferencia < 0
                            ? 'Sobran ${Dinero.mostrar(-diferencia)}'
                            : 'Cobrar ${Dinero.mostrar(total)}',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaResumen extends StatelessWidget {
  const _FilaResumen({required this.etiqueta, required this.valor, this.color, this.fuerte = false});
  final String etiqueta, valor;
  final Color? color;
  final bool fuerte;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          etiqueta,
          style: TextStyle(color: color ?? p.tenue, fontWeight: fuerte ? FontWeight.w600 : null),
        ),
        Text(
          valor,
          style: TextStyle(color: color ?? p.tinta, fontWeight: fuerte ? FontWeight.w700 : FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

class _TarjetaPago extends StatelessWidget {
  const _TarjetaPago({
    super.key,
    required this.fila,
    required this.metodos,
    required this.usadosEnOtras,
    required this.puedeQuitar,
    required this.alCambiarMetodo,
    required this.alEditarMonto,
    required this.alEditarOtro,
    required this.alQuitar,
  });

  final _FilaPago fila;
  final List<MetodoPago> metodos;
  final Set<String> usadosEnOtras;
  final bool puedeQuitar;
  final VoidCallback alCambiarMetodo, alEditarMonto, alEditarOtro, alQuitar;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final monto = fila.centimos;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  // La key fuerza a redibujar si la fila cambia de método
                  key: ValueKey('metodo-${fila.metodo.id}'),
                  initialValue: fila.metodo.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Método de pago'),
                  items: [
                    for (final m in metodos)
                      DropdownMenuItem(
                        value: m.id,
                        enabled: !usadosEnOtras.contains(m.id),
                        child: Text(m.nombre, style: usadosEnOtras.contains(m.id) ? TextStyle(color: p.tenue) : null),
                      ),
                  ],
                  onChanged: (id) {
                    if (id == null) return;
                    fila.metodo = metodos.firstWhere((m) => m.id == id);
                    if (!fila.metodo.permiteVuelto) fila.recibido.clear();
                    alCambiarMetodo();
                  },
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: fila.monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: const InputDecoration(labelText: 'Monto', prefixText: 'S/ '),
                  onChanged: (_) => alEditarMonto(),
                ),
              ),
              if (puedeQuitar)
                IconButton(
                  tooltip: 'Quitar método',
                  onPressed: alQuitar,
                  icon: Icon(Icons.delete_outline, color: p.rojoTexto),
                ),
            ],
          ),
          if (fila.metodo.permiteVuelto) ...[
            const SizedBox(height: 10),
            TextField(
              controller: fila.recibido,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: const InputDecoration(labelText: 'Paga con (opcional, para calcular el vuelto)', prefixText: 'S/ '),
              onChanged: (_) => alEditarOtro(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final b in [1000, 2000, 5000, 10000, 20000])
                  if (b > monto)
                    ActionChip(
                      label: Text(Dinero.mostrar(b)),
                      onPressed: () {
                        fila.recibido.text = Dinero.api(b);
                        alEditarOtro();
                      },
                    ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 10),
            TextField(
              controller: fila.referencia,
              maxLength: 60,
              decoration: InputDecoration(labelText: fila.metodo.requiereReferencia ? 'N.º de operación *' : 'Referencia (opcional)', counterText: ''),
              onChanged: (_) => alEditarOtro(),
            ),
          ],
        ],
      ),
    );
  }
}

class _VentaHecha extends ConsumerStatefulWidget {
  const _VentaHecha({required this.venta, required this.empresa, this.notaPie, this.anchoMm = 80, this.impresora, this.clienteTelefono});

  final VentaRegistrada venta;
  final String empresa;
  final String? notaPie;
  final int anchoMm;
  final Map<String, dynamic>? impresora;
  final String? clienteTelefono;

  @override
  ConsumerState<_VentaHecha> createState() => _VentaHechaState();
}

class _VentaHechaState extends ConsumerState<_VentaHecha> {
  late int _anchoMm;

  @override
  void initState() {
    super.initState();
    _anchoMm = (widget.impresora?['ancho_papel_mm'] as int?) ?? widget.anchoMm;
    if (_anchoMm != 58 && _anchoMm != 80) _anchoMm = 80;
    // Cliente con celular: WhatsApp se abre solo con su ticket listo para enviar
    final detalle = widget.venta.detalleApi;
    final cliente = detalle?['cliente'] is Map ? detalle!['cliente'] as Map : null;
    if (detalle != null && telefonoWhatsApp(widget.clienteTelefono ?? cliente?['telefono']?.toString()) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_enviarWhatsApp(detalle));
      });
    }
  }

  Future<void> _enviarWhatsApp(Map<String, dynamic> detalle) async {
    try {
      await enviarTicketWhatsApp(
        ref.read(apiProvider),
        detalle,
        empresa: widget.empresa,
        telefono: widget.clienteTelefono,
        notaPie: widget.notaPie,
        anchoMm: _anchoMm,
      );
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final venta = widget.venta;
    final sesion = ref.watch(sesionActivaProvider);
    final detalle =
        venta.detalleApi ??
        {
          'numero_completo': venta.numero,
          'total': Dinero.api(venta.total),
          'vuelto': Dinero.api(venta.vuelto),
          'lineas': const [],
          'pagos': const [],
          // Venta offline: los datos de la sede salen de la sesión (se refrescan al editar la sucursal)
          'sucursal': sesion.sucursales.firstWhere((x) => x['id'] == sesion.sucursalId, orElse: () => {'nombre': sesion.sucursal}),
        };

    return AlertDialog(
      icon: Icon(venta.offline ? Icons.cloud_off : Icons.check_circle_outline, color: p.marca, size: 42),
      title: Text(venta.numero, style: const TextStyle(fontFamily: 'monospace')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Dinero.mostrar(venta.total),
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          if (venta.vuelto > 0) ...[
            const SizedBox(height: 6),
            Text(
              'Vuelto: ${Dinero.mostrar(venta.vuelto)}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.verdeTexto),
            ),
          ],
          if (venta.offline) ...[
            const SizedBox(height: 10),
            const InsigniaCultura(texto: 'Guardada offline · Se enviará al reconectar', tono: TonoInsignia.azul),
          ],
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 58, label: Text('58 mm')),
              ButtonSegment(value: 80, label: Text('80 mm')),
            ],
            selected: {_anchoMm},
            onSelectionChanged: (v) => setState(() => _anchoMm = v.first),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final msg = await imprimirTicketSegunImpresora(
                      detalle,
                      impresora: widget.impresora,
                      empresa: widget.empresa,
                      notaPie: widget.notaPie,
                      anchoMm: _anchoMm,
                    );
                    if (context.mounted) avisar(context, msg);
                  } catch (e) {
                    if (context.mounted) avisarError(context, e);
                  }
                },
                icon: const Icon(Icons.print_outlined, size: 17),
                label: Text(widget.impresora != null && widget.impresora!['tipo_conexion'] != 'SISTEMA' ? 'Imprimir ESC/POS' : 'Imprimir PDF'),
              ),
              OutlinedButton.icon(
                onPressed: () => _enviarWhatsApp(detalle),
                icon: Icon(Icons.chat_outlined, size: 17, color: p.verdeTexto),
                label: const Text('WhatsApp'),
              ),
            ],
          ),
        ],
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Nueva venta'))],
    );
  }
}
