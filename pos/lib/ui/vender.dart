import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/base_local.dart';
import '../estado/caja.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'clientes.dart';
import 'cobro.dart';
import 'componentes.dart';
import 'escaner_camara.dart';
import 'inicio.dart';
import 'tema.dart';

final _totalCatalogoProvider = StreamProvider<int>((ref) => ref.watch(baseLocalProvider).totalCatalogo());

class PantallaVender extends ConsumerStatefulWidget {
  const PantallaVender({super.key, required this.irASincronizar, required this.irACaja});
  final VoidCallback irASincronizar;
  final VoidCallback irACaja;

  @override
  ConsumerState<PantallaVender> createState() => _PantallaVenderState();
}

class _PantallaVenderState extends ConsumerState<PantallaVender> {
  final _buscar = TextEditingController();
  final _obs = TextEditingController();
  final _descGlobal = TextEditingController(text: '0');
  final _foco = FocusNode();

  String _texto = '';
  String? _categoriaId;
  String? _clienteId;
  String? _clienteNombre;
  String? _clienteTel;

  @override
  void dispose() {
    _buscar.dispose();
    _obs.dispose();
    _descGlobal.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _agregar(ItemCatalogo item) {
    ref.read(carritoProvider.notifier).agregar(item);
    HapticFeedback.selectionClick();
  }

  Future<void> _codigo(String valor) async {
    if (valor.trim().isEmpty) return;
    final item = await ref.read(baseLocalProvider).porCodigo(valor);
    if (!mounted) return;
    if (item != null) {
      _agregar(item);
      _buscar.clear();
      setState(() => _texto = '');
      avisar(context, 'Agregado: ${item.nombre}');
    }
    _foco.requestFocus();
  }

  Future<void> _elegirCliente() async {
    final res = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _SelectorClienteDialog());
    if (res == null || !mounted) return;
    setState(() {
      _clienteId = res['id'] as String?;
      _clienteNombre = res['nombre_razon_social'] as String?;
      _clienteTel = res['telefono'] as String?;
    });
  }

