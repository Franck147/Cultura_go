import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ErrorApi implements Exception {
  const ErrorApi({this.status, required this.codigo, required this.mensaje, this.campos = const []});

  const ErrorApi.sinConexion()
      : status = null,
        codigo = 'SIN_CONEXION',
        mensaje = 'No hay conexión con el servidor',
        campos = const [];

  final int? status;
  final String codigo;
  final String mensaje;
  final List<String> campos;

  bool get sinConexion => status == null;

  factory ErrorApi.de(Object e) {
    if (e is ErrorApi) return e;
    if (e is DioException) {
      final r = e.response;
      if (r == null) return const ErrorApi.sinConexion();
      final d = r.data;
      if (d is Map) {
        return ErrorApi(
          status: r.statusCode,
          codigo: '${d['code'] ?? 'ERROR'}',
          mensaje: '${d['detail'] ?? d['title'] ?? 'Error ${r.statusCode}'}',
          campos: [
            for (final c in (d['errors'] as List<dynamic>? ?? const []))
              if (c is Map) '${c['campo'] ?? 'campo'}: ${c['mensaje'] ?? ''}',
          ],
        );
      }
      return ErrorApi(status: r.statusCode, codigo: 'HTTP_${r.statusCode}', mensaje: 'Error ${r.statusCode}');
    }
    return ErrorApi(codigo: 'ERROR', mensaje: '$e', status: 0);
  }

  @override
  String toString() => campos.isEmpty ? mensaje : '$mensaje (${campos.join('; ')})';
}

/// Con --dart-define=API_URL (APK de producción) el servidor queda fijo: no
/// se muestra en el login ni se puede cambiar desde la app.
const servidorFijo = String.fromEnvironment('API_URL') != '';

String servidorPorDefecto() {
  const definido = String.fromEnvironment('API_URL');
  if (definido.isNotEmpty) return definido;
  return kIsWeb || defaultTargetPlatform != TargetPlatform.android
      ? 'http://localhost:8080/api/v1'
      : 'http://10.0.2.2:8080/api/v1';
}

class Tokens {
  const Tokens(this.acceso, this.refresco);
  final String acceso, refresco;
}

class AlmacenTokens {
  static const _s = FlutterSecureStorage();

  Future<Tokens?> leer() async {
    final a = await _s.read(key: 'access_token');
    final r = await _s.read(key: 'refresh_token');
    return a == null || r == null ? null : Tokens(a, r);
  }

  Future<void> guardar(Tokens t) async {
    await _s.write(key: 'access_token', value: t.acceso);
    await _s.write(key: 'refresh_token', value: t.refresco);
  }

  Future<void> borrar() async {
    await _s.delete(key: 'access_token');
    await _s.delete(key: 'refresh_token');
  }
}

