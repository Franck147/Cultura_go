import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../datos/base_local.dart';
import '../nucleo/dinero.dart';
import 'caja.dart';
import 'sesion.dart';
import 'sincronizacion.dart';

class LineaCarrito {
  const LineaCarrito(
    this.item,
    this.cantidad, {
    this.precioUnitario,
    this.descuento = 0,
    this.descripcionLibre,
    this.unidadMedidaLibre,
  });

  final ItemCatalogo item;
  final int cantidad;
  final int? precioUnitario;
  final int descuento;
  final String? descripcionLibre;
  final String? unidadMedidaLibre;

  bool get esLibre => descripcionLibre != null;
  int get precioAplicado => precioUnitario ?? item.precio;
  int get importe => precioAplicado * cantidad;
  int get total => importe > descuento ? importe - descuento : 0;

  LineaCarrito copiar({int? cantidad, int? precioUnitario, int? descuento}) => LineaCarrito(
        item,
        cantidad ?? this.cantidad,
        precioUnitario: precioUnitario ?? this.precioUnitario,
        descuento: descuento ?? this.descuento,
        descripcionLibre: descripcionLibre,
        unidadMedidaLibre: unidadMedidaLibre,
      );
}

int totalDe(List<LineaCarrito> lineas, {int descuentoGlobal = 0}) {
  final bruto = lineas.fold<int>(0, (s, l) => s + l.total) - descuentoGlobal;
  return bruto > 0 ? bruto : 0;
}

class CarritoNotifier extends Notifier<List<LineaCarrito>> {
  @override
  List<LineaCarrito> build() {
    // Al cambiar de sucursal o cerrar sesión se limpia el carrito automáticamente.
    ref.watch(sesionProvider.select((s) => s.value?.sucursalId));
    return const [];
  }

  /// Agrega al carrito; devuelve el aviso si no alcanza el stock de la sucursal.
  String? agregar(ItemCatalogo item, {int cantidad = 1}) {
    final i = state.indexWhere((l) => !l.esLibre && l.item.varianteId == item.varianteId);
    if (i >= 0) return cambiar(item.varianteId, state[i].cantidad + cantidad);
    final aviso = _validarStock(item, cantidad);
    if (aviso != null) return aviso;
    state = [...state, LineaCarrito(item, cantidad)];
    return null;
  }

  String? _validarStock(ItemCatalogo item, int nuevaCantidad) {
    if (ref.read(permitirStockNegativoProvider).value == true) return null;
    final cabe = limiteStockCarrito(state, item, nuevaCantidad);
    return cabe == null ? null : (cabe == 0 ? 'Sin stock de ${item.nombre}' : 'Stock disponible de ${item.nombre}: $cabe (incluye lo ya agregado)');
  }

  void agregarLibre({required String descripcion, required int precioUnitario, int cantidad = 1}) {
    final item = ItemCatalogo(
      varianteId: 'libre-${const Uuid().v7()}',
      nombre: descripcion,
      codigos: ' ',
      precio: precioUnitario,
      factor: 1,
      busqueda: '',
    );
    state = [
      ...state,
      LineaCarrito(item, cantidad, precioUnitario: precioUnitario, descripcionLibre: descripcion, unidadMedidaLibre: 'UND'),
    ];
  }

  /// Cambia la cantidad; al aumentar valida el stock (devuelve el aviso si no alcanza).
  String? cambiar(String varianteId, int cantidad) {
    final actual = state.where((l) => l.item.varianteId == varianteId).firstOrNull;
    if (actual != null && !actual.esLibre && cantidad > actual.cantidad) {
      final aviso = _validarStock(actual.item, cantidad);
      if (aviso != null) return aviso;
    }
    state = [
      for (final l in state)
        if (l.item.varianteId != varianteId) l else if (cantidad > 0) l.copiar(cantidad: cantidad),
    ];
    return null;
  }

  void actualizarPrecioYDescuento(String varianteId, {int? precioUnitario, int? descuento}) {
    state = [
      for (final l in state)
        if (l.item.varianteId == varianteId) l.copiar(precioUnitario: precioUnitario, descuento: descuento) else l,
    ];
  }

  void vaciar() => state = const [];
}

/// Unidades de la variante que caben en el stock de la sucursal si la línea
/// pasa a [nuevaCantidad], o null si alcanza. Las variantes que comparten SKU
/// (p. ej. pote y scoop) consumen del mismo saldo. Sin SKU no se controla.
int? limiteStockCarrito(List<LineaCarrito> lineas, ItemCatalogo item, int nuevaCantidad) {
  final sku = item.skuId;
  final saldo = item.stockSku;
  if (sku == null || saldo == null) return null;
  final otras = lineas
      .where((l) => !l.esLibre && l.item.skuId == sku && l.item.varianteId != item.varianteId)
      .fold<double>(0, (s, l) => s + l.cantidad * l.item.factor);
  if (otras + nuevaCantidad * item.factor <= saldo + 1e-9) return null;
  final cabe = ((saldo - otras) / item.factor).floor();
  return cabe < 0 ? 0 : cabe;
}

