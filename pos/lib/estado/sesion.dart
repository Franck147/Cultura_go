import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../datos/base_local.dart';
import 'sincronizacion.dart';
import 'ventas.dart';

final baseLocalProvider = Provider<BaseLocal>((ref) {
  final db = BaseLocal();
  ref.onDispose(db.close);
  return db;
});

final apiProvider = Provider<Api>((ref) => Api(AlmacenTokens()));

const versionApp = '1.0.0';

String _plataformaActual() {
  if (kIsWeb) return 'WEB';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'ANDROID',
    TargetPlatform.iOS => 'IOS',
    TargetPlatform.windows => 'WINDOWS',
    TargetPlatform.macOS => 'MACOS',
    TargetPlatform.linux => 'LINUX',
    _ => 'WEB',
  };
}

String _nombreEquipo() {
  if (kIsWeb) return 'POS Web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.windows => 'POS Windows',
    TargetPlatform.android => 'POS Android',
    TargetPlatform.iOS => 'POS iOS',
    _ => 'POS Desktop',
  };
}

class Sesion {
  const Sesion({
    required this.usuario,
    this.email = '',
    required this.rol,
    required this.empresa,
    required this.sucursalId,
    required this.sucursal,
    required this.dispositivoId,
    required this.cajaId,
    required this.permisos,
    this.empleadoId = '',
    this.logoUrl,
    this.modoOscuro = false,
    this.sucursales = const [],
    this.empresas = const [],
  });

  final String usuario, email, rol, empresa, sucursalId, sucursal, dispositivoId, cajaId, empleadoId;
  final String? logoUrl;
  final bool modoOscuro;
  final List<String> permisos;
  final List<Map<String, dynamic>> sucursales;
  final List<Map<String, dynamic>> empresas;

  bool puede(String permiso) => permisos.contains(permiso);

  Map<String, dynamic> toJson() => {
        'usuario': usuario,
        'email': email,
        'rol': rol,
        'empresa': empresa,
        'sucursal_id': sucursalId,
        'sucursal': sucursal,
        'dispositivo_id': dispositivoId,
        'caja_id': cajaId,
        'empleado_id': empleadoId,
        'logo_url': logoUrl,
        'modo_oscuro': modoOscuro,
        'permisos': permisos,
        'sucursales': sucursales,
        'empresas': empresas,
      };

  factory Sesion.fromJson(Map<String, dynamic> j) => Sesion(
        usuario: '${j['usuario'] ?? ''}',
        email: '${j['email'] ?? ''}',
        rol: '${j['rol'] ?? ''}',
        empresa: '${j['empresa'] ?? ''}',
        sucursalId: '${j['sucursal_id'] ?? ''}',
        sucursal: '${j['sucursal'] ?? ''}',
        dispositivoId: '${j['dispositivo_id'] ?? ''}',
        cajaId: '${j['caja_id'] ?? ''}',
        empleadoId: '${j['empleado_id'] ?? ''}',
        logoUrl: j['logo_url'] as String?,
        modoOscuro: j['modo_oscuro'] == true,
        permisos: [for (final p in (j['permisos'] as List<dynamic>? ?? const [])) '$p'],
        sucursales: [for (final s in (j['sucursales'] as List<dynamic>? ?? const [])) Map<String, dynamic>.from(s as Map)],
        empresas: [for (final e in (j['empresas'] as List<dynamic>? ?? const [])) Map<String, dynamic>.from(e as Map)],
      );

  Sesion copiar({
    String? usuario,
    String? email,
    String? rol,
    String? empresa,
    String? sucursalId,
    String? sucursal,
    String? cajaId,
    String? empleadoId,
    String? logoUrl,
    bool? modoOscuro,
    List<String>? permisos,
    List<Map<String, dynamic>>? sucursales,
    List<Map<String, dynamic>>? empresas,
  }) =>
      Sesion(
        usuario: usuario ?? this.usuario,
        email: email ?? this.email,
        rol: rol ?? this.rol,
        empresa: empresa ?? this.empresa,
        sucursalId: sucursalId ?? this.sucursalId,
        sucursal: sucursal ?? this.sucursal,
        dispositivoId: dispositivoId,
        cajaId: cajaId ?? this.cajaId,
        empleadoId: empleadoId ?? this.empleadoId,
        logoUrl: logoUrl ?? this.logoUrl,
        modoOscuro: modoOscuro ?? this.modoOscuro,
        permisos: permisos ?? this.permisos,
        sucursales: sucursales ?? this.sucursales,
        empresas: empresas ?? this.empresas,
      );
}