  Future<void> _agregarLibre() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogoLibre(
        alAgregar: (desc, precio, cant) {
          ref.read(carritoProvider.notifier).agregarLibre(descripcion: desc, precioUnitario: precio, cantidad: cant);
        },
      ),
    );
  }

  int get _descuentoGlobalCentimos {
    if (!ref.read(sesionActivaProvider).puede('ventas.descuento')) return 0;
    final d = Dinero.leer(_descGlobal.text) ?? 0;
    return d > 0 ? d : 0;
  }

  Future<void> _iniciarCobro({required bool volverInicio}) async {
    await cobrar(
      context,
      ref,
      clienteId: _clienteId,
      clienteNombre: _clienteNombre,
      clienteTelefono: _clienteTel,
      descuentoGlobal: _descuentoGlobalCentimos,
      observaciones: _obs.text,
      volverAlInicio: volverInicio,
    );
    if (!mounted) return;
    if (ref.read(carritoProvider).isEmpty) {
      setState(() {
        _clienteId = null;
        _clienteNombre = null;
        _clienteTel = null;
        _descGlobal.text = '0';
        _obs.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final s = ref.watch(sesionActivaProvider);
    final api = ref.watch(apiProvider);
    final hayCatalogo = (ref.watch(_totalCatalogoProvider).value ?? 0) > 0;
    final cats = ref.watch(categoriasLocalProvider).value ?? const [];
    final resultados = ref.watch(busquedaProvider((texto: _texto, categoriaId: _categoriaId)));
    final carrito = ref.watch(carritoProvider);
    final turno = ref.watch(cajaProvider).value;

    final ancho = MediaQuery.sizeOf(context).width;
    final dividir = ancho >= 920;

    final catalogoWidget = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (turno == null) ...[
                BannerAviso(
                  texto: 'Sin turno de caja abierto en ${s.sucursal}.',
                  tono: TonoInsignia.ambar,
                  accion: TextButton(onPressed: widget.irACaja, child: const Text('Abrir en Caja')),
                ),
                const SizedBox(height: 10),
              ],
              Row(children: [
                Expanded(
                  child: SearchBar(
                    controller: _buscar,
                    focusNode: _foco,
                    hintText: 'Buscar producto o escanear código + Enter',
                    leading: const Icon(Icons.search),
                    trailing: [
                      IconButton(
                        tooltip: 'Escanear con cámara',
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: () async {
                          final cod = await escanearCodigoConCamara(context);
                          if (cod != null && cod.isNotEmpty) {
                            _buscar.text = cod;
                            await _codigo(cod);
                          }
                        },
                      ),
                      if (_texto.isNotEmpty)
                        IconButton(
                          tooltip: 'Limpiar',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _buscar.clear();
                            setState(() => _texto = '');
                          },
                        ),
                    ],
                    onChanged: (v) => setState(() => _texto = v),
                    onSubmitted: _codigo,
                    elevation: const WidgetStatePropertyAll(0),
                  ),
                ),
                if (s.puede('ventas.precio_libre')) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _agregarLibre,
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Libre'),
                  ),
                ],
              ]),
              if (cats.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ChoiceChip(
                        label: const Text('Todas'),
                        selected: _categoriaId == null,
                        onSelected: (_) => setState(() => _categoriaId = null),
                      ),
                      for (final c in cats) ...[
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: Text(c.nombre),
                          selected: _categoriaId == c.id,
                          onSelected: (_) => setState(() => _categoriaId = c.id),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: !hayCatalogo
              ? const EstadoVacio(texto: 'Aún no hay catálogo local. Sincroniza con conexión.', icono: Icons.inventory_2_outlined)
              : switch (resultados) {
                  AsyncData(:final value) when value.isEmpty => EstadoVacio(texto: 'Sin resultados para "$_texto"'),
                  AsyncData(:final value) => ancho >= 640
                      ? GridView.builder(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, dividir ? 16 : 96),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: ancho >= 1240 ? 4 : ancho >= 920 ? 3 : 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.05,
                          ),
                          itemCount: value.length,
                          itemBuilder: (_, i) {
                            final item = value[i];
                            final enCarrito = carrito.where((l) => !l.esLibre && l.item.varianteId == item.varianteId).firstOrNull?.cantidad ?? 0;
                            final stock = item.stockSku == null ? null : (item.stockSku! / item.factor).floor();
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _agregar(item),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: p.superficie,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: enCarrito > 0 ? p.marca : p.borde, width: enCarrito > 0 ? 1.5 : 1),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        ImagenRed(api: api, url: item.imagenUrl, tamano: 40),
                                        Row(children: [
                                          if (stock != null)
                                            InsigniaCultura(
                                              texto: '$stock',
                                              tono: stock <= 0 ? TonoInsignia.rojo : stock <= 3 ? TonoInsignia.ambar : TonoInsignia.verde,
                                            ),
                                          if (enCarrito > 0) ...[
                                            const SizedBox(width: 4),
                                            CircleAvatar(
                                              radius: 11,
                                              backgroundColor: p.marca,
                                              child: Text('$enCarrito', style: const TextStyle(fontSize: 11, color: Colors.white)),
                                            ),
                                          ],
                                        ]),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Expanded(
                                      child: Text(
                                        item.nombre,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.tinta),
                                      ),
                                    ),
                                    Text(
                                      Dinero.mostrar(item.precio),
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.marca, fontFeatures: const [FontFeature.tabularFigures()]),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: 96),
                          itemCount: value.length,
                          separatorBuilder: (_, _) => Divider(height: 1, indent: 16, color: p.borde),
                          itemBuilder: (_, i) {
                            final item = value[i];
                            final enCarrito = carrito.where((l) => !l.esLibre && l.item.varianteId == item.varianteId).firstOrNull?.cantidad ?? 0;
                            final stock = item.stockSku == null ? null : (item.stockSku! / item.factor).floor();
                            return ListTile(
                              onTap: () => _agregar(item),
                              leading: ImagenRed(api: api, url: item.imagenUrl, tamano: 42),
                              title: Text(item.nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text([if (stock != null) stock <= 0 ? 'Sin stock' : 'Stock: $stock', if (item.codigo != null) item.codigo!].join(' · ')),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(Dinero.mostrar(item.precio), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                                if (enCarrito > 0) ...[
                                  const SizedBox(width: 8),
                                  CircleAvatar(radius: 12, backgroundColor: p.marca, child: Text('$enCarrito', style: const TextStyle(fontSize: 11, color: Colors.white))),
                                ],
                              ]),
                            );
                          },
                        ),
                  AsyncError(:final error) => Center(child: Text('$error')),
                  _ => const Center(child: CircularProgressIndicator()),
                },
        ),
      ],
    );

    final panelCarrito = _PanelCarrito(
      clienteNombre: _clienteNombre,
      onElegirCliente: _elegirCliente,
      onQuitarCliente: _clienteId == null ? null : () => setState(() { _clienteId = null; _clienteNombre = null; _clienteTel = null; }),
      descGlobalCtrl: _descGlobal,
      obsCtrl: _obs,
      descuentoGlobalCentimos: _descuentoGlobalCentimos,
      onCambioDescuento: () => setState(() {}),
      onCobrar: () => _iniciarCobro(volverInicio: !dividir),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Vender · ${s.sucursal}'),
        actions: [IndicadorConexion(alTocar: widget.irASincronizar), const SizedBox(width: 4)],
      ),
      body: dividir
          ? Row(
              children: [
                Expanded(child: catalogoWidget),
                Container(
                  width: 380,
                  decoration: BoxDecoration(color: p.superficie, border: Border(left: BorderSide(color: p.borde))),
                  child: panelCarrito,
                ),
              ],
            )
          : catalogoWidget,
      bottomSheet: !dividir && carrito.isNotEmpty
          ? Material(
              elevation: 8,
              color: p.superficie,
              child: SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borde))),
                  child: Row(children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _PantallaCarritoMovil(
                              clienteNombre: _clienteNombre,
                              onElegirCliente: _elegirCliente,
                              onQuitarCliente: _clienteId == null ? null : () => setState(() { _clienteId = null; _clienteNombre = null; _clienteTel = null; }),
                              descGlobalCtrl: _descGlobal,
                              obsCtrl: _obs,
                              descuentoGlobalCentimos: _descuentoGlobalCentimos,
                              onCambioDescuento: () => setState(() {}),
                              onCobrar: () => _iniciarCobro(volverInicio: true),
                            ),
                          ),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text('${carrito.fold(0, (s, l) => s + l.cantidad)} ítems', style: TextStyle(fontSize: 12, color: p.tenue)),
                          Text(Dinero.mostrar(totalDe(carrito, descuentoGlobal: _descuentoGlobalCentimos)),
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _iniciarCobro(volverInicio: false),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Cobrar'),
                    ),
                  ]),
                ),
              ),
            )
          : null,
    );
  }
}

