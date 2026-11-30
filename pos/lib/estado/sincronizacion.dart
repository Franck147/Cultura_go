import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../datos/base_local.dart';
import 'caja.dart';
import 'sesion.dart';

class EstadoSync {
  const EstadoSync({
    this.sincronizando = false,
    this.enLinea,
    this.ultima,
    this.error,
    this.relojDesfasado = false,
    this.versionCatalogo = 0,
  });

  final bool sincronizando;
  final bool? enLinea; // null: aún no se intentó
  final DateTime? ultima;
  final String? error;
  final bool relojDesfasado;
  final int versionCatalogo; // sube tras cada pull: las búsquedas se refrescan

  EstadoSync copiar({bool? sincronizando, bool? enLinea, DateTime? ultima, String? error, bool limpiarError = false,
          bool? relojDesfasado, int? versionCatalogo}) =>
      EstadoSync(
        sincronizando: sincronizando ?? this.sincronizando,
        enLinea: enLinea ?? this.enLinea,
        ultima: ultima ?? this.ultima,
        error: limpiarError ? null : (error ?? this.error),
        relojDesfasado: relojDesfasado ?? this.relojDesfasado,
        versionCatalogo: versionCatalogo ?? this.versionCatalogo,
      );
}

/// Sincronización con el servidor según docs/sync-offline.md: push antes que
/// pull, cursor persistido, reintento automático cada 45 s.
class SyncNotifier extends Notifier<EstadoSync> {
  Timer? _timer;
  Future<void>? _enCurso;

  BaseLocal get _db => ref.read(baseLocalProvider);
  Api get _api => ref.read(apiProvider);

  @override
  EstadoSync build() {
    ref.onDispose(() => _timer?.cancel());
    return const EstadoSync();
  }

  void iniciarAutomatico() {
    _timer ??= Timer.periodic(const Duration(seconds: 45), (_) => sincronizar());
  }

  /// El catálogo local cambió (p. ej. se descontó stock al vender): refresca las búsquedas.
  void catalogoActualizado() => state = state.copiar(versionCatalogo: state.versionCatalogo + 1);

  void detener() {
    _timer?.cancel();
    _timer = null;
  }

  /// Push + pull + estado de caja. Llamadas simultáneas comparten la misma ejecución.
  Future<void> sincronizar() => _enCurso ??= _sincronizar().whenComplete(() => _enCurso = null);

  Future<void> _sincronizar() async {
    final sesion = ref.read(sesionProvider).value;
    if (sesion == null) return;
    state = state.copiar(sincronizando: true);
    try {
      final estado = await _api.get('/sync/estado', sinSucursal: true);
      final hora = DateTime.parse(estado['hora_servidor'] as String);
      final desfase = hora.difference(DateTime.now()).abs() > const Duration(minutes: 5);

      await enviarPendientes(sesion.dispositivoId);
      await _pull(sesion.sucursalId);
      await ref.read(cajaProvider.notifier).refrescar();
      // Datos de sucursales editados en otro equipo (encabezado y ticket offline)
      try {
        await ref.read(sesionProvider.notifier).refrescarPerfil();
      } catch (_) {}
      state = state.copiar(
          sincronizando: false,
          enLinea: true,
          ultima: DateTime.now(),
          limpiarError: true,
          relojDesfasado: desfase,
          versionCatalogo: state.versionCatalogo + 1);
    } catch (e) {
      final err = ErrorApi.de(e);
      state = state.copiar(sincronizando: false, enLinea: !err.sinConexion, error: err.sinConexion ? null : err.mensaje);
    }
  }