/// Regla de la empresa «Permitir ventas con stock cero o negativo» (réplica local).
final permitirStockNegativoProvider = FutureProvider<bool>((ref) async {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  final cfg = await ref.read(baseLocalProvider).configuracion();
  return cfg?['permitir_stock_negativo'] == true;
});

final carritoProvider = NotifierProvider<CarritoNotifier, List<LineaCarrito>>(CarritoNotifier.new);

class Cobro {
  const Cobro({required this.metodo, this.monto, this.recibido, this.referencia});
  final MetodoPago metodo;
  final int? monto;
  final int? recibido;
  final String? referencia;
}

class VentaRegistrada {
  const VentaRegistrada({
    required this.id,
    required this.numero,
    required this.total,
    required this.vuelto,
    required this.offline,
    this.detalleApi,
  });
  final String id, numero;
  final int total, vuelto;
  final bool offline;
  final Map<String, dynamic>? detalleApi;
}

class ServicioVentas {
  ServicioVentas(this.ref);
  final Ref ref;

  BaseLocal get _db => ref.read(baseLocalProvider);

  Future<VentaRegistrada> registrar(
    List<LineaCarrito> lineas,
    Object cobroOLista, {
    String? clienteId,
    String? clienteNombre,
    int descuentoGlobal = 0,
    String? observaciones,
    bool esCredito = false,
  }) async {
    final sesion = ref.read(sesionActivaProvider);
    if (!sesion.puede('ventas.crear')) {
      throw const ErrorApi(status: 403, codigo: 'SIN_PERMISO', mensaje: 'Tu rol no puede registrar ventas');
    }
    final turno = await ref.read(cajaProvider.future);
    final config = await _db.configuracion();
    if (turno == null && (config?['requiere_caja_abierta'] ?? true) == true) {
      throw const ErrorApi(status: 422, codigo: 'CAJA_CERRADA', mensaje: 'Abre la caja antes de vender');
    }

    final cobros = cobroOLista is List<Cobro> ? cobroOLista : [cobroOLista as Cobro];
    final total = totalDe(lineas, descuentoGlobal: descuentoGlobal);
    final id = const Uuid().v7();

    final pagosPayload = <Map<String, dynamic>>[];
    final pagosLocales = <Map<String, dynamic>>[];
    var vuelto = 0;

    for (final c in cobros) {
      final montoPago = c.monto ?? total;
      if (montoPago <= 0) continue;
      final rec = c.metodo.permiteVuelto && (c.recibido ?? 0) > montoPago ? c.recibido! : null;
      if (rec != null) vuelto += rec - montoPago;
      final recStr = rec == null ? null : Dinero.api(rec);
      pagosPayload.add({
        'id': const Uuid().v7(),
        'metodo_pago_id': c.metodo.id,
        'monto': Dinero.api(montoPago),
        'monto_recibido': ?recStr,
        if (c.referencia != null && c.referencia!.isNotEmpty) 'referencia': c.referencia,
      });
      pagosLocales.add({
        'metodo_pago_id': c.metodo.id,
        'nombre': c.metodo.nombre,
        'monto': montoPago,
        'monto_recibido': ?rec,
      });
    }

    final datos = <String, dynamic>{
      'id': id,
      'turno_caja_id': ?turno?.id,
      if (clienteId != null && clienteId.isNotEmpty) 'cliente_id': clienteId,
      if (descuentoGlobal > 0) 'descuento_global': Dinero.api(descuentoGlobal),
      if (observaciones != null && observaciones.trim().isNotEmpty) 'observaciones': observaciones.trim(),
      'lineas': [
        for (final l in lineas)
          {
            if (!l.esLibre) 'variante_id': l.item.varianteId,
            if (l.esLibre) 'descripcion': l.descripcionLibre,
            if (l.esLibre) 'unidad_medida': l.unidadMedidaLibre ?? 'UND',
            'cantidad': '${l.cantidad}',
            'precio_unitario': Dinero.api(l.precioAplicado),
            if (l.descuento > 0) 'descuento': Dinero.api(l.descuento),
          },
      ],
      'pagos': pagosPayload,
      'total_esperado': Dinero.api(total),
    };
    final pagosJson = jsonEncode(pagosLocales);

    if ((await _db.porEnviar(limite: 1)).isEmpty && !(turno?.pendiente ?? false)) {
      try {
        final r = await ref.read(apiProvider).post('/ventas', datos, espera: const Duration(seconds: 15));
        final numero = r['numero_completo'] as String;
        final serie = await _db.serie(sesion.cajaId, sucursalId: sesion.sucursalId);
        if (serie != null && r['serie'] == serie.serie) await _db.registrarNumeroUsado(serie.id, r['numero'] as int);
        await _guardar(id, numero, total, turno, pagosJson, offline: false);
        await _db.descontarStock(datos);
        ref.read(syncProvider.notifier).catalogoActualizado();
        return VentaRegistrada(id: id, numero: numero, total: total, vuelto: vuelto, offline: false, detalleApi: r);
      } on ErrorApi catch (e) {
        if (!e.sinConexion) rethrow;
      }
    }

    final serie = await _db.serie(sesion.cajaId, sucursalId: sesion.sucursalId);
    if (serie == null) {
      throw const ErrorApi(status: 422, codigo: 'SIN_SERIE', mensaje: 'Ni la caja ni la sucursal tienen serie de tickets: créala en la web y sincroniza con conexión');
    }
    final n = await _db.siguienteNumero(serie);
    final emision = DateTime.now().toUtc();
    datos
      ..['es_offline'] = true
      ..['serie_id'] = serie.id
      ..['numero'] = n
      ..['fecha_emision'] = DateTime.utc(
              emision.year, emision.month, emision.day, emision.hour, emision.minute, emision.second)
          .toIso8601String();
    // Si el cliente también se creó offline, la venta espera a que su alta se aplique
    final opCliente = clienteId == null || clienteId.isEmpty ? null : await _db.operacionPendienteCliente(clienteId);
    await _db.encolar(const Uuid().v7(), 'venta.crear', datos, dependeDe: [
      if (turno?.opAbrir != null) turno!.opAbrir!,
      ?opCliente,
    ]);
    final numero = '${serie.serie}-${n.toString().padLeft(6, '0')}';
    await _guardar(id, numero, total, turno, pagosJson, offline: true);
    await _db.descontarStock(datos);
    ref.read(syncProvider.notifier)
      ..catalogoActualizado()
      ..sincronizar();

    final descuentoItems = lineas.fold<int>(0, (s, l) => s + l.descuento);
    final detalleLocal = <String, dynamic>{
      'id': id,
      'numero_completo': numero,
      'fecha_emision': datos['fecha_emision'],
      'sucursal': {'nombre': sesion.sucursal},
      'usuario': {'nombre': sesion.usuario},
      if (clienteNombre != null) 'cliente': {'nombre': clienteNombre},
      if (descuentoItems > 0) 'descuento_items': Dinero.api(descuentoItems),
      if (descuentoGlobal > 0) 'descuento_global': Dinero.api(descuentoGlobal),
      'lineas': [
        for (final l in lineas)
          {
            'cantidad': l.cantidad,
            'descripcion': l.descripcionLibre ?? l.item.nombre,
            'precio_unitario': Dinero.api(l.precioAplicado),
            if (l.descuento > 0) 'descuento': Dinero.api(l.descuento),
            'total': Dinero.api(l.total),
          },
      ],
      'pagos': [
        for (final p in pagosLocales)
          {
            'metodo_pago_id': p['metodo_pago_id'],
            'metodo': p['nombre'],
            'monto': Dinero.api(p['monto'] as int),
            'monto_recibido': ?(p['monto_recibido'] as int?),
          },
      ],
      'total': Dinero.api(total),
      'vuelto': Dinero.api(vuelto),
      if (esCredito) 'saldo_pendiente': Dinero.api((total - pagosLocales.fold<int>(0, (s, p) => s + (p['monto'] as int))).clamp(0, total)),
    };

    return VentaRegistrada(id: id, numero: numero, total: total, vuelto: vuelto, offline: true, detalleApi: detalleLocal);
  }