class _PantallaCarritoMovil extends ConsumerWidget {
  const _PantallaCarritoMovil({
    required this.clienteNombre,
    required this.onElegirCliente,
    required this.onQuitarCliente,
    required this.descGlobalCtrl,
    required this.obsCtrl,
    required this.descuentoGlobalCentimos,
    required this.onCambioDescuento,
    required this.onCobrar,
  });

  final String? clienteNombre;
  final VoidCallback onElegirCliente, onCambioDescuento, onCobrar;
  final VoidCallback? onQuitarCliente;
  final TextEditingController descGlobalCtrl, obsCtrl;
  final int descuentoGlobalCentimos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carrito de venta')),
      body: _PanelCarrito(
        clienteNombre: clienteNombre,
        onElegirCliente: onElegirCliente,
        onQuitarCliente: onQuitarCliente,
        descGlobalCtrl: descGlobalCtrl,
        obsCtrl: obsCtrl,
        descuentoGlobalCentimos: descuentoGlobalCentimos,
        onCambioDescuento: onCambioDescuento,
        onCobrar: onCobrar,
      ),
    );
  }
}

class _PanelCarrito extends ConsumerWidget {
  const _PanelCarrito({
    required this.clienteNombre,
    required this.onElegirCliente,
    required this.onQuitarCliente,
    required this.descGlobalCtrl,
    required this.obsCtrl,
    required this.descuentoGlobalCentimos,
    required this.onCambioDescuento,
    required this.onCobrar,
  });