class TemaNotifier extends Notifier<ThemeMode> {
  BaseLocal get _db => ref.read(baseLocalProvider);
  Api get _api => ref.read(apiProvider);

  @override
  ThemeMode build() {
    Future.microtask(_cargar);
    return ThemeMode.light;
  }

  Future<void> _cargar() async {
    final v = await _db.ajuste('tema');
    if (v == 'oscuro') {
      state = ThemeMode.dark;
    } else if (v == 'claro') {
      state = ThemeMode.light;
    }
  }

  Future<void> definir(bool oscuro, {bool sincronizarApi = true}) async {
    state = oscuro ? ThemeMode.dark : ThemeMode.light;
    await _db.guardarAjuste('tema', oscuro ? 'oscuro' : 'claro');
    if (sincronizarApi && _api.tieneTokens) {
      try {
        await _api.patch('/auth/me/preferencias', {'modo_oscuro': oscuro});
      } catch (_) {}
    }
  }

  Future<void> alternar() => definir(state != ThemeMode.dark);
}

final temaProvider = NotifierProvider<TemaNotifier, ThemeMode>(TemaNotifier.new);

class SesionNotifier extends AsyncNotifier<Sesion?> {
  BaseLocal get _db => ref.read(baseLocalProvider);
  Api get _api => ref.read(apiProvider);

  @override
  Future<Sesion?> build() async {
    _api.sesionVencida = () {
      cerrar(llamarApi: false);
    };
    _api.servidor = await servidorActual();
    await _api.cargarTokens();
    final j = await _db.ajusteJson('sesion');
    if (j == null || !_api.tieneTokens) return null;
    final s = Sesion.fromJson(j);
    _api.sucursalId = s.sucursalId;
    return s;
  }

  Future<String> servidorActual() async => servidorFijo ? servidorPorDefecto() : await _db.ajuste('servidor') ?? servidorPorDefecto();

  Sesion _construirSesion({
    required Map<String, dynamic> perfil,
    required String dispositivoId,
    required String sucursalId,
    required String cajaId,
    List<Map<String, dynamic>>? empresas,
  }) {
    final usuario = perfil['usuario'] as Map<String, dynamic>;
    final emp = perfil['empresa'] as Map<String, dynamic>;
    final empleado = perfil['empleado'] as Map<String, dynamic>;
    final sucs = [for (final s in (perfil['sucursales'] as List<dynamic>? ?? const [])) Map<String, dynamic>.from(s as Map)];
    final sucActual = sucs.firstWhere((s) => s['id'] == sucursalId, orElse: () => {'nombre': 'Sucursal'});
    final prefs = (perfil['preferencias'] as Map<String, dynamic>?) ?? const {};
    return Sesion(
      usuario: [usuario['nombres'], usuario['apellidos']].whereType<String>().join(' ').trim(),
      email: '${usuario['email'] ?? ''}',
      rol: ((empleado['rol'] as Map)['nombre']).toString(),
      empresa: emp['nombre_comercial'].toString(),
      sucursalId: sucursalId,
      sucursal: sucActual['nombre'].toString(),
      dispositivoId: dispositivoId,
      cajaId: cajaId,
      empleadoId: '${empleado['id'] ?? ''}',
      logoUrl: emp['logo_url'] as String?,
      modoOscuro: prefs['modo_oscuro'] == true,
      permisos: [for (final p in perfil['permisos'] as List<dynamic>) p as String],
      sucursales: sucs,
      empresas: empresas ?? [Map<String, dynamic>.from(emp)],
    );
  }

  /// Dueño de los datos locales (cola offline, réplica): sobrevive al cierre de
  /// sesión para detectar el cambio de cuenta o de sucursal en el equipo.
  Future<({String email, String empresa, String sucursalId})?> _propietario() async {
    final p = await _db.ajusteJson('propietario') ?? await _db.ajusteJson('sesion');
    if (p == null) return null;
    return (email: '${p['email'] ?? ''}'.toLowerCase(), empresa: '${p['empresa'] ?? ''}', sucursalId: '${p['sucursal_id'] ?? ''}');
  }

  ErrorApi _errorPendientes(int n, String quien) => ErrorApi(
        status: 409,
        codigo: 'PENDIENTES',
        mensaje: 'Hay $n operación(es) sin sincronizar de $quien. Inicia sesión con esa cuenta y sincroniza (o resuélvelas en '
            'Sincronizar) antes de usar otra cuenta o sucursal en este equipo.',
      );

