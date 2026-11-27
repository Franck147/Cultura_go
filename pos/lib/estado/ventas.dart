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
  const LineaCarrito(this.item, this.cantidad);
  final ItemCatalogo item;
  final int cantidad;

  int get importe => item.precio * cantidad;
  int get icbper => item.icbper ? icbperPorUnidad * cantidad : 0;

  /// Igual que el backend: total = round2(cantidad × precio) + ICBPER (sin descuentos en el POS por ahora).
  int get total => importe + icbper;
}

int totalDe(List<LineaCarrito> lineas) => lineas.fold(0, (s, l) => s + l.total);

class CarritoNotifier extends Notifier<List<LineaCarrito>> {
  @override
  List<LineaCarrito> build() => const [];

  void agregar(ItemCatalogo item, {int cantidad = 1}) {
    final i = state.indexWhere((l) => l.item.varianteId == item.varianteId);
    if (i < 0) {
      state = [...state, LineaCarrito(item, cantidad)];
    } else {
      cambiar(item.varianteId, state[i].cantidad + cantidad);
    }
  }

  void cambiar(String varianteId, int cantidad) {
    state = [
      for (final l in state)
        if (l.item.varianteId != varianteId) l else if (cantidad > 0) LineaCarrito(l.item, cantidad),
    ];
  }

  void vaciar() => state = const [];
}

final carritoProvider = NotifierProvider<CarritoNotifier, List<LineaCarrito>>(CarritoNotifier.new);

class Cobro {
  const Cobro({required this.metodo, this.recibido, this.referencia});
  final MetodoPago metodo;
  final int? recibido; // céntimos entregados por el cliente (solo efectivo)
  final String? referencia;
}

class VentaRegistrada {
  const VentaRegistrada({required this.id, required this.numero, required this.total, required this.vuelto, required this.offline});
  final String id, numero;
  final int total, vuelto;
  final bool offline;
}

/// Registra un ticket. Con conexión y sin cola pendiente va directo a
/// `POST /ventas` (el servidor numera); si no hay red, o hay operaciones
/// anteriores sin enviar (para conservar el orden), se numera con la serie de
/// la caja y se encola `venta.crear` con `es_offline`.
class ServicioVentas {
  ServicioVentas(this.ref);
  final Ref ref;

  BaseLocal get _db => ref.read(baseLocalProvider);

  Future<VentaRegistrada> registrar(List<LineaCarrito> lineas, Cobro cobro) async {
    final sesion = ref.read(sesionActivaProvider);
    if (!sesion.puede('ventas.crear')) {
      throw const ErrorApi(status: 403, codigo: 'SIN_PERMISO', mensaje: 'Tu rol no puede registrar ventas');
    }
    final turno = await ref.read(cajaProvider.future);
    final config = await _db.configuracion();
    if (turno == null && (config?['requiere_caja_abierta'] ?? true) == true) {
      throw const ErrorApi(status: 422, codigo: 'CAJA_CERRADA', mensaje: 'Abre la caja antes de vender');
    }

    final total = totalDe(lineas);
    final recibido = cobro.metodo.permiteVuelto && (cobro.recibido ?? 0) > total ? cobro.recibido : null;
    final id = const Uuid().v7();
    final datos = <String, dynamic>{
      'id': id,
      'tipo_comprobante': 'TICKET',
      'turno_caja_id': ?turno?.id,
      'lineas': [
        for (final l in lineas)
          {'variante_id': l.item.varianteId, 'cantidad': '${l.cantidad}', 'precio_unitario': Dinero.api(l.item.precio)},
      ],
      'pagos': [
        {
          'id': const Uuid().v7(),
          'metodo_pago_id': cobro.metodo.id,
          'monto': Dinero.api(total),
          if (recibido != null) 'monto_recibido': Dinero.api(recibido),
          if (cobro.referencia != null && cobro.referencia!.isNotEmpty) 'referencia': cobro.referencia,
        },
      ],
      'total_esperado': Dinero.api(total),
    };
    final vuelto = recibido == null ? 0 : recibido - total;
    final pagos = jsonEncode([
      {'metodo_pago_id': cobro.metodo.id, 'nombre': cobro.metodo.nombre, 'monto': total},
    ]);

    if ((await _db.porEnviar(limite: 1)).isEmpty && !(turno?.pendiente ?? false)) {
      try {
        final r = await ref.read(apiProvider).post('/ventas', datos, espera: const Duration(seconds: 15));
        final numero = r['numero_completo'] as String;
        final serie = await _db.serie(sesion.cajaId, 'TICKET');
        if (serie != null && r['serie'] == serie.serie) await _db.registrarNumeroUsado(serie.id, r['numero'] as int);
        await _guardar(id, numero, total, turno, pagos, offline: false);
        await _db.descontarStock(datos);
        ref.read(syncProvider.notifier).catalogoActualizado();
        return VentaRegistrada(id: id, numero: numero, total: total, vuelto: vuelto, offline: false);
      } on ErrorApi catch (e) {
        if (!e.sinConexion) rethrow;
      }
    }

    final serie = await _db.serie(sesion.cajaId, 'TICKET');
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
    await _guardar(id, numero, total, turno, pagos, offline: true);
    await _db.descontarStock(datos);
    ref.read(syncProvider.notifier)
      ..catalogoActualizado()
      ..sincronizar(); // por si la red volvió
    return VentaRegistrada(id: id, numero: numero, total: total, vuelto: vuelto, offline: true);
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

final busquedaProvider = FutureProvider.family<List<ItemCatalogo>, String>((ref, texto) {
  ref.watch(syncProvider.select((s) => s.versionCatalogo));
  return ref.read(baseLocalProvider).buscar(texto);
});

final ventasTurnoProvider = StreamProvider<List<VentaLocal>>((ref) {
  final turno = ref.watch(cajaProvider).value;
  return ref.read(baseLocalProvider).ventasDelTurno(turno?.id);
});