  final String? clienteNombre;
  final VoidCallback onElegirCliente, onCambioDescuento, onCobrar;
  final VoidCallback? onQuitarCliente;
  final TextEditingController descGlobalCtrl, obsCtrl;
  final int descuentoGlobalCentimos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.paleta;
    final sesion = ref.watch(sesionActivaProvider);
    final carrito = ref.watch(carritoProvider);
    final cart = ref.read(carritoProvider.notifier);
    final total = totalDe(carrito, descuentoGlobal: descuentoGlobalCentimos);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onElegirCliente,
                icon: const Icon(Icons.person_outline, size: 17),
                label: Text(clienteNombre ?? 'Público general (cliente)', overflow: TextOverflow.ellipsis),
              ),
            ),
            if (onQuitarCliente != null)
              IconButton(onPressed: onQuitarCliente, icon: const Icon(Icons.close, size: 18)),
            if (carrito.isNotEmpty)
              IconButton(
                tooltip: 'Vaciar carrito',
                onPressed: cart.vaciar,
                icon: Icon(Icons.delete_sweep_outlined, color: p.rojoTexto),
              ),
          ]),
        ),
        Divider(height: 1, color: p.borde),
        Expanded(
          child: carrito.isEmpty
              ? const EstadoVacio(texto: 'Carrito vacío', icono: Icons.shopping_bag_outlined)
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: carrito.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final l = carrito[i];
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: p.superficieAlt, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borde)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Text(l.descripcionLibre ?? l.item.nombre, style: TextStyle(fontWeight: FontWeight.w500, color: p.tinta))),
                            IconButton(
                              tooltip: 'Quitar',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () => cart.cambiar(l.item.varianteId, 0),
                            ),
                          ]),
                          Row(children: [
                            IconButton.outlined(
                              tooltip: 'Disminuir cantidad',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.remove, size: 15),
                              onPressed: () => cart.cambiar(l.item.varianteId, l.cantidad - 1),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Text('${l.cantidad}', style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                            ),
                            IconButton.outlined(
                              tooltip: 'Aumentar cantidad',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.add, size: 15),
                              onPressed: () => cart.cambiar(l.item.varianteId, l.cantidad + 1),
                            ),
                            const Spacer(),
                            if (sesion.puede('ventas.descuento') || sesion.puede('ventas.precio_libre'))
                              IconButton(
                                tooltip: 'Editar precio / descuento',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.tune, size: 17, color: p.tenue),
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => _DialogoAjusteLinea(
                                    linea: l,
                                    puedePrecio: sesion.puede('ventas.precio_libre'),
                                    puedeDesc: sesion.puede('ventas.descuento'),
                                    alGuardar: (pu, desc) => cart.actualizarPrecioYDescuento(l.item.varianteId, precioUnitario: pu, descuento: desc),
                                  ),
                                ),
                              ),
                            Text(Dinero.mostrar(l.total), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                          ]),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.superficie, border: Border(top: BorderSide(color: p.borde))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sesion.puede('ventas.descuento') && carrito.isNotEmpty) ...[
                TextField(
                  controller: descGlobalCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Descuento global', prefixText: 'S/ ', isDense: true),
                  onChanged: (_) => onCambioDescuento(),
                ),
                const SizedBox(height: 8),
              ],
              TextField(controller: obsCtrl, decoration: const InputDecoration(labelText: 'Observación (opcional)', isDense: true)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.tinta)),
                  Text(Dinero.mostrar(total), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.marca, fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: carrito.isEmpty ? null : onCobrar,
                child: Text('Cobrar ${Dinero.mostrar(total)}'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DialogoLibre extends StatefulWidget {
  const _DialogoLibre({required this.alAgregar});
  final void Function(String desc, int precioCentimos, int cant) alAgregar;

  @override
  State<_DialogoLibre> createState() => _DialogoLibreState();
}

class _DialogoLibreState extends State<_DialogoLibre> {
  final _desc = TextEditingController();
  final _precio = TextEditingController();
  final _cant = TextEditingController(text: '1');

  @override
  void dispose() {
    _desc.dispose();
    _precio.dispose();
    _cant.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Producto o servicio libre'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _desc, decoration: const InputDecoration(labelText: 'Descripción')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: _cant, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cantidad'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio S/'))),
          ]),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final d = _desc.text.trim();
            final p = Dinero.leer(_precio.text) ?? 0;
            final c = int.tryParse(_cant.text.trim()) ?? 1;
            if (d.length < 2 || p <= 0 || c <= 0) return;
            widget.alAgregar(d, p, c);
            Navigator.pop(context);
          },
          child: const Text('Agregar'),
        ),
      ],
    );
  }
}