  Future<void> iniciar({required String email, required String password, required String servidor}) async {
    _api.servidor = servidor.trim();
    await _db.guardarAjuste('servidor', _api.servidor);
    var identificador = await _db.ajuste('identificador');
    if (identificador == null) {
      identificador = 'pos-${const Uuid().v7()}';
      await _db.guardarAjuste('identificador', identificador);
    }
    // Otra cuenta con operaciones de la anterior sin enviar: se bloquea antes de iniciar sesión
    final dueno = await _propietario();
    final sinResolver = await _db.operacionesSinResolver();
    if (dueno != null && dueno.email.isNotEmpty && dueno.email != email.trim().toLowerCase() && sinResolver > 0) {
      throw _errorPendientes(sinResolver, 'la cuenta ${dueno.email}');
    }
    final r = await _api.post('/auth/login', {
      'email': email.trim(),
      'password': password,
      'dispositivo': {
        'identificador': identificador,
        'nombre': _nombreEquipo(),
        'plataforma': _plataformaActual(),
        'version_app': versionApp,
      },
    }, publica: true);

    final perfil = r['perfil'] as Map<String, dynamic>;
    final disp = r['dispositivo'] as Map<String, dynamic>?;
    // Cualquier cuenta puede entrar: el servidor liga el equipo a la caja activa
    // de la sucursal. Si no hay ninguna, se entra igual y solo se pide al abrir turno.
    if (disp == null) {
      throw const ErrorApi(status: 422, codigo: 'SIN_DISPOSITIVO', mensaje: 'No se pudo registrar este equipo. Intenta de nuevo.');
    }
    final empresas = [for (final e in (r['empresas'] as List<dynamic>? ?? const [])) Map<String, dynamic>.from(e as Map)];
    final s = _construirSesion(
      perfil: perfil,
      dispositivoId: disp['id'] as String,
      sucursalId: disp['sucursal_id'] as String,
      cajaId: '${disp['caja_id'] ?? ''}',
      empresas: empresas,
    );

    final otroDueno = dueno != null &&
        (dueno.email != s.email.toLowerCase() || dueno.empresa != s.empresa || dueno.sucursalId != s.sucursalId);
    if (otroDueno) {
      if (sinResolver > 0) {
        // La sesión recién abierta no se usará: se revoca en el servidor
        try {
          final tokens = r['tokens'] as Map<String, dynamic>;
          await _api.usarTokens(tokens);
          await _api.post('/auth/logout', const {});
        } catch (_) {}
        await _api.olvidarTokens();
        throw _errorPendientes(sinResolver, 'otra cuenta o sucursal (${dueno.email} · ${dueno.empresa})');
      }
      // Datos de otra cuenta, empresa o sucursal: se vacía la base local
      await _db.vaciar();
      await _db.guardarAjuste('servidor', _api.servidor);
      await _db.guardarAjuste('identificador', identificador);
    }

    await _api.usarTokens(r['tokens'] as Map<String, dynamic>);
    await _db.guardarAjusteJson('propietario', {'email': s.email.toLowerCase(), 'empresa': s.empresa, 'sucursal_id': s.sucursalId});
    _api.sucursalId = s.sucursalId;
    await _db.guardarAjusteJson('sesion', s.toJson());
    await ref.read(temaProvider.notifier).definir(s.modoOscuro, sincronizarApi: false);
    state = AsyncData(s);
  }

