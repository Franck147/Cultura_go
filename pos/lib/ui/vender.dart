import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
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

final _totalCatalogoProvider = StreamProvider.autoDispose<int>((ref) => ref.watch(baseLocalProvider).totalCatalogo());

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
  final ValueNotifier<String?> _clienteNombreVN = ValueNotifier<String?>(null);

  void _setCliente(String? id, String? nombre, String? tel) {
    _clienteId = id;
    _clienteNombre = nombre;
    _clienteTel = tel;
    _clienteNombreVN.value = nombre;
  }

  @override
  void dispose() {
    _buscar.dispose();
    _obs.dispose();
    _descGlobal.dispose();
    _foco.dispose();
    _clienteNombreVN.dispose();
    super.dispose();
  }

  bool _agregar(ItemCatalogo item) {
    final aviso = ref.read(carritoProvider.notifier).agregar(item);
    if (aviso != null) {
      avisar(context, aviso, error: true);
      HapticFeedback.heavyImpact();
      return false;
    }
    HapticFeedback.selectionClick();
    return true;
  }

  void _cambiarCantidad(String varianteId, int nuevaCant) {
    final aviso = ref.read(carritoProvider.notifier).cambiar(varianteId, nuevaCant);
    if (aviso != null) {
      avisar(context, aviso, error: true);
      return;
    }
    HapticFeedback.selectionClick();
  }

  // Antirrebote del lector: el mismo código dos veces en < 0,8 s es una doble lectura
  String? _ultimoCodigo;
  DateTime _ultimoCodigoEn = DateTime.fromMillisecondsSinceEpoch(0);
  bool _procesandoCodigo = false;

  Future<void> _codigo(String valor) async {
    final codigo = valor.trim();
    if (codigo.isEmpty || _procesandoCodigo) return;
    final ahora = DateTime.now();
    if (codigo == _ultimoCodigo && ahora.difference(_ultimoCodigoEn) < const Duration(milliseconds: 800)) return;
    _ultimoCodigo = codigo;
    _ultimoCodigoEn = ahora;
    _procesandoCodigo = true;
    final ItemCatalogo? item;
    try {
      item = await ref.read(baseLocalProvider).porCodigo(codigo);
    } finally {
      _procesandoCodigo = false;
    }
    if (!mounted) return;
    if (item != null) {
      if (!_agregar(item)) {
        _foco.requestFocus();
        return;
      }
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
      _setCliente(
        res['id'] as String?,
        res['nombre_razon_social'] as String?,
        res['telefono'] as String?,
      );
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

  // La venta se cobra a precio de lista: un descuento al cliente se registra
  // desde el módulo Gastos, enlazado al ticket (Registrar descuento).
  int get _descuentoGlobalCentimos => 0;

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
      // El cliente también se puede elegir o cambiar desde el cobro
      alCambiarCliente: (id, nombre, tel) {
        if (!mounted) return;
        setState(() => _setCliente(id, nombre, tel));
      },
    );
    if (!mounted) return;
    if (ref.read(carritoProvider).isEmpty) {
      setState(() {
        _setCliente(null, null, null);
        _descGlobal.text = '0';
        _obs.clear();
      });
    }
  }

  Widget _botonMiniCarrito(PaletaCultura p, {required IconData icono, required String tooltip, required VoidCallback onTap, Color? fondo, Color? tint}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: fondo ?? p.superficieAlt,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: p.borde),
          ),
          child: Icon(icono, size: 15, color: tint ?? p.tinta),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final s = ref.watch(sesionActivaProvider);
    final api = ref.watch(apiProvider);
    // Carga la regla de stock negativo para que el carrito valide con ella
    ref.watch(permitirStockNegativoProvider);
    final hayCatalogo = (ref.watch(_totalCatalogoProvider).value ?? 0) > 0;
    final cats = ref.watch(categoriasLocalProvider).value ?? const [];
    final resultados = ref.watch(busquedaProvider((texto: _texto, categoriaId: _categoriaId)));
    final carrito = ref.watch(carritoProvider);
    final turno = ref.watch(cajaProvider).value;

    final ancho = MediaQuery.sizeOf(context).width;
    final dividir = ancho >= 980;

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
                  AsyncData(:final value) => LayoutBuilder(
                      builder: (_, constraints) {
                        final w = constraints.maxWidth;
                        if (w >= 420) {
                          return GridView.builder(
                            padding: EdgeInsets.fromLTRB(16, 4, 16, dividir ? 16 : 96),
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 225,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              mainAxisExtent: 192,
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
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: enCarrito > 0 ? p.marcaSuave : p.superficie,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: enCarrito > 0 ? p.marca : p.borde, width: enCarrito > 0 ? 1.8 : 1),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          ImagenRed(api: api, url: item.imagenUrl, tamano: 42),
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
                                                child: Text('$enCarrito', style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700)),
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
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.tinta),
                                        ),
                                      ),
                                      Text(
                                        Dinero.mostrar(item.precio),
                                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.marca, fontFeatures: const [FontFeature.tabularFigures()]),
                                      ),
                                      if (enCarrito > 0) ...[
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            _botonMiniCarrito(
                                              p,
                                              icono: Icons.remove,
                                              tooltip: 'Quitar 1',
                                              onTap: () => _cambiarCantidad(item.varianteId, enCarrito - 1),
                                            ),
                                            Expanded(
                                              child: Center(
                                                child: Text(
                                                  '$enCarrito',
                                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
                                                ),
                                              ),
                                            ),
                                            _botonMiniCarrito(
                                              p,
                                              icono: Icons.add,
                                              tooltip: 'Agregar 1',
                                              onTap: () => _agregar(item),
                                            ),
                                            const SizedBox(width: 4),
                                            _botonMiniCarrito(
                                              p,
                                              icono: Icons.close,
                                              tooltip: 'Deseleccionar',
                                              fondo: p.rojoFondo,
                                              tint: p.rojoTexto,
                                              onTap: () => _cambiarCantidad(item.varianteId, 0),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        }
                        return ListView.separated(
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
                                  _botonMiniCarrito(
                                    p,
                                    icono: Icons.remove,
                                    tooltip: 'Quitar 1',
                                    onTap: () => _cambiarCantidad(item.varianteId, enCarrito - 1),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6),
                                    child: Text('$enCarrito', style: TextStyle(fontWeight: FontWeight.w700, color: p.marca)),
                                  ),
                                  _botonMiniCarrito(
                                    p,
                                    icono: Icons.add,
                                    tooltip: 'Agregar 1',
                                    onTap: () => _agregar(item),
                                  ),
                                  const SizedBox(width: 4),
                                  _botonMiniCarrito(
                                    p,
                                    icono: Icons.close,
                                    tooltip: 'Deseleccionar',
                                    fondo: p.rojoFondo,
                                    tint: p.rojoTexto,
                                    onTap: () => _cambiarCantidad(item.varianteId, 0),
                                  ),
                                ],
                              ]),
                            );
                          },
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
      onQuitarCliente: _clienteId == null ? null : () => setState(() => _setCliente(null, null, null)),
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
                  width: ancho >= 1180 ? 380 : 330,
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
                              clienteNombreListenable: _clienteNombreVN,
                              onElegirCliente: _elegirCliente,
                              onQuitarCliente: () => setState(() => _setCliente(null, null, null)),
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
    required this.clienteNombreListenable,
    required this.onElegirCliente,
    required this.onQuitarCliente,
    required this.descGlobalCtrl,
    required this.obsCtrl,
    required this.descuentoGlobalCentimos,
    required this.onCambioDescuento,
    required this.onCobrar,
  });

  final ValueNotifier<String?> clienteNombreListenable;
  final VoidCallback onElegirCliente, onQuitarCliente, onCambioDescuento, onCobrar;
  final TextEditingController descGlobalCtrl, obsCtrl;
  final int descuentoGlobalCentimos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carrito de venta')),
      body: ValueListenableBuilder<String?>(
        valueListenable: clienteNombreListenable,
        builder: (_, nombreCliente, _) => _PanelCarrito(
          clienteNombre: nombreCliente,
          onElegirCliente: onElegirCliente,
          onQuitarCliente: nombreCliente == null ? null : onQuitarCliente,
          descGlobalCtrl: descGlobalCtrl,
          obsCtrl: obsCtrl,
          descuentoGlobalCentimos: descuentoGlobalCentimos,
          onCambioDescuento: onCambioDescuento,
          onCobrar: onCobrar,
        ),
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
                              onPressed: () {
                                final aviso = cart.cambiar(l.item.varianteId, l.cantidad + 1);
                                if (aviso != null) avisar(context, aviso, error: true);
                              },
                            ),
                            const Spacer(),
                            if (sesion.puede('ventas.precio_libre'))
                              IconButton(
                                tooltip: 'Editar precio',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.tune, size: 17, color: p.tenue),
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => _DialogoAjusteLinea(
                                    linea: l,
                                    puedePrecio: sesion.puede('ventas.precio_libre'),
                                    puedeDesc: false,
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
    return DialogoCultura(
      maxAncho: 500,
      titulo: 'Producto o servicio libre',
      cuerpo: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _desc, decoration: const InputDecoration(labelText: 'Descripción')),
          const SizedBox(height: 12),
          FilaResponsiva(
            hijos: [
              TextField(controller: _cant, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cantidad')),
              TextField(controller: _precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio S/')),
            ],
          ),
        ],
      ),
      acciones: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final d = _desc.text.trim();
            final p = Dinero.leer(_precio.text) ?? 0;
            final c = int.tryParse(_cant.text.trim()) ?? 0;
            if (d.length < 2) {
              avisar(context, 'Ingresa una descripción válida', error: true);
              return;
            }
            if (p <= 0 || c <= 0) {
              avisar(context, 'Cantidad y precio deben ser mayores a cero', error: true);
              return;
            }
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
    return DialogoCultura(
      maxAncho: 480,
      titulo: widget.linea.descripcionLibre ?? widget.linea.item.nombre,
      cuerpo: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.puedePrecio)
            TextField(controller: _precio, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Precio unitario S/')),
          if (widget.puedePrecio && widget.puedeDesc) const SizedBox(height: 12),
          if (widget.puedeDesc)
            TextField(controller: _desc, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Descuento de línea S/')),
        ],
      ),
      acciones: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final pu = widget.puedePrecio ? Dinero.leer(_precio.text) : widget.linea.precioAplicado;
            final desc = widget.puedeDesc ? (Dinero.leer(_desc.text) ?? -1) : 0;
            if (widget.puedePrecio && (pu == null || pu < 0)) {
              avisar(context, 'El precio unitario no puede ser negativo ni inválido', error: true);
              return;
            }
            final subtotal = (pu ?? widget.linea.precioAplicado) * widget.linea.cantidad;
            if (widget.puedeDesc && (desc < 0 || desc > subtotal)) {
              avisar(context, 'El descuento debe estar entre S/ 0.00 y ${Dinero.mostrar(subtotal)}', error: true);
              return;
            }
            widget.alGuardar(
              widget.puedePrecio ? pu : null,
              widget.puedeDesc ? desc : null,
            );
            Navigator.pop(context);
          },
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}