class _DialogoAjusteLinea extends StatefulWidget {
  const _DialogoAjusteLinea({required this.linea, required this.puedePrecio, required this.puedeDesc, required this.alGuardar});
  final LineaCarrito linea;
  final bool puedePrecio, puedeDesc;
  final void Function(int? pu, int? desc) alGuardar;

  @override
  State<_DialogoAjusteLinea> createState() => _DialogoAjusteLineaState();
}

class _DialogoAjusteLineaState extends State<_DialogoAjusteLinea> {
  late final TextEditingController _precio;
  late final TextEditingController _desc;

  @override
  void initState() {
    super.initState();
    _precio = TextEditingController(text: Dinero.api(widget.linea.precioAplicado));
    _desc = TextEditingController(text: Dinero.api(widget.linea.descuento));
  }

  @override
  void dispose() {
    _precio.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.linea.descripcionLibre ?? widget.linea.item.nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.puedePrecio)
            TextField(controller: _precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio unitario S/')),
          if (widget.puedePrecio && widget.puedeDesc) const SizedBox(height: 12),
          if (widget.puedeDesc)
            TextField(controller: _desc, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Descuento de línea S/')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            widget.alGuardar(
              widget.puedePrecio ? Dinero.leer(_precio.text) : null,
              widget.puedeDesc ? (Dinero.leer(_desc.text) ?? 0) : null,
            );
            Navigator.pop(context);
          },
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}

class _SelectorClienteDialog extends ConsumerStatefulWidget {
  const _SelectorClienteDialog();

  @override
  ConsumerState<_SelectorClienteDialog> createState() => _SelectorClienteDialogState();
}

class _SelectorClienteDialogState extends ConsumerState<_SelectorClienteDialog> {
  String _q = '';
  List<Map<String, dynamic>> _lista = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _buscar(''));
  }

  Future<void> _buscar(String v) async {
    setState(() => _q = v.trim());
    final res = await ref.read(baseLocalProvider).clientesLocales(_q, limite: 30);
    if (mounted) setState(() => _lista = res);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Seleccionar cliente'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Expanded(child: TextField(onChanged: _buscar, decoration: const InputDecoration(labelText: 'Buscar por nombre o DNI', prefixIcon: Icon(Icons.search)))),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  await abrirDialogoClienteRapido(context);
                  _buscar(_q);
                },
                child: const Text('+ Nuevo'),
              ),
            ]),
            const SizedBox(height: 10),
            Expanded(
              child: _lista.isEmpty
                  ? const EstadoVacio(texto: 'Sin clientes locales')
                  : ListView.builder(
                      itemCount: _lista.length,
                      itemBuilder: (_, i) {
                        final c = _lista[i];
                        return ListTile(
                          title: Text('${c['nombre_razon_social'] ?? ''}'),
                          subtitle: c['numero_documento'] != null ? Text('${c['numero_documento']}') : null,
                          onTap: () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
    );
  }
}