  Future<bool> registrarMovimientoCaja({
    required String tipo,
    required String conceptoId,
    required int montoCentimos,
    String? metodoPagoId,
    String? descripcion,
    String? documentoRef,
    String? ventaId, // ticket del descuento a cliente (concepto DESCUENTO_CLIENTE)
  }) async {
    final turno = await ref.read(cajaProvider.future);
    final datos = <String, dynamic>{
      'id': const Uuid().v7(),
      'tipo': tipo,
      'concepto_id': conceptoId,
      'monto': Dinero.api(montoCentimos),
      if (turno != null) 'turno_caja_id': turno.id,
      if (metodoPagoId != null && metodoPagoId.isNotEmpty) 'metodo_pago_id': metodoPagoId,
      if (descripcion != null && descripcion.trim().isNotEmpty) 'descripcion': descripcion.trim(),
      if (documentoRef != null && documentoRef.trim().isNotEmpty) 'documento_ref': documentoRef.trim(),
      'venta_id': ?ventaId,
    };
    if ((await _db.porEnviar(limite: 1)).isEmpty && !(turno?.pendiente ?? false)) {
      try {
        await ref.read(apiProvider).post('/movimientos-caja', datos);
        return false;
      } on ErrorApi catch (e) {
        if (!e.sinConexion) rethrow;
      }
    }
    await _db.encolar(const Uuid().v7(), 'movimiento_caja.crear', datos, dependeDe: [if (turno?.opAbrir != null) turno!.opAbrir!]);
    ref.read(syncProvider.notifier).sincronizar();
    return true;
  }