/// Selector de cliente (búsqueda local y alta rápida); devuelve la fila elegida o null.
Future<Map<String, dynamic>?> elegirClienteDialog(BuildContext context) =>
    showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _SelectorClienteDialog());

class _SelectorClienteDialog extends ConsumerStatefulWidget {
  const _SelectorClienteDialog();

  @override
  ConsumerState<_SelectorClienteDialog> createState() => _SelectorClienteDialogState();
}

class _SelectorClienteDialogState extends ConsumerState<_SelectorClienteDialog> {
  String _q = '';
  List<Map<String, dynamic>> _lista = const [];
  final _tel = TextEditingController();

  // Consulta RENIEC del DNI escrito cuando no está registrado
  String? _dniConsultado;
  bool _consultando = false;
  Map<String, dynamic>? _reniec;
  String? _errorReniec;
  bool _registrando = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _buscar(''));
  }

  @override
  void dispose() {
    _tel.dispose();
    super.dispose();
  }

  bool get _esDni => RegExp(r'^\d{8}$').hasMatch(_q);
  bool get _registrado => _lista.any((c) => '${c['numero_documento'] ?? ''}' == _q);

  Future<void> _buscar(String v) async {
    setState(() => _q = v.trim());
    final res = await ref.read(baseLocalProvider).clientesLocales(_q, limite: 30);
    if (!mounted) return;
    setState(() => _lista = res);
    if (_esDni && !_registrado && _dniConsultado != _q) _consultarDni(_q);
  }

  Future<void> _consultarDni(String dni) async {
    setState(() {
      _dniConsultado = dni;
      _consultando = true;
      _reniec = null;
      _errorReniec = null;
    });
    try {
      final r = await ref.read(apiProvider).get('/consultas/dni/$dni');
      if (!mounted || _q != dni) return;
      setState(() => _reniec = r);
    } on ErrorApi catch (e) {
      if (!mounted || _q != dni) return;
      setState(() => _errorReniec = e.sinConexion ? 'Sin conexión: no se puede consultar RENIEC.' : e.mensaje);
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  Future<void> _registrarDesdeReniec() async {
    setState(() => _registrando = true);
    try {
      final c = await ref.read(ventasProvider).crearClienteRapido(
            nombreRazonSocial: '${_reniec!['nombre_razon_social']}',
            dni: _q,
            telefono: _tel.text,
            fuenteDatos: 'RENIEC',
          );
      if (mounted) Navigator.pop(context, c);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  Widget _tarjetaReniec(BuildContext context) {
    final p = context.paleta;
    Widget caja(List<Widget> hijos) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: p.marcaSuave, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.marca.withValues(alpha: 0.4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: hijos),
        );
    if (_consultando) {
      return caja([
        Row(children: [
          const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(child: Text('El DNI $_q no está registrado: buscando en RENIEC…', style: TextStyle(color: p.tenue))),
        ]),
      ]);
    }
    if (_reniec != null) {
      return caja([
        Text('No está registrado · RENIEC encontró:', style: TextStyle(fontSize: 12, color: p.tenue)),
        const SizedBox(height: 2),
        Text('${_reniec!['nombre_razon_social']}'.toUpperCase(), style: TextStyle(fontWeight: FontWeight.w700, color: p.tinta)),
        Text('DNI $_q', style: TextStyle(fontSize: 12, color: p.tenue)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _tel,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'WhatsApp / Teléfono (opcional)', isDense: true),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _registrando ? null : _registrarDesdeReniec,
            icon: const Icon(Icons.person_add_alt_1, size: 18),
            label: Text(_registrando ? 'Registrando…' : 'Registrar y usar'),
          ),
        ]),
      ]);
    }
    return caja([
      Text('El DNI $_q no está registrado. ${_errorReniec ?? ''}', style: TextStyle(color: p.tenue)),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          await abrirDialogoClienteRapido(context);
          _dniConsultado = null;
          _buscar(_q);
        },
        icon: const Icon(Icons.person_add_alt, size: 18),
        label: const Text('Registrar a mano'),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final mostrarReniec = _esDni && !_registrado && _dniConsultado == _q;
    return DialogoCultura(
      maxAncho: 560,
      desplazable: false,
      titulo: 'Seleccionar cliente',
      cuerpo: Column(
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                autofocus: true,
                onChanged: _buscar,
                decoration: const InputDecoration(labelText: 'DNI o nombre', prefixIcon: Icon(Icons.search)),
              ),
            ),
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
          if (mostrarReniec) _tarjetaReniec(context),
          Expanded(
            child: _lista.isEmpty
                ? (mostrarReniec ? const SizedBox.shrink() : const EstadoVacio(texto: 'Sin clientes locales'))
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
      acciones: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
    );
  }
}