class Api {
  Api(this._tokens) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (o, h) {
        if (_acceso != null && o.extra['publica'] != true) o.headers['Authorization'] = 'Bearer $_acceso';
        final otra = o.extra['sucursal'];
        if (otra is String && otra.isNotEmpty) {
          o.headers['X-Sucursal-Id'] = otra;
        } else if (sucursalId != null && sucursalId!.isNotEmpty && o.extra['sinSucursal'] != true) {
          o.headers['X-Sucursal-Id'] = sucursalId;
        }
        h.next(o);
      },
      onError: (e, h) async {
        final o = e.requestOptions;
        if (e.response?.statusCode == 401 && o.extra['publica'] != true && o.extra['reintento'] != true) {
          if (await _renovar()) {
            try {
              o.extra['reintento'] = true;
              o.headers['Authorization'] = 'Bearer $_acceso';
              return h.resolve(await _dio.fetch(o));
            } on DioException catch (e2) {
              return h.next(e2);
            }
          }
          sesionVencida?.call();
        }
        h.next(e);
      },
    ));
  }

  final AlmacenTokens _tokens;
  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 20),
    contentType: 'application/json',
  ));
  String? _acceso, _refresco;
  String? sucursalId;
  void Function()? sesionVencida;
  Future<bool>? _renovando;

  set servidor(String url) => _dio.options.baseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  String get servidor => _dio.options.baseUrl;

  bool get tieneTokens => _acceso != null;

  String? urlAsset(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    if (url.startsWith('/') && servidor.isNotEmpty) {
      final uri = Uri.tryParse(servidor);
      if (uri != null && uri.hasScheme) {
        final puerto = uri.hasPort ? ':${uri.port}' : '';
        return '${uri.scheme}://${uri.host}$puerto$url';
      }
    }
    return url;
  }

  Future<void> cargarTokens() async {
    final t = await _tokens.leer();
    _acceso = t?.acceso;
    _refresco = t?.refresco;
  }

  Future<void> usarTokens(Map<String, dynamic> par) async {
    _acceso = par['access_token'] as String;
    _refresco = par['refresh_token'] as String;
    await _tokens.guardar(Tokens(_acceso!, _refresco!));
  }

  Future<void> olvidarTokens() async {
    _acceso = _refresco = null;
    await _tokens.borrar();
  }

  Future<bool> _renovar() {
    final enCurso = _renovando;
    if (enCurso != null) return enCurso;
    final f = _renovacion();
    _renovando = f;
    f.whenComplete(() => _renovando = null);
    return f;
  }

  Future<bool> _renovacion() async {
    if (_refresco == null) return false;
    try {
      final r = await _dio.post<Map<String, dynamic>>('/auth/refresh',
          data: {'refresh_token': _refresco}, options: Options(extra: {'publica': true}));
      await usarTokens(r.data!);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// [sucursal] fuerza otra sucursal en X-Sucursal-Id (p. ej. ver una venta hecha en otra sede).
  Future<Map<String, dynamic>> get(String ruta, {Map<String, dynamic>? query, bool sinSucursal = false, String? sucursal}) =>
      _llamar(() => _dio.get<Map<String, dynamic>>(ruta,
          queryParameters: query, options: Options(extra: {'sinSucursal': sinSucursal, 'sucursal': ?sucursal})));

  Future<String> getTexto(String ruta, {Map<String, dynamic>? query, bool sinSucursal = false}) async {
    try {
      final r = await _dio.get<String>(ruta,
          queryParameters: query,
          options: Options(responseType: ResponseType.plain, extra: {'sinSucursal': sinSucursal}));
      return r.data ?? '';
    } catch (e) {
      throw ErrorApi.de(e);
    }
  }

  Future<Map<String, dynamic>> post(String ruta, Object? cuerpo, {bool publica = false, bool sinSucursal = false, String? sucursal, Duration? espera}) =>
      _llamar(() => _dio.post<Map<String, dynamic>>(ruta,
          data: cuerpo, options: Options(extra: {'publica': publica, 'sinSucursal': sinSucursal, 'sucursal': ?sucursal}, receiveTimeout: espera)));

  Future<Map<String, dynamic>> patch(String ruta, Object? cuerpo, {bool sinSucursal = false, String? sucursal}) =>
      _llamar(() => _dio.patch<Map<String, dynamic>>(ruta,
          data: cuerpo, options: Options(extra: {'sinSucursal': sinSucursal, 'sucursal': ?sucursal})));

  Future<Map<String, dynamic>> put(String ruta, Object? cuerpo, {bool sinSucursal = false}) =>
      _llamar(() => _dio.put<Map<String, dynamic>>(ruta,
          data: cuerpo, options: Options(extra: {'sinSucursal': sinSucursal})));

  Future<void> delete(String ruta, {bool sinSucursal = false}) async {
    try {
      await _dio.delete<dynamic>(ruta, options: Options(extra: {'sinSucursal': sinSucursal}));
    } catch (e) {
      throw ErrorApi.de(e);
    }
  }

  Future<Map<String, dynamic>> postMultipart(String ruta, FormData formData) =>
      _llamar(() => _dio.post<Map<String, dynamic>>(ruta, data: formData));

  Future<Map<String, dynamic>> _llamar(Future<Response<Map<String, dynamic>>> Function() f) async {
    try {
      return (await f()).data ?? const {};
    } catch (e) {
      throw ErrorApi.de(e);
    }
  }
}
