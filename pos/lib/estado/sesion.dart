import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../datos/base_local.dart';

final baseLocalProvider = Provider<BaseLocal>((ref) {
  final db = BaseLocal();
  ref.onDispose(db.close);
  return db;
});

final apiProvider = Provider<Api>((ref) => Api(AlmacenTokens()));

const versionApp = '1.0.0';

class Sesion {
  const Sesion({
    required this.usuario,
    required this.rol,
    required this.empresa,
    required this.sucursalId,
    required this.sucursal,
    required this.dispositivoId,
    required this.cajaId,
    required this.permisos,
  });

  final String usuario, rol, empresa, sucursalId, sucursal, dispositivoId, cajaId;
  final List<String> permisos;

  bool puede(String permiso) => permisos.contains(permiso);

  Map<String, dynamic> toJson() => {
        'usuario': usuario, 'rol': rol, 'empresa': empresa, 'sucursal_id': sucursalId, 'sucursal': sucursal,
        'dispositivo_id': dispositivoId, 'caja_id': cajaId, 'permisos': permisos,
      };

  factory Sesion.fromJson(Map<String, dynamic> j) => Sesion(
        usuario: j['usuario'] as String,
        rol: j['rol'] as String,
        empresa: j['empresa'] as String,
        sucursalId: j['sucursal_id'] as String,
        sucursal: j['sucursal'] as String,
        dispositivoId: j['dispositivo_id'] as String,
        cajaId: j['caja_id'] as String,
        permisos: [for (final p in j['permisos'] as List<dynamic>) p as String],
      );
}

/// Sesión del POS. Se conserva entre reinicios para seguir vendiendo offline;
/// si el refresh token vence, el POS sigue operando y pide iniciar sesión al reconectar.
class SesionNotifier extends AsyncNotifier<Sesion?> {
  BaseLocal get _db => ref.read(baseLocalProvider);
  Api get _api => ref.read(apiProvider);

  @override
  Future<Sesion?> build() async {
    _api.servidor = await _db.ajuste('servidor') ?? servidorPorDefecto();
    await _api.cargarTokens();
    final j = await _db.ajusteJson('sesion');
    if (j == null || !_api.tieneTokens) return null;
    final s = Sesion.fromJson(j);
    _api.sucursalId = s.sucursalId;
    return s;
  }

  Future<String> servidorActual() async => await _db.ajuste('servidor') ?? servidorPorDefecto();

  Future<void> iniciar({required String email, required String password, required String servidor}) async {
    _api.servidor = servidor.trim();
    await _db.guardarAjuste('servidor', _api.servidor);
    var identificador = await _db.ajuste('identificador');
    if (identificador == null) {
      identificador = 'pos-${const Uuid().v7()}';
      await _db.guardarAjuste('identificador', identificador);
    }
    final r = await _api.post('/auth/login', {
      'email': email.trim(),
      'password': password,
      'dispositivo': {
        'identificador': identificador,
        'nombre': kIsWeb ? 'POS web' : 'POS Android',
        'plataforma': kIsWeb ? 'WEB' : 'ANDROID',
        'version_app': versionApp,
      },
    }, publica: true);

    final perfil = r['perfil'] as Map<String, dynamic>;
    final disp = r['dispositivo'] as Map<String, dynamic>?;
    if (disp == null || disp['caja_id'] == null) {
      throw const ErrorApi(
          status: 422,
          codigo: 'SIN_CAJA',
          mensaje: 'Este equipo no quedó ligado a una caja: la sucursal tiene varias. Pide al administrador que asigne la caja.');
    }
    final sucursalId = disp['sucursal_id'] as String;
    final sucursal = (perfil['sucursales'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((s) => s['id'] == sucursalId, orElse: () => {'nombre': 'Sucursal'});
    final usuario = perfil['usuario'] as Map<String, dynamic>;
    final s = Sesion(
      usuario: [usuario['nombres'], usuario['apellidos']].whereType<String>().join(' '),
      rol: ((perfil['empleado'] as Map)['rol'] as Map)['nombre'] as String,
      empresa: (perfil['empresa'] as Map)['nombre_comercial'] as String,
      sucursalId: sucursalId,
      sucursal: sucursal['nombre'] as String,
      dispositivoId: disp['id'] as String,
      cajaId: disp['caja_id'] as String,
      permisos: [for (final p in perfil['permisos'] as List<dynamic>) p as String],
    );

    // Otra empresa o sucursal: la réplica local ya no sirve (se conservan el servidor y la huella del equipo).
    final previa = await _db.ajusteJson('sesion');
    if (previa != null && (previa['sucursal_id'] != s.sucursalId || previa['empresa'] != s.empresa)) {
      final pendientes = await _db.porEnviar(limite: 1);
      if (pendientes.isNotEmpty) {
        throw const ErrorApi(
            status: 409,
            codigo: 'PENDIENTES',
            mensaje: 'Hay operaciones sin sincronizar de la sesión anterior. Sincroniza con ese usuario antes de cambiar de sucursal.');
      }
      await _db.vaciar();
      await _db.guardarAjuste('servidor', _api.servidor);
      await _db.guardarAjuste('identificador', identificador);
    }

    await _api.usarTokens(r['tokens'] as Map<String, dynamic>);
    _api.sucursalId = s.sucursalId;
    await _db.guardarAjusteJson('sesion', s.toJson());
    state = AsyncData(s);
  }

  Future<void> cerrar() async {
    await _api.olvidarTokens();
    await _db.borrarAjuste('sesion');
    state = const AsyncData(null);
  }
}

final sesionProvider = AsyncNotifierProvider<SesionNotifier, Sesion?>(SesionNotifier.new);

/// Sesión ya iniciada (las pantallas internas solo existen con sesión).
final sesionActivaProvider = Provider<Sesion>((ref) => ref.watch(sesionProvider).requireValue!);
