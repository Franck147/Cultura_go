import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../datos/base_local.dart';
import '../nucleo/dinero.dart';
import 'sesion.dart';
import 'sincronizacion.dart';

class TurnoLocal {
  const TurnoLocal({required this.id, this.jornadaId, required this.abiertoEn, required this.montoInicial, this.opAbrir});

  final String id;
  final String? jornadaId;
  final DateTime abiertoEn;
  final int montoInicial; // céntimos

  /// Id de la operación `turno.abrir` en cola si se abrió sin conexión y aún no se confirma.
  final String? opAbrir;

  bool get pendiente => opAbrir != null;

  TurnoLocal copiar({String? jornadaId, bool confirmado = false}) => TurnoLocal(
      id: id,
      jornadaId: jornadaId ?? this.jornadaId,
      abiertoEn: abiertoEn,
      montoInicial: montoInicial,
      opAbrir: confirmado ? null : opAbrir);

  Map<String, dynamic> toJson() => {
        'id': id, 'jornada_id': jornadaId, 'abierto_en': abiertoEn.toIso8601String(),
        'monto_inicial': montoInicial, 'op_abrir': opAbrir,
      };

  factory TurnoLocal.fromJson(Map<String, dynamic> j) => TurnoLocal(
        id: j['id'] as String,
        jornadaId: j['jornada_id'] as String?,
        abiertoEn: DateTime.parse(j['abierto_en'] as String),
        montoInicial: j['monto_inicial'] as int,
        opAbrir: j['op_abrir'] as String?,
      );

  factory TurnoLocal.deApi(Map<String, dynamic> t) => TurnoLocal(
        id: t['id'] as String,
        jornadaId: t['jornada_id'] as String?,
        abiertoEn: DateTime.parse(t['abierto_en'] as String),
        montoInicial: Dinero.leer(t['monto_inicial']) ?? 0,
      );
}

/// Resultado del cierre: el resumen del servidor si hubo conexión, o null si quedó en cola.
class CierreTurno {
  const CierreTurno({this.esperado, this.declarado, this.diferencia});
  final int? esperado, declarado, diferencia;
  bool get enCola => esperado == null;
}

/// Turno de la caja de este equipo. Online abre/cierra contra la API; sin
/// conexión encola `jornada.abrir` + `turno.abrir` / `turno.cerrar`.
class CajaNotifier extends AsyncNotifier<TurnoLocal?> {
  BaseLocal get _db => ref.read(baseLocalProvider);
  Api get _api => ref.read(apiProvider);
  Sesion get _sesion => ref.read(sesionActivaProvider);

  @override
  Future<TurnoLocal?> build() async {
    ref.watch(sesionProvider.select((s) => s.value?.sucursalId));
    final j = await _db.ajusteJson('turno');
    return j == null ? null : TurnoLocal.fromJson(j);
  }

  Future<void> _guardar(TurnoLocal? t) async {
    if (t == null) {
      await _db.borrarAjuste('turno');
    } else {
      await _db.guardarAjusteJson('turno', t.toJson());
    }
    state = AsyncData(t);
  }

  /// Toma del servidor el turno abierto de la caja (otro equipo pudo abrirlo o cerrarlo).
  /// No toca nada mientras haya operaciones de caja sin confirmar.
  Future<void> refrescar() async {
    final actual = await future;
    if (actual?.pendiente ?? false) return;
    if ((await _db.porEnviar(limite: 1)).isNotEmpty) return;
    if (_sesion.cajaId.isEmpty) return;
    final r = await _api.get('/turnos', query: {'caja_id': _sesion.cajaId, 'estado': 'ABIERTO', 'limit': 1});
    final data = (r['data'] as List<dynamic>).cast<Map<String, dynamic>>();
    await _guardar(data.isEmpty ? null : TurnoLocal.deApi(data.first));
  }

  Future<void> abrir(int montoInicial) async {
    if (_sesion.cajaId.isEmpty) {
      throw const ErrorApi(
        status: 422,
        codigo: 'SIN_CAJA',
        mensaje: 'La sucursal no tiene una caja activa. Pide al administrador que cree o active la caja y vuelve a iniciar sesión.',
      );
    }
    final sync = ref.read(syncProvider.notifier);
    final jornadaId = const Uuid().v7();
    final turnoId = const Uuid().v7();
    try {
      await sync.enviarPendientes(_sesion.dispositivoId);
      String jornada;
      try {
        jornada = (await _api.get('/jornadas/actual'))['id'] as String;
      } on ErrorApi catch (e) {
        if (e.status != 404) rethrow;
        jornada = (await _api.post('/jornadas', {'id': jornadaId}))['id'] as String;
      }
      final t = await _api.post('/turnos', {'id': turnoId, 'caja_id': _sesion.cajaId, 'monto_inicial': Dinero.api(montoInicial)});
      await _guardar(TurnoLocal.deApi(t).copiar(jornadaId: jornada));
    } on ErrorApi catch (e) {
      if (!e.sinConexion) rethrow;
      final opJornada = await _db.encolar(const Uuid().v7(), 'jornada.abrir', {'id': jornadaId});
      final opTurno = await _db.encolar(const Uuid().v7(), 'turno.abrir',
          {'id': turnoId, 'caja_id': _sesion.cajaId, 'monto_inicial': Dinero.api(montoInicial)},
          dependeDe: [opJornada]);
      await _guardar(TurnoLocal(
          id: turnoId, jornadaId: jornadaId, abiertoEn: DateTime.now(), montoInicial: montoInicial, opAbrir: opTurno));
    }
  }

  /// Cierre ciego: el cajero declara lo contado; el servidor calcula el esperado.
  Future<CierreTurno> cerrar(Map<String, int> declarado, {String? observaciones}) async {
    final t = (await future)!;
    final datos = {
      'tipo_cierre': 'CIEGO',
      'declarado': [
        for (final e in declarado.entries) {'metodo_pago_id': e.key, 'monto': Dinero.api(e.value)},
      ],
      if (observaciones != null && observaciones.isNotEmpty) 'observaciones': observaciones,
    };
    try {
      await ref.read(syncProvider.notifier).enviarPendientes(_sesion.dispositivoId);
      if ((await _db.porEnviar(limite: 1)).isNotEmpty) throw const ErrorApi.sinConexion();
      final r = await _api.post('/turnos/${t.id}/cerrar', datos);
      await _guardar(null);
      return CierreTurno(
        esperado: Dinero.leer(r['monto_esperado']),
        declarado: Dinero.leer(r['monto_final']),
        diferencia: Dinero.leer(r['diferencia']),
      );
    } on ErrorApi catch (e) {
      if (!e.sinConexion) rethrow;
      await _db.encolar(const Uuid().v7(), 'turno.cerrar', {'turno_id': t.id, ...datos},
          dependeDe: [if (t.opAbrir != null) t.opAbrir!]);
      await _guardar(null);
      return const CierreTurno();
    }
  }

  Future<void> jornadaConfirmada(String jornadaId) async {
    final t = await future;
    if (t != null) await _guardar(t.copiar(jornadaId: jornadaId));
  }

  Future<void> turnoConfirmado(String turnoId) async {
    final t = await future;
    if (t != null && t.id == turnoId) await _guardar(t.copiar(confirmado: true));
  }
}

final cajaProvider = AsyncNotifierProvider<CajaNotifier, TurnoLocal?>(CajaNotifier.new);