  /// Envía la cola en lotes de hasta 500. Se detiene si un lote no avanza
  /// (todo OMITIDA): se reintentará en la próxima sincronización.
  ///
  /// - Lo que depende de una operación rechazada/descartada no se envía (queda
  ///   en conflicto local para resolverlo en Sincronizar) y no frena la cola.
  /// - Cada alta de cliente cierra su lote: si el servidor le asigna otro id
  ///   (el documento ya existía), las ventas siguientes se corrigen antes de enviarse.
  Future<void> enviarPendientes(String dispositivoId) async {
    for (var vuelta = 0; vuelta < 50; vuelta++) {
      await _db.bloquearDependientes();
      final pendientes = await _db.porEnviar();
      if (pendientes.isEmpty) return;
      final corte = pendientes.indexWhere((o) => o.tipo == 'cliente.guardar');
      final ops = corte >= 0 ? pendientes.sublist(0, corte + 1) : pendientes;
      final r = await _api.post('/sync/push', {
        'lote_id': const Uuid().v7(),
        'dispositivo_id': dispositivoId,
        'operaciones': [
          for (final o in ops)
            {
              'id': o.id,
              'secuencia_local': o.secuencia,
              'tipo': o.tipo,
              'creado_en': o.creadoEn.toUtc().toIso8601String(),
              'depende_de': jsonDecode(o.dependeDe),
              'datos': jsonDecode(o.datos),
            },
        ],
      });
      var avance = false;
      final porId = {for (final o in ops) o.id: o};
      for (final x in (r['resultados'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final id = x['id'] as String;
        final estado = x['estado'] as String;
        final error = x['error'] as Map<String, dynamic>?;
        final mensaje = error == null ? null : '${error['code']}: ${error['detail'] ?? error['title']}';
        await _db.marcarResultado(id, estado, error: mensaje, entidadId: x['entidad_id'] as String?);
        if (estado != EstadoOperacion.omitida) avance = true;
        final op = porId[id];
        if (op != null) await _efectos(op, estado, x['entidad_id'] as String?);
      }
      if (!avance) return;
      // Lote completo sin corte y menor al máximo: no queda nada más por enviar
      if (ops.length == pendientes.length && pendientes.length < 500) return;
    }
  }

  Future<void> _efectos(OperacionLocal op, String estado, String? entidadId) async {
    final datos = jsonDecode(op.datos) as Map<String, dynamic>;
    switch (op.tipo) {
      case 'venta.crear':
        if (EstadoOperacion.exitosa(estado)) {
          await _db.marcarVenta(datos['id'] as String, 'SINCRONIZADA');
        } else if (estado == EstadoOperacion.rechazada || estado == EstadoOperacion.conflicto) {
          await _db.marcarVenta(datos['id'] as String, 'RECHAZADA');
        }
      case 'jornada.abrir':
        // Fusión: otra caja ya había abierto la jornada del día.
        if (EstadoOperacion.exitosa(estado) && entidadId != null) {
          await ref.read(cajaProvider.notifier).jornadaConfirmada(entidadId);
        }
      case 'turno.abrir':
        if (EstadoOperacion.exitosa(estado)) await ref.read(cajaProvider.notifier).turnoConfirmado(datos['id'] as String);
      case 'cliente.guardar':
        // Ya existía un cliente con ese documento: el servidor devuelve su id
        final local = '${datos['id'] ?? ''}';
        if (EstadoOperacion.exitosa(estado) && entidadId != null && local.isNotEmpty && entidadId != local) {
          await _db.reasignarCliente(local, entidadId);
        }
    }
  }

  Future<void> _pull(String sucursalId) async {
    var cursor = await _db.ajuste('cursor') ?? '0';
    for (var pagina = 0; pagina < 200; pagina++) {
      final r = await _api.get('/sync/pull', query: {'cursor': cursor, 'limit': 1000});
      await _db.aplicarPull(r['cambios'] as Map<String, dynamic>, r['eliminaciones'] as List<dynamic>);
      cursor = r['cursor'] as String;
      await _db.guardarAjuste('cursor', cursor);
      if (r['has_more'] != true) break;
    }
    await _db.reconstruirCatalogo(sucursalId);
  }
}

final syncProvider = NotifierProvider<SyncNotifier, EstadoSync>(SyncNotifier.new);

final pendientesProvider = StreamProvider<int>((ref) => ref.watch(baseLocalProvider).pendientes());
