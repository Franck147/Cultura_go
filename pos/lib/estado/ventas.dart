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
  List<LineaCarrito> build() => const [];

  void agregar(ItemCatalogo item, {int cantidad = 1}) {
    final i = state.indexWhere((l) => !l.esLibre && l.item.varianteId == item.varianteId);
    if (i < 0) {
      state = [...state, LineaCarrito(item, cantidad)];
    } else {
      cambiar(item.varianteId, state[i].cantidad + cantidad);
    }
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

  void cambiar(String varianteId, int cantidad) {
    state = [
      for (final l in state)
        if (l.item.varianteId != varianteId) l else if (cantidad > 0) l.copiar(cantidad: cantidad),
    ];
  }

  void actualizarPrecioYDescuento(String varianteId, {int? precioUnitario, int? descuento}) {
    state = [
      for (final l in state)
        if (l.item.varianteId == varianteId) l.copiar(precioUnitario: precioUnitario, descuento: descuento) else l,
    ];
  }

  void vaciar() => state = const [];
}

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
      pagosPayload.add({
        'id': const Uuid().v7(),
        'metodo_pago_id': c.metodo.id,
        'monto': Dinero.api(montoPago),
        if (rec != null) 'monto_recibido': Dinero.api(rec),
        if (c.referencia != null && c.referencia!.isNotEmpty) 'referencia': c.referencia,
      });
      pagosLocales.add({'metodo_pago_id': c.metodo.id, 'nombre': c.metodo.nombre, 'monto': montoPago});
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
        final serie = await _db.serie(sesion.cajaId);
        if (serie != null && r['serie'] == serie.serie) await _db.registrarNumeroUsado(serie.id, r['numero'] as int);
        await _guardar(id, numero, total, turno, pagosJson, offline: false);
        await _db.descontarStock(datos);
        ref.read(syncProvider.notifier).catalogoActualizado();
        return VentaRegistrada(id: id, numero: numero, total: total, vuelto: vuelto, offline: false, detalleApi: r);
      } on ErrorApi catch (e) {
        if (!e.sinConexion) rethrow;
      }
    }

    final serie = await _db.serie(sesion.cajaId);
    if (serie == null) {
      throw const ErrorApi(status: 422, codigo: 'SIN_SERIE', mensaje: 'La caja no tiene serie de tickets: sincroniza con conexión');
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
    await _db.encolar(const Uuid().v7(), 'venta.crear', datos, dependeDe: [if (turno?.opAbrir != null) turno!.opAbrir!]);
    final numero = '${serie.serie}-${n.toString().padLeft(6, '0')}';
    await _guardar(id, numero, total, turno, pagosJson, offline: true);
    await _db.descontarStock(datos);
    ref.read(syncProvider.notifier)
      ..catalogoActualizado()
      ..sincronizar();

    final detalleLocal = <String, dynamic>{
      'id': id,
      'numero_completo': numero,
      'fecha_emision': datos['fecha_emision'],
      'sucursal': {'nombre': sesion.sucursal},
      'usuario': {'nombre': sesion.usuario},
      if (clienteNombre != null) 'cliente': {'nombre': clienteNombre},
      'lineas': [
        for (final l in lineas)
          {'cantidad': l.cantidad, 'descripcion': l.descripcionLibre ?? l.item.nombre, 'total': Dinero.api(l.total)},
      ],
      'pagos': [
        for (final p in pagosLocales) {'metodo_pago_id': p['metodo_pago_id'], 'metodo': p['nombre'], 'monto': Dinero.api(p['monto'] as int)},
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

final metodosPagoProvider = FutureProvider<List<MetodoPago>>((ref) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).metodosPago(ref.watch(sesionActivaProvider).sucursalId);
});

final categoriasLocalProvider = FutureProvider<List<({String id, String nombre})>>((ref) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).categoriasLocales();
});

final busquedaProvider = FutureProvider.family<List<ItemCatalogo>, ({String texto, String? categoriaId})>((ref, filtro) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).buscar(filtro.texto, categoriaId: filtro.categoriaId);
});

final ventasTurnoProvider = StreamProvider<List<VentaLocal>>((ref) {
  final turno = ref.watch(cajaProvider).value;
  return ref.read(baseLocalProvider).ventasDelTurno(turno?.id);
});