  Future<bool> guardarCliente({
    String? existenteId,
    required String tipoDocumento,
    String? numeroDocumento,
    required String nombreRazonSocial,
    String? telefono,
    String? email,
    String? direccion,
    String? notas,
    String? limiteCredito,
    String fuenteDatos = 'MANUAL',
    bool activo = true,
  }) async {
    final body = <String, dynamic>{
      'tipo_documento': tipoDocumento,
      if (numeroDocumento != null && numeroDocumento.trim().isNotEmpty) 'numero_documento': numeroDocumento.trim(),
      'nombre_razon_social': nombreRazonSocial.trim(),
      if (telefono != null && telefono.trim().isNotEmpty) 'telefono': telefono.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (direccion != null && direccion.trim().isNotEmpty) 'direccion': direccion.trim(),
      if (notas != null && notas.trim().isNotEmpty) 'notas': notas.trim(),
      if (limiteCredito != null && limiteCredito.trim().isNotEmpty) 'limite_credito': limiteCredito.trim(),
      'fuente_datos': fuenteDatos,
    };

    try {
      if (existenteId != null) {
        await ref.read(apiProvider).patch('/clientes/$existenteId', {...body, 'activo': activo});
      } else {
        await ref.read(apiProvider).post('/clientes', {'id': const Uuid().v7(), ...body});
      }
      return false;
    } on ErrorApi catch (e) {
      if (!e.sinConexion || existenteId != null) rethrow;
    }

    final id = const Uuid().v7();
    await _db.encolar(const Uuid().v7(), 'cliente.guardar', {'id': id, ...body});
    ref.read(syncProvider.notifier).sincronizar();
    return true;
  }

  /// Alta rápida desde el punto de venta (p. ej. tras consultar el DNI en RENIEC).
  /// Devuelve el cliente para usarlo en la venta; sin conexión queda en cola con
  /// el mismo id, que la venta offline referencia y se sincroniza antes que ella.
  Future<Map<String, dynamic>> crearClienteRapido({
    required String nombreRazonSocial,
    String? dni,
    String? telefono,
    String fuenteDatos = 'MANUAL',
  }) async {
    final id = const Uuid().v7();
    final body = <String, dynamic>{
      'id': id,
      'tipo_documento': dni != null && dni.trim().isNotEmpty ? '1' : '0',
      if (dni != null && dni.trim().isNotEmpty) 'numero_documento': dni.trim(),
      'nombre_razon_social': nombreRazonSocial.trim().toUpperCase(),
      if (telefono != null && telefono.trim().isNotEmpty) 'telefono': telefono.trim(),
      'fuente_datos': fuenteDatos,
    };
    try {
      return await ref.read(apiProvider).post('/clientes', body);
    } on ErrorApi catch (e) {
      if (!e.sinConexion) rethrow;
    }
    await _db.encolar(const Uuid().v7(), 'cliente.guardar', body);
    ref.read(syncProvider.notifier).sincronizar();
    return body;
  }

  Future<void> _guardar(String id, String numero, int total, TurnoLocal? turno, String pagos, {required bool offline}) =>
      _db.guardarVenta(VentasLocalesCompanion.insert(
        id: id,
        numero: numero,
        total: total,
        turnoId: Value(turno?.id),
        pagos: pagos,
        fecha: DateTime.now(),
        offline: offline,
        estado: offline ? 'PENDIENTE' : 'SINCRONIZADA',
      ));
}

final ventasProvider = Provider<ServicioVentas>(ServicioVentas.new);

// Providers de pantalla: se liberan solos cuando ninguna pantalla los usa (autoDispose).
final metodosPagoProvider = FutureProvider.autoDispose<List<MetodoPago>>((ref) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).metodosPago(ref.watch(sesionActivaProvider).sucursalId);
});

final categoriasLocalProvider = FutureProvider.autoDispose<List<({String id, String nombre})>>((ref) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).categoriasLocales();
});

// Cada texto buscado era una entrada que nunca se liberaba
final busquedaProvider = FutureProvider.autoDispose.family<List<ItemCatalogo>, ({String texto, String? categoriaId})>((ref, filtro) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).buscar(filtro.texto, categoriaId: filtro.categoriaId);
});

final ventasTurnoProvider = StreamProvider.autoDispose<List<VentaLocal>>((ref) {
  final turno = ref.watch(cajaProvider).value;
  return ref.read(baseLocalProvider).ventasDelTurno(turno?.id);
});