  Future<void> cambiarSucursal(String sucursalId) async {
    final actual = state.value;
    if (actual == null || actual.sucursalId == sucursalId) return;
    final sinResolver = await _db.operacionesSinResolver();
    if (sinResolver > 0) {
      throw ErrorApi(
        status: 409,
        codigo: 'PENDIENTES',
        mensaje: 'Hay $sinResolver operación(es) sin sincronizar o rechazadas: resuélvelas en Sincronizar antes de cambiar de sucursal.',
      );
    }
    final sucursalAnterior = actual.sucursalId;
    _api.sucursalId = sucursalId;
    final Map<String, dynamic> cajas;
    try {
      cajas = await _api.get('/cajas');
    } catch (e) {
      _api.sucursalId = sucursalAnterior;
      rethrow;
    }
    final listaCajas = (cajas['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final caja = listaCajas.firstWhere((c) => c['activo'] != false, orElse: () => {'id': actual.cajaId});
    final suc = actual.sucursales.firstWhere((x) => x['id'] == sucursalId, orElse: () => {'nombre': 'Sucursal'});
    final nueva = actual.copiar(
      sucursalId: sucursalId,
      sucursal: '${suc['nombre'] ?? 'Sucursal'}',
      cajaId: '${caja['id'] ?? actual.cajaId}',
    );
    await _db.borrarAjuste('turno');
    await _db.guardarAjuste('cursor', '0');
    await _db.guardarAjusteJson('propietario', {'email': nueva.email.toLowerCase(), 'empresa': nueva.empresa, 'sucursal_id': nueva.sucursalId});
    await _db.guardarAjusteJson('sesion', nueva.toJson());
    state = AsyncData(nueva);
  }

  Future<void> cambiarOperadorPin({required String empleadoId, required String pin}) async {
    final actual = state.value;
    if (actual == null) return;
    final r = await _api.post('/auth/pin', {'empleado_id': empleadoId, 'pin': pin});
    await _api.usarTokens(r['tokens'] as Map<String, dynamic>);
    final perfil = r['perfil'] as Map<String, dynamic>;
    final nueva = _construirSesion(
      perfil: perfil,
      dispositivoId: actual.dispositivoId,
      sucursalId: actual.sucursalId,
      cajaId: actual.cajaId,
      empresas: actual.empresas,
    );
    await _db.guardarAjusteJson('sesion', nueva.toJson());
    state = AsyncData(nueva);
  }

  /// Guarda nombre, apellidos, teléfono y correo del usuario («Mi perfil»).
  /// El correo identifica a la cuenta dueña de la cola offline: se actualiza también.
  Future<void> actualizarMisDatos({
    required String nombres,
    required String apellidos,
    required String telefono,
    required String email,
    String? passwordActual,
  }) async {
    final actual = state.value;
    if (actual == null) return;
    final perfil = await _api.patch('/auth/me', {
      'nombres': nombres.trim(),
      'apellidos': apellidos.trim(),
      'telefono': telefono.trim(),
      'email': email.trim(),
      if (passwordActual != null && passwordActual.isNotEmpty) 'password_actual': passwordActual,
    });
    final nueva = _construirSesion(
      perfil: perfil,
      dispositivoId: actual.dispositivoId,
      sucursalId: actual.sucursalId,
      cajaId: actual.cajaId,
      empresas: actual.empresas,
    );
    await _db.guardarAjusteJson('propietario', {'email': nueva.email.toLowerCase(), 'empresa': nueva.empresa, 'sucursal_id': nueva.sucursalId});
    await _db.guardarAjusteJson('sesion', nueva.toJson());
    state = AsyncData(nueva);
  }

  Future<void> refrescarPerfil() async {
    final actual = state.value;
    if (actual == null) return;
    final perfil = await _api.get('/auth/me');
    final nueva = _construirSesion(
      perfil: perfil,
      dispositivoId: actual.dispositivoId,
      sucursalId: actual.sucursalId,
      cajaId: actual.cajaId,
      empresas: actual.empresas,
    );
    // Sin cambios no se reconstruye la app (se llama en cada sincronización)
    if (jsonEncode(nueva.toJson()) == jsonEncode(actual.toJson())) return;
    await _db.guardarAjusteJson('sesion', nueva.toJson());
    state = AsyncData(nueva);
  }

  Future<void> cerrar({bool llamarApi = true}) async {
    // Sin sesión no se sincroniza (también cuando vence sola) ni quedan datos en memoria
    ref.read(syncProvider.notifier).detener();
    ref.invalidate(carritoProvider);
    if (llamarApi && _api.tieneTokens) {
      try {
        await _api.post('/auth/logout', const {});
      } catch (_) {}
    }
    await _api.olvidarTokens();
    await _db.borrarAjuste('sesion');
    state = const AsyncData(null);
  }
}

const _sesionVacia = Sesion(
  usuario: '',
  rol: '',
  empresa: '',
  sucursalId: '',
  sucursal: '',
  dispositivoId: '',
  cajaId: '',
  permisos: [],
);

final sesionProvider = AsyncNotifierProvider<SesionNotifier, Sesion?>(SesionNotifier.new);

final sesionActivaProvider = Provider<Sesion>((ref) => ref.watch(sesionProvider).value ?? _sesionVacia);
